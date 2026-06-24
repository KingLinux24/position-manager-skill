# Range Alerts

## Overview

Automated alert system for CLMM position monitoring. Alerts trigger when positions go out of range, when impermanent loss exceeds thresholds, or when fees become claimable. Supports multiple delivery channels including Discord, Telegram, and email.

## Alert Types

### 1. Out-of-Range Alert

Triggers when the current pool price moves outside the position's price range.

**Default threshold**: Price moves >90% to position boundary (configurable 70-95%)

```typescript
interface OutOfRangeAlert {
  type: 'out-of-range';
  positionId: string;
  dex: 'orca' | 'raydium' | 'meteora';
  pair: string; // e.g., "SOL/USDC"
  currentPrice: number;
  range: { lower: number; upper: number };
  distanceFromRange: number; // How far outside the range (as percentage)
  timestamp: number;
}
```

**Configuration**:

```typescript
const outOfRangeConfig = {
  enabled: true,
  threshold: 0.9, // Alert when 90% to boundary
  cooldown: 3600000, // 1 hour cooldown between alerts
  channels: ['discord', 'telegram']
};
```

### 2. Impermanent Loss Alert

Triggers when impermanent loss exceeds a configured threshold.

**Default threshold**: 5% IL (configurable 1-20%)

```typescript
interface ImpermanentLossAlert {
  type: 'impermanent-loss';
  positionId: string;
  dex: 'orca' | 'raydium' | 'meteora';
  pair: string;
  currentIL: number; // Current IL percentage
  threshold: number; // Threshold that was exceeded
  feesEarned: number; // Fees earned to offset IL
  netReturn: number; // Net return after accounting for fees
  timestamp: number;
}
```

**Configuration**:

```typescript
const ilAlertConfig = {
  enabled: true,
  warningThreshold: 0.05, // 5% warning
  criticalThreshold: 0.10, // 10% critical
  extremeThreshold: 0.20, // 20% extreme
  cooldown: 7200000, // 2 hour cooldown
  channels: ['discord', 'telegram', 'email']
};
```

### 3. Fee Claimable Alert

Triggers when claimable fees exceed a configured threshold.

**Default threshold**: $100 in fees (configurable $10-$1000)

```typescript
interface FeeClaimableAlert {
  type: 'fee-claimable';
  positionId: string;
  dex: 'orca' | 'raydium' | 'meteora';
  pair: string;
  fees: {
    tokenA: number;
    tokenB: number;
    valueUsd: number;
  };
  threshold: number;
  timestamp: number;
}
```

**Configuration**:

```typescript
const feeAlertConfig = {
  enabled: true,
  threshold: 100, // $100 default
  cooldown: 86400000, // 24 hour cooldown
  channels: ['discord']
};
```

### 4. Rebalance Suggestion Alert

AI-generated rebalancing suggestions based on position performance.

```typescript
interface RebalanceSuggestionAlert {
  type: 'rebalance-suggestion';
  positionId: string;
  dex: 'orca' | 'raydium' | 'meteora';
  pair: string;
  strategy: string;
  reason: string;
  currentRange: { lower: number; upper: number };
  suggestedRange: { lower: number; upper: number };
  expectedBenefit: number;
  transactionCost: number;
  urgency: 'low' | 'medium' | 'high';
  timestamp: number;
}
```

### 5. Price Movement Alert

Alerts on significant price movements that may affect positions.

```typescript
interface PriceMovementAlert {
  type: 'price-movement';
  poolAddress: string;
  pair: string;
  oldPrice: number;
  newPrice: number;
  percentChange: number;
  affectedPositions: string[]; // Position IDs affected
  timestamp: number;
}
```

## Alert Engine

### Setup

```typescript
import { AlertEngine } from './alert-engine';

const alertEngine = new AlertEngine({
  database: dbConnection,
  channels: {
    discord: {
      webhookUrl: process.env.DISCORD_WEBHOOK_URL,
      enabled: true
    },
    telegram: {
      botToken: process.env.TELEGRAM_BOT_TOKEN,
      chatId: process.env.TELEGRAM_CHAT_ID,
      enabled: true
    },
    email: {
      smtp: {
        host: process.env.SMTP_HOST,
        port: parseInt(process.env.SMTP_PORT || '587'),
        user: process.env.SMTP_USER,
        password: process.env.SMTP_PASSWORD
      },
      from: process.env.EMAIL_FROM,
      to: process.env.EMAIL_TO,
      enabled: true
    }
  },
  thresholds: {
    outOfRange: 0.9,
    impermanentLoss: 0.05,
    feeClaimable: 100
  },
  cooldowns: {
    outOfRange: 3600000,
    impermanentLoss: 7200000,
    feeClaimable: 86400000
  }
});
```

### Alert Generation

```typescript
// Check position for out-of-range condition
async function checkOutOfRange(position: CLMMPosition): Promise<void> {
  const currentPrice = position.range.currentPrice;
  const lowerPrice = position.range.lowerPrice;
  const upperPrice = position.range.upperPrice;
  
  // Calculate distance to nearest boundary
  let distanceToBoundary;
  if (currentPrice < lowerPrice) {
    distanceToBoundary = (lowerPrice - currentPrice) / lowerPrice;
  } else if (currentPrice > upperPrice) {
    distanceToBoundary = (currentPrice - upperPrice) / upperPrice;
  } else {
    // In range - check how close to boundary
    const distanceToLower = (currentPrice - lowerPrice) / lowerPrice;
    const distanceToUpper = (upperPrice - currentPrice) / upperPrice;
    distanceToBoundary = Math.min(distanceToLower, distanceToUpper);
  }
  
  // Check if threshold exceeded
  const threshold = alertEngine.thresholds.outOfRange;
  if (distanceToBoundary > threshold) {
    // Check cooldown
    const lastAlert = await alertEngine.getLastAlertTime(position.id, 'out-of-range');
    const cooldown = alertEngine.cooldowns.outOfRange;
    
    if (Date.now() - lastAlert > cooldown) {
      const alert: OutOfRangeAlert = {
        type: 'out-of-range',
        positionId: position.id,
        dex: position.dex,
        pair: `${position.pool.tokenA.symbol}/${position.pool.tokenB.symbol}`,
        currentPrice,
        range: { lower: lowerPrice, upper: upperPrice },
        distanceFromRange: distanceToBoundary,
        timestamp: Date.now()
      };
      
      await alertEngine.send(alert);
    }
  }
}
```

### Cooldown Management

Alerts use cooldowns to prevent spam:

```typescript
class AlertEngine {
  async checkCooldown(positionId: string, alertType: string): Promise<boolean> {
    const lastAlert = await this.getLastAlertTime(positionId, alertType);
    const cooldown = this.cooldowns[alertType];
    
    return Date.now() - lastAlert > cooldown;
  }
  
  async recordAlert(alert: Alert): Promise<void> {
    await this.database.insert('alerts', {
      position_id: alert.positionId,
      type: alert.type,
      data: JSON.stringify(alert),
      timestamp: Date.now()
    });
  }
}
```

## Delivery Channels

### Discord

```typescript
async function sendToDiscord(alert: Alert, webhookUrl: string): Promise<void> {
  const embed = {
    title: formatAlertTitle(alert),
    description: formatAlertMessage(alert),
    color: getAlertColor(alert),
    fields: formatAlertFields(alert),
    timestamp: new Date(alert.timestamp).toISOString()
  };
  
  const payload = {
    embeds: [embed]
  };
  
  const response = await fetch(webhookUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });
  
  if (!response.ok) {
    throw new Error(`Discord webhook failed: ${response.statusText}`);
  }
}

function getAlertColor(alert: Alert): number {
  switch (alert.type) {
    case 'out-of-range': return 0xFF0000; // Red
    case 'impermanent-loss': 
      return (alert as ImpermanentLossAlert).currentIL > 0.10 ? 0xFF0000 : 0xFFA500; // Red or orange
    case 'fee-claimable': return 0x00FF00; // Green
    case 'rebalance-suggestion': return 0x00BFFF; // Blue
    default: return 0x808080; // Gray
  }
}
```

### Telegram

```typescript
async function sendToTelegram(alert: Alert, botToken: string, chatId: string): Promise<void> {
  const message = formatTelegramMessage(alert);
  
  const url = `https://api.telegram.org/bot${botToken}/sendMessage`;
  const payload = {
    chat_id: chatId,
    text: message,
    parse_mode: 'Markdown',
    disable_web_page_preview: true
  };
  
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });
  
  if (!response.ok) {
    throw new Error(`Telegram API failed: ${response.statusText}`);
  }
}

function formatTelegramMessage(alert: Alert): string {
  const emoji = getAlertEmoji(alert);
  const title = formatAlertTitle(alert);
  const body = formatAlertMessage(alert);
  
  return `${emoji} *${title}*\n\n${body}`;
}

function getAlertEmoji(alert: Alert): string {
  switch (alert.type) {
    case 'out-of-range': return '🚨';
    case 'impermanent-loss': return '⚠️';
    case 'fee-claimable': return '💰';
    case 'rebalance-suggestion': return '🔄';
    default: return 'ℹ️';
  }
}
```

### Email

```typescript
import nodemailer from 'nodemailer';

async function sendEmail(alert: Alert, smtpConfig: SMTPConfig): Promise<void> {
  const transporter = nodemailer.createTransport({
    host: smtpConfig.host,
    port: smtpConfig.port,
    secure: smtpConfig.port === 465,
    auth: {
      user: smtpConfig.user,
      pass: smtpConfig.password
    }
  });
  
  const mailOptions = {
    from: smtpConfig.from,
    to: smtpConfig.to,
    subject: `[CLMM Alert] ${formatAlertTitle(alert)}`,
    html: formatEmailHTML(alert)
  };
  
  await transporter.sendMail(mailOptions);
}

function formatEmailHTML(alert: Alert): string {
  return `
    <h2>${formatAlertTitle(alert)}</h2>
    <table style="border-collapse: collapse; width: 100%;">
      ${formatAlertFields(alert).map(field => `
        <tr>
          <td style="border: 1px solid #ddd; padding: 8px; font-weight: bold;">${field.name}</td>
          <td style="border: 1px solid #ddd; padding: 8px;">${field.value}</td>
        </tr>
      `).join('')}
    </table>
    <p><em>Timestamp: ${new Date(alert.timestamp).toLocaleString()}</em></p>
  `;
}
```

## Alert Aggregation

To prevent alert spam, aggregate similar alerts:

```typescript
class AlertAggregator {
  private buffer: Map<string, Alert[]> = new Map();
  private flushInterval: number = 60000; // Flush every minute
  
  async addAlert(alert: Alert): Promise<void> {
    const key = this.getAggregationKey(alert);
    
    if (!this.buffer.has(key)) {
      this.buffer.set(key, []);
    }
    
    this.buffer.get(key)!.push(alert);
    
    // Flush if buffer is full
    if (this.buffer.get(key)!.length >= 5) {
      await this.flush(key);
    }
  }
  
  private getAggregationKey(alert: Alert): string {
    // Aggregate by type and position
    return `${alert.type}:${alert.positionId}`;
  }
  
  async flush(key: string): Promise<void> {
    const alerts = this.buffer.get(key);
    if (!alerts || alerts.length === 0) return;
    
    // Send aggregated alert
    const aggregatedAlert = this.aggregateAlerts(alerts);
    await alertEngine.send(aggregatedAlert);
    
    this.buffer.delete(key);
  }
  
  private aggregateAlerts(alerts: Alert[]): Alert {
    const first = alerts[0];
    
    if (first.type === 'fee-claimable') {
      // Sum up fees
      const totalFees = alerts.reduce((sum, a) => sum + (a as FeeClaimableAlert).fees.valueUsd, 0);
      return {
        ...first,
        fees: { ...first.fees, valueUsd: totalFees },
        count: alerts.length
      };
    }
    
    // For other types, just send the most recent
    return alerts[alerts.length - 1];
  }
}
```

## Alert Formatting

### Format Alert Title

```typescript
function formatAlertTitle(alert: Alert): string {
  switch (alert.type) {
    case 'out-of-range':
      const oor = alert as OutOfRangeAlert;
      return `Position Out of Range: ${oor.pair} on ${oor.dex}`;
    case 'impermanent-loss':
      const il = alert as ImpermanentLossAlert;
      return `High Impermanent Loss: ${il.pair} on ${il.dex} (${il.currentIL.toFixed(2)}%)`;
    case 'fee-claimable':
      const fee = alert as FeeClaimableAlert;
      return `Fees Ready to Claim: ${fee.pair} on ${fee.dex} ($${fee.fees.valueUsd.toFixed(2)})`;
    case 'rebalance-suggestion':
      const rs = alert as RebalanceSuggestionAlert;
      return `Rebalance Suggestion: ${rs.pair} on ${rs.dex}`;
    default:
      return 'CLMM Position Alert';
  }
}
```

### Format Alert Message

```typescript
function formatAlertMessage(alert: Alert): string {
  switch (alert.type) {
    case 'out-of-range':
      const oor = alert as OutOfRangeAlert;
      return `
        Position has gone out of range!
        
        **Current Price**: $${oor.currentPrice.toFixed(6)}
        **Range**: $${oor.range.lower.toFixed(6)} - $${oor.range.upper.toFixed(6)}
        **Distance from Range**: ${(oor.distanceFromRange * 100).toFixed(1)}%
        
        Consider rebalancing to resume fee earning.
      `;
    case 'impermanent-loss':
      const il = alert as ImpermanentLossAlert;
      return `
        Impermanent loss has exceeded threshold.
        
        **Current IL**: ${il.currentIL.toFixed(2)}%
        **Threshold**: ${(il.threshold * 100).toFixed(2)}%
        **Fees Earned**: $${il.feesEarned.toFixed(2)}
        **Net Return**: $${il.netReturn.toFixed(2)}
        
        ${il.netReturn < 0 ? '⚠️ Position is currently unprofitable. Consider rebalancing.' : '✅ Fees are offsetting IL.'}
      `;
    case 'fee-claimable':
      const fee = alert as FeeClaimableAlert;
      return `
        Claimable fees have exceeded threshold.
        
        **Token A Fees**: ${fee.fees.tokenA.toFixed(6)} ${fee.pair.split('/')[0]}
        **Token B Fees**: ${fee.fees.tokenB.toFixed(6)} ${fee.pair.split('/')[1]}
        **Total Value**: $${fee.fees.valueUsd.toFixed(2)}
        
        Run \`/position-manager claim\` to collect fees.
      `;
    case 'rebalance-suggestion':
      const rs = alert as RebalanceSuggestionAlert;
      return `
        AI suggests rebalancing this position.
        
        **Strategy**: ${rs.strategy}
        **Reason**: ${rs.reason}
        **Current Range**: $${rs.currentRange.lower.toFixed(6)} - $${rs.currentRange.upper.toFixed(6)}
        **Suggested Range**: $${rs.suggestedRange.lower.toFixed(6)} - $${rs.suggestedRange.upper.toFixed(6)}
        **Expected Benefit**: $${rs.expectedBenefit.toFixed(2)}
        **Transaction Cost**: $${rs.transactionCost.toFixed(2)}
        **Urgency**: ${rs.urgency}
        
        Run \`/position-manager rebalance --preview\` to see details.
      `;
    default:
      return JSON.stringify(alert, null, 2);
  }
}
```

## Configuration

### Environment Variables

```bash
# Discord
DISCORD_WEBHOOK_URL=https://discord.com/api/webhooks/...

# Telegram
TELEGRAM_BOT_TOKEN=your_bot_token
TELEGRAM_CHAT_ID=your_chat_id

# Email
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USER=your_email@gmail.com
SMTP_PASSWORD=your_app_password
EMAIL_FROM=your_email@gmail.com
EMAIL_TO=your_email@gmail.com

# Alert Thresholds
ALERT_OUT_OF_RANGE_THRESHOLD=0.9
ALERT_IL_THRESHOLD=0.05
ALERT_FEE_THRESHOLD=100

# Cooldowns (milliseconds)
ALERT_OUT_OF_RANGE_COOLDOWN=3600000
ALERT_IL_COOLDOWN=7200000
ALERT_FEE_COOLDOWN=86400000
```

### Configuration File

```typescript
// config/alerts.ts
export const alertConfig = {
  enabled: true,
  channels: {
    discord: {
      enabled: process.env.DISCORD_WEBHOOK_URL !== undefined,
      webhookUrl: process.env.DISCORD_WEBHOOK_URL
    },
    telegram: {
      enabled: process.env.TELEGRAM_BOT_TOKEN !== undefined,
      botToken: process.env.TELEGRAM_BOT_TOKEN,
      chatId: process.env.TELEGRAM_CHAT_ID
    },
    email: {
      enabled: process.env.SMTP_HOST !== undefined,
      smtp: {
        host: process.env.SMTP_HOST,
        port: parseInt(process.env.SMTP_PORT || '587'),
        user: process.env.SMTP_USER,
        password: process.env.SMTP_PASSWORD
      },
      from: process.env.EMAIL_FROM,
      to: process.env.EMAIL_TO
    }
  },
  thresholds: {
    outOfRange: parseFloat(process.env.ALERT_OUT_OF_RANGE_THRESHOLD || '0.9'),
    impermanentLoss: parseFloat(process.env.ALERT_IL_THRESHOLD || '0.05'),
    feeClaimable: parseFloat(process.env.ALERT_FEE_THRESHOLD || '100')
  },
  cooldowns: {
    outOfRange: parseInt(process.env.ALERT_OUT_OF_RANGE_COOLDOWN || '3600000'),
    impermanentLoss: parseInt(process.env.ALERT_IL_COOLDOWN || '7200000'),
    feeClaimable: parseInt(process.env.ALERT_FEE_COOLDOWN || '86400000')
  }
};
```

## Database Schema

```sql
CREATE TABLE alerts (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  type VARCHAR(50) NOT NULL,
  data JSONB NOT NULL,
  sent BOOLEAN DEFAULT FALSE,
  acknowledged BOOLEAN DEFAULT FALSE,
  timestamp TIMESTAMP DEFAULT NOW()
);

CREATE INDEX idx_alerts_position ON alerts(position_id);
CREATE INDEX idx_alerts_type ON alerts(type);
CREATE INDEX idx_alerts_timestamp ON alerts(timestamp);

CREATE TABLE alert_history (
  id SERIAL PRIMARY KEY,
  position_id VARCHAR(255) NOT NULL REFERENCES positions(id),
  alert_type VARCHAR(50) NOT NULL,
  sent_at TIMESTAMP DEFAULT NOW(),
  acknowledged_at TIMESTAMP
);

CREATE INDEX idx_alert_history_position ON alert_history(position_id);
```

## Best Practices

1. **Set appropriate cooldowns** - prevent alert spam but don't miss important events
2. **Use multiple channels** - Discord for real-time, email for archival
3. **Test alert delivery** - verify webhooks and API keys work before relying on them
4. **Aggregate similar alerts** - batch fee claimable alerts to reduce noise
5. **Include actionable information** - always tell user what to do next
6. **Monitor alert delivery** - track failed deliveries and retry
7. **Respect rate limits** - especially for Telegram and email APIs
8. **Use severity levels** - color-code or emoji-code alerts by urgency

## Integration with Position Tracker

Alerts are triggered by position tracker updates:

```typescript
positionTracker.subscribeToPositions(async (update) => {
  // Check out of range
  await checkOutOfRange(update);
  
  // Check IL
  const il = await calculateImpermanentLoss(update);
  await checkImpermanentLoss(update, il);
  
  // Check fees
  await checkFeeClaimable(update);
});
```
