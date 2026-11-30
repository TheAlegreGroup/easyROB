# 🚀 easyROB

**EasyRob** and **CheckML** have separate desktop installers. Each prepares and
launches its own private runtime environment.

<p align="center">
  <img src="docs/assets/easyROB_logo.png" width="180" alt="EasyRob Logo">
</p>

---

## 📦 Downloads and local builds

Download EasyRob for your operating system from the
[latest GitHub release](https://github.com/MiguelMartzFdez/EasyRob/releases/latest).
To build EasyRob or CheckML locally, see [Building Packages](#-building-packages).

> [!TIP]
> Before installing either application, read the instructions for your operating system below.

---

# 👤 For Users

---

## Installation

## 💻 Windows

1. Download or build the Windows `.exe` for your application.
2. Double-click the installer.
3. Follow the installation wizard.
4. Launch **EasyRob** or **CheckML** from:

   * the **Start Menu**
   * **Windows Search**
   * or the **Desktop shortcut** (if selected during installation)

If Windows blocks a downloaded installer, verify its source and obtain a signed
build from the maintainers. See the [Windows signing instructions](docs/packaging-windows.md#signed-distribution-builds).

### Uninstall

Each application can be removed like any other Windows application:

1. Open **Settings** → **Apps** → **Installed apps** (or **Apps & features** on older Windows versions).
2. Select **EasyRob** or **CheckML**.
3. Click **Uninstall** and follow the prompts.

---

## 🍎 macOS

1. Download or build the macOS `.dmg` for your application.
2. Open the downloaded disk image.
3. Drag **EasyRob.app** or **CheckML.app** into the **Applications** folder.
4. Open the installed application to create its private runtime. When setup
   finishes, open it again to launch the GUI.

If Gatekeeper blocks the downloaded app, obtain a Developer ID-signed and
notarized build from the maintainers. See the [macOS signing instructions](docs/packaging-macos.md#signing).

> **Important**
>
> Work inside the application's private **workspace** folder, created under
> `~/Library/ApplicationSupport/EasyRob` or
> `~/Library/ApplicationSupport/CheckML`.

### Uninstall

To remove either application's private runtime, use its generated uninstaller:

```bash
bash "$HOME/Library/ApplicationSupport/EasyRob/uninstall_easyrob.sh"
bash "$HOME/Library/ApplicationSupport/CheckML/uninstall_checkml.sh"
```

Run only the command for the application you want to remove.

---

## 🐧 Linux (Ubuntu / Debian)

1. Download or build the Linux `.deb` for your application.
2. Double-click the package.
3. If your system warns that the package is provided by a third party, click **Install**.
4. Launch **EasyRob** or **CheckML** from:

   * the **Applications menu**
   * the **Desktop shortcut** (if available)

> **Note**
>
> Ubuntu may warn that the package comes from outside its official repositories.
> Install packages only from a source you trust.

### Install or update from the terminal

```bash
sudo dpkg -i ./easyrob-VERSION.deb
sudo dpkg -i ./checkml-VERSION.deb
```

Run the command for your application and use the version in your local filename.

### Uninstall

```bash
easyrob --uninstall
checkml --uninstall
```

Run only the command for the application you want to remove.

These Linux commands remove the system package and preserve your user files.
To delete an application's private runtime and user data as well, run
`easyrob --uninstall-user-data` or `checkml --uninstall-user-data` before
removing the corresponding package.

---

# ⚡ Runtime Behavior

EasyRob and CheckML manage their own runtimes automatically.

Reinstalling either Windows installer rebuilds that application's private
Python environment. On Linux, reinstall the selected `.deb` with `sudo dpkg -i`
and open the application to rebuild its runtime. On macOS, replace the existing
`.app` in Applications and open it to rebuild the runtime. The applications'
workspaces are preserved.

✅ No Python installation required

✅ No Conda installation required

✅ Separate runtime for each application

⏳ Initial setup downloads dependencies and may take a few minutes

⏳ First launch may be slower while the environment is prepared

💬 A startup message is displayed during longer launches

---

# 🛠️ For Maintainers

## 📍 Source of Truth

Update `robert==...` in [requirements-robert.txt](packaging/shared/requirements-robert.txt)
after publishing a ROBERT release to PyPI. That pin determines the installed
ROBERT version, package metadata, and filenames for both applications.
Each application's other dependencies live in its environment template.

```text
packaging/shared/env_robert.yaml
packaging/shared/env_checkml.yaml
```

The build commands below produce separate EasyRob and CheckML installers.

---

## 📂 Packaging Layout

```text
EasyRob/
├── packaging/
│   ├── shared/
│   ├── windows/
│   ├── linux/
│   └── macos/
├── docs/
└── dist/
```

---

## 📦 Build Outputs

| Platform   | Output                               |
| ---------- | ------------------------------------ |
| 🪟 Windows | `dist/windows/easyrob-<VERSION>.exe`, `checkml-<VERSION>.exe` |
| 🐧 Linux   | `dist/linux/easyrob-<VERSION>.deb`, `checkml-<VERSION>.deb`   |
| 🍎 macOS   | `dist/macos/easyrob-<VERSION>.dmg`, `checkml-<VERSION>.dmg`   |

`dist/` contains local build outputs and is ignored by Git. Attach installers
to a GitHub release when distributing them.

---

# 🖥️ Build Hosts

Each installer is generated on its own operating system.

| Target package          | Build host |
| ----------------------- | ---------- |
| `easyrob-<VERSION>.exe` | Windows    |
| `easyrob-<VERSION>.deb` | Linux      |
| `easyrob-<VERSION>.dmg` | macOS      |
| `checkml-<VERSION>.exe` | Windows    |
| `checkml-<VERSION>.deb` | Linux      |
| `checkml-<VERSION>.dmg` | macOS      |

Build the two artifacts for each platform on that platform's host.

Normal installers install the pinned ROBERT release from PyPI during setup.
For local wheel testing, pass `-TestWheel` on Windows or `--test-wheel` on Linux
and macOS. Test builds require a wheel that matches the shared pin and install
it after creating the rest of the environment. See the
[local wheel instructions](packaging/shared/README.md#local-wheel-testing).

---

# 🔨 Building Packages

## 🪟 Windows

```powershell
powershell -ExecutionPolicy Bypass -File .\packaging\windows\build.ps1
```

### Requirements

* Windows
* Inno Setup 6 or 7
* Python 3
* `packaging/windows/assets/CheckML_icon.ico`
* `packaging/windows/assets/micromamba-win-64.exe`

---

## 🐧 Linux

```bash
chmod +x packaging/linux/build-deb.sh
./packaging/linux/build-deb.sh all
```

### Requirements

* Linux
* `dpkg-deb`
* `install`
* `grep`
* `sed`
* Python 3
* `packaging/linux/assets/micromamba-linux-64`

---

## 🍎 macOS

```bash
chmod +x packaging/macos/build.sh
./packaging/macos/build.sh all
```

### Requirements

* A real Mac
* macOS 12 Monterey or newer
* `rsync`
* `hdiutil`
* `codesign`
* `grep`
* `sed`
* Python 3
* `packaging/macos/assets/easyrob.icns` and `checkml.icns`
* both `packaging/macos/assets/micromamba-osx-*` binaries

### Output

This build creates:

* `dist/macos/easyrob-<VERSION>.dmg`
* `dist/macos/checkml-<VERSION>.dmg`

---

# 🔄 Updating EasyRob and CheckML

## Only Packaging Changes

Update:

```text
packaging/windows/
packaging/linux/
packaging/macos/
docs/
```

Rebuild the installer for each affected platform.

---

## Dependency Changes

1. Update the shared requirement for a new ROBERT release, or the application's environment template for other dependency changes.
2. Rebuild the installers.
3. Test on a clean machine.

---

# 📚 Documentation

* 📘 Packaging Overview → `docs/packaging.md`
* 🪟 Windows Packaging → `docs/packaging-windows.md`
* 🐧 Linux Packaging → `docs/packaging-linux.md`
* 🍎 macOS Packaging → `docs/packaging-macos.md`

---
