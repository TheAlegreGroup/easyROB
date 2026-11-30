# Packaging Notes

Packaging documentation is now split by platform:

- [Overview](docs/packaging.md)
- [Windows packaging](docs/packaging-windows.md)
- [Linux packaging](docs/packaging-linux.md)
- [macOS packaging](docs/packaging-macos.md)

Windows builds are generated directly with:

```powershell
.\packaging\windows\build.ps1
```

The build uses [requirements-robert.txt](packaging/shared/requirements-robert.txt)
for both installer versions. Setup installs that ROBERT release from PyPI.
Pass `-TestWheel` to test a local wheel that matches the shared pin.
Build outputs go to `dist/`, which Git ignores.

Each platform build creates separate EasyRob and CheckML installers from
`env_robert.yaml` and `env_checkml.yaml`, respectively. See the platform
documents for the six output files and required icons.

Reinstalling a Windows installer rebuilds its private runtime immediately.
Reinstalling a Linux `.deb` with `sudo dpkg -i` or replacing a macOS `.app`
rebuilds its private runtime on the next launch. Workspaces are preserved.
