#!/usr/bin/env bash
# cline-tg-watchdog.sh — Restart the connector when the hub changes generation
# or the bridge actually fails. Run every 2 min via cline-tg-watchdog.timer.
#
# Background: `cline connect telegram` does NOT reconnect/re-auth when the hub
# restarts or a new hub generation takes over (the lockfile production.json
# gets a new authToken). The connector keeps its stale cached credentials and
# every message then fails with "Connection ended" (hub_connect_failed) until
# the connector is restarted.
#
# Signal 1: sha256 of the hub lockfile changed since last check → hub restarted
#           / regenerated → connector holds stale credentials → restart it.
# Signal 2: the connector's FILE log (pino — NOT journalctl) shows a recent
#           (last 10 min, newer than last handled) hub_connect_failed /
#           Connection ended → bridge is actually broken → restart it.
# A 240s cooldown prevents restart loops.
set -u

LOCK="$HOME/.cline/data/locks/hub/production.json"
LOG="$HOME/.cline/data/logs/cline.log"
STATE_HASH=/tmp/cline-tg-watchdog.lockhash
STATE_ERR=/tmp/cline-tg-watchdog.lasterr
COOLDOWN=/tmp/cline-tg-watchdog.cooldown
NEED=""

# ── Signal 1: lockfile changed ─────────────────────────────────────────
CUR="missing"
[ -f "$LOCK" ] && CUR="$(sha256sum "$LOCK" 2>/dev/null | cut -d' ' -f1)"
LAST="$(cat "$STATE_HASH" 2>/dev/null || true)"

if [ -z "$LAST" ]; then
  echo "$CUR" > "$STATE_HASH"        # first run: record only, never restart
elif [ "$CUR" != "$LAST" ]; then
  NEED="hub lockfile changed (hub restarted/regenerated)"
fi

# ── Signal 2: fresh bridge errors in the file log ──────────────────────
if [ -z "$NEED" ] && [ -f "$LOG" ]; then
  ERR_LINE="$(tail -n 500 "$LOG" 2>/dev/null | grep -a 'telegram-connect' \
    | grep -aE 'hub_connect_failed|Connection ended' | tail -n 1)"
  if [ -n "$ERR_LINE" ]; then
    TS="$(printf '%s' "$ERR_LINE" | sed -n 's/.*"time":"\([^"]*\)".*/\1/p')"
    ERRS="$(date -d "$TS" +%s 2>/dev/null || echo 0)"
    NOW="$(date +%s)"
    HANDLED="$(cat "$STATE_ERR" 2>/dev/null || echo 0)"
    if [ "$ERRS" -gt 0 ] && [ "$ERRS" -gt "$HANDLED" ] && [ $((NOW - ERRS)) -lt 600 ]; then
      NEED="bridge error in cline.log at $TS"
      echo "$ERRS" > "$STATE_ERR"
    fi
  fi
fi

# ── Action ─────────────────────────────────────────────────────────────
if [ -n "$NEED" ]; then
  NOW="$(date +%s)"
  LASTRESTART="$(cat "$COOLDOWN" 2>/dev/null || echo 0)"
  echo "$CUR" > "$STATE_HASH"
  if [ $((NOW - LASTRESTART)) -lt 240 ]; then
    echo "$(date '+%F %T') watchdog: skip (cooldown) — $NEED"
    exit 0
  fi
  echo "$NOW" > "$COOLDOWN"
  systemctl --user restart cline-tg-connector.service
  echo "$(date '+%F %T') watchdog: restarted connector — $NEED"
fi
