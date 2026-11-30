"""Verify the installed ROBERT version and launcher against the installer."""

import runpy
import sys
from pathlib import Path

import pytest


VALIDATOR = Path(__file__).resolve().parents[1] / "validate_runtime.py"


@pytest.mark.parametrize(
    ("expected_version", "installed_version", "launcher_name", "expected_error"),
    [
        ("2.2.0", "2.2.0", "easyrob_launcher", None),
        ("2.12.4", "2.12.4", "checkml_launcher", None),
        ("2.2.0", "2.2.1", "easyrob_launcher", "expected ROBERT 2.2.0, found 2.2.1"),
        ("2.2.0", "2.2.0", "missing_launcher", "missing_launcher"),
    ],
)
def test_runtime_validation(
    tmp_path, monkeypatch, expected_version, installed_version, launcher_name, expected_error
):
    metadata = tmp_path / f"robert-{installed_version}.dist-info"
    metadata.mkdir()
    (metadata / "METADATA").write_text(f"Name: robert\nVersion: {installed_version}\n", encoding="utf-8")
    for name in ("easyrob_launcher", "checkml_launcher"):
        (tmp_path / f"{name}.py").write_text("def main():\n    return 0\n", encoding="utf-8")
    monkeypatch.syspath_prepend(str(tmp_path))
    monkeypatch.setattr(sys, "argv", [str(VALIDATOR), expected_version, launcher_name])
    if expected_error is None:
        runpy.run_path(str(VALIDATOR), run_name="__main__")
    else:
        with pytest.raises(SystemExit, match=expected_error):
            runpy.run_path(str(VALIDATOR), run_name="__main__")
