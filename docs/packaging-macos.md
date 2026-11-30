# EasyRob and CheckML macOS Packaging

This document describes the macOS bootstrap-app packaging for EasyRob and CheckML.

## Output

```text
dist/macos/easyrob-<VERSION>.dmg
dist/macos/checkml-<VERSION>.dmg
```

## Packaging goals

- `EasyRob.app` and `CheckML.app` remain immutable after the user copies them into `Applications`
- no runtime state is stored inside the `.app` bundle
- no `sudo` is required
- no direct dependency on Desktop, Downloads, or Documents
- each app keeps persistent state under its own `~/Library/ApplicationSupport/<AppName>` directory

## Compatibility target

- macOS 12 Monterey or newer
- Intel Macs through the `osx-64` Micromamba bootstrap asset
- Apple Silicon Macs through the `osx-arm64` Micromamba bootstrap asset

## Source of truth

Shared dependencies are still defined in:

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
packaging/shared/release_version.py
```

Update `requirements-robert.txt` after publishing ROBERT to PyPI. Both DMG
filenames and the environment pin follow that version.

## Relevant files

- `packaging/macos/build.sh`
- `packaging/macos/README.md`
- `packaging/macos/assets/`
- `packaging/macos/app/EasyRob.app/Contents/Info.plist`
- `packaging/macos/scripts/architecture_utils.sh`
- `packaging/macos/scripts/bootstrap_easyrob_macos.sh`
- `packaging/macos/scripts/launch_easyrob_macos.sh`
- `packaging/macos/tests/test_bootstrap_architecture.sh`

## Build command

Run on macOS:

```bash
chmod +x packaging/macos/build.sh
./packaging/macos/build.sh
```

Use `./packaging/macos/build.sh all --test-wheel` to test a local ROBERT wheel.
See the [local wheel instructions](../packaging/shared/README.md#local-wheel-testing)
to obtain a wheel matching the shared ROBERT pin. Setup installs the wheel
after creating the rest of the environment.

## Build requirements

- a real Mac
- macOS 12 Monterey or newer
- `rsync`
- `ditto`
- `hdiutil`
- `codesign`
- `plutil`
- `python3`
- `sed`

## Required assets

The macOS build requires:

- `packaging/macos/assets/micromamba-osx-64`
- `packaging/macos/assets/micromamba-osx-arm64`
- `packaging/macos/assets/easyrob.icns`
- `packaging/macos/assets/checkml.icns`
- one `packaging/shared/assets/robert-*.whl` for `--test-wheel` only

The build checks the required assets. The wheel is required only for test mode.

## What the build does

1. Reads the shared ROBERT requirement and validates the test wheel when used
2. Stages the selected app bundle (`EasyRob.app` or `CheckML.app`)
3. Generates the selected environment YAML and includes the ROBERT wheel in test mode
4. Copies the macOS bootstrap and installs the launcher
5. Bundles both Micromamba executables inside the app's `Contents/Helpers` directory
6. Clears extended attributes on the staged `.app`
7. Signs the `.app` for the selected build mode and verifies the staged bundle
8. Creates and verifies a disk image before moving it into the output directory

The CheckML bundle is rendered from the EasyRob source scripts, with its own
bundle ID, icon, launch command, and private runtime under
`~/Library/ApplicationSupport/CheckML`. It can coexist with EasyRob.

## User installation flow

1. Get `easyrob-<VERSION>.dmg` or `checkml-<VERSION>.dmg`
2. Open the disk image
3. Drag the corresponding `.app` bundle into `Applications`
4. Launch EasyRob or CheckML from Applications, Launchpad, or Spotlight
5. On first launch, the app creates its private runtime entirely inside the user profile and then exits
6. On the second launch, the app opens its GUI
7. Later launches reuse that installed runtime

To reinstall either application, drag its `.app` into Applications again and
choose **Replace** when prompted. The next launch detects the new app bundle
and rebuilds its private Python/Micromamba runtime, even if the version is the
same. Its `workspace/` files remain in place. Open the app once more after the
rebuild finishes to start the GUI.

## Runtime layout

Each app keeps its macOS state under a separate directory:

```text
~/Library/ApplicationSupport/EasyRob
~/Library/ApplicationSupport/CheckML
```

Current layout:

```text
ApplicationSupport/
└── EasyRob/
    ├── workspace/
    ├── micromamba/
    ├── env/
    ├── cache/
    └── logs/
```

Notes:

- `workspace/` is the only supported place for CSV files and project folders in the current macOS workflow
- `micromamba/` stores the copied Micromamba binary and its root prefix, including the package cache used for subsequent installs
- `env/` stores the private environment for the selected app
- `cache/` stores generated metadata such as version markers and split dependency files
- `logs/` stores installation and runtime logs
- each runtime contains `uninstall_<app>.command` and `uninstall_<app>.sh`

## First-launch behavior

On first launch, the bootstrapper:

1. Creates the full directory structure under `~/Library/ApplicationSupport/EasyRob`
2. Copies the correct bundled Micromamba binary from the app resources into `micromamba/bin/micromamba`
3. Runs `chmod +x` on the copied binary
4. Clears execution attributes on the copied Micromamba binary
5. Sets `MAMBA_ROOT_PREFIX` explicitly inside the private runtime tree
6. Creates the environment with absolute paths
7. Installs pip packages from the shared environment definition
8. Writes detailed logs to `logs/install.log` and `logs/install-error.log`
9. Writes a reusable uninstall script into `~/Library/ApplicationSupport/EasyRob`
10. Clears execution attributes on the completed environment once, then validates its Python and `QtWebEngineProcess` architectures against the selected macOS platform
11. Shows an installation-complete message and exits
12. Launches EasyRob from the private environment with the workspace as the working directory on the next open

Before reusing an existing runtime, the launcher checks its Python architecture. On Apple Silicon, this check also detects launchers running under Rosetta and rebuilds an Intel runtime as `osx-arm64` while preserving the user's workspace.

Reinstalls reuse Micromamba's package cache. If the existing runtime fails the
architecture check, setup clears the previous cache and creates a native runtime.

## Protected-folder policy

The current macOS packaging intentionally avoids depending on TCC-protected folders.

That means:

- EasyRob does not assume direct access to Desktop
- EasyRob does not assume direct access to Downloads
- EasyRob does not assume direct access to Documents
- users should manually move CSV files into `~/Library/ApplicationSupport/EasyRob/workspace`

## User removal

To remove EasyRob on macOS:

1. Delete `EasyRob.app` from `Applications`
2. Delete `~/Library/ApplicationSupport/EasyRob`

EasyRob also generates:

```text
~/Library/ApplicationSupport/EasyRob/uninstall_easyrob.command
~/Library/ApplicationSupport/EasyRob/uninstall_easyrob.sh
```

The `.command` file can be opened with double click. The shell version can be run with:

```bash
bash "$HOME/Library/ApplicationSupport/EasyRob/uninstall_easyrob.sh"
```

The uninstaller verifies whether both the private EasyRob directory and `EasyRob.app` were actually removed. If macOS blocks removal of the app bundle, it reports that explicitly and falls back to a manual delete of `/Applications/EasyRob.app`.
It also verifies the expected EasyRob paths before running any recursive delete, so it only removes the fixed EasyRob locations and aborts if those paths are unexpected.

CheckML follows the same flow with `CheckML.app` and
`~/Library/ApplicationSupport/CheckML`. Its generated uninstall command is
`~/Library/ApplicationSupport/CheckML/uninstall_checkml.command`, and its shell
script is `~/Library/ApplicationSupport/CheckML/uninstall_checkml.sh`. The two apps
keep separate workspaces, runtimes, logs, and uninstallers.

## Testing focus

Run the automated architecture, setup, and distribution workflow checks.

```bash
bash packaging/macos/tests/test_bootstrap_architecture.sh
bash packaging/macos/tests/test_bootstrap_install.sh
bash packaging/macos/tests/test_build_distribution.sh
```

The distribution test uses temporary artifacts and mock Apple tools.

The main macOS checks are now:

1. Build on a real Mac
2. Test first launch on Monterey 12 Intel, the minimum of the current Qt wheels
3. Test first launch on Apple Silicon
4. Verify the `.dmg` drag-to-Applications flow
5. Verify that replacing the app with the same or a different version recreates the private runtime cleanly and preserves the workspace
6. Verify that logs are written under `~/Library/ApplicationSupport/EasyRob/logs`
7. Verify that workflows run from the private workspace
8. Verify that an Intel runtime on Apple Silicon is rebuilt as `osx-arm64`
9. Verify that `QtWebEngineProcess` reports `arm64` or a universal binary on Apple Silicon

## Signing

The default build applies ad hoc signing for local testing. For a distribution
build, install the Developer ID Application certificate and its private key in
the build Mac's keychain. Select an Xcode installation with `notarytool` and
`stapler`, then store the notarization credentials in a keychain profile with
`xcrun notarytool store-credentials` before running the build.

Pass the signing identity and profile together.

```bash
./packaging/macos/build.sh all \
  --signing-identity 'Developer ID Application: Your Organization (TEAMID)' \
  --notary-profile 'easyrob-release'
```

The distribution build compiles a universal launcher, signs Micromamba and the
app bundle with Hardened Runtime, signs the DMG, and waits for Apple to accept
the submission. It staples the ticket and verifies the disk image before
replacing the installer in `dist/macos/release`. Local builds write to `dist/macos`.
The command prints the submission ID
for retrieving the notary log with `xcrun notarytool log`.

After building, test each downloaded DMG on a clean Mac with Gatekeeper enabled
before distributing it. [Apple notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
