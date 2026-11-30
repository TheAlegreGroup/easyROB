"""Read the shared ROBERT version used by all installers."""

from __future__ import annotations

import argparse
import re
import zipfile
from pathlib import Path


SHARED_DIR = Path(__file__).resolve().parent
VERSION_PATTERN = r"[0-9]+(?:\.[0-9]+)+"
ROBERT_PIN = re.compile(rf"robert==({VERSION_PATTERN})")


def robert_version(requirement_file: Path) -> str:
    pin = ROBERT_PIN.fullmatch(requirement_file.read_text(encoding="utf-8").strip())
    if not pin:
        raise ValueError(f"Expected one exact ROBERT requirement in {requirement_file}")
    return pin.group(1)


def bundled_wheel_version(wheel: Path) -> str:
    with zipfile.ZipFile(wheel) as archive:
        metadata_files = [name for name in archive.namelist() if name.endswith(".dist-info/METADATA")]
        entry_files = [name for name in archive.namelist() if name.endswith(".dist-info/entry_points.txt")]
        if len(metadata_files) != 1 or len(entry_files) != 1:
            raise ValueError(f"ROBERT wheel metadata is incomplete: {wheel}")
        metadata = archive.read(metadata_files[0]).decode("utf-8")
        entry_points = archive.read(entry_files[0]).decode("utf-8")
    version_match = re.search(rf"^Version:\s*({VERSION_PATTERN})\s*$", metadata, re.MULTILINE)
    if not version_match or not all(
        re.search(rf"^{command}\s*=", entry_points, re.MULTILINE)
        for command in ("easyrob", "checkml")
    ):
        raise ValueError(f"ROBERT wheel does not provide both GUI entry points: {wheel}")
    return version_match.group(1)


def validated_wheel_version(pinned_version: str, wheel: Path) -> str:
    wheel_version = bundled_wheel_version(wheel)
    if wheel_version != pinned_version:
        raise ValueError(
            f"ROBERT wheel version {wheel_version} does not match release pin {pinned_version}: {wheel}"
        )
    return pinned_version


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--requirement", type=Path, default=SHARED_DIR / "requirements-robert.txt")
    parser.add_argument("--wheel", type=Path, help="Validate a bundled test wheel against the release pin")
    args = parser.parse_args()
    try:
        pinned_version = robert_version(args.requirement)
        if args.wheel:
            version = validated_wheel_version(pinned_version, args.wheel)
        else:
            version = pinned_version
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        parser.error(str(error))
    print(version)


if __name__ == "__main__":
    main()
