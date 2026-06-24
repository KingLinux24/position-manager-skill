#!/bin/bash

# Installs with recommended defaults.
# For custom options, use ./install-custom.sh

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Standard defaults
DEXES="orca,raydium,meteora"
ALERT_CHANNELS="console"
RPC_PROVIDER="helius"
DATABASE_TYPE="sqlite"

echo -e "${GREEN}Installing Solana CLMM Position Manager Skill${NC}"
echo "=========================================="
echo ""
echo "Configuration:"
echo "  DEXes: $DEXES"
echo "  Alert Channels: $ALERT_CHANNELS"
echo "  RPC Provider: $RPC_PROVIDER"
echo "  Database: $DATABASE_TYPE"
echo ""

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --help)
      echo "Usage: ./install.sh [options]"
      echo ""
      echo "Options:"
      echo "  --help              Show this help message"
      echo ""
      echo "For custom installation options, use ./install-custom.sh"
      exit 0
      ;;
    *)
      echo -e "${RED}Unknown option: $1${NC}"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
  shift
done

# Main
main() {
  # Create directories
  echo -e "${YELLOW}Creating directories...${NC}"
  mkdir -p ~/.position-manager
  mkdir -p ~/.position-manager/skill
  mkdir -p ~/.position-manager/agents
  mkdir -p ~/.position-manager/commands
  mkdir -p ~/.position-manager/rules
  
  # Copy skill files
  echo -e "${YELLOW}Copying skill files...${NC}"
  cp -r skill/* ~/.position-manager/skill/
  
  # Copy agent files
  echo -e "${YELLOW}Copying agent files...${NC}"
  cp -r agents/* ~/.position-manager/agents/
  
  # Copy command files
  echo -e "${YELLOW}Copying command files...${NC}"
  cp -r commands/* ~/.position-manager/commands/
  
  # Copy rule files
  echo -e "${YELLOW}Copying rule files...${NC}"
  cp -r rules/* ~/.position-manager/rules/ 2>/dev/null || true
  
  # Create config file
  echo -e "${YELLOW}Creating configuration file...${NC}"
  cat > ~/.position-manager/config.json << EOF
{
  "dexes": ["${DEXES//,/\", \"}"],
  "alertChannels": ["${ALERT_CHANNELS//,/\", \"}"],
  "rpcProvider": "${RPC_PROVIDER}",
  "database": {
    "type": "${DATABASE_TYPE}"
  },
  "thresholds": {
    "outOfRange": 0.9,
    "impermanentLoss": 0.05,
    "feeClaimable": 100
  },
  "cooldowns": {
    "outOfRange": 3600000,
    "impermanentLoss": 7200000,
    "feeClaimable": 86400000
  }
}
EOF
  
  # Initialize SQLite database if using SQLite
  if [ "$DATABASE_TYPE" = "sqlite" ]; then
    echo -e "${YELLOW}Initializing SQLite database...${NC}"
    sqlite3 ~/.position-manager/positions.db << EOF
CREATE TABLE IF NOT EXISTS positions (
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
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS alerts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  position_id VARCHAR(255) NOT NULL,
  type VARCHAR(50) NOT NULL,
  data TEXT NOT NULL,
  sent BOOLEAN DEFAULT 0,
  acknowledged BOOLEAN DEFAULT 0,
  timestamp INTEGER DEFAULT (strftime('%s', 'now'))
);
EOF
  fi
  
  # Install CLAUDE.md
  echo -e "${YELLOW}Installing CLAUDE.md...${NC}"
  cp CLAUDE.md ~/.position-manager/ 2>/dev/null || echo "No CLAUDE.md found, skipping"
  
  # Done
  echo ""
  echo -e "${GREEN}Installation complete!${NC}"
  echo ""
  echo "Next steps:"
  echo "  1. Set your wallet address: export WALLET_ADDRESS=<your_address>"
  echo "  2. Set RPC URL: export RPC_URL=https://mainnet.helius-rpc.com"
  echo "  3. Configure alert channels (optional): edit ~/.position-manager/config.json"
  echo "  4. Start monitoring: position-monitor start"
  echo ""
  echo "For custom installation options, run: ./install-custom.sh --help"
}

# Run main
main
