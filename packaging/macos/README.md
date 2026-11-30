# EasyRob and CheckML macOS Packaging

This folder contains the macOS bootstrap-app packaging for EasyRob and CheckML.

## Current outputs

```text
dist/macos/easyrob-<VERSION>.dmg
dist/macos/checkml-<VERSION>.dmg
```

Each `.dmg` contains its corresponding `.app` bundle for the user to drag into `Applications`.
Developer ID-signed and notarized installers use the same filenames under `dist/macos/release/`.

## Build

Run on a real Mac:

```bash
chmod +x packaging/macos/build.sh
./packaging/macos/build.sh
```

For a local wheel test build, run
`./packaging/macos/build.sh all --test-wheel`. Both DMG versions follow the
shared ROBERT pin. Test builds verify that the wheel metadata matches that pin.

Requirements:

- macOS 12 Monterey or newer
- `rsync`
- `ditto`
- `hdiutil`
- `codesign`
- `plutil`
- `python3`
- `grep`
- `sed`

## Opening the app on another Mac

The default build signs both app bundles with an ad hoc signature (`codesign --sign -`).
This allows local signature verification, but it does not identify the developer
to Gatekeeper. The DMG is not notarized. As a result, `codesign --verify` can
succeed while `spctl --assess` rejects the app, and macOS may block its first
launch after download.

To open a build from a trusted source without Developer ID signing:

1. Open the DMG and copy its app bundle to `/Applications`.
2. Try to open the app once.
3. If macOS blocks it, open **System Settings > Privacy & Security**, click
   **Open Anyway** for that app, and confirm **Open**.

macOS remembers that approval for the app. For distribution through the normal
Gatekeeper flow, follow the [macOS signing instructions](../../docs/packaging-macos.md#signing).
See Apple's guidance on
[opening an unidentified app](https://support.apple.com/en-gb/102445) and
[Developer ID distribution](https://developer.apple.com/developer-id/).

## ROBERT compatibility patches

In test mode, the macOS build adjusts the bundled ROBERT wheel before adding it to the app:

- ROBERT uses Numba 0.62.1 on all platforms; this also satisfies SHAP 0.52.0 on Intel macOS.
- The global Qt application event filter is disabled on macOS to avoid a native PySide6 crash.

These adjustments are made by `scripts/patch_robert_wheel.py` for older bundled
wheels. The published ROBERT 2.2.0 wheel already includes both fixes. Normal
builds install the PyPI release pinned in `requirements-robert.txt`.

## Dependency source

macOS packaging should use:

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
```

## Current status

The macOS package now follows the same lightweight model as Windows and Linux:

- `EasyRob.app` and `CheckML.app` are bootstrap launchers
- each app remains immutable after it is copied to `Applications`
- first launch copies the bundled Micromamba binary and creates the environment
- first launch finishes installation and exits without opening the GUI automatically
- the runtimes are stored separately under `~/Library/ApplicationSupport/EasyRob` and `~/Library/ApplicationSupport/CheckML`
- each workflow uses the private `workspace` under its application support directory
- first launch creates its own `uninstall_<app>.command` and `uninstall_<app>.sh` in that directory
- each uninstaller verifies whether its app bundle was removed and reports if manual removal from `/Applications` is needed
- the uninstaller also verifies its target paths before any recursive delete
- Apple Silicon detection remains native even when the launcher is running under Rosetta
- an existing runtime is rebuilt automatically when its Python architecture does not match the Mac
- setup validates that both Python and `QtWebEngineProcess` support the selected macOS platform
- later launches reuse that installed runtime
- replacing an installed `.app` rebuilds its private runtime on the next launch, including when the version is unchanged; its workspace is preserved

Compatibility target:

- macOS 12 Monterey or newer
- Intel Macs using `osx-64`
- Apple Silicon Macs using `osx-arm64`

Required assets:

- `assets/micromamba-osx-64`
- `assets/micromamba-osx-arm64`
- `assets/easyrob.icns`
- `assets/checkml.icns`
- one `packaging/shared/assets/robert-*.whl` for `--test-wheel` only

For the full workflow, see:

- [macOS packaging](../../docs/packaging-macos.md)

## Architecture tests

Run from the repository root on macOS or another system with Bash:

```bash
bash packaging/macos/tests/test_bootstrap_architecture.sh
```
