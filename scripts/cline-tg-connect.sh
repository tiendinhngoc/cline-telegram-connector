#!/usr/bin/env bash
#
# cline-tg-connect.sh — Telegram → Cline bridge daemon (drive Cline from your phone).
#
# Uses the native Cline CLI connector: `cline connect telegram`. Messages sent
# to the runner bot spawn a headless Cline session that does the task and
# replies on Telegram. The PC does NOT need to be exposed to the internet
# (long-poll getUpdates, outbound only).
#
# Use a DEDICATED bot (RUNNER_BOT_TOKEN) so it never races another bot
# polling the same token (e.g. a notify/ask bot). If RUNNER_BOT_TOKEN is
# empty it falls back to BOT_TOKEN (testing only — will race other pollers).
#
# Important: CLINE_RUN_AS_HUB_DAEMON / CLINE_NO_INTERACTIVE are stripped so an
# inherited Cline-session env does not make this `cline` spawn ANOTHER hub
# (→ EADDRINUSE / hub-generation mismatch).
#
# Usage:  cline-tg-connect.sh           # foreground
#         cline-tg-connect.sh --bg      # background
#         cline-tg-connect.sh --stop    # stop connector

set -u

CONFIG="${CLINE_TG_CONFIG:-$HOME/.config/cline-telegram.conf}"
[[ -f "$CONFIG" ]] && source "$CONFIG"

RUNNER_TOKEN="${RUNNER_BOT_TOKEN:-}"
RUNNER_CHAT_ALLOWED="${RUNNER_ALLOWED_USER_ID:-${CHAT_ID:-}}"
CWD="${RUNNER_CWD:-$HOME}"

MODE="${1:-fg}"

stop() {
  env -u CLINE_RUN_AS_HUB_DAEMON -u CLINE_NO_INTERACTIVE \
    cline connect --stop telegram 2>/dev/null
  pkill -f 'connect telegram' 2>/dev/null || true
  echo "cline-tg-connect: stopped"
  exit 0
}

[[ "$MODE" == "--stop" ]] && stop

if [[ -z "$RUNNER_TOKEN" ]]; then
  RUNNER_TOKEN="${BOT_TOKEN:-}"
  echo "cline-tg-connect: WARNING: RUNNER_BOT_TOKEN empty — using BOT_TOKEN" >&2
  echo "  (races other pollers). Create a dedicated runner bot via @BotFather" >&2
  echo "  and set RUNNER_BOT_TOKEN in $CONFIG." >&2
fi

if [[ -z "$RUNNER_TOKEN" ]]; then
  echo "cline-tg-connect: no token — edit $CONFIG (see config/cline-telegram.conf.example)" >&2
  exit 1
fi

# Wait for the systemd hub to be ready (lockfile with live pid + listening port)
# to avoid the boot race: if the connector starts before the hub, it caches
# stale discovery/authToken from a previous hub generation and every message
# then fails with "Connection ended" (hub_connect_failed).
# Timeout 30s; on timeout we continue anyway — the connector spawns its own
# hub as a safe fallback (backendMode=auto).
LOCK="$HOME/.cline/data/locks/hub/production.json"
for _ in $(seq 1 30); do
  if [[ -f "$LOCK" ]]; then
    HPID="$(grep -o '"pid": *[0-9]*' "$LOCK" | grep -o '[0-9]*' | head -1)"
    HPORT="$(grep -o '"port": *[0-9]*' "$LOCK" | grep -o '[0-9]*' | head -1)"
    if [[ -n "$HPID" && -n "$HPORT" ]] && kill -0 "$HPID" 2>/dev/null \
       && ss -tln 2>/dev/null | grep -q ":$HPORT "; then
      break
    fi
  fi
  sleep 1
done

ARGS=(connect telegram -k "$RUNNER_TOKEN" --cwd "$CWD" -i)
[[ -n "$RUNNER_CHAT_ALLOWED" ]] && ARGS+=(--allowed-user-id "$RUNNER_CHAT_ALLOWED")

if [[ "$MODE" == "--bg" ]]; then
  setsid env -u CLINE_RUN_AS_HUB_DAEMON -u CLINE_NO_INTERACTIVE \
    cline "${ARGS[@]}" >/tmp/cline-tg-connector.log 2>&1 < /dev/null &
  disown
  echo "cline-tg-connect: launched in background (log: /tmp/cline-tg-connector.log)"
else
  exec env -u CLINE_RUN_AS_HUB_DAEMON -u CLINE_NO_INTERACTIVE \
    cline "${ARGS[@]}"
fi
