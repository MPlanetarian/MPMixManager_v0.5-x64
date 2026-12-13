#!/usr/bin/env python3
"""The retired themes stay retired.

Dreamworlds Liquid, Blood Moon, Dracula, Gruvbox, Cyberpunk, The Matrix and
Nord were removed: every renderer, the C cycle, the theme picker, the btop
map, the Web Companion, the DJ monitor and the tracklist viewer dropped them
together. This module is the tombstone. It fails if any of them quietly comes
back into a theme table, a picker row or a shipped palette, and it proves the
old names still resolve to a surviving theme instead of painting nothing.

It replaces the per-theme modules (test_blood_moon_theme and friends), so a
future deletion has one obvious place to update.
"""

import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

MGR_SH = ROOT / "scripts" / "Mix_Archive_Manager.sh"

RETIRED = (
    "dreamworlds_liquid",
    "blood_moon",
    "dracula",
    "nord",
    "matrix",
    "gruvbox",
    "cyberpunk",
)

# The one surviving theme each retired id should land on when a stale config
# file or an old shortcut still names it. `set_theme_colors` has no alias rows
# for them any more, so the palette's catch-all decides; these are the values
# that catch-all publishes today.
FALLBACK = {theme: "dynamic_rainbow_liquid_glass" for theme in RETIRED}


def _bash(script: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, cwd=str(ROOT)
    )


class TestRetiredThemes(unittest.TestCase):
    def test_shared_palette_no_longer_carries_them(self):
        from mp_theme_palette import THEME_COLORS, THEME_LABELS

        for theme in RETIRED:
            self.assertNotIn(theme, THEME_COLORS, theme)
            self.assertNotIn(theme, THEME_LABELS, theme)

    def test_player_no_longer_offers_them(self):
        import MP_Audio_Player as player

        for theme in RETIRED:
            self.assertNotIn(theme, player.EqualizerVisualizer.THEMES, theme)
            self.assertNotIn(theme, player.EqualizerVisualizer.THEME_NAMES, theme)

    def test_web_companion_no_longer_offers_them(self):
        import mix_web_companion as companion

        for theme in RETIRED:
            self.assertNotIn(theme, companion.THEMES, theme)

    def test_manager_palette_falls_back(self):
        script = f"""
        set -e
        eval "$(awk '/^set_theme_colors\\(\\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR_SH}")"
        for theme in {' '.join(RETIRED)}; do
            set_theme_colors "$theme"
            printf '%s=%s\\n' "$theme" "$CURRENT_THEME"
        done
        """
        res = _bash(script)
        self.assertEqual(res.returncode, 0, res.stderr)
        seen = dict(line.split("=", 1) for line in res.stdout.strip().splitlines())
        self.assertEqual(seen, FALLBACK)

    def test_manager_picker_has_no_rows_for_them(self):
        text = MGR_SH.read_text(encoding="utf-8")
        for theme in RETIRED:
            self.assertNotIn(f'save_theme "{theme}"', text, theme)

    def test_cycle_skips_them(self):
        text = MGR_SH.read_text(encoding="utf-8")
        start = text.index("cycle_menu_theme() {")
        fn = text[start:text.index("_sync_btop_theme()", start)]
        cycle = re.search(r"local -a _cycle=\((.*?)\)", fn, re.S)
        self.assertIsNotNone(cycle)
        members = cycle.group(1).split()
        for theme in RETIRED:
            self.assertNotIn(theme, members, theme)
        self.assertIn("dreamworlds_ultra", members)
        self.assertIn("apple_macos_x_classic", members)

    def test_btop_file_for_blood_moon_is_gone(self):
        self.assertFalse(
            (ROOT / "themes" / "Blood_Moon_MP_Mix_Manager.theme").exists()
        )


if __name__ == "__main__":
    unittest.main()
