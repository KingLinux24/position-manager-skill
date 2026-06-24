# Impermanent Loss Analysis

## Overview

Impermanent loss (IL) is the difference between holding tokens in an AMM vs. holding them in a wallet. For CLMMs, IL is amplified when positions go out of range. This module provides real-time IL calculation, historical tracking, and IL vs. fee analysis.

## IL Calculation Formula

### Standard CLMM IL Formula

For a position with token amounts `x` and `y` at current price `P`:

```
IL = (Current Value - HODL Value) / HODL Value

Where:
Current Value = x * P + y
HODL Value = (x_initial + x_fees) * P + (y_initial + y_fees)
```

### Implementation

```typescript
import { calculateImpermanentLoss } from './il-calculator';

function calculateIL(position: CLMMPosition, initialDeposit: Deposit): ILResult {
  const currentPrice = position.range.currentPrice;
  
  // Current position value
  const currentValue = position.liquidity.tokenA * currentPrice + position.liquidity.tokenB;
  
  // HODL value (what you'd have if you just held)
  const hodlValue = (initialDeposit.tokenA + position.fees.tokenA) * currentPrice 
                  + (initialDeposit.tokenB + position.fees.tokenB);
  
  const il = (currentValue - hodlValue) / hodlValue;
  
  return {
    percentage: il * 100,
    absolute: currentValue - hodlValue,
    currentValue,
    hodlValue
  };
}
```

### DEX-Specific IL Calculations

#### Orca Whirlpools

```typescript
import { PriceMath } from '@orca-so/whirlpools-sdk';

function calculateOrcaIL(position: OrcaPosition, initialDeposit: Deposit): ILResult {
  const whirlpool = position.whirlpool;
  const currentTick = whirlpool.tickCurrentIndex;
  
  // Calculate token amounts at current tick
  const { amountA, amountB } = PriceMath.getAmountsForLiquidity(
    currentTick,
    position.tickLower,
    position.tickUpper,
    position.liquidity
  );
  
  const currentPrice = PriceMath.tickToPrice(
    whirlpool.tokenA,
    whirlpool.tokenB,
    currentTick
  ).toNumber();
  
  return calculateIL(
    { liquidity: { tokenA: amountA, tokenB: amountB }, range: { currentPrice } },
    initialDeposit
  );
}
```

#### Raydium CLMM

```typescript
function calculateRaydiumIL(position: RaydiumPosition, initialDeposit: Deposit): ILResult {
  const pool = position.pool;
  const currentPrice = pool.currentPrice;
  
  // Raydium uses similar tick-based math
  const { amountA, amountB } = calculateAmountsFromLiquidity(
    position.liquidity,
    position.tickLower,
    position.tickUpper,
    pool.currentTick
  );
  
  return calculateIL(
    { liquidity: { tokenA: amountA, tokenB: amountB }, range: { currentPrice } },
    initialDeposit
  );
}
```

#### Meteora DLMM

```typescript
function calculateMeteoraIL(position: MeteoraPosition, initialDeposit: Deposit): ILResult {
  const lbPair = position.lbPair;
  const activeBin = position.activeBin;
  
  // Meteora uses bin-based pricing
  let totalAmountA = 0;
  let totalAmountB = 0;
  
  // Sum up amounts across all bins in position
  for (const bin of position.bins) {
    const binPrice = lbPair.binIdToPrice(bin.id);
    if (binPrice <= activeBin.price) {
      totalAmountB += bin.amount;
    } else {
      totalAmountA += bin.amount * binPrice;
    }
  }
  
  const currentPrice = activeBin.price;
  
  return calculateIL(
    { liquidity: { tokenA: totalAmountA, tokenB: totalAmountB }, range: { currentPrice } },
    initialDeposit
  );
}
```

## Real-Time IL Tracking

### Continuous Monitoring

```typescript
import { ILTracker } from './il-tracker';

const ilTracker = new ILTracker({
  positionTracker,
  database: dbConnection
});

// Subscribe to IL updates
ilTracker.subscribe((ilUpdate) => {
  console.log(`Position ${ilUpdate.positionId} IL: ${ilUpdate.percentage.toFixed(2)}%`);
  console.log(`  Current value: $${ilUpdate.currentValue.toFixed(2)}`);
  console.log(`  HODL value: $${ilUpdate.hodlValue.toFixed(2)}`);
  
  // Check if IL exceeds threshold
  if (ilUpdate.percentage > 5) {
    alertEngine.trigger('high-il', ilUpdate);
  }
});
```

### IL History Storage

```typescript
// Store IL snapshot
await ilTracker.recordILSnapshot({
  positionId: position.id,
  percentage: ilResult.percentage,
  absolute: ilResult.absolute,
  currentValue: ilResult.currentValue,
  hodlValue: ilResult.hodlValue,
  timestamp: Date.now()
});
```

## IL vs. Fee Analysis

### Net Return Calculation

```typescript
function calculateNetReturn(position: CLMMPosition, initialDeposit: Deposit): NetReturn {
  const il = calculateIL(position, initialDeposit);
  const feesEarned = position.fees.valueUsd;
  
  const netReturn = feesEarned + il.absolute; // IL is negative when loss
  
  return {
    feesEarned,
    impermanentLoss: il.absolute,
    netReturn,
    netReturnPercentage: (netReturn / initialDeposit.valueUsd) * 100,
    breakEven: feesEarned >= Math.abs(il.absolute)
  };
}
```

### Historical IL vs. Fees

```typescript
const history = await ilTracker.getILHistory(positionId, {
  from: Date.now() - 86400000 * 30, // Last 30 days
  to: Date.now()
});

// Calculate cumulative IL vs. fees
let cumulativeIL = 0;
let cumulativeFees = 0;

for (const snapshot of history) {
  cumulativeIL += snapshot.percentage;
  cumulativeFees += snapshot.feesEarned;
}

console.log(`30-day cumulative IL: ${cumulativeIL.toFixed(2)}%`);
console.log(`30-day total fees: $${cumulativeFees.toFixed(2)}`);
console.log(`Net: $${(cumulativeFees - cumulativeIL * initialDeposit.valueUsd / 100).toFixed(2)}`);
```

### Fee-Adjusted IL

```typescript
function calculateFeeAdjustedIL(position: CLMMPosition, initialDeposit: Deposit): number {
  const il = calculateIL(position, initialDeposit);
  const feesEarned = position.fees.valueUsd;
  
  // IL as percentage of position value, adjusted for fees
  const feeAdjustedIL = ((il.absolute - feesEarned) / initialDeposit.valueUsd) * 100;
  
  return feeAdjustedIL;
}
```

## IL Risk Assessment

### Position Risk Score

```typescript
function calculateILRisk(position: CLMMPosition, historicalData: ILHistory[]): RiskScore {
  const currentIL = calculateIL(position);
  const avgIL = historicalData.reduce((sum, h) => sum + h.percentage, 0) / historicalData.length;
  const maxIL = Math.max(...historicalData.map(h => h.percentage));
  const ilVolatility = calculateStandardDeviation(historicalData.map(h => h.percentage));
  
  // Risk factors
  const rangeNarrowness = (position.range.upperPrice - position.range.lowerPrice) / position.range.currentPrice;
  const outOfRangeRisk = 1 - (position.range.currentPrice - position.range.lowerPrice) / (position.range.upperPrice - position.range.lowerPrice);
  
  // Calculate risk score (0-100)
  const riskScore = (
    Math.abs(currentIL.percentage) * 2 +
    Math.abs(avgIL) +
    Math.abs(maxIL) * 0.5 +
    ilVolatility * 10 +
    (1 - rangeNarrowness) * 20 +
    outOfRangeRisk * 30
  );
  
  return {
    score: Math.min(100, Math.max(0, riskScore)),
    factors: {
      currentIL: currentIL.percentage,
      avgIL,
      maxIL,
      ilVolatility,
      rangeNarrowness,
      outOfRangeRisk
    },
    recommendation: getRiskRecommendation(riskScore)
  };
}

function getRiskRecommendation(score: number): string {
  if (score < 20) return 'Low risk - position is healthy';
  if (score < 40) return 'Moderate risk - monitor closely';
  if (score < 60) return 'High risk - consider rebalancing';
  return 'Very high risk - rebalance or close position';
}
```

## IL Alerts

### Threshold-Based Alerts

```typescript
// Configure IL thresholds
const ilThresholds = {
  warning: 5,      // Alert at 5% IL
  critical: 10,    // Critical alert at 10% IL
  extreme: 20      // Extreme alert at 20% IL
};

ilTracker.on('il-exceeded', (alert) => {
  const { positionId, percentage, threshold } = alert;
  
  let severity = 'info';
  if (percentage >= ilThresholds.extreme) severity = 'extreme';
  else if (percentage >= ilThresholds.critical) severity = 'critical';
  else if (percentage >= ilThresholds.warning) severity = 'warning';
  
  alertEngine.send({
    type: 'impermanent-loss',
    severity,
    positionId,
    message: `IL exceeded ${threshold}% threshold: ${percentage.toFixed(2)}%`,
    data: alert
  });
});
```

### Trend-Based Alerts

```typescript
// Alert if IL is consistently increasing
ilTracker.on('il-trend', (trend) => {
  if (trend.direction === 'increasing' && trend.consecutivePeriods >= 3) {
    alertEngine.send({
      type: 'il-trend',
      severity: 'warning',
      positionId: trend.positionId,
      message: `IL has been increasing for ${trend.consecutivePeriods} consecutive periods`,
      data: trend
    });
  }
});
```

## IL Mitigation Strategies

### Range Widening

When IL is high due to narrow ranges:

```typescript
function suggestRangeWidening(position: CLMMPosition, volatility: number): RangeSuggestion {
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  const suggestedWidth = currentWidth * (1 + volatility * 2); // Adjust based on volatility
  
  return {
    newLowerPrice: position.range.currentPrice - suggestedWidth / 2,
    newUpperPrice: position.range.currentPrice + suggestedWidth / 2,
    expectedILReduction: estimateILReduction(position, suggestedWidth),
    capitalEfficiencyImpact: estimateCapitalEfficiencyLoss(position, suggestedWidth)
  };
}
```

### Rebalancing Timing

```typescript
function suggestRebalanceTiming(position: CLMMPosition, historicalData: ILHistory[]): TimingSuggestion {
  const currentIL = calculateIL(position);
  const feeRate = calculateFeeRate(position);
  
  // Rebalance if IL > fees for consecutive periods
  const consecutiveLossPeriods = countConsecutiveLossPeriods(historicalData);
  
  if (consecutiveLossPeriods >= 3 && currentIL.percentage > 5) {
    return {
      action: 'rebalance',
      reason: 'IL has exceeded fee earnings for 3+ consecutive periods',
      urgency: 'high',
      expectedBenefit: currentIL.absolute - (feeRate.perDay * 3)
    };
  }
  
  return {
    action: 'hold',
    reason: 'Fees are offsetting IL',
    urgency: 'low'
  };
}
```

## Database Schema for IL Tracking

```sql
CREATE TABLE il_snapshots (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  percentage NUMERIC(10, 4) NOT NULL,
  absolute NUMERIC(30, 18) NOT NULL,
  current_value NUMERIC(30, 18) NOT NULL,
  hodl_value NUMERIC(30, 18) NOT NULL,
  fees_earned NUMERIC(30, 18) DEFAULT 0,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_il_position ON il_snapshots(position_id);
CREATE INDEX idx_il_timestamp ON il_snapshots(timestamp);

CREATE TABLE il_alerts (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  threshold NUMERIC(10, 4) NOT NULL,
  actual_percentage NUMERIC(10, 4) NOT NULL,
  severity VARCHAR(20) NOT NULL,
  acknowledged BOOLEAN DEFAULT FALSE,
  timestamp TIMESTAMP DEFAULT NOW()
);
```

## Best Practices

1. **Track IL from position creation** - need initial deposit values for accurate calculation
2. **Use multiple price sources** - cross-check prices to avoid calculation errors
3. **Consider fee earnings** - IL alone doesn't tell the full story
4. **Monitor IL trends** - increasing IL trend is more concerning than absolute value
5. **Account for volatility** - high volatility pairs naturally have higher IL
6. **Set appropriate thresholds** - stable pairs can have tighter IL thresholds than volatile pairs
7. **Regular rebalancing** - proactive rebalancing reduces IL accumulation
8. **Consider opportunity cost** - compare IL vs. alternative yield strategies

## Integration with Rebalancing

IL analysis feeds into rebalancing decisions:

```typescript
const ilAnalysis = await ilTracker.analyze(positionId);
const riskScore = calculateILRisk(position, ilAnalysis.history);

if (riskScore.score > 60) {
  const rebalanceSuggestion = await rebalanceAdvisor.generateSuggestion(positionId, {
    reason: 'high-il-risk',
    currentIL: ilAnalysis.current.percentage,
    riskScore: riskScore.score
  });
  
  console.log('Rebalance suggestion:', rebalanceSuggestion);
}
```
