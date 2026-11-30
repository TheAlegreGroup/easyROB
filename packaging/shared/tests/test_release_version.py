"""Both installer environments follow the same published ROBERT requirement."""

from __future__ import annotations

import importlib.util
import subprocess
import sys
import zipfile
from pathlib import Path

import pytest


MODULE_PATH = Path(__file__).resolve().parents[1] / "release_version.py"
PREPARE_SCRIPT = MODULE_PATH.parent / "prepare_environment.py"


def load_module():
    spec = importlib.util.spec_from_file_location("release_version", MODULE_PATH)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.mark.parametrize("requirement", ["", "robert>=2.2.0", "robert==2.2.0\nrobert==2.12.4"])
def test_invalid_robert_requirement_fails_before_build(tmp_path: Path, requirement: str) -> None:
    source = tmp_path / "requirements-robert.txt"
    source.write_text(requirement, encoding="utf-8")
    result = subprocess.run(
        [sys.executable, str(MODULE_PATH), "--requirement", str(source)],
        capture_output=True,
        text=True,
    )
    assert result.returncode != 0
    assert "Expected one exact ROBERT requirement" in result.stderr


def make_wheel(path: Path, entry_points: str) -> None:
    with zipfile.ZipFile(path, "w") as wheel:
        wheel.writestr("robert-2.2.0.dist-info/METADATA", "Name: robert\nVersion: 2.2.0\n")
        wheel.writestr("robert-2.2.0.dist-info/entry_points.txt", entry_points)


def test_wheel_build_version_must_match_the_release_pin(tmp_path: Path) -> None:
    wheel = tmp_path / "robert-2.2.0-py3-none-any.whl"
    make_wheel(
        wheel,
        "[console_scripts]\neasyrob = robert.gui_easyrob.easyrob_launcher:main\n"
        "checkml = robert.gui_easyrob.checkml_launcher:main\n",
    )
    assert load_module().validated_wheel_version("2.2.0", wheel) == "2.2.0"
    with pytest.raises(ValueError, match="does not match"):
        load_module().validated_wheel_version("0.0.0", wheel)


def test_wheel_build_requires_both_gui_entry_points(tmp_path: Path) -> None:
    wheel = tmp_path / "robert-2.2.0-py3-none-any.whl"
    make_wheel(wheel, "[console_scripts]\neasyrob = robert.gui_easyrob.easyrob_launcher:main\n")
    with pytest.raises(ValueError, match="does not provide both GUI entry points"):
        load_module().validated_wheel_version("2.2.0", wheel)


@pytest.mark.parametrize("version", ["2.2.0", "2.12.4"])
def test_both_environments_use_the_release_version(tmp_path: Path, version: str) -> None:
    requirement = tmp_path / "requirements-robert.txt"
    requirement.write_text(f"robert=={version}\n", encoding="utf-8")
    result = subprocess.run(
        [sys.executable, str(MODULE_PATH), "--requirement", str(requirement)],
        check=True,
        capture_output=True,
        text=True,
    )
    assert result.stdout.strip() == version
    for name in ("env_robert.yaml", "env_checkml.yaml"):
        output = tmp_path / name
        subprocess.run(
            [sys.executable, str(PREPARE_SCRIPT), str(MODULE_PATH.parent / name), str(output),
             "--version", result.stdout.strip()],
            check=True,
        )
        dependencies = output.read_text(encoding="utf-8").splitlines()
        assert [line for line in dependencies if line.strip().startswith("- robert")] == [
            f"      - robert=={version}"
        ]


def test_wheel_environment_omits_only_robert_pin(tmp_path: Path) -> None:
    source = tmp_path / "env_robert.yaml"
    destination = tmp_path / "staged" / "env.yaml"
    original = (
        "name: robert\n"
        "dependencies:\n"
        "  - pip:\n"
        "      - robert==__ROBERT_VERSION__\n"
        "      - gradio==6.14.0\n"
    )
    source.write_text(original, encoding="utf-8")

    subprocess.run(
        [sys.executable, str(PREPARE_SCRIPT), str(source), str(destination), "--test-wheel"],
        check=True,
    )

    assert destination.read_text(encoding="utf-8") == original.replace("      - robert==__ROBERT_VERSION__\n", "")
    assert source.read_text(encoding="utf-8") == original
