# Position Tracking

## Overview

Unified position monitoring across Orca Whirlpools, Raydium CLMM, and Meteora DLMM. This module provides real-time position discovery, tracking, and historical analysis.

## Setup

### Prerequisites

1. **RPC Connection**: Configure RPC endpoints with WebSocket support
   ```typescript
   const rpcUrl = process.env.RPC_URL || 'https://mainnet.helius-rpc.com';
   const wsUrl = process.env.WS_URL || 'wss://mainnet.helius-rpc.com';
   ```

2. **Wallet Authentication**: Provide wallet public key for position discovery
   ```typescript
   const walletPublicKey = new PublicKey(process.env.WALLET_ADDRESS);
   ```

3. **Database Setup**: Choose PostgreSQL (recommended) or SQLite
   ```bash
   # PostgreSQL
   psql -U postgres -c "CREATE DATABASE clmm_positions;"
   
   # SQLite (zero-config, auto-created)
   # Database file: ~/.position-manager/positions.db
   ```

### Initial Position Discovery

Discover all positions across enabled DEXes:

```typescript
import { PositionTracker } from './position-tracker';

const tracker = new PositionTracker({
  wallet: walletPublicKey,
  rpcUrl,
  wsUrl,
  dexes: ['orca', 'raydium', 'meteora'], // Enable all or subset
  database: {
    type: 'postgresql', // or 'sqlite'
    connectionString: process.env.DATABASE_URL
  }
});

// Discover and store initial positions
const positions = await tracker.discoverPositions();
console.log(`Found ${positions.length} positions across DEXes`);
```

### Position Data Structure

Each position includes:

```typescript
interface CLMMPosition {
  id: string;                    // Unique position ID
  dex: 'orca' | 'raydium' | 'meteora';
  address: PublicKey;            // Position account address
  pool: {
    address: PublicKey;
    tokenA: { mint: PublicKey; symbol: string; decimals: number };
    tokenB: { mint: PublicKey; symbol: string; decimals: number };
    feeTier: number;             // Fee tier (basis points)
  };
  range: {
    lowerPrice: number;          // Lower price bound
    upperPrice: number;          // Upper price bound
    currentPrice: number;        // Current pool price
    inRange: boolean;            // Whether current price is in range
  };
  liquidity: {
    amount: bigint;              // Liquidity amount
  tokenA: number;               // Token A amount
    tokenB: number;               // Token B amount
    valueUsd: number;            // Total USD value
  };
  fees: {
    tokenA: number;              // Uncollected fees token A
    tokenB: number;              // Uncollected fees token B
    valueUsd: number;            // Fee value in USD
  };
  timestamp: number;             // Last update timestamp
}
```

## Real-Time Monitoring

### WebSocket Subscriptions

Subscribe to real-time position updates:

```typescript
// Subscribe to position updates
tracker.subscribeToPositions((update) => {
  console.log(`Position ${update.id} updated:`);
  console.log(`  In range: ${update.range.inRange}`);
  console.log(`  Current value: $${update.liquidity.valueUsd.toFixed(2)}`);
  console.log(`  Fees: $${update.fees.valueUsd.toFixed(2)}`);
});

// Subscribe to pool price changes
tracker.subscribeToPoolPrices((poolAddress, newPrice) => {
  console.log(`Pool ${poolAddress} price: ${newPrice}`);
});
```

### Polling Fallback

If WebSocket is unavailable, fall back to polling:

```typescript
// Poll every 30 seconds
const pollInterval = 30000;
tracker.startPolling(pollInterval);

// Stop polling
tracker.stopPolling();
```

## Querying Positions

### Get All Positions

```typescript
const allPositions = await tracker.getAllPositions();
```

### Filter by DEX

```typescript
const orcaPositions = await tracker.getPositionsByDEX('orca');
const raydiumPositions = await tracker.getPositionsByDEX('raydium');
const meteoraPositions = await tracker.getPositionsByDEX('meteora');
```

### Filter by Token Pair

```typescript
const solUsdcPositions = await tracker.getPositionsByPair('SOL', 'USDC');
```

### Filter by Status

```typescript
// Get positions currently in range
const inRangePositions = await tracker.getPositionsByStatus('in-range');

// Get positions out of range
const outOfRangePositions = await tracker.getPositionsByStatus('out-of-range');
```

### Get Single Position

```typescript
const position = await tracker.getPosition(positionAddress);
```

## Historical Analysis

### Position Performance Over Time

```typescript
const performance = await tracker.getPositionPerformance(positionAddress, {
  from: Date.now() - 86400000 * 7, // Last 7 days
  to: Date.now()
});

console.log(`Total fees earned: $${performance.totalFees.toFixed(2)}`);
console.log(`Impermanent loss: ${performance.impermanentLoss.toFixed(2)}%`);
console.log(`Net return: $${performance.netReturn.toFixed(2)}`);
```

### Price History

```typescript
const priceHistory = await tracker.getPriceHistory(poolAddress, {
  from: Date.now() - 86400000 * 30, // Last 30 days
  interval: 3600000 // 1 hour intervals
});
```

### Fee Accrual Rate

```typescript
const feeRate = await tracker.getFeeAccrualRate(positionAddress, {
  period: '24h' // '1h', '24h', '7d', '30d'
});

console.log(`Fee rate: $${feeRate.perDay.toFixed(2)}/day`);
console.log(`APR: ${feeRate.apr.toFixed(2)}%`);
```

## DEX-Specific Patterns

### Orca Whirlpools

Orca uses tick-based pricing similar to Uniswap V3:

```typescript
import { WhirlpoolContext, buildWhirlpoolClient } from '@orca-so/whirlpools-sdk';

const context = await WhirlpoolContext.withWallet(
  new Connection(rpcUrl),
  wallet
);
const client = buildWhirlpoolClient(context);

// Get position data
const position = await client.fetcher.getPosition(positionAddress);
const whirlpool = await client.fetcher.getPool(position.whirlpool);

// Convert ticks to prices
const lowerPrice = PriceMath.tickToPrice(
  whirlpool.tokenA,
  whirlpool.tokenB,
  position.tickLowerIndex
);
const upperPrice = PriceMath.tickToPrice(
  whirlpool.tokenA,
  whirlpool.tokenB,
  position.tickUpperIndex
);
```

### Raydium CLMM

Raydium CLMM has similar tick-based structure:

```typescript
import { RaydiumCLMM } from '@raydium-io/raydium-clmm-sdk';

const raydium = new RaydiumCLMM({
  connection: new Connection(rpcUrl),
  wallet
});

// Get position
const position = await raydium.getPosition(positionAddress);
const pool = await raydium.getPool(position.poolId);

// Price calculations
const currentPrice = await raydium.getCurrentPrice(pool);
const lowerPrice = raydium.tickToPrice(position.tickLower, pool);
const upperPrice = raydium.tickToPrice(position.tickUpper, pool);
```

### Meteora DLMM

Meteora uses bin-based pricing:

```typescript
import { DLMM } from '@meteora-ag/dlmm-sdk';

const dlmm = new DLMM({
  connection: new Connection(rpcUrl),
  wallet
});

// Get position
const position = await dlmm.getPosition(positionAddress);
const lbPair = await dlmm.getLbPair(position.lbPair);

// Get active bin
const activeBin = await dlmm.getActiveBin(lbPair);

// Position range in bins
const lowerBinId = position.lowerBinId;
const upperBinId = position.upperBinId;

// Convert bins to prices
const lowerPrice = dlmm.binIdToPrice(lowerBinId, lbPair);
const upperPrice = dlmm.binIdToPrice(upperBinId, lbPair);
```

## Database Schema

### PostgreSQL Schema

```sql
CREATE TABLE positions (
  id VARCHAR(255) PRIMARY KEY,
  dex VARCHAR(50) NOT NULL,
  address VARCHAR(255) NOT NULL UNIQUE,
  pool_address VARCHAR(255) NOT NULL,
  wallet_address VARCHAR(255) NOT NULL,
  token_a_mint VARCHAR(255) NOT NULL,
  token_b_mint VARCHAR(255) NOT NULL,
  lower_price NUMERIC(30, 18) NOT NULL,
  upper_price NUMERIC(30, 18) NOT NULL,
  liquidity_amount NUMERIC(30, 0) NOT NULL,
  token_a_amount NUMERIC(30, 18) NOT NULL,
  token_b_amount NUMERIC(30, 18) NOT NULL,
  value_usd NUMERIC(30, 18) NOT NULL,
  fee_token_a NUMERIC(30, 18) DEFAULT 0,
  fee_token_b NUMERIC(30, 18) DEFAULT 0,
  fee_value_usd NUMERIC(30, 18) DEFAULT 0,
  in_range BOOLEAN NOT NULL,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_positions_dex ON positions(dex);
CREATE INDEX idx_positions_wallet ON positions(wallet_address);
CREATE INDEX idx_positions_pool ON positions(pool_address);

CREATE TABLE position_history (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  current_price NUMERIC(30, 18) NOT NULL,
  value_usd NUMERIC(30, 18) NOT NULL,
  fee_value_usd NUMERIC(30, 18) NOT NULL,
  in_range BOOLEAN NOT NULL,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_history_position ON position_history(position_id);
CREATE INDEX idx_history_timestamp ON position_history(timestamp);

CREATE TABLE price_history (
  id SERIAL PRIMARY KEY,
  pool_address VARCHAR(255) NOT NULL,
  price NUMERIC(30, 18) NOT NULL,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_price_pool ON price_history(pool_address);
CREATE INDEX idx_price_timestamp ON price_history(timestamp);
```

## Error Handling

### Common Errors

**Position not found**:
```typescript
try {
  const position = await tracker.getPosition(address);
} catch (error) {
  if (error.message.includes('Position not found')) {
    console.log('Position does not exist or has been closed');
  }
}
```

**RPC connection failed**:
```typescript
try {
  await tracker.discoverPositions();
} catch (error) {
  if (error.message.includes('RPC')) {
    console.log('RPC connection failed, retrying...');
    await tracker.retryWithBackoff();
  }
}
```

**Invalid wallet address**:
```typescript
try {
  const tracker = new PositionTracker({ wallet: invalidAddress });
} catch (error) {
  console.log('Invalid wallet address provided');
}
```

## Best Practices

1. **Use WebSocket for real-time updates** - polling is expensive and less responsive
2. **Cache position data** - avoid redundant RPC calls
3. **Batch queries** - fetch multiple positions in single RPC call when possible
4. **Handle rate limits** - implement exponential backoff for RPC failures
5. **Validate data** - cross-check prices from multiple sources (Pyth, Jupiter)
6. **Archive old history** - keep detailed history for 30 days, aggregate for older data
7. **Monitor database size** - implement cleanup for old records

## Integration with Alert System

Position tracking feeds into the alert system:

```typescript
tracker.subscribeToPositions((update) => {
  // Check if position went out of range
  if (!update.range.inRange && previousState.range.inRange) {
    alertEngine.trigger('out-of-range', update);
  }
  
  // Check if fees exceed threshold
  if (update.fees.valueUsd > alertThresholds.fees) {
    alertEngine.trigger('fees-claimable', update);
  }
});
```
