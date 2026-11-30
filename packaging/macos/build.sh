#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BUILD_ROOT="$SCRIPT_DIR/.build"
DIST_DIR="$REPO_ROOT/dist/macos"
ASSETS_DIR="$SCRIPT_DIR/assets"
ROBERT_ASSETS_DIR="$REPO_ROOT/packaging/shared/assets"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1" >&2
    exit 1
  fi
}

usage() {
  echo "Usage: $0 [all|easyrob|checkml] [--test-wheel] [--signing-identity IDENTITY --notary-profile PROFILE]" >&2
  exit 2
}

VARIANT="all"
TEST_WHEEL=0
SIGNING_IDENTITY=""
NOTARY_PROFILE=""
while (( $# > 0 )); do
  case "$1" in
    all|easyrob|checkml) VARIANT="$1" ;;
    --test-wheel) TEST_WHEEL=1 ;;
    --signing-identity)
      [[ -n "${2:-}" && "$2" != --* ]] || usage
      SIGNING_IDENTITY="$2"
      shift
      ;;
    --notary-profile)
      [[ -n "${2:-}" && "$2" != --* ]] || usage
      NOTARY_PROFILE="$2"
      shift
      ;;
    *) usage ;;
  esac
  shift
done

if [[ -n "$SIGNING_IDENTITY" || -n "$NOTARY_PROFILE" ]]; then
  if [[ "$SIGNING_IDENTITY" != 'Developer ID Application: '?* || -z "$NOTARY_PROFILE" ]]; then
    echo 'Provide a Developer ID Application identity and a notarytool keychain profile together.' >&2
    usage
  fi
  require_command xcrun
  for tool in clang lipo notarytool stapler; do
    xcrun --find "$tool" >/dev/null
  done
  DIST_DIR="$DIST_DIR/release"
fi

for tool in codesign ditto file hdiutil plutil python3 rsync sed; do
  require_command "$tool"
done

source "$SCRIPT_DIR/scripts/architecture_utils.sh"
for platform in osx-64 osx-arm64; do
  asset="$ASSETS_DIR/micromamba-$platform"
  if [[ ! -s "$asset" ]]; then
    echo "Missing required macOS bootstrap asset: $asset" >&2
    exit 1
  fi
  description="$(LC_ALL=C file -b "$asset")"
  if [[ "$description" != Mach-O* ]] || ! binary_description_supports_platform "$description" "$platform"; then
    echo "Incorrect architecture for $asset: $description" >&2
    exit 1
  fi
done

if (( TEST_WHEEL )); then
  shopt -s nullglob
  robert_wheels=("$ROBERT_ASSETS_DIR"/robert-*.whl)
  shopt -u nullglob
  if (( ${#robert_wheels[@]} != 1 )); then
    echo "Expected one bundled ROBERT wheel in $ROBERT_ASSETS_DIR, found ${#robert_wheels[@]}" >&2
    exit 1
  fi
  VERSION="$(python3 "$REPO_ROOT/packaging/shared/release_version.py" --wheel "${robert_wheels[0]}")"
  ENVIRONMENT_ARGS=(--test-wheel)
else
  VERSION="$(python3 "$REPO_ROOT/packaging/shared/release_version.py")"
  ENVIRONMENT_ARGS=(--version "$VERSION")
fi

notarize_disk_image() {
  local disk_image="$1" response
  if ! response="$(xcrun notarytool submit "$disk_image" --keychain-profile "$NOTARY_PROFILE" \
    --wait --output-format json)"; then
    printf '%s\n' "$response" >&2
    return 1
  fi
  python3 -c '
import json
import sys

submission = json.load(sys.stdin)
submission_id = submission.get("id", "unknown")
status = submission.get("status", "unknown")
if status != "Accepted":
    sys.exit(f"Apple notarization status: {status}. Submission ID: {submission_id}")
print(f"Apple accepted notarization submission {submission_id}.")
' <<< "$response" || return 1
  xcrun stapler staple "$disk_image" || return 1
  xcrun stapler validate "$disk_image"
}

build_variant() (
  local APP_NAME="$1"
  local PACKAGE_NAME SOURCE_DIR APP_TEMPLATE APP_BUILD_DIR DMG_STAGE_DIR ICON_SOURCE ENV_SOURCE VERSION_PLACEHOLDER
  local DMG_OUTPUT DMG_TEMP_DIR STAGED_DMG asset_name
  PACKAGE_NAME="$(printf '%s' "$APP_NAME" | tr '[:upper:]' '[:lower:]')"
  SOURCE_DIR="$SCRIPT_DIR"
  if [[ "$APP_NAME" == "CheckML" ]]; then
    SOURCE_DIR="$BUILD_ROOT/checkml-sources"
    python3 "$REPO_ROOT/packaging/shared/render_variant.py" macos "$SOURCE_DIR"
    ICON_SOURCE="$ASSETS_DIR/checkml.icns"
    ENV_SOURCE="$REPO_ROOT/packaging/shared/env_checkml.yaml"
  else
    ICON_SOURCE="$ASSETS_DIR/easyrob.icns"
    ENV_SOURCE="$REPO_ROOT/packaging/shared/env_robert.yaml"
  fi
  for required_file in "$ICON_SOURCE" "$ENV_SOURCE"; do
    if [[ ! -s "$required_file" ]]; then
      echo "Required packaging input is missing: $required_file" >&2
      exit 1
    fi
  done
  APP_TEMPLATE="$SOURCE_DIR/app/$APP_NAME.app"
  APP_BUILD_DIR="$BUILD_ROOT/$APP_NAME.app"
  DMG_STAGE_DIR="$BUILD_ROOT/$PACKAGE_NAME-dmg-root"
  VERSION_PLACEHOLDER="__$(printf '%s' "$APP_NAME" | tr '[:lower:]' '[:upper:]')_VERSION__"
  rm -rf "$APP_BUILD_DIR" "$DMG_STAGE_DIR"
  mkdir -p "$BUILD_ROOT" "$DIST_DIR"
  rsync -a "$APP_TEMPLATE/" "$APP_BUILD_DIR/"

  mkdir -p \
    "$APP_BUILD_DIR/Contents/Helpers" \
    "$APP_BUILD_DIR/Contents/MacOS" \
    "$APP_BUILD_DIR/Contents/Resources/shared" \
    "$APP_BUILD_DIR/Contents/Resources/scripts"

  if [[ -n "$SIGNING_IDENTITY" ]]; then
  xcrun clang -arch x86_64 -arch arm64 -mmacosx-version-min=12.0 \
      "-DAPP_PACKAGE=\"$PACKAGE_NAME\"" "$SCRIPT_DIR/scripts/launch_macos.c" \
      -o "$APP_BUILD_DIR/Contents/MacOS/$APP_NAME"
    xcrun lipo -verify_arch x86_64 arm64 "$APP_BUILD_DIR/Contents/MacOS/$APP_NAME"
  else
    install -m 0755 "$SOURCE_DIR/scripts/launch_${PACKAGE_NAME}_macos.sh" "$APP_BUILD_DIR/Contents/MacOS/$APP_NAME"
  fi
  install -m 0755 "$SOURCE_DIR/scripts/bootstrap_${PACKAGE_NAME}_macos.sh" "$APP_BUILD_DIR/Contents/Resources/scripts/bootstrap_${PACKAGE_NAME}_macos.sh"
  install -m 0755 "$SCRIPT_DIR/scripts/architecture_utils.sh" "$APP_BUILD_DIR/Contents/Resources/scripts/architecture_utils.sh"
  install -m 0644 "$REPO_ROOT/packaging/shared/launch_lock.sh" "$APP_BUILD_DIR/Contents/Resources/shared/launch_lock.sh"
  install -m 0644 "$REPO_ROOT/packaging/shared/validate_runtime.py" "$APP_BUILD_DIR/Contents/Resources/shared/validate_runtime.py"
  python3 "$REPO_ROOT/packaging/shared/prepare_environment.py" \
    "$ENV_SOURCE" "$APP_BUILD_DIR/Contents/Resources/shared/env.yaml" "${ENVIRONMENT_ARGS[@]}"
  mkdir -p "$APP_BUILD_DIR/Contents/Resources/shared/assets"
  if (( TEST_WHEEL )); then
    python3 "$SCRIPT_DIR/scripts/patch_robert_wheel.py" \
      "${robert_wheels[0]}" \
      "$APP_BUILD_DIR/Contents/Resources/shared/assets/$(basename "${robert_wheels[0]}")"
  fi
  printf '%s\n' "$VERSION" > "$APP_BUILD_DIR/Contents/Resources/shared/version.txt"

  install -m 0644 "$ICON_SOURCE" "$APP_BUILD_DIR/Contents/Resources/$PACKAGE_NAME.icns"

  for asset_name in micromamba-osx-64 micromamba-osx-arm64; do
    install -m 0755 "$ASSETS_DIR/$asset_name" "$APP_BUILD_DIR/Contents/Helpers/$asset_name"
  done

  sed -i.bak "s/$VERSION_PLACEHOLDER/$VERSION/g" "$APP_BUILD_DIR/Contents/Info.plist"
  rm -f "$APP_BUILD_DIR/Contents/Info.plist.bak"
  plutil -lint "$APP_BUILD_DIR/Contents/Info.plist"

  if command -v xattr >/dev/null 2>&1; then
    xattr -cr "$APP_BUILD_DIR" >/dev/null 2>&1 || true
  fi

  if [[ -n "$SIGNING_IDENTITY" ]]; then
    for asset_name in micromamba-osx-64 micromamba-osx-arm64; do
      codesign --force --timestamp --options runtime --sign "$SIGNING_IDENTITY" \
        --identifier "com.thealegregroup.$PACKAGE_NAME.$asset_name" \
        "$APP_BUILD_DIR/Contents/Helpers/$asset_name"
    done
    codesign --force --timestamp --options runtime --sign "$SIGNING_IDENTITY" "$APP_BUILD_DIR"
  else
    codesign --force --deep --sign - "$APP_BUILD_DIR"
  fi

  mkdir -p "$DMG_STAGE_DIR"
  ditto "$APP_BUILD_DIR" "$DMG_STAGE_DIR/$APP_NAME.app"
  codesign --verify --deep --strict "$DMG_STAGE_DIR/$APP_NAME.app"
  ln -s /Applications "$DMG_STAGE_DIR/Applications"

  DMG_OUTPUT="$DIST_DIR/$PACKAGE_NAME-$VERSION.dmg"
  DMG_TEMP_DIR="$(mktemp -d "$DIST_DIR/.$PACKAGE_NAME.XXXXXXXX")"
  STAGED_DMG="$DMG_TEMP_DIR/$PACKAGE_NAME-$VERSION.dmg"
  trap 'rm -f "$STAGED_DMG"; rmdir "$DMG_TEMP_DIR"' EXIT
  hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGE_DIR" \
    -format UDZO \
    "$STAGED_DMG"
  if [[ -n "$SIGNING_IDENTITY" ]]; then
    codesign --timestamp --identifier "com.thealegregroup.$PACKAGE_NAME.dmg" --sign "$SIGNING_IDENTITY" "$STAGED_DMG"
    notarize_disk_image "$STAGED_DMG"
    codesign --verify --strict "$STAGED_DMG"
  fi
  hdiutil verify "$STAGED_DMG"
  mv -f "$STAGED_DMG" "$DMG_OUTPUT"

  echo "macOS distributable created:"
  echo "  $DMG_OUTPUT"
  echo
  echo "First launch creates the private $APP_NAME runtime and workspace."
  echo "Open $APP_NAME again after setup to launch its GUI."
)

case "$VARIANT" in
  all) build_variant EasyRob; build_variant CheckML ;;
  easyrob) build_variant EasyRob ;;
  checkml) build_variant CheckML ;;
  *) usage ;;
esac
