---
name: position-manager
description: CLMM position management for Orca Whirlpools, Raydium CLMM, and Meteora DLMM. Track impermanent loss, alert on out-of-range positions, and suggest rebalances. Extends solana-dev-skill with unified multi-DEX monitoring, IL calculation, automated alerts, and AI-powered rebalancing strategies. For core Solana development (Anchor, Pinocchio), delegates to solana-dev-skill.
user-invocable: true
---

# Solana CLMM Position Manager Skill

## What This Skill Is For

This skill helps liquidity providers manage concentrated liquidity positions across Solana's three major CLMM DEXes:

- **Orca Whirlpools** - Solana's most trusted DEX with mature CLMM implementation
- **Raydium CLMM** - Open-source concentrated liquidity with high volume
- **Meteora DLMM** - Dynamic liquidity with bin-based pricing and dynamic fees

### Core Capabilities

**Position Tracking**: Unified monitoring across all three DEXes with real-time price data, liquidity values, and fee accrual.

**Impermanent Loss Analysis**: Calculate IL in real-time with historical context, compare IL vs. fee earnings, and track portfolio-wide IL exposure.

**Range Alerts**: Automated notifications when positions go out of range, when IL exceeds thresholds, or when fees become claimable.

**Rebalancing Intelligence**: AI-powered suggestions for optimal range adjustments based on volatility analysis, fee optimization, and cross-DEX opportunities.

**Fee Optimization**: Automated fee claiming with optional reinvestment, cross-DEX fee aggregation, and tax-efficient harvesting.

**Multi-DEX Strategy**: Compare yields across platforms, arbitrage opportunities, and optimal liquidity distribution.

## Default Stack Decisions (Opinionated)

### 1) Data Layer
- **Orca SDK**: `@orca-so/whirlpools-sdk` (latest stable)
- **Raydium SDK**: `@raydium-io/raydium-clmm-sdk` (latest stable)
- **Meteora SDK**: `@meteora-ag/dlmm-sdk` (latest stable)
- **Price Feeds**: Pyth Network for reliable oracle prices, Jupiter API for market prices
- **RPC**: Helius primary with Triton fallback (both support WebSocket subscriptions)

### 2) Monitoring Infrastructure
- **WebSocket Streams**: Real-time position updates via gRPC/WebSocket from each DEX
- **PostgreSQL**: Historical position data for IL calculation and trend analysis
- **SQLite**: Zero-config option for single-user setups
- **Redis**: Alert threshold caching and cooldown management
- **Alert Channels**: Discord webhooks, Telegram bot API, email (SMTP)

### 3) Alert Thresholds (Configurable Defaults)
- **Out-of-Range Alert**: Trigger when price moves >90% to position boundary (configurable 70-95%)
- **IL Warning**: Alert when impermanent loss exceeds 5% (configurable 1-20%)
- **Fee Threshold**: Alert when claimable fees > $100 (configurable $10-$1000)
- **Rebalance Signal**: Suggest rebalance when IL > fee earnings for 3+ consecutive days

### 4) Rebalancing Strategies
- **Centered Range**: Re-center around current price with same width
- **Volatility-Adjusted**: Widen range based on recent volatility (ATR-based)
- **Fee-Optimized**: Narrow range to maximize fee capture in high-volume pairs
- **Conservative**: Widen range to reduce IL risk at cost of capital efficiency
- **Cross-DEX**: Move liquidity to higher-yielding platform when spread > 0.5%

### 5) Safety Rules
- **Transaction Preview**: Always show transaction details before execution
- **Slippage Protection**: Maximum 1% slippage tolerance for rebalances
- **Gas Cost Check**: Only execute if expected gain > 3x transaction cost
- **Position Size Limits**: Warn on positions > $100k without manual confirmation
- **Rate Limiting**: Maximum 1 rebalance per position per 24 hours (configurable)

## Operating Procedure

### 1. Classify the Task

**Monitoring Tasks**: Use position-tracking.md for setup and ongoing monitoring
- Initial position discovery and tracking setup
- Real-time position status queries
- Historical performance analysis

**Alert Configuration**: Use range-alerts.md for alert system setup
- Setting up alert thresholds
- Configuring delivery channels
- Managing alert cooldowns

**Rebalancing Operations**: Use rebalancing.md for rebalance strategies
- Analyzing current position performance
- Generating rebalance suggestions
- Executing or previewing rebalance transactions

**Fee Management**: Use fee-optimization.md for fee operations
- Claiming fees across positions
- Reinvesting fees into positions
- Tax-efficient harvesting

**DEX-Specific Operations**: Use integration files for platform-specific tasks
- orca-integration.md for Orca-specific patterns
- raydium-integration.md for Raydium-specific patterns
- meteora-integration.md for Meteora-specific patterns

**Cross-DEX Strategy**: Use cross-dex-strategies.md for multi-platform operations
- Comparing yields across DEXes
- Executing cross-platform liquidity moves
- Arbitrage opportunities

### 2. Pick the Right Agent

**position-monitor**: For background monitoring and data collection
- Polling positions via WebSocket
- Updating local database
- Calculating real-time metrics

**alert-engine**: For alert generation and delivery
- Checking thresholds
- Formatting alerts
- Managing delivery channels

**rebalance-advisor**: For AI-powered rebalancing recommendations
- Analyzing historical data
- Generating strategies
- Estimating outcomes

### 3. Apply Platform-Specific Patterns

Each DEX has unique characteristics:

**Orca Whirlpools**:
- Tick-based pricing (similar to Uniswap V3)
- Position width in tick range
- Fee tiers (0.01%, 0.05%, 0.25%, 1%)
- Mature SDK with good TypeScript support

**Raydium CLMM**:
- Similar to Orca but with different tick spacing
- Additional pool configurations
- More aggressive fee structures
- Active development on SDK

**Meteora DLMM**:
- Bin-based pricing (discrete price points)
- Dynamic fees based on volatility
- Up to 1,400 bins per position (vs 70 previously)
- More complex but flexible strategies

Always read the appropriate integration file before DEX-specific operations.

### 4. Add Tests

- Test position discovery with known wallet addresses
- Verify IL calculations against manual calculations
- Test alert triggering with simulated price movements
- Validate rebalance transaction construction on devnet
- Test fee claiming on small positions first

### 5. Deliverables

For monitoring setup:
- Configured database with position data
- WebSocket subscriptions active
- Initial position baseline established

For alert configuration:
- Alert thresholds set
- Delivery channels tested
- Cooldown periods configured

For rebalancing:
- Analysis report with current vs. optimal ranges
- Transaction preview with cost estimates
- Execution log if approved

For fee management:
- Claim transactions constructed
- Reinvestment options presented
- Tax impact summary

## Progressive Disclosure (Read When Needed)

### CLMM-Specific Skills (This Addon)

Read these files when working on specific tasks:

- **position-tracking.md** - Setting up position monitoring, querying positions, historical analysis
- **impermanent-loss.md** - IL calculation formulas, historical IL tracking, IL vs. fee analysis
- **range-alerts.md** - Alert configuration, threshold tuning, delivery channel setup
- **rebalancing.md** - Rebalancing strategies, transaction construction, execution workflow
- **fee-optimization.md** - Fee claiming, reinvestment strategies, tax considerations
- **orca-integration.md** - Orca-specific SDK usage, tick math, fee tiers
- **raydium-integration.md** - Raydium-specific patterns, pool configurations
- **meteora-integration.md** - Meteora bin system, dynamic fees, strategy types
- **cross-dex-strategies.md** - Multi-DEX comparison, arbitrage, liquidity distribution

### Core Solana Dev Skills (from solana-dev-skill)

For foundational Solana operations, delegate to solana-dev-skill:

- RPC connection and account management
- Transaction building and signing
- Program interaction patterns
- Testing and deployment
- Error handling and debugging

## Task Routing Guide

**User asks**: "Show me all my positions"
→ Read: skill/position-tracking.md
→ Use: commands/track.md
→ Agent: position-monitor

**User asks**: "Alert me when my SOL/USDC position goes out of range"
→ Read: skill/range-alerts.md
→ Use: commands/alert.md
→ Agent: alert-engine

**User asks**: "Should I rebalance this position?"
→ Read: skill/rebalancing.md
→ Read: skill/impermanent-loss.md
→ Use: commands/rebalance.md
→ Agent: rebalance-advisor

**User asks**: "Claim all my fees"
→ Read: skill/fee-optimization.md
→ Use: commands/claim.md
→ Agent: position-monitor

**User asks**: "Which DEX has better yields for SOL/USDC?"
→ Read: skill/cross-dex-strategies.md
→ Use: commands/track.md (with compare flag)

**User asks**: "How do I create a position on Orca?"
→ Read: skill/orca-integration.md
→ Delegate to: solana-dev-skill for core transaction patterns

## Commands

### /position-manager track
Track positions across DEXes with filtering and output options.

### /position-manager alert
Configure alert thresholds and delivery channels.

### /position-manager rebalance
Execute or preview rebalancing operations.

### /position-manager claim
Claim and optionally reinvest fees.

## Agents

### position-monitor
Background monitoring agent for position data collection.

### alert-engine
Alert generation and delivery agent.

### rebalance-advisor
AI-powered rebalancing recommendation agent.
