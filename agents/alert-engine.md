# Alert Engine Agent

## Overview

Generates and delivers alerts for CLMM position events. Formats alerts for Discord, Telegram, and email, manages delivery channels, aggregates similar alerts to prevent spam, and maintains alert history with cooldown periods.

## Agent Configuration

```typescript
interface AlertEngineConfig {
  channels: {
    discord?: DiscordConfig;
    telegram?: TelegramConfig;
    email?: EmailConfig;
  };
  thresholds: {
    outOfRange: number;
    impermanentLoss: number;
    feeClaimable: number;
  };
  cooldowns: {
    outOfRange: number;
    impermanentLoss: number;
    feeClaimable: number;
  };
  database: DatabaseConfig;
}

interface DiscordConfig {
  enabled: boolean;
  webhookUrl: string;
}

interface TelegramConfig {
  enabled: boolean;
  botToken: string;
  chatId: string;
}

interface EmailConfig {
  enabled: boolean;
  smtp: {
    host: string;
    port: number;
    user: string;
    password: string;
  };
  from: string;
  to: string;
}
```

## Initialization

```typescript
class AlertEngine {
  private config: AlertEngineConfig;
  private aggregator: AlertAggregator;
  
  constructor(config: AlertEngineConfig) {
    this.config = config;
    this.aggregator = new AlertAggregator();
  }
  
  async initialize(): Promise<void> {
    // Initialize database
    if (this.config.database.type === 'postgresql') {
      this.db = new PostgreSQLDatabase(this.config.database.connectionString);
    } else {
      this.db = new SQLiteDatabase(this.config.database.connectionString);
    }
    
    // Test delivery channels
    await this.testChannels();
  }
  
  private async testChannels(): Promise<void> {
    if (this.config.channels.discord?.enabled) {
      await this.testDiscord();
    }
    
    if (this.config.channels.telegram?.enabled) {
      await this.testTelegram();
    }
    
    if (this.config.channels.email?.enabled) {
      await this.testEmail();
    }
  }
}
```

## Alert Triggering

```typescript
async trigger(alertType: string, data: any): Promise<void> {
  const alert = await this.formatAlert(alertType, data);
  
  // Check cooldown
  const lastAlert = await this.getLastAlertTime(alert.positionId, alertType);
  const cooldown = this.config.cooldowns[alertType] || 3600000; // Default 1 hour
  
  if (Date.now() - lastAlert < cooldown) {
    console.log(`Alert ${alertType} for position ${alert.positionId} is in cooldown`);
    return;
  }
  
  // Add to aggregator
  await this.aggregator.addAlert(alert);
  
  // Record in database
  await this.recordAlert(alert);
}
```

## Alert Formatting

```typescript
private async formatAlert(alertType: string, data: any): Promise<Alert> {
  switch (alertType) {
    case 'out-of-range':
      return this.formatOutOfRangeAlert(data);
    case 'impermanent-loss':
      return this.formatILAlert(data);
    case 'fee-claimable':
      return this.formatFeeAlert(data);
    case 'rebalance-suggestion':
      return this.formatRebalanceAlert(data);
    default:
      throw new Error(`Unknown alert type: ${alertType}`);
  }
}

private formatOutOfRangeAlert(data: CLMMPosition): OutOfRangeAlert {
  const currentPrice = data.range.currentPrice;
  const lowerPrice = data.range.lowerPrice;
  const upperPrice = data.range.upperPrice;
  
  let distanceFromRange: number;
  if (currentPrice < lowerPrice) {
    distanceFromRange = (lowerPrice - currentPrice) / lowerPrice;
  } else if (currentPrice > upperPrice) {
    distanceFromRange = (currentPrice - upperPrice) / upperPrice;
  } else {
    distanceFromRange = 0;
  }
  
  return {
    type: 'out-of-range',
    positionId: data.id,
    dex: data.dex,
    pair: `${data.pool.tokenA.symbol}/${data.pool.tokenB.symbol}`,
    currentPrice,
    range: { lower: lowerPrice, upper: upperPrice },
    distanceFromRange,
    timestamp: Date.now()
  };
}

private formatILAlert(data: any): ImpermanentLossAlert {
  return {
    type: 'impermanent-loss',
    positionId: data.positionId,
    dex: data.dex,
    pair: data.pair,
    currentIL: data.percentage,
    threshold: this.config.thresholds.impermanentLoss,
    feesEarned: data.feesEarned || 0,
    netReturn: data.netReturn || 0,
    timestamp: Date.now()
  };
}

private formatFeeAlert(data: CLMMPosition): FeeClaimableAlert {
  return {
    type: 'fee-claimable',
    positionId: data.id,
    dex: data.dex,
    pair: `${data.pool.tokenA.symbol}/${data.pool.tokenB.symbol}`,
    fees: data.fees,
    threshold: this.config.thresholds.feeClaimable,
    timestamp: Date.now()
  };
}

private formatRebalanceAlert(data: any): RebalanceSuggestionAlert {
  return {
    type: 'rebalance-suggestion',
    positionId: data.positionId,
    dex: data.dex,
    pair: data.pair,
    strategy: data.strategy,
    reason: data.reason,
    currentRange: data.currentRange,
    suggestedRange: data.suggestedRange,
    expectedBenefit: data.expectedBenefit,
    transactionCost: data.transactionCost,
    urgency: data.urgency || 'medium',
    timestamp: Date.now()
  };
}
```

## Alert Delivery

```typescript
async send(alert: Alert): Promise<void> {
  const deliveries: Promise<void>[] = [];
  
  if (this.config.channels.discord?.enabled) {
    deliveries.push(this.sendToDiscord(alert));
  }
  
  if (this.config.channels.telegram?.enabled) {
    deliveries.push(this.sendToTelegram(alert));
  }
  
  if (this.config.channels.email?.enabled) {
    deliveries.push(this.sendEmail(alert));
  }
  
  await Promise.allSettled(deliveries);
}

private async sendToDiscord(alert: Alert): Promise<void> {
  const embed = {
    title: this.getAlertTitle(alert),
    description: this.getAlertMessage(alert),
    color: this.getAlertColor(alert),
    fields: this.getAlertFields(alert),
    timestamp: new Date(alert.timestamp).toISOString()
  };
  
  const payload = { embeds: [embed] };
  
  const response = await fetch(this.config.channels.discord!.webhookUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });
  
  if (!response.ok) {
    throw new Error(`Discord webhook failed: ${response.statusText}`);
  }
}

private async sendToTelegram(alert: Alert): Promise<void> {
  const message = this.formatTelegramMessage(alert);
  
  const url = `https://api.telegram.org/bot${this.config.channels.telegram!.botToken}/sendMessage`;
  const payload = {
    chat_id: this.config.channels.telegram!.chatId,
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

private async sendEmail(alert: Alert): Promise<void> {
  const transporter = nodemailer.createTransport({
    host: this.config.channels.email!.smtp.host,
    port: this.config.channels.email!.smtp.port,
    secure: this.config.channels.email!.smtp.port === 465,
    auth: {
      user: this.config.channels.email!.smtp.user,
      pass: this.config.channels.email!.smtp.password
    }
  });
  
  const mailOptions = {
    from: this.config.channels.email!.from,
    to: this.config.channels.email!.to,
    subject: `[CLMM Alert] ${this.getAlertTitle(alert)}`,
    html: this.formatEmailHTML(alert)
  };
  
  await transporter.sendMail(mailOptions);
}
```

## Alert Formatting Helpers

```typescript
private getAlertTitle(alert: Alert): string {
  switch (alert.type) {
    case 'out-of-range':
      const oor = alert as OutOfRangeAlert;
      return `🚨 Position Out of Range: ${oor.pair} on ${oor.dex}`;
    case 'impermanent-loss':
      const il = alert as ImpermanentLossAlert;
      return `⚠️ High Impermanent Loss: ${il.pair} on ${il.dex} (${il.currentIL.toFixed(2)}%)`;
    case 'fee-claimable':
      const fee = alert as FeeClaimableAlert;
      return `💰 Fees Ready to Claim: ${fee.pair} on ${fee.dex} ($${fee.fees.valueUsd.toFixed(2)})`;
    case 'rebalance-suggestion':
      const rs = alert as RebalanceSuggestionAlert;
      return `🔄 Rebalance Suggestion: ${rs.pair} on ${rs.dex}`;
    default:
      return 'CLMM Position Alert';
  }
}

private getAlertColor(alert: Alert): number {
  switch (alert.type) {
    case 'out-of-range': return 0xFF0000; // Red
    case 'impermanent-loss': 
      return (alert as ImpermanentLossAlert).currentIL > 0.10 ? 0xFF0000 : 0xFFA500;
    case 'fee-claimable': return 0x00FF00; // Green
    case 'rebalance-suggestion': return 0x00BFFF; // Blue
    default: return 0x808080; // Gray
  }
}

private getAlertFields(alert: Alert): Array<{ name: string; value: string; inline: boolean }> {
  const fields: Array<{ name: string; value: string; inline: boolean }> = [];
  
  switch (alert.type) {
    case 'out-of-range':
      const oor = alert as OutOfRangeAlert;
      fields.push({ name: 'DEX', value: oor.dex, inline: true });
      fields.push({ name: 'Pair', value: oor.pair, inline: true });
      fields.push({ name: 'Current Price', value: `$${oor.currentPrice.toFixed(6)}`, inline: true });
      fields.push({ name: 'Range', value: `$${oor.range.lower.toFixed(6)} - $${oor.range.upper.toFixed(6)}`, inline: false });
      fields.push({ name: 'Distance from Range', value: `${(oor.distanceFromRange * 100).toFixed(1)}%`, inline: true });
      break;
      
    case 'impermanent-loss':
      const il = alert as ImpermanentLossAlert;
      fields.push({ name: 'DEX', value: il.dex, inline: true });
      fields.push({ name: 'Pair', value: il.pair, inline: true });
      fields.push({ name: 'Current IL', value: `${il.currentIL.toFixed(2)}%`, inline: true });
      fields.push({ name: 'Threshold', value: `${(il.threshold * 100).toFixed(2)}%`, inline: true });
      fields.push({ name: 'Fees Earned', value: `$${il.feesEarned.toFixed(2)}`, inline: true });
      fields.push({ name: 'Net Return', value: `$${il.netReturn.toFixed(2)}`, inline: true });
      break;
      
    case 'fee-claimable':
      const fee = alert as FeeClaimableAlert;
      fields.push({ name: 'DEX', value: fee.dex, inline: true });
      fields.push({ name: 'Pair', value: fee.pair, inline: true });
      fields.push({ name: 'Token A Fees', value: `${fee.fees.tokenA.toFixed(6)}`, inline: true });
      fields.push({ name: 'Token B Fees', value: `${fee.fees.tokenB.toFixed(6)}`, inline: true });
      fields.push({ name: 'Total Value', value: `$${fee.fees.valueUsd.toFixed(2)}`, inline: true });
      break;
      
    case 'rebalance-suggestion':
      const rs = alert as RebalanceSuggestionAlert;
      fields.push({ name: 'DEX', value: rs.dex, inline: true });
      fields.push({ name: 'Pair', value: rs.pair, inline: true });
      fields.push({ name: 'Strategy', value: rs.strategy, inline: true });
      fields.push({ name: 'Reason', value: rs.reason, inline: false });
      fields.push({ name: 'Current Range', value: `$${rs.currentRange.lower.toFixed(6)} - $${rs.currentRange.upper.toFixed(6)}`, inline: false });
      fields.push({ name: 'Suggested Range', value: `$${rs.suggestedRange.lower.toFixed(6)} - $${rs.suggestedRange.upper.toFixed(6)}`, inline: false });
      fields.push({ name: 'Expected Benefit', value: `$${rs.expectedBenefit.toFixed(2)}`, inline: true });
      fields.push({ name: 'Transaction Cost', value: `$${rs.transactionCost.toFixed(2)}`, inline: true });
      fields.push({ name: 'Urgency', value: rs.urgency, inline: true });
      break;
  }
  
  return fields;
}

private formatTelegramMessage(alert: Alert): string {
  const emoji = this.getAlertEmoji(alert);
  const title = this.getAlertTitle(alert);
  const fields = this.getAlertFields(alert);
  
  let message = `${emoji} *${title}*\n\n`;
  
  for (const field of fields) {
    message += `**${field.name}**: ${field.value}\n`;
  }
  
  message += `\n_Timestamp: ${new Date(alert.timestamp).toLocaleString()}_`;
  
  return message;
}

private getAlertEmoji(alert: Alert): string {
  switch (alert.type) {
    case 'out-of-range': return '🚨';
    case 'impermanent-loss': return '⚠️';
    case 'fee-claimable': return '💰';
    case 'rebalance-suggestion': return '🔄';
    default: return 'ℹ️';
  }
}

private formatEmailHTML(alert: Alert): string {
  const title = this.getAlertTitle(alert);
  const fields = this.getAlertFields(alert);
  
  let html = `<h2>${title}</h2>`;
  html += '<table style="border-collapse: collapse; width: 100%;">';
  
  for (const field of fields) {
    html += `
      <tr>
        <td style="border: 1px solid #ddd; padding: 8px; font-weight: bold;">${field.name}</td>
        <td style="border: 1px solid #ddd; padding: 8px;">${field.value}</td>
      </tr>
    `;
  }
  
  html += '</table>';
  html += `<p><em>Timestamp: ${new Date(alert.timestamp).toLocaleString()}</em></p>`;
  
  return html;
}
```

## Cooldown Management

```typescript
async getLastAlertTime(positionId: string, alertType: string): Promise<number> {
  const result = await this.db.query(`
    SELECT timestamp FROM alerts
    WHERE position_id = $1 AND type = $2
    ORDER BY timestamp DESC
    LIMIT 1
  `, [positionId, alertType]);
  
  return result.rows[0]?.timestamp || 0;
}

async recordAlert(alert: Alert): Promise<void> {
  await this.db.insert('alerts', {
    position_id: alert.positionId,
    type: alert.type,
    data: JSON.stringify(alert),
    sent: true,
    acknowledged: false,
    timestamp: Date.now()
  });
}
```

## Alert Aggregation

```typescript
class AlertAggregator {
  private buffer: Map<string, Alert[]> = new Map();
  private flushInterval: number = 60000; // Flush every minute
  private flushTimer?: NodeJS.Timeout;
  
  constructor() {
    this.startFlushTimer();
  }
  
  private startFlushTimer(): void {
    this.flushTimer = setInterval(() => {
      this.flushAll();
    }, this.flushInterval);
  }
  
  async addAlert(alert: Alert): Promise<void> {
    const key = this.getAggregationKey(alert);
    
    if (!this.buffer.has(key)) {
      this.buffer.set(key, []);
    }
    
    this.buffer.get(key)!.push(alert);
    
    // Flush if buffer is full (5 alerts)
    if (this.buffer.get(key)!.length >= 5) {
      await this.flush(key);
    }
  }
  
  private getAggregationKey(alert: Alert): string {
    return `${alert.type}:${alert.positionId}`;
  }
  
  async flush(key: string): Promise<void> {
    const alerts = this.buffer.get(key);
    if (!alerts || alerts.length === 0) return;
    
    const aggregatedAlert = this.aggregateAlerts(alerts);
    
    // Send aggregated alert
    await alertEngine.send(aggregatedAlert);
    
    this.buffer.delete(key);
  }
  
  async flushAll(): Promise<void> {
    const keys = Array.from(this.buffer.keys());
    for (const key of keys) {
      await this.flush(key);
    }
  }
  
  private aggregateAlerts(alerts: Alert[]): Alert {
    const first = alerts[0];
    
    if (first.type === 'fee-claimable') {
      // Sum up fees
      const totalFees = alerts.reduce((sum, a) => sum + (a as FeeClaimableAlert).fees.valueUsd, 0);
      return {
        ...first,
        fees: { ...first.fees, valueUsd: totalFees },
        count: alerts.length,
        timestamp: Date.now()
      };
    }
    
    // For other types, just send the most recent
    return alerts[alerts.length - 1];
  }
  
  stop(): void {
    if (this.flushTimer) {
      clearInterval(this.flushTimer);
    }
  }
}
```

## Channel Testing

```typescript
private async testDiscord(): Promise<void> {
  const testAlert: Alert = {
    type: 'test',
    positionId: 'test',
    timestamp: Date.now()
  } as any;
  
  try {
    await this.sendToDiscord(testAlert);
    console.log('Discord webhook test successful');
  } catch (error) {
    console.error('Discord webhook test failed:', error);
    this.config.channels.discord!.enabled = false;
  }
}

private async testTelegram(): Promise<void> {
  const testAlert: Alert = {
    type: 'test',
    positionId: 'test',
    timestamp: Date.now()
  } as any;
  
  try {
    await this.sendToTelegram(testAlert);
    console.log('Telegram bot test successful');
  } catch (error) {
    console.error('Telegram bot test failed:', error);
    this.config.channels.telegram!.enabled = false;
  }
}

private async testEmail(): Promise<void> {
  const testAlert: Alert = {
    type: 'test',
    positionId: 'test',
    timestamp: Date.now()
  } as any;
  
  try {
    await this.sendEmail(testAlert);
    console.log('Email test successful');
  } catch (error) {
    console.error('Email test failed:', error);
    this.config.channels.email!.enabled = false;
  }
}
```

## Usage Example

```typescript
const alertEngine = new AlertEngine({
  channels: {
    discord: {
      enabled: true,
      webhookUrl: process.env.DISCORD_WEBHOOK_URL
    },
    telegram: {
      enabled: true,
      botToken: process.env.TELEGRAM_BOT_TOKEN,
      chatId: process.env.TELEGRAM_CHAT_ID
    },
    email: {
      enabled: true,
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
    outOfRange: 0.9,
    impermanentLoss: 0.05,
    feeClaimable: 100
  },
  cooldowns: {
    outOfRange: 3600000,
    impermanentLoss: 7200000,
    feeClaimable: 86400000
  },
  database: {
    type: 'postgresql',
    connectionString: process.env.DATABASE_URL
  }
});

await alertEngine.initialize();

// Trigger an alert
await alertEngine.trigger('out-of-range', position);
```

## Best Practices

1. **Test all channels on startup** - disable failed channels gracefully
2. **Use aggregation to prevent spam** - batch similar alerts
3. **Respect cooldowns** - don't overwhelm users with notifications
4. **Include actionable information** - tell users what to do next
5. **Use appropriate severity levels** - color-code or emoji-code alerts
6. **Handle delivery failures** - retry with exponential backoff
7. **Monitor alert volume** - adjust thresholds if too many alerts
8. **Provide acknowledgment mechanism** - allow users to dismiss alerts
