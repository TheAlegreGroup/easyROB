#!/usr/bin/env bash
set -euo pipefail

INSTALL_ROOT="${EASYROB_INSTALL_ROOT:-${EASYROB_SYSTEM_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/easyrob}}"
ENV_PREFIX="$INSTALL_ROOT/envs/easyrob"
if [[ -L "$INSTALL_ROOT/envs/current" && -x "$INSTALL_ROOT/envs/current/bin/python" ]]; then
  ENV_PREFIX="$(readlink -f -- "$INSTALL_ROOT/envs/current")"
fi
ENV_PYTHON="$ENV_PREFIX/bin/python"
LOG_DIR="$INSTALL_ROOT/logs"
RUNTIME_LOG="$LOG_DIR/runtime.log"
NOTICE_PID=""

mkdir -p "$LOG_DIR"

log() {
  printf '%s %s\n' "[$(date '+%Y-%m-%d %H:%M:%S')]" "$*" >> "$RUNTIME_LOG"
}

configure_private_environment() {
  local existing_path
  existing_path="${PATH:-}"
  export PATH="$ENV_PREFIX/bin${existing_path:+:$existing_path}"
  export LD_LIBRARY_PATH="$ENV_PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export XDG_DATA_DIRS="$ENV_PREFIX/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  export GI_TYPELIB_PATH="$ENV_PREFIX/lib/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}"
  export CONDA_PREFIX="$ENV_PREFIX"
  export CONDA_DEFAULT_ENV="easyrob"
  export CONDA_SHLVL="1"
}

start_opening_notice() {
  if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    return
  fi

  if command -v zenity >/dev/null 2>&1; then
    (
      zenity --info \
        --title="EasyRob" \
        --text="EasyRob is opening..." \
        --timeout=15 \
        --width=320 \
        --no-wrap
    ) >/dev/null 2>&1 &
    NOTICE_PID="$!"
    return
  fi

  if command -v xmessage >/dev/null 2>&1; then
    (
      xmessage -center -timeout 15 "EasyRob is opening..."
    ) >/dev/null 2>&1 &
    NOTICE_PID="$!"
  fi
}

stop_opening_notice() {
  if [[ -n "$NOTICE_PID" ]] && kill -0 "$NOTICE_PID" >/dev/null 2>&1; then
    kill "$NOTICE_PID" >/dev/null 2>&1 || true
    wait "$NOTICE_PID" 2>/dev/null || true
  fi
}

if [[ ! -d "$ENV_PREFIX" ]]; then
  echo "EasyRob environment not found at $ENV_PREFIX" >&2
  exit 1
fi

if [[ ! -x "$ENV_PYTHON" ]]; then
  echo "EasyRob Python interpreter not found at $ENV_PYTHON" >&2
  exit 1
fi

log "Launching EasyRob from $ENV_PREFIX"
log "Using Python interpreter at $ENV_PYTHON"

configure_private_environment
start_opening_notice
trap stop_opening_notice EXIT

LAUNCH_COMMAND=(
  "$ENV_PYTHON"
  -I
  -c
  "from robert.gui_easyrob.easyrob_launcher import main; raise SystemExit(main() or 0)"
)

"${LAUNCH_COMMAND[@]}" >> "$RUNTIME_LOG" 2>&1
