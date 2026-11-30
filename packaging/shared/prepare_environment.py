"""Prepare an installer environment YAML from its application template."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

from release_version import VERSION_PATTERN

ROBERT_PLACEHOLDER = "__ROBERT_VERSION__"
ROBERT_DEPENDENCY = re.compile(rf"[ \t]*-[ \t]*robert=={ROBERT_PLACEHOLDER}[ \t]*\n?")


def prepare_environment(source: Path, destination: Path, version: str | None) -> None:
    if version is not None and not re.fullmatch(VERSION_PATTERN, version):
        raise ValueError(f"Invalid ROBERT release version: {version}")
    lines = source.read_text(encoding="utf-8").splitlines(keepends=True)
    matching_indices = [
        index for index, line in enumerate(lines) if ROBERT_DEPENDENCY.fullmatch(line)
    ]
    if len(matching_indices) != 1:
        raise ValueError(f"Expected one ROBERT dependency placeholder in {source}")
    index = matching_indices[0]
    lines[index] = "" if version is None else lines[index].replace(ROBERT_PLACEHOLDER, version)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes("".join(lines).encode("utf-8"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--version", help="Insert the pinned PyPI version.")
    mode.add_argument("--test-wheel", action="store_true", help="Omit ROBERT from the YAML for a wheel test.")
    args = parser.parse_args()
    try:
        prepare_environment(args.source, args.destination, args.version)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
