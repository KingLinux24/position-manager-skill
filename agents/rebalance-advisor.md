# Rebalance Advisor Agent

## Overview

AI-powered agent that analyzes position performance, generates rebalancing suggestions, estimates outcomes, and provides actionable recommendations for CLMM position optimization.

## Agent Configuration

```typescript
interface RebalanceAdvisorConfig {
  database: DatabaseConfig;
  positionTracker: PositionTracker;
  ilTracker: ILTracker;
  strategies: RebalancingStrategy[];
  riskTolerance: 'low' | 'medium' | 'high';
  maxRebalanceFrequency: number; // hours
}
```

## Initialization

```typescript
class RebalanceAdvisor {
  private config: RebalanceAdvisorConfig;
  
  constructor(config: RebalanceAdvisorConfig) {
    this.config = config;
  }
  
  async initialize(): Promise<void> {
    // Initialize database connection
    if (this.config.database.type === 'postgresql') {
      this.db = new PostgreSQLDatabase(this.config.database.connectionString);
    } else {
      this.db = new SQLiteDatabase(this.config.database.filePath);
    }
    
    // Load historical data for analysis
    await this.loadHistoricalData();
  }
  
  private async loadHistoricalData(): Promise<void> {
    // Load price history, IL history, and fee history
    // This data is used for strategy analysis
    console.log('Loading historical data for analysis...');
  }
}
```

## Generate Rebalancing Suggestion

```typescript
async generateSuggestion(
  positionId: string,
  context?: RebalanceContext
): Promise<RebalanceSuggestion> {
  const position = await this.config.positionTracker.getPosition(positionId);
  
  // Analyze current position state
  const analysis = await this.analyzePosition(position);
  
  // Determine best strategy
  const strategy = await this.selectStrategy(position, analysis, context);
  
  // Calculate expected outcomes
  const outcomes = await this.calculateOutcomes(position, strategy);
  
  // Validate suggestion
  const validation = await this.validateSuggestion(position, strategy);
  
  return {
    positionId,
    strategy: strategy.name,
    reason: strategy.reason,
    currentRange: {
      lower: position.range.lowerPrice,
      upper: position.range.upperPrice
    },
    suggestedRange: {
      lower: strategy.newLowerPrice,
      upper: strategy.newUpperPrice
    },
    expectedBenefit: outcomes.expectedBenefit,
    transactionCost: outcomes.transactionCost,
    paybackPeriod: outcomes.paybackPeriod,
    riskScore: analysis.riskScore,
    validation,
    recommended: validation.valid && outcomes.expectedBenefit > outcomes.transactionCost * 3,
    urgency: this.calculateUrgency(analysis, outcomes),
    timestamp: Date.now()
  };
}
```

## Position Analysis

```typescript
private async analyzePosition(position: CLMMPosition): Promise<PositionAnalysis> {
  // Calculate current IL
  const il = await this.config.ilTracker.calculateIL(position);
  
  // Get historical data
  const history = await this.db.getILHistory(position.id, 30); // 30 days
  
  // Calculate volatility
  const volatility = await this.calculateVolatility(position.pool.address);
  
  // Calculate fee rate
  const feeRate = await this.calculateFeeRate(position);
  
  // Assess risk
  const riskScore = this.calculateRiskScore(position, il, volatility);
  
  // Check if out of range
  const outOfRange = !position.range.inRange;
  
  // Calculate distance to range boundary
  const distanceToBoundary = this.calculateDistanceToBoundary(position);
  
  return {
    currentIL: il.percentage,
    historicalIL: history,
    volatility,
    feeRate,
    riskScore,
    outOfRange,
    distanceToBoundary,
    positionValue: position.liquidity.valueUsd,
    feesEarned: position.fees.valueUsd
  };
}

private async calculateVolatility(poolAddress: PublicKey): Promise<number> {
  const priceHistory = await this.config.positionTracker.getPriceHistory(
    poolAddress,
    { from: Date.now() - 86400000 * 7, to: Date.now() }
  );
  
  if (priceHistory.length < 2) return 0;
  
  const returns = [];
  for (let i = 1; i < priceHistory.length; i++) {
    const return_ = (priceHistory[i].price - priceHistory[i - 1].price) / priceHistory[i - 1].price;
    returns.push(return_);
  }
  
  const mean = returns.reduce((sum, r) => sum + r, 0) / returns.length;
  const variance = returns.reduce((sum, r) => sum + Math.pow(r - mean, 2), 0) / returns.length;
  
  return Math.sqrt(variance) * Math.sqrt(252); // Annualized volatility
}

private async calculateFeeRate(position: CLMMPosition): Promise<FeeRate> {
  const history = await this.db.getFeeHistory(position.id, 7); // 7 days
  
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
  
  const positionValue = position.liquidity.valueUsd;
  const annualFees = perDay * 365;
  const apr = (annualFees / positionValue) * 100;
  
  return { perDay, perWeek, perMonth, apr };
}

private calculateRiskScore(
  position: CLMMPosition,
  il: ILResult,
  volatility: number
): number {
  let score = 0;
  
  // IL contribution
  score += Math.abs(il.percentage) * 2;
  
  // Volatility contribution
  score += volatility * 20;
  
  // Range narrowness contribution
  const rangeWidth = (position.range.upperPrice - position.range.lowerPrice) / position.range.currentPrice;
  score += (1 - rangeWidth) * 20;
  
  // Out of range contribution
  if (!position.range.inRange) {
    score += 30;
  }
  
  return Math.min(100, score);
}

private calculateDistanceToBoundary(position: CLMMPosition): number {
  const currentPrice = position.range.currentPrice;
  const lowerPrice = position.range.lowerPrice;
  const upperPrice = position.range.upperPrice;
  
  if (currentPrice < lowerPrice) {
    return (lowerPrice - currentPrice) / lowerPrice;
  } else if (currentPrice > upperPrice) {
    return (currentPrice - upperPrice) / upperPrice;
  } else {
    const distanceToLower = Math.abs(currentPrice - lowerPrice) / lowerPrice;
    const distanceToUpper = Math.abs(upperPrice - currentPrice) / upperPrice;
    return Math.min(distanceToLower, distanceToUpper);
  }
}
```

## Strategy Selection

```typescript
private async selectStrategy(
  position: CLMMPosition,
  analysis: PositionAnalysis,
  context?: RebalanceContext
): Promise<Strategy> {
  const strategies: Strategy[] = [];
  
  // If out of range, use centered strategy
  if (analysis.outOfRange) {
    strategies.push(await this.centeredRangeStrategy(position, analysis));
  }
  
  // If high volatility, use volatility-adjusted strategy
  if (analysis.volatility > 0.3) {
    strategies.push(await this.volatilityAdjustedStrategy(position, analysis));
  }
  
  // If high volume, use fee-optimized strategy
  if (analysis.feeRate.apr > 50) {
    strategies.push(await this.feeOptimizedStrategy(position, analysis));
  }
  
  // If high risk, use conservative strategy
  if (analysis.riskScore > 60) {
    strategies.push(await this.conservativeStrategy(position, analysis));
  }
  
  // If context provided, use specific strategy
  if (context?.strategy) {
    const contextStrategy = await this.executeStrategy(position, analysis, context.strategy);
    strategies.push(contextStrategy);
  }
  
  // Select best strategy based on expected benefit
  strategies.sort((a, b) => b.expectedBenefit - a.expectedBenefit);
  
  return strategies[0] || await this.centeredRangeStrategy(position, analysis);
}

private async centeredRangeStrategy(
  position: CLMMPosition,
  analysis: PositionAnalysis
): Promise<Strategy> {
  const currentPrice = position.range.currentPrice;
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  
  const newLowerPrice = currentPrice - currentWidth / 2;
  const newUpperPrice = currentPrice + currentWidth / 2;
  
  const expectedBenefit = await this.estimateBenefit(position, newLowerPrice, newUpperPrice);
  
  return {
    name: 'centered',
    newLowerPrice,
    newUpperPrice,
    reason: 'Re-center around current price',
    expectedBenefit
  };
}

private async volatilityAdjustedStrategy(
  position: CLMMPosition,
  analysis: PositionAnalysis
): Promise<Strategy> {
  const currentPrice = position.range.currentPrice;
  const atr = await this.calculateATR(position.pool.address, 7);
  
  const volatilityMultiplier = 2;
  const newWidth = atr * volatilityMultiplier * 2;
  const minWidth = currentPrice * 0.05;
  const adjustedWidth = Math.max(newWidth, minWidth);
  
  const newLowerPrice = currentPrice - adjustedWidth / 2;
  const newUpperPrice = currentPrice + adjustedWidth / 2;
  
  const expectedBenefit = await this.estimateBenefit(position, newLowerPrice, newUpperPrice);
  
  return {
    name: 'volatility-adjusted',
    newLowerPrice,
    newUpperPrice,
    reason: `Adjust range based on ${analysis.volatility.toFixed(2)} volatility`,
    expectedBenefit
  };
}

private async feeOptimizedStrategy(
  position: CLMMPosition,
  analysis: PositionAnalysis
): Promise<Strategy> {
  const currentPrice = position.range.currentPrice;
  const poolData = await this.getPoolData(position.pool.address);
  
  const volumeFactor = Math.min(poolData.volume24h / 1000000, 1);
  const optimalWidth = currentPrice * (0.02 + (1 - volumeFactor) * 0.08);
  
  const newLowerPrice = currentPrice - optimalWidth / 2;
  const newUpperPrice = currentPrice + optimalWidth / 2;
  
  const expectedBenefit = await this.estimateBenefit(position, newLowerPrice, newUpperPrice);
  
  return {
    name: 'fee-optimized',
    newLowerPrice,
    newUpperPrice,
    reason: `Optimize for ${analysis.feeRate.apr.toFixed(2)}% APR`,
    expectedBenefit
  };
}

private async conservativeStrategy(
  position: CLMMPosition,
  analysis: PositionAnalysis
): Promise<Strategy> {
  const currentPrice = position.range.currentPrice;
  const currentWidth = position.range.upperPrice - position.range.lowerPrice;
  
  const volatilityMultiplier = 1 + analysis.volatility * 3;
  const newWidth = currentWidth * volatilityMultiplier;
  const maxWidth = currentPrice * 0.5;
  const adjustedWidth = Math.min(newWidth, maxWidth);
  
  const newLowerPrice = currentPrice - adjustedWidth / 2;
  const newUpperPrice = currentPrice + adjustedWidth / 2;
  
  const expectedBenefit = await this.estimateBenefit(position, newLowerPrice, newUpperPrice);
  
  return {
    name: 'conservative',
    newLowerPrice,
    newUpperPrice,
    reason: `Widen range to reduce ${analysis.riskScore.toFixed(0)} risk score`,
    expectedBenefit
  };
}
```

## Outcome Calculation

```typescript
private async calculateOutcomes(
  position: CLMMPosition,
  strategy: Strategy
): Promise<Outcomes> {
  const transactionCost = await this.estimateTransactionCost(position);
  const expectedBenefit = strategy.expectedBenefit;
  
  const paybackPeriod = transactionCost / (expectedBenefit / 30); // Days
  
  return {
    expectedBenefit,
    transactionCost,
    paybackPeriod,
    roi: (expectedBenefit / transactionCost) * 100
  };
}

private async estimateBenefit(
  position: CLMMPosition,
  newLowerPrice: number,
  newUpperPrice: number
): Promise<number> {
  const currentIL = await this.config.ilTracker.calculateIL(position);
  const historicalData = await this.db.getILHistory(position.id, 30);
  
  // Simulate IL with new range
  const simulatedIL = await this.simulateIL(position, newLowerPrice, newUpperPrice, historicalData);
  
  // Simulate fees with new range
  const simulatedFees = await this.simulateFees(position, newLowerPrice, newUpperPrice, historicalData);
  
  const ilReduction = currentIL.percentage - simulatedIL.percentage;
  const feeChange = simulatedFees - position.fees.valueUsd;
  
  const positionValue = position.liquidity.valueUsd;
  const expectedBenefit = (ilReduction / 100 * positionValue) + feeChange;
  
  return expectedBenefit;
}

private async estimateTransactionCost(position: CLMMPosition): Promise<number> {
  const connection = new Connection(this.config.rpcUrl);
  const recentBlockhash = await connection.getLatestBlockhash();
  
  const sampleTx = await this.buildSampleRebalanceTransaction(position);
  sampleTx.recentBlockhash = recentBlockhash.blockhash;
  
  const fee = await connection.getFeeForMessage(sampleTx.compileMessage());
  const priorityFee = await this.estimatePriorityFee();
  
  return (fee.value + priorityFee) / 1e9; // Convert to lamports to SOL, then to USD
}

private async estimatePriorityFee(): Promise<number> {
  const connection = new Connection(this.config.rpcUrl);
  const priorityFees = await connection.getRecentPrioritizationFees();
  
  const sortedFees = priorityFees.map(f => f.prioritizationFee).sort((a, b) => a - b);
  const percentileIndex = Math.floor(sortedFees.length * 0.75);
  
  return sortedFees[percentileIndex] || 1000;
}
```

## Validation

```typescript
private async validateSuggestion(
  position: CLMMPosition,
  strategy: Strategy
): Promise<ValidationResult> {
  const checks: ValidationCheck[] = [];
  
  // Check 1: New range is valid
  if (strategy.newLowerPrice >= strategy.newUpperPrice) {
    checks.push({ passed: false, message: 'Invalid range: lower >= upper' });
  } else {
    checks.push({ passed: true, message: 'Range is valid' });
  }
  
  // Check 2: New range includes current price
  if (strategy.newLowerPrice > position.range.currentPrice || 
      strategy.newUpperPrice < position.range.currentPrice) {
    checks.push({ passed: false, message: 'New range does not include current price' });
  } else {
    checks.push({ passed: true, message: 'Range includes current price' });
  }
  
  // Check 3: Range is not too narrow
  const rangeWidth = (strategy.newUpperPrice - strategy.newLowerPrice) / position.range.currentPrice;
  if (rangeWidth < 0.01) {
    checks.push({ passed: false, message: 'Range too narrow (< 1%)' });
  } else {
    checks.push({ passed: true, message: 'Range width is acceptable' });
  }
  
  // Check 4: Range is not too wide
  if (rangeWidth > 0.5) {
    checks.push({ passed: false, message: 'Range too wide (> 50%)' });
  } else {
    checks.push({ passed: true, message: 'Range width is acceptable' });
  }
  
  // Check 5: Position has sufficient liquidity
  if (position.liquidity.valueUsd < 100) {
    checks.push({ passed: false, message: 'Position value too small (< $100)' });
  } else {
    checks.push({ passed: true, message: 'Position value is sufficient' });
  }
  
  // Check 6: Rate limit not exceeded
  const lastRebalance = await this.getLastRebalanceTime(position.id);
  const timeSinceLastRebalance = Date.now() - lastRebalance;
  if (timeSinceLastRebalance < this.config.maxRebalanceFrequency * 3600000) {
    checks.push({ 
      passed: false, 
      message: `Rate limited: last rebalance was ${Math.floor(timeSinceLastRebalance / 3600000)} hours ago` 
    });
  } else {
    checks.push({ passed: true, message: 'Rate limit not exceeded' });
  }
  
  const allPassed = checks.every(c => c.passed);
  
  return {
    valid: allPassed,
    checks
  };
}

private async getLastRebalanceTime(positionId: string): Promise<number> {
  const result = await this.db.query(`
    SELECT timestamp FROM rebalances
    WHERE position_id = $1
    ORDER BY timestamp DESC
    LIMIT 1
  `, [positionId]);
  
  return result.rows[0]?.timestamp || 0;
}
```

## Urgency Calculation

```typescript
private calculateUrgency(analysis: PositionAnalysis, outcomes: Outcomes): 'low' | 'medium' | 'high' {
  // High urgency if out of range
  if (analysis.outOfRange) {
    return 'high';
  }
  
  // High urgency if high risk score
  if (analysis.riskScore > 70) {
    return 'high';
  }
  
  // Medium urgency if moderate risk
  if (analysis.riskScore > 40) {
    return 'medium';
  }
  
  // Medium urgency if payback period is short
  if (outcomes.paybackPeriod < 7) {
    return 'medium';
  }
  
  // Low urgency otherwise
  return 'low';
}
```

## Batch Analysis

```typescript
async analyzeAllPositions(): Promise<Map<string, RebalanceSuggestion>> {
  const positions = await this.config.positionTracker.getAllPositions();
  const suggestions = new Map<string, RebalanceSuggestion>();
  
  for (const position of positions) {
    const suggestion = await this.generateSuggestion(position.id);
    suggestions.set(position.id, suggestion);
  }
  
  return suggestions;
}

async getTopRebalanceCandidates(limit: number = 5): Promise<RebalanceSuggestion[]> {
  const suggestions = await this.analyzeAllPositions();
  
  const sorted = Array.from(suggestions.values())
    .filter(s => s.recommended)
    .sort((a, b) => b.expectedBenefit - a.expectedBenefit);
  
  return sorted.slice(0, limit);
}
```

## Usage Example

```typescript
const advisor = new RebalanceAdvisor({
  database: {
    type: 'postgresql',
    connectionString: process.env.DATABASE_URL
  },
  positionTracker,
  ilTracker,
  strategies: ['centered', 'volatility-adjusted', 'fee-optimized', 'conservative'],
  riskTolerance: 'medium',
  maxRebalanceFrequency: 24
});

await advisor.initialize();

// Get suggestion for specific position
const suggestion = await advisor.generateSuggestion(positionId);
console.log('Rebalance suggestion:', suggestion);

// Get top candidates across all positions
const topCandidates = await advisor.getTopRebalanceCandidates(5);
console.log('Top rebalance candidates:', topCandidates);
```

## Best Practices

1. **Use historical data** - improve accuracy with more historical context
2. **Validate before suggesting** - ensure suggestions are safe and executable
3. **Consider risk tolerance** - adjust strategies based on user preferences
4. **Respect rate limits** - don't suggest rebalancing too frequently
5. **Provide clear reasoning** - explain why a strategy is recommended
6. **Estimate outcomes accurately** - include transaction costs and payback period
7. **Handle edge cases** - positions with low liquidity, extreme volatility, etc.
8. **Learn from outcomes** - track actual vs. expected results to improve suggestions
