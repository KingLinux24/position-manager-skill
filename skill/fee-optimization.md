# Fee Optimization

## Overview

Fee claiming and reinvestment strategies for CLMM positions. This module covers automated fee collection, reinvestment options, tax-efficient harvesting, and cross-DEX fee aggregation.

## Fee Calculation

### Calculate Claimable Fees

```typescript
async function calculateClaimableFees(position: CLMMPosition): Promise<FeeInfo> {
  switch (position.dex) {
    case 'orca':
      return await calculateOrcaFees(position);
    case 'raydium':
      return await calculateRaydiumFees(position);
    case 'meteora':
      return await calculateMeteoraFees(position);
    default:
      throw new Error(`Unknown DEX: ${position.dex}`);
  }
}

async function calculateOrcaFees(position: OrcaPosition): Promise<FeeInfo> {
  const client = buildWhirlpoolClient(context);
  const positionData = await client.fetcher.getPosition(position.address);
  
  const whirlpool = await client.fetcher.getPool(positionData.whirlpool);
  const feeGrowthGlobalA = whirlpool.feeGrowthGlobalA;
  const feeGrowthGlobalB = whirlpool.feeGrowthGlobalB;
  
  const feeOwedA = positionData.feesOwedA;
  const feeOwedB = positionData.feesOwedB;
  
  // Convert to token amounts
  const tokenAFees = feeOwedA / (10 ** whirlpool.tokenA.decimals);
  const tokenBFees = feeOwedB / (10 ** whirlpool.tokenB.decimals);
  
  // Get current prices
  const priceA = await getPrice(whirlpool.tokenA.mint);
  const priceB = await getPrice(whirlpool.tokenB.mint);
  
  const valueUsd = tokenAFees * priceA + tokenBFees * priceB;
  
  return {
    tokenA: tokenAFees,
    tokenB: tokenBFees,
    valueUsd,
    tokenASymbol: whirlpool.tokenA.symbol,
    tokenBSymbol: whirlpool.tokenB.symbol
  };
}
```

### Fee Accrual Rate

```typescript
async function calculateFeeRate(position: CLMMPosition, period: '24h' | '7d' | '30d'): Promise<FeeRate> {
  const history = await positionTracker.getFeeHistory(position.id, {
    from: Date.now() - getPeriodMs(period),
    to: Date.now()
  });
  
  if (history.length < 2) {
    return { perDay: 0, perWeek: 0, perMonth: 0, apr: 0 };
  }
  
  const firstSnapshot = history[0];
  const lastSnapshot = history[history.length - 1];
  
  const feesEarned = lastSnapshot.fees.valueUsd - firstSnapshot.fees.valueUsd;
  const daysElapsed = (lastSnapshot.timestamp - firstSnapshot.timestamp) / 86400000;
  
  const perDay = feesEarned / daysElapsed;
  const perWeek = perDay * 7;
  const perMonth = perDay * 30;
  
  // Calculate APR based on position value
  const positionValue = position.liquidity.valueUsd;
  const annualFees = perDay * 365;
  const apr = (annualFees / positionValue) * 100;
  
  return { perDay, perWeek, perMonth, apr };
}

function getPeriodMs(period: string): '24h' | '7d' | '30d' {
  switch (period) {
    case '24h': return 86400000;
    case '7d': return 86400000 * 7;
    case '30d': return 86400000 * 30;
    default: return 86400000;
  }
}
```

## Fee Claiming

### Claim Fees for Single Position

```typescript
async function claimFees(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<ClaimResult> {
  const position = await positionTracker.getPosition(positionAddress);
  
  let transaction;
  switch (position.dex) {
    case 'orca':
      transaction = await buildOrcaClaimTransaction(position, wallet);
      break;
    case 'raydium':
      transaction = await buildRaydiumClaimTransaction(position, wallet);
      break;
    case 'meteora':
      transaction = await buildMeteoraClaimTransaction(position, wallet);
      break;
  }
  
  // Sign and send
  const signedTx = await wallet.signTransaction(transaction);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  // Record claim
  await recordFeeClaim({
    positionId: position.id,
    fees: position.fees,
    signature,
    timestamp: Date.now()
  });
  
  return {
    success: true,
    signature,
    feesClaimed: position.fees
  };
}
```

### Orca Fee Claim

```typescript
async function buildOrcaClaimTransaction(
  position: OrcaPosition,
  wallet: Keypair
): Promise<Transaction> {
  const context = await WhirlpoolContext.withWallet(
    new Connection(rpcUrl),
    wallet
  );
  const client = buildWhirlpoolClient(context);
  
  const tx = await client.collectFeesTransaction({
    position: position.address,
    positionAuthority: wallet.publicKey,
    tokenOwner: wallet.publicKey
  });
  
  return tx.transaction;
}
```

### Raydium Fee Claim

```typescript
async function buildRaydiumClaimTransaction(
  position: RaydiumPosition,
  wallet: Keypair
): Promise<Transaction> {
  const raydium = new RaydiumCLMM({
    connection: new Connection(rpcUrl),
    wallet
  });
  
  const tx = await raydium.collectFees({
    position: position.address,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Meteora Fee Claim

```typescript
async function buildMeteoraClaimTransaction(
  position: MeteoraPosition,
  wallet: Keypair
): Promise<Transaction> {
  const dlmm = new DLMM({
    connection: new Connection(rpcUrl),
    wallet
  });
  
  const tx = await dlmm.claimAllRewards({
    position: position.address,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Claim All Fees Across Positions

```typescript
async function claimAllFees(
  wallet: Keypair,
  options?: { dex?: 'orca' | 'raydium' | 'meteora' }
): Promise<ClaimAllResult> {
  const positions = await positionTracker.getAllPositions();
  
  const filteredPositions = options?.dex
    ? positions.filter(p => p.dex === options.dex)
    : positions;
  
  const results: ClaimResult[] = [];
  const failures: { positionId: string; error: string }[] = [];
  
  for (const position of filteredPositions) {
    try {
      if (position.fees.valueUsd > 0) {
        const result = await claimFees(position.address, wallet);
        results.push(result);
      }
    } catch (error) {
      failures.push({
        positionId: position.id,
        error: error.message
      });
    }
  }
  
  const totalFeesClaimed = results.reduce(
    (sum, r) => sum + r.feesClaimed.valueUsd,
    0
  );
  
  return {
    success: true,
    totalFeesClaimed,
    positionsClaimed: results.length,
    results,
    failures
  };
}
```

## Fee Reinvestment

### Reinvest Fees into Same Position

```typescript
async function reinvestFees(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<ReinvestResult> {
  const position = await positionTracker.getPosition(positionAddress);
  
  // Step 1: Claim fees
  const claimResult = await claimFees(positionAddress, wallet);
  
  // Step 2: Add claimed fees back to position
  const addLiquidityTx = await buildAddLiquidityTransaction(
    position,
    claimResult.feesClaimed,
    wallet
  );
  
  const signedTx = await wallet.signTransaction(addLiquidityTx);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  return {
    success: true,
    claimSignature: claimResult.signature,
    reinvestSignature: signature,
    feesReinvested: claimResult.feesClaimed
  };
}
```

### Reinvest Across Multiple Positions

```typescript
async function reinvestAcrossPositions(
  wallet: Keypair,
  strategy: 'proportional' | 'highest-yield' | 'balanced'
): Promise<ReinvestResult> {
  // Claim all fees first
  const claimAllResult = await claimAllFees(wallet);
  
  const totalFees = claimAllResult.totalFeesClaimed;
  const positions = await positionTracker.getAllPositions();
  
  let distribution: Map<string, number>;
  
  switch (strategy) {
    case 'proportional':
      // Distribute proportionally to current position sizes
      distribution = distributeProportionally(positions, totalFees);
      break;
    case 'highest-yield':
      // Invest all in highest yielding position
      distribution = distributeToHighestYield(positions, totalFees);
      break;
    case 'balanced':
      // Distribute equally across positions
      distribution = distributeEqually(positions, totalFees);
      break;
  }
  
  const results: ReinvestResult[] = [];
  
  for (const [positionId, amount] of distribution.entries()) {
    const position = positions.find(p => p.id === positionId);
    if (position && amount > 0) {
      const result = await reinvestAmount(position, amount, wallet);
      results.push(result);
    }
  }
  
  return {
    success: true,
    totalReinvested: totalFees,
    strategy,
    results
  };
}

function distributeProportionally(
  positions: CLMMPosition[],
  totalFees: number
): Map<string, number> {
  const distribution = new Map<string, number>();
  const totalValue = positions.reduce((sum, p) => sum + p.liquidity.valueUsd, 0);
  
  for (const position of positions) {
    const share = position.liquidity.valueUsd / totalValue;
    const amount = totalFees * share;
    distribution.set(position.id, amount);
  }
  
  return distribution;
}

function distributeToHighestYield(
  positions: CLMMPosition[],
  totalFees: number
): Map<string, number> {
  const distribution = new Map<string, number>();
  
  // Find highest yielding position
  let maxYield = 0;
  let bestPosition: CLMMPosition | null = null;
  
  for (const position of positions) {
    const feeRate = await calculateFeeRate(position, '24h');
    const apr = feeRate.apr;
    if (apr > maxYield) {
      maxYield = apr;
      bestPosition = position;
    }
  }
  
  if (bestPosition) {
    distribution.set(bestPosition.id, totalFees);
  }
  
  return distribution;
}

function distributeEqually(
  positions: CLMMPosition[],
  totalFees: number
): Map<string, number> {
  const distribution = new Map<string, number>();
  const amountPerPosition = totalFees / positions.length;
  
  for (const position of positions) {
    distribution.set(position.id, amountPerPosition);
  }
  
  return distribution;
}
```

## Tax-Efficient Fee Harvesting

### Tax Loss Harvesting

```typescript
async function taxLossHarvest(
  wallet: Keypair,
  taxYear: number
): Promise<TaxHarvestResult> {
  const positions = await positionTracker.getAllPositions();
  const harvestablePositions: CLMMPosition[] = [];
  
  for (const position of positions) {
    const il = await calculateImpermanentLoss(position);
    
    // If position has IL > 5%, consider harvesting for tax loss
    if (il.percentage > 5) {
      harvestablePositions.push(position);
    }
  }
  
  const results: ClaimResult[] = [];
  let totalLoss = 0;
  
  for (const position of harvestablePositions) {
    const il = await calculateImpermanentLoss(position);
    const claimResult = await claimFees(position.address, wallet);
    
    totalLoss += Math.abs(il.absolute);
    results.push(claimResult);
  }
  
  return {
    success: true,
    positionsHarvested: harvestablePositions.length,
    totalTaxLoss: totalLoss,
    results,
    taxYear
  };
}
```

### Fee Tracking for Taxes

```typescript
async function generateTaxReport(
  walletAddress: PublicKey,
  year: number
): Promise<TaxReport> {
  const startDate = new Date(year, 0, 1).getTime();
  const endDate = new Date(year + 1, 0, 1).getTime();
  
  const feeClaims = await database.query(`
    SELECT * FROM fee_claims
    WHERE wallet_address = $1
    AND timestamp >= $2
    AND timestamp < $3
  `, [walletAddress.toBase58(), startDate, endDate]);
  
  const report: TaxReport = {
    year,
    wallet: walletAddress.toBase58(),
    totalFeesEarned: 0,
    totalFeesClaimed: 0,
    positions: new Map()
  };
  
  for (const claim of feeClaims) {
    const positionId = claim.position_id;
    const fees = JSON.parse(claim.fees);
    
    if (!report.positions.has(positionId)) {
      report.positions.set(positionId, {
        positionId,
        dex: claim.dex,
        pair: claim.pair,
        feesEarned: 0,
        feesClaimed: 0,
        claims: []
      });
    }
    
    const positionReport = report.positions.get(positionId)!;
    positionReport.feesClaimed += fees.valueUsd;
    positionReport.claims.push({
      timestamp: claim.timestamp,
      fees,
      signature: claim.signature
    });
    
    report.totalFeesClaimed += fees.valueUsd;
  }
  
  return report;
}
```

## Cross-DEX Fee Aggregation

### Aggregate Fees Across DEXes

```typescript
async function aggregateFeesAcrossDEX(
  wallet: Keypair
): Promise<AggregationResult> {
  const positions = await positionTracker.getAllPositions();
  
  const feesByToken = new Map<string, number>();
  
  // Sum fees by token across all positions
  for (const position of positions) {
    const tokenASymbol = position.pool.tokenA.symbol;
    const tokenBSymbol = position.pool.tokenB.symbol;
    
    feesByToken.set(
      tokenASymbol,
      (feesByToken.get(tokenASymbol) || 0) + position.fees.tokenA
    );
    feesByToken.set(
      tokenBSymbol,
      (feesByToken.get(tokenBSymbol) || 0) + position.fees.tokenB
    );
  }
  
  // Claim all fees
  const claimResult = await claimAllFees(wallet);
  
  return {
    success: true,
    feesByToken: Object.fromEntries(feesByToken),
    totalFeesClaimed: claimResult.totalFeesClaimed,
    positionsClaimed: claimResult.positionsClaimed
  };
}
```

### Swap Fees to Preferred Token

```typescript
async function swapFeesToToken(
  wallet: Keypair,
  preferredToken: string
): Promise<SwapResult> {
  const aggregationResult = await aggregateFeesAcrossDEX(wallet);
  
  const swapResults: SwapTransaction[] = [];
  
  for (const [token, amount] of Object.entries(aggregationResult.feesByToken)) {
    if (token !== preferredToken && amount > 0) {
      const swapTx = await buildJupiterSwap(
        token,
        preferredToken,
        amount,
        wallet
      );
      
      const signedTx = await wallet.signTransaction(swapTx);
      const connection = new Connection(rpcUrl);
      const signature = await connection.sendRawTransaction(signedTx.serialize());
      
      await connection.confirmTransaction(signature, 'confirmed');
      
      swapResults.push({
        fromToken: token,
        toToken: preferredToken,
        amount,
        signature
      });
    }
  }
  
  return {
    success: true,
    swapResults,
    finalToken: preferredToken
  };
}
```

## Fee Optimization Strategies

### Optimal Claim Timing

```typescript
async function getOptimalClaimTiming(
  position: CLMMPosition
): Promise<TimingRecommendation> {
  const fees = position.fees;
  const feeRate = await calculateFeeRate(position, '24h');
  const txCost = await estimateTransactionCost(position);
  
  // Calculate when fees will exceed 3x transaction cost
  const feesNeeded = txCost * 3;
  const currentFees = fees.valueUsd;
  const dailyFeeRate = feeRate.perDay;
  
  if (currentFees >= feesNeeded) {
    return {
      action: 'claim-now',
      reason: 'Fees already exceed 3x transaction cost',
      expectedBenefit: currentFees - txCost
    };
  }
  
  const daysToWait = (feesNeeded - currentFees) / dailyFeeRate;
  
  if (daysToWait <= 1) {
    return {
      action: 'wait-1-day',
      reason: `Wait 1 day for fees to exceed transaction cost`,
      expectedBenefit: (currentFees + dailyFeeRate) - txCost
    };
  }
  
  if (daysToWait <= 7) {
    return {
      action: `wait-${Math.ceil(daysToWait)}-days`,
      reason: `Wait ${Math.ceil(daysToWait)} days for optimal claim`,
      expectedBenefit: (daysToWait * dailyFeeRate) - txCost
    };
  }
  
  return {
    action: 'claim-now',
    reason: 'Too long to wait, claim now to reduce opportunity cost',
    expectedBenefit: currentFees - txCost
  };
}
```

### Compound Fee Strategy

```typescript
async function compoundFeeStrategy(
  wallet: Keypair,
  compoundInterval: number = 7 // days
): Promise<void> {
  setInterval(async () => {
    console.log('Running compound fee strategy...');
    
    // Claim all fees
    const claimResult = await claimAllFees(wallet);
    
    // Reinvest into highest yielding positions
    const reinvestResult = await reinvestAcrossPositions(wallet, 'highest-yield');
    
    console.log(`Compounded $${reinvestResult.totalReinvested.toFixed(2)} in fees`);
  }, compoundInterval * 86400000);
}
```

## Database Schema

```sql
CREATE TABLE fee_claims (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  wallet_address VARCHAR(255) NOT NULL,
  dex VARCHAR(50) NOT NULL,
  pair VARCHAR(50) NOT NULL,
  fees JSONB NOT NULL,
  signature VARCHAR(255) NOT NULL,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_fee_claims_position ON fee_claims(position_id);
CREATE INDEX idx_fee_claims_wallet ON fee_claims(wallet_address);
CREATE INDEX idx_fee_claims_timestamp ON fee_claims(timestamp);

CREATE TABLE fee_history (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  token_a_amount NUMERIC(30, 18) NOT NULL,
  token_b_amount NUMERIC(30, 18) NOT NULL,
  value_usd NUMERIC(30, 18) NOT NULL,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_fee_history_position ON fee_history(position_id);
CREATE INDEX idx_fee_history_timestamp ON fee_history(timestamp);
```

## Best Practices

1. **Claim when fees > 3x transaction cost** - ensures profitability
2. **Consider tax implications** - harvest losses strategically
3. **Reinvest in high-yield positions** - maximize compounding
4. **Use Jupiter for swaps** - best execution and lowest slippage
5. **Monitor gas costs** - high network times may increase costs
6. **Batch claims** - claim multiple positions in single transaction when possible
7. **Track for taxes** - maintain detailed records of all fee claims
8. **Consider opportunity cost** - don't wait too long to claim

## Integration with Alert System

Fee alerts trigger claiming workflow:

```typescript
alertEngine.on('fee-claimable', async (alert) => {
  const position = await positionTracker.getPosition(alert.positionId);
  const timing = await getOptimalClaimTiming(position);
  
  if (timing.action === 'claim-now') {
    // Auto-claim if configured
    if (config.autoClaim) {
      const result = await claimFees(position.address, wallet);
      console.log(`Auto-claimed fees: $${result.feesClaimed.valueUsd.toFixed(2)}`);
    } else {
      // Send alert with claim recommendation
      alertEngine.send({
        type: 'claim-recommendation',
        positionId: position.id,
        message: `Fees ready to claim. Expected benefit: $${timing.expectedBenefit.toFixed(2)}`,
        data: timing
      });
    }
  }
});
```
