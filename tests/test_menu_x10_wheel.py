#!/usr/bin/env python3
"""A mouse wheel must not type letters into the menu.

Windows Terminal falls back to X10 mouse reports (ESC [ M plus three raw
bytes) when SGR tracking does not survive the alternate-screen paint. A
wheel-down is the byte for "a", and the column byte is often "q". The menu
used to read those leftover bytes as typed keys, so scrolling down could
type q and exit the manager.

The decoder has to turn that report into one MOUSE event and leave a real
q that follows it as a keypress.
"""

import subprocess
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
MGR = ROOT / "scripts" / "Mix_Archive_Manager.sh"

PREAMBLE = r"""
source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
_resize_pending() { return 1; }
_gamepad_take() { return 1; }
"""


def _bash(body: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", PREAMBLE + body],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=120,
    )


def _extract(name: str, text: str) -> str:
    """Pull a nested function out so a test can call it at top level.

    These helpers are indented inside the menu, and their closing brace is
    the next line that is only ``}``. Counting raw braces would trip on
    ``${...}`` expansions.
    """
    lines = text.splitlines()
    start = next(
        (i for i, line in enumerate(lines) if line.startswith(f"{name}() {{")),
        None,
    )
    if start is None:
        raise AssertionError(f"{name}() not found")
    for end in range(start + 1, len(lines)):
        if lines[end] == "}":
            return "\n".join(lines[start:end + 1]) + "\n"
    raise AssertionError(f"{name}() is unclosed")


class TestX10WheelDoesNotType(unittest.TestCase):
    def test_wheel_down_at_column_81_is_one_mouse_event(self):
        """The live failure: button 'a', column 'q', row '*'."""
        res = _bash(
            r"""
            _nav_pending=$'\033[M\141\161\052'
            key=""
            read_nav_key key
            printf 'KEY=%s\n' "$key"
            printf 'PENDING=%s\n' "${#_nav_pending}"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("KEY=MOUSE:65:81:10", res.stdout)
        self.assertIn("PENDING=0", res.stdout)
        self.assertNotIn("CHAR:", res.stdout)

    def test_a_real_q_after_the_wheel_is_still_a_key(self):
        res = _bash(
            r"""
            _nav_pending=$'\033[M\141\161\052q'
            key=""
            read_nav_key key
            printf 'KEY1=%s\n' "$key"
            key=""
            read_nav_key key
            printf 'KEY2=%s\n' "$key"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("KEY1=MOUSE:65:81:10", res.stdout)
        self.assertIn("KEY2=CHAR:q", res.stdout)

    def test_sgr_wheel_still_parses(self):
        res = _bash(
            r"""
            _nav_pending=$'\033[<65;81;10M'
            key=""
            read_nav_key key
            printf 'KEY=%s\n' "$key"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("KEY=MOUSE:65:81:10", res.stdout)

    def test_wide_column_is_a_byte_not_a_character(self):
        """Column 200 is byte 232. A UTF-8 read must not eat the row byte."""
        res = _bash(
            r"""
            _nav_pending=$'\033[M\141\350\052'
            key=""
            read_nav_key key
            printf 'KEY=%s\n' "$key"
            printf 'PENDING=%s\n' "${#_nav_pending}"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("KEY=MOUSE:65:200:10", res.stdout)
        self.assertIn("PENDING=0", res.stdout)

    def test_x10_release_is_not_typed(self):
        res = _bash(
            r"""
            _nav_pending=$'\033[M\043\052\045'
            key=""
            read_nav_key key
            printf 'KEY=%s\n' "$key"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("KEY=MOUSE_RELEASE", res.stdout)
        self.assertNotIn("CHAR:", res.stdout)

    def test_modified_wheel_moves_the_highlight(self):
        """Shift adds 4, so wheel-down is button 69, not 65.

        The handler is nested inside the menu, so it is defined here at top
        level from the script text and then called.
        """
        text = MGR.read_text(encoding="utf-8")
        res = _bash(
            _extract("_menu_nudge_selection", text)
            + "\n"
            + _extract("_menu_handle_mouse", text)
            + r"""
            total_opts=3
            cur_idx=0
            typed_buffer="a"
            _opts_ref=("1|A|" "SECTION|S|" "2|B|")
            _menu_handle_mouse "MOUSE:69:10:4"
            printf 'IDX=%s\n' "$cur_idx"
            printf 'BUF=[%s]\n' "$typed_buffer"
            printf 'SEL=%s\n' "${_MENU_MOUSE_SELECTED:-0}"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("IDX=2", res.stdout)
        self.assertIn("BUF=[]", res.stdout)
        self.assertIn("SEL=1", res.stdout)

    def test_tracking_is_sent_again_after_the_theme_paint(self):
        text = MGR.read_text(encoding="utf-8")
        self.assertEqual(
            text.count(
                "_apply_cli_theme_background; _nav_mouse_apply;"
            ),
            2,
        )
        enable = text.split("_nav_mouse_enable() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("1006h", enable)
        self.assertIn("1007h", enable)
        disable = text.split("_nav_mouse_disable() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("1007l", disable)


if __name__ == "__main__":
    unittest.main()
