#!/usr/bin/env python3
"""Apple MacOS X Classic Liquid Glass (M): the Golden Gate window on the CLI.

The pane is the lit Aqua pinstripe, the rows are Apple graphite, and the
selection is one Aqua gel bar with white text. The title bar carries the
three traffic lights. It does not use the pink/blue/orange/grey rotation.
"""

import os
import re
import subprocess
import sys
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

MGR_SH = ROOT / "scripts" / "Mix_Archive_Manager.sh"
THEME_FILE = ROOT / "themes" / "Apple_MacOS_X_Classic_Liquid_Glass_M_MP_Mix_Manager.theme"
LABEL = "Apple MacOS X Classic Liquid Glass (M)"
THEME = "apple_macos_x_classic"

PANE = (228, 238, 248)       # #e4eef8 lit pinstripe
INK = (29, 29, 31)           # #1d1d1f Apple label
NUM = (0, 79, 158)           # #004f9e deep Aqua
GEL = (26, 100, 196)         # #1a64c4 Aqua list selection
AQUA = ((26, 100, 196), (186, 220, 255), (228, 238, 248))

ALIASES = (
    "apple_macos_x_classic",
    "apple macos x classic",
    "apple macos x classic liquid glass",
    "apple macos x classic liquid glass (m)",
    "macos_x_classic",
    "macos x classic",
    "golden_gate",
    "golden gate",
    "golden gate desktop",
)

ANSI = re.compile(r"\033\[[0-9;]*m")


def _bash(script: str) -> subprocess.CompletedProcess:
    env = os.environ.copy()
    if sys.platform == "win32":
        # Git Bash in the C locale counts UTF-8 bytes, and the Windows
        # text decoder is cp1252, which rejects the box-drawing bytes.
        env["LANG"] = "C.UTF-8"
        env["LC_ALL"] = "C.UTF-8"
    return subprocess.run(
        [BASH, "-c", script],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        cwd=str(ROOT),
        env=env,
    )


def _luminance(rgb):
    def channel(value):
        value = value / 255
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

    red, green, blue = rgb
    return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)


def _contrast(fore, back):
    hi, lo = sorted((_luminance(fore), _luminance(back)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


class TestAppleMacosClassicTheme(unittest.TestCase):
    def test_player_theme_list(self):
        import MP_Audio_Player as player

        eq = player.EqualizerVisualizer()
        self.assertIn(THEME, eq.THEMES)
        self.assertEqual(eq.THEMES[-1], THEME)
        eq.set_theme(THEME)
        self.assertEqual(eq.get_theme_display_name(), LABEL)
        eq.set_theme("golden gate")
        self.assertEqual(eq.theme, THEME)
        bar, fg = player._selection_bar_ansi(THEME)
        self.assertEqual(player._rgb_from_ansi(bar), GEL)
        self.assertIn("255;255;255", fg)

    def test_shared_palette_is_the_golden_gate_window(self):
        from mp_theme_palette import (
            THEME_BACKGROUNDS,
            THEME_COLORS,
            THEME_LABELS,
            normalize_theme_name,
        )

        self.assertEqual(THEME_COLORS[THEME], AQUA)
        self.assertEqual(THEME_BACKGROUNDS[THEME], PANE)
        self.assertEqual(THEME_LABELS[THEME], LABEL)
        others = {rgb for name, rgb in THEME_BACKGROUNDS.items() if name != THEME}
        self.assertNotIn(PANE, others)
        for alias in ALIASES:
            self.assertEqual(normalize_theme_name(alias), THEME, alias)

    def test_glass_body_ink_is_graphite(self):
        from liquid_glass_opengl import theme_text_rgb

        self.assertEqual(theme_text_rgb(THEME), INK)
        self.assertEqual(theme_text_rgb("golden gate"), INK)

    def test_manager_publishes_the_window_colours(self):
        script = f"""
        set -e
        eval "$(awk '/^set_theme_colors\\(\\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR_SH}")"
        set_theme_colors apple_macos_x_classic
        printf '%s\\t%s;%s;%s\\t%s;%s;%s\\t%s;%s;%s\\t%s;%s;%s\\n' \
            "$CURRENT_THEME" \
            "$MENU_NUM_R" "$MENU_NUM_G" "$MENU_NUM_B" \
            "$THEME_BG_R" "$THEME_BG_G" "$THEME_BG_B" \
            "$SEL_BAR_R" "$SEL_BAR_G" "$SEL_BAR_B" \
            "$MENU_INK_R" "$MENU_INK_G" "$MENU_INK_B"
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        theme, num, bg, bar, ink = res.stdout.strip().split("\t")
        self.assertEqual(theme, THEME)
        self.assertEqual(tuple(int(v) for v in num.split(";")), NUM)
        self.assertEqual(tuple(int(v) for v in bg.split(";")), PANE)
        self.assertEqual(tuple(int(v) for v in bar.split(";")), GEL)
        self.assertEqual(tuple(int(v) for v in ink.split(";")), INK)
        self.assertGreaterEqual(_contrast(INK, PANE), 4.5)
        self.assertGreaterEqual(_contrast(NUM, PANE), 4.5)
        self.assertGreaterEqual(_contrast((255, 255, 255), GEL), 4.5)

    def test_menu_row_is_graphite_on_the_pinstripe(self):
        script = f"""
        set -e
        eval "$(awk '/^set_theme_colors\\(\\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR_SH}")"
        eval "$(sed -n '/^_fit_menu_extra() {{/,/^}}/p' "{MGR_SH}")"
        eval "$(sed -n '/^_menu_line_plain() {{/,/^}}/p' "{MGR_SH}")"
        set_theme_colors apple_macos_x_classic
        declare -a opts=('7|Convert to FLAC|24-bit / 96 kHz')
        declare -n _opts_ref=opts
        box_w=74
        line=""
        _menu_line_plain 0 line
        printf '%s\\n' "$line"
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        line = res.stdout.strip()
        self.assertIn("38;2;29;29;31", line)
        self.assertLess(line.find("38;2;29;29;31"), line.find("Convert to FLAC"))
        for marker in ("48;2;", "48;5;"):
            self.assertNotIn(marker, line, marker)

    def test_selection_is_one_aqua_bar(self):
        """A Mac list selection does not rotate pink, cyan, orange and grey."""
        script = f"""
        set -e
        eval "$(sed -n '/^highlight_menu_line() {{/,/^}}/p' "{MGR_SH}")"
        CURRENT_THEME=apple_macos_x_classic
        for idx in 0 1 2 3; do
            out=""
            highlight_menu_line "1" "Row" "" "$idx" out 74 100
            printf '%s\\n' "$out"
        done
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        fills = []
        for line in res.stdout.splitlines():
            self.assertIn("38;2;255;255;255", line)
            self.assertNotIn("48;2;247;37;133", line)
            fills.append(line.split("48;2;", 1)[1].split("m", 1)[0])
        self.assertEqual(fills, ["26;100;196"] * 4)

    def test_title_bar_keeps_the_traffic_lights_and_its_width(self):
        script = f"""
        set -e
        eval "$(sed -n '/^_macos_classic_title_fill() {{/,/^}}/p' "{MGR_SH}")"
        fill="$(_macos_classic_title_fill 20 "MP Mix Archive Manager" "   " $'\\033[0m')"
        printf '%s\\n' "$fill"
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        fill = res.stdout.strip("\n")
        self.assertIn("38;2;255;95;87", fill)
        self.assertIn("38;2;254;188;46", fill)
        self.assertIn("38;2;40;202;64", fill)
        self.assertIn("38;2;29;29;31", fill)
        visible = ANSI.sub("", fill)
        self.assertIn("● ● ●", visible)
        self.assertEqual(len(visible), 20 + len("MP Mix Archive Manager") + 3)

    def test_manager_picker_offers_the_theme(self):
        text = MGR_SH.read_text(encoding="utf-8")
        self.assertIn("24|Apple MacOS X Classic Liquid Glass (M)|", text)
        self.assertIn('save_theme "apple_macos_x_classic"', text)
        self.assertIn("apple_macos_x_classic)          m24=", text)

    def test_cycling_wraps_after_the_theme(self):
        text = MGR_SH.read_text(encoding="utf-8")
        start = text.index("cycle_menu_theme() {")
        fn = text[start:text.index("_sync_btop_theme()", start)]
        script = fn + """
        save_theme() { printf '%s\\n' "$1"; }
        CURRENT_THEME=ms_windows_95_gui
        cycle_menu_theme
        CURRENT_THEME=apple_macos_x_classic
        cycle_menu_theme
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.splitlines(), [THEME, "stream_of_frequency"])

    def test_btop_palette_ships_with_the_theme(self):
        self.assertTrue(THEME_FILE.is_file())
        text = THEME_FILE.read_text(encoding="utf-8")
        self.assertIn('theme[main_bg]="#e4eef8"', text)
        self.assertIn('theme[main_fg]="#1d1d1f"', text)
        self.assertIn('theme[title]="#1a64c4"', text)
        self.assertIn('theme[selected_bg]="#1a64c4"', text)
        self.assertIn('theme[selected_fg]="#ffffff"', text)
        manager = MGR_SH.read_text(encoding="utf-8")
        self.assertRegex(
            manager,
            r"apple_macos_x_classic\)\s+tn=\"Apple_MacOS_X_Classic_Liquid_Glass_M_MP_Mix_Manager\"",
        )

    def test_web_companion_and_dj_monitor_and_tracklist(self):
        import dj_monitor as tm
        import mix_web_companion as mwc

        self.assertIn(THEME, mwc.THEMES)
        palette = mwc.THEMES[THEME]
        self.assertEqual(palette["name"], LABEL)
        self.assertEqual(palette["text_main"], "#1d1d1f")
        self.assertEqual(palette["accent_primary"], "#1a64c4")
        self.assertIn("0.90", palette["card_bg"])
        self.assertEqual(mwc.THEME_ALIASES.get("golden gate"), THEME)

        self.assertIn(THEME, tm.THEMES)
        self.assertEqual(tm.THEMES[THEME][0], LABEL)
        self.assertEqual(tm.THEMES[THEME][2], "#1a64c4")
        self.assertEqual(tm.resolve_theme_id("golden gate"), THEME)

        tracklist = (ROOT / "scripts" / "view_tracklist_console.sh").read_text(encoding="utf-8")
        self.assertIn('"apple_macos_x_classic"', tracklist)
        self.assertIn(LABEL, tracklist)


if __name__ == "__main__":
    unittest.main()
