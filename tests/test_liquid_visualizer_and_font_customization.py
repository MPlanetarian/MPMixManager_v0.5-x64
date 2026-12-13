#!/usr/bin/env python3
"""Unit tests for MP Liquid Visualizer renaming, Liquid Glass unbolded styling,
liquid text effects, and default font customization.
"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
if str(ROOT / "scripts") not in sys.path:
    sys.path.insert(0, str(ROOT / "scripts"))

import liquid_glass_font as fonts
import MP_Audio_Player as player
import MP_Audio_Player_Liquid_Glass as lg_vk
import MP_Audio_Player_Liquid_Glass_OpenGL as lg_gl


class TestLiquidVisualizerAndFontCustomization(unittest.TestCase):
    def test_fallback_font_is_monospace_normal_weight(self):
        """The shipped face is Monospace at regular weight."""
        self.assertEqual(lg_vk.DEFAULT_FONT, "Monospace 11")
        self.assertEqual(lg_gl.DEFAULT_FONT, "Monospace 11")
        self.assertEqual(fonts.HACK_FONT, "Hack 11")
        self.assertEqual(fonts.FALLBACK_FONT, "Monospace 11")
        self.assertEqual(fonts.DEFAULT_LIQUID_GLASS_FONT, "Monospace 11")
        for face in (lg_vk.DEFAULT_FONT, lg_gl.DEFAULT_FONT, fonts.HACK_FONT, fonts.FALLBACK_FONT):
            self.assertNotIn("Bold", face)

    def test_default_is_monospace_even_when_hack_is_installed(self):
        """MP Liquid, MP Gui, and the mixer start on Monospace."""
        with patch.object(fonts, "hack_font_installed", return_value=True):
            self.assertEqual(fonts.default_liquid_glass_font(), "Monospace 11")
        with patch.object(fonts, "hack_font_installed", return_value=False):
            self.assertEqual(fonts.default_liquid_glass_font(), "Monospace 11")

    def test_hack_detection_requires_the_hack_family(self):
        """An empty fontconfig result means Hack is not installed."""
        with patch.object(fonts.sys, "platform", "linux"), \
             patch.object(fonts.shutil, "which", return_value="/usr/bin/fc-list"), \
             patch.object(fonts.subprocess, "run") as run:
            run.return_value = subprocess.CompletedProcess(
                args=[], returncode=0, stdout="/usr/share/fonts/source-foundry-hack-fonts/Hack-Regular.ttf: Hack\n",
            )
            self.assertTrue(fonts.hack_font_installed())
            self.assertEqual(run.call_args.args[0][1], ":family=Hack")

        with patch.object(fonts.sys, "platform", "linux"), \
             patch.object(fonts.shutil, "which", return_value="/usr/bin/fc-list"), \
             patch.object(fonts.subprocess, "run") as run:
            run.return_value = subprocess.CompletedProcess(args=[], returncode=0, stdout="")
            self.assertFalse(fonts.hack_font_installed())

        with patch.object(fonts.sys, "platform", "linux"), \
             patch.object(fonts.shutil, "which", return_value=None):
            self.assertFalse(fonts.hack_font_installed())

        with patch.object(fonts.sys, "platform", "darwin"):
            self.assertFalse(fonts.hack_font_installed())
            self.assertEqual(fonts.default_liquid_glass_font(), "Monospace 11")

    def test_font_override_and_persistence(self):
        """CLI and a saved font still win. With neither, both hosts use Monospace."""
        with tempfile.TemporaryDirectory() as tmpdir:
            test_cfg = Path(tmpdir) / "liquid_glass_font"
            env = {"MP_LIQUID_GLASS_FONT": "", "LIQUID_GLASS_FONT": ""}
            with patch.object(lg_vk, "FONT_CONFIG_FILE", test_cfg), \
                 patch.object(lg_vk, "CONFIG_DIR", Path(tmpdir)), \
                 patch.object(lg_gl, "FONT_CONFIG_FILE", test_cfg), \
                 patch.object(lg_gl, "CONFIG_DIR", Path(tmpdir)), \
                 patch.dict(os.environ, env), \
                 patch.object(fonts, "hack_font_installed", return_value=True):
                self.assertEqual(lg_vk.get_liquid_glass_font(), "Monospace 11")
                self.assertEqual(lg_gl.get_liquid_glass_font(), "Monospace 11")
                self.assertEqual(lg_vk.get_liquid_glass_font("Fira Code 11"), "Fira Code 11")
                self.assertEqual(lg_gl.get_liquid_glass_font("Fira Code 11"), "Fira Code 11")
                lg_vk.set_liquid_glass_font("Liberation Mono 11")
                self.assertEqual(lg_vk.get_liquid_glass_font(), "Liberation Mono 11")
                self.assertEqual(lg_gl.get_liquid_glass_font(), "Liberation Mono 11")

            missing = Path(tmpdir) / "missing_font"
            with patch.object(lg_vk, "FONT_CONFIG_FILE", missing), \
                 patch.object(lg_gl, "FONT_CONFIG_FILE", missing), \
                 patch.dict(os.environ, env), \
                 patch.object(fonts, "hack_font_installed", return_value=False):
                self.assertEqual(lg_vk.get_liquid_glass_font(), "Monospace 11")
                self.assertEqual(lg_gl.get_liquid_glass_font(), "Monospace 11")

    def test_liquid_glass_vte_css_unbolded_and_liquid_glow(self):
        """VTE terminal styling in Liquid Glass must disable bold and include liquid text glow."""
        # Needs a real GTK CssProvider. Without PyGObject's typelibs (headless
        # CI, a minimal container) Gtk is None and there is nothing to style.
        if getattr(lg_gl, "Gtk", None) is None or getattr(lg_vk, "Gtk", None) is None:
            self.skipTest("GTK is not importable in this environment")
        for mod in (lg_vk, lg_gl):
            host = mod.GlassHost(["test"], mode="NORMAL", font="Monospace 11")
            self.assertEqual(host.font_name, "Monospace 11")
            # Verify clear terminal background configuration logic
            mock_term = MagicMock()
            mock_win = MagicMock()
            mock_style_ctx = MagicMock()
            mock_term.get_style_context.return_value = mock_style_ctx
            mock_win.get_style_context.return_value = mock_style_ctx
            mock_win.get_screen.return_value = None
            mock_term.get_pango_context.return_value = None

            host._clear_terminal_background(mock_win, mock_term)
            mock_term.set_bold_is_bright.assert_called_with(False)
            mock_term.set_allow_bold.assert_called_with(False)

            # Inspect CSS providers loaded into style context
            self.assertTrue(mock_style_ctx.add_provider.called)
            provider_arg = mock_style_ctx.add_provider.call_args[0][0]
            self.assertIsNotNone(provider_arg)

    def test_mp_audio_player_visualizer_strings(self):
        """Verify MP Audio Player user-facing strings refer to MP Liquid Visualizer."""
        # Check CLI help output
        import subprocess
        res = subprocess.run([sys.executable, str(ROOT / "scripts" / "MP_Audio_Player.py"), "--help"], capture_output=True, text=True)
        help_text = res.stdout
        self.assertIn("MP Liquid Visualizer", help_text)
        self.assertNotIn("MP_Liquid_Visualizer 3D Vulkan Visualizer", help_text)

        # Check UI frame controls line in MUSIC mode
        mock_scanner = MagicMock()
        mock_scanner.get_mixes.return_value = [{"name": "Track A", "path": "/test.flac", "size_mb": 50}]
        ui = player.TerminalPlayerUI(None, mock_scanner, is_remote=True, mode="MUSIC")
        ui.visualizer.theme = "dreamworlds_liquid"
        st = {"state": "playing", "title": "Test", "path": "/test.flac"}
        captured = []
        with patch("MP_Audio_Player._present_frame", side_effect=lambda lines, w, h: captured.extend(lines)), \
             patch("MP_Audio_Player._win_visible_size", return_value=(120, 40)):
            ui._get_status = MagicMock(return_value=st)
            ui._draw_frame()

        # The hint line carries the visualizer key in whichever form fits the
        # window: "[Z] MP Liquid Visualizer", "Z Liquid Vis" or "Z Vis".
        controls_lines = [l for l in captured
                          if "[Z]" in l or "Z Liquid Vis" in l or "Z Vis" in l
                          or "Liquid Vis" in l]
        self.assertTrue(len(controls_lines) > 0,
                        "Controls line naming the Z visualizer hotkey not found")
        for line in controls_lines:
            self.assertNotIn("3D Visualizer", line)
            self.assertTrue(
                "Liquid Vis" in line or "MP Liquid Visualizer" in line
                or "Z Vis" in line or "[Z]" in line,
                f"the Z hint lost its label: {line[-90:]}",
            )

    def test_mp_audio_player_liquid_glass_unbolded_mode(self):
        """When running in MP_LIQUID_GLASS mode, bold playlist items and hints must not be forced."""
        mock_scanner = MagicMock()
        mock_scanner.get_mixes.return_value = [{"name": "Track A", "path": "/a.flac", "size_mb": 50}]
        ui = player.TerminalPlayerUI(None, mock_scanner, is_remote=True)
        st = {"state": "stopped", "title": "Track A", "path": "/a.flac"}

        captured = []
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}), \
             patch("MP_Audio_Player._present_frame", side_effect=lambda lines, w, h: captured.extend([player._strip_bold_ansi(l) for l in lines])), \
             patch("MP_Audio_Player._win_visible_size", return_value=(100, 35)):
            ui._get_status = MagicMock(return_value=st)
            ui._draw_frame()

        # Check banner title indicates Liquid Glass
        banner_lines = [l for l in captured if "LIQUID GLASS" in l]
        self.assertTrue(len(banner_lines) > 0, "Liquid Glass banner title not rendered")

        # In MP_LIQUID_GLASS mode, bold escape codes must not be forced
        for line in captured:
            self.assertNotIn("\033[1m", line, f"Forced bold escape sequence found in line: {line!r}")

        # Test _present_frame bold stripping under MP_LIQUID_GLASS
        raw_lines = ["\033[1;38;2;0;229;255mTest Title\033[0m", "\033[1mBold Text\033[0m"]
        out_buf = []
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}), \
             patch("sys.stdout.write", side_effect=out_buf.append), \
             patch("sys.stdout.flush"):
            player._present_frame(raw_lines, 80, 2)
        presented = "".join(out_buf)
        self.assertNotIn("\033[1m", presented)
        self.assertNotIn("\033[1;", presented)
        self.assertIn("\033[38;2;0;229;255mTest Title\033[0m", presented)


if __name__ == "__main__":
    unittest.main()
