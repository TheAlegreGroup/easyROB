# EasyRob and CheckML Linux Packaging

This document explains how to generate and maintain both Linux packages.

## Output

```text
dist/linux/easyrob-<VERSION>.deb
dist/linux/checkml-<VERSION>.deb
```

## Target platform

The current Linux package targets Ubuntu and other Debian-based distributions.

## Build command

From the repository root on Linux:

```bash
chmod +x packaging/linux/build-deb.sh
./packaging/linux/build-deb.sh
```

In WSL, build from a checkout on the Linux filesystem so `dpkg-deb` can record
Unix permissions. The built packages can then be copied to Windows.

Use `./packaging/linux/build-deb.sh all --test-wheel` to bundle a local wheel
for testing. See the [local wheel instructions](../packaging/shared/README.md#local-wheel-testing)
to obtain a wheel matching the shared ROBERT pin. Setup installs the wheel
after creating the rest of the environment.
Wheel test builds use a faster xz compression level. Both build modes store
system files with root ownership.

## Build requirements

- Linux
- `dpkg-deb`
- `install`
- `sed`
- `packaging/linux/assets/micromamba-linux-64`
- one `packaging/shared/assets/robert-*.whl` for `--test-wheel` only
- `packaging/windows/assets/Robert_icon.ico` and `CheckML_icon.ico`
- Python 3 for rendering the CheckML source variant

## Source of truth

Linux packaging is driven by:

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
packaging/shared/release_version.py
```

Update `requirements-robert.txt` after publishing ROBERT to PyPI. Both package
filenames and the environment pin follow that version.

## Relevant files

- `packaging/linux/build-deb.sh`
- `packaging/linux/assets/micromamba-linux-64`
- `packaging/linux/scripts/easyrob_bootstrap.sh`
- `packaging/linux/scripts/install_easyrob.sh`
- `packaging/linux/scripts/launch_easyrob.sh`
- `packaging/linux/scripts/uninstall_easyrob.sh`

## What the package does

1. Installs launchers under `/usr/bin/easyrob` and `/usr/bin/checkml`
2. Installs each environment definition under its own `/usr/lib/<app>/shared/env.yaml`
3. Installs the bundled Micromamba bootstrap under `/usr/lib/easyrob/bootstrap/micromamba`
4. Includes a ROBERT wheel in `/usr/lib/<app>/shared/assets/` only in test mode
5. Creates an applications menu entry under `/usr/share/applications`

The `.deb` does not create the Conda/Python runtime during package installation. The runtime is created on first launch in the current user's profile:

```text
~/.local/share/easyrob
~/.local/share/checkml
```

## User installation

### Graphical install

1. Download the `.deb` for the application you want
2. Double-click the package
3. Install it with the system package installer
4. Open **EasyRob** or **CheckML** from the applications menu or system search

The first launch creates the private runtime and opens the application. Setup
may take a few minutes.

### Terminal install

```bash
sudo apt install ./easyrob-<VERSION>.deb
sudo apt install ./checkml-<VERSION>.deb
```

### Reinstall or change versions

Run `dpkg -i` with the package you want to install, including when reinstalling
the same version:

```bash
sudo dpkg -i ./easyrob-<VERSION>.deb
sudo dpkg -i ./checkml-<VERSION>.deb
```

Run only the command for the application you are installing. The package
records each installation. On the next launch, setup builds and validates a new
private Python environment before activating it. If setup fails, the launcher
reports the error and opens the previous runtime when one is available.
Workspaces and the per-user Micromamba package cache are kept. Previous runtime
directories also remain available so an upgrade can coexist with running
instances.

## Log location

Runtime installation and launch logs are written under:

```text
~/.local/share/easyrob/logs
~/.local/share/checkml/logs
```

## User removal

Remove the system package while keeping your user files:

```bash
easyrob --uninstall
```

To delete the private runtime and user data, run this command before removing
the system package:

```bash
easyrob --uninstall-user-data
```

If you prefer, you can still remove the package manually:

```bash
sudo dpkg -r easyrob
```

Or purge the system package and its package-manager state:

```bash
sudo dpkg --purge easyrob
```

If the package was already removed first, delete the private runtime manually:

```bash
rm -rf ~/.local/share/easyrob
```

For CheckML, use `checkml --uninstall-user-data` or `checkml --uninstall`.
Its per-user runtime is `~/.local/share/checkml`, and its system package name
is `checkml`. Removing either package leaves the other application's files
and runtime in place.

## When to update Linux packaging

### Package-only changes

Change Linux packaging files only when you are updating:

- `.deb` metadata
- shortcut behavior
- launcher behavior
- install and uninstall scripts
- startup message behavior

Then rebuild the package:

```bash
./packaging/linux/build-deb.sh
```

### Dependency changes

1. Edit the affected file in `packaging/shared/env_*.yaml`
2. Rebuild the package
3. Test the package on Ubuntu or another Debian-based system

Each package resolves from its own environment definition. The two packages
can be installed together; they use distinct package names, shortcuts, icons,
and per-user runtime directories.
