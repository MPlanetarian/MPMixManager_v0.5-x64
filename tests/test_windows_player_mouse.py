#!/usr/bin/env python3
"""Windows console clicks become the SGR presses the player already handles.

Favorites, Visualization and Bass Boost are drawn as text chips. A click on
them only arrives as an SGR mouse sequence. On Windows the input loop used to
read msvcrt keys and never the console mouse records, so all three chips were
dead while their keyboard shortcuts still worked.
"""

import ctypes
import sys
import unittest
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))

import MP_Audio_Player as player


class TestWindowsMouseToSgr(unittest.TestCase):
    def test_input_record_matches_the_console_abi(self):
        self.assertEqual(ctypes.sizeof(player.WindowsConsoleInputRecord), 20)

    def test_left_press_is_one_based_and_window_relative(self):
        self.assertEqual(player.windows_mouse_to_sgr(0, 0, 1, 0), (0, 1, 1, b"M"))
        # Buffer cell (4, 9) in a window whose origin is (2, 3).
        self.assertEqual(
            player.windows_mouse_to_sgr(4, 9, 1, 0, left=2, top=3),
            (0, 3, 7, b"M"),
        )

    def test_shift_click_sets_the_bit_the_playlist_allows(self):
        self.assertEqual(
            player.windows_mouse_to_sgr(0, 0, 1, 0, control_key=0x0010),
            (4, 1, 1, b"M"),
        )

    def test_double_click_is_still_a_press(self):
        self.assertEqual(player.windows_mouse_to_sgr(1, 1, 1, 2), (0, 2, 2, b"M"))

    def test_release_and_drag_use_the_existing_kinds(self):
        self.assertEqual(player.windows_mouse_to_sgr(0, 0, 0, 0), (0, 1, 1, b"m"))
        self.assertEqual(player.windows_mouse_to_sgr(5, 6, 1, 1), (32, 6, 7, b"M"))
        self.assertEqual(
            player.windows_mouse_to_sgr(5, 6, 1, 1, control_key=0x0010),
            (36, 6, 7, b"M"),
        )

    def test_hover_wheel_and_right_click_are_ignored(self):
        self.assertIsNone(player.windows_mouse_to_sgr(3, 3, 0, 1))
        self.assertIsNone(player.windows_mouse_to_sgr(3, 3, 0, 4))
        self.assertIsNone(player.windows_mouse_to_sgr(3, 3, 2, 0))

    def test_input_loop_drains_mouse_records_before_getch(self):
        text = (BASE_DIR / "MP_Audio_Player.py").read_text(encoding="utf-8")
        start = text.index("def _input_loop(self):")
        body = text[start:text.index("\n    def _process_key(self, data: bytes):", start)]
        win = body[body.index('if sys.platform == "win32":'):]
        self.assertLess(win.find("_win_drain_mouse"), win.find("msvcrt.kbhit()"))
        self.assertIn("_win_arm_mouse_input()", win)
        self.assertLess(win.find("_win_restore_mouse_input(mouse)"), win.rfind("return"))


if __name__ == "__main__":
    unittest.main()
