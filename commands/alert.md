# /position-manager alert

Configure alert thresholds and delivery channels.

## Usage

```bash
/position-manager alert <subcommand> [options]
```

## Subcommands

### configure
Set up alert configuration.

```bash
/position-manager alert configure [options]
```

#### Options

##### --type <out-of-range|impermanent-loss|fee-claimable>
Alert type to configure.

```bash
/position-manager alert configure --type out-of-range --threshold 0.9
/position-manager alert configure --type impermanent-loss --threshold 0.05
/position-manager alert configure --type fee-claimable --threshold 100
```

##### --threshold <value>
Threshold value for the alert type.

- For `out-of-range`: 0.7-0.95 (70%-95% to boundary)
- For `impermanent-loss`: 0.01-0.20 (1%-20% IL)
- For `fee-claimable`: 10-1000 ($10-$1000 in fees)

```bash
/position-manager alert configure --type out-of-range --threshold 0.9
/position-manager alert configure --type impermanent-loss --threshold 0.05
/position-manager alert configure --type fee-claimable --threshold 100
```

##### --channel <discord|telegram|email>
Delivery channel for alerts.

```bash
/position-manager alert configure --type out-of-range --channel discord
/position-manager alert configure --type impermanent-loss --channel telegram
/position-manager alert configure --type fee-claimable --channel email
```

##### --cooldown <milliseconds>
Cooldown period between alerts of the same type (default: 1 hour).

```bash
/position-manager alert configure --type out-of-range --cooldown 3600000
/position-manager alert configure --type impermanent-loss --cooldown 7200000
```

### test
Send a test alert to verify configuration.

```bash
/position-manager alert test --channel discord
/position-manager alert test --channel telegram
/position-manager alert test --channel email
```

### list
List current alert configuration.

```bash
/position-manager alert list
```

Output:
```
Alert Configuration:
─────────────────────────────────────────────────────────────
Out of Range:
  Threshold: 90% to boundary
  Cooldown: 1 hour
  Channels: discord, telegram

Impermanent Loss:
  Warning Threshold: 5%
  Critical Threshold: 10%
  Cooldown: 2 hours
  Channels: discord, telegram, email

Fee Claimable:
  Threshold: $100
  Cooldown: 24 hours
  Channels: discord
```

### enable
Enable a specific alert type.

```bash
/position-manager alert enable --type out-of-range
/position-manager alert enable --type impermanent-loss
/position-manager alert enable --type fee-claimable
```

### disable
Disable a specific alert type.

```bash
/position-manager alert disable --type out-of-range
/position-manager alert disable --type impermanent-loss
/position-manager alert disable --type fee-claimable
```

## Examples

### Configure out-of-range alert with Discord

```bash
/position-manager alert configure --type out-of-range --threshold 0.9 --channel discord
```

Output:
```
✓ Out-of-range alert configured
  Threshold: 90% to position boundary
  Channel: Discord
  Cooldown: 1 hour (default)
```

### Configure IL alerts with multiple channels

```bash
/position-manager alert configure --type impermanent-loss --threshold 0.05 --channel discord
/position-manager alert configure --type impermanent-loss --threshold 0.05 --channel telegram
/position-manager alert configure --type impermanent-loss --threshold 0.05 --channel email
```

Output:
```
✓ Impermanent loss alert configured
  Threshold: 5%
  Channels: Discord, Telegram, Email
  Cooldown: 2 hours (default)
```

### Configure fee claimable alert

```bash
/position-manager alert configure --type fee-claimable --threshold 100 --channel discord
```

Output:
```
✓ Fee claimable alert configured
  Threshold: $100
  Channel: Discord
  Cooldown: 24 hours (default)
```

### Test alert delivery

```bash
/position-manager alert test --channel discord
```

Output:
```
✓ Test alert sent to Discord
  Check your Discord server for the test message
```

### List all alerts

```bash
/position-manager alert list
```

### Disable an alert type

```bash
/position-manager alert disable --type fee-claimable
```

Output:
```
✓ Fee claimable alert disabled
```

## Implementation

The command delegates to the alert engine:

```typescript
// When user runs /position-manager alert configure
const alertEngine = await getAlertEngine();

await alertEngine.configure({
  type: options.type,
  threshold: options.threshold,
  channel: options.channel,
  cooldown: options.cooldown
});

// When user runs /position-manager alert test
await alertEngine.sendTestAlert(options.channel);

// When user runs /position-manager alert list
const config = await alertEngine.getConfig();
displayAlertConfig(config);
```

## Related Skills

- `skill/range-alerts.md` - Alert system implementation
- `agents/alert-engine.md` - Alert engine agent
