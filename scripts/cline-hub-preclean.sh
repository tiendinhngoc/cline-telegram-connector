#!/usr/bin/env bash
# cline-hub-preclean.sh — Remove the hub lockfile if the pid inside it is dead.
# Runs via ExecStartPre of cline-hub.service before the hub starts.
# Prevents the boot race: clients reading a stale lockfile from a previous
# hub generation (dead pid, old authToken) get rejected by the new hub
# ("Connection ended" / hub_connect_failed).
set -u
LOCK="$HOME/.cline/data/locks/hub/production.json"
[ -f "$LOCK" ] || exit 0
HPID="$(grep -o '"pid": *[0-9]*' "$LOCK" | grep -o '[0-9]*' | head -1)"
if [ -n "$HPID" ] && kill -0 "$HPID" 2>/dev/null; then
  exit 0   # hub in lockfile still alive → keep it
fi
rm -f "$LOCK"
echo "cline-hub-preclean: removed stale lock (pid ${HPID:-unknown} dead)"
exit 0
