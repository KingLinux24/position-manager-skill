# Rebalancing Strategies

## Overview

Rebalancing CLMM positions is critical for maintaining capital efficiency and minimizing impermanent loss. This module provides AI-powered rebalancing strategies, transaction construction, and execution workflows.

## Rebalancing Strategies

### 1. Centered Range Strategy

Re-center the position around the current price while maintaining the same width.

**Use case**: Price has drifted but volatility is stable.

```typescript
function centeredRangeStrategy(position: CLMMPosition): RebalanceSuggestion {
  const currentPrice = position.range.currentPrice;
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  
  return {
    newLowerPrice: currentPrice - currentWidth / 2,
    newUpperPrice: currentPrice + currentWidth / 2,
    strategy: 'centered',
    expectedILReduction: estimateILReduction(position, currentWidth, currentPrice),
    transactionCost: estimateTransactionCost(position),
    recommended: true
  };
}
```

### 2. Volatility-Adjusted Strategy

Widen or narrow the range based on recent volatility using Average True Range (ATR).

**Use case**: Volatility has changed significantly.

```typescript
async function volatilityAdjustedStrategy(
  position: CLMMPosition,
  priceHistory: PriceHistory[]
): Promise<RebalanceSuggestion> {
  // Calculate ATR over last 7 days
  const atr = calculateATR(priceHistory, 7);
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  const currentPrice = position.range.currentPrice;
  
  // Adjust range based on ATR (2 standard deviations covers ~95% of price movement)
  const volatilityMultiplier = 2;
  const newWidth = atr * volatilityMultiplier * 2;
  
  // Ensure minimum width (don't go too narrow)
  const minWidth = currentPrice * 0.05; // 5% minimum width
  const adjustedWidth = Math.max(newWidth, minWidth);
  
  return {
    newLowerPrice: currentPrice - adjustedWidth / 2,
    newUpperPrice: currentPrice + adjustedWidth / 2,
    strategy: 'volatility-adjusted',
    expectedILReduction: estimateILReduction(position, adjustedWidth, currentPrice),
    transactionCost: estimateTransactionCost(position),
    atr,
    recommended: Math.abs(adjustedWidth - currentWidth) / currentWidth > 0.1 // Only if >10% change
  };
}

function calculateATR(priceHistory: PriceHistory[], period: number): number {
  if (priceHistory.length < period + 1) return 0;
  
  let trueRanges = [];
  for (let i = 1; i <= period; i++) {
    const current = priceHistory[priceHistory.length - i];
    const previous = priceHistory[priceHistory.length - i - 1];
    
    const high = current.high;
    const low = current.low;
    const prevClose = previous.close;
    
    const tr = Math.max(
      high - low,
      Math.abs(high - prevClose),
      Math.abs(low - prevClose)
    );
    trueRanges.push(tr);
  }
  
  return trueRanges.reduce((sum, tr) => sum + tr, 0) / period;
}
```

### 3. Fee-Optimized Strategy

Narrow the range to maximize fee capture in high-volume pairs.

**Use case**: High-volume pair with stable price action.

```typescript
async function feeOptimizedStrategy(
  position: CLMMPosition,
  poolData: PoolData
): Promise<RebalanceSuggestion> {
  const currentPrice = position.range.currentPrice;
  
  // Calculate optimal width based on pool volume and fee tier
  const dailyVolume = poolData.volume24h;
  const feeTier = position.pool.feeTier / 10000; // Convert basis points to decimal
  
  // Narrower ranges capture more fees in high-volume pools
  const volumeFactor = Math.min(dailyVolume / 1000000, 1); // Cap at $1M daily volume
  const optimalWidth = currentPrice * (0.02 + (1 - volumeFactor) * 0.08); // 2-10% width
  
  return {
    newLowerPrice: currentPrice - optimalWidth / 2,
    newUpperPrice: currentPrice + optimalWidth / 2,
    strategy: 'fee-optimized',
    expectedFeeIncrease: estimateFeeIncrease(position, optimalWidth),
    expectedILIncrease: estimateILIncrease(position, optimalWidth),
    transactionCost: estimateTransactionCost(position),
    recommended: dailyVolume > 100000 // Only for pools with >$100k daily volume
  };
}
```

### 4. Conservative Strategy

Widen the range to reduce IL risk at the cost of capital efficiency.

**Use case**: High volatility periods or risk-averse approach.

```typescript
function conservativeStrategy(
  position: CLMMPosition,
  volatility: number
): RebalanceSuggestion {
  const currentPrice = position.range.currentPrice;
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  
  // Widen range based on volatility (higher volatility = wider range)
  const volatilityMultiplier = 1 + volatility * 3; // 1x to 4x width based on volatility
  const newWidth = currentWidth * volatilityMultiplier;
  
  // Cap maximum width at 50% of current price
  const maxWidth = currentPrice * 0.5;
  const adjustedWidth = Math.min(newWidth, maxWidth);
  
  return {
    newLowerPrice: currentPrice - adjustedWidth / 2,
    newUpperPrice: currentPrice + adjustedWidth / 2,
    strategy: 'conservative',
    expectedILReduction: estimateILReduction(position, adjustedWidth, currentPrice),
    capitalEfficiencyLoss: estimateCapitalEfficiencyLoss(position, adjustedWidth),
    transactionCost: estimateTransactionCost(position),
    recommended: volatility > 0.3 // Only if volatility > 30%
  };
}
```

### 5. Cross-DEX Strategy

Move liquidity to a higher-yielding DEX when the spread is significant.

**Use case**: Same pair has better yield on another DEX.

```typescript
async function crossDexStrategy(
  position: CLMMPosition,
  otherDexYields: Map<string, number>
): Promise<RebalanceSuggestion> {
  const currentDex = position.dex;
  const currentYield = await calculateCurrentYield(position);
  
  let bestDex = currentDex;
  let bestYield = currentYield;
  
  for (const [dex, yield_] of otherDexYields.entries()) {
    if (yield_ > bestYield) {
      bestDex = dex;
      bestYield = yield_;
    }
  }
  
  const yieldSpread = (bestYield - currentYield) / currentYield;
  
  // Only recommend if spread > 0.5% (50 basis points)
  if (yieldSpread > 0.005 && bestDex !== currentDex) {
    return {
      newDex: bestDex,
      strategy: 'cross-dex',
      expectedYieldIncrease: yieldSpread,
      transactionCost: estimateCrossDexTransactionCost(position, bestDex),
      recommended: true,
      reason: `${bestDex} offers ${(yieldSpread * 100).toFixed(2)}% higher yield`
    };
  }
  
  return {
    strategy: 'hold',
    recommended: false,
    reason: 'Yield spread not significant enough to justify cross-DEX move'
  };
}
```

## Transaction Construction

### Orca Whirlpools Rebalance

```typescript
import { WhirlpoolContext, buildWhirlpoolClient, ORCA_WHIRLPOOL_PROGRAM_ID } from '@orca-so/whirlpools-sdk';

async function buildOrcaRebalanceTransaction(
  positionAddress: PublicKey,
  newTickLower: number,
  newTickUpper: number,
  wallet: Keypair
): Promise<Transaction> {
  const context = await WhirlpoolContext.withWallet(
    new Connection(rpcUrl),
    wallet
  );
  const client = buildWhirlpoolClient(context);
  
  const position = await client.fetcher.getPosition(positionAddress);
  const whirlpool = await client.fetcher.getPool(position.whirlpool);
  
  // Remove all liquidity
  const decreaseTx = await clientDecreaseLiquidityTransaction({
    position: positionAddress,
    liquidity: position.liquidity,
    slippageTolerance: Percentage.fromFraction(1, 100) // 1% slippage
  });
  
  // Add liquidity at new range
  const increaseTx = await clientIncreaseLiquidityTransaction({
    position: positionAddress,
    tickLower: newTickLower,
    tickUpper: newTickUpper,
    liquidity: position.liquidity,
    slippageTolerance: Percentage.fromFraction(1, 100)
  });
  
  // Combine transactions
  const combinedTx = new Transaction()
    .add(decreaseTx.transaction)
    .add(increaseTx.transaction);
  
  return combinedTx;
}
```

### Raydium CLMM Rebalance

```typescript
import { RaydiumCLMM } from '@raydium-io/raydium-clmm-sdk';

async function buildRaydiumRebalanceTransaction(
  positionAddress: PublicKey,
  newTickLower: number,
  newTickUpper: number,
  wallet: Keypair
): Promise<Transaction> {
  const raydium = new RaydiumCLMM({
    connection: new Connection(rpcUrl),
    wallet
  });
  
  const position = await raydium.getPosition(positionAddress);
  
  // Remove liquidity
  const removeTx = await raydium.removeLiquidity({
    position: positionAddress,
    liquidity: position.liquidity,
    slippage: 0.01 // 1% slippage
  });
  
  // Add liquidity at new range
  const addTx = await raydium.addLiquidity({
    position: positionAddress,
    tickLower: newTickLower,
    tickUpper: newTickUpper,
    tokenA: position.tokenA,
    tokenB: position.tokenB,
    slippage: 0.01
  });
  
  const combinedTx = new Transaction()
    .add(removeTx)
    .add(addTx);
  
  return combinedTx;
}
```

### Meteora DLMM Rebalance

```typescript
import { DLMM } from '@meteora-ag/dlmm-sdk';

async function buildMeteoraRebalanceTransaction(
  positionAddress: PublicKey,
  newLowerBinId: number,
  newUpperBinId: number,
  wallet: Keypair
): Promise<Transaction> {
  const dlmm = new DLMM({
    connection: new Connection(rpcUrl),
    wallet
  });
  
  const position = await dlmm.getPosition(positionAddress);
  const lbPair = await dlmm.getLbPair(position.lbPair);
  
  // Use rebalance_liquidity instruction for efficient rebalancing
  const rebalanceTx = await dlmm.rebalanceLiquidity({
    position: positionAddress,
    lbPair,
    newLowerBinId,
    newUpperBinId,
    shrinkMode: 'ShrinkBoth' // Remove empty bins on both sides
  });
  
  return rebalanceTx;
}
```

## Cost-Benefit Analysis

### Estimate Transaction Cost

```typescript
async function estimateTransactionCost(position: CLMMPosition): Promise<number> {
  const connection = new Connection(rpcUrl);
  const recentBlockhash = await connection.getLatestBlockhash();
  
  // Build sample transaction to estimate size
  const sampleTx = await buildSampleRebalanceTransaction(position);
  sampleTx.recentBlockhash = recentBlockhash.blockhash;
  
  // Get fee estimate
  const fee = await connection.getFeeForMessage(sampleTx.compileMessage());
  
  // Add priority fee estimate (for faster confirmation)
  const priorityFee = await estimatePriorityFee();
  
  return fee.value + priorityFee;
}

async function estimatePriorityFee(): Promise<number> {
  const connection = new Connection(rpcUrl);
  const priorityFees = await connection.getRecentPrioritizationFees();
  
  // Use 75th percentile for reasonable confirmation time
  const sortedFees = priorityFees.map(f => f.prioritizationFee).sort((a, b) => a - b);
  const percentileIndex = Math.floor(sortedFees.length * 0.75);
  
  return sortedFees[percentileIndex] || 1000; // Default to 1000 lamports
}
```

### Estimate Expected Benefit

```typescript
async function estimateExpectedBenefit(
  position: CLMMPosition,
  newRange: { lower: number; upper: number }
): Promise<ExpectedBenefit> {
  const currentIL = await calculateImpermanentLoss(position);
  const historicalData = await getHistoricalData(position.id, 30); // 30 days
  
  // Simulate performance with new range
  const simulatedIL = await simulateILWithNewRange(position, newRange, historicalData);
  const simulatedFees = await simulateFeesWithNewRange(position, newRange, historicalData);
  
  const currentILReduction = currentIL.percentage - simulatedIL.percentage;
  const feeChange = simulatedFees - position.fees.valueUsd;
  
  const positionValue = position.liquidity.valueUsd;
  const expectedBenefit = (currentILReduction / 100 * positionValue) + feeChange;
  
  return {
    ilReduction: currentILReduction,
    feeChange,
    totalBenefit: expectedBenefit,
    paybackPeriod: estimateTransactionCost(position) / (expectedBenefit / 30) // Days to break even
  };
}
```

### Rebalance Decision Logic

```typescript
async function shouldRebalance(
  position: CLMMPosition,
  suggestion: RebalanceSuggestion
): Promise<Decision> {
  const txCost = await estimateTransactionCost(position);
  const expectedBenefit = await estimateExpectedBenefit(position, {
    lower: suggestion.newLowerPrice,
    upper: suggestion.newUpperPrice
  });
  
  // Rule 1: Expected benefit must be > 3x transaction cost
  if (expectedBenefit.totalBenefit < txCost * 3) {
    return {
      shouldRebalance: false,
      reason: `Expected benefit ($${expectedBenefit.totalBenefit.toFixed(2)}) less than 3x transaction cost ($${txCost.toFixed(2)})`
    };
  }
  
  // Rule 2: Payback period must be < 30 days
  if (expectedBenefit.paybackPeriod > 30) {
    return {
      shouldRebalance: false,
      reason: `Payback period (${expectedBenefit.paybackPeriod.toFixed(0)} days) too long`
    };
  }
  
  // Rule 3: Position must be > $1000 (small positions not worth rebalancing)
  if (position.liquidity.valueUsd < 1000) {
    return {
      shouldRebalance: false,
      reason: `Position value ($${position.liquidity.valueUsd.toFixed(2)}) too small for rebalancing`
    };
  }
  
  // Rule 4: Must respect rate limit (max 1 rebalance per 24 hours)
  const lastRebalance = await getLastRebalanceTime(position.id);
  const timeSinceLastRebalance = Date.now() - lastRebalance;
  if (timeSinceLastRebalance < 86400000) {
    return {
      shouldRebalance: false,
      reason: `Rate limited: last rebalance was ${Math.floor(timeSinceLastRebalance / 3600000)} hours ago`
    };
  }
  
  return {
    shouldRebalance: true,
    reason: `Expected benefit ($${expectedBenefit.totalBenefit.toFixed(2)}) exceeds 3x transaction cost ($${txCost.toFixed(2)})`,
    expectedBenefit,
    transactionCost: txCost
  };
}
```

## Execution Workflow

### Preview Before Execute

```typescript
async function previewRebalance(
  positionAddress: PublicKey,
  strategy: string
): Promise<RebalancePreview> {
  const position = await positionTracker.getPosition(positionAddress);
  let suggestion;
  
  switch (strategy) {
    case 'centered':
      suggestion = centeredRangeStrategy(position);
      break;
    case 'volatility-adjusted':
      const priceHistory = await positionTracker.getPriceHistory(position.pool.address, 7);
      suggestion = await volatilityAdjustedStrategy(position, priceHistory);
      break;
    case 'fee-optimized':
      const poolData = await getPoolData(position.pool.address);
      suggestion = await feeOptimizedStrategy(position, poolData);
      break;
    case 'conservative':
      const volatility = await calculateVolatility(position.pool.address);
      suggestion = conservativeStrategy(position, volatility);
      break;
    default:
      throw new Error(`Unknown strategy: ${strategy}`);
  }
  
  const decision = await shouldRebalance(position, suggestion);
  const tx = await buildRebalanceTransaction(position, suggestion);
  
  return {
    position: position,
    currentRange: position.range,
    newRange: {
      lower: suggestion.newLowerPrice,
      upper: suggestion.newUpperPrice
    },
    strategy: suggestion.strategy,
    expectedBenefit: decision.expectedBenefit,
    transactionCost: decision.transactionCost,
    transaction: tx,
    shouldRebalance: decision.shouldRebalance,
    reason: decision.reason
  };
}
```

### Execute Rebalance

```typescript
async function executeRebalance(
  preview: RebalancePreview,
  wallet: Keypair
): Promise<RebalanceResult> {
  if (!preview.shouldRebalance) {
    throw new Error('Rebalance not recommended: ' + preview.reason);
  }
  
  // Sign transaction
  const signedTx = await wallet.signTransaction(preview.transaction);
  
  // Send transaction
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize(), {
    skipPreflight: false,
    preflightCommitment: 'confirmed'
  });
  
  // Wait for confirmation
  const confirmation = await connection.confirmTransaction(signature, 'confirmed');
  
  if (confirmation.value.err) {
    throw new Error('Transaction failed: ' + JSON.stringify(confirmation.value.err));
  }
  
  // Record rebalance in database
  await recordRebalance({
    positionId: preview.position.id,
    strategy: preview.strategy,
    oldRange: preview.currentRange,
    newRange: preview.newRange,
    transactionCost: preview.transactionCost,
    signature,
    timestamp: Date.now()
  });
  
  return {
    success: true,
    signature,
    transactionCost: preview.transactionCost,
    expectedBenefit: preview.expectedBenefit
  };
}
```

## Safety Checks

### Pre-Execution Validation

```typescript
async function validateRebalance(
  position: CLMMPosition,
  newRange: { lower: number; upper: number }
): Promise<ValidationResult> {
  const checks = [];
  
  // Check 1: New range is valid
  if (newRange.lower >= newRange.upper) {
    checks.push({ passed: false, message: 'Invalid range: lower >= upper' });
  }
  
  // Check 2: New range includes current price
  if (newRange.lower > position.range.currentPrice || newRange.upper < position.range.currentPrice) {
    checks.push({ passed: false, message: 'New range does not include current price' });
  }
  
  // Check 3: Range is not too narrow (< 1%)
  const rangeWidth = (newRange.upper - newRange.lower) / position.range.currentPrice;
  if (rangeWidth < 0.01) {
    checks.push({ passed: false, message: 'Range too narrow (< 1%)' });
  }
  
  // Check 4: Range is not too wide (> 50%)
  if (rangeWidth > 0.5) {
    checks.push({ passed: false, message: 'Range too wide (> 50%)' });
  }
  
  // Check 5: Position has sufficient liquidity
  if (position.liquidity.valueUsd < 100) {
    checks.push({ passed: false, message: 'Position value too small (< $100)' });
  }
  
  const allPassed = checks.every(c => c.passed);
  
  return {
    valid: allPassed,
    checks
  };
}
```

### Slippage Protection

```typescript
function calculateSlippageTolerance(position: CLMMPosition): number {
  // Higher slippage tolerance for volatile pairs
  const volatility = estimateVolatility(position.pool.address);
  
  if (volatility > 0.5) return 0.02; // 2% for very volatile
  if (volatility > 0.3) return 0.015; // 1.5% for volatile
  if (volatility > 0.1) return 0.01; // 1% for moderate
  return 0.005; // 0.5% for stable
}
```

## Best Practices

1. **Always preview before executing** - show expected costs and benefits
2. **Use appropriate slippage tolerance** - balance between execution success and price impact
3. **Respect rate limits** - don't rebalance too frequently (gas costs add up)
4. **Consider position size** - small positions may not be worth rebalancing
5. **Monitor after execution** - verify position was updated correctly
6. **Keep transaction records** - for tax purposes and performance analysis
7. **Test on devnet first** - especially for new strategies or large positions
8. **Use priority fees** - for faster confirmation during high network congestion

## Integration with Alert System

Rebalancing can be triggered automatically by alerts:

```typescript
alertEngine.on('out-of-range', async (alert) => {
  const position = await positionTracker.getPosition(alert.positionId);
  const suggestion = await rebalanceAdvisor.generateSuggestion(position.id, {
    trigger: 'out-of-range',
    urgency: 'high'
  });
  
  if (suggestion.recommended) {
    const preview = await previewRebalance(position.id, suggestion.strategy);
    
    // Send alert with rebalance suggestion
    alertEngine.send({
      type: 'rebalance-suggestion',
      positionId: position.id,
      message: `Position out of range. Suggested rebalance: ${suggestion.strategy}`,
      data: preview
    });
  }
});
```
