# Solana CLMM Position Manager

This is a Claude Code skill for managing concentrated liquidity positions across Solana's major CLMM DEXes: Orca Whirlpools, Raydium CLMM, and Meteora DLMM.

## What This Skill Does

- **Track positions** across Orca, Raydium, and Meteora in real-time
- **Calculate impermanent loss** with historical context
- **Alert on out-of-range positions** via Discord, Telegram, or email
- **Suggest rebalances** using AI-powered strategies
- **Optimize fee claiming** with reinvestment options
- **Compare yields** across DEXes for optimal capital allocation

## Quick Start

1. Install the skill:
```bash
./install.sh
```

2. Configure your environment:
```bash
export WALLET_ADDRESS=your_wallet_address
export RPC_URL=https://mainnet.helius-rpc.com
```

3. Track your positions:
```bash
/position-manager track --all
```

## Commands

### /position-manager track
Track positions across DEXes with filtering options.

### /position-manager alert
Configure alert thresholds and delivery channels.

### /position-manager rebalance
Execute or preview rebalancing operations.

### /position-manager claim
Claim and optionally reinvest fees.

## Skill Files

This skill uses progressive disclosure - load skill files only when needed:

- `skill/SKILL.md` - Entry point with routing to all skill files
- `skill/position-tracking.md` - Position monitoring and discovery
- `skill/impermanent-loss.md` - IL calculation and analysis
- `skill/range-alerts.md` - Alert system configuration
- `skill/rebalancing.md` - Rebalancing strategies
- `skill/fee-optimization.md` - Fee claiming and reinvestment
- `skill/orca-integration.md` - Orca-specific patterns
- `skill/raydium-integration.md` - Raydium-specific patterns
- `skill/meteora-integration.md` - Meteora-specific patterns
- `skill/cross-dex-strategies.md` - Multi-DEX strategies

## Agents

- `agents/position-monitor.md` - Background monitoring agent
- `agents/alert-engine.md` - Alert generation and delivery
- `agents/rebalance-advisor.md` - AI rebalancing recommendations

## Commands Reference

- `commands/track.md` - Position tracking commands
- `commands/alert.md` - Alert configuration
- `commands/rebalance.md` - Rebalancing operations
- `commands/claim.md` - Fee management

## Extends

This skill extends `solana-dev-skill` for core Solana development patterns. For program development (Anchor, Pinocchio), transaction building, and RPC interactions, delegate to the core skill.

## Safety Rules

- Always preview rebalances before executing
- Use read-only mode for initial monitoring
- Test on devnet before mainnet operations
- Never commit private keys or sensitive data
- Validate transaction costs before execution
- Respect rate limits for RPC calls

## Configuration

Configuration is stored in `~/.position-manager/config.json` and can be customized via environment variables or the install script.

## Support

For issues or contributions, see the README.md or open an issue on GitHub.
