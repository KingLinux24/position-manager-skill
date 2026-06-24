# Solana CLMM Position Manager Skill for Claude Code

A Claude Code skill addon for managing concentrated liquidity positions across Solana's major CLMM DEXes: Orca Whirlpools, Raydium CLMM, and Meteora DLMM.

> **Extends**: [solana-dev-skill](https://github.com/solana-foundation/solana-dev-skill)

## Overview

This skill provides AI-powered tools for liquidity providers to:
- Track positions across multiple CLMM platforms in real-time
- Calculate and monitor impermanent loss
- Receive alerts when positions go out of range
- Get intelligent rebalancing suggestions
- Automate fee claiming and position management
- Optimize capital efficiency with data-driven strategies

## What's Included

### CLMM-Specific Skills (This Addon)
- **Position Tracking**: Unified monitoring across Orca, Raydium, and Meteora
- **Impermanent Loss Analysis**: Real-time IL calculation with historical context
- **Range Alerts**: Automated notifications for out-of-range positions
- **Rebalancing Intelligence**: AI-powered suggestions for optimal range adjustments
- **Fee Optimization**: Automated fee claiming and reinvestment strategies
- **Multi-DEX Strategy**: Cross-platform arbitrage and liquidity distribution

### Core Skills (from solana-dev-skill)
- Solana program development (Anchor, Pinocchio)
- Transaction building and signing
- Account management and RPC interactions
- Testing and deployment workflows

## The Problem It Solves

Concentrated Liquidity Market Makers (CLMMs) offer superior capital efficiency but introduce complex management challenges:

1. **Fragmented Ecosystem**: LPs must manually track positions across Orca, Raydium, and Meteora with different interfaces and data formats
2. **Impermanent Loss Blindness**: No unified view of IL across positions, making it hard to assess overall portfolio health
3. **Range Management**: Positions go out of range silently, resulting in zero fees and capital inefficiency
4. **Rebalancing Complexity**: Determining optimal rebalance timing and ranges requires deep market analysis
5. **Fee Drag**: Manual fee claiming is time-consuming and often delayed, reducing compounding returns

This skill automates these workflows, giving LPs a unified, intelligent command center for their CLMM operations.

## Default Stack (January 2026)

### Data Sources
- **Orca**: `@orca-so/whirlpools-sdk` (Web3.js v2)
- **Raydium**: `@raydium-io/raydium-clmm-sdk`
- **Meteora**: `@meteora-ag/dlmm-sdk`
- **Price Feeds**: Pyth Network, Jupiter API
- **RPC Providers**: Helius, Triton (with fallback)

### Monitoring Infrastructure
- **WebSocket Streams**: Real-time position updates
- **PostgreSQL**: Historical position data and analytics
- **Redis**: Caching for alert thresholds
- **Discord/Telegram**: Alert delivery channels

### Alert Thresholds (Configurable)
- **Out-of-Range Alert**: When price moves >90% to position boundary
- **IL Warning**: When impermanent loss exceeds 5%
- **Fee Threshold**: Alert when claimable fees > $100
- **Rebalance Signal**: When IL > fee earnings for 3 consecutive days

## Installation

### Recommended: Custom Install

```bash
git clone https://github.com/KingLinux24/position-manager-skill.git
cd position-manager-skill
./install-custom.sh
```

This installs with configurable options for:
- Which DEXes to enable (Orca, Raydium, Meteora, or all)
- Alert channels (Discord, Telegram, email)
- RPC provider selection
- Database setup (PostgreSQL, SQLite, or cloud)

### Standard Install (Automation)

```bash
git clone https://github.com/YOUR_USERNAME/position-manager-skill.git
cd position-manager-skill
./install.sh
```

Installs with recommended defaults:
- All three DEXes enabled
- Console alerts only
- Helius RPC
- SQLite database (zero-config)

### If You Already Have solana-dev-skill

The skill automatically detects and extends your existing `solana-dev-skill` installation. No additional configuration needed.

## Usage Examples

### Track All Positions Across DEXes

```bash
# Monitor all your CLMM positions
/position-manager track-all

# Get summary with IL calculations
/position-manager summary

# Filter by specific DEX
/position-manager track --dex orca
```

### Set Up Range Alerts

```bash
# Configure out-of-range alerts
/position-manager alert --type out-of-range --threshold 0.9 --channel discord

# Set IL warning threshold
/position-manager alert --type impermanent-loss --threshold 0.05 --channel telegram
```

### Get Rebalancing Suggestions

```bash
# AI-powered rebalance analysis
/position-manager analyze --position <POSITION_ADDRESS>

# Get specific rebalance transaction
/position-manager rebalance --position <POSITION_ADDRESS> --strategy centered

# Preview before executing
/position-manager rebalance --position <POSITION_ADDRESS> --preview-only
```

### Fee Management

```bash
# Claim all fees across all DEXes
/position-manager claim-all

# Claim fees for specific position
/position-manager claim --position <POSITION_ADDRESS>

# Auto-reinvest fees into same position
/position-manager claim --position <POSITION_ADDRESS> --reinvest
```

### Cross-DEX Strategy

```bash
# Compare yields across DEXes for same pair
/position-manager compare --pair SOL/USDC

# Suggest optimal liquidity distribution
/position-manager optimize --pair SOL/USDC --total-capital 10000

# Execute cross-DEX rebalance
/position-manager cross-rebalance --from orca --to raydium --amount 5000
```

## Repository Structure

```
position-manager-skill/
├── skill/
│   ├── SKILL.md                    # Entry point with progressive disclosure
│   ├── position-tracking.md        # Multi-DEX position monitoring
│   ├── impermanent-loss.md         # IL calculation and analysis
│   ├── range-alerts.md             # Alert system configuration
│   ├── rebalancing.md              # Rebalancing strategies and execution
│   ├── fee-optimization.md         # Fee claiming and reinvestment
│   ├── orca-integration.md         # Orca Whirlpools specifics
│   ├── raydium-integration.md      # Raydium CLMM specifics
│   ├── meteora-integration.md      # Meteora DLMM specifics
│   └── cross-dex-strategies.md    # Multi-DEX arbitrage and distribution
├── agents/
│   ├── position-monitor.md         # Background monitoring agent
│   ├── alert-engine.md             # Alert generation and delivery
│   └── rebalance-advisor.md        # AI rebalancing recommendations
├── commands/
│   ├── track.md                    # Position tracking commands
│   ├── alert.md                    # Alert configuration
│   ├── rebalance.md                # Rebalancing operations
│   └── claim.md                    # Fee management
├── rules/
│   ├── clmm-safety.md              # Safety checks for CLMM operations
│   └── transaction-validation.md   # Transaction validation rules
├── install.sh                      # Standard installer
├── install-custom.sh               # Custom installer with options
├── CLAUDE.md                       # Claude Code configuration
├── README.md                       # This file
└── LICENSE                         # MIT License
```

## Development Workflow

### Adding New DEX Support

1. Create integration file: `skill/<dex>-integration.md`
2. Add SDK-specific patterns and API endpoints
3. Update `skill/SKILL.md` routing
4. Add corresponding commands in `commands/`
5. Test with mainnet positions (small amounts first)

### Extending Alert Types

1. Define alert logic in `skill/range-alerts.md`
2. Update `agents/alert-engine.md` with new alert generation
3. Add command configuration in `commands/alert.md`
4. Test alert delivery through configured channels

### Custom Rebalancing Strategies

1. Document strategy in `skill/rebalancing.md`
2. Add algorithm to `agents/rebalance-advisor.md`
3. Create command in `commands/rebalance.md`
4. Backtest against historical data

## Agents

### position-monitor
Background agent that:
- Polls position data every 30 seconds via WebSocket
- Updates local database with current state
- Calculates real-time IL and fee accrual
- Triggers alert engine when thresholds breached

### alert-engine
Generates and delivers alerts:
- Formats alerts for Discord/Telegram/email
- Aggregates multiple alerts to prevent spam
- Maintains alert history and cooldown periods
- Provides actionable recommendations in alerts

### rebalance-advisor
AI-powered analysis:
- Analyzes historical price volatility
- Compares current position performance to optimal ranges
- Suggests rebalance timing and new ranges
- Estimates transaction costs vs. expected gains

## Commands

### /position-manager track
Track positions across DEXes with various filters and output formats.

### /position-manager alert
Configure alert thresholds and delivery channels.

### /position-manager rebalance
Execute or preview rebalancing operations with different strategies.

### /position-manager claim
Claim and optionally reinvest fees across positions.

## Related Skills

- [solana-dev-skill](https://github.com/solana-foundation/solana-dev-skill) - Core Solana development
- [solana-game-skill](https://github.com/solanabr/solana-game-skill) - Game development patterns
- [jup-ag/agent-skills](https://github.com/jup-ag/agent-skills) - Jupiter integration

## Contributing

Contributions welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Update documentation
5. Submit a PR with clear description

## License

MIT License - see [LICENSE](LICENSE) file for details.

## Safety & Best Practices

- **Always test on devnet first** before mainnet operations
- **Start with small positions** when testing new strategies
- **Use read-only mode** for initial monitoring setup
- **Enable transaction previews** before executing rebalances
- **Keep private keys secure** - never commit them to repo
- **Monitor gas costs** - rebalancing should exceed transaction fees
- **Diversify across DEXes** to reduce platform-specific risks

## Support

For issues, questions, or contributions:
- Open an issue on GitHub
- Contact: israeldavid1999"gmail.com
- Documentation: Full skill docs in `skill/` directory
