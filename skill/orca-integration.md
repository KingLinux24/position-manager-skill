# Orca Whirlpools Integration

## Overview

Orca is Solana's most trusted DEX with a mature CLMM implementation called Whirlpools. This integration covers Orca-specific SDK usage, tick math, fee tiers, and position management patterns.

## SDK Setup

```typescript
import { WhirlpoolContext, buildWhirlpoolClient, ORCA_WHIRLPOOL_PROGRAM_ID } from '@orca-so/whirlpools-sdk';
import { Provider } from '@orca-so/sdk';

const connection = new Connection(rpcUrl);
const wallet = new Keypair();

const context = await WhirlpoolContext.withWallet(
  connection,
  wallet
);
const client = buildWhirlpoolClient(context);
```

## Tick Math

Orca uses tick-based pricing similar to Uniswap V3.

### Price to Tick Conversion

```typescript
import { PriceMath } from '@orca-so/whirlpools-sdk';

function priceToTick(price: number, tokenADecimals: number, tokenBDecimals: number): number {
  return PriceMath.priceToTickIndex(
    price,
    tokenADecimals,
    tokenBDecimals
  );
}

function tickToPrice(tickIndex: number, tokenA: TokenInfo, tokenB: TokenInfo): Price {
  return PriceMath.tickToPrice(
    tokenA,
    tokenB,
    tickIndex
  );
}
```

### Tick Spacing

Different fee tiers have different tick spacings:

```typescript
const FEE_TIER_TICK_SPACING = {
  '0.01%': 1,      // 1 basis point
  '0.05%': 10,     // 10 basis points
  '0.25%': 64,     // 64 basis points
  '1%': 128        // 128 basis points
};

function getTickSpacing(feeTier: number): number {
  if (feeTier === 100) return 1;      // 0.01%
  if (feeTier === 500) return 10;     // 0.05%
  if (feeTier === 2500) return 64;    // 0.25%
  if (feeTier === 10000) return 128;  // 1%
  return 64; // Default
}
```

## Position Discovery

### Get All Positions for Wallet

```typescript
async function getOrcaPositions(walletAddress: PublicKey): Promise<OrcaPosition[]> {
  const positions = await client.fetcher.listPositions({
    programId: ORCA_WHIRLPOOL_PROGRAM_ID,
    owner: walletAddress
  });
  
  const enrichedPositions: OrcaPosition[] = [];
  
  for (const position of positions) {
    const whirlpool = await client.fetcher.getPool(position.whirlpool);
    const enriched = await enrichOrcaPosition(position, whirlpool);
    enrichedPositions.push(enriched);
  }
  
  return enrichedPositions;
}

async function enrichOrcaPosition(
  position: Position,
  whirlpool: Whirlpool
): Promise<OrcaPosition> {
  const currentPrice = PriceMath.tickToPrice(
    whirlpool.tokenA,
    whirlpool.tokenB,
    whirlpool.tickCurrentIndex
  ).toNumber();
  
  const lowerPrice = PriceMath.tickToPrice(
    whirlpool.tokenA,
    whirlpool.tokenB,
    position.tickLowerIndex
  ).toNumber();
  
  const upperPrice = PriceMath.tickToPrice(
    whirlpool.tokenA,
    whirlpool.tokenB,
    position.tickUpperIndex
  ).toNumber();
  
  // Calculate token amounts
  const { amountA, amountB } = PriceMath.getAmountsForLiquidity(
    whirlpool.tickCurrentIndex,
    position.tickLowerIndex,
    position.tickUpperIndex,
    position.liquidity
  );
  
  // Calculate fees
  const feeGrowthGlobalA = whirlpool.feeGrowthGlobalA;
  const feeGrowthGlobalB = whirlpool.feeGrowthGlobalB;
  
  const tokenAAmount = amountA / (10 ** whirlpool.tokenA.decimals);
  const tokenBAmount = amountB / (10 ** whirlpool.tokenB.decimals);
  
  const tokenAFees = position.feesOwedA / (10 ** whirlpool.tokenA.decimals);
  const tokenBFees = position.feesOwedB / (10 ** whirlpool.tokenB.decimals);
  
  return {
    id: position.address.toBase58(),
    dex: 'orca',
    address: position.address,
    pool: {
      address: position.whirlpool,
      tokenA: {
        mint: whirlpool.tokenA.mint,
        symbol: whirlpool.tokenA.symbol,
        decimals: whirlpool.tokenA.decimals
      },
      tokenB: {
        mint: whirlpool.tokenB.mint,
        symbol: whirlpool.tokenB.symbol,
        decimals: whirlpool.tokenB.decimals
      },
      feeTier: whirlpool.feeRate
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
      valueUsd: await calculateUSDValue(tokenAAmount, tokenBAmount, whirlpool)
    },
    fees: {
      tokenA: tokenAFees,
      tokenB: tokenBFees,
      valueUsd: await calculateUSDValue(tokenAFees, tokenBFees, whirlpool)
    },
    tickLower: position.tickLowerIndex,
    tickUpper: position.tickUpperIndex,
    timestamp: Date.now()
  };
}
```

## Position Creation

### Create New Position

```typescript
async function createOrcaPosition(
  whirlpoolAddress: PublicKey,
  tickLower: number,
  tickUpper: number,
  tokenAAmount: number,
  tokenBAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const whirlpool = await client.fetcher.getPool(whirlpoolAddress);
  
  // Calculate required liquidity
  const liquidity = PriceMath.getLiquidityFromTokenAmounts(
    tickLower,
    tickUpper,
    tokenAAmount * (10 ** whirlpool.tokenA.decimals),
    tokenBAmount * (10 ** whirlpool.tokenB.decimals)
  );
  
  // Create position transaction
  const tx = await client.createPositionTransaction({
    whirlpool: whirlpoolAddress,
    tickLower,
    tickUpper,
    liquidity,
    tokenA: whirlpool.tokenA.mint,
    tokenB: whirlpool.tokenB.mint
  });
  
  const signedTx = await wallet.signTransaction(tx.transaction);
  const connection = new Connection(rpcUrl);
  const signature = await connection.sendRawTransaction(signedTx.serialize());
  
  await connection.confirmTransaction(signature, 'confirmed');
  
  // Get the position address from transaction logs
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
async function addOrcaLiquidity(
  positionAddress: PublicKey,
  tokenAAmount: number,
  tokenBAmount: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await client.fetcher.getPosition(positionAddress);
  const whirlpool = await client.fetcher.getPool(position.whirlpool);
  
  const liquidity = PriceMath.getLiquidityFromTokenAmounts(
    position.tickLowerIndex,
    position.tickUpperIndex,
    tokenAAmount * (10 ** whirlpool.tokenA.decimals),
    tokenBAmount * (10 ** whirlpool.tokenB.decimals)
  );
  
  const tx = await client.increaseLiquidityTransaction({
    position: positionAddress,
    liquidity,
    tokenA: whirlpool.tokenA.mint,
    tokenB: whirlpool.tokenB.mint,
    slippageTolerance: Percentage.fromFraction(1, 100) // 1% slippage
  });
  
  return tx.transaction;
}
```

### Remove Liquidity

```typescript
async function removeOrcaLiquidity(
  positionAddress: PublicKey,
  liquidityPercentage: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await client.fetcher.getPosition(positionAddress);
  
  const liquidityToRemove = (position.liquidity * BigInt(Math.floor(liquidityPercentage * 100))) / BigInt(100);
  
  const tx = await client.decreaseLiquidityTransaction({
    position: positionAddress,
    liquidity: liquidityToRemove,
    slippageTolerance: Percentage.fromFraction(1, 100)
  });
  
  return tx.transaction;
}
```

### Close Position

```typescript
async function closeOrcaPosition(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const position = await client.fetcher.getPosition(positionAddress);
  
  // First, remove all liquidity
  const decreaseTx = await client.decreaseLiquidityTransaction({
    position: positionAddress,
    liquidity: position.liquidity,
    slippageTolerance: Percentage.fromFraction(1, 100)
  });
  
  // Then, collect fees
  const collectTx = await client.collectFeesTransaction({
    position: positionAddress,
    positionAuthority: wallet.publicKey,
    tokenOwner: wallet.publicKey
  });
  
  // Finally, close position
  const closeTx = await client.closePositionTransaction({
    position: positionAddress,
    positionAuthority: wallet.publicKey,
    tokenOwner: wallet.publicKey
  });
  
  // Combine transactions
  const combinedTx = new Transaction()
    .add(decreaseTx.transaction)
    .add(collectTx.transaction)
    .add(closeTx.transaction);
  
  return combinedTx;
}
```

## Fee Collection

### Collect Fees

```typescript
async function collectOrcaFees(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const tx = await client.collectFeesTransaction({
    position: positionAddress,
    positionAuthority: wallet.publicKey,
    tokenOwner: wallet.publicKey
  });
  
  return tx.transaction;
}
```

### Collect All Fees for Wallet

```typescript
async function collectAllOrcaFees(wallet: Keypair): Promise<CollectAllResult> {
  const positions = await getOrcaPositions(wallet.publicKey);
  const results: CollectResult[] = [];
  
  for (const position of positions) {
    if (position.fees.valueUsd > 0) {
      try {
        const tx = await collectOrcaFees(position.address, wallet);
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

## Pool Data

### Get Pool Information

```typescript
async function getOrcaPool(whirlpoolAddress: PublicKey): Promise<PoolInfo> {
  const whirlpool = await client.fetcher.getPool(whirlpoolAddress);
  
  const currentPrice = PriceMath.tickToPrice(
    whirlpool.tokenA,
    whirlpool.tokenB,
    whirlpool.tickCurrentIndex
  ).toNumber();
  
  return {
    address: whirlpoolAddress,
    tokenA: {
      mint: whirlpool.tokenA.mint,
      symbol: whirlpool.tokenA.symbol,
      decimals: whirlpool.tokenA.decimals
    },
    tokenB: {
      mint: whirlpool.tokenB.mint,
      symbol: whirlpool.tokenB.symbol,
      decimals: whirlpool.tokenB.decimals
    },
    feeTier: whirlpool.feeRate,
    currentPrice,
    currentTick: whirlpool.tickCurrentIndex,
    liquidity: whirlpool.liquidity,
    tickSpacing: getTickSpacing(whirlpool.feeRate)
  };
}
```

### Get Pool List

```typescript
async function getOrcaPoolList(): Promise<PoolInfo[]> {
  const whirlpools = await client.fetcher.listPools();
  
  const poolInfos: PoolInfo[] = [];
  
  for (const whirlpool of whirlpools) {
    const poolInfo = await getOrcaPool(whirlpool.address);
    poolInfos.push(poolInfo);
  }
  
  return poolInfos;
}
```

## Fee Tiers

Orca supports multiple fee tiers:

```typescript
const ORCA_FEE_TIERS = {
  STANDARD: 0.0025,    // 0.25% - standard pairs
  STABLE: 0.0005,      // 0.05% - stable pairs
  NARROW: 0.0001,      // 0.01% - highly correlated pairs
  WIDE: 0.01           // 1% - exotic pairs
};

function getFeeTierName(feeRate: number): string {
  if (feeRate === 100) return 'NARROW';      // 0.01%
  if (feeRate === 500) return 'STABLE';      // 0.05%
  if (feeRate === 2500) return 'STANDARD';  // 0.25%
  if (feeRate === 10000) return 'WIDE';      // 1%
  return 'UNKNOWN';
}
```

## Error Handling

### Common Orca Errors

```typescript
async function handleOrcaError(error: any): Promise<void> {
  if (error.message.includes('TickLowerIndex')) {
    console.log('Invalid tick lower index - must be multiple of tick spacing');
  }
  
  if (error.message.includes('TickUpperIndex')) {
    console.log('Invalid tick upper index - must be multiple of tick spacing');
  }
  
  if (error.message.includes('TickOrder')) {
    console.log('Tick lower must be less than tick upper');
  }
  
  if (error.message.includes('LiquidityZero')) {
    console.log('Liquidity cannot be zero');
  }
  
  if (error.message.includes('Slippage')) {
    console.log('Transaction failed due to slippage - try increasing slippage tolerance');
  }
}
```

## Best Practices

1. **Use appropriate tick spacing** - ticks must be multiples of the fee tier's tick spacing
2. **Set reasonable slippage tolerance** - 1% is typical for most operations
3. **Check position is in range** - before adding liquidity
4. **Monitor fee growth** - collect fees regularly to maximize compounding
5. **Use the official SDK** - `@orca-so/whirlpools-sdk` is well-maintained
6. **Test on devnet first** - especially for new position types
7. **Handle tick overflow** - very large tick values can cause issues
8. **Consider gas costs** - Orca transactions can be expensive during network congestion

## WebSocket Subscriptions

### Subscribe to Pool Updates

```typescript
async function subscribeToOrcaPool(
  whirlpoolAddress: PublicKey,
  callback: (update: PoolUpdate) => void
): Promise<void> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    whirlpoolAddress,
    (accountInfo) => {
      const whirlpool = parseWhirlpoolAccount(accountInfo.data);
      const update: PoolUpdate = {
        address: whirlpoolAddress,
        currentTick: whirlpool.tickCurrentIndex,
        liquidity: whirlpool.liquidity,
        feeGrowthGlobalA: whirlpool.feeGrowthGlobalA,
        feeGrowthGlobalB: whirlpool.feeGrowthGlobalB,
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
async function subscribeToOrcaPosition(
  positionAddress: PublicKey,
  callback: (update: PositionUpdate) => void
): Promise<void> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    positionAddress,
    (accountInfo) => {
      const position = parsePositionAccount(accountInfo.data);
      const update: PositionUpdate = {
        address: positionAddress,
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
