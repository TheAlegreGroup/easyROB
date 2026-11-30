#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
TEST_DIR="$(mktemp -d -p "$PWD")"
case "$TEST_DIR" in
  "$PWD"/*) ;;
  *) echo "Unexpected test directory: $TEST_DIR" >&2; exit 1 ;;
esac
trap 'rm -rf "$TEST_DIR"' EXIT

cat >"$TEST_DIR/micromamba" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" != "create" ]]; then
  exit 1
fi
[[ "${PYTHONNOUSERSITE:-}" == '1' ]]
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "-p" ]]; then
    prefix="$2"
    break
  fi
  shift
done
mkdir -p "$prefix/bin"
printf '%s\n' "$prefix" >"$EASYROB_TEST_CANDIDATE"
if [[ "${EASYROB_TEST_CHANGE_GENERATION:-0}" == "1" ]]; then
  printf 'replacement-generation\n' >"$EASYROB_INSTALL_GENERATION_FILE"
fi
cat >"$prefix/bin/python" <<'PYTHON'
#!/usr/bin/env bash
case "$*" in
  *'validate_runtime.py 2.2.0 robert.gui_easyrob.easyrob_launcher'*)
    if [[ "${EASYROB_TEST_VERSION_MATCH:-0}" == "1" ]]; then
      exit 0
    fi
    echo "Version mismatch: expected ROBERT 2.2.0, found 2.2.1." >&2
    exit 17
    ;;
  *) exit 99 ;;
esac
PYTHON
chmod +x "$prefix/bin/python"
EOF
chmod +x "$TEST_DIR/micromamba"

export EASYROB_INSTALL_ROOT="$TEST_DIR/runtime"
mkdir -p "$TEST_DIR/shared" "$TEST_DIR/runtime/cache"
mkdir -p "$TEST_DIR/runtime/envs/easyrob/bin"
printf 'old python\n' >"$TEST_DIR/runtime/envs/easyrob/bin/python"
printf '%s\n' '2.2.0' >"$TEST_DIR/shared/version.txt"
printf '%s\n' '2.1.2' >"$TEST_DIR/runtime/cache/installed-version.txt"
printf '%s\n' 'prior-generation' >"$TEST_DIR/runtime/cache/installed-generation.txt"
python3 "$REPO_ROOT/packaging/shared/prepare_environment.py" \
  "$REPO_ROOT/packaging/shared/env_robert.yaml" "$TEST_DIR/shared/env.yaml" --version 2.2.0
cp "$REPO_ROOT/packaging/shared/validate_runtime.py" "$TEST_DIR/shared/"
export EASYROB_SHARED_ROOT="$TEST_DIR/shared"
export EASYROB_ICON_SOURCE="$REPO_ROOT/packaging/windows/assets/Robert_icon.ico"
export EASYROB_BUNDLED_MICROMAMBA="$TEST_DIR/micromamba"
export EASYROB_SKIP_APPLICATION_DESKTOP=1
export EASYROB_SKIP_DESKTOP_SHORTCUT=1
export EASYROB_TEST_CANDIDATE="$TEST_DIR/candidate"
export EASYROB_INSTALL_GENERATION_FILE="$TEST_DIR/shared/install-generation.txt"
printf 'current-generation\n' >"$EASYROB_INSTALL_GENERATION_FILE"

if bash "$REPO_ROOT/packaging/linux/scripts/install_easyrob.sh" >"$TEST_DIR/stdout" 2>"$TEST_DIR/stderr"; then
  echo "Installation succeeded with a different ROBERT version." >&2
  exit 1
fi

if ! grep -Fq 'Version mismatch: expected ROBERT 2.2.0, found 2.2.1.' "$TEST_DIR/stderr"; then
  cat "$TEST_DIR/stderr" >&2
  echo "Setup did not report the version mismatch." >&2
  exit 1
fi

if [[ "$(cat "$TEST_DIR/runtime/cache/installed-version.txt")" != '2.1.2' ||
      "$(cat "$TEST_DIR/runtime/envs/easyrob/bin/python")" != 'old python' ||
      -e "$(cat "$EASYROB_TEST_CANDIDATE")" || -L "$TEST_DIR/runtime/envs/current" ]]; then
  echo "A failed validation affected the previous environment or left a partial candidate." >&2
  exit 1
fi

EASYROB_TEST_VERSION_MATCH=1 bash "$REPO_ROOT/packaging/linux/scripts/install_easyrob.sh"
active="$(readlink -f "$TEST_DIR/runtime/envs/current")"
if [[ "$active" != "$(cat "$EASYROB_TEST_CANDIDATE")" ||
      "$(cat "$active/.installed-version")" != '2.2.0' ||
      "$(cat "$active/.installed-generation")" != 'current-generation' ||
      "$(cat "$TEST_DIR/runtime/envs/easyrob/bin/python")" != 'old python' ]]; then
  echo "Setup did not publish the validated runtime at its original prefix." >&2
  exit 1
fi

if EASYROB_TEST_CHANGE_GENERATION=1 EASYROB_TEST_VERSION_MATCH=1 \
  bash "$REPO_ROOT/packaging/linux/scripts/install_easyrob.sh" >"$TEST_DIR/stdout" 2>"$TEST_DIR/stderr"; then
  echo "Setup activated a runtime after its system package changed." >&2
  exit 1
fi
if [[ "$(readlink -f "$TEST_DIR/runtime/envs/current")" != "$active" ||
      -e "$(cat "$EASYROB_TEST_CANDIDATE")" ]]; then
  echo "A concurrent package update affected the active runtime or left a partial candidate." >&2
  exit 1
fi
grep -Fq 'installer changed during setup' "$TEST_DIR/stderr"

echo "Linux runtime validation test passed."
