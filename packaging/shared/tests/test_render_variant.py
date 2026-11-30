"""Verify that CheckML packaging sources remain installable and isolated."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[3]
RENDERER = ROOT / "packaging/shared/render_variant.py"


def test_checkml_sources_use_separate_runtime_and_launcher(tmp_path: Path) -> None:
    for platform in ("windows", "linux", "macos"):
        output = tmp_path / platform
        subprocess.run([sys.executable, str(RENDERER), platform, str(output)], check=True)
        sources = {
            path.relative_to(output).as_posix(): path.read_text(encoding="utf-8")
            for path in output.rglob("*") if path.is_file()
        }
        assert sources
        assert all("EasyRob" not in content for content in sources.values())
        assert all("easyrob" not in content.replace("gui_easyrob", "")
                   for content in sources.values())

        if platform == "windows":
            installer = sources["CheckML.iss"]
            assert "env_checkml.yaml" in installer
            assert "CheckML_icon.ico" in installer
            assert "B2960D61-71B5-4BD2-83BB-42F2E5D1A69B" not in installer
            assert "robert.gui_easyrob.checkml_launcher" in sources["scripts/launch_checkml.pyw"]
        elif platform == "linux":
            assert "checkml.desktop" in sources["scripts/install_checkml.sh"]
            assert "robert.gui_easyrob.checkml_launcher" in sources["scripts/launch_checkml.sh"]
        else:
            assert "com.thealegregroup.checkml" in sources["app/CheckML.app/Contents/Info.plist"]
            assert "robert.gui_easyrob.checkml_launcher" in sources["scripts/bootstrap_checkml_macos.sh"]
