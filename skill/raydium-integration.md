# Raydium CLMM Integration

## Overview

Raydium CLMM is an open-source concentrated liquidity market maker on Solana. This integration covers Raydium-specific SDK usage, pool configurations, and position management patterns.

## SDK Setup

```typescript
import { RaydiumCLMM } from '@raydium-io/raydium-clmm-sdk';

const connection = new Connection(rpcUrl);
const wallet = new Keypair();

const raydium = new RaydiumCLMM({
  connection,
  wallet
});
```

## Pool Discovery

### Get All CLMM Pools

```typescript
async function getRaydiumPools(): Promise<RaydiumPool[]> {
  const pools = await raydium.getCLMMPools();
  
  const enrichedPools: RaydiumPool[] = [];
  
  for (const pool of pools) {
    const enriched = await enrichRaydiumPool(pool);
    enrichedPools.push(enriched);
  }
  
  return enrichedPools;
}

async function enrichRaydiumPool(pool: any): Promise<RaydiumPool> {
  const currentPrice = await raydium.getCurrentPrice(pool);
  
  return {
    address: pool.id,
    tokenA: {
      mint: pool.mintA,
      symbol: await getTokenSymbol(pool.mintA),
      decimals: await getTokenDecimals(pool.mintA)
    },
    tokenB: {
      mint: pool.mintB,
      symbol: await getTokenSymbol(pool.mintB),
      decimals: await getTokenDecimals(pool.mintB)
    },
    feeTier: pool.feeRate,
    currentPrice,
    currentTick: pool.currentTick,
    liquidity: pool.liquidity,
    tickSpacing: pool.tickSpacing
  };
}
```

## Position Discovery

### Get All Positions for Wallet

```typescript
async function getRaydiumPositions(walletAddress: PublicKey): Promise<RaydiumPosition[]> {
  const positions = await raydium.getPositionsByOwner(walletAddress);
  
  const enrichedPositions: RaydiumPosition[] = [];
  
  for (const position of positions) {
    const enriched = await enrichRaydiumPosition(position);
    enrichedPositions.push(enriched);
  }
  
  return enrichedPositions;
}

async function enrichRaydiumPosition(position: any): Promise<RaydiumPosition> {
  const pool = await raydium.getPool(position.poolId);
  const currentPrice = await raydium.getCurrentPrice(pool);
  
  const lowerPrice = raydium.tickToPrice(position.tickLower, pool);
  const upperPrice = raydium.tickToPrice(position.tickUpper, pool);
  
  // Calculate token amounts
  const { amountA, amountB } = await raydium.getAmountsFromLiquidity(
    position.liquidity,
    position.tickLower,
    position.tickUpper,
    pool.currentTick
  );
  
  const tokenAAmount = amountA / (10 ** pool.tokenA.decimals);
  const tokenBAmount = amountB / (10 ** pool.tokenB.decimals);
  
  // Calculate fees
  const feeGrowthInside = await raydium.getFeeGrowthInside(position, pool);
  const tokenAFees = position.feesOwedA / (10 ** pool.tokenA.decimals);
  const tokenBFees = position.feesOwedB / (10 ** pool.tokenB.decimals);
  
  return {
    id: position.id,
    dex: 'raydium',
    address: new PublicKey(position.id),
    pool: {
      address: new PublicKey(position.poolId),
      tokenA: {
        mint: new PublicKey(pool.mintA),
        symbol: pool.tokenA.symbol,
        decimals: pool.tokenA.decimals
      },
      tokenB: {
        mint: new PublicKey(pool.mintB),
        symbol: pool.tokenB.symbol,
        decimals: pool.tokenB.decimals
      },
      feeTier: pool.feeRate
    },
    range: {
      lowerPrice,
      upperPrice,
      currentPrice,
      inRange: currentPrice >= lowerPrice && currentPrice <= upperPrice
    },
    liquidity: {
      amount: position.liquidity,
      tokenA: tokenAAmount,
      tokenB: tokenBAmount,
      valueUsd: await calculateUSDValue(tokenAAmount, tokenBAmount, pool)
    },
    fees: {
      tokenA: tokenAFees,
      tokenB: tokenBFees,
      valueUsd: await calculateUSDValue(tokenAFees, tokenBFees, pool)
    },
    tickLower: position.tickLower,
    tickUpper: position.tickUpper,
    timestamp: Date.now()
  };
}
```

## Position Creation

### Create New Position

```typescript
async function createRaydiumPosition(
  poolId: PublicKey,
  tickLower: number,
  tickUpper: number,
  tokenAAmount: number,
  tokenBAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const pool = await raydium.getPool(poolId);
  
  // Calculate required liquidity
  const liquidity = await raydium.getLiquidityFromTokenAmounts(
    tickLower,
    tickUpper,
    tokenAAmount * (10 ** pool.tokenA.decimals),
    tokenBAmount * (10 ** pool.tokenB.decimals)
  );
  
  // Create position transaction
  const tx = await raydium.createPosition({
    poolId,
    tickLower,
    tickUpper,
    liquidity,
    tokenA: pool.mintA,
    tokenB: pool.mintB,
    slippage: 0.01 // 1% slippage
  });
  
  const signedTx = await wallet.signTransaction(tx);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  const positionAddress = await extractPositionAddress(signature);
  
  return {
    success: true,
    signature,
    positionAddress
  };
}
```

## Liquidity Management

### Add Liquidity

```typescript
async function addRaydiumLiquidity(
  positionId: PublicKey,
  tokenAAmount: number,
  tokenBAmount: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await raydium.getPosition(positionId);
  const pool = await raydium.getPool(position.poolId);
  
  const liquidity = await raydium.getLiquidityFromTokenAmounts(
    position.tickLower,
    position.tickUpper,
    tokenAAmount * (10 ** pool.tokenA.decimals),
    tokenBAmount * (10 ** pool.tokenB.decimals)
  );
  
  const tx = await raydium.addLiquidity({
    positionId,
    liquidity,
    tokenA: pool.mintA,
    tokenB: pool.mintB,
    slippage: 0.01
  });
  
  return tx;
}
```

### Remove Liquidity

```typescript
async function removeRaydiumLiquidity(
  positionId: PublicKey,
  liquidityPercentage: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await raydium.getPosition(positionId);
  
  const liquidityToRemove = (position.liquidity * BigInt(Math.floor(liquidityPercentage * 100))) / BigInt(100);
  
  const tx = await raydium.removeLiquidity({
    positionId,
    liquidity: liquidityToRemove,
    slippage: 0.01
  });
  
  return tx;
}
```

### Close Position

```typescript
async function closeRaydiumPosition(
  positionId: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const position = await raydium.getPosition(positionId);
  
  // Remove all liquidity
  const removeTx = await raydium.removeLiquidity({
    positionId,
    liquidity: position.liquidity,
    slippage: 0.01
  });
  
  // Collect fees
  const collectTx = await raydium.collectFees({
    positionId,
    owner: wallet.publicKey
  });
  
  // Close position
  const closeTx = await raydium.closePosition({
    positionId,
    owner: wallet.publicKey
  });
  
  const combinedTx = new Transaction()
    .add(removeTx)
    .add(collectTx)
    .add(closeTx);
  
  return combinedTx;
}
```

## Fee Collection

### Collect Fees

```typescript
async function collectRaydiumFees(
  positionId: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const tx = await raydium.collectFees({
    positionId,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Collect All Fees for Wallet

```typescript
async function collectAllRaydiumFees(wallet: Keypair): Promise<CollectAllResult> {
  const positions = await getRaydiumPositions(wallet.publicKey);
  const results: CollectResult[] = [];
  
  for (const position of positions) {
    if (position.fees.valueUsd > 0) {
      try {
        const tx = await collectRaydiumFees(position.address, wallet);
        const signedTx = await wallet.signTransaction(tx);
        const connection = new Connection(rpcUrl);
        const signature = await connection.sendRawTransaction(signedTx.serialize());
        
        await connection.confirmTransaction(signature, 'confirmed');
        
        results.push({
          positionId: position.id,
          success: true,
          signature,
          feesCollected: position.fees
        });
      } catch (error) {
        results.push({
          positionId: position.id,
          success: false,
          error: error.message
        });
      }
    }
  }
  
  return {
    success: true,
    results,
    totalFeesCollected: results
      .filter(r => r.success)
      .reduce((sum, r) => sum + r.feesCollected.valueUsd, 0)
  };
}
```

## Tick Math

### Price to Tick Conversion

```typescript
function raydiumPriceToTick(price: number, tickSpacing: number): number {
  // Raydium uses similar tick math to Uniswap V3
  const logPrice = Math.log(price);
  const tick = Math.floor(logPrice / Math.log(1.0001));
  
  // Round to nearest tick spacing
  return Math.floor(tick / tickSpacing) * tickSpacing;
}

function raydiumTickToPrice(tick: number, pool: any): number {
  return Math.pow(1.0001, tick);
}
```

### Tick Spacing

Raydium CLMM uses configurable tick spacing based on pool configuration:

```typescript
function getRaydiumTickSpacing(pool: any): number {
  // Raydium pools have configurable tick spacing
  return pool.tickSpacing || 64; // Default to 64 if not specified
}
```

## Pool Configurations

Raydium CLMM supports various pool configurations:

```typescript
interface RaydiumPoolConfig {
  id: PublicKey;
  mintA: PublicKey;
  mintB: PublicKey;
  feeRate: number;
  tickSpacing: number;
  protocolFeeRate: number;
  fundFeeRate: number;
}

// Fee tiers
const RAYDIUM_FEE_TIERS = {
  STANDARD: 2500,    // 0.25%
  STABLE: 500,       // 0.05%
  NARROW: 100,       // 0.01%
  WIDE: 10000        // 1%
};
```

## Error Handling

### Common Raydium Errors

```typescript
async function handleRaydiumError(error: any): Promise<void> {
  if (error.message.includes('TickSpacing')) {
    console.log('Invalid tick - must be multiple of tick spacing');
  }
  
  if (error.message.includes('Liquidity')) {
    console.log('Invalid liquidity amount');
  }
  
  if (error.message.includes('Slippage')) {
    console.log('Transaction failed due to slippage - try increasing slippage tolerance');
  }
  
  if (error.message.includes('PoolNotFound')) {
    console.log('Pool not found - verify pool address');
  }
}
```

## Best Practices

1. **Verify pool exists** - before creating positions
2. **Use correct tick spacing** - ticks must align with pool configuration
3. **Set appropriate slippage** - 1% is typical for most operations
4. **Monitor pool liquidity** - low liquidity pools can have high slippage
5. **Check fee tier** - different fee tiers have different characteristics
6. **Test on devnet first** - Raydium has a devnet deployment
7. **Handle protocol fees** - Raydium pools may have protocol fees
8. **Use the official SDK** - `@raydium-io/raydium-clmm-sdk` is actively maintained

## WebSocket Subscriptions

### Subscribe to Pool Updates

```typescript
async function subscribeToRaydiumPool(
  poolId: PublicKey,
  callback: (update: PoolUpdate) => void
): Promise<number> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    poolId,
    (accountInfo) => {
      const pool = parseRaydiumPoolAccount(accountInfo.data);
      const update: PoolUpdate = {
        address: poolId,
        currentTick: pool.currentTick,
        liquidity: pool.liquidity,
        timestamp: Date.now()
      };
      callback(update);
    }
  );
  
  return subscriptionId;
}
```

### Subscribe to Position Updates

```typescript
async function subscribeToRaydiumPosition(
  positionId: PublicKey,
  callback: (update: PositionUpdate) => void
): Promise<number> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    positionId,
    (accountInfo) => {
      const position = parseRaydiumPositionAccount(accountInfo.data);
      const update: PositionUpdate = {
        address: positionId,
        liquidity: position.liquidity,
        feesOwedA: position.feesOwedA,
        feesOwedB: position.feesOwedB,
        timestamp: Date.now()
      };
      callback(update);
    }
  );
  
  return subscriptionId;
}
```

## Raydium-Specific Features

### Multiple Position Types

Raydium CLMM supports different position types:

```typescript
enum RaydiumPositionType {
  STANDARD = 'standard',
  CONCENTRATED = 'concentrated',
  SINGLE_SIDED = 'single_sided'
}

async function createSingleSidedPosition(
  poolId: PublicKey,
  tickLower: number,
  tickUpper: number,
  tokenAmount: number,
  tokenSide: 'A' | 'B',
  wallet: Keypair
): Promise<CreatePositionResult> {
  const pool = await raydium.getPool(poolId);
  
  const tx = await raydium.createSingleSidedPosition({
    poolId,
    tickLower,
    tickUpper,
    tokenAmount: tokenAmount * (10 ** (tokenSide === 'A' ? pool.tokenA.decimals : pool.tokenB.decimals)),
    tokenSide,
    slippage: 0.01
  });
  
  const signedTx = await wallet.signTransaction(tx);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  return {
    success: true,
    signature,
    positionAddress: await extractPositionAddress(signature)
  };
}
```

### Protocol Fees

Raydium pools may have protocol fees:

```typescript
async function getProtocolFees(poolId: PublicKey): Promise<ProtocolFees> {
  const pool = await raydium.getPool(poolId);
  
  return {
    protocolFeeRate: pool.protocolFeeRate,
    fundFeeRate: pool.fundFeeRate,
    totalProtocolFeesA: pool.totalProtocolFeesA,
    totalProtocolFeesB: pool.totalProtocolFeesB
  };
}
```
