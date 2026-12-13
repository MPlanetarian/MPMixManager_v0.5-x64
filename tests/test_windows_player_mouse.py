#!/usr/bin/env python3
"""Windows console clicks become the SGR presses the player already handles.

Favorites, Visualization and Bass Boost are drawn as text chips. A click on
them only arrives as an SGR mouse sequence. On Windows the input loop used to
read msvcrt keys and never the console mouse records, so all three chips were
dead while their keyboard shortcuts still worked.

The Liquid Player console is a layered color-key window. Conhost often never
queues a mouse record for it, and the glass host's later restyle puts Quick
Edit back. The input loop re-arms mouse mode every pass and, for that window
only, polls the cursor. A polled list replaces drained records.
"""

import ctypes
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))
sys.path.insert(0, str(BASE_DIR / "scripts"))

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
        text = (BASE_DIR / "scripts" / "MP_Audio_Player.py").read_text(encoding="utf-8")
        start = text.index("def _input_loop(self):")
        body = text[start:text.index("\n    def _process_key(self, data: bytes):", start)]
        win = body[body.index('if sys.platform == "win32":'):]
        self.assertLess(win.find("_win_drain_mouse"), win.find("msvcrt.kbhit()"))
        self.assertIn("_win_arm_mouse_input()", win)
        self.assertLess(win.find("_win_ensure_mouse_input(mouse)"), win.find("_win_drain_mouse"))
        self.assertLess(win.find("_win_restore_mouse_input(mouse)"), win.rfind("return"))

    def test_input_loop_prefers_the_glass_pointer_over_drained_records(self):
        text = (BASE_DIR / "scripts" / "MP_Audio_Player.py").read_text(encoding="utf-8")
        start = text.index("def _input_loop(self):")
        body = text[start:text.index("\n    def _process_key(self, data: bytes):", start)]
        win = body[body.index('if sys.platform == "win32":'):]
        drain_at = win.find("_win_drain_mouse")
        poll_at = win.find("_win_glass_pointer_events(pointer)")
        replace_at = win.find("if polled is not None:")
        assign_at = win.find("events = polled")
        dispatch_at = win.find("self._on_mouse_sgr")
        self.assertGreaterEqual(drain_at, 0)
        self.assertLess(drain_at, poll_at)
        self.assertLess(poll_at, replace_at)
        self.assertLess(replace_at, assign_at)
        self.assertLess(assign_at, dispatch_at)

    def test_mouse_mode_clears_quick_edit_and_keeps_other_bits(self):
        self.assertEqual(player._win_mouse_mode(0x40), 0x10 | 0x80)
        self.assertEqual(
            player._win_mouse_mode(0x01 | 0x40 | 0x0200),
            0x01 | 0x10 | 0x80 | 0x0200,
        )
        self.assertEqual(player._win_mouse_mode(0x01 | 0x10 | 0x80), 0x01 | 0x10 | 0x80)

    def test_console_cell_is_window_relative(self):
        # 800x400 client at screen (100, 50), 80x20 cells.
        origin = (100, 50, 800, 400, 80, 20)
        self.assertEqual(player.console_cell_at(100, 50, *origin), (1, 1))
        self.assertEqual(player.console_cell_at(110, 70, *origin), (2, 2))
        self.assertEqual(player.console_cell_at(899, 449, *origin), (80, 20))
        self.assertIsNone(player.console_cell_at(99, 50, *origin))
        self.assertIsNone(player.console_cell_at(900, 449, *origin))
        self.assertIsNone(player.console_cell_at(100, 50, 100, 50, 0, 400, 80, 20))

    def test_glass_pointer_edges_match_the_chip_handler(self):
        self.assertEqual(
            player.glass_pointer_step(True, (12, 15), False, None),
            [(0, 12, 15, b"M")],
        )
        self.assertEqual(
            player.glass_pointer_step(True, (12, 15), False, None, shift=True),
            [(4, 12, 15, b"M")],
        )
        self.assertEqual(
            player.glass_pointer_step(True, (13, 15), True, (12, 15), shift=True),
            [(36, 13, 15, b"M")],
        )
        self.assertEqual(player.glass_pointer_step(True, (13, 15), True, (13, 15)), [])
        self.assertEqual(player.glass_pointer_step(True, None, False, None), [])
        self.assertEqual(
            player.glass_pointer_step(False, None, True, (13, 15)),
            [(0, 13, 15, b"m")],
        )

    def test_first_glass_poll_is_not_a_click(self):
        pointer = {}
        self.assertEqual(player.glass_pointer_events(True, (8, 15), pointer), [])
        self.assertTrue(pointer["seen"])
        self.assertTrue(pointer["down"])
        self.assertEqual(player.glass_pointer_events(True, (8, 15), pointer), [])
        self.assertEqual(
            player.glass_pointer_events(False, None, pointer),
            [(0, 8, 15, b"m")],
        )
        pointer = {}
        self.assertEqual(player.glass_pointer_events(False, None, pointer), [])
        self.assertEqual(
            player.glass_pointer_events(True, (4, 9), pointer, shift=True),
            [(4, 4, 9, b"M")],
        )

    def test_glass_poll_is_off_unless_the_player_is_glass(self):
        for value in ("", "0"):
            with patch.dict(os.environ, {"MP_LIQUID_GLASS": value}):
                self.assertIsNone(player._win_glass_pointer_events({}))


if __name__ == "__main__":
    unittest.main()
