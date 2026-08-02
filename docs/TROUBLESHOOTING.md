# Troubleshooting

## "Telegram bridge error: WebSocket connection to 'ws://127.0.0.1:25463/hub' failed: Connection ended"

**Meaning:** the connector reached the hub but its cached credentials are from a
**previous hub generation** (the hub restarted or another hub took the port and
minted a new `authToken`). The connector does not re-auth by itself.

**Quick fix:**

```bash
systemctl --user restart cline-tg-connector.service
```

**If it keeps happening:** the watchdog should auto-recover within ~2 min. Check:

```bash
systemctl --user is-active cline-tg-watchdog.timer
~/bin/cline-tg-watchdog.sh            # run manually, watch output
cat /tmp/cline-tg-watchdog.lockhash   # vs: sha256sum ~/.cline/data/locks/hub/production.json
```

**Root causes & prevention:** see BOOT-RACE-INCIDENT.md — make sure hub and
connector run the **same cline version**, and only ONE hub exists.

## Bot does not answer at all (no bridge error)

1. Connector running?
   ```bash
   systemctl --user is-active cline-tg-connector.service
   tail -n 50 ~/.cline/data/logs/cline.log | grep telegram-connect
   ```
2. Telegram delivering?
   ```bash
   curl -s "https://api.telegram.org/bot<TOKEN>/getWebhookInfo"
   ```
   - `url` must be empty (webhook would steal updates from polling)
   - `pending_update_count` should be 0; if it grows, polling is stuck
3. **Another process polling the same token?** (409 Conflict / updates stolen).
   Only one `getUpdates` consumer per token. Use a dedicated runner bot.
4. Wrong account? Only `RUNNER_ALLOWED_USER_ID` is served; others are denied
   (log: `not_on_allowlist`).

## `EADDRINUSE` / "Is port 25463 in use?" in hub-daemon.log

Two hub daemons are competing — usually a leftover hub (child of an old
connector/CLI session) plus `cline-hub.service`. Fix:

```bash
ss -tlnp | grep 25463        # find the holder
systemctl --user stop cline-hub.service
kill <holder-pid>            # the stale one
systemctl --user start cline-hub.service
systemctl --user restart cline-tg-connector.service
```

Long-term: keep exactly one cline installation (`npm ls -g cline` and check for
stray installs under `/usr/local/lib/node_modules`).

## Services don't start at boot (work fine when started manually)

Enable lingering so the user manager starts at boot without login:

```bash
sudo loginctl enable-linger "$USER"
loginctl show-user "$USER" -p Linger --value   # expect: yes
```

Also confirm units are enabled: `systemctl --user is-enabled cline-hub cline-tg-connector cline-tg-watchdog.timer`.

## `jq: command not found` in connector logs

The authorize hook needs jq: `sudo apt install jq`.

## Connector spawns its own hub instead of using the systemd one

Symptoms: `production.json` pid belongs to a child of the connector.
Causes: systemd hub not ready when the connector started (boot race), or a
stale lockfile pointing at a dead pid. Already mitigated by
`cline-hub-preclean.sh` (stale-lock cleanup) and the 30s readiness wait in
`cline-tg-connect.sh` — make sure you're running the installed versions.

## After upgrading cline everything breaks

Version skew: hub and connector on different versions → protocol/auth mismatch.
Restart both onto the same version:

```bash
systemctl --user restart cline-hub.service cline-tg-connector.service
```
