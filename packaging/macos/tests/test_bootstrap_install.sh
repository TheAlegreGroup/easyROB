#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT
TEST_HOME="$TEST_DIR/home"
export PATH="$TEST_DIR/bin:$PATH"
export TRACE_FILE="$TEST_DIR/commands.log"
export TEST_PREFIX="$TEST_HOME/Library/ApplicationSupport/EasyRob"
resources="$TEST_DIR/EasyRob.app/Contents/Resources"
mkdir -p "$TEST_DIR/bin" "$resources/"{scripts,shared/assets} "$resources/../Helpers" \
  "$TEST_PREFIX/micromamba/root/pkgs" "$TEST_PREFIX/env"
cp "$REPO_ROOT/packaging/macos/scripts/"{architecture_utils,bootstrap_easyrob_macos}.sh \
  "$resources/scripts/"
cp "$REPO_ROOT/packaging/shared/"{launch_lock.sh,validate_runtime.py} "$resources/shared/"
version="$(python3 "$REPO_ROOT/packaging/shared/release_version.py")"
python3 "$REPO_ROOT/packaging/shared/prepare_environment.py" \
  "$REPO_ROOT/packaging/shared/env_robert.yaml" "$resources/shared/env.yaml" --version "$version"
printf '%s\n' "$version" > "$resources/shared/version.txt"
touch "$TEST_PREFIX/micromamba/root/pkgs/cached-package" "$TEST_PREFIX/env/previous-runtime"

cat > "$TEST_DIR/bin/mock" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "${0##*/}" in
  uname) printf 'x86_64\n' ;;
  sysctl) exit 1 ;;
  stat) printf '0:1\n' ;;
  sw_vers) printf '%s\n' "${TEST_MACOS_VERSION:-14.5}" ;;
  awk)
    if [[ "${FAIL_ENV_SPLIT:-}" == "1" && "$1" != '-F.' ]]; then exit 1; fi
    exec /usr/bin/awk "$@"
    ;;
  file) printf 'Mach-O 64-bit executable x86_64\n' ;;
  xattr) printf 'xattr %s\n' "$*" >> "$TRACE_FILE" ;;
  micromamba)
    printf 'micromamba %s\n' "$*" >> "$TRACE_FILE"
    if [[ "$1" == 'create' ]]; then
      [[ "${PYTHONNOUSERSITE:-}" == '1' ]]
      mkdir -p "$TEST_PREFIX/env/bin"
      printf '#!/usr/bin/env bash\nprintf "x86_64\\n"\n' > "$TEST_PREFIX/env/bin/python"
      chmod +x "$TEST_PREFIX/env/bin/python"
      touch "$TEST_PREFIX/env/QtWebEngineProcess"
    fi
    ;;
esac
EOF
chmod +x "$TEST_DIR/bin/mock"
for tool in uname sysctl stat sw_vers awk osascript file xattr; do
  ln -s mock "$TEST_DIR/bin/$tool"
done
cp "$TEST_DIR/bin/mock" "$resources/../Helpers/micromamba-osx-64"

bootstrap="$resources/scripts/bootstrap_easyrob_macos.sh"
if HOME="$TEST_HOME" TEST_MACOS_VERSION=11.7 bash "$bootstrap"; then
  echo 'Setup accepted macOS 11 despite the Qt runtime requiring macOS 12.' >&2
  exit 1
fi
grep -Fq 'requires macOS 12 or newer' "$TEST_PREFIX/logs/install-error.log"
[[ -f "$TEST_PREFIX/env/previous-runtime" ]]

if HOME="$TEST_HOME" FAIL_ENV_SPLIT=1 bash "$bootstrap"; then
  echo 'Setup succeeded despite a failed environment split.' >&2
  exit 1
fi
[[ -f "$TEST_PREFIX/env/previous-runtime" ]]
if grep -q 'micromamba create ' "$TRACE_FILE"; then
  echo 'Setup tried to create an environment after a failed split.' >&2
  exit 1
fi

: > "$TRACE_FILE"
HOME="$TEST_HOME" bash "$bootstrap"
[[ -f "$TEST_PREFIX/micromamba/root/pkgs/cached-package" ]]
[[ ! -e "$TEST_PREFIX/env/previous-runtime" ]]
[[ "$(cat "$TEST_PREFIX/cache/installed-version.txt")" == "$version" ]]
[[ "$(grep -c "xattr .* $TEST_PREFIX/env$" "$TRACE_FILE")" == '1' ]]
grep -Fxq '  - python.app' "$TEST_PREFIX/cache/env-conda.yaml"
grep -Fxq "robert==$version" "$TEST_PREFIX/cache/pip-requirements.txt"
if grep -q '^micromamba install ' "$TRACE_FILE"; then
  echo 'Setup solved the Conda environment a second time for python.app.' >&2
  exit 1
fi
echo 'macOS bootstrap installation tests passed.'
