#!/usr/bin/env python3
"""Stream of Frequency is a dark console: its body text must be white."""

import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

import MP_Audio_Player as player  # noqa: E402

MGR = ROOT / "scripts" / "Mix_Archive_Manager.sh"


class StreamInkTests(unittest.TestCase):
    def test_console_body_ink_is_white_on_the_dark_field(self):
        ink = player.theme_console_body_ansi("stream_of_frequency")
        self.assertIn("255;255;255", ink)
        self.assertFalse(player.theme_has_light_console("stream_of_frequency"))

    def test_special_edition_label_is_the_same_theme(self):
        from mp_theme_palette import normalize_theme_name

        for label in (
            "Stream of Frequency [Special Edition]",
            "stream_of_frequency_special_edition",
            "Stream of Frequency Special Edition",
        ):
            self.assertEqual(normalize_theme_name(label), "stream_of_frequency")

    def test_unselected_playlist_rows_are_white(self):
        import contextlib
        import io
        from unittest import mock
        from tests.test_player_arrow_navigation import _render_ui, NAMES

        ui = _render_ui()
        ui.visualizer = player.EqualizerVisualizer(default_theme="stream_of_frequency")
        ui._fit_console = False
        out = io.StringIO()
        with mock.patch.object(player, "_win_visible_size", return_value=(120, 40)), \
             contextlib.redirect_stdout(out):
            ui._draw_frame()
        text = out.getvalue()
        self.assertIn("255;255;255", text)
        # Row 2 is not the playing/selected row, so it must use white ink.
        for line in text.splitlines():
            if NAMES[2] in line:
                self.assertIn("255;255;255", line)
                break
        else:
            self.fail(f"{NAMES[2]} row was not painted")

    def test_manager_stream_menu_ink_is_white(self):
        script = f"""
        set -e
        eval "$(awk '/^set_theme_colors\\(\\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR}")"
        set_theme_colors stream_of_frequency
        printf '%s;%s;%s\\n' "$MENU_INK_R" "$MENU_INK_G" "$MENU_INK_B"
        """
        res = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "255;255;255")


if __name__ == "__main__":
    unittest.main()
