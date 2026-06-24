#!/bin/bash

# Custom install with configurable options.

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Defaults
DEXES="orca,raydium,meteora"
ALERT_CHANNELS="console"
RPC_PROVIDER="helius"
DATABASE_TYPE="sqlite"
DATABASE_HOST=""
DATABASE_PORT=""
DATABASE_NAME=""
DATABASE_USER=""
DATABASE_PASSWORD=""
DISCORD_WEBHOOK=""
TELEGRAM_BOT_TOKEN=""
TELEGRAM_CHAT_ID=""
SMTP_HOST=""
SMTP_PORT=""
SMTP_USER=""
SMTP_PASSWORD=""
EMAIL_FROM=""
EMAIL_TO=""

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --help)
      echo "Usage: ./install-custom.sh [options]"
      echo ""
      echo "Options:"
      echo "  --dexes <list>           Comma-separated list of DEXes (default: orca,raydium,meteora)"
      echo "                           Options: orca, raydium, meteora"
      echo "  --alert-channels <list>  Comma-separated list of alert channels (default: console)"
      echo "                           Options: console, discord, telegram, email"
      echo "  --rpc-provider <name>    RPC provider (default: helius)"
      echo "                           Options: helius, triton"
      echo "  --database-type <type>   Database type (default: sqlite)"
      echo "                           Options: sqlite, postgresql"
      echo "  --database-host <host>   Database host (for postgresql)"
      echo "  --database-port <port>   Database port (for postgresql)"
      echo "  --database-name <name>   Database name (for postgresql)"
      echo "  --database-user <user>   Database user (for postgresql)"
      echo "  --database-password <pass> Database password (for postgresql)"
      echo "  --discord-webhook <url>  Discord webhook URL"
      echo "  --telegram-bot-token <token> Telegram bot token"
      echo "  --telegram-chat-id <id>  Telegram chat ID"
      echo "  --smtp-host <host>       SMTP host (for email alerts)"
      echo "  --smtp-port <port>       SMTP port (for email alerts)"
      echo "  --smtp-user <user>       SMTP user (for email alerts)"
      echo "  --smtp-password <pass>   SMTP password (for email alerts)"
      echo "  --email-from <address>   From email address (for email alerts)"
      echo "  --email-to <address>     To email address (for email alerts)"
      echo "  --help                   Show this help message"
      echo ""
      echo "Examples:"
      echo "  ./install-custom.sh --dexes orca,raydium --alert-channels discord"
      echo "  ./install-custom.sh --database-type postgresql --database-host localhost"
      echo "  ./install-custom.sh --alert-channels discord,telegram,email --discord-webhook https://..."
      exit 0
      ;;
    --dexes)
      DEXES="$2"
      shift 2
      ;;
    --alert-channels)
      ALERT_CHANNELS="$2"
      shift 2
      ;;
    --rpc-provider)
      RPC_PROVIDER="$2"
      shift 2
      ;;
    --database-type)
      DATABASE_TYPE="$2"
      shift 2
      ;;
    --database-host)
      DATABASE_HOST="$2"
      shift 2
      ;;
    --database-port)
      DATABASE_PORT="$2"
      shift 2
      ;;
    --database-name)
      DATABASE_NAME="$2"
      shift 2
      ;;
    --database-user)
      DATABASE_USER="$2"
      shift 2
      ;;
    --database-password)
      DATABASE_PASSWORD="$2"
      shift 2
      ;;
    --discord-webhook)
      DISCORD_WEBHOOK="$2"
      shift 2
      ;;
    --telegram-bot-token)
      TELEGRAM_BOT_TOKEN="$2"
      shift 2
      ;;
    --telegram-chat-id)
      TELEGRAM_CHAT_ID="$2"
      shift 2
      ;;
    --smtp-host)
      SMTP_HOST="$2"
      shift 2
      ;;
    --smtp-port)
      SMTP_PORT="$2"
      shift 2
      ;;
    --smtp-user)
      SMTP_USER="$2"
      shift 2
      ;;
    --smtp-password)
      SMTP_PASSWORD="$2"
      shift 2
      ;;
    --email-from)
      EMAIL_FROM="$2"
      shift 2
      ;;
    --email-to)
      EMAIL_TO="$2"
      shift 2
      ;;
    *)
      echo -e "${RED}Unknown option: $1${NC}"
      echo "Use --help for usage information"
      exit 1
      ;;
  esac
done

# Validate DEXes
IFS=',' read -ra DEX_ARRAY <<< "$DEXES"
for dex in "${DEX_ARRAY[@]}"; do
  if [[ ! "$dex" =~ ^(orca|raydium|meteora)$ ]]; then
    echo -e "${RED}Invalid DEX: $dex${NC}"
    echo "Valid options: orca, raydium, meteora"
    exit 1
  fi
done

# Validate alert channels
IFS=',' read -ra CHANNEL_ARRAY <<< "$ALERT_CHANNELS"
for channel in "${CHANNEL_ARRAY[@]}"; do
  if [[ ! "$channel" =~ ^(console|discord|telegram|email)$ ]]; then
    echo -e "${RED}Invalid alert channel: $channel${NC}"
    echo "Valid options: console, discord, telegram, email"
    exit 1
  fi
done

# Validate RPC provider
if [[ ! "$RPC_PROVIDER" =~ ^(helius|triton)$ ]]; then
  echo -e "${RED}Invalid RPC provider: $RPC_PROVIDER${NC}"
  echo "Valid options: helius, triton"
  exit 1
fi

# Validate database type
if [[ ! "$DATABASE_TYPE" =~ ^(sqlite|postgresql)$ ]]; then
  echo -e "${RED}Invalid database type: $DATABASE_TYPE${NC}"
  echo "Valid options: sqlite, postgresql"
  exit 1
fi

# If PostgreSQL, require connection details
if [ "$DATABASE_TYPE" = "postgresql" ]; then
  if [ -z "$DATABASE_HOST" ] || [ -z "$DATABASE_NAME" ] || [ -z "$DATABASE_USER" ]; then
    echo -e "${RED}PostgreSQL requires --database-host, --database-name, and --database-user${NC}"
    exit 1
  fi
fi

echo -e "${GREEN}Installing Solana CLMM Position Manager Skill (Custom)${NC}"
echo "=========================================="
echo ""
echo "Configuration:"
echo "  DEXes: $DEXES"
echo "  Alert Channels: $ALERT_CHANNELS"
echo "  RPC Provider: $RPC_PROVIDER"
echo "  Database: $DATABASE_TYPE"
if [ "$DATABASE_TYPE" = "postgresql" ]; then
  echo "  Database Host: $DATABASE_HOST"
  echo "  Database Name: $DATABASE_NAME"
fi
echo ""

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
  
  # Build JSON config
  CONFIG_JSON="{"
  CONFIG_JSON+="\"dexes\": ["
  FIRST=true
  for dex in "${DEX_ARRAY[@]}"; do
    if [ "$FIRST" = true ]; then
      FIRST=false
    else
      CONFIG_JSON+=", "
    fi
    CONFIG_JSON+="\"$dex\""
  done
  CONFIG_JSON+="], "
  
  CONFIG_JSON+="\"alertChannels\": ["
  FIRST=true
  for channel in "${CHANNEL_ARRAY[@]}"; do
    if [ "$FIRST" = true ]; then
      FIRST=false
    else
      CONFIG_JSON+=", "
    fi
    CONFIG_JSON+="\"$channel\""
  done
  CONFIG_JSON+="], "
  
  CONFIG_JSON+="\"rpcProvider\": \"$RPC_PROVIDER\", "
  
  CONFIG_JSON+="\"database\": {"
  CONFIG_JSON+="\"type\": \"$DATABASE_TYPE\""
  if [ "$DATABASE_TYPE" = "postgresql" ]; then
    CONFIG_JSON+=", \"connectionString\": \"postgresql://$DATABASE_USER:$DATABASE_PASSWORD@$DATABASE_HOST:$DATABASE_PORT/$DATABASE_NAME\""
  fi
  CONFIG_JSON+="}, "
  
  CONFIG_JSON+="\"thresholds\": {"
  CONFIG_JSON+="\"outOfRange\": 0.9, "
  CONFIG_JSON+="\"impermanentLoss\": 0.05, "
  CONFIG_JSON+="\"feeClaimable\": 100"
  CONFIG_JSON+="}, "
  
  CONFIG_JSON+="\"cooldowns\": {"
  CONFIG_JSON+="\"outOfRange\": 3600000, "
  CONFIG_JSON+="\"impermanentLoss\": 7200000, "
  CONFIG_JSON+="\"feeClaimable\": 86400000"
  CONFIG_JSON+="}"
  
  # Add alert channel configs
  if [ -n "$DISCORD_WEBHOOK" ]; then
    CONFIG_JSON+=", \"discord\": {\"webhookUrl\": \"$DISCORD_WEBHOOK\", \"enabled\": true}"
  fi
  if [ -n "$TELEGRAM_BOT_TOKEN" ] && [ -n "$TELEGRAM_CHAT_ID" ]; then
    if [ -n "$DISCORD_WEBHOOK" ]; then
      CONFIG_JSON+=", "
    fi
    CONFIG_JSON+="\"telegram\": {\"botToken\": \"$TELEGRAM_BOT_TOKEN\", \"chatId\": \"$TELEGRAM_CHAT_ID\", \"enabled\": true}"
  fi
  if [ -n "$SMTP_HOST" ] && [ -n "$EMAIL_FROM" ] && [ -n "$EMAIL_TO" ]; then
    if [ -n "$DISCORD_WEBHOOK" ] || [ -n "$TELEGRAM_BOT_TOKEN" ]; then
      CONFIG_JSON+=", "
    fi
    CONFIG_JSON+="\"email\": {"
    CONFIG_JSON+="\"smtp\": {"
    CONFIG_JSON+="\"host\": \"$SMTP_HOST\", "
    CONFIG_JSON+="\"port\": $SMTP_PORT, "
    CONFIG_JSON+="\"user\": \"$SMTP_USER\", "
    CONFIG_JSON+="\"password\": \"$SMTP_PASSWORD\""
    CONFIG_JSON+="}, "
    CONFIG_JSON+="\"from\": \"$EMAIL_FROM\", "
    CONFIG_JSON+="\"to\": \"$EMAIL_TO\", "
    CONFIG_JSON+="\"enabled\": true"
    CONFIG_JSON+="}"
  fi
  
  CONFIG_JSON+="}"
  
  echo "$CONFIG_JSON" > ~/.position-manager/config.json
  
  # Initialize database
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

CREATE TABLE IF NOT EXISTS il_snapshots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  position_id VARCHAR(255) NOT NULL,
  percentage REAL NOT NULL,
  absolute REAL NOT NULL,
  current_value REAL NOT NULL,
  hodl_value REAL NOT NULL,
  fees_earned REAL DEFAULT 0,
  timestamp INTEGER DEFAULT (strftime('%s', 'now'))
);

CREATE TABLE IF NOT EXISTS fee_claims (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  position_id VARCHAR(255) NOT NULL,
  wallet_address VARCHAR(255) NOT NULL,
  dex VARCHAR(50) NOT NULL,
  pair VARCHAR(50) NOT NULL,
  fees TEXT NOT NULL,
  signature VARCHAR(255) NOT NULL,
  timestamp INTEGER DEFAULT (strftime('%s', 'now'))
);
EOF
  elif [ "$DATABASE_TYPE" = "postgresql" ]; then
    echo -e "${YELLOW}PostgreSQL database setup required...${NC}"
    echo "Please run the following SQL commands on your PostgreSQL server:"
    echo ""
    echo "CREATE DATABASE $DATABASE_NAME;"
    echo "CREATE USER $DATABASE_USER WITH PASSWORD '$DATABASE_PASSWORD';"
    echo "GRANT ALL PRIVILEGES ON DATABASE $DATABASE_NAME TO $DATABASE_USER;"
    echo ""
    echo "Then run the schema from skill/position-tracking.md"
  fi
  
  # Install CLAUDE.md
  echo -e "${YELLOW}Installing CLAUDE.md...${NC}"
  cp CLAUDE.md ~/.position-manager/ 2>/dev/null || echo "No CLAUDE.md found, skipping"
  
  # Create environment file template
  echo -e "${YELLOW}Creating .env template...${NC}"
  cat > ~/.position-manager/.env.template << EOF
# Wallet Configuration
WALLET_ADDRESS=your_wallet_address_here

# RPC Configuration
RPC_URL=https://mainnet.helius-rpc.com
WS_URL=wss://mainnet.helius-rpc.com

# Alert Channels (optional)
DISCORD_WEBHOOK_URL=$DISCORD_WEBHOOK
TELEGRAM_BOT_TOKEN=$TELEGRAM_BOT_TOKEN
TELEGRAM_CHAT_ID=$TELEGRAM_CHAT_ID

# Email Configuration (optional)
SMTP_HOST=$SMTP_HOST
SMTP_PORT=$SMTP_PORT
SMTP_USER=$SMTP_USER
SMTP_PASSWORD=$SMTP_PASSWORD
EMAIL_FROM=$EMAIL_FROM
EMAIL_TO=$EMAIL_TO

# Database Configuration (for PostgreSQL)
DATABASE_URL=postgresql://$DATABASE_USER:$DATABASE_PASSWORD@$DATABASE_HOST:$DATABASE_PORT/$DATABASE_NAME

# Alert Thresholds (optional)
ALERT_OUT_OF_RANGE_THRESHOLD=0.9
ALERT_IL_THRESHOLD=0.05
ALERT_FEE_THRESHOLD=100

# Alert Cooldowns (optional, in milliseconds)
ALERT_OUT_OF_RANGE_COOLDOWN=3600000
ALERT_IL_COOLDOWN=7200000
ALERT_FEE_COOLDOWN=86400000
EOF
  
  # Done
  echo ""
  echo -e "${GREEN}Installation complete!${NC}"
  echo ""
  echo "Next steps:"
  echo "  1. Copy .env.template to .env: cp ~/.position-manager/.env.template ~/.position-manager/.env"
  echo "  2. Edit .env with your configuration: nano ~/.position-manager/.env"
  echo "  3. Set your wallet address in .env"
  echo "  4. Start monitoring: position-monitor start"
  echo ""
  echo "Configuration file: ~/.position-manager/config.json"
  echo "Environment template: ~/.position-manager/.env.template"
}

# Run main
main
