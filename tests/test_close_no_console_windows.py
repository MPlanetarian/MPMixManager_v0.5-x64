#!/usr/bin/env python3
"""Closing a glass window must not flash helper consoles.

The close path runs from pythonw.exe, which has no console. Every PowerShell
window scan, taskkill, and the bash movie helper therefore allocated its own
console window when it ran. They must all use CREATE_NO_WINDOW on Windows.
"""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class CloseNoConsoleWindowsTest(unittest.TestCase):
    def test_visualizer_stop_helpers_are_hidden(self):
        source = (ROOT / "scripts" / "liquid_visualizer_session.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn("_quiet_kwargs", source)
        scan = source.split("def _pgrep", 1)[1].split("def _cmdline", 1)[0]
        self.assertIn("_quiet_kwargs()", scan)
        kill = source.split("def _signal_visualizer", 1)[1].split(
            "def stop_companion_visualizer", 1
        )[0]
        self.assertIn("_quiet_kwargs()", kill)

    def test_window_counter_hides_its_powershell(self):
        source = (ROOT / "scripts" / "mp_instance_limit.py").read_text(
            encoding="utf-8", errors="replace"
        )
        block = source.split("def _proc_table_from_windows", 1)[1].split(
            "\ndef ", 1
        )[0]
        self.assertIn("creationflags=0x08000000", block)

    def test_close_helpers_do_not_inherit_a_dead_stdin(self):
        """A FreeConsole'd host has an invalid inherited stdin handle.

        The glass host attaches to the embedded player's console to read its
        HWND and colour key, then calls FreeConsole. GetStdHandle still returns
        the old handle values, but they no longer point at a console this
        process owns, so subprocess fails while duplicating stdin:

            OSError: [WinError 6] The handle is invalid

        It was raised by taskkill on the close path and shown as
        "MP Gui could not start". Every helper must pin stdin to DEVNULL.
        """
        session = (ROOT / "scripts" / "liquid_visualizer_session.py").read_text(
            encoding="utf-8", errors="replace"
        )
        quiet = session.split("def _quiet_kwargs", 1)[1].split(
            "\ndef ", 1
        )[0]
        self.assertIn("stdin", quiet)
        self.assertIn("subprocess.DEVNULL", quiet)

        limit = (ROOT / "scripts" / "mp_instance_limit.py").read_text(
            encoding="utf-8", errors="replace"
        )
        block = limit.split("def _proc_table_from_windows", 1)[1].split(
            "\ndef ", 1
        )[0]
        self.assertIn("stdin=subprocess.DEVNULL", block)

        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(
            encoding="utf-8", errors="replace"
        )
        scan = host.split("def ensure_random_visualizer_started", 1)[1].split(
            "\n    vis_script", 1
        )[0]
        self.assertIn("stdin=subprocess.DEVNULL", scan)

    def test_exit_video_hides_the_bash_helper(self):
        source = (ROOT / "scripts" / "exit_video.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn("_NO_WINDOW_FLAGS", source)
        self.assertIn("creationflags=_NO_WINDOW_FLAGS", source)

    def test_companion_phone_polls_hide_ffmpeg_and_ffprobe(self):
        source = (ROOT / "scripts" / "mix_web_companion.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn("def _quiet_subprocess_kwargs", source)
        for name in ("def _decode_stream_window", "def _ffprobe_duration"):
            block = source.split(name, 1)[1].split("\ndef ", 1)[0]
            self.assertIn("_quiet_subprocess_kwargs()", block)

    def test_launch_pad_process_table_hides_ps(self):
        source = (ROOT / "scripts" / "mp_system_tray.py").read_text(
            encoding="utf-8", errors="replace"
        )
        block = source.split("def _read_proc_table_ps", 1)[1].split("\ndef ", 1)[0]
        self.assertIn("0x08000000", block)


if __name__ == "__main__":
    unittest.main()
