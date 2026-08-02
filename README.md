# Cline Telegram Connector

Drive [Cline](https://cline.bot) from your phone: send a Telegram message to your
runner bot → a headless Cline session on your PC picks it up, does the task,
and replies on Telegram. No inbound ports, no tunneling — the connector only
makes **outbound** calls (Telegram long-polling + localhost WebSocket).

## Features

- 🤖 **Telegram → Cline bridge** via the native `cline connect telegram`
- 🏠 **Always-on hub daemon** (systemd user service) shared by all Cline sessions
- 🔐 **Single-user allowlist** — only your Telegram user ID can control it
- 🔄 **Watchdog self-healing** — detects hub restarts / broken bridge and recovers
- 🥾 **Boot-race protection** — hub readiness check + stale-lockfile cleanup
- 🚫 **Zero exposed ports** — hub binds `127.0.0.1` only

## Architecture (30s version)

```
Telegram (phone) ⇄ Telegram Bot API ⇄ cline-tg-connector ──WS──→ Cline hub daemon
                                      (long-poll getUpdates)      (127.0.0.1:25463)
                                                                       │
                                                                Cline core session
                                                                (does the task)
```

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

## Requirements

- Linux with **systemd --user**
- **Node.js + npm** (for `cline`)
- `jq` (authorize hook), `curl`, `python3` (setup), `iproute2` (`ss`)
- A Telegram bot token from [@BotFather](https://t.me/BotFather)

## Quickstart

```bash
git clone https://github.com/<user>/cline-telegram-connector.git
cd cline-telegram-connector
./install/install.sh
```

The installer will:

1. Check dependencies (`install/check-deps.sh`)
2. Install the CLI if missing: `npm install -g cline`
3. Install scripts → `~/bin/`
4. Render + install systemd units → `~/.config/systemd/user/`
5. Create `~/.config/cline-telegram.conf` (mode 600)
6. `daemon-reload` + enable `cline-hub`, `cline-tg-connector`, `cline-tg-watchdog.timer`

Then configure your bot:

```bash
~/bin/cline-setup.sh <RUNNER_BOT_TOKEN>
# → send ANY message to your bot within 60s; your user ID is auto-detected

systemctl --user start cline-hub.service cline-tg-connector.service
```

Send a message to the bot — Cline should reply. Health check: `~/bin/cline-status.sh`.

## Security

- **Never commit your bot token.** The real config lives at
  `~/.config/cline-telegram.conf` (chmod 600) and is git-ignored.
- **Allowlist:** only `RUNNER_ALLOWED_USER_ID` is accepted; every other
  Telegram account is denied by the connector's authorize hook.
- **Localhost only:** the hub binds `127.0.0.1:25463` with a random per-generation
  `authToken`. **Do not expose port 25463** to the network/internet.
- Use a **dedicated runner bot**; don't share the token with other tools polling
  `getUpdates` (they will steal each other's updates).

## Repository layout

```
├── install/          installer + dependency check + uninstaller
├── scripts/          runtime scripts (installed to ~/bin)
├── systemd/          unit templates (*.example, rendered by installer)
├── config/           config template (real config is NEVER committed)
└── docs/             architecture, operations, troubleshooting, incident report
```

## Docs

| Doc | Contents |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Components, boot flow, message flow, lockfile/authToken, watchdog |
| [docs/OPERATIONS.md](docs/OPERATIONS.md) | Day-to-day commands, logs, health checks |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | Common failures and fixes |
| [docs/BOOT-RACE-INCIDENT.md](docs/BOOT-RACE-INCIDENT.md) | Postmortem of the boot-race auth desync |

## License

MIT — see [LICENSE](LICENSE).
