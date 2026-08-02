# Operations

Day-to-day commands for running the connector.

## Health check

```bash
~/bin/cline-status.sh
```

Shows services, linger, hub lockfile (pid/port), cline processes, sessions.

## Services

```bash
systemctl --user status cline-hub.service cline-tg-connector.service

# restart the connector (quick fix for "Telegram bridge error")
systemctl --user restart cline-tg-connector.service

# restart the hub — the watchdog will restart the connector within ~2 min
systemctl --user restart cline-hub.service

# enable/disable at boot
systemctl --user enable --now cline-hub.service cline-tg-connector.service
systemctl --user disable cline-tg-connector.service
```

## Logs

> ⚠️ The connector logs to a **file**, not to journalctl. The unit journal only
> shows spawned hook processes. Always use the files below.

```bash
# connector activity (pino, one JSON per line)
tail -f ~/.cline/data/logs/cline.log | grep telegram-connect

# hub activity (client.register / session.create / run.start ...)
tail -f ~/.cline/data/logs/hub-daemon.log

# service lifecycle only
journalctl --user -u cline-tg-connector.service -f
```

## Hub state

```bash
# who owns the port?
ss -tlnp | grep 25463

# current hub generation (pid + authToken + startedAt)
cat ~/.cline/data/locks/hub/production.json
```

## Watchdog

```bash
# run manually (safe: first run only initializes state)
~/bin/cline-tg-watchdog.sh

# state files
cat /tmp/cline-tg-watchdog.lockhash    # last seen lockfile hash
cat /tmp/cline-tg-watchdog.lasterr     # last handled bridge-error timestamp
cat /tmp/cline-tg-watchdog.cooldown    # last restart time
```

The watchdog runs automatically every 2 min via `cline-tg-watchdog.timer`.

## Telegram-side checks

```bash
# bot alive?
curl -s "https://api.telegram.org/bot<TOKEN>/getMe"

# webhook must be EMPTY and pending_update_count should be 0
curl -s "https://api.telegram.org/bot<TOKEN>/getWebhookInfo"
```

If `pending_update_count` grows, something is wrong with polling (or another
process is stealing updates — see TROUBLESHOOTING.md).

## Config changes

```bash
$EDITOR ~/.config/cline-telegram.conf
systemctl --user restart cline-tg-connector.service
```

Config keys: see `config/cline-telegram.conf.example`.

## Updating cline

```bash
npm update -g cline
# then restart BOTH so hub + connector stay on the same version:
systemctl --user restart cline-hub.service
# (watchdog restarts the connector automatically within ~2 min,
#  or do it manually: systemctl --user restart cline-tg-connector.service)
```

**Important:** the systemd hub unit embeds the resolved cline binary path.
If your cline install location changes (e.g. new npm prefix), re-run
`./install/install.sh` to re-render the unit files.

## Uninstall

```bash
./install/uninstall.sh           # keep config + cline CLI
./install/uninstall.sh --purge   # also remove ~/.config/cline-telegram.conf
```
