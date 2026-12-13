#!/usr/bin/env python3
"""MP Gui keeps the glass visible and Escape closes it on Windows."""

import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MGR = ROOT / "scripts" / "Mix_Archive_Manager.sh"
OPENGL = ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py"
VULKAN = ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass.py"


class GlassColourKeyTests(unittest.TestCase):
    def test_the_manager_reasserts_the_colour_key_inside_the_glass(self):
        text = MGR.read_text(encoding="utf-8")
        self.assertIn("_apply_windows_glass_colorkey()", text)
        self.assertIn("MP_LIQUID_GLASS_COLORKEY", text)
        body = text.split("_apply_cli_theme_background() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("_apply_windows_glass_colorkey", body)

    def test_the_colour_key_is_written_with_force_under_windows_terminal(self):
        script = rf"""
        set -e
        _cli_theme_is_windows() {{ return 0; }}
        _apply_windows_console_background() {{ printf '%s %s %s %s %s\n' "$@"; }}
        MP_LIQUID_GLASS_COLORKEY=ff00ff
        eval "$(awk '/^_apply_windows_glass_colorkey\(\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR}")"
        _apply_windows_glass_colorkey
        """
        res = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "255 0 255 set 1")

    def test_both_windows_hosts_arm_escape_for_the_manager(self):
        for path in (OPENGL, VULKAN):
            text = path.read_text(encoding="utf-8")
            run_windows = text.split("def _run_windows", 1)[1].split("\n    def ", 1)[0]
            self.assertIn('if self.mode == "MANAGER":', run_windows, path.name)
            self.assertIn("arm_escape_close()", run_windows, path.name)


if __name__ == "__main__":
    unittest.main()
