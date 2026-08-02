#!/usr/bin/env bash
# check-deps.sh — Verify all dependencies for the Cline Telegram connector.
set -u
FAIL=0

req() {  # required command
  if command -v "$1" >/dev/null 2>&1; then
    printf "  [ok]      %-12s %s\n" "$1" "$(command -v "$1")"
  else
    printf "  [MISSING] %-12s → %s\n" "$1" "$2"
    FAIL=1
  fi
}

echo "Required:"
req node      "install Node.js (https://nodejs.org)"
req npm       "comes with Node.js"
req jq        "sudo apt install jq   (used by the connector authorize hook)"
req curl      "sudo apt install curl"
req ss        "sudo apt install iproute2"
req python3   "sudo apt install python3   (used by cline-setup.sh)"
req systemctl "systemd is required"

echo
echo "systemd --user:"
if systemctl --user is-system-running >/dev/null 2>&1; then
  echo "  [ok]      user manager running ($(systemctl --user is-system-running 2>/dev/null))"
else
  echo "  [WARN]    systemd --user not responding — services cannot be installed"
fi
echo "  linger:   $(loginctl show-user "$USER" -p Linger --value 2>/dev/null || echo '?') (need 'yes' for boot-without-login)"

echo
echo "cline CLI:"
if command -v cline >/dev/null 2>&1; then
  echo "  [ok]      $(command -v cline)"
else
  echo "  [note]    not installed yet — install.sh will run: npm install -g cline"
fi

exit $FAIL
