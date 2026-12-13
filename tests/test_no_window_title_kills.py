#!/usr/bin/env python3
"""No MP teardown may kill a window by its title.

The player retitles its console "MP Audio Player" with OSC 0, and the player
runs inside the Mix Manager's own terminal. A Windows Terminal window takes
the title of its active tab, so the manager's window carried the player's
title too:

    taskkill /F /FI "WINDOWTITLE eq MP Audio Player*"

therefore matched the *manager* and closed the whole window. That is the
reported "MP Mix Manager closes when I use the menu".

Everything must stop the player by process id or command line instead.
"""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class NoWindowTitleKillsTest(unittest.TestCase):
    SOURCES = (
        "Mix_Archive_Manager.sh",
        "scripts/kill_all_mp_audio_players.sh",
        "scripts/mp_liquid_visualizer_vulkan.py",
    )

    def test_no_teardown_kills_a_window_by_title(self):
        """tasklist may *query* a title; nothing may *kill* by one.

        ``tasklist //FI "WINDOWTITLE eq ..."`` only reads the process list
        (the Open WebUI check does this), so it is harmless. ``taskkill`` is
        the dangerous one.
        """
        for name in self.SOURCES:
            text = (ROOT / name).read_text(encoding="utf-8", errors="replace")
            for line in text.splitlines():
                stripped = line.strip()
                if stripped.startswith("#"):
                    continue
                if "WINDOWTITLE" not in stripped:
                    continue
                self.assertNotIn(
                    "taskkill",
                    stripped.lower(),
                    f"{name} still kills a window by title: {stripped[:90]}",
                )

    def test_the_player_leaves_the_host_window_title_alone(self):
        """MP Gui embeds the player in its own console; it must not retitle it."""
        player = (ROOT / "scripts" / "MP_Audio_Player.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn("MP_KEEP_HOST_WINDOW_TITLE", player)
        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(
            encoding="utf-8", errors="replace"
        )
        self.assertIn('env["MP_KEEP_HOST_WINDOW_TITLE"] = "1"', host)

    def test_the_host_flag_stops_the_osc_but_not_a_normal_player(self):
        import io
        import os
        import sys

        sys.path.insert(0, str(ROOT))
        sys.path.insert(0, str(ROOT / "scripts"))
        import importlib

        amp = importlib.import_module("MP_Audio_Player")

        old = os.environ.get("MP_KEEP_HOST_WINDOW_TITLE")
        real_stdout = sys.stdout
        try:
            buffer = io.StringIO()
            sys.stdout = buffer
            amp._LAST_TERMINAL_TITLE = None
            os.environ["MP_KEEP_HOST_WINDOW_TITLE"] = "1"
            amp._set_terminal_title("MP Audio Player")
            self.assertEqual(buffer.getvalue(), "", "host title was overwritten")

            amp._LAST_TERMINAL_TITLE = None
            os.environ.pop("MP_KEEP_HOST_WINDOW_TITLE", None)
            amp._set_terminal_title("MP Audio Player")
            self.assertIn("MP Audio Player", buffer.getvalue(),
                          "a normal player must still retitle its own window")
        finally:
            sys.stdout = real_stdout
            if old is None:
                os.environ.pop("MP_KEEP_HOST_WINDOW_TITLE", None)
            else:
                os.environ["MP_KEEP_HOST_WINDOW_TITLE"] = old


if __name__ == "__main__":
    unittest.main()
