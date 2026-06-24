# /position-manager claim

Claim and optionally reinvest fees across positions.

## Usage

```bash
/position-manager claim <subcommand> [options]
```

## Subcommands

### all
Claim all fees across all positions.

```bash
/position-manager claim all [--dex <orca|raydium|meteora>]
```

#### Options

##### --dex <orca|raydium|meteora>
Claim fees only for positions on a specific DEX.

```bash
/position-manager claim all --dex orca
/position-manager claim all --dex raydium
/position-manager claim all --dex meteora
```

### position
Claim fees for a specific position.

```bash
/position-manager claim position --position <ADDRESS> [--reinvest]
```

#### Options

##### --position <ADDRESS>
Position address to claim fees from.

```bash
/position-manager claim position --position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
```

##### --reinvest
Reinvest claimed fees back into the same position.

```bash
/position-manager claim position --position 7xKXtg2... --reinvest
```

### reinvest
Reinvest claimed fees across positions using a strategy.

```bash
/position-manager claim reinvest --strategy <proportional|highest-yield|balanced>
```

#### Options

##### --strategy <proportional|highest-yield|balanced>
Reinvestment strategy.

- `proportional`: Distribute fees proportionally to current position sizes
- `highest-yield`: Invest all fees in highest yielding position
- `balanced`: Distribute fees equally across positions

```bash
/position-manager claim reinvest --strategy proportional
/position-manager claim reinvest --strategy highest-yield
/position-manager claim reinvest --strategy balanced
```

### preview
Preview fee claiming without executing.

```bash
/position-manager claim preview [--position <ADDRESS>]
```

#### Options

##### --position <ADDRESS>
Preview fees for a specific position only.

```bash
/position-manager claim preview --position 7xKXtg2...
```

### timing
Get optimal claim timing recommendations.

```bash
/position-manager claim timing --position <ADDRESS>
```

#### Options

##### --position <ADDRESS>
Position to analyze.

```bash
/position-manager claim timing --position 7xKXtg2...
```

## Examples

### Claim all fees

```bash
/position-manager claim all
```

Output:
```
Claiming fees across all positions...
─────────────────────────────────────────────────────────────
Found 3 positions with claimable fees

Position 1: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 (orca)
  Token A Fees: 0.5 SOL
  Token B Fees: 25.0 USDC
  Total Value: $125.50

Position 2: 9yLYtg2CW87d97TXJSDpbD5jBkheTqA84 (raydium)
  Token A Fees: 0.2 SOL
  Token B Fees: 10.0 USDC
  Total Value: $45.20

Position 3: 8zMZtg2CW87d97TXJSDpbD5jBkheTqA85 (meteora)
  Token A Fees: 0.1 SOL
  Token B Fees: 5.0 USDC
  Total Value: $22.50

Total Fees to Claim: $193.20

Confirm? (y/n): y

✓ Fees claimed successfully
  Position 1: Signature 3xKXtg2...
  Position 2: Signature 4yLYtg2...
  Position 3: Signature 5zMZtg2...
  Total Claimed: $193.20
```

### Claim fees for specific position

```bash
/position-manager claim position --position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
```

Output:
```
Claiming fees for position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83...
─────────────────────────────────────────────────────────────
Token A Fees: 0.5 SOL
Token B Fees: 25.0 USDC
Total Value: $125.50

Confirm? (y/n): y

✓ Fees claimed successfully
  Signature: 3xKXtg2CW87d97TXJSDpbD5jBkheTqA83...
  Fees Claimed: $125.50
```

### Claim and reinvest

```bash
/position-manager claim position --position 7xKXtg2... --reinvest
```

Output:
```
Claiming and reinvesting fees for position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83...
─────────────────────────────────────────────────────────────
Step 1: Claiming fees
  Token A Fees: 0.5 SOL
  Token B Fees: 25.0 USDC
  Total Value: $125.50

Step 2: Reinvesting into position
  Adding 0.5 SOL and 25.0 USDC to position

Confirm? (y/n): y

✓ Fees claimed and reinvested successfully
  Claim Signature: 3xKXtg2...
  Reinvest Signature: 4yLYtg2...
  Fees Reinvested: $125.50
```

### Reinvest across positions

```bash
/position-manager claim reinvest --strategy highest-yield
```

Output:
```
Reinvesting fees using highest-yield strategy...
─────────────────────────────────────────────────────────────
Step 1: Claiming all fees
  Total Fees: $193.20

Step 2: Selecting highest yielding position
  Selected: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 (orca)
  APR: 45.2%

Step 3: Reinvesting $193.20 into selected position

Confirm? (y/n): y

✓ Fees reinvested successfully
  Claim Signatures: [3xKXtg2..., 4yLYtg2..., 5zMZtg2...]
  Reinvest Signature: 6aNZtg2...
  Total Reinvested: $193.20
```

### Preview fees

```bash
/position-manager claim preview
```

Output:
```
Fee Preview
─────────────────────────────────────────────────────────────
Position 1: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 (orca)
  Token A Fees: 0.5 SOL
  Token B Fees: 25.0 USDC
  Total Value: $125.50

Position 2: 9yLYtg2CW87d97TXJSDpbD5jBkheTqA84 (raydium)
  Token A Fees: 0.2 SOL
  Token B Fees: 10.0 USDC
  Total Value: $45.20

Position 3: 8zMZtg2CW87d97TXJSDpbD5jBkheTqA85 (meteora)
  Token A Fees: 0.1 SOL
  Token B Fees: 5.0 USDC
  Total Value: $22.50

Total Claimable Fees: $193.20
Estimated Transaction Cost: $0.50
Net Benefit: $192.70
```

### Get claim timing recommendation

```bash
/position-manager claim timing --position 7xKXtg2...
```

Output:
```
Claim Timing Analysis
─────────────────────────────────────────────────────────────
Position: 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83
Current Fees: $125.50
Fee Rate: $17.93/day
Transaction Cost: $0.50

Recommendation: claim-now
Reason: Fees already exceed 3x transaction cost
Expected Benefit: $125.00

If you wait 1 day:
  Expected Fees: $143.43
  Expected Benefit: $142.93
```

## Implementation

The command delegates to the fee optimization skill:

```typescript
// When user runs /position-manager claim all
const skill = await loadSkill('fee-optimization');

let positions;
if (options.dex) {
  positions = await positionTracker.getPositionsByDEX(options.dex);
} else {
  positions = await positionTracker.getAllPositions();
}

const result = await skill.claimAllFees(wallet, { dex: options.dex });
displayClaimResult(result);

// When user runs /position-manager claim position --reinvest
const claimResult = await skill.claimFees(options.position, wallet);
const reinvestResult = await skill.reinvestFees(options.position, wallet);
displayReinvestResult(claimResult, reinvestResult);

// When user runs /position-manager claim reinvest
const claimAllResult = await skill.claimAllFees(wallet);
const reinvestResult = await skill.reinvestAcrossPositions(wallet, options.strategy);
displayReinvestResult(claimAllResult, reinvestResult);

// When user runs /position-manager claim timing
const timing = await skill.getOptimalClaimTiming(position);
displayTiming(timing);
```

## Related Skills

- `skill/fee-optimization.md` - Fee claiming and reinvestment strategies
- `skill/orca-integration.md` - Orca fee claiming
- `skill/raydium-integration.md` - Raydium fee claiming
- `skill/meteora-integration.md` - Meteora fee claiming
