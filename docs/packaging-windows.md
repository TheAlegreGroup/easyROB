# EasyRob and CheckML Windows Packaging

This document explains how to generate and maintain both Windows installers.

## Output

```text
dist/windows/easyrob-<VERSION>.exe
dist/windows/checkml-<VERSION>.exe
```

## Build command

From the repository root:

```powershell
.\packaging\windows\build.ps1
```

For a local wheel test build, run `.\packaging\windows\build.ps1 -TestWheel`.
See the [local wheel instructions](../packaging/shared/README.md#local-wheel-testing)
to obtain a wheel matching the shared ROBERT pin.

## Build requirements

- Windows
- Inno Setup 6 or 7
- `packaging/windows/assets/micromamba-win-64.exe`
- `packaging/shared/env_robert.yaml` and `env_checkml.yaml`
- `packaging/windows/assets/Robert_icon.ico` and `CheckML_icon.ico`
- Python 3 for rendering the CheckML source variant
- one `packaging/shared/assets/robert-*.whl` for `-TestWheel` only

## Source of truth

Windows packaging is driven by:

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
packaging/shared/requirements-robert.txt
packaging/shared/release_version.py
```

Update `requirements-robert.txt` after publishing ROBERT to PyPI. Both installer
filenames and the environment pin follow that version.

## Relevant files

- `packaging/windows/build.ps1`
- `packaging/windows/EasyRob.iss`
- `packaging/windows/assets/`
- `packaging/windows/assets/CheckML_icon.png` for the CheckML icon artwork
- `packaging/windows/scripts/install_easyrob.ps1`
- `packaging/windows/scripts/launch_easyrob.pyw`
- `packaging/windows/scripts/uninstall_easyrob.ps1`

## What the installer does

1. Copies the bundled Micromamba runtime
2. Creates the selected private environment from its shared YAML
3. Installs ROBERT from the YAML pin, or from the bundled wheel in test mode
4. Retries environment creation up to three attempts if a transient download failure occurs
5. Validates the runtime
6. Creates Start Menu entries
7. Optionally creates a Desktop shortcut

The installer needs network access for Conda and pip dependencies. Test builds
omit the ROBERT pin from the bundled YAML and install the local wheel after
creating the environment.

Running either installer again, including the same version, removes and
recreates only that application's private Python/Micromamba runtime. Files in
the user's workspace remain in place.

## User experience

After installation, EasyRob and CheckML should each be available from:

- Start Menu
- Windows Search
- Desktop shortcut, if enabled

When startup takes a moment, the launcher shows an opening message so the user does not click repeatedly.

Setup waits for the dependency helper to finish and checks its result before
adding the shortcuts. Cancelling setup stops the helper and its child processes.
Dependency commands have a 30-minute limit, launcher validation has a two-minute
limit, and the entire dependency installation has a 90-minute limit. Failures
preserve the installation logs. Runtime cleanup during uninstall has a five-minute
limit. If cleanup fails, the uninstaller logs the problem and continues removing
the registered application files.

For unattended setup, use `/VERYSILENT /SUPPRESSMSGBOXES /SP- /NORESTART`.
Dependency failures return a nonzero setup exit code. Pass `/LOG="path"` to
either setup or uninstall to save the Inno Setup log to a predictable location.

## Runtime location

The private runtime is created here:

```text
%LOCALAPPDATA%\Programs\EasyRob\micromamba\envs\easyrob
%LOCALAPPDATA%\Programs\CheckML\micromamba\envs\checkml
```

## Log location

Installer logs are written under:

```text
%LOCALAPPDATA%\Programs\EasyRob\logs
%LOCALAPPDATA%\Programs\CheckML\logs
```

## When to update Windows packaging

### Installer-only changes

Change Windows packaging files only when you are updating:

- setup text
- shortcut behavior
- launch message behavior
- uninstall behavior
- installer branding or assets

Then rebuild the installer:

```powershell
.\packaging\windows\build.ps1
```

### Dependency changes

1. Edit the affected file in `packaging/shared/env_*.yaml`
2. Rebuild the installer
3. Test a clean install on Windows

## Signed distribution builds

Install the Windows SDK signing tools and make the code-signing identity
available to the release build. Set the signing command with Inno Setup's
literal `$f` placeholder. Use `$q` for quotes around arguments that contain
spaces.

```powershell
.\packaging\windows\build.ps1 -SignToolCommand 'signtool.exe sign /sha1 CERTIFICATE_THUMBPRINT /fd SHA256 /tr TIMESTAMP_URL /td SHA256 $f'
```

Inno signs the installer, its temporary executables, and its uninstaller.
Each setup executable must have a valid, timestamped Authenticode signature
before it is copied to `dist/windows/release/`. Local builds write to
`dist/windows/`. Wheel test builds use faster compression for iteration.

Verify the downloaded release in a clean Windows profile with the
organization's normal SmartScreen and application-control settings.
[Inno Setup signing](https://jrsoftware.org/inno-setup/documentation/topic_setup_signtool.htm) ·
[Microsoft SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool)
