#!/usr/bin/env bash
# install.sh — Install the Cline Telegram connector (hub + connector + watchdog).
#
#   git clone https://github.com/<user>/cline-telegram-connector.git
#   cd cline-telegram-connector
#   ./install/install.sh
#
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_DIR="${BIN_DIR:-$HOME/bin}"
UNIT_DIR="$HOME/.config/systemd/user"
CONFIG="${CLINE_TG_CONFIG:-$HOME/.config/cline-telegram.conf}"

echo "==> [1/6] Checking dependencies..."
if ! "$REPO_DIR/install/check-deps.sh"; then
  echo "ERROR: install the missing dependencies above, then re-run." >&2
  exit 1
fi

echo
echo "==> [2/6] cline CLI"
if ! command -v cline >/dev/null 2>&1; then
  echo "    installing: npm install -g cline"
  npm install -g cline
else
  echo "    already installed: $(command -v cline)"
fi
# Resolve the hub binary: prefer the compiled .cline binary of the SAME
# installation that provides the `cline` wrapper (mixed versions break auth).
NPM_ROOT="$(npm root -g 2>/dev/null || true)"
if [ -n "$NPM_ROOT" ] && [ -x "$NPM_ROOT/cline/bin/.cline" ]; then
  CLINE_BIN="$NPM_ROOT/cline/bin/.cline"
else
  CLINE_BIN="$(readlink -f "$(command -v cline)")"
fi
echo "    hub binary: $CLINE_BIN"

echo
echo "==> [3/6] Installing scripts → $BIN_DIR"
mkdir -p "$BIN_DIR"
install -m 0755 "$REPO_DIR"/scripts/*.sh "$BIN_DIR/"
ls -1 "$REPO_DIR"/scripts/*.sh | xargs -n1 basename | sed 's/^/    /'

echo
echo "==> [4/6] Installing systemd units → $UNIT_DIR"
mkdir -p "$UNIT_DIR"
for f in "$REPO_DIR"/systemd/*.example; do
  base="$(basename "$f" .example)"
  sed "s|__CLINE_BIN__|$CLINE_BIN|g" "$f" > "$UNIT_DIR/$base"
  echo "    $base"
done

echo
echo "==> [5/6] Config: $CONFIG"
if [ ! -f "$CONFIG" ]; then
  cp "$REPO_DIR/config/cline-telegram.conf.example" "$CONFIG"
  chmod 600 "$CONFIG"
  echo "    created — fill in RUNNER_BOT_TOKEN + RUNNER_ALLOWED_USER_ID"
  echo "    (or run: $BIN_DIR/cline-setup.sh <RUNNER_BOT_TOKEN>)"
else
  echo "    exists — keeping as-is"
fi

echo
echo "==> [6/6] Enabling systemd units"
systemctl --user daemon-reload
systemctl --user enable cline-hub.service cline-tg-connector.service cline-tg-watchdog.timer
loginctl enable-linger "$USER" 2>/dev/null \
  || echo "    note: run 'sudo loginctl enable-linger $USER' so services start at boot without login"

echo ""
echo "Installed. Next steps:"
echo "  1. Configure the bot:  $BIN_DIR/cline-setup.sh <RUNNER_BOT_TOKEN>"
echo "     (then send any message to the bot within 60s to detect your user ID)"
echo "  2. Start everything:   systemctl --user start cline-hub.service cline-tg-connector.service"
echo "  3. Test: send a Telegram message to your runner bot — Cline should reply."
echo "  4. Health check:       $BIN_DIR/cline-status.sh"
echo ""
echo "Docs: $REPO_DIR/docs/"
