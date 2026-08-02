#!/usr/bin/env bash
# cline-status.sh — Quick health summary: services + processes + sessions.
set -u
echo "═══ SERVICES ═══"
for s in cline-hub cline-tg-connector; do
  act="$(systemctl --user is-active $s.service 2>/dev/null)"
  en="$(systemctl --user is-enabled $s.service 2>/dev/null)"
  pid="$(systemctl --user show $s.service -p ExecMainPID --value 2>/dev/null)"
  printf "%-22s active=%-8s enabled=%-8s pid=%s\n" "$s" "$act" "$en" "$pid"
done
printf "%-22s %s\n" "cline-tg-watchdog.timer" "$(systemctl --user is-active cline-tg-watchdog.timer 2>/dev/null)"
echo "linger: $(loginctl show-user "$USER" -p Linger --value 2>/dev/null)"
echo
echo "═══ HUB ═══"
LOCK="$HOME/.cline/data/locks/hub/production.json"
if [ -f "$LOCK" ]; then
  grep -E '"(pid|port|startedAt)"' "$LOCK" | tr -d ' ,'
  ss -tlnp 2>/dev/null | grep 25463 || echo "(port 25463 not listening!)"
else
  echo "(no hub lockfile)"
fi
echo
echo "═══ CLINE PROCESSES ═══"
ps -o pid,etime,cmd -ax 2>/dev/null | grep -E '\.cline|node.*bin/cline' | grep -v grep | grep -v 'cline-status' | grep -v 'bash -c' | head -12
echo
echo "═══ SESSIONS ═══"
total="$(ls -1 ~/.cline/data/sessions/ 2>/dev/null | wc -l)"
echo "saved sessions: $total"
echo
echo "═══ CONTROL ═══"
echo "stop runner bot : systemctl --user stop    cline-tg-connector"
echo "start runner bot: systemctl --user start   cline-tg-connector"
echo "disable at boot : systemctl --user disable cline-tg-connector"
echo "enable at boot  : systemctl --user enable --now cline-tg-connector"
echo "connector log   : tail -f ~/.cline/data/logs/cline.log | grep telegram-connect"
echo "hub log         : tail -f ~/.cline/data/logs/hub-daemon.log"
