#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir -p "$TEST_DIR/bin" "$TEST_DIR/packaging/"{macos,shared}
cp -R "$REPO_ROOT/packaging/macos/"{app,assets,scripts,build.sh} "$TEST_DIR/packaging/macos/"
cp "$REPO_ROOT/packaging/shared/"*.py "$REPO_ROOT/packaging/shared/"*.yaml \
  "$REPO_ROOT/packaging/shared/requirements-robert.txt" \
  "$REPO_ROOT/packaging/shared/launch_lock.sh" "$TEST_DIR/packaging/shared/"

export TRACE_FILE="$TEST_DIR/commands.log"
export PATH="$TEST_DIR/bin:$PATH"
cat > "$TEST_DIR/bin/mock" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
tool="${0##*/}"
printf '%s %s\n' "$tool" "$*" >> "$TRACE_FILE"
case "$tool" in
  rsync|ditto) mkdir -p "${@: -1}"; cp -R "${@: -2:1}/." "${@: -1}" ;;
  hdiutil) if [[ "$1" == "create" ]]; then printf 'new image\n' > "${@: -1}"; fi ;;
  xcrun)
    case "$1" in
      clang) printf 'native launcher\n' > "${@: -1}" ;;
      notarytool)
        if [[ "${NOTARY_REJECTS:-}" == "1" ]]; then
          printf '{"id":"test-submission","status":"Invalid"}\n'
        else
          printf '{"id":"test-submission","status":"Accepted"}\n'
        fi
        ;;
    esac
    ;;
esac
EOF
chmod +x "$TEST_DIR/bin/mock"
for tool in codesign ditto hdiutil plutil rsync xcrun xattr; do
  ln -s mock "$TEST_DIR/bin/$tool"
done

build="$TEST_DIR/packaging/macos/build.sh"
identity="Developer ID Application: Fixture (TESTID0001)"
version="$(python3 "$TEST_DIR/packaging/shared/release_version.py")"
artifact="$TEST_DIR/dist/macos/checkml-$version.dmg"
release_dir="$TEST_DIR/dist/macos/release"
release_artifact="$release_dir/checkml-$version.dmg"

bash "$build" checkml
grep -Fxq "      - robert==$version" "$TEST_DIR/packaging/macos/.build/CheckML.app/Contents/Resources/shared/env.yaml"
if grep -q notarytool "$TRACE_FILE"; then
  echo 'A local build contacted the notary service.' >&2
  exit 1
fi
mkdir -p "$release_dir"
printf 'previous release image\n' > "$release_artifact"

: > "$TRACE_FILE"
if NOTARY_REJECTS=1 bash "$build" checkml --signing-identity "$identity" --notary-profile fixture; then
  echo 'A rejected submission finished successfully.' >&2
  exit 1
fi
grep -q 'notarytool submit' "$TRACE_FILE"
if grep -q 'stapler staple' "$TRACE_FILE"; then
  echo 'A rejected submission was stapled.' >&2
  exit 1
fi
[[ "$(cat "$release_artifact")" == 'previous release image' ]]

: > "$TRACE_FILE"
bash "$build" checkml --signing-identity "$identity" --notary-profile fixture
[[ "$(cat "$release_artifact")" == 'new image' ]]
grep -q 'codesign .*--options runtime .*micromamba-osx-arm64' "$TRACE_FILE"
grep -q 'codesign .*--options runtime .*CheckML.app$' "$TRACE_FILE"
grep -q 'codesign .*com.thealegregroup.checkml.dmg .*\.dmg$' "$TRACE_FILE"
grep -q 'notarytool submit .*--keychain-profile fixture' "$TRACE_FILE"
grep -q 'stapler staple' "$TRACE_FILE"
grep -q 'stapler validate' "$TRACE_FILE"
grep -q 'hdiutil verify' "$TRACE_FILE"

printf 'verified release image\n' > "$release_artifact"
bash "$build" checkml
[[ "$(cat "$artifact")" == 'new image' ]]
[[ "$(cat "$release_artifact")" == 'verified release image' ]]
echo 'macOS distribution tests passed.'
