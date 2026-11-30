#!/usr/bin/env bash
set -euo pipefail
umask 022

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
DIST_DIR="$REPO_ROOT/dist/linux"
MICROMAMBA_ASSET="$SCRIPT_DIR/assets/micromamba-linux-64"
ROBERT_ASSETS_DIR="$REPO_ROOT/packaging/shared/assets"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1" >&2
    exit 1
  fi
}

require_command dpkg-deb
require_command install
require_command python3
require_command sed

VARIANT="all"
TEST_WHEEL=0
for argument in "$@"; do
  case "$argument" in
    all|easyrob|checkml) VARIANT="$argument" ;;
    --test-wheel) TEST_WHEEL=1 ;;
    *) echo "Usage: $0 [all|easyrob|checkml] [--test-wheel]" >&2; exit 2 ;;
  esac
done
if [[ "$VARIANT" != "all" && "$VARIANT" != "easyrob" && "$VARIANT" != "checkml" ]]; then
  echo "Usage: $0 [all|easyrob|checkml] [--test-wheel]" >&2
  exit 2
fi

if [[ ! -f "$MICROMAMBA_ASSET" ]]; then
  echo "Micromamba asset not found: $MICROMAMBA_ASSET" >&2
  exit 1
fi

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

build_variant() {
local PACKAGE_NAME="$1"
local APP_NAME ENV_SOURCE ICON_SOURCE SOURCE_DIR STAGE_DIR DEBIAN_DIR OUTPUT_FILE
local -a compression_options=()
if (( TEST_WHEEL )); then
  compression_options=(-Zxz -z3)
fi
SOURCE_DIR="$SCRIPT_DIR"
if [[ "$PACKAGE_NAME" == "checkml" ]]; then
  APP_NAME="CheckML"
  ENV_SOURCE="$REPO_ROOT/packaging/shared/env_checkml.yaml"
  ICON_SOURCE="$REPO_ROOT/packaging/windows/assets/CheckML_icon.ico"
  SOURCE_DIR="$SCRIPT_DIR/.build/checkml-sources"
  python3 "$REPO_ROOT/packaging/shared/render_variant.py" linux "$SOURCE_DIR"
else
  APP_NAME="EasyRob"
  ENV_SOURCE="$REPO_ROOT/packaging/shared/env_robert.yaml"
  ICON_SOURCE="$REPO_ROOT/packaging/windows/assets/Robert_icon.ico"
fi
for required_file in "$ENV_SOURCE" "$ICON_SOURCE"; do
  if [[ ! -f "$required_file" ]]; then
    echo "Required packaging input is missing: $required_file" >&2
    exit 1
  fi
done
STAGE_DIR="$SCRIPT_DIR/.build/$PACKAGE_NAME-deb-root"
DEBIAN_DIR="$STAGE_DIR/DEBIAN"
rm -rf "$STAGE_DIR"
mkdir -p \
  "$DEBIAN_DIR" \
  "$STAGE_DIR/usr/bin" \
  "$STAGE_DIR/usr/lib/$PACKAGE_NAME/bootstrap" \
  "$STAGE_DIR/usr/lib/$PACKAGE_NAME/scripts" \
  "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared" \
  "$STAGE_DIR/usr/share/applications" \
  "$STAGE_DIR/usr/share/pixmaps" \
  "$DIST_DIR"

cat > "$DEBIAN_DIR/control" <<EOF
Package: $PACKAGE_NAME
Version: $VERSION
Section: science
Priority: optional
Architecture: amd64
Maintainer: The Alegre Group
Depends: bash, tar, curl | wget
Recommends: desktop-file-utils
Description: $APP_NAME full Debian installer
 This package installs the $APP_NAME launcher, menu entry, and runtime bootstrap.
 The Conda-based environment is created on first launch in the user's profile.
EOF

install -m 0755 "$SOURCE_DIR/scripts/${PACKAGE_NAME}_bootstrap.sh" "$STAGE_DIR/usr/bin/$PACKAGE_NAME"
install -m 0755 "$MICROMAMBA_ASSET" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/bootstrap/micromamba"
for script_name in install launch uninstall; do
  install -m 0755 "$SOURCE_DIR/scripts/${script_name}_${PACKAGE_NAME}.sh" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/scripts/${script_name}_${PACKAGE_NAME}.sh"
done
install -m 0755 "$SOURCE_DIR/scripts/uninstall_${PACKAGE_NAME}_full.sh" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/scripts/uninstall_${PACKAGE_NAME}_full.sh"
install -m 0644 "$REPO_ROOT/packaging/shared/launch_lock.sh" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/launch_lock.sh"
install -m 0644 "$REPO_ROOT/packaging/shared/validate_runtime.py" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/validate_runtime.py"
python3 "$REPO_ROOT/packaging/shared/prepare_environment.py" \
  "$ENV_SOURCE" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/env.yaml" "${ENVIRONMENT_ARGS[@]}"
mkdir -p "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/assets"
if (( TEST_WHEEL )); then
  install -m 0644 "${robert_wheels[0]}" "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/assets/"
fi
printf '%s\n' "$VERSION" > "$STAGE_DIR/usr/lib/$PACKAGE_NAME/shared/version.txt"
install -m 0644 "$ICON_SOURCE" "$STAGE_DIR/usr/share/pixmaps/$PACKAGE_NAME.ico"

cat > "$STAGE_DIR/usr/share/applications/$PACKAGE_NAME.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$APP_NAME
Comment=Launch $APP_NAME
Exec=/usr/bin/$PACKAGE_NAME
TryExec=/usr/bin/$PACKAGE_NAME
Terminal=false
Icon=/usr/share/pixmaps/$PACKAGE_NAME.ico
Categories=Science;
Keywords=$APP_NAME;ROBERT;chemistry;science;
StartupNotify=true
StartupWMClass=$APP_NAME
NoDisplay=false
EOF

cat > "$DEBIAN_DIR/postinst" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
umask 022

state_dir="/var/lib/__PACKAGE_NAME__"
mkdir -p "$state_dir"
generation_file="$(mktemp "$state_dir/.install-generation.XXXXXXXX")"
trap 'rm -f -- "$generation_file"' EXIT
printf '%s-%s\n' "$(date +%s%N)" "$$" > "$generation_file"
chmod 0644 "$generation_file"
mv -f -- "$generation_file" "$state_dir/install-generation.txt"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
EOF

cat > "$DEBIAN_DIR/postrm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "purge" ]]; then
  rm -f /var/lib/__PACKAGE_NAME__/install-generation.txt
  rmdir /var/lib/__PACKAGE_NAME__ 2>/dev/null || true
fi

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
EOF

sed -i "s/__PACKAGE_NAME__/$PACKAGE_NAME/g" "$DEBIAN_DIR/postinst" "$DEBIAN_DIR/postrm"

chmod 0755 "$DEBIAN_DIR/postinst" "$DEBIAN_DIR/postrm"

OUTPUT_FILE="$DIST_DIR/${PACKAGE_NAME}-${VERSION}.deb"
dpkg-deb --root-owner-group "${compression_options[@]}" --build "$STAGE_DIR" "$OUTPUT_FILE"

echo "Debian package created:"
echo "  $OUTPUT_FILE"
}

if [[ "$VARIANT" == "all" || "$VARIANT" == "easyrob" ]]; then
  build_variant easyrob
fi
if [[ "$VARIANT" == "all" || "$VARIANT" == "checkml" ]]; then
  build_variant checkml
fi
