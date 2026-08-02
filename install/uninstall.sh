#!/usr/bin/env bash
# uninstall.sh — Remove the Cline Telegram connector.
#   ./install/uninstall.sh           keep config + cline CLI
#   ./install/uninstall.sh --purge   also remove ~/.config/cline-telegram.conf
set -euo pipefail

BIN_DIR="${BIN_DIR:-$HOME/bin}"
UNIT_DIR="$HOME/.config/systemd/user"
CONFIG="${CLINE_TG_CONFIG:-$HOME/.config/cline-telegram.conf}"
PURGE=0
[[ "${1:-}" == "--purge" ]] && PURGE=1

echo "==> Stopping + disabling units"
systemctl --user disable --now cline-tg-watchdog.timer 2>/dev/null || true
systemctl --user stop cline-tg-connector.service cline-hub.service 2>/dev/null || true
systemctl --user disable cline-tg-connector.service cline-hub.service 2>/dev/null || true

echo "==> Removing unit files"
rm -f "$UNIT_DIR"/cline-hub.service \
      "$UNIT_DIR"/cline-tg-connector.service \
      "$UNIT_DIR"/cline-tg-watchdog.service \
      "$UNIT_DIR"/cline-tg-watchdog.timer
systemctl --user daemon-reload

echo "==> Removing scripts from $BIN_DIR"
rm -f "$BIN_DIR"/cline-hub-preclean.sh \
      "$BIN_DIR"/cline-tg-connect.sh \
      "$BIN_DIR"/cline-tg-watchdog.sh \
      "$BIN_DIR"/cline-status.sh \
      "$BIN_DIR"/cline-setup.sh

if [[ "$PURGE" == 1 ]]; then
  rm -f "$CONFIG"
  echo "==> Removed $CONFIG"
else
  echo "==> Keeping config: $CONFIG (use --purge to remove)"
fi

echo "==> Keeping cline CLI + ~/.cline data (remove manually if desired: npm uninstall -g cline)"
echo "Done."
