#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOTSTRAP_SCRIPT="$SCRIPT_DIR/../scripts/easyrob_bootstrap.sh"
TEST_DIR="$(mktemp -d -p "$PWD")"
case "$TEST_DIR" in
  "$PWD"/*) ;;
  *) echo "Unexpected test directory: $TEST_DIR" >&2; exit 1 ;;
esac
trap 'rm -rf "$TEST_DIR"' EXIT
unset DISPLAY WAYLAND_DISPLAY

mkdir -p "$TEST_DIR/scripts" "$TEST_DIR/shared" \
  "$TEST_DIR/runtime/bin" "$TEST_DIR/runtime/envs/easyrob/bin"
cp "$SCRIPT_DIR/../../shared/launch_lock.sh" "$TEST_DIR/shared/launch_lock.sh"
printf '%s\n' '2.2.1' >"$TEST_DIR/shared/version.txt"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TEST_DIR/runtime/bin/micromamba"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TEST_DIR/runtime/envs/easyrob/bin/python"
chmod +x "$TEST_DIR/runtime/bin/micromamba" "$TEST_DIR/runtime/envs/easyrob/bin/python"

cat >"$TEST_DIR/scripts/install_easyrob.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' install >>"$EASYROB_TEST_EVENTS"
sleep "${EASYROB_TEST_INSTALL_DELAY:-0}"
if [[ "${EASYROB_TEST_INSTALL_FAIL:-0}" == "1" ]]; then
  exit 17
fi
mkdir -p "$(dirname "$EASYROB_INSTALLED_VERSION_FILE")"
cp "$EASYROB_VERSION_FILE" "$EASYROB_INSTALLED_VERSION_FILE"
EOF
cat >"$TEST_DIR/scripts/launch_easyrob.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' launch >>"$EASYROB_TEST_EVENTS"
test ! -d "$EASYROB_INSTALL_ROOT/cache/launch.lock"
EOF
chmod +x "$TEST_DIR/scripts/"*.sh

export EASYROB_SCRIPT_ROOT="$TEST_DIR"
export EASYROB_INSTALL_ROOT="$TEST_DIR/runtime"
export EASYROB_ENV_FILE="$TEST_DIR/shared/env.yaml"
export EASYROB_VERSION_FILE="$TEST_DIR/shared/version.txt"
export EASYROB_INSTALLED_VERSION_FILE="$TEST_DIR/runtime/cache/installed-version.txt"
export EASYROB_TEST_EVENTS="$TEST_DIR/events"

bash "$BOOTSTRAP_SCRIPT"
if [[ "$(cat "$EASYROB_TEST_EVENTS")" != $'install\nlaunch' ]]; then
  echo "First setup did not install and launch in a single invocation." >&2
  exit 1
fi

bash "$BOOTSTRAP_SCRIPT"
if [[ "$(cat "$EASYROB_TEST_EVENTS")" != $'install\nlaunch\nlaunch' ]]; then
  echo "An up-to-date runtime was not launched." >&2
  exit 1
fi

: >"$EASYROB_TEST_EVENTS"
rm "$EASYROB_INSTALLED_VERSION_FILE"
export EASYROB_TEST_INSTALL_DELAY=2
bash "$BOOTSTRAP_SCRIPT" &
first_bootstrap_pid=$!
while [[ ! -f "$TEST_DIR/runtime/cache/launch.lock/pid" ]]; do
  sleep 0.1
done
bash "$BOOTSTRAP_SCRIPT"
wait "$first_bootstrap_pid"
if [[ "$(cat "$EASYROB_TEST_EVENTS")" != $'install\nlaunch' ]]; then
  echo "Concurrent launches ran more than one installation." >&2
  exit 1
fi

: >"$EASYROB_TEST_EVENTS"
printf '%s\n' '2.3.0' >"$EASYROB_VERSION_FILE"
EASYROB_TEST_INSTALL_DELAY=0 EASYROB_TEST_INSTALL_FAIL=1 bash "$BOOTSTRAP_SCRIPT"
if [[ "$(cat "$EASYROB_TEST_EVENTS")" != $'install\nlaunch' ]]; then
  echo "A failed upgrade did not fall back to the previously installed runtime." >&2
  exit 1
fi
if [[ "$(cat "$EASYROB_INSTALLED_VERSION_FILE")" != '2.2.1' ]]; then
  echo "A failed upgrade changed the installed version." >&2
  exit 1
fi

: >"$EASYROB_TEST_EVENTS"
printf '%s\n' '2.2.1' >"$EASYROB_VERSION_FILE"
ln -s missing "$TEST_DIR/runtime/envs/current"
EASYROB_TEST_INSTALL_DELAY=0 EASYROB_TEST_INSTALL_FAIL=1 bash "$BOOTSTRAP_SCRIPT"
if [[ "$(cat "$EASYROB_TEST_EVENTS")" != $'install\nlaunch' ]]; then
  echo "A broken active link hid the working legacy runtime." >&2
  exit 1
fi

echo "Linux bootstrap version tests passed."
