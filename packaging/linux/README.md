# EasyRob and CheckML Linux Packaging

This folder contains the Linux-specific packaging files for EasyRob and CheckML.

## Output

```text
dist/linux/easyrob-<VERSION>.deb
dist/linux/checkml-<VERSION>.deb
```

## Build

Run on Ubuntu or another Debian-based Linux system:

```bash
chmod +x packaging/linux/build-deb.sh
./packaging/linux/build-deb.sh
```

For a local wheel test build, run
`./packaging/linux/build-deb.sh all --test-wheel`. Both package versions
follow the shared ROBERT pin. Test builds verify that the wheel metadata
matches that pin.

## Dependency source

Linux packaging uses:

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
```

## Main contents

- `build-deb.sh`: builds the `.deb`
- `assets/`: bundled Linux packaging assets
- `scripts/`: first-launch install, launch, shortcut, and uninstall logic

Each `.deb` installs its own launcher and assets system-wide. Each private runtime is created on first launch under the current user's profile:

```text
~/.local/share/easyrob
~/.local/share/checkml
```

The first-launch runtime, environment, bundled Micromamba copy, and logs all live under that folder.

Reinstall a package with `sudo dpkg -i ./easyrob-<VERSION>.deb` or
`sudo dpkg -i ./checkml-<VERSION>.deb`. On the next launch, its private runtime
is rebuilt and validated in a separate environment before activation, including
for a reinstall of the same version. A failed setup can fall back to the
previous runtime. Each user profile keeps its workspace and package cache.

To explicitly delete the per-user runtime and data, run this before removing the system package:

```bash
easyrob --uninstall-user-data
checkml --uninstall-user-data
```

Run the command for the application you want to remove.

To remove the system package while preserving your files:

```bash
easyrob --uninstall
checkml --uninstall
```

Run the command for the application you want to remove.

If you prefer, you can still remove the system package manually:

```bash
sudo apt remove easyrob
sudo apt remove checkml
```

Run the command for the package you want to remove.

If the package was already removed first, delete the runtime manually:

```bash
rm -rf ~/.local/share/easyrob
rm -rf ~/.local/share/checkml
```

Remove only the directory of the application you are uninstalling.

For full details, see:

- [Linux packaging](../../docs/packaging-linux.md)
