#!/usr/bin/env python3
"""The Windows companion visualizer must launch, bond and sit behind its host.

Three separate Windows defects kept it from appearing:

* the "is a visualizer running?" PowerShell query matched its own
  powershell.exe command line, so the launcher and the host always skipped it;
* os.kill(pid, 0) raises WinError 87 here, so every published geometry record
  looked stale;
* the bond itself was gated to Linux and had no Windows stacking branch.
"""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class WindowsVisualizerCompanionTest(unittest.TestCase):
    def test_the_companion_exits_when_its_player_has_gone(self):
        """Closing the player must never leave its background window behind.

        The host retires its companion on the way out, but Escape, Q, Alt+F4
        or a crash can skip that call: the visualizer stayed on the desktop.
        The host now passes its PID to the companion and the companion exits
        when that process is gone, whatever the reason.
        """
        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn('env["MP_VISUALIZER_HOST_PID"] = str(os.getpid())', host)

        vis = (ROOT / "scripts" / "mp_liquid_visualizer_vulkan.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn("def _companion_host_pid", vis)
        self.assertIn("def _companion_host_gone", vis)
        # Both render loops, not just one.
        self.assertGreaterEqual(vis.count("_companion_host_gone(companion_host)"), 2)

    def test_a_window_the_user_opened_is_never_tied_to_a_host(self):
        """Z / the desktop shortcut outlive the player; only companions follow it."""
        import os
        import sys

        sys.path.insert(0, str(ROOT / "scripts"))
        import mp_liquid_visualizer_vulkan as vis

        old = {k: os.environ.get(k) for k in
               ("MP_VISUALIZER_HOST_PID", "MP_VISUALIZER_DETACHED")}
        try:
            os.environ.pop("MP_VISUALIZER_DETACHED", None)
            os.environ["MP_VISUALIZER_HOST_PID"] = "4242"
            self.assertEqual(vis._companion_host_pid(), 4242)
            os.environ["MP_VISUALIZER_DETACHED"] = "1"
            self.assertEqual(vis._companion_host_pid(), 0)
            # A companion must not treat its own pid as an owner.
            os.environ.pop("MP_VISUALIZER_DETACHED", None)
            os.environ["MP_VISUALIZER_HOST_PID"] = str(os.getpid())
            self.assertEqual(vis._companion_host_pid(), 0)
            # No owner at all is never "gone".
            self.assertFalse(vis._companion_host_gone(0))
        finally:
            for key, value in old.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value

    def test_launcher_and_host_do_not_match_their_own_query(self):
        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn('$_.Name -like "python*"', host)
        for name in ("launch_mp_gui.bat", "launch_liquid_glass.bat"):
            text = (ROOT / "scripts" / name).read_text(encoding="utf-8", errors="replace")
            self.assertIn("$_.Name -like 'python*'", text, name)

    def test_the_player_launcher_shows_the_companion_before_it_starts(self):
        """The Windows shortcut must mark the window visible before GLFW opens it.

        The Linux launcher already does this. MP Gui must not: its launch
        would otherwise un-hide a background the player had turned off.
        """
        text = (ROOT / "scripts" / "launch_liquid_glass.bat").read_text(encoding="utf-8")
        mark = text.index("mark_player_visualizer_attached(visible=True)")
        start = text.index('start "" "%PYTHONW_BIN%" "%VIS_PY%"')
        self.assertLess(mark, start)
        gui = (ROOT / "scripts" / "launch_mp_gui.bat").read_text(encoding="utf-8")
        self.assertNotIn("mark_player_visualizer_attached(visible=True)", gui)

    def test_windows_host_publishes_geometry(self):
        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(
            encoding="utf-8", errors="replace"
        )
        publish = host.split("def _publish_player_window_geometry", 1)[1].split(
            "\ndef ", 1
        )[0]
        guard = publish.split("try:", 1)[0]
        self.assertNotIn('not sys.platform.startswith("linux")', guard)
        self.assertIn('if self.mode == "TRACKLIST" or self.renderer is None:', guard)
        self.assertIn("win32_window()", host)
        windows = host.split("def _run_windows", 1)[1]
        self.assertIn("self._publish_player_window_geometry()", windows)

    def test_windows_pid_liveness_uses_the_process_handle(self):
        source = (ROOT / "scripts" / "liquid_player_visualizer.py").read_text(
            encoding="utf-8", errors="replace"
        )
        block = source.split("def _pid_alive", 1)[1].split("\ndef ", 1)[0]
        self.assertIn("OpenProcess", block)
        self.assertIn("GetExitCodeProcess", block)

    def test_the_bond_runs_and_stacks_on_windows(self):
        source = (ROOT / "scripts" / "visualizer_player_bond.py").read_text(
            encoding="utf-8", errors="replace"
        )
        applies = source.split("def _bonding_applies", 1)[1].split(
            "\n    def ", 1
        )[0]
        # Windows and macOS both use the separate companion window, so the
        # eligibility gate must admit them alongside Linux.
        self.assertIn('"win32"', applies)
        self.assertIn('"darwin"', applies)
        self.assertNotIn('if not _IS_LINUX and sys.platform != "win32"', applies)
        lower = source.split("def _lower_below_player", 1)[1].split(
            "\n    def ", 1
        )[0]
        self.assertIn("SetWindowPos", lower)
        self.assertIn("win32_window()", lower)
        # macOS stacks through the window server, not X11.
        self.assertIn("CGSOrderWindow", source)


if __name__ == "__main__":
    unittest.main()
