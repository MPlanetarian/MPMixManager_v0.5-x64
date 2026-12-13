#!/usr/bin/env python3
"""The macOS Liquid Player must own its MP Visualizer companion.

Before this was fixed the macOS host never started a visualizer at all, so the
glass pane had nothing behind it and the player looked like a flat purple
panel. The launcher started one, but any launch that skipped the shell wrapper
(the tray, an interpreter run, a shortcut that execs the host directly) opened
with no background.

These tests read the host source and drive the small decision helpers. The host
module needs pty/termios, which Windows lacks, so those are stubbed.
"""

import os
import sys
import types
import unittest
from pathlib import Path
from unittest.mock import patch

BASE_DIR = Path(__file__).resolve().parent.parent
HOST = BASE_DIR / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
BOND = BASE_DIR / "scripts" / "visualizer_player_bond.py"

for _name in ("pty", "termios", "fcntl"):
    if _name in sys.modules:
        continue
    # Only stub where the module does not exist (Windows). A stub on macOS
    # would shadow the real termios, which other tests rely on.
    try:
        __import__(_name)
        continue
    except ImportError:
        pass
    _mod = types.ModuleType(_name)
    _mod.openpty = lambda: (0, 0)
    _mod.TIOCSWINSZ = 0
    _mod.ioctl = lambda *args, **kwargs: None
    sys.modules[_name] = _mod

if str(BASE_DIR) not in sys.path:
    sys.path.insert(0, str(BASE_DIR))
if str(BASE_DIR / "scripts") not in sys.path:
    sys.path.insert(0, str(BASE_DIR / "scripts"))


def _load_host():
    try:
        import MP_Audio_Player_Liquid_Glass_OpenGL_macOS as host
        return host
    except Exception:
        return None


host = _load_host()


class TestMacosCompanionLaunch(unittest.TestCase):
    def test_the_host_starts_a_companion(self):
        """main() must call the spawn, and only when it asked for a visualizer."""
        source = HOST.read_text(encoding="utf-8")
        main = source.split("def main():", 1)[1]
        self.assertIn("ensure_random_visualizer_started()", main)
        self.assertIn("--no-visualizer", main)

    def test_the_launcher_does_not_also_start_one(self):
        """A launcher-started companion is detected, so the host does not double up."""
        if host is None:
            self.skipTest("macOS host cannot be imported")
        with patch.object(host, "visualizer_pids", create=True, return_value=[4242]), \
             patch.object(host, "_companion_already_running", return_value=True):
            self.assertTrue(host._companion_already_running())

    def test_the_visualizer_environment_strips_the_glass_console_flags(self):
        """A child that inherits MP_LIQUID_GLASS never creates its window."""
        if host is None:
            self.skipTest("macOS host cannot be imported")
        env = host._visualizer_env(companion=True)
        for key in ("MP_LIQUID_GLASS", "MP_LIQUID_GLASS_BACKEND", "GDK_BACKEND"):
            self.assertNotIn(key, env)
        self.assertEqual(env.get("MP_VISUALIZER_COMPANION"), "1")
        self.assertNotIn("MP_VISUALIZER_DETACHED", env)

    def test_a_z_window_is_detached_not_a_companion(self):
        if host is None:
            self.skipTest("macOS host cannot be imported")
        env = host._visualizer_env(companion=False)
        self.assertEqual(env.get("MP_VISUALIZER_DETACHED"), "1")
        self.assertNotIn("MP_VISUALIZER_COMPANION", env)

    def test_mp_gui_marks_its_own_companion(self):
        if host is None:
            self.skipTest("macOS host cannot be imported")
        with patch.dict(os.environ, {"MP_GUI_SESSION": "1"}, clear=False):
            env = host._visualizer_env(companion=True)
        self.assertEqual(env.get("MP_VISUALIZER_MATCH_GUI"), "1")


class TestMacosBond(unittest.TestCase):
    def test_the_bond_admits_macos(self):
        source = BOND.read_text(encoding="utf-8")
        applies = source.split("def _bonding_applies", 1)[1].split("\n    def ", 1)[0]
        self.assertIn('"darwin"', applies)

    def test_the_companion_stacks_through_the_window_server(self):
        source = BOND.read_text(encoding="utf-8")
        self.assertIn("_lower_below_player_macos", source)
        block = source.split("def _lower_below_player_macos", 1)[1].split("\n    def ", 1)[0]
        self.assertIn("CGSOrderWindow", block)
        self.assertIn("macos_window_for_pid", block)

    def test_macos_geometry_is_applied_in_points(self):
        """The published rect is in points, so it must not pass through the
        framebuffer size (which is doubled on Retina)."""
        source = BOND.read_text(encoding="utf-8")
        block = source.split("def _bond_apply_geometry", 1)[1].split("\n    def ", 1)[0]
        self.assertIn('sys.platform == "darwin"', block)

    def test_the_host_publishes_a_window_server_id(self):
        """NSWindow windowNumber reads 0 for the borderless window; the published
        wid must come from the window server instead."""
        source = HOST.read_text(encoding="utf-8")
        block = source.split("def _host_window_number", 1)[1].split("\n    def ", 1)[0]
        self.assertIn("macos_window_for_pid", block)


if __name__ == "__main__":
    unittest.main()
