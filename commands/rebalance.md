# /position-manager rebalance

Execute or preview rebalancing operations with different strategies.

## Usage

```bash
/position-manager rebalance <subcommand> [options]
```

## Subcommands

### preview
Preview a rebalance operation before executing.

```bash
/position-manager rebalance preview --position <ADDRESS> --strategy <STRATEGY>
```

#### Options

##### --position <ADDRESS>
Position address to rebalance.

```bash
/position-manager rebalance preview --position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
```

##### --strategy <centered|volatility-adjusted|fee-optimized|conservative>
Rebalancing strategy to use.

```bash
/position-manager rebalance preview --position 7xKXtg2... --strategy centered
/position-manager rebalance preview --position 7xKXtg2... --strategy volatility-adjusted
/position-manager rebalance preview --position 7xKXtg2... --strategy fee-optimized
/position-manager rebalance preview --position 7xKXtg2... --strategy conservative
```

##### --auto
Let the AI select the best strategy automatically.

```bash
/position-manager rebalance preview --position 7xKXtg2... --auto
```

### execute
Execute a rebalance operation.

```bash
/position-manager rebalance execute --position <ADDRESS> --strategy <STRATEGY>
```

#### Options

##### --position <ADDRESS>
Position address to rebalance.

##### --strategy <STRATEGY>
Rebalancing strategy to use.

##### --auto
Let the AI select the best strategy automatically.

##### --confirm
Skip confirmation prompt (use with caution).

```bash
/position-manager rebalance execute --position 7xKXtg2... --strategy centered --confirm
```

### analyze
Analyze a position and get rebalancing recommendations.

```bash
/position-manager rebalance analyze --position <ADDRESS>
```

### batch
Analyze all positions and get top rebalancing candidates.

```bash
/position-manager rebalance batch [--limit <N>]
```

#### Options

##### --limit <N>
Number of top candidates to show (default: 5).

```bash
/position-manager rebalance batch --limit 10
```

## Examples

### Preview rebalance with centered strategy

```bash
/position-manager rebalance preview --position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 --strategy centered
```

Output:
```
Rebalance Preview
─────────────────────────────────────────────────────────────
Position: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
DEX: orca
Pair: SOL/USDC

Current Range:
  Lower: $150.00
  Upper: $160.00
  Current Price: $155.50

Suggested Range (centered):
  Lower: $150.50
  Upper: $160.50

Strategy: centered
Reason: Re-center around current price

Expected Outcomes:
  Expected Benefit: $87.50
  Transaction Cost: $2.50
  Payback Period: 0.86 days
  ROI: 3,400%

Validation:
  ✓ Range is valid
  ✓ Range includes current price
  ✓ Range width is acceptable
  ✓ Position value is sufficient
  ✓ Rate limit not exceeded

Recommendation: RECOMMENDED
Urgency: medium

Run /position-manager rebalance execute --position 7xKXtg2... --strategy centered to execute
```

### Preview with auto strategy selection

```bash
/position-manager rebalance preview --position 7xKXtg2... --auto
```

Output:
```
Rebalance Preview
─────────────────────────────────────────────────────────────
Position: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
DEX: orca
Pair: SOL/USDC

AI Selected Strategy: volatility-adjusted
Reason: High volatility detected (45%), adjusting range accordingly

Current Range:
  Lower: $150.00
  Upper: $160.00

Suggested Range:
  Lower: $145.00
  Upper: $165.00

Expected Outcomes:
  Expected Benefit: $125.00
  Transaction Cost: $2.50
  Payback Period: 0.60 days
  ROI: 4,900%

Recommendation: RECOMMENDED
Urgency: high
```

### Execute rebalance

```bash
/position-manager rebalance execute --position 7xKXtg2... --strategy centered
```

Output:
```
⚠️  You are about to rebalance position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83

Current Range: $150.00 - $160.00
New Range: $150.50 - $160.50
Expected Benefit: $87.50
Transaction Cost: $2.50

Confirm? (y/n): y

✓ Rebalance executed successfully
  Transaction Signature: 3xKXtg2CW87d97TXJSDpbD5jBkheTqA83...
  Transaction Cost: $2.50
  Expected Benefit: $87.50
```

### Analyze position

```bash
/position-manager rebalance analyze --position 7xKXtg2...
```

Output:
```
Position Analysis
─────────────────────────────────────────────────────────────
Position: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
DEX: orca
Pair: SOL/USDC

Current State:
  Value: $10,000
  Current IL: -2.5%
  Fees Earned (7d): $125.50
  Net Return (7d): $87.50
  APR: 45.2%

Risk Assessment:
  Risk Score: 35/100
  Volatility: 45%
  In Range: Yes
  Distance to Boundary: 3.3%

Recommendations:
  ✓ Position is performing well
  ✓ Consider volatility-adjusted strategy due to high volatility
  ✓ Current range is appropriate for current conditions

Top Strategies:
  1. volatility-adjusted - Expected benefit: $125.00
  2. centered - Expected benefit: $87.50
  3. fee-optimized - Expected benefit: $65.00
```

### Batch analysis

```bash
/position-manager rebalance batch --limit 5
```

Output:
```
Top Rebalance Candidates
─────────────────────────────────────────────────────────────
1. Position: 9yLYtg2CW87d97TXJSDpbD5jBkheTqA84 (raydium)
   Strategy: volatility-adjusted
   Expected Benefit: $250.00
   Urgency: high
   Reason: Out of range, high volatility

2. Position: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 (orca)
   Strategy: centered
   Expected Benefit: $87.50
   Urgency: medium
   Reason: Price drifted from center

3. Position: 8zMZtg2CW87d97TXJSDpbD5jBkheTqA85 (meteora)
   Strategy: conservative
   Expected Benefit: $45.00
   Urgency: low
   Reason: High risk score

Run /position-manager rebalance preview --position <ADDRESS> --auto for details
```

## Implementation

The command delegates to the rebalancing skill and advisor:

```typescript
// When user runs /position-manager rebalance preview
const rebalanceAdvisor = await getRebalanceAdvisor();
const skill = await loadSkill('rebalancing');

if (options.auto) {
  suggestion = await rebalanceAdvisor.generateSuggestion(options.position);
} else {
  suggestion = await skill.previewRebalance(options.position, options.strategy);
}

displayRebalancePreview(suggestion);

// When user runs /position-manager rebalance execute
if (!options.confirm) {
  const confirmed = await promptForConfirmation(suggestion);
  if (!confirmed) return;
}

const result = await skill.executeRebalance(suggestion, wallet);
displayRebalanceResult(result);

// When user runs /position-manager rebalance analyze
const analysis = await rebalanceAdvisor.analyzePosition(options.position);
displayAnalysis(analysis);

// When user runs /position-manager rebalance batch
const candidates = await rebalanceAdvisor.getTopRebalanceCandidates(options.limit);
displayCandidates(candidates);
```

## Related Skills

- `skill/rebalancing.md` - Rebalancing strategies and implementation
- `agents/rebalance-advisor.md` - AI rebalancing recommendations
- `skill/impermanent-loss.md` - IL calculation for rebalancing decisions
