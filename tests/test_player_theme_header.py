#!/usr/bin/env python3
"""The console mix-archive banner names the theme that is actually active.

Dreamworlds Ultra keeps "Hot Purple & Traffic Light Edition". Pressing C used
to change the colours and leave that line where it was.
"""

import os
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

BASE_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BASE_DIR))
sys.path.insert(0, str(BASE_DIR / "scripts"))

import MP_Audio_Player as player


class TestConsoleMixHeader(unittest.TestCase):
    def test_ultra_keeps_the_shipped_edition_line(self):
        title, sub = player.console_mix_header("dreamworlds_ultra", "Dreamworlds Ultra")
        self.assertEqual(title, "✦ MP AUDIO PLAYER — DREAMWORLDS ULTRA AUDIO MODE ✦")
        self.assertEqual(sub, "Dreamworlds Productions  •  Hot Purple & Traffic Light Edition")

    def test_another_theme_replaces_the_ultra_label(self):
        title, sub = player.console_mix_header("sensorium", "Sensorium Interface")
        self.assertIn("SENSORIUM", title)
        self.assertNotIn("DREAMWORLDS ULTRA", title)
        self.assertIn("Sensorium Interface", sub)
        self.assertNotIn("Hot Purple", sub)


class TestDrawnBannerFollowsTheTheme(unittest.TestCase):
    def _ui(self):
        scanner = MagicMock()
        scanner.get_mixes.return_value = []
        scanner.base_dir = Path("/tmp/mix-archive")
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": ""}, clear=False):
            ui = player.TerminalPlayerUI(None, scanner, is_remote=True)
        ui._get_status = lambda: ui.cached_status
        ui.cached_status = {
            "title": "Trance Roots 2026.flac", "path": "/mixes/a.flac", "state": "stopped",
            "mode": "MIX_ARCHIVE", "position_fmt": "00:00", "duration_fmt": "03:00",
            "progress_pct": 0.0, "volume": 80, "muted": False, "pitch_percent": 0,
            "shuffle": False, "repeat": "all", "channels": 2, "sample_rate": 48000,
            "recording": False, "bluetooth_connected": False, "output_device": "Speakers",
            "queue_len": 0, "queue": [], "bass_mode": "Normal",
            "levels": [0.0] * 24, "peaks": [0.0] * 24,
            "levels_left": [0.0] * 24, "levels_right": [0.0] * 24,
            "peaks_left": [0.0] * 24, "peaks_right": [0.0] * 24,
            "rms_level": 0.0, "peak_db": -80.0,
        }
        ui.mode = "MIX_ARCHIVE"
        return ui

    def _draw(self, ui):
        captured = []
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": ""}, clear=False), \
             patch("MP_Audio_Player._present_frame", side_effect=lambda lines, w, h: captured.extend(lines)), \
             patch("MP_Audio_Player._win_visible_size", return_value=(120, 40)), \
             patch("sys.stdout.write"), patch("sys.stdout.flush"):
            ui._draw_frame()
        return "\n".join(captured)

    def test_the_banner_follows_the_active_theme(self):
        ui = self._ui()
        ui.visualizer.set_theme("dreamworlds_ultra")
        ultra = self._draw(ui)
        self.assertIn("Hot Purple & Traffic Light Edition", ultra)
        self.assertIn("DREAMWORLDS ULTRA AUDIO MODE", ultra)
        ui.visualizer.set_theme("sensorium")
        nxt = self._draw(ui)
        self.assertNotIn("Hot Purple & Traffic Light Edition", nxt)
        self.assertNotIn("DREAMWORLDS ULTRA AUDIO MODE", nxt)
        self.assertIn("Sensorium Interface", nxt)

    def test_the_c_key_in_play_dj_mixes_replaces_the_edition_line(self):
        """Option 1 handles C inside this player, then the next frame rebuilds the banner."""
        ui = self._ui()
        ui.visualizer.set_theme("dreamworlds_ultra")
        theme_file = player.CONFIG_DIR / "theme"
        before = theme_file.read_bytes() if theme_file.is_file() else None
        try:
            # cycle_theme persists the shared theme file. This test must not
            # overwrite the theme the user has selected.
            with patch("pathlib.Path.write_text", return_value=None):
                ui._process_key(b"c")
            self.assertEqual(ui.visualizer.theme, "dynamic_rainbow_liquid_glass")
            frame = self._draw(ui)
        finally:
            if before is None:
                if theme_file.is_file():
                    theme_file.unlink()
            elif not theme_file.is_file() or theme_file.read_bytes() != before:
                theme_file.write_bytes(before)
        self.assertNotIn("Hot Purple & Traffic Light Edition", frame)
        self.assertNotIn("DREAMWORLDS ULTRA AUDIO MODE", frame)
        self.assertIn("DYNAMIC LIQUID GLASS", frame)
        self.assertIn("Dynamic Liquid Glass", frame)


if __name__ == "__main__":
    unittest.main()
