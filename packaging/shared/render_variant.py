"""Render CheckML packaging sources from the EasyRob platform sources."""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path


PACKAGING_ROOT = Path(__file__).resolve().parent.parent
WINDOWS_APP_ID = "B2960D61-71B5-4BD2-83BB-42F2E5D1A69B"
CHECKML_APP_ID = "84AA43B7-9ED6-48C7-A427-CF9A402B04E7"


def convert_name(value: str) -> str:
    return value.replace("EASYROB", "CHECKML").replace("EasyRob", "CheckML").replace("easyrob", "checkml")


def convert_content(content: str) -> str:
    # The Python module containing both GUI commands retains its original name.
    protected = "__ROBERT_GUI_MODULE__"
    content = content.replace("gui_easyrob", protected)
    content = convert_name(content)
    content = content.replace("Robert_icon.ico", "CheckML_icon.ico")
    return content.replace(protected, "gui_easyrob")


def render_file(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)
    destination.write_text(convert_content(source.read_text(encoding="utf-8")), encoding="utf-8")


def render(platform: str, output: Path) -> None:
    source_root = PACKAGING_ROOT / platform
    if platform == "windows":
        sources = [
            source_root / "EasyRob.iss",
            *(source_root / "scripts" / name for name in (
                "install_easyrob.ps1",
                "launch_easyrob.pyw",
                "uninstall_easyrob.ps1",
            )),
        ]
    elif platform == "linux":
        sources = [source_root / "scripts" / name for name in (
            "easyrob_bootstrap.sh",
            "install_easyrob.sh",
            "launch_easyrob.sh",
            "uninstall_easyrob.sh",
            "uninstall_easyrob_full.sh",
        )]
    elif platform == "macos":
        sources = [
            source_root / "app/EasyRob.app/Contents/Info.plist",
            source_root / "scripts/bootstrap_easyrob_macos.sh",
            source_root / "scripts/launch_easyrob_macos.sh",
        ]
    else:
        raise ValueError(f"Unsupported platform: {platform}")

    for source in sources:
        if not source.is_file():
            raise FileNotFoundError(f"Required packaging source is missing: {source}")
        relative = Path(convert_name(source.relative_to(source_root).as_posix()))
        destination = output / relative
        render_file(source, destination)

        if source.name == "EasyRob.iss":
            content = destination.read_text(encoding="utf-8")
            content = content.replace(WINDOWS_APP_ID, CHECKML_APP_ID)
            content = content.replace(
                '"assets\\', '"..\\..\\assets\\'
            ).replace(
                '"..\\shared\\', '"..\\..\\..\\shared\\'
            ).replace(
                'SharedEnvFile "..\\..\\..\\shared\\env.yaml"',
                'SharedEnvFile "..\\..\\..\\shared\\env_checkml.yaml"',
            ).replace(
                'SharedEnvFileName "env.yaml"',
                'SharedEnvFileName "env_checkml.yaml"',
            ).replace(
                'OutputDir=..\\..\\dist\\windows',
                'OutputDir=..\\..\\..\\..\\dist\\windows',
            )
            destination.write_text(content, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("windows", "linux", "macos"))
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    render(args.platform, args.output)


if __name__ == "__main__":
    main()
