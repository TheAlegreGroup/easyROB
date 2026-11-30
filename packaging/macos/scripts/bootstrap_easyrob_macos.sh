#!/usr/bin/env bash
set -euo pipefail

APP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_BUNDLE_PATH="$(cd "$APP_ROOT/.." && pwd)"
RESOURCES_DIR="$APP_ROOT/Resources"
SHARED_DIR="$RESOURCES_DIR/shared"
BOOTSTRAP_DIR="$APP_ROOT/Helpers"
ARCHITECTURE_UTILS="$RESOURCES_DIR/scripts/architecture_utils.sh"
LAUNCH_LOCK_SCRIPT="$SHARED_DIR/launch_lock.sh"

if [[ ! -r "$ARCHITECTURE_UTILS" ]]; then
  echo "EasyRob architecture utilities are missing: $ARCHITECTURE_UTILS" >&2
  exit 1
fi
source "$ARCHITECTURE_UTILS"

if [[ ! -r "$LAUNCH_LOCK_SCRIPT" ]]; then
  echo "EasyRob launch lock helper is missing: $LAUNCH_LOCK_SCRIPT" >&2
  exit 1
fi
source "$LAUNCH_LOCK_SCRIPT"

LEGACY_APP_SUPPORT_DIR="${HOME}/Library/Application Support/EasyRob"
APP_SUPPORT_DIR="${HOME}/Library/ApplicationSupport/EasyRob"
WORK_DIR="$APP_SUPPORT_DIR/workspace"
MICROMAMBA_DIR="$APP_SUPPORT_DIR/micromamba"
BIN_DIR="$MICROMAMBA_DIR/bin"
MICROMAMBA_BIN="$BIN_DIR/micromamba"
ENV_PREFIX="$APP_SUPPORT_DIR/env"
CACHE_DIR="$APP_SUPPORT_DIR/cache"
LOG_DIR="$APP_SUPPORT_DIR/logs"
MAMBA_ROOT_PREFIX="$MICROMAMBA_DIR/root"

VERSION_FILE="$SHARED_DIR/version.txt"
INSTALLED_VERSION_FILE="$CACHE_DIR/installed-version.txt"
INSTALLED_BUNDLE_ID_FILE="$CACHE_DIR/installed-bundle-id.txt"
ENV_FILE="$SHARED_DIR/env.yaml"
CONDA_ENV_FILE="$CACHE_DIR/env-conda.yaml"
PIP_REQUIREMENTS_FILE="$CACHE_DIR/pip-requirements.txt"
WORKSPACE_README="$WORK_DIR/README.txt"
UNINSTALL_SCRIPT="$APP_SUPPORT_DIR/uninstall_easyrob.sh"
UNINSTALL_COMMAND="$APP_SUPPORT_DIR/uninstall_easyrob.command"
INSTALL_LOG="$LOG_DIR/install.log"
INSTALL_ERR_LOG="$LOG_DIR/install-error.log"
RUNTIME_LOG="$LOG_DIR/runtime.log"
RUNTIME_ERR_LOG="$LOG_DIR/runtime-error.log"
LOCK_DIR="$CACHE_DIR/launch.lock"
ENV_PYTHON="$ENV_PREFIX/bin/python"
ENV_PYTHONW="$ENV_PREFIX/bin/pythonw"
ENV_PYTHON_APP="$ENV_PREFIX/python.app/Contents/MacOS/python"
NOTICE_PID=""

migrate_legacy_support_dir() {
  if [[ -d "$LEGACY_APP_SUPPORT_DIR" && ! -e "$APP_SUPPORT_DIR" ]]; then
    mkdir -p "$(dirname "$APP_SUPPORT_DIR")" || return 1
    mv "$LEGACY_APP_SUPPORT_DIR" "$APP_SUPPORT_DIR"
  fi
}

ensure_directories() {
  migrate_legacy_support_dir || return 1
  mkdir -p \
    "$APP_SUPPORT_DIR" \
    "$WORK_DIR" \
    "$CACHE_DIR" \
    "$LOG_DIR" || return 1
  mkdir -p \
    "$MICROMAMBA_DIR" \
    "$BIN_DIR"
}

write_workspace_readme() {
  cat >"$WORKSPACE_README" <<EOF
EasyRob workspace

Place your CSV files and project folders in this workspace before running workflows.

macOS build note:
- EasyRob is configured to work inside this private workspace.
- Avoid running workflows directly from Desktop, Downloads, or Documents.
EOF
}

write_uninstallers() {
  cat >"$UNINSTALL_SCRIPT" <<EOF || return 1
#!/usr/bin/env bash
set -euo pipefail

APP_SUPPORT_DIR="$APP_SUPPORT_DIR"
LEGACY_APP_SUPPORT_DIR="$LEGACY_APP_SUPPORT_DIR"
APP_BUNDLE_PATH="$APP_BUNDLE_PATH"
EXPECTED_APP_SUPPORT_DIR="$HOME/Library/ApplicationSupport/EasyRob"
UNINSTALL_LOG="\${TMPDIR:-/tmp}/easyrob-uninstall.log"

confirm_uninstall() {
  osascript \
    -e 'display dialog "Uninstall EasyRob?\n\nThis will remove EasyRob.app and ~/Library/Application Support/EasyRob." buttons {"Cancel", "Uninstall"} default button "Uninstall" with icon caution' \
    -e 'button returned of result' 2>/dev/null || true
}

show_result() {
  local message="\$1"
  local icon="\$2"
  osascript -e "display dialog \\"\$message\\" buttons {\\"OK\\"} default button \\"OK\\" with icon \$icon" >/dev/null 2>&1 || true
}

abort_if_unexpected_path() {
  local actual_path="\$1"
  local expected_path="\$2"
  local label="\$3"

  if [[ "\$actual_path" != "\$expected_path" ]]; then
    echo "Unexpected \$label path: \$actual_path" >>"\$UNINSTALL_LOG"
    echo "Expected: \$expected_path" >>"\$UNINSTALL_LOG"
    show_result "EasyRob uninstall was stopped because the \$label path was unexpected.\n\nCheck this log for details:\n\$UNINSTALL_LOG" stop
    exit 1
  fi
}

if [[ "\$(confirm_uninstall)" != "Uninstall" ]]; then
  exit 0
fi

cd "\$HOME"
: >"\$UNINSTALL_LOG"

echo "Starting EasyRob uninstall" >>"\$UNINSTALL_LOG"
echo "App bundle: \$APP_BUNDLE_PATH" >>"\$UNINSTALL_LOG"
echo "Support dir: \$APP_SUPPORT_DIR" >>"\$UNINSTALL_LOG"
echo "Legacy support dir: \$LEGACY_APP_SUPPORT_DIR" >>"\$UNINSTALL_LOG"

abort_if_unexpected_path "\$APP_SUPPORT_DIR" "\$EXPECTED_APP_SUPPORT_DIR" "Application Support"
case "\$APP_BUNDLE_PATH" in
  */EasyRob.app) ;;
  *)
    echo "Unexpected app bundle path: \$APP_BUNDLE_PATH" >>"\$UNINSTALL_LOG"
    show_result "EasyRob uninstall was stopped because the app bundle path was unexpected.\n\nCheck this log for details:\n\$UNINSTALL_LOG" stop
    exit 1
    ;;
esac

if [[ -d "\$LEGACY_APP_SUPPORT_DIR" && "\$LEGACY_APP_SUPPORT_DIR" != "\$APP_SUPPORT_DIR" ]]; then
  case "\$LEGACY_APP_SUPPORT_DIR" in
    "$HOME/Library/Application Support/EasyRob") ;;
    *)
      echo "Unexpected legacy support path: \$LEGACY_APP_SUPPORT_DIR" >>"\$UNINSTALL_LOG"
      show_result "EasyRob uninstall was stopped because the legacy support path was unexpected.\n\nCheck this log for details:\n\$UNINSTALL_LOG" stop
      exit 1
      ;;
  esac
fi

osascript -e 'tell application id "com.thealegregroup.easyrob" to quit' >/dev/null 2>&1 || true
sleep 2

SUPPORT_REMOVED=0
APP_REMOVED=0

if [[ -d "\$APP_SUPPORT_DIR" ]]; then
  rm -rf "\$APP_SUPPORT_DIR" >>"\$UNINSTALL_LOG" 2>&1 || true
fi
if [[ -d "\$LEGACY_APP_SUPPORT_DIR" && "\$LEGACY_APP_SUPPORT_DIR" != "\$APP_SUPPORT_DIR" ]]; then
  rm -rf "\$LEGACY_APP_SUPPORT_DIR" >>"\$UNINSTALL_LOG" 2>&1 || true
fi
if [[ ! -d "\$APP_SUPPORT_DIR" ]]; then
  SUPPORT_REMOVED=1
fi

if [[ -d "\$APP_BUNDLE_PATH" ]]; then
  rm -rf "\$APP_BUNDLE_PATH" >>"\$UNINSTALL_LOG" 2>&1 || true
fi

if [[ ! -d "\$APP_BUNDLE_PATH" ]]; then
  APP_REMOVED=1
fi

if [[ "\$SUPPORT_REMOVED" == "1" && "\$APP_REMOVED" == "1" ]]; then
  show_result "EasyRob was uninstalled successfully." note
  exit 0
fi

if [[ "\$SUPPORT_REMOVED" == "1" && "\$APP_REMOVED" != "1" ]]; then
  show_result "EasyRob removed its private files, but EasyRob.app is still present.\n\nPlease delete /Applications/EasyRob.app manually." caution
  exit 1
fi

show_result "EasyRob could not be fully uninstalled.\n\nCheck this log for details:\n\$UNINSTALL_LOG" stop
exit 1
EOF

  cat >"$UNINSTALL_COMMAND" <<EOF || return 1
#!/usr/bin/env bash
exec "$UNINSTALL_SCRIPT"
EOF

  chmod 0755 "$UNINSTALL_SCRIPT" "$UNINSTALL_COMMAND"
}

log() {
  printf '%s %s\n' "[$(date '+%Y-%m-%d %H:%M:%S')]" "$*" >>"$INSTALL_LOG"
}

runtime_log() {
  printf '%s %s\n' "[$(date '+%Y-%m-%d %H:%M:%S')]" "$*" >>"$RUNTIME_LOG"
}

show_error_dialog() {
  local message="$1"
  osascript -e "display dialog \"$message\" buttons {\"OK\"} default button \"OK\" with icon stop" >/dev/null 2>&1 || true
}

show_info_dialog() {
  local message="$1"
  osascript -e "display dialog \"$message\" buttons {\"OK\"} default button \"OK\" with icon note" >/dev/null 2>&1 || true
}

start_notice() {
  local text="$1"
  stop_notice
  (
    osascript -e "display dialog \"$text\" buttons {\"OK\"} default button \"OK\" giving up after 86400 with icon note"
  ) >/dev/null 2>&1 &
  NOTICE_PID="$!"
}

stop_notice() {
  if [[ -n "$NOTICE_PID" ]] && kill -0 "$NOTICE_PID" >/dev/null 2>&1; then
    kill "$NOTICE_PID" >/dev/null 2>&1 || true
    wait "$NOTICE_PID" 2>/dev/null || true
  fi
  NOTICE_PID=""
}

schedule_notice_stop() {
  local pid="$1"
  local delay_seconds="$2"
  if [[ -z "$pid" ]]; then
    return
  fi
  (
    sleep "$delay_seconds"
    if kill -0 "$pid" >/dev/null 2>&1; then
      kill "$pid" >/dev/null 2>&1 || true
      wait "$pid" 2>/dev/null || true
    fi
  ) >/dev/null 2>&1 &
}

update_notice() {
  local step="$1"
  local message="$2"
  start_notice "EasyRob setup in progress.\n\nStep $step of 6:\n$message\n\nPlease keep this window open."
}

cleanup() {
  stop_notice
  release_launch_lock "$LOCK_DIR"
}

clear_execution_attributes() {
  local target="$1"
  if [[ -e "$target" ]] && command -v xattr >/dev/null 2>&1; then
    xattr -cr "$target" >/dev/null 2>&1 || true
  fi
}

configure_private_environment() {
  local existing_path
  existing_path="${PATH:-}"
  export PATH="$ENV_PREFIX/bin${existing_path:+:$existing_path}"
  export DYLD_LIBRARY_PATH="$ENV_PREFIX/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
  export XDG_DATA_DIRS="$ENV_PREFIX/share${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
  export GI_TYPELIB_PATH="$ENV_PREFIX/lib/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}"
  export CONDA_PREFIX="$ENV_PREFIX"
  export CONDA_DEFAULT_ENV="easyrob"
  export CONDA_SHLVL="1"
  export MAMBA_ROOT_PREFIX
  export EASYROB_WORKSPACE_DIR="$WORK_DIR"
  export QT_OPENGL="software"
  export QTWEBENGINE_DISABLE_SANDBOX="1"
  export QTWEBENGINE_CHROMIUM_FLAGS="--disable-gpu --disable-gpu-compositing"
}

configure_build_environment() {
  configure_private_environment
  export PKG_CONFIG_PATH="$ENV_PREFIX/lib/pkgconfig:$ENV_PREFIX/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export OPENSSL_DIR="$ENV_PREFIX"
  export OPENSSL_INCLUDE_DIR="$ENV_PREFIX/include"
  export OPENSSL_LIB_DIR="$ENV_PREFIX/lib"
}

run_install_command() {
  log "Running: $*" || return 1
  if ! "$@" >>"$INSTALL_LOG" 2>>"$INSTALL_ERR_LOG"; then
    log "Command failed: $*"
    return 1
  fi
}

run_environment_create_with_retry() {
  local max_environment_create_attempts=3
  local attempt=1

  while (( attempt <= max_environment_create_attempts )); do
    if run_install_command "$MICROMAMBA_BIN" create -y -p "$ENV_PREFIX" -f "$CONDA_ENV_FILE"; then
      return 0
    fi
    if (( attempt == max_environment_create_attempts )); then
      return 1
    fi
    log "Environment creation attempt $attempt of $max_environment_create_attempts failed; retrying in $((attempt * 5)) seconds."
    sleep "$((attempt * 5))"
    ((attempt++))
  done
}

macos_major_version() {
  sw_vers -productVersion 2>/dev/null | awk -F. '{ print $1 }'
}

validate_macos_version() {
  local major_version
  major_version="$(macos_major_version)"
  if [[ ! "$major_version" =~ ^[0-9]+$ ]]; then
    echo "Could not determine macOS version." >>"$INSTALL_ERR_LOG"
    return 1
  fi
  if [[ "$major_version" -lt 12 ]]; then
    echo "Unsupported macOS version: $(sw_vers -productVersion 2>/dev/null || true). EasyRob requires macOS 12 or newer." >>"$INSTALL_ERR_LOG"
    return 1
  fi
}

require_file() {
  local path="$1"
  local description="$2"
  if [[ ! -e "$path" ]]; then
    echo "Missing $description at $path" >>"$INSTALL_ERR_LOG"
    return 1
  fi
}

prepare_split_env_files() {
  rm -f "$CONDA_ENV_FILE" "$PIP_REQUIREMENTS_FILE" || return 1
  awk '
    BEGIN { in_pip = 0 }
    { sub(/\r$/, "") }
    /^dependencies:[ \t]*$/ {
      print $0 >> conda_file
      print "  - python.app" >> conda_file
      next
    }
    /^  - pip:$/ { in_pip = 1; next }
    {
      if (in_pip) {
        if ($0 ~ /^      - /) {
          print substr($0, 9) >> pip_file
          next
        }
        in_pip = 0
      }
      print $0 >> conda_file
    }
  ' conda_file="$CONDA_ENV_FILE" pip_file="$PIP_REQUIREMENTS_FILE" "$ENV_FILE" \
    2>>"$INSTALL_ERR_LOG"
}

copy_bundled_micromamba() {
  local platform asset_name bundled_asset

  platform="$(detect_micromamba_platform)" || {
    echo "Unsupported machine architecture: $(uname -m)" >>"$INSTALL_ERR_LOG"
    return 1
  }
  asset_name="micromamba-$platform"
  bundled_asset="$BOOTSTRAP_DIR/$asset_name"

  require_file "$bundled_asset" "bundled Micromamba asset" || return 1
  run_install_command install -m 0755 "$bundled_asset" "$MICROMAMBA_BIN" || return 1
  clear_execution_attributes "$MICROMAMBA_BIN"
  require_file "$MICROMAMBA_BIN" "copied Micromamba binary" || return 1
  run_install_command "$MICROMAMBA_BIN" --version || return 1
}

validate_environment() {
  local expected_version="$1"
  local environment_architecture platform qtwebengine_description qtwebengine_process

  if [[ ! -x "$ENV_PYTHON" ]]; then
    echo "EasyRob Python interpreter was not created at $ENV_PYTHON" >>"$INSTALL_ERR_LOG"
    return 1
  fi

  platform="$(detect_micromamba_platform)" || {
    echo "Could not determine the expected macOS runtime platform." >>"$INSTALL_ERR_LOG"
    return 1
  }
  environment_architecture="$("$ENV_PYTHON" -c "import platform; print(platform.machine())" 2>>"$INSTALL_ERR_LOG")" || return 1
  if ! environment_architecture_matches_platform "$environment_architecture" "$platform"; then
    echo "EasyRob Python architecture $environment_architecture does not match $platform." >>"$INSTALL_ERR_LOG"
    return 1
  fi

  configure_private_environment
  run_install_command "$ENV_PYTHON" -I "$SHARED_DIR/validate_runtime.py" "$expected_version" \
    robert.gui_easyrob.easyrob_launcher || return 1

  qtwebengine_process="$(find "$ENV_PREFIX" -name QtWebEngineProcess -print -quit 2>/dev/null || true)"
  if [[ -z "$qtwebengine_process" ]]; then
    echo "QtWebEngineProcess was not found in the EasyRob environment." >>"$INSTALL_ERR_LOG"
    return 1
  fi
  qtwebengine_description="$(file "$qtwebengine_process" 2>>"$INSTALL_ERR_LOG")" || return 1
  if ! binary_description_supports_platform "$qtwebengine_description" "$platform"; then
    echo "QtWebEngineProcess does not support $platform: $qtwebengine_description" >>"$INSTALL_ERR_LOG"
    return 1
  fi
  log "Validated Python architecture: $environment_architecture"
  log "Validated QtWebEngineProcess: $qtwebengine_description"
}

remove_previous_runtime() {
  log "Removing the previous EasyRob environment" || return 1
  rm -rf "$ENV_PREFIX" 2>>"$INSTALL_ERR_LOG" || return 1
  if [[ "$install_reason" == "architecture_mismatch" ]]; then
    log "Removing the Micromamba cache for the previous architecture" || return 1
    rm -rf "$MAMBA_ROOT_PREFIX" 2>>"$INSTALL_ERR_LOG" || return 1
  fi
}

install_runtime() {
  local platform machine_arch macos_version

  if [[ -z "$current_version" ]]; then
    echo "The installer does not specify the expected ROBERT version." >>"$INSTALL_ERR_LOG"
    return 1
  fi

  validate_macos_version || return 1
  require_file "$ENV_FILE" "shared environment file" || return 1

  platform="$(detect_micromamba_platform)" || return 1
  machine_arch="$(uname -m)" || return 1
  macos_version="$(sw_vers -productVersion 2>/dev/null || true)"

  log "Preparing EasyRob runtime at $APP_SUPPORT_DIR"
  log "Workspace: $WORK_DIR"
  log "macOS version: $macos_version"
  log "Machine architecture: $machine_arch"
  log "Micromamba platform: $platform"

  update_notice 1 "Creating application folders."
  write_workspace_readme || return 1

  update_notice 2 "Copying bundled Micromamba."
  copy_bundled_micromamba || return 1

  update_notice 3 "Preparing the private environment definition."
  prepare_split_env_files || return 1

  update_notice 4 "Cleaning the previous private runtime."
  rm -f "$INSTALLED_VERSION_FILE" "$INSTALLED_BUNDLE_ID_FILE" || return 1
  remove_previous_runtime || return 1
  mkdir -p "$MAMBA_ROOT_PREFIX" 2>>"$INSTALL_ERR_LOG" || return 1

  update_notice 5 "Creating the private EasyRob environment."
  export MAMBA_ROOT_PREFIX
  export CONDA_SUBDIR="$platform"
  export PYTHONNOUSERSITE=1
  run_environment_create_with_retry || return 1

  if [[ -s "$PIP_REQUIREMENTS_FILE" ]]; then
    update_notice 6 "Installing Python packages."
    configure_build_environment || return 1
    run_install_command "$ENV_PYTHON" -m pip install -r "$PIP_REQUIREMENTS_FILE" || return 1
  fi

  shopt -s nullglob
  local robert_wheels=("$SHARED_DIR"/assets/robert-*.whl)
  shopt -u nullglob
  if (( ${#robert_wheels[@]} > 1 )); then
    echo "Expected at most one bundled ROBERT wheel in $SHARED_DIR/assets, found ${#robert_wheels[@]}" >>"$INSTALL_ERR_LOG"
    return 1
  fi
  if (( ${#robert_wheels[@]} == 1 )); then
    update_notice 6 "Installing bundled ROBERT."
    run_install_command "$ENV_PYTHON" -m pip install --no-cache-dir "${robert_wheels[0]}" || return 1
  fi

  clear_execution_attributes "$ENV_PREFIX"
  update_notice 6 "Validating the installed runtime."
  validate_environment "$current_version" || return 1

  printf '%s' "$current_version" > "$INSTALLED_VERSION_FILE" || return 1
  printf '%s\n' "$current_bundle_identity" > "$INSTALLED_BUNDLE_ID_FILE"
}

launch_easyrob() {
  local launcher_python

  runtime_log "Launching EasyRob from $ENV_PREFIX"
  runtime_log "Using working directory at $WORK_DIR"

  launcher_python="$ENV_PYTHON"
  if [[ -x "$ENV_PYTHONW" ]]; then
    launcher_python="$ENV_PYTHONW"
  elif [[ -x "$ENV_PYTHON_APP" ]]; then
    launcher_python="$ENV_PYTHON_APP"
  fi
  runtime_log "Using Python interpreter at $launcher_python"

  if [[ ! -x "$launcher_python" ]]; then
    echo "EasyRob Python launcher not found at $launcher_python" >>"$RUNTIME_ERR_LOG"
    return 1
  fi

  configure_private_environment
  cd "$WORK_DIR" || return 1
  release_launch_lock "$LOCK_DIR"
  trap - EXIT
  exec "$launcher_python" -c "from robert.gui_easyrob.easyrob_launcher import main; raise SystemExit(main() or 0)" \
    >>"$RUNTIME_LOG" 2>>"$RUNTIME_ERR_LOG"
}

ensure_directories

if ! acquire_launch_lock "$LOCK_DIR"; then
  osascript -e 'display notification "EasyRob is already starting..." with title "EasyRob"' >/dev/null 2>&1 || true
  exit 0
fi
trap cleanup EXIT
write_uninstallers

current_version=""
if [[ -f "$VERSION_FILE" ]]; then
  current_version="$(tr -d '\r\n' < "$VERSION_FILE")"
fi

installed_version=""
if [[ -f "$INSTALLED_VERSION_FILE" ]]; then
  installed_version="$(tr -d '\r\n' < "$INSTALLED_VERSION_FILE")"
fi

current_bundle_identity="$(stat -f '%d:%i' "$APP_BUNDLE_PATH")" || {
  show_error_dialog "EasyRob could not identify its app bundle at $APP_BUNDLE_PATH."
  exit 1
}
installed_bundle_identity=""
if [[ -f "$INSTALLED_BUNDLE_ID_FILE" ]]; then
  installed_bundle_identity="$(tr -d '\r\n' < "$INSTALLED_BUNDLE_ID_FILE")"
fi

has_existing_install=0
if [[ -x "$MICROMAMBA_BIN" || -d "$ENV_PREFIX" || -n "$installed_version" ]]; then
  has_existing_install=1
fi

need_install=0
install_reason="first_install"
if [[ ! -x "$MICROMAMBA_BIN" || ! -d "$ENV_PREFIX" || ! -x "$ENV_PYTHON" ]]; then
  need_install=1
  if [[ "$has_existing_install" == "1" ]]; then
    install_reason="repair"
  fi
fi
if [[ "$has_existing_install" == "1" && "$current_bundle_identity" != "$installed_bundle_identity" && "$need_install" == "0" ]]; then
  need_install=1
  install_reason="reinstall"
fi
if [[ "$has_existing_install" == "1" && -n "$current_version" && "$current_version" != "$installed_version" ]]; then
  need_install=1
  install_reason="update"
fi

expected_platform="$(detect_micromamba_platform)" || {
  show_error_dialog "EasyRob does not support this Mac architecture: $(uname -m)."
  exit 1
}
installed_environment_architecture=""
if [[ -x "$ENV_PYTHON" ]]; then
  installed_environment_architecture="$("$ENV_PYTHON" -c "import platform; print(platform.machine())" 2>/dev/null || true)"
  if ! environment_architecture_matches_platform "$installed_environment_architecture" "$expected_platform"; then
    need_install=1
    install_reason="architecture_mismatch"
  fi
fi

if [[ "$need_install" == "1" ]]; then
  install_notice="EasyRob is being set up for the first time.\n\nThis may take a few minutes while the private runtime is installed.\n\nThe app will work only inside this workspace on macOS:\n$WORK_DIR"
  install_success_message="EasyRob finished installing successfully.\n\nPlease open EasyRob again to start the application.\n\nWorkspace:\n$WORK_DIR"

  if [[ "$install_reason" == "update" ]]; then
    install_notice="EasyRob found an existing installation and needs to update its private runtime.\n\nInstalled version: ${installed_version:-unknown}\nNew version: ${current_version:-unknown}\n\nThis may take a few minutes.\n\nThe app will work only inside this workspace on macOS:\n$WORK_DIR"
    install_success_message="EasyRob finished updating successfully.\n\nPlease open EasyRob again to start the application.\n\nWorkspace:\n$WORK_DIR"
  elif [[ "$install_reason" == "reinstall" ]]; then
    install_notice="EasyRob.app was replaced. Its private runtime will be rebuilt while the workspace is kept.\n\nThis may take a few minutes.\n\nWorkspace:\n$WORK_DIR"
    install_success_message="EasyRob finished reinstalling successfully.\n\nPlease open EasyRob again to start the application.\n\nWorkspace:\n$WORK_DIR"
  elif [[ "$install_reason" == "repair" ]]; then
    install_notice="EasyRob found an existing installation, but its private runtime is incomplete or damaged.\n\nEasyRob will repair the private runtime now. This may take a few minutes.\n\nThe app will work only inside this workspace on macOS:\n$WORK_DIR"
    install_success_message="EasyRob finished repairing successfully.\n\nPlease open EasyRob again to start the application.\n\nWorkspace:\n$WORK_DIR"
  elif [[ "$install_reason" == "architecture_mismatch" ]]; then
    install_notice="EasyRob found a runtime for ${installed_environment_architecture:-an unknown architecture}, but this Mac requires $expected_platform.\n\nEasyRob will rebuild its private runtime without changing your workspace. This may take a few minutes.\n\nWorkspace:\n$WORK_DIR"
    install_success_message="EasyRob rebuilt its runtime for $expected_platform successfully.\n\nPlease open EasyRob again to start the application.\n\nWorkspace:\n$WORK_DIR"
  fi

  : >"$INSTALL_LOG"
  : >"$INSTALL_ERR_LOG"
  start_notice "$install_notice"
  log "Install reason: $install_reason"
  if ! install_runtime; then
    show_error_dialog "EasyRob installation failed. Check the logs in ~/Library/ApplicationSupport/EasyRob/logs."
    exit 1
  fi
  stop_notice
  show_info_dialog "$install_success_message"
  exit 0
fi

: >"$RUNTIME_LOG"
: >"$RUNTIME_ERR_LOG"
start_notice "EasyRob is opening...\n\nPlease wait.\n\nThe first launch may take a little longer.\n\nOn macOS, please work inside the EasyRob workspace:\n$WORK_DIR"
sleep 0.5
schedule_notice_stop "$NOTICE_PID" 6
if ! launch_easyrob; then
  show_error_dialog "EasyRob could not start. Check the logs in ~/Library/ApplicationSupport/EasyRob/logs."
  exit 1
fi
