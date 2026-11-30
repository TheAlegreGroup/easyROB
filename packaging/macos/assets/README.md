# macOS Bootstrap Assets

This folder stores the required bootstrap assets for the macOS build.

Supported filenames:

- `micromamba-osx-64`
- `micromamba-osx-arm64`
- `easyrob.icns`
- `checkml.icns`

`packaging/macos/build.sh` requires both Micromamba binaries so the generated
`.dmg` can bootstrap on Intel and Apple Silicon Macs without downloading
Micromamba on first launch.

Both icon files are required for the corresponding app bundles. The build
fails if a required asset is missing.
