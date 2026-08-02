# Architecture

## Overview

```
┌──────────┐   message    ┌──────────────┐  getUpdates (long poll)  ┌────────────────────┐
│ Telegram │ ───────────→ │ Telegram Bot │ ───────────────────────→ │ cline-tg-connector │
│ (phone)  │ ←─────────── │     API      │ ←──────── reply ──────── │ (cline connect tg) │
└──────────┘              └──────────────┘                          └─────────┬──────────┘
                                                                            │ WebSocket
                                                                            │ ws://127.0.0.1:25463/hub
                                                                            │ (authToken from lockfile)
                                                                    ┌───────▼─────────┐
                                                                    │ Cline hub daemon │
                                                                    │  (always-on)     │
                                                                    └───────┬─────────┘
                                                                            │ session.create / run.start
                                                                    ┌───────▼─────────┐
                                                                    │  Cline core      │
                                                                    │  (does the task) │
                                                                    └──────────────────┘
```

Everything is outbound-only: no inbound ports, no tunnel, no public exposure.

## Components

### systemd user units (`~/.config/systemd/user/`)

| Unit | Role | Notes |
|---|---|---|
| `cline-hub.service` | Always-on hub daemon; every Cline session reuses it via the lockfile | `ExecStartPre` runs `cline-hub-preclean.sh`; `Restart=always` |
| `cline-tg-connector.service` | The Telegram connector (`ExecStart=~/bin/cline-tg-connect.sh`) | `After=cline-hub.service`; `Restart=on-failure` |
| `cline-tg-watchdog.service` | Oneshot running `cline-tg-watchdog.sh` | Triggered by the timer |
| `cline-tg-watchdog.timer` | Runs the watchdog every 2 min | `OnBootSec=90`, `OnUnitActiveSec=120` |

### Scripts (`~/bin/`)

| Script | Purpose |
|---|---|
| `cline-tg-connect.sh` | Start the connector: load config → **wait for hub readiness (≤30s)** → exec `cline connect telegram` |
| `cline-tg-watchdog.sh` | Detect connector/hub desync → restart the connector (see Watchdog) |
| `cline-hub-preclean.sh` | Delete `production.json` if the pid inside is dead (boot-race guard) |
| `cline-setup.sh` | Verify bot token + auto-detect your Telegram user ID → write config |
| `cline-status.sh` | Health summary: services, hub lock, processes, sessions |

### Config — `~/.config/cline-telegram.conf` (chmod 600, never committed)

| Key | Meaning |
|---|---|
| `RUNNER_BOT_TOKEN` | Token of the dedicated runner bot (receives task messages) |
| `RUNNER_ALLOWED_USER_ID` | Only this Telegram user ID may control Cline |
| `RUNNER_CWD` | Working directory for sessions started from Telegram |

### Runtime state

| Path | Content |
|---|---|
| `~/.cline/data/locks/hub/production.json` | **Hub lockfile**: `hubId`, `pid`, `port`, `url`, **`authToken`**, `buildId` — discovery + auth for all clients |
| `~/.cline/data/connectors/telegram/<bot>.json` | Running connector info: `pid`, `rpcAddress`, `startedAt` |
| `~/.cline/data/logs/cline.log` | pino log of CLI + connector (**file, NOT journalctl**) |
| `~/.cline/data/logs/hub-daemon.log` | Hub log (`client.register`, `session.create`, `run.start`, …) |
| `~/.cline/data/db/*.db` | SQLite: sessions, connectors, cron, teams |
| `/tmp/cline-tg-watchdog.*` | Watchdog state (lock hash, last handled error, cooldown) |

## Boot flow

1. `systemd --user` starts `cline-hub.service`, `cline-tg-connector.service`, and the watchdog timer.
2. `cline-hub.service`: preclean removes a stale lockfile (dead pid) → hub starts, binds `127.0.0.1:25463`, writes a fresh `production.json` (new `authToken`).
3. `cline-tg-connect.sh`: waits until the lockfile has a live pid + listening port (≤30s) → execs `cline connect telegram -k <token> --cwd ~ -i --allowed-user-id <id>`.
4. The connector reads the current lockfile → caches the correct `authToken` → registers as `telegram-<pid>-<ts>` → starts `getUpdates` long-polling.

> If the hub is not ready within 30s, the connector starts anyway and spawns
> its own hub (CLI `backendMode=auto` fallback) — it then writes a fresh lock
> and uses that child hub.

## Message flow

1. `getUpdates` long poll (limit=100, timeout=30s) receives a message.
2. `session.authorize` hook: allowlist — only `telegram:id:<RUNNER_ALLOWED_USER_ID>` passes; others get `deny/not_on_allowlist`.
3. `message.received` hook (log: `"Telegram message received"`).
4. **Bridge**: open a WebSocket to the hub with the lockfile `authToken` → `client.register` → create/resume session → `run.start` with the message text.
5. The core agent executes the task; results stream back → connector replies on Telegram.
6. If step 4 fails (`hub_connect_failed: Connection ended`), the bot replies `Telegram bridge error: …`.

## Hub discovery & the lockfile

- Every client (interactive CLI, connector, cron, `--zen`) discovers the hub via `~/.cline/data/locks/hub/production.json`.
- The lock carries an `authToken` — clients must present the token of the **current hub generation**. A hub restart/regeneration mints a new token.
- **`cline connect telegram` does not re-read the lockfile / re-auth** when the hub generation changes. It keeps its stale cached credentials, so every new connection is dropped right after `client.register` (`Connection ended`). This is exactly what the watchdog exists for.

## Watchdog

Runs every 2 minutes (`cline-tg-watchdog.timer`):

| Signal | Source | Meaning |
|---|---|---|
| 1 | `sha256(production.json)` changed since last check | Hub restarted/regenerated → connector holds stale credentials → restart connector |
| 2 | Fresh `hub_connect_failed` / `Connection ended` (component `telegram-connect`) in `cline.log` within the last 10 min | Bridge actually broken → restart connector |

- First run only initializes state (never restarts).
- 240s cooldown prevents restart loops.
- The connector logs to a **file**, so journal-grepping is useless — Signal 2 reads `cline.log` directly.

## Design invariants (do not break)

1. **One hub generation at a time.** Two cline installations of different versions must not compete for the hub role — version skew breaks auth (see BOOT-RACE-INCIDENT.md).
2. **Hub binds loopback only.** Never expose port 25463.
3. **Connector never shares a bot token** with any other poller.
4. **The real config never enters git.**
