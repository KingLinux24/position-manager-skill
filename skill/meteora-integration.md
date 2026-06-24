# Meteora DLMM Integration

## Overview

Meteora DLMM (Dynamic Liquidity Market Maker) uses a bin-based pricing system with dynamic fees. This integration covers Meteora-specific SDK usage, bin math, dynamic fee calculation, and position management patterns.

## SDK Setup

```typescript
import { DLMM } from '@meteora-ag/dlmm-sdk';

const connection = new Connection(rpcUrl);
const wallet = new Keypair();

const dlmm = new DLMM({
  connection,
  wallet
});
```

## Bin Math

Meteora uses bin-based pricing where each bin represents a discrete price point.

### Bin ID to Price Conversion

```typescript
function binIdToPrice(binId: number, lbPair: LbPair): number {
  const basePrice = lbPair.basePrice;
  const binStep = lbPair.binStep;
  
  return basePrice * Math.pow(1 + binStep / 10000, binId);
}

function priceToBinId(price: number, lbPair: LbPair): number {
  const basePrice = lbPair.basePrice;
  const binStep = lbPair.binStep;
  
  const ratio = price / basePrice;
  const binId = Math.log(ratio) / Math.log(1 + binStep / 10000);
  
  return Math.floor(binId);
}
```

### Bin Step Calculation

Bin step determines the price difference between consecutive bins:

```typescript
function calculateBinStep(basisPoints: number): number {
  // Bin step is specified in basis points
  // Lower bin step = smaller price jumps = more continuous range
  // Higher bin step = larger price jumps = wider range per bin
  return basisPoints;
}

// Typical bin steps
const METEORA_BIN_STEPS = {
  STABLE: 1,        // 0.01% - for stable pairs
  LOW: 5,           // 0.05% - for correlated pairs
  MEDIUM: 25,       // 0.25% - for standard pairs
  HIGH: 100,        // 1% - for volatile pairs
  VERY_HIGH: 500    // 5% - for very volatile pairs
};
```

## Pool Discovery

### Get All DLMM Pools

```typescript
async function getMeteoraPools(): Promise<MeteoraPool[]> {
  const lbPairs = await dlmm.getAllLbPairs();
  
  const enrichedPools: MeteoraPool[] = [];
  
  for (const lbPair of lbPairs) {
    const enriched = await enrichMeteoraPool(lbPair);
    enrichedPools.push(enriched);
  }
  
  return enrichedPools;
}

async function enrichMeteoraPool(lbPair: LbPair): Promise<MeteoraPool> {
  const activeBin = await dlmm.getActiveBin(lbPair);
  const currentPrice = binIdToPrice(activeBin.id, lbPair);
  
  return {
    address: lbPair.address,
    tokenA: {
      mint: lbPair.tokenX,
      symbol: await getTokenSymbol(lbPair.tokenX),
      decimals: await getTokenDecimals(lbPair.tokenX)
    },
    tokenB: {
      mint: lbPair.tokenY,
      symbol: await getTokenSymbol(lbPair.tokenY),
      decimals: await getTokenDecimals(lbPair.tokenY)
    },
    binStep: lbPair.binStep,
    basePrice: lbPair.basePrice,
    currentPrice,
    activeBinId: activeBin.id,
    dynamicFees: {
      enabled: lbPair.dynamicFeeEnabled,
      baseFee: lbmm.baseFee,
      variableFee: await calculateVariableFee(lbPair)
    }
  };
}
```

## Position Discovery

### Get All Positions for Wallet

```typescript
async function getMeteoraPositions(walletAddress: PublicKey): Promise<MeteoraPosition[]> {
  const positions = await dlmm.getPositionsByUserAndLbPair(walletAddress);
  
  const enrichedPositions: MeteoraPosition[] = [];
  
  for (const position of positions) {
    const enriched = await enrichMeteoraPosition(position);
    enrichedPositions.push(enriched);
  }
  
  return enrichedPositions;
}

async function enrichMeteoraPosition(position: PositionV2): Promise<MeteoraPosition> {
  const lbPair = await dlmm.getLbPair(position.lbPair);
  const activeBin = await dlmm.getActiveBin(lbPair);
  const currentPrice = binIdToPrice(activeBin.id, lbPair);
  
  const lowerPrice = binIdToPrice(position.lowerBinId, lbPair);
  const upperPrice = binIdToPrice(position.upperBinId, lbPair);
  
  // Calculate token amounts across all bins
  let totalAmountA = 0;
  let totalAmountB = 0;
  
  for (const bin of position.bins) {
    const binPrice = binIdToPrice(bin.id, lbPair);
    const amount = bin.amount / (10 ** lbPair.tokenY.decimals);
    
    if (binPrice <= currentPrice) {
      totalAmountB += amount;
    } else {
      totalAmountA += amount * binPrice;
    }
  }
  
  // Calculate fees
  const fees = await dlmm.getClaimableFees(position);
  
  return {
    id: position.address.toBase58(),
    dex: 'meteora',
    address: position.address,
    pool: {
      address: position.lbPair,
      tokenA: {
        mint: lbPair.tokenX,
        symbol: lbPair.tokenX.symbol,
        decimals: lbPair.tokenX.decimals
      },
      tokenB: {
        mint: lbPair.tokenY,
        symbol: lbPair.tokenY.symbol,
        decimals: lbPair.tokenY.decimals
      },
      feeTier: lbPair.baseFee
    },
    range: {
      lowerPrice,
      upperPrice,
      currentPrice,
      inRange: position.lowerBinId <= activeBin.id && position.upperBinId >= activeBin.id
    },
    liquidity: {
      amount: position.totalLiquidity,
      tokenA: totalAmountA,
      tokenB: totalAmountB,
      valueUsd: await calculateUSDValue(totalAmountA, totalAmountB, lbPair)
    },
    fees: {
      tokenA: fees.feeX,
      tokenB: fees.feeY,
      valueUsd: await calculateUSDValue(fees.feeX, fees.feeY, lbPair)
    },
    lowerBinId: position.lowerBinId,
    upperBinId: position.upperBinId,
    binCount: position.upperBinId - position.lowerBinId + 1,
    timestamp: Date.now()
  };
}
```

## Position Creation

### Create New Position

```typescript
async function createMeteoraPosition(
  lbPairAddress: PublicKey,
  lowerBinId: number,
  upperBinId: number,
  tokenXAmount: number,
  tokenYAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  
  // Create position with liquidity
  const tx = await dlmm.initializePositionAndAddLiquidityByStrategy({
    lbPair: lbPairAddress,
    position: new PublicKey(0), // Will be created
    user: wallet.publicKey,
    strategy: {
      binId: lowerBinId,
      lowerBinId,
      upperBinId,
      amountX: tokenXAmount * (10 ** lbPair.tokenX.decimals),
      amountY: tokenYAmount * (10 ** lbPair.tokenY.decimals)
    }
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

## Liquidity Strategies

Meteora supports various liquidity distribution strategies:

### Spot Strategy

Uniform distribution - flexible for any market conditions:

```typescript
async function createSpotPosition(
  lbPairAddress: PublicKey,
  centerBinId: number,
  binCount: number,
  totalAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  const activeBin = await dlmm.getActiveBin(lbPair);
  
  const lowerBinId = activeBin.id - Math.floor(binCount / 2);
  const upperBinId = activeBin.id + Math.floor(binCount / 2);
  
  const tx = await dlmm.initializePositionAndAddLiquidityByStrategy({
    lbPair: lbPairAddress,
    position: new PublicKey(0),
    user: wallet.publicKey,
    strategy: {
      binId: activeBin.id,
      lowerBinId,
      upperBinId,
      amountX: totalAmount / 2 * (10 ** lbPair.tokenX.decimals),
      amountY: totalAmount / 2 * (10 ** lbPair.tokenY.decimals),
      strategyType: 'Spot'
    }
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

### Curve Strategy

Concentrated in the middle - maximizes capital efficiency:

```typescript
async function createCurvePosition(
  lbPairAddress: PublicKey,
  centerBinId: number,
  binCount: number,
  totalAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  
  const tx = await dlmm.initializePositionAndAddLiquidityByStrategy({
    lbPair: lbPairAddress,
    position: new PublicKey(0),
    user: wallet.publicKey,
    strategy: {
      binId: centerBinId,
      lowerBinId: centerBinId - Math.floor(binCount / 2),
      upperBinId: centerBinId + Math.floor(binCount / 2),
      amountX: totalAmount / 2 * (10 ** lbPair.tokenX.decimals),
      amountY: totalAmount / 2 * (10 ** lbPair.tokenY.decimals),
      strategyType: 'Curve'
    }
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

### Bid-Ask Strategy

Inverse curve - capital at both ends for volatility capture:

```typescript
async function createBidAskPosition(
  lbPairAddress: PublicKey,
  centerBinId: number,
  binCount: number,
  totalAmount: number,
  wallet: Keypair
): Promise<CreatePositionResult> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  
  const tx = await dlmm.initializePositionAndAddLiquidityByStrategy({
    lbPair: lbPairAddress,
    position: new PublicKey(0),
    user: wallet.publicKey,
    strategy: {
      binId: centerBinId,
      lowerBinId: centerBinId - Math.floor(binCount / 2),
      upperBinId: centerBinId + Math.floor(binCount / 2),
      amountX: totalAmount / 2 * (10 ** lbPair.tokenX.decimals),
      amountY: totalAmount / 2 * (10 ** lbPair.tokenY.decimals),
      strategyType: 'BidAsk'
    }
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

## Liquidity Management

### Add Liquidity

```typescript
async function addMeteoraLiquidity(
  positionAddress: PublicKey,
  tokenXAmount: number,
  tokenYAmount: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  const lbPair = await dlmm.getLbPair(position.lbPair);
  
  const tx = await dlmm.addLiquidityByStrategy({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    strategy: {
      binId: position.lowerBinId + Math.floor((position.upperBinId - position.lowerBinId) / 2),
      lowerBinId: position.lowerBinId,
      upperBinId: position.upperBinId,
      amountX: tokenXAmount * (10 ** lbPair.tokenX.decimals),
      amountY: tokenYAmount * (10 ** lbPair.tokenY.decimals)
    }
  });
  
  return tx;
}
```

### Remove Liquidity

```typescript
async function removeMeteoraLiquidity(
  positionAddress: PublicKey,
  binPercentage: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  
  const tx = await dlmm.removeLiquidity({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    binPercentage
  });
  
  return tx;
}
```

### Rebalance Liquidity

Meteora supports efficient rebalancing with the `rebalance_liquidity` instruction:

```typescript
async function rebalanceMeteoraPosition(
  positionAddress: PublicKey,
  newLowerBinId: number,
  newUpperBinId: number,
  shrinkMode: 'ShrinkBoth' | 'NoShrinkLeft' | 'NoShrinkRight' | 'NoShrinkBoth',
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  const lbPair = await dlmm.getLbPair(position.lbPair);
  
  const tx = await dlmm.rebalanceLiquidity({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    newLowerBinId,
    newUpperBinId,
    shrinkMode
  });
  
  return tx;
}
```

### Close Position

```typescript
async function closeMeteoraPosition(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  
  // Remove all liquidity
  const removeTx = await dlmm.removeLiquidity({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    binPercentage: 100
  });
  
  // Claim all rewards
  const claimTx = await dlmm.claimAllRewards({
    position: positionAddress,
    owner: wallet.publicKey
  });
  
  // Close position
  const closeTx = await dlmm.closePosition({
    position: positionAddress,
    owner: wallet.publicKey
  });
  
  const combinedTx = new Transaction()
    .add(removeTx)
    .add(claimTx)
    .add(closeTx);
  
  return combinedTx;
}
```

## Fee Collection

### Claim Fees

```typescript
async function claimMeteoraFees(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const tx = await dlmm.claimAllRewards({
    position: positionAddress,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Collect All Fees for Wallet

```typescript
async function collectAllMeteoraFees(wallet: Keypair): Promise<CollectAllResult> {
  const positions = await getMeteoraPositions(wallet.publicKey);
  const results: CollectResult[] = [];
  
  for (const position of positions) {
    if (position.fees.valueUsd > 0) {
      try {
        const tx = await claimMeteoraFees(position.address, wallet);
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

## Dynamic Fees

### Calculate Variable Fee

Meteora's dynamic fees adjust based on market volatility:

```typescript
async function calculateVariableFee(lbPair: LbPair): Promise<number> {
  if (!lbPair.dynamicFeeEnabled) {
    return lbPair.baseFee;
  }
  
  // Get recent swap activity
  const recentSwaps = await dlmm.getRecentSwaps(lbPair.address, 100);
  
  // Calculate volatility based on bin crossings
  const binCrossings = recentSwaps.filter(swap => swap.binsCrossed > 0).length;
  const volatility = binCrossings / recentSwaps.length;
  
  // Variable fee scales with volatility
  const baseFee = lbPair.baseFee;
  const maxVariableFee = lbPair.maxVariableFee || baseFee * 10;
  
  const variableFee = baseFee + (maxVariableFee - baseFee) * volatility;
  
  return variableFee;
}
```

### Get Dynamic Fee for Swap

```typescript
async function getDynamicFeeForSwap(
  lbPairAddress: PublicKey,
  amountIn: number,
  tokenIn: PublicKey
): Promise<number> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  
  if (!lbPair.dynamicFeeEnabled) {
    return lbPair.baseFee;
  }
  
  const dynamicFee = await dlmm.getDynamicFee({
    lbPair: lbPairAddress,
    amountIn,
    tokenIn
  });
  
  return dynamicFee;
}
```

## Position Resize

Meteora supports dynamic position resizing without closing:

### Expand Position

```typescript
async function expandMeteoraPosition(
  positionAddress: PublicKey,
  newLowerBinId: number,
  newUpperBinId: number,
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  const lbPair = await dlmm.getLbPair(position.lbPair);
  
  const tx = await dlmm.increasePositionLength({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    newLowerBinId,
    newUpperBinId
  });
  
  return tx;
}
```

### Shrink Position

```typescript
async function shrinkMeteoraPosition(
  positionAddress: PublicKey,
  shrinkMode: 'ShrinkBoth' | 'NoShrinkLeft' | 'NoShrinkRight',
  wallet: Keypair
): Promise<Transaction> {
  const position = await dlmm.getPosition(positionAddress);
  const lbPair = await dlmm.getLbPair(position.lbPair);
  
  const tx = await dlmm.decreasePositionLength({
    position: positionAddress,
    lbPair: position.lbPair,
    user: wallet.publicKey,
    shrinkMode
  });
  
  return tx;
}
```

## Error Handling

### Common Meteora Errors

```typescript
async function handleMeteoraError(error: any): Promise<void> {
  if (error.message.includes('BinId')) {
    console.log('Invalid bin ID - verify bin ID is within valid range');
  }
  
  if (error.message.includes('BinStep')) {
    console.log('Invalid bin step - must match pool configuration');
  }
  
  if (error.message.includes('PositionLength')) {
    console.log('Position too wide - maximum 1400 bins per position');
  }
  
  if (error.message.includes('Liquidity')) {
    console.log('Invalid liquidity amount');
  }
  
  if (error.message.includes('DynamicFee')) {
    console.log('Dynamic fee calculation failed');
  }
}
```

## Best Practices

1. **Understand bin-based pricing** - different from tick-based systems
2. **Choose appropriate bin step** - lower for stable pairs, higher for volatile
3. **Use strategies wisely** - Spot for general use, Curve for stables, Bid-Ask for volatility
4. **Monitor dynamic fees** - they can change significantly during high volatility
5. **Respect position limits** - maximum 1400 bins per position
6. **Use rebalance instruction** - more efficient than remove + add
7. **Test strategies on devnet** - Meteora has devnet support
8. **Consider bin array costs** - initializing bin arrays consumes ~250k compute units

## WebSocket Subscriptions

### Subscribe to Pool Updates

```typescript
async function subscribeToMeteoraPool(
  lbPairAddress: PublicKey,
  callback: (update: PoolUpdate) => void
): Promise<number> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    lbPairAddress,
    (accountInfo) => {
      const lbPair = parseLbPairAccount(accountInfo.data);
      const update: PoolUpdate = {
        address: lbPairAddress,
        activeBinId: lbPair.activeBinId,
        dynamicFee: lbPair.dynamicFee,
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
async function subscribeToMeteoraPosition(
  positionAddress: PublicKey,
  callback: (update: PositionUpdate) => void
): Promise<number> {
  const connection = new Connection(rpcUrl, { wsEndpoint: wsUrl });
  
  const subscriptionId = connection.onAccountChange(
    positionAddress,
    (accountInfo) => {
      const position = parsePositionV2Account(accountInfo.data);
      const update: PositionUpdate = {
        address: positionAddress,
        totalLiquidity: position.totalLiquidity,
        timestamp: Date.now()
      };
      callback(update);
    }
  );
  
  return subscriptionId;
}
```

## Meteora-Specific Features

### Position V2

Meteora supports PositionV2 with up to 1,400 bins:

```typescript
async function migratePositionV1ToV2(
  positionV1Address: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const tx = await dlmm.migratePosition({
    position: positionV1Address,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Liquidity Mining Rewards

Some Meteora pools offer LM rewards:

```typescript
async function claimLMRewards(
  positionAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const tx = await dlmm.claimLMReward({
    position: positionAddress,
    owner: wallet.publicKey
  });
  
  return tx;
}
```

### Sync with Market Price

For pools that can sync with external price oracles:

```typescript
async function syncWithMarketPrice(
  lbPairAddress: PublicKey,
  wallet: Keypair
): Promise<Transaction> {
  const lbPair = await dlmm.getLbPair(lbPairAddress);
  
  if (!lbPair.canSyncWithMarketPrice) {
    throw new Error('Pool does not support market price sync');
  }
  
  const tx = await dlmm.syncWithMarketPrice({
    lbPair: lbPairAddress,
    user: wallet.publicKey
  });
  
  return tx;
}
```
