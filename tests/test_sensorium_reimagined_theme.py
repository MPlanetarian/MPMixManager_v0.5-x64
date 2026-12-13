#!/usr/bin/env python3
"""The Sensorium Interface Reimagined theme stays readable, then changes slowly."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

MGR = ROOT / "scripts" / "Mix_Archive_Manager.sh"
NAME = "MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)"


class TestSensoriumReimaginedTheme(unittest.TestCase):
    def test_every_stop_is_readable(self):
        from sensorium_reimagined import STOPS, contrast_ratio

        self.assertEqual(STOPS[0][0], "Pearl Paper")
        self.assertEqual(STOPS[0][1], (244, 232, 220))
        self.assertEqual(STOPS[0][2], (36, 18, 16))
        for label, bg, ink in STOPS:
            ratio = contrast_ratio(bg, ink)
            self.assertGreaterEqual(ratio, 4.5, f"{label} contrast {ratio:.2f}")

    def test_the_first_minute_stays_on_pearl(self):
        from sensorium_reimagined import HOLD_SECONDS, slot_at

        self.assertEqual(slot_at(1_000.0, 1_000.0), 0)
        self.assertEqual(slot_at(1_000.0 + HOLD_SECONDS - 1, 1_000.0), 0)
        self.assertEqual(slot_at(1_000.0 + HOLD_SECONDS, 1_000.0), 1)

    def test_the_colour_clock_is_persisted_for_every_window(self):
        from unittest import mock
        import sensorium_reimagined as theme

        with tempfile.TemporaryDirectory() as tmp:
            epoch = Path(tmp) / "sensorium_epoch"
            with mock.patch.object(theme, "_epoch_path", return_value=epoch):
                first = theme.read_epoch(1_000.0)
                self.assertTrue(epoch.is_file())
                # A later window must read the same clock, not reset to now.
                self.assertEqual(theme.read_epoch(1_500.0), first)
                self.assertEqual(theme.slot_at(1_500.0, theme.read_epoch(1_500.0)), 2)

    def test_manager_resumes_the_same_persisted_clock(self):
        text = MGR.read_text(encoding="utf-8")
        load = text.split("load_theme() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("sensorium_epoch", load)
        self.assertIn("_SENSORIUM_EPOCH", load)

    def test_manager_cycle_matches_the_player_and_offers_the_theme(self):
        import MP_Audio_Player as player

        text = MGR.read_text(encoding="utf-8")
        start = text.index("cycle_menu_theme() {")
        fn = text[start:text.index("_sync_btop_theme()", start)]
        listed = fn[fn.index("local -a _cycle=(") + len("local -a _cycle=("):]
        listed = listed[:listed.index(")")]
        self.assertEqual(listed.split(), list(player.EqualizerVisualizer.THEMES))
        self.assertEqual(
            player.EqualizerVisualizer.THEMES[
                player.EqualizerVisualizer.THEMES.index("sensorium") + 1
            ],
            "sensorium_reimagined",
        )
        self.assertEqual(
            player.EqualizerVisualizer.THEME_NAMES["sensorium_reimagined"],
            NAME,
        )
        self.assertEqual(
            player.EqualizerVisualizer.STYLE_NAMES["sensorium_reimagined_eq"],
            NAME,
        )
        self.assertIn("18|" + NAME, text)
        self.assertIn("FREE Bonus Art Item — Sensorium Interface Desktop Wallpaper", text)
        self.assertIn("Designed by MPlanetarian (Dreamworlds Productions)", text)
        self.assertIn("Hold the Sensorium Interface colour", text)

    def test_resting_pane_is_pearl_and_the_ink_is_charcoal(self):
        script = f"""
        set -e
        eval "$(awk '/^set_theme_colors\\(\\)/{{f=1}} f{{print}} f&&/^}}/{{exit}}' "{MGR}")"
        set_theme_colors sensorium_reimagined
        printf '%s\\t%s;%s;%s\\t%s;%s;%s\\n' \\
            "$CURRENT_THEME" \\
            "$THEME_BG_R" "$THEME_BG_G" "$THEME_BG_B" \\
            "$MENU_INK_R" "$MENU_INK_G" "$MENU_INK_B"
        """
        res = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stderr)
        theme, bg, ink = res.stdout.strip().split("\t")
        self.assertEqual(theme, "sensorium_reimagined")
        self.assertEqual(bg, "244;232;220")
        self.assertEqual(ink, "36;18;16")

    def test_web_companion_uses_the_same_name(self):
        from mix_web_companion import THEMES, normalize_theme_id

        palette = THEMES["sensorium_reimagined"]
        self.assertEqual(palette["name"], NAME)
        self.assertEqual(palette["bg"].lower(), "#f4e8dc")
        self.assertEqual(palette["text_main"].lower(), "#241210")
        self.assertEqual(
            normalize_theme_id("MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)"),
            "sensorium_reimagined",
        )
        page = (ROOT / "scripts" / "mix_web_companion.py").read_text(encoding="utf-8")
        self.assertIn("sensoriumDrift 480s", page)

    def test_wallpaper_helper_finds_the_cover(self):
        from sensorium_reimagined import CREDIT, apply_wallpaper, art_path

        art = art_path(ROOT)
        self.assertTrue(art.is_file(), art)
        self.assertIn("Dreamworlds Productions", CREDIT)
        self.assertTrue(str(apply_wallpaper(ROOT, dry_run=True)).endswith("sensorium_wallpaper.png"))


if __name__ == "__main__":
    unittest.main()
