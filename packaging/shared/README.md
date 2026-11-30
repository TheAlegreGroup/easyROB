# Shared Packaging Inputs

This folder contains the packaging inputs shared by Windows, Linux, and macOS.

## Application environments

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
```

`env_robert.yaml` supplies EasyRob; `env_checkml.yaml` supplies CheckML. Each
application gets its own private runtime, menu entry, and icon.
After publishing a ROBERT release to PyPI, update the exact `robert==...` pin in
`requirements-robert.txt`. `release_version.py` reads that version for both
installers, and `prepare_environment.py` inserts the pin into the environment
templates during the normal build. Setup verifies the installed ROBERT version
and the app's GUI launcher before reporting success.

Normal installers download the pinned release from PyPI.

## Local wheel testing

Place one `robert-*.whl` in `packaging/shared/assets/` and run the platform
build with `-TestWheel` on Windows or `--test-wheel` on Linux and macOS. The
wheel's metadata version must match the shared requirement and its entry points
must include `easyrob` and `checkml`. Git ignores these local wheels. Setup
installs ROBERT from the wheel and downloads the other dependencies.

To download the published wheel for the current pin, run from the repository root.

```powershell
python -m pip download --no-deps --only-binary=:all: -r packaging/shared/requirements-robert.txt -d packaging/shared/assets
```

To build a wheel from a local ROBERT checkout used by the `robert` Conda
environment, run from the repository root.

```powershell
conda run -n robert python packaging/shared/package_robert.py
```

The script reads the ROBERT source imported by that environment, builds a
portable wheel, and replaces the previous ROBERT wheel in `assets/`. Run it
again whenever that local source changes before rebuilding installers.

## Rule

If the application runtime changes:

1. edit the shared requirement for a new ROBERT release or the affected YAML for other dependencies
2. rebuild both installers or packages for the platform you want to ship
3. test a clean install on that platform

`render_variant.py` derives CheckML launch and install sources from the
EasyRob sources during each platform build. Update the EasyRob packaging logic
there, then verify both variants.
