# Cross-DEX Strategies

## Overview

Multi-DEX strategies for comparing yields across Orca, Raydium, and Meteora, executing cross-platform liquidity moves, and identifying arbitrage opportunities.

## Yield Comparison

### Compare Yields for Same Pair

```typescript
async function compareYieldsAcrossDEX(
  tokenA: string,
  tokenB: string
): Promise<CrossDEXComparison> {
  const orcaPools = await findOrcaPools(tokenA, tokenB);
  const raydiumPools = await findRaydiumPools(tokenA, tokenB);
  const meteoraPools = await findMeteoraPools(tokenA, tokenB);
  
  const comparisons: DEXYield[] = [];
  
  for (const orcaPool of orcaPools) {
    const yield_ = await calculateOrcaYield(orcaPool);
    comparisons.push({
      dex: 'orca',
      pool: orcaPool.address,
      feeTier: orcaPool.feeTier,
      apr: yield_.apr,
      volume24h: yield_.volume24h,
      liquidity: yield_.liquidity
    });
  }
  
  for (const raydiumPool of raydiumPools) {
    const yield_ = await calculateRaydiumYield(raydiumPool);
    comparisons.push({
      dex: 'raydium',
      pool: raydiumPool.address,
      feeTier: raydiumPool.feeRate,
      apr: yield_.apr,
      volume24h: yield_.volume24h,
      liquidity: yield_.liquidity
    });
  }
  
  for (const meteoraPool of meteoraPools) {
    const yield_ = await calculateMeteoraYield(meteoraPool);
    comparisons.push({
      dex: 'meteora',
      pool: meteoraPool.address,
      feeTier: meteoraPool.baseFee,
      apr: yield_.apr,
      volume24h: yield_.volume24h,
      liquidity: yield_.liquidity
    });
  }
  
  // Sort by APR
  comparisons.sort((a, b) => b.apr - a.apr);
  
  return {
    pair: `${tokenA}/${tokenB}`,
    comparisons,
    bestYield: comparisons[0],
    yieldSpread: comparisons.length > 1 
      ? ((comparisons[0].apr - comparisons[1].apr) / comparisons[1].apr) * 100 
      : 0
  };
}

async function calculateOrcaYield(pool: OrcaPool): Promise<YieldMetrics> {
  const feeRate = pool.feeTier / 10000;
  const volume24h = await getOrcaVolume24h(pool.address);
  const liquidity = pool.liquidity;
  
  const dailyFees = volume24h * feeRate;
  const apr = (dailyFees / liquidity) * 365 * 100;
  
  return {
    apr,
    volume24h,
    liquidity,
    dailyFees
  };
}
```

### Optimal Liquidity Distribution

```typescript
async function optimizeLiquidityDistribution(
  tokenA: string,
  tokenB: string,
  totalCapital: number,
  strategy: 'yield' | 'volume' | 'balanced'
): Promise<DistributionPlan> {
  const comparison = await compareYieldsAcrossDEX(tokenA, tokenB);
  
  let distribution: Map<string, number>;
  
  switch (strategy) {
    case 'yield':
      distribution = distributeByYield(comparison.comparisons, totalCapital);
      break;
    case 'volume':
      distribution = distributeByVolume(comparison.comparisons, totalCapital);
      break;
    case 'balanced':
      distribution = distributeBalanced(comparison.comparisons, totalCapital);
      break;
  }
  
  return {
    pair: comparison.pair,
    totalCapital,
    strategy,
    distribution: Object.fromEntries(distribution),
    expectedAPR: calculateExpectedAPR(comparison.comparisons, distribution)
  };
}

function distributeByYield(comparisons: DEXYield[], totalCapital: number): Map<string, number> {
  const distribution = new Map<string, number>();
  
  // Put all capital in highest yielding pool
  const best = comparisons[0];
  distribution.set(best.pool, totalCapital);
  
  return distribution;
}

function distributeByVolume(comparisons: DEXYield[], totalCapital: number): Map<string, number> {
  const distribution = new Map<string, number>();
  
  // Distribute proportionally to volume
  const totalVolume = comparisons.reduce((sum, c) => sum + c.volume24h, 0);
  
  for (const comp of comparisons) {
    const share = comp.volume24h / totalVolume;
    const amount = totalCapital * share;
    distribution.set(comp.pool, amount);
  }
  
  return distribution;
}

function distributeBalanced(comparisons: DEXYield[], totalCapital: number): Map<string, number> {
  const distribution = new Map<string, number>();
  
  // Equal distribution across top 3 pools
  const topPools = comparisons.slice(0, 3);
  const amountPerPool = totalCapital / topPools.length;
  
  for (const pool of topPools) {
    distribution.set(pool.pool, amountPerPool);
  }
  
  return distribution;
}
```

## Cross-DEX Liquidity Movement

### Execute Cross-DEX Rebalance

```typescript
async function executeCrossDEXRebalance(
  fromPosition: CLMMPosition,
  toDEX: 'orca' | 'raydium' | 'meteora',
  amount: number,
  wallet: Keypair
): Promise<CrossDEXResult> {
  // Step 1: Remove liquidity from source position
  const removeResult = await removeLiquidity(fromPosition, amount, wallet);
  
  // Step 2: Swap tokens if needed (different DEXes may use different token addresses)
  const swapResult = await swapTokensForDEX(removeResult.tokens, toDEX, wallet);
  
  // Step 3: Add liquidity to target DEX
  const addResult = await addLiquidityToDEX(swapResult.tokens, toDEX, wallet);
  
  return {
    success: true,
    fromDEX: fromPosition.dex,
    toDEX,
    amountMoved: amount,
    transactionCost: removeResult.cost + swapResult.cost + addResult.cost,
    signatures: [
      removeResult.signature,
      swapResult.signature,
      addResult.signature
    ]
  };
}
```

### Batch Cross-DEX Moves

```typescript
async function batchCrossDEXMoves(
  moves: CrossDEXMove[],
  wallet: Keypair
): Promise<BatchResult> {
  const results: CrossDEXResult[] = [];
  
  for (const move of moves) {
    try {
      const result = await executeCrossDEXRebalance(
        move.fromPosition,
        move.toDEX,
        move.amount,
        wallet
      );
      results.push(result);
    } catch (error) {
      results.push({
        success: false,
        error: error.message,
        fromDEX: move.fromPosition.dex,
        toDEX: move.toDEX
      });
    }
  }
  
  return {
    success: true,
    results,
    totalAmountMoved: results
      .filter(r => r.success)
      .reduce((sum, r) => sum + r.amountMoved, 0)
  };
}
```

## Arbitrage Opportunities

### Detect Arbitrage

```typescript
async function detectArbitrage(
  tokenA: string,
  tokenB: string
): Promise<ArbitrageOpportunity[]> {
  const opportunities: ArbitrageOpportunity[] = [];
  
  const orcaPools = await findOrcaPools(tokenA, tokenB);
  const raydiumPools = await findRaydiumPools(tokenA, tokenB);
  const meteoraPools = await findMeteoraPools(tokenA, tokenB);
  
  // Compare all pairs of pools
  const allPools = [
    ...orcaPools.map(p => ({ ...p, dex: 'orca' })),
    ...raydiumPools.map(p => ({ ...p, dex: 'raydium' })),
    ...meteoraPools.map(p => ({ ...p, dex: 'meteora' }))
  ];
  
  for (let i = 0; i < allPools.length; i++) {
    for (let j = i + 1; j < allPools.length; j++) {
      const poolA = allPools[i];
      const poolB = allPools[j];
      
      if (poolA.dex === poolB.dex) continue;
      
      const priceA = await getPoolPrice(poolA);
      const priceB = await getPoolPrice(poolB);
      
      const priceDiff = Math.abs(priceA - priceB) / Math.min(priceA, priceB);
      
      // If price difference > 0.5% (50 basis points), potential arbitrage
      if (priceDiff > 0.005) {
        const profitEstimate = await estimateArbitrageProfit(
          poolA,
          poolB,
          priceA,
          priceB,
          1000 // Test with $1000
        );
        
        if (profitEstimate.netProfit > 10) { // Must be > $10 profit
          opportunities.push({
            poolA: { dex: poolA.dex, address: poolA.address, price: priceA },
            poolB: { dex: poolB.dex, address: poolB.address, price: priceB },
            priceDiff: priceDiff * 100,
            estimatedProfit: profitEstimate.netProfit,
            estimatedGas: profitEstimate.gasCost,
            recommended: profitEstimate.netProfit > profitEstimate.gasCost * 3
          });
        }
      }
    }
  }
  
  // Sort by profit
  opportunities.sort((a, b) => b.estimatedProfit - a.estimatedProfit);
  
  return opportunities;
}

async function estimateArbitrageProfit(
  poolA: any,
  poolB: any,
  priceA: number,
  priceB: number,
  testAmount: number
): Promise<ArbitrageEstimate> {
  // Simulate swap on pool A
  const swapA = await simulateSwap(poolA, testAmount, 'tokenA');
  
  // Swap result on pool B
  const swapB = await simulateSwap(poolB, swapA.amountOut, 'tokenB');
  
  const grossProfit = swapB.amountOut - testAmount;
  const gasCost = await estimateArbitrageGasCost();
  
  return {
    grossProfit,
    gasCost,
    netProfit: grossProfit - gasCost
  };
}
```

### Execute Arbitrage

```typescript
async function executeArbitrage(
  opportunity: ArbitrageOpportunity,
  amount: number,
  wallet: Keypair
): Promise<ArbitrageResult> {
  // Build flash loan transaction (if supported)
  // Or use own capital
  
  const tx = await buildArbitrageTransaction(opportunity, amount, wallet);
  
  const signedTx = await wallet.signTransaction(tx);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  const profit = await calculateActualProfit(signature);
  
  return {
    success: true,
    signature,
    profit,
    gasCost: opportunity.estimatedGas
  };
}
```

## DEX Selection Heuristics

### Choose Best DEX for New Position

```typescript
async function selectBestDEX(
  tokenA: string,
  tokenB: string,
  capital: number,
  preferences: DEXPreferences
): Promise<DEXRecommendation> {
  const comparison = await compareYieldsAcrossDEX(tokenA, tokenB);
  
  let scores: Map<string, number> = new Map();
  
  for (const comp of comparison.comparisons) {
    let score = 0;
    
    // Yield score (40% weight)
    score += (comp.apr / 100) * 40;
    
    // Volume score (30% weight)
    const volumeScore = Math.min(comp.volume24h / 1000000, 1) * 30;
    score += volumeScore;
    
    // Liquidity score (20% weight)
    const liquidityScore = Math.min(comp.liquidity / 1000000, 1) * 20;
    score += liquidityScore;
    
    // User preference (10% weight)
    if (preferences.preferredDEX === comp.dex) {
      score += 10;
    }
    
    scores.set(comp.pool, score);
  }
  
  // Find highest score
  let bestPool = comparison.comparisons[0];
  let bestScore = 0;
  
  for (const [pool, score] of scores.entries()) {
    if (score > bestScore) {
      bestScore = score;
      bestPool = comparison.comparisons.find(c => c.pool === pool)!;
    }
  }
  
  return {
    recommendedDEX: bestPool.dex,
    recommendedPool: bestPool.pool,
    expectedAPR: bestPool.apr,
    score: bestScore,
    reasoning: `Selected ${bestPool.dex} based on yield (${bestPool.apr.toFixed(2)}% APR), volume ($${(bestPool.volume24h / 1000).toFixed(0)}k), and liquidity ($${(bestPool.liquidity / 1000).toFixed(0)}k)`
  };
}

interface DEXPreferences {
  preferredDEX?: 'orca' | 'raydium' | 'meteora';
  riskTolerance: 'low' | 'medium' | 'high';
  timeHorizon: 'short' | 'medium' | 'long';
}
```

## Risk Assessment

### Cross-DEX Risk Analysis

```typescript
async function assessCrossDEXRisk(
  fromPosition: CLMMPosition,
  toDEX: 'orca' | 'raydium' | 'meteora'
): Promise<RiskAssessment> {
  const risks: Risk[] = [];
  
  // Risk 1: Smart contract risk
  const contractRisk = assessContractRisk(toDEX);
  risks.push(contractRisk);
  
  // Risk 2: Slippage risk
  const slippageRisk = await assessSlippageRisk(fromPosition, toDEX);
  risks.push(slippageRisk);
  
  // Risk 3: Price impact risk
  const priceImpactRisk = await assessPriceImpactRisk(fromPosition, toDEX);
  risks.push(priceImpactRisk);
  
  // Risk 4: Gas cost risk
  const gasRisk = await assessGasRisk(fromPosition, toDEX);
  risks.push(gasRisk);
  
  // Risk 5: Liquidity risk
  const liquidityRisk = await assessLiquidityRisk(toDEX);
  risks.push(liquidityRisk);
  
  const overallRisk = risks.reduce((sum, r) => sum + r.score, 0) / risks.length;
  
  return {
    overallRisk,
    risks,
    recommendation: overallRisk < 0.3 ? 'safe' : overallRisk < 0.6 ? 'moderate' : 'high'
  };
}

function assessContractRisk(dex: string): Risk {
  const riskScores = {
    orca: 0.1,      // Low risk - mature, audited
    raydium: 0.2,    // Low-medium risk - audited but newer
    meteora: 0.25    // Medium risk - newer, less battle-tested
  };
  
  return {
    type: 'contract',
    score: riskScores[dex as keyof typeof riskScores],
    description: `Smart contract risk for ${dex}`
  };
}
```

## Best Practices

1. **Compare before moving** - always compare yields across DEXes
2. **Consider transaction costs** - cross-DEX moves can be expensive
3. **Test with small amounts** - before executing large moves
4. **Monitor for arbitrage** - but be careful of MEV bots
5. **Diversify when appropriate** - don't concentrate all liquidity in one DEX
6. **Consider lock-up periods** - some positions may have restrictions
7. **Watch for fee differences** - different DEXes have different fee structures
8. **Account for slippage** - especially for large moves

## Integration with Rebalancing

Cross-DEX strategies integrate with rebalancing:

```typescript
async function suggestCrossDEXRebalance(
  position: CLMMPosition
): Promise<RebalanceSuggestion | null> {
  const comparison = await compareYieldsAcrossDEX(
    position.pool.tokenA.symbol,
    position.pool.tokenB.symbol
  );
  
  const currentDEX = position.dex;
  const bestDEX = comparison.bestYield.dex;
  
  if (bestDEX !== currentDEX && comparison.yieldSpread > 0.5) {
    return {
      strategy: 'cross-dex',
      newDEX: bestDEX,
      reason: `${bestDEX} offers ${comparison.yieldSpread.toFixed(2)}% higher yield`,
      expectedBenefit: comparison.yieldSpread / 100 * position.liquidity.valueUsd,
      transactionCost: await estimateCrossDEXTxCost(position, bestDEX),
      recommended: true
    };
  }
  
  return null;
}
```
