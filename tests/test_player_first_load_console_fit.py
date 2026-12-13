#!/usr/bin/env python3
"""The first Play DJ Mixes paints the real terminal grid, not the old buffer.

The manager can finish stretching its window between the menu paint and the
player's first frame. Windows then reports an old 80x24 console buffer (or a
mixed grid) while the terminal is already much larger. The player painted that
short frame, the top of it scrolled out of view, and the remaining rows sat in
a blank window. These tests pin the launch grid hand-off and the size-change
clear that fixes the first load.
"""

import io
import os
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

import MP_Audio_Player as player  # noqa: E402


class ManagerGridTests(unittest.TestCase):
    def setUp(self):
        player._MANAGER_GRID_SEEN_AT = None

    def tearDown(self):
        player._MANAGER_GRID_SEEN_AT = None

    def test_a_stretched_manager_grid_beats_the_stale_console(self):
        with mock.patch.object(player, "_win_console_grid_size", return_value=(80, 24)), \
             mock.patch.dict(os.environ, {"MP_TERM_COLS": "156", "MP_TERM_LINES": "47"}):
            self.assertEqual(player._win_visible_size(), (156, 47))

    def test_a_wider_console_is_not_shrunk_by_an_old_manager_grid(self):
        with mock.patch.object(player, "_win_console_grid_size", return_value=(200, 60)), \
             mock.patch.dict(os.environ, {"MP_TERM_COLS": "156", "MP_TERM_LINES": "47"}):
            self.assertEqual(player._win_visible_size(), (200, 60))

    def test_the_launch_grid_is_ignored_after_the_first_frames(self):
        clock = {"now": 100.0}
        with mock.patch.object(player, "_win_console_grid_size", return_value=(100, 30)), \
             mock.patch.dict(os.environ, {"MP_TERM_COLS": "156", "MP_TERM_LINES": "47"}), \
             mock.patch.object(player.time, "monotonic", side_effect=lambda: clock["now"]):
            self.assertEqual(player._win_visible_size(), (156, 47))
            clock["now"] = 106.0
            self.assertEqual(player._win_visible_size(), (100, 30))

    def test_missing_or_invalid_launch_values_are_ignored(self):
        with mock.patch.object(player, "_win_console_grid_size", return_value=None), \
             mock.patch.dict(os.environ, {"MP_TERM_COLS": "0", "MP_TERM_LINES": "47"}):
            self.assertEqual(player._win_visible_size((80, 24)), (80, 24))


class FrameClearTests(unittest.TestCase):
    def setUp(self):
        player._LAST_PRESENT_SIZE = None
        player._LIQUID_FRAME_CACHE = None
        player._LIQUID_FRAME_SIZE = None

    def tearDown(self):
        player._LAST_PRESENT_SIZE = None
        player._LIQUID_FRAME_CACHE = None
        player._LIQUID_FRAME_SIZE = None

    def test_a_size_change_clears_the_old_frame(self):
        os.environ.pop("MP_LIQUID_GLASS", None)
        with mock.patch.object(player, "_tty_resized", return_value=False):
            # The first paint intentionally clears too. Paint twice so the
            # same-size repeat can prove the clear is tied to the change.
            player._present_frame(["first"], 80, 24)
            same = io.StringIO()
            with redirect_stdout(same):
                player._present_frame(["first"], 80, 24)
            changed = io.StringIO()
            with redirect_stdout(changed):
                player._present_frame(["second"], 156, 47)
        self.assertNotIn("\033[2J", same.getvalue())
        self.assertIn("\033[2J", changed.getvalue())

    def test_the_live_loop_owns_console_fitting(self):
        source = (ROOT / "scripts" / "MP_Audio_Player.py").read_text(encoding="utf-8")
        self.assertIn("self._fit_console = True", source)
        self.assertIn("getattr(self, \"_fit_console\", False)", source)
        self.assertIn("and _win_fit_frame_console(w, h)", source)
        self.assertIn("def _win_fit_frame_console", source)


class ManagerLaunchTests(unittest.TestCase):
    def test_the_manager_passes_its_painted_grid(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = text.index("_run_mp_audio_player() {")
        body = text[start:text.index("\n}", start) + 2]
        self.assertIn("update_terminal_geometry 1", body)
        self.assertIn("MP_TERM_COLS", body)
        self.assertIn("MP_TERM_LINES", body)
        self.assertIn('"${grid_env[@]}"', body)

    def test_the_manager_prewarms_the_archive_before_option_1(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = text.index("_prewarm_mix_archive_cache() {")
        body = text[start:text.index("\n}", start) + 2]
        self.assertIn("--list-mixes", body)
        self.assertIn("disown", body)
        self.assertIn("_prewarm_mix_archive_cache\n_STOP_AUDIO_ON_EXIT=1", text)


if __name__ == "__main__":
    unittest.main()
