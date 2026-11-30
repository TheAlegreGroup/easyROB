#!/usr/bin/env bash
set -euo pipefail

export EASYROB_SCRIPT_ROOT="${EASYROB_SCRIPT_ROOT:-/usr/lib/easyrob}"
export EASYROB_INSTALL_ROOT="${EASYROB_INSTALL_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/easyrob}"
export EASYROB_ENV_FILE="${EASYROB_ENV_FILE:-$EASYROB_SCRIPT_ROOT/shared/env.yaml}"
export EASYROB_VERSION_FILE="${EASYROB_VERSION_FILE:-$EASYROB_SCRIPT_ROOT/shared/version.txt}"
export EASYROB_INSTALL_GENERATION_FILE="${EASYROB_INSTALL_GENERATION_FILE:-/var/lib/easyrob/install-generation.txt}"
export EASYROB_ICON_SOURCE="${EASYROB_ICON_SOURCE:-/usr/share/pixmaps/easyrob.ico}"
export EASYROB_BUNDLED_MICROMAMBA="${EASYROB_BUNDLED_MICROMAMBA:-$EASYROB_SCRIPT_ROOT/bootstrap/micromamba}"
export EASYROB_SKIP_APPLICATION_DESKTOP="${EASYROB_SKIP_APPLICATION_DESKTOP:-1}"
export EASYROB_SKIP_DESKTOP_SHORTCUT="${EASYROB_SKIP_DESKTOP_SHORTCUT:-1}"
NOTICE_PID=""
CURRENT_VERSION_FILE="$EASYROB_VERSION_FILE"
INSTALLED_VERSION_FILE="$EASYROB_INSTALL_ROOT/cache/installed-version.txt"
INSTALLED_GENERATION_FILE="$EASYROB_INSTALL_ROOT/cache/installed-generation.txt"
ENV_PREFIX="$EASYROB_INSTALL_ROOT/envs/easyrob"

start_notice() {
  local text="$1"

  if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    return
  fi

  if command -v zenity >/dev/null 2>&1; then
    (
      zenity --info \
        --title="EasyRob" \
        --text="$text" \
        --width=420
    ) >/dev/null 2>&1 &
    NOTICE_PID="$!"
    return
  fi

  if command -v xmessage >/dev/null 2>&1; then
    (
      xmessage -center "$text"
    ) >/dev/null 2>&1 &
    NOTICE_PID="$!"
  fi
}

stop_installing_notice() {
  if [[ -n "$NOTICE_PID" ]] && kill -0 "$NOTICE_PID" >/dev/null 2>&1; then
    kill "$NOTICE_PID" >/dev/null 2>&1 || true
    wait "$NOTICE_PID" 2>/dev/null || true
  fi
  NOTICE_PID=""
}

show_install_error() {
  local message="$1"
  printf '%s\n' "$message" >&2
  if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    if command -v zenity >/dev/null 2>&1; then
      zenity --error --title="EasyRob" --text="$message" --width=460 || true
    elif command -v xmessage >/dev/null 2>&1; then
      xmessage -center "$message" || true
    fi
  fi
}

if [[ "${1:-}" == "--uninstall-user-data" ]]; then
  exec "$EASYROB_SCRIPT_ROOT/scripts/uninstall_easyrob.sh"
fi

if [[ "${1:-}" == "--uninstall" ]]; then
  exec "$EASYROB_SCRIPT_ROOT/scripts/uninstall_easyrob_full.sh"
fi

LAUNCH_LOCK_SCRIPT="$EASYROB_SCRIPT_ROOT/shared/launch_lock.sh"
if [[ ! -r "$LAUNCH_LOCK_SCRIPT" ]]; then
  echo "EasyRob launch lock helper is missing: $LAUNCH_LOCK_SCRIPT" >&2
  exit 1
fi
source "$LAUNCH_LOCK_SCRIPT"
mkdir -p "$EASYROB_INSTALL_ROOT/cache"
LAUNCH_LOCK_DIR="$EASYROB_INSTALL_ROOT/cache/launch.lock"
if ! acquire_launch_lock "$LAUNCH_LOCK_DIR"; then
  echo "EasyRob is already starting." >&2
  exit 0
fi
trap 'stop_installing_notice; release_launch_lock "$LAUNCH_LOCK_DIR"' EXIT
active_runtime_needs_repair=0
if [[ -L "$EASYROB_INSTALL_ROOT/envs/current" ]]; then
  if [[ -x "$EASYROB_INSTALL_ROOT/envs/current/bin/python" || ! -x "$ENV_PREFIX/bin/python" ]]; then
    ENV_PREFIX="$EASYROB_INSTALL_ROOT/envs/current"
    INSTALLED_VERSION_FILE="$ENV_PREFIX/.installed-version"
    INSTALLED_GENERATION_FILE="$ENV_PREFIX/.installed-generation"
  else
    active_runtime_needs_repair=1
  fi
fi
ENV_PYTHON="$ENV_PREFIX/bin/python"

current_version=""
if [[ -f "$CURRENT_VERSION_FILE" ]]; then
  current_version="$(tr -d '\r\n' < "$CURRENT_VERSION_FILE")"
fi

installed_version=""
if [[ -f "$INSTALLED_VERSION_FILE" ]]; then
  installed_version="$(tr -d '\r\n' < "$INSTALLED_VERSION_FILE")"
fi

current_generation=""
if [[ -f "$EASYROB_INSTALL_GENERATION_FILE" ]]; then
  current_generation="$(tr -d '\r\n' < "$EASYROB_INSTALL_GENERATION_FILE")"
fi
installed_generation=""
if [[ -f "$INSTALLED_GENERATION_FILE" ]]; then
  installed_generation="$(tr -d '\r\n' < "$INSTALLED_GENERATION_FILE")"
fi

has_existing_install=0
if [[ -d "$ENV_PREFIX" || -n "$installed_version" ]]; then
  has_existing_install=1
fi

need_install=0
install_reason="first_install"
if [[ "$active_runtime_needs_repair" == "1" || ! -x "$ENV_PYTHON" ]]; then
  need_install=1
  if [[ "$has_existing_install" == "1" ]]; then
    install_reason="repair"
  fi
fi
if [[ "$has_existing_install" == "1" && -n "$current_generation" && "$current_generation" != "$installed_generation" && "$need_install" == "0" ]]; then
  need_install=1
  install_reason="reinstall"
fi
if [[ "$has_existing_install" == "1" && -n "$current_version" && "$current_version" != "$installed_version" ]]; then
  need_install=1
  install_reason="update"
fi

if [[ "$need_install" == "1" ]]; then
  install_notice="EasyRob is being set up for the first time. This may take a few minutes. Please keep this window open."
  if [[ "$install_reason" == "update" ]]; then
    install_notice="EasyRob found an existing installation and needs to update its private runtime. Installed version: ${installed_version:-unknown}. New version: ${current_version:-unknown}. This may take a few minutes. Please keep this window open."
  elif [[ "$install_reason" == "reinstall" ]]; then
    install_notice="EasyRob was installed again. Its private runtime will be rebuilt while the workspace is kept. This may take a few minutes. Please keep this window open."
  elif [[ "$install_reason" == "repair" ]]; then
    install_notice="EasyRob found an existing installation, but its private runtime is incomplete or damaged. EasyRob will repair the private runtime now. This may take a few minutes. Please keep this window open."
  fi

  start_notice "$install_notice"
  if "$EASYROB_SCRIPT_ROOT/scripts/install_easyrob.sh"; then
    stop_installing_notice
  else
    stop_installing_notice
    install_error="EasyRob could not prepare its runtime. Logs: $EASYROB_INSTALL_ROOT/logs"
    if [[ -n "$installed_version" && -x "$ENV_PYTHON" ]]; then
      show_install_error "$install_error. Starting the previous version ($installed_version)."
    else
      show_install_error "$install_error"
      exit 1
    fi
  fi
fi

release_launch_lock "$LAUNCH_LOCK_DIR"
trap - EXIT
exec "$EASYROB_SCRIPT_ROOT/scripts/launch_easyrob.sh"
