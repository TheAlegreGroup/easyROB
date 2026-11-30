"""Regression tests for macOS ROBERT wheel dependency metadata."""

from __future__ import annotations

import base64
import csv
import hashlib
import io
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from packaging.requirements import Requirement

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from patch_robert_wheel import patch_robert_wheel


METADATA_NAME = "robert-2.2.0.dist-info/METADATA"
RECORD_NAME = "robert-2.2.0.dist-info/RECORD"
WINDOW_NAME = "robert/gui_easyrob/main/window.py"


def make_wheel(path: Path, numba_version: str, event_filter: str) -> None:
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr(
            METADATA_NAME,
            "Metadata-Version: 2.4\nName: robert\nVersion: 2.2.0\n"
            f"Requires-Dist: numba=={numba_version}\nRequires-Dist: shap==0.52.0\n",
        )
        archive.writestr(WINDOW_NAME, f"{event_filter}\n")
        archive.writestr(RECORD_NAME, f"{METADATA_NAME},,\n{WINDOW_NAME},,\n{RECORD_NAME},,\n")


class RobertWheelDependenciesTest(unittest.TestCase):
    def test_compatible_wheel_keeps_its_metadata_and_event_filter(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            source_wheel = Path(directory) / "source.whl"
            wheel = Path(directory) / "robert-2.2.0-py3-none-any.whl"
            make_wheel(source_wheel, "0.62.1", 'if application is not None and sys.platform == "win32":')
            patch_robert_wheel(source_wheel, wheel)
            with zipfile.ZipFile(source_wheel) as original, zipfile.ZipFile(wheel) as archive:
                self.assertIsNone(archive.testzip())
                self.assertEqual(archive.read(METADATA_NAME), original.read(METADATA_NAME))
                self.assertEqual(archive.read(WINDOW_NAME), original.read(WINDOW_NAME))

    def test_patches_numba_for_intel_macos_and_updates_record(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            source_wheel = Path(directory) / "source.whl"
            wheel = Path(directory) / "robert-2.2.0-py3-none-any.whl"
            make_wheel(source_wheel, "0.66.0", 'if application is not None and sys.platform != "linux":')

            patch_robert_wheel(source_wheel, wheel)

            with zipfile.ZipFile(wheel) as archive:
                metadata = archive.read(METADATA_NAME)
                window = archive.read(WINDOW_NAME)
                rows = list(csv.reader(io.StringIO(archive.read(RECORD_NAME).decode())))
            self.assertIn(b'sys.platform == "win32"', window)
            self.assertIn(
                b'Requires-Dist: numba==0.62.1; sys_platform == "darwin" and platform_machine == "x86_64"',
                metadata,
            )
            self.assertIn(
                b'Requires-Dist: numba==0.66.0; sys_platform != "darwin" or platform_machine != "x86_64"',
                metadata,
            )
            self.assertIn(b"Requires-Dist: shap==0.52.0", metadata)
            numba_requirements = [
                Requirement(line.removeprefix("Requires-Dist: "))
                for line in metadata.decode().splitlines()
                if line.startswith("Requires-Dist: numba")
            ]
            for platform, machine, version in (
                ("darwin", "x86_64", "==0.62.1"),
                ("darwin", "arm64", "==0.66.0"),
                ("linux", "x86_64", "==0.66.0"),
                ("win32", "AMD64", "==0.66.0"),
            ):
                active = [
                    requirement
                    for requirement in numba_requirements
                    if requirement.marker.evaluate(
                        {"sys_platform": platform, "platform_machine": machine}
                    )
                ]
                self.assertEqual(len(active), 1)
                self.assertEqual(str(active[0].specifier), version)
            metadata_row = next(row for row in rows if row[0] == METADATA_NAME)
            digest = base64.urlsafe_b64encode(hashlib.sha256(metadata).digest()).rstrip(b"=").decode()
            self.assertEqual(metadata_row[1], f"sha256={digest}")
            self.assertEqual(metadata_row[2], str(len(metadata)))


if __name__ == "__main__":
    unittest.main()
