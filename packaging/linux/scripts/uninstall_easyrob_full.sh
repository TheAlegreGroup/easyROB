#!/usr/bin/env bash
set -euo pipefail

PACKAGE_NAME="easyrob"
PACKAGE_MANAGER="/usr/bin/dpkg"

echo "Removing the $PACKAGE_NAME system package. User data and workspaces are kept."

if (( EUID == 0 )); then
  exec "$PACKAGE_MANAGER" --remove "$PACKAGE_NAME"
fi

if [[ ! -t 0 && -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" && -x /usr/bin/pkexec ]]; then
  exec /usr/bin/pkexec "$PACKAGE_MANAGER" --remove "$PACKAGE_NAME"
fi

if [[ -x /usr/bin/sudo ]]; then
  exec /usr/bin/sudo "$PACKAGE_MANAGER" --remove "$PACKAGE_NAME"
fi

echo "Run $PACKAGE_MANAGER --remove $PACKAGE_NAME as an administrator." >&2
exit 1
