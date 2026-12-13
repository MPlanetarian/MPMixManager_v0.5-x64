#!/usr/bin/env python3
"""The Liquid Player becomes the MP Visualizer in full, mini, and micro mode."""

import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

BASE = Path(__file__).resolve().parent.parent
SCRIPTS = BASE / "scripts"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))
    sys.path.insert(0, str(SCRIPTS / "scripts"))

import MP_Audio_Player as player
import liquid_player_visualizer as vis
import liquid_glass_opengl as glass_opengl
import mp_liquid_visualizer_vulkan as vulkan_vis


def _track(name, path):
    return {"name": name, "path": path, "ext": "FLAC", "size_mb": 12.0}


class _ListScanner:
    def __init__(self, mixes):
        self.mixes = list(mixes)
        self.base_dir = Path("/tmp/mix-archive")

    def get_mixes(self, query=""):
        if not query:
            return list(self.mixes)
        q = query.lower()
        return [track for track in self.mixes if q in track["name"].lower() or q in track["path"].lower()]

    def get_latest_mix(self):
        return self.mixes[0] if self.mixes else None


def _status():
    return {
        "title": "Trance Roots 2026.flac",
        "path": "/mixes/a.flac",
        "state": "playing",
        "mode": "MIX_ARCHIVE",
        "position_fmt": "01:02",
        "duration_fmt": "06:40",
        "progress_pct": 15.0,
        "volume": 80,
        "muted": False,
        "pitch_percent": 0,
        "shuffle": False,
        "repeat": "all",
        "channels": 2,
        "sample_rate": 48000,
        "recording": False,
        "bluetooth_connected": False,
        "output_device": "Speakers",
        "queue_len": 0,
        "queue": [],
        "levels": [0.2] * 24,
        "peaks": [0.3] * 24,
        "levels_left": [0.2] * 24,
        "levels_right": [0.2] * 24,
        "peaks_left": [0.3] * 24,
        "peaks_right": [0.3] * 24,
        "rms_level": 0.1,
        "peak_db": -8.0,
    }


class LiquidPlayerVisualizerModeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state = Path(self.tmp.name) / "liquid_player_visualizer.json"
        self._env = patch.dict(os.environ, {"MP_LIQUID_VISUALIZER_STATE": str(self.state)})
        self._env.start()
        vis._CACHE.update(path="", mtime=None, state=None)
        self.preset_file = Path.home() / ".config" / "mix-manager" / "visualizer_preset"
        self.preset_before = self.preset_file.read_text(encoding="utf-8") if self.preset_file.is_file() else None

    def tearDown(self):
        self._env.stop()
        self.tmp.cleanup()
        vis._CACHE.update(path="", mtime=None, state=None)
        after = self.preset_file.read_text(encoding="utf-8") if self.preset_file.is_file() else None
        self.assertEqual(after, self.preset_before)

    def _clear_state(self):
        vis._CACHE.update(path="", mtime=None, state=None)
        if self.state.exists():
            self.state.unlink()

    def _ui(self, liquid=False):
        env = {"MP_LIQUID_GLASS": "1"} if liquid else {"MP_LIQUID_GLASS": "0"}
        with patch.dict(os.environ, env):
            engine = MagicMock()
            engine.current_track = None
            engine.playlist = []
            engine.mode = "MIX_ARCHIVE"
            engine.muted = False
            engine.volume = 0.80
            engine.get_status_dict.return_value = _status()
            ui = player.TerminalPlayerUI(
                engine,
                _ListScanner([_track("Mix A.flac", "/mixes/a.flac")]),
                is_remote=False,
            )
        ui.favorites = player.FavoritesStore(Path(self.tmp.name) / "favorites.json")
        ui.cached_status = _status()
        return ui

    def _click(self, ui, col, row):
        ui._process_key(f"\x1b[<0;{int(col)};{int(row)}M".encode())

    def _draw(self, ui, kind):
        captured = []
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}), \
             patch("MP_Audio_Player._present_frame", side_effect=lambda lines, w, h: captured.extend(lines)), \
             patch("MP_Audio_Player._win_visible_size", return_value=(100, 36)), \
             patch("sys.stdout.write"), \
             patch("sys.stdout.flush"):
            if kind == "full":
                ui.ui_size_mode = "NORMAL"
                ui._draw_frame()
            elif kind == "mini":
                ui._draw_mini_frame(74, 14, _status())
            else:
                ui._draw_micro_frame(74, 12, _status())
        return "\n".join(captured)

    def test_shift_v_still_lowers_volume_outside_the_liquid_player(self):
        ui = self._ui(liquid=False)
        ui.cached_status["volume"] = 80
        ui._process_key(b"V")
        self.assertEqual(ui.cached_status["volume"], 75)
        self.assertFalse(ui.mp_visualizer_on)
        self.assertFalse(self.state.is_file())

    def test_a_hidden_companion_starts_off_and_the_button_shows_it(self):
        """active true with visible false is a hidden window, so the chip starts off.

        The first press must write both flags true and ask for the companion.
        A second press hides it again. The player's button must not blank
        MP Gui's own flag.
        """
        self.state.write_text(json.dumps({
            "active": True,
            "visible": False,
            "gui_visible": True,
            "preset_id": 3,
            "preset_key": "infinite_complexity",
            "preset_name": "Infinite Complexity",
        }), encoding="utf-8")
        vis._CACHE.update(path="", mtime=None, state=None)
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            ui = self._ui(liquid=True)
            self.assertFalse(ui.mp_visualizer_on)
            with patch.object(ui, "_ensure_standalone_mp_visualizer",
                              wraps=ui._ensure_standalone_mp_visualizer) as ensure:
                ui._process_key(b"V")
            self.assertTrue(ui.mp_visualizer_on)
            ensure.assert_called_once()
            saved = json.loads(self.state.read_text(encoding="utf-8"))
            self.assertTrue(saved["active"])
            self.assertIs(saved["visible"], True)
            self.assertIs(saved["gui_visible"], True)
            ui._process_key(b"V")
            self.assertFalse(ui.mp_visualizer_on)
            saved = json.loads(self.state.read_text(encoding="utf-8"))
            self.assertIs(saved["visible"], False)
            self.assertIs(saved["gui_visible"], True)

    def test_shift_v_toggles_the_visualizer_without_changing_volume(self):
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            ui = self._ui(liquid=True)
            ui.cached_status["volume"] = 80
            ui._process_key(b"V")
            self.assertTrue(ui.mp_visualizer_on)
            self.assertEqual(ui.cached_status["volume"], 80)
            self.assertIn("MP Visualizer", ui.notification_msg)
            saved = json.loads(self.state.read_text(encoding="utf-8"))
            self.assertTrue(saved["active"])
            self.assertEqual(saved["preset_id"], 0)
            self.assertEqual(saved["preset_name"], "Cosmic Dreamworlds (Liquid)")
            ui._process_key(b"V")
            self.assertFalse(ui.mp_visualizer_on)
            saved = json.loads(self.state.read_text(encoding="utf-8"))
            self.assertFalse(saved["active"])
            self.assertIn("Liquid glass restored", ui.notification_msg)

    def test_number_keys_change_theme_only_while_the_visualizer_is_on(self):
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            ui = self._ui(liquid=True)
            ui.mode = "MIX_ARCHIVE"
            with patch.object(ui, "_switch_library_mode") as switch, patch.object(ui, "_send_cmd") as send:
                ui._process_key(b"1")
                ui._process_key(b"2")
                ui._process_key(b"0")
                switch.assert_any_call("MIX_ARCHIVE")
                switch.assert_any_call("MUSIC")
                send.assert_any_call("reset_pitch")
                ui._process_key(b"V")
                switch.reset_mock()
                send.reset_mock()
                ui._process_key(b"2")
                ui._process_key(b"0")
                ui._process_key(b"9")
                switch.assert_not_called()
                send.assert_not_called()
            self.assertEqual(ui.mode, "MIX_ARCHIVE")
            self.assertEqual(ui.mp_visualizer_preset_id, 9)
            self.assertIn("Resonant Fluid Dynamics", ui.notification_msg)
            saved = json.loads(self.state.read_text(encoding="utf-8"))
            self.assertEqual(saved["preset_id"], 9)
            self.assertEqual(saved["preset_key"], "resonant_fluid_dynamics")
            self.assertTrue(saved["active"])

    def test_equalizer_and_search_keep_their_number_keys(self):
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            ui = self._ui(liquid=True)
            ui._process_key(b"V")
            ui.mp_visualizer_preset_id = 4
            ui.equalizer_hud_active = True
            with patch.object(ui.eq_manager, "apply_preset", wraps=ui.eq_manager.apply_preset) as apply:
                ui._process_key(b"1")
            apply.assert_called_with("Flat")
            self.assertEqual(ui.mp_visualizer_preset_id, 4)
            ui.equalizer_hud_active = False
            ui.search_mode = True
            ui.search_query = ""
            ui._process_key(b"3")
            self.assertEqual(ui.search_query, "3")
            self.assertEqual(ui.mp_visualizer_preset_id, 4)

    def test_visualization_button_is_on_full_mini_and_micro(self):
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            for kind, title in (
                ("full", "LIQUID GLASS"),
                ("mini", "MP MINI AUDIO PLAYER"),
                ("micro", "MP MICRO AUDIO PLAYER"),
            ):
                self._clear_state()
                ui = self._ui(liquid=True)
                drawn = self._draw(ui, kind)
                self.assertIn(title, drawn)
                self.assertIn("VISUALIZATION", drawn)
                self.assertIn("FAVORITES", drawn)
                # Every chip on this row is theme-derived, so there is no fixed
                # gold label or gold block left behind when C changes theme.
                self.assertNotIn("38;2;255;196;0", drawn)
                self.assertNotIn("48;2;255;196;0", drawn)
                # The chips follow the selected theme, so they must not be the
                # old fixed near-blacks (16;28;52 / 0;48;72) any more.
                off_fill, _off_ink = player.theme_chip_style(ui.visualizer.theme)
                self.assertIn(f"48;2;{off_fill[0]};{off_fill[1]};{off_fill[2]}", drawn)
                self.assertNotIn("48;2;16;28;52", drawn)
                self.assertFalse(ui._favorites_button_whole_row)
                fav = ui._favorites_button_span
                vis_span = ui._visualizer_button_span
                self.assertLess(fav[1], vis_span[0])
                self.assertGreater(vis_span[1], vis_span[0])
                self.assertEqual(ui._favorites_button_row, ui._visualizer_button_row)
                self._click(ui, vis_span[0], ui._visualizer_button_row)
                self.assertTrue(ui.mp_visualizer_on)
                self.assertNotEqual(ui.mode, "FAVORITES")
                drawn_on = self._draw(ui, kind)
                self.assertIn("MP Liquid Player (Sensorium Interface)", drawn_on)
                on_fill, _on_ink = player.theme_chip_style(ui.visualizer.theme, lift=0.9)
                self.assertIn(f"48;2;{on_fill[0]};{on_fill[1]};{on_fill[2]}", drawn_on)
                self.assertNotIn("48;2;0;48;72", drawn_on)
                self._click(ui, ui._favorites_button_span[0], ui._favorites_button_row)
                self.assertEqual(ui.mode, "FAVORITES")

    def test_visualization_button_writes_the_visible_flag(self):
        """The button's off state must unmap the window it owns.

        Writing only ``active: false`` released the bond; a locked companion
        ignores that, so the window stayed on screen and a second press could
        not bring anything back. ``visible`` is the map/unmap flag.
        """
        ui = self._ui(liquid=True)
        api = MagicMock()
        with patch.object(player, "_mp_visualizer_api", return_value=api), \
             patch.object(ui, "_ensure_standalone_mp_visualizer"):
            ui.mp_visualizer_on = False
            ui._toggle_mp_visualizer()
            args, kwargs = api.write_player_visualizer_state.call_args
            self.assertTrue(kwargs.get("visible"))
            self.assertTrue(args[0])
            ui._toggle_mp_visualizer()
            args, kwargs = api.write_player_visualizer_state.call_args
            self.assertFalse(kwargs.get("visible"))
            self.assertFalse(args[0])

    def test_favorites_chip_names_the_library_to_return_to(self):
        ui = self._ui(liquid=True)
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            ui.mode = "MIX_ARCHIVE"
            ui._favorites_return_mode = ""
            lines = []
            ui._append_liquid_action_row(lines, 120)
            self.assertIn("FAVORITES", player._strip_bold_ansi(lines[-1]))

            ui.mode = "FAVORITES"
            ui._favorites_return_mode = "MIX_ARCHIVE"
            lines = []
            ui._append_liquid_action_row(lines, 120)
            drawn = player._strip_bold_ansi(lines[-1])
            self.assertIn("MIXES", drawn)
            self.assertNotIn("FAVORITES", drawn)

            ui._favorites_return_mode = "MUSIC"
            lines = []
            ui._append_liquid_action_row(lines, 120)
            drawn = player._strip_bold_ansi(lines[-1])
            self.assertIn("MUSIC", drawn)
            self.assertNotIn("FAVORITES", drawn)

    def test_mini_and_micro_use_the_same_theme_keys(self):
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            for size in ("MINI", "MICRO"):
                self._clear_state()
                ui = self._ui(liquid=True)
                ui.ui_size_mode = size
                ui._process_key(b"V")
                ui._process_key(b"5")
                self.assertTrue(ui.mp_visualizer_on)
                self.assertEqual(ui.mp_visualizer_preset_id, 5)
                self.assertIn("Stream of Frequency", ui.notification_msg)

    def test_text_guard_lifts_dim_text_and_keeps_button_chips(self):
        dim = "\033[2m\033[38;2;20;30;40mDim label\033[0m"
        button = "\033[48;2;255;196;0;38;2;32;18;52m  FAVORITES  \033[0m"
        cyan = "\033[38;2;0;229;255mTest Title\033[0m"
        self.assertEqual(player._guard_visualizer_text(button), button)
        self.assertEqual(player._guard_visualizer_text(cyan), cyan)
        guarded = player._guard_visualizer_text(dim)
        self.assertNotIn("\033[2m", guarded)
        self.assertNotIn("38;2;20;30;40", guarded)

        ui = self._ui(liquid=True)
        ui.mp_visualizer_on = True
        written = []
        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}), \
             patch("sys.stdout.write", side_effect=written.append), \
             patch("sys.stdout.flush"):
            ui._arm_visualizer_text()
            player._present_frame([dim, button, cyan], 80, 3)
        shown = "".join(written)
        self.assertNotIn("\033[2m", shown)
        self.assertNotIn("38;2;20;30;40", shown)
        self.assertIn("48;2;255;196;0;38;2;32;18;52", shown)
        self.assertIn("38;2;0;229;255", shown)
        self.assertFalse(player._MP_VISUALIZER_TEXT)

    def test_shader_port_uses_flat_uniforms_and_a_text_guard(self):
        source = vis.opengl_visualizer_source()
        self.assertNotIn("layout(set", source)
        self.assertNotIn("u.res", source)
        self.assertNotIn("u.preset", source)
        self.assertNotIn("u.audio0", source)
        self.assertNotIn("u.bands0", source)
        self.assertIn("uniform vec4 u_preset", source)
        self.assertIn("uniform float uTextGuard", source)
        self.assertIn("uniform float u_corner", source)
        guard_at = source.find("uTextGuard > 0.5")
        corner_at = source.find("u_corner > 0.5")
        out_at = source.find("outColor = vec4(col * corner_a, corner_a);")
        self.assertGreater(guard_at, 0)
        self.assertGreater(corner_at, guard_at)
        self.assertGreater(out_at, corner_at)

    def test_macos_raymarch_is_smaller_than_the_retina_framebuffer(self):
        wide_fb = (3024, 1964)
        logical = (1512, 982)
        rw, rh = vis.visualizer_internal_size(*wide_fb, *logical, macos=True, long_edge=800)
        self.assertLessEqual(max(rw, rh), 800)
        self.assertLess(rw * rh, (wide_fb[0] * wide_fb[1]) // 8)
        self.assertEqual(vis.visualizer_internal_size(128, 64, 64, 32, macos=True, long_edge=800), (64, 32))
        self.assertEqual(vis.visualizer_internal_size(1920, 1080, 1920, 1080, macos=False), (1920, 1080))

    def test_macos_visualizer_fits_in_1080p_without_shrinking_the_player(self):
        os.environ.pop("MP_VISUALIZER_GL_LONG_EDGE", None)
        self.assertEqual(vis.MACOS_FULLSCREEN_SIZE, (1920, 1080))
        # The window stays full size. The march long edge is 768, then the
        # picture is scaled onto the window.
        self.assertEqual(vis.visualizer_internal_size(2188, 1468, 1094, 734, macos=True), (768, 515))
        self.assertEqual(vis.visualizer_internal_size(1094, 734, 1094, 734, macos=True), (768, 515))
        self.assertEqual(vis.visualizer_internal_size(1920, 1080, 1920, 1080, macos=True), (768, 432))
        self.assertEqual(vis.visualizer_internal_size(800, 600, 800, 600, macos=True), (768, 576))
        self.assertEqual(vis.visualizer_internal_size(128, 64, 128, 64, macos=True), (128, 64))
        self.assertEqual(
            vis.visualizer_internal_size(3024, 1964, 1512, 982, macos=True, fullscreen=True),
            (768, 499),
        )
        self.assertEqual(
            vis.visualizer_internal_size(3840, 2160, 3840, 2160, macos=True, fullscreen=True),
            (768, 432),
        )
        self.assertEqual(vis.macos_fullscreen_size(3024, 1964), (1920, 1080))
        self.assertEqual(vis.macos_fullscreen_size(1512, 982), (1512, 982))
        cols, rows = vis.macos_player_grid(1094, 734)
        self.assertEqual((cols, rows), (120, 40))

    def test_linux_raymarch_matches_the_framebuffer(self):
        os.environ.pop("MP_VISUALIZER_GL_LONG_EDGE", None)
        self.assertEqual(vis.march_target_size(2784, 1685, platform="linux"), (2784, 1685))
        self.assertEqual(vis.march_target_size(1920, 1080, platform="linux"), (1920, 1080))
        self.assertEqual(vis.march_target_size(1094, 778, platform="linux"), (1094, 778))
        self.assertEqual(vis.march_target_size(100, 80, platform="linux"), (100, 80))
        self.assertEqual(vis.march_target_size(700, 700, platform="win32"), (700, 700))
        self.assertEqual(vis.march_target_size(1920, 1080, platform="win32"), (1920, 1080))
        self.assertEqual(vis.march_target_size(2560, 1440, platform="win32"), (1920, 1080))
        self.assertEqual(vis.march_target_size(1094, 734, platform="darwin"), (768, 515))
        # The unfolded shader fallback asks for the old cap explicitly.
        self.assertEqual(vis.march_target_size(700, 700, long_edge=224), (224, 224))
        os.environ["MP_VISUALIZER_GL_LONG_EDGE"] = "512"
        try:
            self.assertEqual(vis.march_target_size(2784, 1685, platform="linux"), (512, 310))
        finally:
            os.environ.pop("MP_VISUALIZER_GL_LONG_EDGE", None)

    def test_config_env_can_set_the_resolution(self):
        """The desktop setting lives in config.env, not only the environment."""
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "config.env"
            cfg.write_text("MP_VISUALIZER_GL_LONG_EDGE=1280\n", encoding="utf-8")
            os.environ.pop("MP_VISUALIZER_GL_LONG_EDGE", None)
            os.environ["MP_CONFIG_ENV"] = str(cfg)
            try:
                self.assertEqual(
                    vis.march_target_size(1920, 1080, platform="win32"),
                    (1280, 720),
                )
            finally:
                os.environ.pop("MP_CONFIG_ENV", None)

    def test_windows_renders_with_the_folded_preset_module(self):
        """Windows used to skip the folded modules and cap the march at 224.

        With the shipped per-preset SPIR-V it can march at the window's own
        size; the 224 cap must only be the unfolded fallback.
        """
        renderer = vulkan_vis.LiquidVisualizerVulkanRenderer.__new__(
            vulkan_vis.LiquidVisualizerVulkanRenderer
        )
        renderer.preset = {"id": 0}
        resolved = renderer._resolve_frag_spv()
        self.assertEqual(Path(resolved).name, "p0.frag.spv")
        self.assertTrue(renderer._folded_spv)

    def test_linux_visualizer_matches_the_liquid_player_window(self):
        self.assertEqual(vis.linux_liquid_player_window_size(), (1094, 778))
        self.assertEqual(vis.linux_liquid_player_window_size(char_w=13, char_h=30), (1574, 1258))
        tree = '\n'.join([
            '     0x1000007 "MP Audio Player (Liquid Glass - OpenGL)": ("mp_liquid" "MP_Liquid")  1574x1258+510+385  +510+385',
            '     0x2000001 "MP Mix Manager (Liquid Glass - OpenGL)": ("mp_liquid" "MP_Liquid")  800x600+10+10  +10+10',
            '     0x1000008 "MP Audio Player (Liquid Glass - OpenGL)": ("mp_liquid" "MP_Liquid")  680x266+20+20  +20+20',
        ])
        self.assertEqual(vis.parse_liquid_player_window_size(tree), (1574, 1258))
        self.assertIsNone(vis.parse_liquid_player_window_size(""))
        self.assertEqual(vis.linux_visualizer_window_size(tree), (1574, 1258))
        self.assertEqual(vis.linux_visualizer_window_size(""), (1094, 778))

    def test_linux_visualizer_started_by_mp_gui_matches_the_gui_window(self):
        tree = "\n".join([
            '     0x1000007 "MP Audio Player (Liquid Glass - OpenGL)": ("mp_liquid" "MP_Liquid")  680x266+20+20  +20+20',
            '     0x2000001 "MP Mix Manager (Liquid Glass - OpenGL)": ("mp_liquid" "MP_Liquid")  1574x1258+72+64  +72+64',
        ])
        self.assertEqual(vis.parse_liquid_gui_window_size(tree), (1574, 1258))
        self.assertEqual(vis.parse_liquid_player_window_size(tree), (680, 266))
        self.assertEqual(vis.linux_gui_visualizer_window_size(tree), (1574, 1258))
        self.assertEqual(vis.linux_visualizer_window_size(tree), (680, 266))
        previous = os.environ.get("MP_VISUALIZER_MATCH_GUI")
        os.environ["MP_VISUALIZER_MATCH_GUI"] = "1"
        try:
            self.assertTrue(vis.visualizer_matches_gui())
            self.assertEqual(vis.linux_visualizer_match_window_size(tree), (1574, 1258))
        finally:
            if previous is None:
                os.environ.pop("MP_VISUALIZER_MATCH_GUI", None)
            else:
                os.environ["MP_VISUALIZER_MATCH_GUI"] = previous
        self.assertEqual(vis.linux_visualizer_match_window_size(tree), (680, 266))
        gui = (BASE / "scripts" / "MP_Gui.sh").read_text(encoding="utf-8")
        self.assertIn("MP_VISUALIZER_MATCH_GUI=1", gui)
        for name in ("MP_Audio_Player_Liquid_Glass_OpenGL.py", "MP_Audio_Player_Liquid_Glass.py"):
            host = (BASE / name).read_text(encoding="utf-8")
            self.assertIn("publish_liquid_gui_window_size", host)

    def test_published_player_size_is_the_visualizer_size(self):
        previous = os.environ.get("MP_LIQUID_PLAYER_WINDOW_FILE")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "liquid_player_window.json"
            os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = str(path)
            try:
                vis.publish_liquid_player_window_size(1574, 1258, pid=os.getpid())
                self.assertEqual(vis.read_published_player_window_size(), (1574, 1258))
                self.assertEqual(vis.linux_visualizer_window_size(), (1574, 1258))
                vis.publish_liquid_player_window_geometry(510, 385, 1574, 1258, pid=os.getpid())
                self.assertEqual(vis.read_published_player_window_geometry(), (510, 385, 1574, 1258))
                self.assertEqual(vis.read_published_player_window_size(), (1574, 1258))
                # A caller that already captured a window tree keeps that listing.
                self.assertEqual(vis.linux_visualizer_window_size(""), (1094, 778))
                gui_path = Path(directory) / "liquid_gui_window.json"
                os.environ["MP_LIQUID_GUI_WINDOW_FILE"] = str(gui_path)
                vis.publish_liquid_gui_window_size(1600, 1200, pid=os.getpid())
                self.assertEqual(vis.read_published_gui_window_size(), (1600, 1200))
                os.environ["MP_VISUALIZER_MATCH_GUI"] = "1"
                self.assertEqual(vis.linux_visualizer_match_window_size(), (1600, 1200))
                os.environ.pop("MP_VISUALIZER_MATCH_GUI", None)
                # The player lookup does not follow the MP Gui file.
                self.assertEqual(vis.linux_visualizer_window_size(), (1574, 1258))
                path.write_text(json.dumps({"width": 1574, "height": 1258, "pid": 99999999}) + "\n", encoding="utf-8")
                self.assertIsNone(vis.read_published_player_window_size())
            finally:
                os.environ.pop("MP_VISUALIZER_MATCH_GUI", None)
                os.environ.pop("MP_LIQUID_GUI_WINDOW_FILE", None)
                if previous is None:
                    os.environ.pop("MP_LIQUID_PLAYER_WINDOW_FILE", None)
                else:
                    os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = previous

    def test_active_visualizer_bonds_to_player_geometry_and_preset(self):
        renderer = object.__new__(vulkan_vis.LiquidVisualizerVulkanRenderer)
        renderer.is_fullscreen = False
        renderer._player_bonded = False
        renderer._player_bonded_at = 0.0
        renderer._unbonded_window_pos = None
        renderer._last_player_geometry = None
        renderer._span_role = ""
        renderer.preset = {"id": 0, "key": "first"}
        renderer.window_pos = MagicMock(return_value=(72, 64))
        renderer._set_windowed_size = MagicMock()
        renderer.set_window_pos = MagicMock()
        renderer.switch_preset = MagicMock()
        renderer._set_bonded_stack = MagicMock()
        state = {"active": True, "preset_id": 4}
        presets = [{"id": 4, "key": "preset-four"}]
        with patch.object(vulkan_vis, "_IS_LINUX", True), \
             patch("liquid_player_visualizer.read_player_visualizer_state", return_value=state), \
             patch("liquid_player_visualizer.read_published_player_window_geometry", return_value=(510, 385, 1574, 1258)), \
             patch("liquid_player_visualizer.visualizer_presets", return_value=presets):
            renderer._sync_player_bond()
        self.assertTrue(renderer._player_bonded)
        renderer._set_bonded_stack.assert_called_once_with(True)
        renderer._set_windowed_size.assert_called_once_with(1574, 1258, apply=True)
        renderer.set_window_pos.assert_called_once_with(510, 385)
        renderer.switch_preset.assert_called_once_with(presets[0])

    def test_inactive_visualizer_restores_its_unbonded_position(self):
        renderer = object.__new__(vulkan_vis.LiquidVisualizerVulkanRenderer)
        renderer.is_fullscreen = False
        renderer._player_bonded = True
        renderer._player_bonded_at = 0.0
        renderer._unbonded_window_pos = (72, 64)
        renderer._last_player_geometry = (510, 385, 1574, 1258)
        renderer._windowed_size = (680, 140)
        renderer._restore_size = (1094, 778)
        renderer._span_role = ""
        renderer._set_bonded_stack = MagicMock()
        renderer._set_windowed_size = MagicMock()
        renderer.set_window_pos = MagicMock()
        with patch.object(vulkan_vis, "_IS_LINUX", True), \
             patch("liquid_player_visualizer.read_player_visualizer_state", return_value={"active": False}):
            renderer._sync_player_bond()
        self.assertFalse(renderer._player_bonded)
        renderer._set_bonded_stack.assert_called_once_with(False)
        renderer._set_windowed_size.assert_called_once_with(1094, 778, apply=True)
        renderer.set_window_pos.assert_called_once_with(72, 64)
        self.assertIsNone(renderer._unbonded_window_pos)

    def test_bonded_visualizer_follows_every_player_mode_size(self):
        """A bonded window takes the player's published size on each mode switch."""
        renderer = object.__new__(vulkan_vis.LiquidVisualizerVulkanRenderer)
        renderer.is_fullscreen = False
        renderer._player_bonded = True
        renderer._player_bonded_at = 0.0
        renderer._unbonded_window_pos = None
        renderer._last_player_geometry = None
        renderer._windowed_size = (1574, 1258)
        renderer._span_role = ""
        renderer.preset = {"id": 0, "key": "first"}
        renderer.window_pos = MagicMock(return_value=(510, 385))
        renderer._set_windowed_size = MagicMock()
        renderer.set_window_pos = MagicMock()
        renderer.switch_preset = MagicMock()
        renderer._set_bonded_stack = MagicMock()
        sizes = [(510, 385, 1574, 1258), (240, 260, 680, 266), (240, 260, 680, 140)]
        for geometry in sizes:
            with patch.object(vulkan_vis, "_IS_LINUX", True), \
                 patch("liquid_player_visualizer.read_player_visualizer_state", return_value={"active": True}), \
                 patch("liquid_player_visualizer.read_published_player_window_geometry", return_value=geometry), \
                 patch("liquid_player_visualizer.visualizer_presets", return_value=[]):
                renderer._player_bonded_at = 0.0
                renderer._sync_player_bond()
            x, y, width, height = geometry
            renderer._set_windowed_size.assert_called_with(width, height, apply=True)
            renderer.set_window_pos.assert_called_with(x, y)
        self.assertEqual(renderer._last_player_geometry, sizes[-1])

    def test_bonded_visualizer_keeps_the_player_corner_after_a_resize(self):
        """A window manager move during a resize is corrected on the next poll."""
        renderer = object.__new__(vulkan_vis.LiquidVisualizerVulkanRenderer)
        renderer.is_fullscreen = False
        renderer._player_bonded = True
        renderer._player_bonded_at = 0.0
        renderer._unbonded_window_pos = None
        renderer._last_player_geometry = (240, 260, 680, 140)
        renderer._windowed_size = (680, 140)
        renderer._span_role = ""
        renderer.preset = {"id": 0, "key": "first"}
        renderer.window_pos = MagicMock(return_value=(120, 130))
        renderer._set_windowed_size = MagicMock()
        renderer.set_window_pos = MagicMock()
        renderer.switch_preset = MagicMock()
        renderer._set_bonded_stack = MagicMock()
        with patch.object(vulkan_vis, "_IS_LINUX", True), \
             patch("liquid_player_visualizer.read_player_visualizer_state", return_value={"active": True}), \
             patch("liquid_player_visualizer.read_published_player_window_geometry", return_value=(240, 260, 680, 140)), \
             patch("liquid_player_visualizer.visualizer_presets", return_value=[]):
            renderer._sync_player_bond()
        renderer._set_windowed_size.assert_not_called()
        renderer.set_window_pos.assert_called_once_with(240, 260)

    def _poll_renderer(self, bonded, windowed_size):
        renderer = object.__new__(vulkan_vis.LiquidVisualizerVulkanRenderer)
        glfw = MagicMock()
        glfw.glfwWindowShouldClose.return_value = 0
        glfw.glfwGetWindowSize.return_value = None
        renderer._glfw = glfw
        renderer._window = MagicMock()
        renderer.should_close = False
        renderer.is_fullscreen = False
        renderer.window_mode = vulkan_vis.WINDOW_MODE_DEFAULT
        renderer._default_windowed_size = (1574, 1258)
        renderer._half_windowed_size = (787, 629)
        renderer._user_selected_window_mode = False
        renderer._user_toggled_windowed = False
        renderer._is_4k_cached = False
        renderer._windowed_size = windowed_size
        renderer._player_bonded = bonded
        renderer._span_role = ""
        renderer._saver_bounds = None
        renderer._sync_player_bond = MagicMock()
        renderer._match_player_window = MagicMock()
        return renderer, glfw

    def test_poll_keeps_a_bonded_window_at_the_player_size(self):
        """Normal -> Mini -> Micro must not be undone by the default size lock."""
        renderer, glfw = self._poll_renderer(bonded=True, windowed_size=(680, 140))
        renderer.poll()
        self.assertEqual((renderer.width, renderer.height), (680, 140))
        glfw.glfwSetWindowSize.assert_not_called()
        renderer._match_player_window.assert_not_called()

    def test_poll_still_locks_an_unbonded_window_to_its_default_size(self):
        renderer, glfw = self._poll_renderer(bonded=False, windowed_size=(680, 140))
        renderer.poll()
        renderer._match_player_window.assert_called_once_with(wait=False)
        self.assertEqual((renderer.width, renderer.height), (1574, 1258))
        glfw.glfwSetWindowSize.assert_called_once()

    def test_liquid_host_publishes_geometry_in_mini_and_micro(self):
        """Mini and Micro are published too, so the visualizer follows the resize.

        The record also carries the host's own X11 window id, so the companion
        stacks against this exact window instead of the first title it finds.
        """
        if str(BASE) not in sys.path:
            sys.path.insert(0, str(BASE))
            sys.path.insert(0, str(BASE / "scripts"))
        import MP_Audio_Player_Liquid_Glass_OpenGL as host_mod
        for mode in ("NORMAL", "MINI", "MICRO"):
            host = object.__new__(host_mod.GlassHost)
            host.mode = mode
            host.renderer = MagicMock()
            host.renderer.window_pos.return_value = (240, 260)
            host.renderer.window_size.return_value = (680, 140)
            host.renderer.x11_window.return_value = 0x1E00021
            host._window_target = (680, 266)
            host._window_target_until = time.monotonic() + 3.0
            with patch.object(host_mod.sys, "platform", "linux"), \
                 patch("liquid_player_visualizer.publish_liquid_player_window_geometry") as publish:
                host._publish_player_window_geometry()
            # The size the host asked for wins while the resize is in flight.
            publish.assert_called_once_with(240, 260, 680, 266, wid=0x1E00021)
            host._window_target_until = 0.0
            host._last_published_geom = None
            with patch.object(host_mod.sys, "platform", "linux"), \
                 patch("liquid_player_visualizer.publish_liquid_player_window_geometry") as publish:
                host._publish_player_window_geometry()
            publish.assert_called_once_with(240, 260, 680, 140, wid=0x1E00021)
        # MP Gui publishes its own record: its companion sits behind the GUI,
        # so it needs the GUI rectangle and not a Liquid Player's.
        gui = object.__new__(host_mod.GlassHost)
        gui.mode = "MANAGER"
        gui.renderer = MagicMock()
        gui.renderer.window_pos.return_value = (10, 20)
        gui.renderer.window_size.return_value = (900, 700)
        gui.renderer.x11_window.return_value = 0x2A00007
        with patch.object(host_mod.sys, "platform", "linux"), \
             patch("liquid_player_visualizer.publish_liquid_gui_window_geometry") as gui_publish, \
             patch("liquid_player_visualizer.publish_liquid_player_window_geometry") as publish:
            gui._publish_player_window_geometry()
        gui_publish.assert_called_once_with(10, 20, 900, 700, wid=0x2A00007)
        publish.assert_not_called()
        track = object.__new__(host_mod.GlassHost)
        track.mode = "TRACKLIST"
        track.renderer = MagicMock()
        with patch.object(host_mod.sys, "platform", "linux"), \
             patch("liquid_player_visualizer.publish_liquid_player_window_geometry") as publish:
            track._publish_player_window_geometry()
        publish.assert_not_called()

    def test_missing_linux_companion_is_started_with_the_selected_preset(self):
        env = dict(os.environ)
        env.pop("MP_LIQUID_VISUALIZER_STATE", None)
        env["HOME"] = self.tmp.name
        with patch.dict(os.environ, env, clear=True), \
             patch.object(player.sys, "platform", "linux"), \
             patch("liquid_visualizer_session.visualizer_pids", return_value=[]), \
             patch("MP_Audio_Player.subprocess.Popen") as popen:
            ui = self._ui(liquid=True)
            ui._ensure_standalone_mp_visualizer({"key": "preset-four"})
        args, kwargs = popen.call_args
        self.assertIn("--preset", args[0])
        self.assertIn("preset-four", args[0])
        self.assertTrue(kwargs["start_new_session"])

    def test_missing_windows_companion_is_started_bonded(self):
        """The Visualization button must be able to create the window on Windows."""
        env = dict(os.environ)
        env.pop("MP_LIQUID_VISUALIZER_STATE", None)
        env["HOME"] = self.tmp.name
        env["USERPROFILE"] = self.tmp.name
        with patch.dict(os.environ, env, clear=True), \
             patch.object(player.sys, "platform", "win32"), \
             patch("liquid_visualizer_session.companion_visualizer_pids", return_value=[]), \
             patch("MP_Audio_Player.subprocess.Popen") as popen:
            ui = self._ui(liquid=True)
            ui._ensure_standalone_mp_visualizer({"key": "preset-four"})
        visualizer_calls = [
            call for call in popen.call_args_list
            if call.args and any("MP_Liquid_Visualizer.py" in str(part) for part in call.args[0])
        ]
        self.assertEqual(len(visualizer_calls), 1)
        kwargs = visualizer_calls[0].kwargs
        self.assertEqual(kwargs["env"].get("MP_VISUALIZER_COMPANION"), "1")
        self.assertNotIn("MP_VISUALIZER_DETACHED", kwargs["env"])
        self.assertEqual(kwargs.get("creationflags"), 0x00000208)
        self.assertNotIn("start_new_session", kwargs)
        self.assertEqual(visualizer_calls[0].args[0][0], player._visualizer_interpreter())

    def test_windows_z_opens_a_windowed_visualizer(self):
        """Z from the player terminal must not start a console python.exe."""
        import liquid_visualizer_session as session

        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            exe = folder / "python.exe"
            windowed = folder / "pythonw.exe"
            exe.write_bytes(b"")
            windowed.write_bytes(b"")
            (folder / "scripts" / "MP_Liquid_Visualizer.py").write_text("", encoding="utf-8")
            with patch.object(player.sys, "executable", str(exe)), \
                 patch.object(player.sys, "platform", "win32"), \
                 patch.object(session.sys, "platform", "win32"), \
                 patch.dict(os.environ, {"GDK_BACKEND": "x11", "MP_LIQUID_GLASS": "1",
                                         "MP_VISUALIZER_COMPANION": "1"}, clear=False), \
                 patch.object(session, "visualizer_window_count", return_value=2), \
                 patch("MP_Audio_Player.subprocess.Popen") as popen:
                popen.return_value = MagicMock(pid=5)
                self.assertTrue(player.launch_liquid_visualizer(base_dir=folder))
            argv = popen.call_args.args[0]
            kwargs = popen.call_args.kwargs
            self.assertEqual(argv[0], str(windowed))
            self.assertEqual(kwargs.get("creationflags"), 0x00000208)
            env = kwargs["env"]
            self.assertEqual(env.get("MP_VISUALIZER_DETACHED"), "1")
            self.assertEqual(env.get("MP_VISUALIZER_CASCADE_INDEX"), "2")
            self.assertNotIn("MP_VISUALIZER_COMPANION", env)
            self.assertNotIn("GDK_BACKEND", env)
            self.assertNotIn("MP_LIQUID_GLASS", env)

    def test_windows_does_not_spawn_a_second_companion(self):
        env = dict(os.environ)
        env.pop("MP_LIQUID_VISUALIZER_STATE", None)
        env["HOME"] = self.tmp.name
        env["USERPROFILE"] = self.tmp.name
        with patch.dict(os.environ, env, clear=True), \
             patch.object(player.sys, "platform", "win32"), \
             patch("liquid_visualizer_session.companion_visualizer_pids", return_value=[1]), \
             patch("MP_Audio_Player.subprocess.Popen") as popen:
            ui = self._ui(liquid=True)
            ui._ensure_standalone_mp_visualizer({"key": "preset-four"})
        visualizer_calls = [
            call for call in popen.call_args_list
            if call.args and any("MP_Liquid_Visualizer.py" in str(part) for part in call.args[0])
        ]
        self.assertEqual(visualizer_calls, [])

    def test_linux_liquid_uses_the_separate_visualizer_window(self):
        with patch("liquid_glass_opengl.sys.platform", "linux"):
            self.assertFalse(glass_opengl.LiquidGlassRendererOpenGL.draw_player_visualizer_background(object(), 100, 100))

    def test_visualizer_waits_until_the_mapped_player_matches(self):
        previous = os.environ.get("MP_LIQUID_PLAYER_WINDOW_FILE")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "liquid_player_window.json"
            os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = str(path)
            clock = {"t": 0.0, "wall": 1_000_000.0}
            trees = {
                "text": '0x1 "MP Audio Player (Liquid Glass - OpenGL)": ()  1094x778+10+10  +10+10',
            }

            def now():
                return clock["t"]

            def wall_now():
                return clock["wall"]

            def pause(seconds):
                clock["t"] += seconds
                clock["wall"] += seconds
                if clock["t"] >= 0.4:
                    trees["text"] = '0x1 "MP Audio Player (Liquid Glass - OpenGL)": ()  1574x1258+10+10  +10+10'

            try:
                vis.publish_liquid_player_window_size(1574, 1258, pid=os.getpid())
                # The file mtime is the real clock. Pin the record age to the fake clock.
                os.utime(path, (clock["wall"], clock["wall"]))
                found = vis.wait_for_published_player_window_size(
                    timeout=2.0,
                    idle_timeout=0.2,
                    stable_for=0.3,
                    require_mapped=True,
                    now=now,
                    wall_now=wall_now,
                    sleep=pause,
                    host_running=lambda: True,
                    read_tree=lambda: trees["text"],
                )
                self.assertEqual(found, (1574, 1258))
                self.assertGreaterEqual(clock["t"], 0.4)
            finally:
                if previous is None:
                    os.environ.pop("MP_LIQUID_PLAYER_WINDOW_FILE", None)
                else:
                    os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = previous
                os.environ.pop("MP_LIQUID_GUI_WINDOW_FILE", None)

    def test_visualizer_waits_until_the_mapped_gui_matches(self):
        previous = os.environ.get("MP_LIQUID_GUI_WINDOW_FILE")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "liquid_gui_window.json"
            os.environ["MP_LIQUID_GUI_WINDOW_FILE"] = str(path)
            clock = {"t": 0.0, "wall": 1_000_000.0}
            trees = {
                "text": '0x1 "MP Audio Player (Liquid Glass - OpenGL)": ()  680x266+10+10  +10+10',
            }

            def now():
                return clock["t"]

            def wall_now():
                return clock["wall"]

            def pause(seconds):
                clock["t"] += seconds
                clock["wall"] += seconds
                if clock["t"] >= 0.4:
                    trees["text"] = '0x2 "MP Mix Manager (Liquid Glass - OpenGL)": ()  1574x1258+72+64  +72+64'

            try:
                vis.publish_liquid_gui_window_size(1574, 1258, pid=os.getpid())
                os.utime(path, (clock["wall"], clock["wall"]))
                found = vis.wait_for_published_gui_window_size(
                    timeout=2.0,
                    idle_timeout=0.2,
                    stable_for=0.3,
                    require_mapped=True,
                    now=now,
                    wall_now=wall_now,
                    sleep=pause,
                    host_running=lambda: True,
                    read_tree=lambda: trees["text"],
                )
                self.assertEqual(found, (1574, 1258))
                self.assertGreaterEqual(clock["t"], 0.4)
            finally:
                if previous is None:
                    os.environ.pop("MP_LIQUID_GUI_WINDOW_FILE", None)
                else:
                    os.environ["MP_LIQUID_GUI_WINDOW_FILE"] = previous
        # The second wait still sees the published file until the env is restored.
        # Re-run it with no file so an absent player does not invent a size.
        previous = os.environ.get("MP_LIQUID_PLAYER_WINDOW_FILE")
        with tempfile.TemporaryDirectory() as directory:
            os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = str(Path(directory) / "missing.json")
            clock = {"t": 0.0}
            try:
                missing = vis.wait_for_published_player_window_size(
                    timeout=2.0,
                    idle_timeout=0.2,
                    stable_for=0.3,
                    require_mapped=False,
                    now=lambda: clock["t"],
                    wall_now=lambda: clock["t"],
                    sleep=lambda seconds: clock.__setitem__("t", clock["t"] + seconds),
                    host_running=lambda: False,
                    read_tree=lambda: "",
                )
            finally:
                if previous is None:
                    os.environ.pop("MP_LIQUID_PLAYER_WINDOW_FILE", None)
                else:
                    os.environ["MP_LIQUID_PLAYER_WINDOW_FILE"] = previous
        self.assertIsNone(missing)

    def test_vulkan_preset_is_folded_and_shipped(self):
        raw = (vis.ROOT / "shaders" / "mp_liquid_visualizer.frag").read_text(encoding="utf-8")
        folded = vis.specialize_vulkan_source(raw, 4, march_steps=64)
        self.assertNotIn("u.preset.x", folded)
        self.assertIn("(4.0)", folded)
        self.assertIn("u.preset.w", folded)
        self.assertIn("for (int i = 0; i < 64; i++)", folded)
        self.assertIn("u.preset.x", raw)
        digest = vis._visualizer_source_digest(raw)
        meta = vis._read_preset_manifest()
        self.assertEqual(meta.get("source"), digest)
        self.assertEqual(int(meta.get("steps", -1)), 64)
        for preset_id in range(10):
            path = vis.vulkan_preset_spirv(preset_id, march_steps=64)
            self.assertIsNotNone(path, f"preset {preset_id}")
            self.assertTrue(path.read_bytes().startswith(vis._SPIRV_MAGIC))

    def test_preset_is_folded_without_changing_the_shared_source(self):
        generic = vis.opengl_visualizer_source()
        folded = vis.specialize_visualizer_source(generic, 9, march_steps=64)
        self.assertIn("uniform vec4 u_preset", generic)
        self.assertIn("u_preset.x", generic)
        self.assertIn(vis._MARCH_LOOP, generic)
        self.assertNotIn("u_preset.x", folded)
        self.assertIn("(9.0)", folded)
        self.assertIn("u_preset.w", folded)
        self.assertIn("for (int i = 0; i < 64; i++)", folded)
        self.assertNotIn("for (int i = 0; i < 84; i++)", folded)

    def test_opengl_source_does_not_reuse_the_noise3_builtin(self):
        source = vis.opengl_visualizer_source()
        self.assertIn("float valueNoise3(", source)
        self.assertNotIn("noise3(", source)

    def test_opengl_shader_links_on_this_machine(self):
        if sys.platform != "darwin" and not os.environ.get("DISPLAY") and not os.environ.get("WAYLAND_DISPLAY"):
            self.skipTest("no display")
        env = os.environ.copy()
        env["MP_LIQUID_VISUALIZER_STATE"] = str(self.state)
        result = subprocess.run(
            [sys.executable, str(Path(__file__).resolve()), "--compile-shader", str(self.state)],
            cwd=str(BASE),
            env=env,
            capture_output=True,
            text=True,
            timeout=120,
        )
        if result.returncode == 3:
            self.skipTest(result.stderr.strip() or result.stdout.strip() or "OpenGL context was not created")
        self.assertEqual(result.returncode, 0, result.stdout + "\n" + result.stderr)
        self.assertIn("VISUALIZER_SHADER_OK", result.stdout)


def compile_visualizer_shader(state_path: str) -> int:
    """Link the player visualizer in a hidden OpenGL window and draw one pixel."""
    import ctypes
    from unittest.mock import MagicMock

    os.environ["MP_LIQUID_VISUALIZER_STATE"] = state_path
    # The liquid-glass host pins PyOpenGL to GLX. This hidden window is created
    # by GLFW, which may be EGL, so let PyOpenGL detect the current context.
    os.environ.pop("PYOPENGL_PLATFORM", None)
    vis._CACHE.update(path="", mtime=None, state=None)
    if sys.platform != "darwin" and not os.environ.get("DISPLAY") and not os.environ.get("WAYLAND_DISPLAY"):
        print("no display", file=sys.stderr)
        return 3
    from mp_liquid_visualizer_vulkan import load_glfw_dll
    from OpenGL import GL

    glfw = load_glfw_dll()
    glfw.glfwInit.restype = ctypes.c_int
    glfw.glfwWindowHint.argtypes = [ctypes.c_int, ctypes.c_int]
    glfw.glfwCreateWindow.restype = ctypes.c_void_p
    glfw.glfwCreateWindow.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p]
    glfw.glfwMakeContextCurrent.argtypes = [ctypes.c_void_p]
    glfw.glfwDestroyWindow.argtypes = [ctypes.c_void_p]
    glfw.glfwTerminate.argtypes = []
    glfw.glfwDefaultWindowHints.argtypes = []
    if not glfw.glfwInit():
        print("GLFW did not start", file=sys.stderr)
        return 3
    window = None
    try:
        glfw.glfwDefaultWindowHints()
        glfw.glfwWindowHint(0x00022001, 0x00030001)
        glfw.glfwWindowHint(0x00022002, 3)
        glfw.glfwWindowHint(0x00022003, 3)
        glfw.glfwWindowHint(0x00022008, 0x00032001)
        glfw.glfwWindowHint(0x00020004, 0)
        glfw.glfwWindowHint(0x00020001, 0)
        glfw.glfwWindowHint(0x00020005, 0)
        window = glfw.glfwCreateWindow(64, 64, b"MP Visualizer shader check", None, None)
        if not window:
            print("OpenGL context was not created", file=sys.stderr)
            return 3
        glfw.glfwMakeContextCurrent(window)
        layer = vis.PlayerVisualizerLayer()
        layer._compile(GL, None)
        import numpy as np
        verts = np.array([
            -1, -1, 0, 0,
            1, -1, 1, 0,
            -1, 1, 0, 1,
            -1, 1, 0, 1,
            1, -1, 1, 0,
            1, 1, 1, 1,
        ], dtype=np.float32)
        vao = GL.glGenVertexArrays(1)
        vbo = GL.glGenBuffers(1)
        GL.glBindVertexArray(vao)
        GL.glBindBuffer(GL.GL_ARRAY_BUFFER, vbo)
        GL.glBufferData(GL.GL_ARRAY_BUFFER, verts.nbytes, verts, GL.GL_STATIC_DRAW)
        GL.glEnableVertexAttribArray(0)
        GL.glVertexAttribPointer(0, 2, GL.GL_FLOAT, GL.GL_FALSE, 16, None)
        GL.glEnableVertexAttribArray(1)
        GL.glVertexAttribPointer(1, 2, GL.GL_FLOAT, GL.GL_FALSE, 16, ctypes.c_void_p(8))
        vis.write_player_visualizer_state(True, vis.preset_by_id(0))
        renderer = MagicMock()
        renderer._vao = vao
        if not layer.draw(renderer, 64, 64):
            print(layer._error or "draw failed", file=sys.stderr)
            return 1
        GL.glFinish()
        raw = bytes(GL.glReadPixels(32, 32, 1, 1, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE))
        if len(raw) != 4 or max(raw[:3]) <= 0:
            print(f"visualizer pixel was empty: {raw!r}", file=sys.stderr)
            return 1
        print(f"VISUALIZER_SHADER_OK pixel={tuple(raw)}")
        return 0
    finally:
        if window:
            glfw.glfwDestroyWindow(window)
        glfw.glfwTerminate()


class TestStandaloneVisualizerPresentation(unittest.TestCase):
    """The standalone visualizer window must be colourful, movable and driven by keys.

    Regression, reported from the desktop shortcut: the window opened washed
    out to grey, could not be dragged, and number keys 1-9 did nothing.
    """

    def test_standalone_draw_disables_the_terminal_text_guard(self):
        """The guard dims the scene for terminal text; a standalone window has none.

        It was hard-coded on, which is what turned the whole picture grey.
        """
        src = (SCRIPTS / "liquid_player_visualizer.py").read_text(encoding="utf-8")
        # The layer must take the guard as a parameter...
        self.assertIn("def _draw_scene(", src)
        self.assertIn("text_guard", src)
        self.assertIn('GL.glUniform1f(guard, 1.0 if text_guard else 0.0)', src)
        # ...and the standalone renderer must pass False.
        self.assertIn("text_guard=False", src)
        # The hard-coded value that caused the wash must be gone.
        self.assertNotIn("GL.glUniform1f(guard, 1.0)\n", src)

    def test_text_guard_still_defaults_on_for_the_in_player_overlay(self):
        """The player draws terminal text over the scene, so it keeps the guard."""
        layer = vis.PlayerVisualizerLayer()
        state = {"active": True, "preset_id": 0, "preset_key": "cosmic_dreamworlds_liquid"}
        seen = {}
        with patch.object(layer, "_draw", side_effect=lambda *a, **k: seen.update(k) or True) as draw:
            self.assertTrue(layer.draw_with_state(object(), 64, 64, state))
        self.assertIs(seen.get("text_guard"), True)
        draw.assert_called_once()

    def test_standalone_accepts_text_guard_false(self):
        layer = vis.PlayerVisualizerLayer()
        state = {"active": True, "preset_id": 0}
        seen = {}
        with patch.object(layer, "_draw", side_effect=lambda *a, **k: seen.update(k) or True):
            self.assertTrue(layer.draw_with_state(object(), 64, 64, state, text_guard=False))
        self.assertIs(seen.get("text_guard"), False)

    def test_number_keys_reach_the_preset_switch(self):
        """GLFW key codes 1-9 (49..57) must select that keyboard slot."""
        renderer = vis.LiquidVisualizerOpenGLRenderer()
        slots = vulkan_vis.presets_by_slot()
        self.assertGreaterEqual(len(slots), 9)
        for slot_index in range(9):
            renderer._on_key(None, 49 + slot_index, 0, 1, 0)
            self.assertEqual(renderer.preset["name"], slots[slot_index]["name"],
                             f"key {slot_index + 1} did not select slot {slot_index + 1}")

    def test_drag_state_is_initialised(self):
        """The window must have drag state, or a press cannot start a drag."""
        renderer = vis.LiquidVisualizerOpenGLRenderer()
        for attr in ("_drag_active", "_drag_origin", "_drag_press_screen", "mouse_down"):
            self.assertTrue(hasattr(renderer, attr), f"missing {attr}")
        self.assertFalse(renderer._drag_active)

    def test_left_press_starts_a_drag_and_motion_moves_the_window(self):
        """Press, move and release must translate the window, not ignore it."""
        renderer = vis.LiquidVisualizerOpenGLRenderer()
        renderer.is_fullscreen = False
        renderer.screensaver = False
        renderer._cur_pos = (400, 300)
        renderer._drag_active = False
        renderer._last_click_at = 0.0
        renderer._last_click_pos = None
        renderer.set_window_pos = MagicMock()
        renderer.root_pointer = MagicMock(return_value=(1000, 500))

        renderer._on_mouse(None, 0, 1, 0)          # GLFW_PRESS, left button
        self.assertTrue(renderer._drag_active)
        self.assertTrue(renderer.mouse_down)
        self.assertEqual(renderer._drag_press_screen, (1000, 500))
        self.assertEqual(renderer._drag_origin, (400, 300))

        # Pointer moves up-left; the cursor callback drives the window.
        renderer.root_pointer = MagicMock(return_value=(880, 430))
        renderer._on_cursor(None, 5.0, 5.0)
        renderer.set_window_pos.assert_called_once_with(400 - 120, 300 - 70)

        renderer._on_mouse(None, 0, 0, 0)          # release
        self.assertFalse(renderer._drag_active)

    def test_fullscreen_window_does_not_start_a_drag(self):
        renderer = vis.LiquidVisualizerOpenGLRenderer()
        renderer.is_fullscreen = True
        renderer.screensaver = False
        renderer._drag_active = False
        renderer._last_click_at = 0.0
        renderer._last_click_pos = None
        renderer.root_pointer = MagicMock(return_value=(10, 20))
        renderer._on_mouse(None, 0, 1, 0)
        self.assertFalse(renderer._drag_active)

    def test_windows_root_pointer_reads_the_os_cursor(self):
        """Dragging needs screen coordinates.

        The window-relative fallback (window position + cursor position) is
        self-cancelling while dragging: the window follows the pointer, so the
        delta stays zero and the window cannot be moved. Windows has to ask
        the OS, which is what the Vulkan renderer already did.
        """
        renderer = object.__new__(vis.LiquidVisualizerOpenGLRenderer)
        renderer._cur_pos = (160, 80)
        renderer.cursor = (0.0, 0.0)

        def _get_cursor_pos(pointer):
            pointer._obj.x = 640
            pointer._obj.y = 360
            return 1

        user32 = MagicMock()
        user32.GetCursorPos.side_effect = _get_cursor_pos
        with patch("sys.platform", "win32"), \
             patch("ctypes.windll", MagicMock(user32=user32), create=True):
            self.assertEqual(renderer.root_pointer(), (640, 360))

    def _fullscreen_renderer(self):
        renderer = object.__new__(vis.LiquidVisualizerOpenGLRenderer)
        glfw = MagicMock()
        window = MagicMock()
        monitor = MagicMock()
        mode = MagicMock()
        mode.contents.width = 1920
        mode.contents.height = 1080
        mode.contents.refreshRate = 60
        glfw.glfwGetPrimaryMonitor.return_value = monitor
        glfw.glfwGetVideoMode.return_value = mode

        def _get_pos(_window, px, py):
            px._obj.value = 160
            py._obj.value = 80

        glfw.glfwGetWindowPos.side_effect = _get_pos
        renderer._glfw = glfw
        renderer._window = window
        renderer._cur_pos = (160, 80)
        renderer._size = (700, 700)
        renderer._span_bounds = None
        renderer.is_fullscreen = False
        renderer._fullscreen_monitor_mode = False
        renderer.width = 700
        renderer.height = 700
        renderer.span_monitor = lambda: None
        return renderer, glfw, window, monitor

    def test_windows_fullscreen_asks_for_a_real_monitor_mode(self):
        """Resizing a borderless window leaves the taskbar on top.

        The user saw a strip of the desktop at the bottom of the screen; only
        ``glfwSetWindowMonitor`` makes Windows hide the taskbar, which is what
        the Vulkan renderer does.
        """
        renderer, glfw, window, monitor = self._fullscreen_renderer()
        with patch("sys.platform", "win32"):
            self.assertTrue(renderer.toggle_fullscreen())
        glfw.glfwSetWindowMonitor.assert_called_once_with(
            window, monitor, 0, 0, 1920, 1080, 60
        )
        self.assertTrue(renderer._fullscreen_monitor_mode)

    def test_leaving_fullscreen_passes_a_null_monitor(self):
        """GLFW only drops fullscreen through SetWindowMonitor(NULL, ...)."""
        renderer, glfw, window, _monitor = self._fullscreen_renderer()
        with patch("sys.platform", "win32"):
            renderer.toggle_fullscreen()
            self.assertFalse(renderer.toggle_fullscreen())
        args = glfw.glfwSetWindowMonitor.call_args[0]
        self.assertIsNone(args[1], "leaving fullscreen must pass a NULL monitor")
        self.assertEqual(args[2:], (160, 80, 700, 700, 0))

    def test_fullscreen_uses_the_monitor_under_the_window(self):
        """Z on a moved window must fill that window's monitor, not the primary.

        ``glfwGetPrimaryMonitor`` made every visualizer in a multi-monitor
        setup snap to the same display (and the window manager then clipped it
        to that display's work area).
        """
        renderer, glfw, window, primary = self._fullscreen_renderer()
        secondary = MagicMock()
        mode = MagicMock()
        mode.contents.width = 1920
        mode.contents.height = 1200
        mode.contents.refreshRate = 60

        def _mode_for(mon):
            return mode

        def _pos_for(mon, px, py):
            px._obj.value = 1920
            py._obj.value = 0

        glfw.glfwGetVideoMode.side_effect = _mode_for
        glfw.glfwGetMonitorPos.side_effect = _pos_for
        renderer._window_monitor = lambda: (secondary, (1920, 0, 1920, 1200))
        glfw.glfwGetPrimaryMonitor.return_value = primary
        with patch("sys.platform", "linux"):
            self.assertTrue(renderer.toggle_fullscreen())
        glfw.glfwSetWindowMonitor.assert_called_once_with(
            window, secondary, 0, 0, 1920, 1200, 60
        )
        self.assertTrue(renderer._fullscreen_monitor_mode)

    def test_window_pos_reads_the_live_glfw_position(self):
        """A WM/monitor move must not leave monitor selection on a stale point."""
        renderer = object.__new__(vis.LiquidVisualizerOpenGLRenderer)
        glfw = MagicMock()
        renderer._glfw = glfw
        renderer._window = MagicMock()
        renderer._cur_pos = (10, 20)

        def _get_pos(_window, px, py):
            px._obj.value = 4000
            py._obj.value = 200

        glfw.glfwGetWindowPos.side_effect = _get_pos
        self.assertEqual(renderer.window_pos(), (4000, 200))
        self.assertEqual(renderer._cur_pos, (4000, 200))

    def test_refresh_probe_restores_the_shared_glfw_prototype(self):
        """``monitor_refresh_hz`` must not leave GetVideoMode returning a raw pointer.

        The visualizer shares one libglfw handle with the liquid-glass host.
        A leftover ``c_void_p`` return type made ``mode.contents`` fail, so the
        fullscreen path silently fell back to the primary monitor.
        """
        import liquid_glass_opengl as glass

        glfw = MagicMock()
        before_restype = object()
        before_argtypes = [object()]
        glfw.glfwGetVideoMode.restype = before_restype
        glfw.glfwGetVideoMode.argtypes = before_argtypes
        glfw.glfwGetPrimaryMonitor.return_value = 0
        glass.monitor_refresh_hz(glfw)
        self.assertIs(glfw.glfwGetVideoMode.restype, before_restype)
        self.assertIs(glfw.glfwGetVideoMode.argtypes, before_argtypes)

    def test_glfw_is_pinned_to_x11_on_linux(self):
        """A Wayland GLFW window has no X11 handle, so it cannot be placed or moved."""
        src = (SCRIPTS / "liquid_player_visualizer.py").read_text(encoding="utf-8")
        self.assertIn("glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_X11)", src)
        self.assertIn('os.environ.setdefault("PYOPENGL_PLATFORM", "glx")', src)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--compile-shader":
        raise SystemExit(compile_visualizer_shader(sys.argv[2] if len(sys.argv) > 2 else ""))
    unittest.main()
