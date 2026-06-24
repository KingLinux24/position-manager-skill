# /position-manager track

Track positions across DEXes with various filters and output options.

## Usage

```bash
/position-manager track [options]
```

## Options

### --all, -a
Track all positions across all enabled DEXes.

```bash
/position-manager track --all
```

### --dex <orca|raydium|meteora>
Track positions for a specific DEX only.

```bash
/position-manager track --dex orca
/position-manager track --dex raydium
/position-manager track --dex meteora
```

### --pair <TOKENA/TOKENB>
Filter positions by token pair.

```bash
/position-manager track --pair SOL/USDC
/position-manager track --pair RAY/SOL
```

### --status <in-range|out-of-range>
Filter positions by status.

```bash
/position-manager track --status in-range
/position-manager track --status out-of-range
```

### --position <ADDRESS>
Track a specific position by address.

```bash
/position-manager track --position 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU
```

### --format <table|json|csv>
Output format (default: table).

```bash
/position-manager track --all --format json
/position-manager track --all --format csv
```

### --watch
Enable watch mode for real-time updates.

```bash
/position-manager track --all --watch
```

### --history <days>
Show historical performance for specified number of days.

```bash
/position-manager track --all --history 7
```

## Examples

### Track all positions

```bash
/position-manager track --all
```

Output:
```
┌─────────────────────────────────────┬───────┬──────────┬─────────────────┬─────────────┬──────────────┬─────────┐
│ Position ID                         │ DEX   │ Pair     │ Range           │ In Range    │ Value        │ Fees    │
├─────────────────────────────────────┼───────┼──────────┼─────────────────┼─────────────┼──────────────┼─────────┤
│ 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 │ orca  │ SOL/USDC │ $150-$160       │ Yes         │ $10,000      │ $125.50 │
│ 9yLYtg2CW87d97TXJSDpbD5jBkheTqA84 │ raydium│ SOL/USDC │ $145-$155       │ No          │ $5,000       │ $45.20  │
└─────────────────────────────────────┴───────┴──────────┴─────────────────┴─────────────┴──────────────┴─────────┘
```

### Track with IL calculation

```bash
/position-manager track --all --history 7
```

Output:
```
┌─────────────────────────────────────┬───────┬──────────┬──────────┬──────────────┬─────────────┬─────────┐
│ Position ID                         │ DEX   │ Pair     │ IL (7d)  │ Fees (7d)    │ Net Return  │ APR     │
├─────────────────────────────────────┼───────┼──────────┼──────────┼──────────────┼─────────────┼─────────┤
│ 7xKXtg2CW87d97TXJSDpbD5jBkheTqA83 │ orca  │ SOL/USDC │ -2.5%    │ $125.50      │ $87.50      │ 45.2%   │
│ 9yLYtg2CW87d97TXJSDpbD5jBkheTqA84 │ raydium│ SOL/USDC │ -5.8%    │ $45.20       │ -$15.30     │ 12.1%   │
└─────────────────────────────────────┴───────┴──────────┴──────────┴──────────────┴─────────────┴─────────┘
```

### Watch mode for real-time updates

```bash
/position-manager track --all --watch
```

Output (updates every 30 seconds):
```
[2026-06-24 18:30:00] Position 7xKXtg2... updated: In range, Value: $10,000, Fees: $125.50
[2026-06-24 18:30:30] Position 9yLYtg2... updated: Out of range, Value: $5,000, Fees: $45.20
[2026-06-24 18:31:00] Position 7xKXtg2... updated: In range, Value: $10,050, Fees: $126.00
```

### JSON output for programmatic use

```bash
/position-manager track --all --format json
```

Output:
```json
{
  "positions": [
    {
      "id": "7xKXtg2CW87d97TXJSDpbD5jBkheTqA83",
      "dex": "orca",
      "pair": "SOL/USDC",
      "range": {
        "lower": 150,
        "upper": 160,
        "current": 155.5,
        "inRange": true
      },
      "liquidity": {
        "tokenA": 32.5,
        "tokenB": 5050.0,
        "valueUsd": 10000
      },
      "fees": {
        "tokenA": 0.5,
        "tokenB": 25.0,
        "valueUsd": 125.5
      },
      "timestamp": 1719256200000
    }
  ]
}
```

## Implementation

The command delegates to the position tracking skill:

```typescript
// When user runs /position-manager track
const skill = await loadSkill('position-tracking');

if (options.all) {
  const positions = await skill.getAllPositions();
  displayPositions(positions, options.format);
} else if (options.dex) {
  const positions = await skill.getPositionsByDEX(options.dex);
  displayPositions(positions, options.format);
} else if (options.position) {
  const position = await skill.getPosition(options.position);
  displayPosition(position, options.format);
}
```

## Related Skills

- `skill/position-tracking.md` - Core position tracking implementation
- `skill/orca-integration.md` - Orca-specific tracking
- `skill/raydium-integration.md` - Raydium-specific tracking
- `skill/meteora-integration.md` - Meteora-specific tracking
