# EasyRob and CheckML Packaging Overview

This repository keeps packaging separated by operating system so the workspace stays easy to understand.

## Main rule

One [pip requirement](../packaging/shared/requirements-robert.txt) determines
the ROBERT version installed by both applications and the version in every
installer filename and package metadata. Update that line after publishing
a ROBERT release to PyPI, then run the platform build commands.
Other dependencies are defined in the application templates.

```text
packaging/shared/env_robert.yaml  # EasyRob
packaging/shared/env_checkml.yaml # CheckML
```

## Folder layout

```text
EasyRob/
|-- packaging/
|   |-- shared/
|   |   |-- assets/robert-<VERSION>-*.whl (test builds only)
|   |   |-- env_robert.yaml
|   |   |-- env_checkml.yaml
|   |   |-- requirements-robert.txt
|   |   |-- prepare_environment.py
|   |   |-- render_variant.py
|   |   |-- release_version.py
|   |   |-- package_robert.py
|   |   `-- README.md
|   |-- windows/
|   |   |-- build.ps1
|   |   |-- EasyRob.iss
|   |   |-- assets/
|   |   `-- scripts/
|   |-- linux/
|   |   |-- assets/
|   |   |-- scripts/
|   |   |-- README.md
|   |   `-- build-deb.sh
|   `-- macos/
|       |-- assets/
|       |-- app/
|       |-- scripts/
|       |-- README.md
|       `-- build.sh
|-- docs/
|   |-- packaging.md
|   |-- packaging-windows.md
|   |-- packaging-linux.md
|   `-- packaging-macos.md
`-- dist/
    |-- windows/
    |-- linux/
    `-- macos/
```

## Platform outputs

- Windows: `dist/windows/easyrob-<VERSION>.exe` and `checkml-<VERSION>.exe`
- Linux: `dist/linux/easyrob-<VERSION>.deb` and `checkml-<VERSION>.deb`
- macOS: `dist/macos/easyrob-<VERSION>.dmg` and `checkml-<VERSION>.dmg`

The build commands below produce both artifacts on their respective hosts.
CheckML sources are rendered from the EasyRob packaging sources, so both use
the same install and launch logic with separate application names, directories,
shortcuts, and icons. Normal builds insert the shared PyPI pin into each staged
environment. Explicit test builds omit the pin from the staged environments
and bundle a local wheel whose version matches the shared requirement.
The `dist/` directory is ignored by Git. To distribute a build, attach it to a
GitHub release.

## Build on GitHub Actions

Pull requests that change the installer workflow or files under `packaging/`
build both applications on Windows, Linux, and macOS. Download each platform's
pair of installers from the run's **Artifacts** section.

Once the workflow is on the default branch, open **Actions → Build desktop
installers → Run workflow** to build on demand. Leave `robert_version` blank to
use the pin from the selected branch, or enter an exact PyPI version such as
`2.2.0` to override the pin in the runner's checkout. Choose a ROBERT version
already published to PyPI so that the installers can set up their runtimes.

The workflow produces test artifacts. Windows installers are unsigned, and
macOS disk images are not notarized. GitHub Releases and Hugging Face deployment
are separate from this build.

## Reinstallation

Reinstalling a Windows installer recreates its private runtime during setup.
Reinstalling a Linux `.deb` with `sudo dpkg -i` or replacing a macOS `.app`
recreates its private runtime on the next launch. This applies to the same
version as well as version changes, and preserves each application's workspace.

## Build hosts

Each final artifact is built on its own operating system:

- Windows `.exe`: build on Windows
- Linux `.deb`: build on Linux, including Ubuntu in WSL using its Linux filesystem
- macOS `.dmg`: build on macOS

The repository, dependency source, and packaging structure are shared, but the final installers are not all produced from one host.

## Platform model

### Windows

- installer format: `.exe`
- runtime sources: `env_robert.yaml` and `env_checkml.yaml`
- build entry point: `.\packaging\windows\build.ps1`
- build host: Windows with Inno Setup 6 or 7
- end-user result: EasyRob and CheckML have separate Start Menu entries, appear in Windows Search, and can have separate Desktop shortcuts

### Linux

- installer format: `.deb`
- runtime sources: `env_robert.yaml` and `env_checkml.yaml`
- build entry point: `./packaging/linux/build-deb.sh`
- build host: Linux with `dpkg-deb`
- end-user result: EasyRob and CheckML have separate applications menu entries and create their own private runtimes on first launch

### macOS

- current distribution format: `.dmg`
- runtime sources: `env_robert.yaml` and `env_checkml.yaml`
- build entry point: `./packaging/macos/build.sh`
- build host: a real Mac with `rsync`, `hdiutil`, and `codesign`
- app model: immutable bootstrap app
- runtime locations: `~/Library/ApplicationSupport/EasyRob` and `~/Library/ApplicationSupport/CheckML`
- workspace model: a separate `workspace` directory inside each runtime location
- current status: bootstrap-app flow implemented, build and testing must happen on a real Mac

## What to change

### If only installer behavior changed

Examples:

- setup text
- shortcut behavior
- launch messages
- package metadata
- icon or launcher adjustments

Then update only the relevant platform folder and docs.

### If dependencies changed

1. For a new ROBERT release, edit `packaging/shared/requirements-robert.txt`. For other dependencies, edit the affected `packaging/shared/env_*.yaml`.
2. Refresh `packaging/shared/assets/` with `package_robert.py` for wheel-based tests
3. Rebuild the platform installer
4. Verify a clean installation on that platform
