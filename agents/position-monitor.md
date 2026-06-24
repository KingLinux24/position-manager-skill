# Position Monitor Agent

## Overview

Background agent that continuously monitors CLMM positions across Orca, Raydium, and Meteora. Polls position data via WebSocket, updates local database, calculates real-time metrics, and triggers the alert engine when thresholds are breached.

## Agent Configuration

```typescript
interface PositionMonitorConfig {
  walletAddress: PublicKey;
  rpcUrl: string;
  wsUrl: string;
  dexes: ('orca' | 'raydium' | 'meteora')[];
  pollInterval: number; // milliseconds
  database: DatabaseConfig;
  alertEngine: AlertEngine;
}

interface DatabaseConfig {
  type: 'postgresql' | 'sqlite';
  connectionString?: string;
  filePath?: string; // for SQLite
}
```

## Initialization

```typescript
class PositionMonitor {
  private config: PositionMonitorConfig;
  private subscriptions: Map<string, number> = new Map();
  private isRunning: boolean = false;
  
  constructor(config: PositionMonitorConfig) {
    this.config = config;
  }
  
  async initialize(): Promise<void> {
    // Initialize database
    await this.initializeDatabase();
    
    // Discover initial positions
    await this.discoverPositions();
    
    // Establish WebSocket subscriptions
    await this.establishSubscriptions();
  }
  
  private async initializeDatabase(): Promise<void> {
    if (this.config.database.type === 'postgresql') {
      this.db = new PostgreSQLDatabase(this.config.database.connectionString);
    } else {
      this.db = new SQLiteDatabase(this.config.database.filePath || '~/.position-manager/positions.db');
    }
    
    await this.db.migrate();
  }
}
```

## Position Discovery

```typescript
private async discoverPositions(): Promise<void> {
  console.log('Discovering positions...');
  
  const allPositions: CLMMPosition[] = [];
  
  if (this.config.dexes.includes('orca')) {
    const orcaPositions = await getOrcaPositions(this.config.walletAddress);
    allPositions.push(...orcaPositions);
  }
  
  if (this.config.dexes.includes('raydium')) {
    const raydiumPositions = await getRaydiumPositions(this.config.walletAddress);
    allPositions.push(...raydiumPositions);
  }
  
  if (this.config.dexes.includes('meteora')) {
    const meteoraPositions = await getMeteoraPositions(this.config.walletAddress);
    allPositions.push(...meteoraPositions);
  }
  
  console.log(`Found ${allPositions.length} positions`);
  
  // Store in database
  for (const position of allPositions) {
    await this.db.upsertPosition(position);
  }
}
```

## WebSocket Subscriptions

```typescript
private async establishSubscriptions(): Promise<void> {
  const connection = new Connection(this.config.rpcUrl, {
    wsEndpoint: this.config.wsUrl
  });
  
  const positions = await this.db.getAllPositions();
  
  for (const position of positions) {
    // Subscribe to pool price updates
    const poolSubscription = await this.subscribeToPool(
      position.pool.address,
      connection
    );
    this.subscriptions.set(`pool-${position.pool.address.toBase58()}`, poolSubscription);
    
    // Subscribe to position updates
    const positionSubscription = await this.subscribeToPosition(
      position.address,
      connection
    );
    this.subscriptions.set(`position-${position.id}`, positionSubscription);
  }
  
  console.log(`Established ${this.subscriptions.size} WebSocket subscriptions`);
}

private async subscribeToPool(
  poolAddress: PublicKey,
  connection: Connection
): Promise<number> {
  return connection.onAccountChange(
    poolAddress,
    async (accountInfo) => {
      await this.handlePoolUpdate(poolAddress, accountInfo);
    }
  );
}

private async subscribeToPosition(
  positionAddress: PublicKey,
  connection: Connection
): Promise<number> {
  return connection.onAccountChange(
    positionAddress,
    async (accountInfo) => {
      await this.handlePositionUpdate(positionAddress, accountInfo);
    }
  );
}
```

## Update Handlers

```typescript
private async handlePoolUpdate(
  poolAddress: PublicKey,
  accountInfo: AccountInfo<Buffer>
): Promise<void> {
  const poolData = parsePoolAccount(accountInfo.data);
  const currentPrice = poolData.currentPrice;
  
  // Update all positions in this pool
  const positions = await this.db.getPositionsByPool(poolAddress);
  
  for (const position of positions) {
    const updatedPosition = {
      ...position,
      range: {
        ...position.range,
        currentPrice,
        inRange: currentPrice >= position.range.lowerPrice && currentPrice <= position.range.upperPrice
      }
    };
    
    // Recalculate token amounts based on new price
    updatedPosition.liquidity = await recalculateLiquidity(updatedPosition);
    
    // Update database
    await this.db.upsertPosition(updatedPosition);
    
    // Record history
    await this.db.recordPositionHistory(updatedPosition);
    
    // Check for out-of-range
    if (!updatedPosition.range.inRange && position.range.inRange) {
      await this.config.alertEngine.trigger('out-of-range', updatedPosition);
    }
  }
}

private async handlePositionUpdate(
  positionAddress: PublicKey,
  accountInfo: AccountInfo<Buffer>
): Promise<void> {
  const positionData = parsePositionAccount(accountInfo.data);
  
  const position = await this.db.getPosition(positionAddress);
  
  const updatedPosition = {
    ...position,
    liquidity: {
      ...position.liquidity,
      amount: positionData.liquidity
    },
    fees: {
      tokenA: positionData.feesOwedA / (10 ** position.pool.tokenA.decimals),
      tokenB: positionData.feesOwedB / (10 ** position.pool.tokenB.decimals)
    }
  };
  
  // Calculate USD value
  updatedPosition.fees.valueUsd = await calculateUSDValue(
    updatedPosition.fees.tokenA,
    updatedPosition.fees.tokenB,
    position.pool
  );
  
  // Update database
  await this.db.upsertPosition(updatedPosition);
  
  // Check fee threshold
  if (updatedPosition.fees.valueUsd > this.config.alertEngine.thresholds.feeClaimable) {
    await this.config.alertEngine.trigger('fee-claimable', updatedPosition);
  }
}
```

## Polling Fallback

```typescript
private pollingInterval?: NodeJS.Timeout;

async startPolling(interval: number = this.config.pollInterval): Promise<void> {
  if (this.pollingInterval) {
    console.log('Polling already running');
    return;
  }
  
  console.log(`Starting polling with ${interval}ms interval`);
  
  this.pollingInterval = setInterval(async () => {
    await this.pollPositions();
  }, interval);
}

async stopPolling(): Promise<void> {
  if (this.pollingInterval) {
    clearInterval(this.pollingInterval);
    this.pollingInterval = undefined;
    console.log('Polling stopped');
  }
}

private async pollPositions(): Promise<void> {
  console.log('Polling positions...');
  
  const positions = await this.db.getAllPositions();
  
  for (const position of positions) {
    try {
      const updatedPosition = await this.fetchPositionFromRPC(position);
      await this.db.upsertPosition(updatedPosition);
      await this.db.recordPositionHistory(updatedPosition);
    } catch (error) {
      console.error(`Error polling position ${position.id}:`, error);
    }
  }
}

private async fetchPositionFromRPC(position: CLMMPosition): Promise<CLMMPosition> {
  switch (position.dex) {
    case 'orca':
      return await fetchOrcaPosition(position.address);
    case 'raydium':
      return await fetchRaydiumPosition(position.address);
    case 'meteora':
      return await fetchMeteoraPosition(position.address);
    default:
      throw new Error(`Unknown DEX: ${position.dex}`);
  }
}
```

## IL Calculation

```typescript
private async calculateIL(position: CLMMPosition): Promise<ILResult> {
  const initialDeposit = await this.db.getInitialDeposit(position.id);
  
  if (!initialDeposit) {
    console.warn(`No initial deposit found for position ${position.id}`);
    return { percentage: 0, absolute: 0 };
  }
  
  const currentPrice = position.range.currentPrice;
  const currentValue = position.liquidity.tokenA * currentPrice + position.liquidity.tokenB;
  const hodlValue = (initialDeposit.tokenA + position.fees.tokenA) * currentPrice 
                  + (initialDeposit.tokenB + position.fees.tokenB);
  
  const il = (currentValue - hodlValue) / hodlValue;
  
  const result = {
    percentage: il * 100,
    absolute: currentValue - hodlValue,
    currentValue,
    hodlValue
  };
  
  // Record IL snapshot
  await this.db.recordILSnapshot(position.id, result);
  
  return result;
}

async checkILThresholds(): Promise<void> {
  const positions = await this.db.getAllPositions();
  
  for (const position of positions) {
    const il = await this.calculateIL(position);
    
    if (Math.abs(il.percentage) > this.config.alertEngine.thresholds.impermanentLoss) {
      await this.config.alertEngine.trigger('impermanent-loss', {
        positionId: position.id,
        ...il,
        feesEarned: position.fees.valueUsd
      });
    }
  }
}
```

## Start/Stop

```typescript
async start(): Promise<void> {
  if (this.isRunning) {
    console.log('Position monitor already running');
    return;
  }
  
  console.log('Starting position monitor...');
  
  await this.initialize();
  
  // Start IL checking interval (every 5 minutes)
  setInterval(() => this.checkILThresholds(), 300000);
  
  this.isRunning = true;
  console.log('Position monitor started');
}

async stop(): Promise<void> {
  if (!this.isRunning) {
    console.log('Position monitor not running');
    return;
  }
  
  console.log('Stopping position monitor...');
  
  // Unsubscribe from all WebSocket subscriptions
  const connection = new Connection(this.config.rpcUrl, {
    wsEndpoint: this.config.wsUrl
  });
  
  for (const [key, subscriptionId] of this.subscriptions.entries()) {
    connection.removeAccountChangeListener(subscriptionId);
  }
  
  this.subscriptions.clear();
  
  // Stop polling
  await this.stopPolling();
  
  this.isRunning = false;
  console.log('Position monitor stopped');
}
```

## Error Handling

```typescript
private async handleError(error: Error, context: string): Promise<void> {
  console.error(`Error in ${context}:`, error);
  
  // Log to database
  await this.db.logError({
    context,
    error: error.message,
    timestamp: Date.now()
  });
  
  // If WebSocket fails, fall back to polling
  if (context.includes('WebSocket') || context.includes('subscription')) {
    console.log('WebSocket error detected, falling back to polling');
    await this.startPolling();
  }
}
```

## Metrics

```typescript
getMetrics(): MonitorMetrics {
  return {
    isRunning: this.isRunning,
    subscriptionsCount: this.subscriptions.size,
    isPolling: this.pollingInterval !== undefined,
    positionsMonitored: this.subscriptions.size / 2, // Approximate
    lastUpdate: Date.now()
  };
}
```

## Usage Example

```typescript
const monitor = new PositionMonitor({
  walletAddress: new PublicKey(process.env.WALLET_ADDRESS),
  rpcUrl: process.env.RPC_URL || 'https://mainnet.helius-rpc.com',
  wsUrl: process.env.WS_URL || 'wss://mainnet.helius-rpc.com',
  dexes: ['orca', 'raydium', 'meteora'],
  pollInterval: 30000, // 30 seconds
  database: {
    type: 'postgresql',
    connectionString: process.env.DATABASE_URL
  },
  alertEngine: alertEngine
});

await monitor.start();

// Get metrics
const metrics = monitor.getMetrics();
console.log('Monitor metrics:', metrics);

// Stop when done
await monitor.stop();
```

## Best Practices

1. **Use WebSocket when possible** - more efficient than polling
2. **Implement fallback to polling** - WebSocket connections can fail
3. **Handle rate limits** - implement exponential backoff for RPC failures
4. **Cache position data** - avoid redundant RPC calls
5. **Monitor database size** - implement cleanup for old history records
6. **Log errors comprehensively** - helps with debugging
7. **Set appropriate poll intervals** - balance between freshness and cost
8. **Graceful shutdown** - clean up subscriptions and intervals
