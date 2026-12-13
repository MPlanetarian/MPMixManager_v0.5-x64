#!/usr/bin/env python3
"""
Unit tests for automatic random visualizer launch when running MP Liquid Player.
Verifies:
  1. Preset random selection in mp_liquid_visualizer_vulkan.py.
  2. Stream of Frequency preset accessibility.
  3. ensure_random_visualizer_started() single-instance guard and process spawn.
  4. --no-visualizer flag handling.
  5. Shell scripts (Mix_Archive_Manager.sh, scripts/launch_liquid_glass.sh) integration.
"""

import os
import signal
import subprocess
import sys
import unittest
from tests.mp_test_display import HAS_DISPLAY
from pathlib import Path
from unittest.mock import patch, MagicMock

ROOT_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT_DIR))
sys.path.insert(0, str(ROOT_DIR / "scripts"))

import liquid_visualizer_session as vis_session

import mp_liquid_visualizer_vulkan as vis_mod
import MP_Audio_Player_Liquid_Glass_OpenGL as opengl_glass
import MP_Audio_Player_Liquid_Glass as vulkan_glass
try:
    import MP_Audio_Player_Liquid_Glass_macOS as macos_glass
except ImportError:  # macOS host imports pty/termios, which Windows does not have.
    macos_glass = None


class TestAutoStartVisualizerOnLiquidPlayer(unittest.TestCase):
    def test_random_preset_selection(self):
        """get_active_preset('random') should return valid presets and exhibit variance across draws."""
        samples = set()
        for _ in range(50):
            preset = vis_mod.get_active_preset("random")
            self.assertIn("key", preset)
            self.assertIn("name", preset)
            samples.add(preset["key"])
        # With 6 presets and 50 draws, probability of getting only 1 preset is astronomically small
        self.assertGreater(len(samples), 1)

    def test_random_preset_aliases(self):
        """Aliases like 'rand', 'rnd', 'any', 'shuffle' should all trigger random selection."""
        for alias in ("rand", "rnd", "any", "shuffle", "-1"):
            preset = vis_mod.get_active_preset(alias)
            self.assertIn(preset["key"], [p["key"] for p in vis_mod.VISUALIZER_PRESETS])

    def test_stream_of_frequency_preset(self):
        """Preset Stream of Frequency (internal ID 5, 1-based index 6) is correctly registered and resolvable.

        The bare words "stream of frequency" now resolve to the newer Dynamic
        Waves river, so this test addresses the original preset by its key.
        """
        preset_by_idx = vis_mod.get_active_preset("6")
        self.assertEqual(preset_by_idx["key"], "stream_of_frequency")
        self.assertEqual(preset_by_idx["name"], "Stream of Frequency")
        self.assertEqual(preset_by_idx["id"], 5)

        preset_by_key = vis_mod.get_active_preset("stream_of_frequency")
        self.assertEqual(preset_by_key["id"], 5)

        preset_by_name = vis_mod.get_active_preset("Stream of Frequency")
        # Input is lower-cased before matching, so a case-sensitive name cannot
        # pick the older preset apart from the pair; the key is the way to ask
        # for it, and the shorthand belongs to the river.
        self.assertEqual(preset_by_name["key"], "stream_of_frequency_dynamic_waves")
        self.assertEqual(waves_id_check := vis_mod.get_active_preset(
            "stream_of_frequency")["id"], 5)
        self.assertNotEqual(waves_id_check, vis_mod.STREAM_WAVES_HORIZONTAL_ID)

    @patch("subprocess.Popen")
    def test_ensure_random_visualizer_skips_when_already_running(self, mock_popen):
        """ensure_random_visualizer_started should return False if already running.

        The probe is scoped to this host's *own* companion. A bare pgrep for
        any visualizer used to answer "already running" for MP Gui just because
        a Liquid Player was open, so the GUI never spawned its own window.

        On Windows the shortcut starts the companion first. Finding that
        process must still mark the window visible, or a saved off state
        leaves it hidden behind the player. The mark is mocked so this test
        never writes the user's state file.
        """
        with patch("subprocess.check_output", return_value="4242\n"), \
             patch("liquid_player_visualizer.mark_player_visualizer_attached") as mark, \
             patch.object(opengl_glass, "_companion_already_running", return_value=True), \
             patch.dict(os.environ, {"MP_GUI_SESSION": "", "MP_LIQUID_GLASS_MANAGER": ""}, clear=False):
            started = opengl_glass.ensure_random_visualizer_started()
        self.assertFalse(started)
        mock_popen.assert_not_called()
        if sys.platform == "win32":
            mark.assert_called_once()
            self.assertIs(mark.call_args.kwargs.get("visible"), True)
        else:
            mark.assert_not_called()

        # The same probe drives the Vulkan and macOS hosts.
        for module in (vulkan_glass, macos_glass):
            if module is None:
                continue
            mock_popen.reset_mock()
            with patch("subprocess.check_output", return_value="4242\n"), \
                 patch("liquid_player_visualizer.mark_player_visualizer_attached") as mark, \
                 patch.object(module, "_companion_already_running", return_value=True), \
                 patch.dict(os.environ, {"MP_GUI_SESSION": "", "MP_LIQUID_GLASS_MANAGER": ""}, clear=False):
                started = module.ensure_random_visualizer_started()
            self.assertFalse(started)
            mock_popen.assert_not_called()
            if sys.platform == "win32" and module is vulkan_glass:
                mark.assert_called_once()
                self.assertIs(mark.call_args.kwargs.get("visible"), True)
            else:
                mark.assert_not_called()

    @patch("subprocess.Popen")
    def test_ensure_random_visualizer_spawns_when_not_running(self, mock_popen):
        """ensure_random_visualizer_started should spawn visualizer with --preset random when not running."""
        mock_proc = MagicMock(pid=12345)
        mock_popen.return_value = mock_proc

        with patch.object(opengl_glass, "_companion_already_running", return_value=False), \
             patch("subprocess.check_output", return_value=""), \
             patch("liquid_player_visualizer.mark_player_visualizer_attached") as mark, \
             patch.dict(os.environ, {"MP_GUI_SESSION": "", "MP_LIQUID_GLASS_MANAGER": ""}, clear=False):
            started = opengl_glass.ensure_random_visualizer_started()
        self.assertTrue(started)
        mock_popen.assert_called_once()
        args, kwargs = mock_popen.call_args
        cmd = args[0]
        self.assertIn("--preset", cmd)
        self.assertIn("random", cmd)
        mark.assert_called()
        self.assertIs(mark.call_args.kwargs.get("visible"), True)

    def test_windows_running_companion_is_shown_without_a_second_process(self):
        """A companion the shortcut already started must be shown, not duplicated."""
        for module in (opengl_glass, vulkan_glass):
            with self.subTest(host=module.__name__):
                with patch.object(module.sys, "platform", "win32"), \
                     patch.object(module, "IS_WIN", True, create=True), \
                     patch("subprocess.check_output", return_value="4242\n"), \
                     patch("subprocess.Popen") as popen, \
                     patch("liquid_player_visualizer.mark_player_visualizer_attached") as mark, \
                     patch.dict(os.environ, {"MP_GUI_SESSION": "", "MP_LIQUID_GLASS_MANAGER": ""}, clear=False):
                    started = module.ensure_random_visualizer_started()
                self.assertFalse(started)
                popen.assert_not_called()
                mark.assert_called_once()
                self.assertIs(mark.call_args.kwargs.get("visible"), True)

    def test_windows_manager_does_not_unhide_the_player_companion(self):
        """MP Gui finding a visualizer already up must leave the player's flag alone."""
        for module in (opengl_glass, vulkan_glass):
            with self.subTest(host=module.__name__):
                with patch.object(module.sys, "platform", "win32"), \
                     patch.object(module, "IS_WIN", True, create=True), \
                     patch("subprocess.check_output", return_value="4242\n"), \
                     patch("subprocess.Popen") as popen, \
                     patch("liquid_player_visualizer.mark_player_visualizer_attached") as mark, \
                     patch.dict(os.environ, {"MP_GUI_SESSION": "1"}, clear=False):
                    started = module.ensure_random_visualizer_started()
                self.assertFalse(started)
                popen.assert_not_called()
                mark.assert_not_called()

    @unittest.skipUnless(HAS_DISPLAY, "GUI widgets need a display")
    def test_z_key_in_opengl_host_opens_a_visualizer_window(self):
        """Pressing Z in the OpenGL host (the Linux default) must open a new visualizer.

        The OpenGL host used to handle only K, so Z fell through to the child
        terminal and no window ever appeared.
        """
        host = object.__new__(opengl_glass.GlassHost)
        for keyval in (0x7A, 0x5A):  # Gdk.KEY_z, Gdk.KEY_Z
            event = MagicMock()
            event.keyval = keyval
            event.state = 0
            with patch.object(opengl_glass, "spawn_new_visualizer") as spawn:
                handled = host._on_key_press(None, event)
            self.assertTrue(handled, "Z must be consumed by the host")
            spawn.assert_called_once()

    @unittest.skipUnless(sys.platform.startswith("linux"),
                         "the standalone companion is a Linux feature")
    def test_spawn_new_visualizer_opens_even_when_one_is_running(self):
        """Z must open a new window even if a visualizer process already exists."""
        with patch("subprocess.Popen") as popen, \
             patch("subprocess.run") as run:
            popen.return_value = MagicMock(pid=4321)
            run.return_value = MagicMock(returncode=0)  # pgrep says one is running
            started = opengl_glass.spawn_new_visualizer()
        self.assertTrue(started)
        popen.assert_called_once()
        cmd = popen.call_args[0][0]
        self.assertIn("--preset", cmd)
        self.assertIn("random", cmd)
        # The running-process probe must not short-circuit an explicit Z press.
        run.assert_not_called()

    def test_spawn_new_visualizer_is_defined_for_every_liquid_host(self):
        """Both Linux hosts and the macOS host must expose the Z spawner."""
        hosts = [opengl_glass, vulkan_glass]
        if macos_glass is not None:
            hosts.append(macos_glass)
        for module in hosts:
            self.assertTrue(callable(getattr(module, "spawn_new_visualizer", None)),
                            f"{module.__name__} has no spawn_new_visualizer")

    def test_z_spawn_strips_gtk_x11_vars_that_kill_the_visualizer(self):
        """Z must not hand GDK_BACKEND/PYOPENGL_PLATFORM to the visualizer child.

        The GTK glass host pins GDK_BACKEND=x11 and PYOPENGL_PLATFORM=glx so its
        window can be parented by XID. On a Wayland session those two variables
        make the spawned GLFW visualizer die before it draws:

            libdecor-gtk-WARNING: Failed to initialize GTK
            OpenGL.error.Error: Attempt to retrieve context when no valid context

        Pressing Z then returns success while no window ever appears. Both Linux
        hosts must strip them from the child environment.
        """
        with patch.dict(os.environ, {"GDK_BACKEND": "x11",
                                     "PYOPENGL_PLATFORM": "glx"}, clear=False):
            for module in (opengl_glass, vulkan_glass):
                env = module._visualizer_env()
                self.assertNotIn("GDK_BACKEND", env,
                                 f"{module.__name__} leaks GDK_BACKEND to the visualizer")
                self.assertNotIn("PYOPENGL_PLATFORM", env,
                                 f"{module.__name__} leaks PYOPENGL_PLATFORM to the visualizer")
                # Unrelated variables must survive the filter.
                self.assertIn("PATH", env)

    def test_z_spawn_passes_filtered_env_to_popen(self):
        """The filtered environment must actually reach subprocess.Popen."""
        with patch.dict(os.environ, {"GDK_BACKEND": "x11",
                                     "PYOPENGL_PLATFORM": "glx"}, clear=False):
            for module in (opengl_glass, vulkan_glass):
                with patch("subprocess.Popen") as popen:
                    popen.return_value = MagicMock(pid=999)
                    self.assertTrue(module.spawn_new_visualizer())
                kwargs = popen.call_args[1]
                self.assertIn("env", kwargs,
                              f"{module.__name__} spawns without an env= override")
                self.assertNotIn("GDK_BACKEND", kwargs["env"])
                self.assertNotIn("PYOPENGL_PLATFORM", kwargs["env"])

    def test_launch_scripts_contain_random_visualizer_spawn(self):
        """Check launch_liquid_glass.sh and Mix_Archive_Manager.sh for visualizer spawn logic."""
        launch_script = ROOT_DIR / "scripts" / "launch_liquid_glass.sh"
        self.assertTrue(launch_script.is_file())
        content = launch_script.read_text(encoding="utf-8")
        self.assertIn("--preset random", content)
        self.assertIn("MP_Liquid_Visualizer", content)

        mgr_script = ROOT_DIR / "scripts" / "Mix_Archive_Manager.sh"
        self.assertTrue(mgr_script.is_file())
        mgr_content = mgr_script.read_text(encoding="utf-8")
        self.assertIn("launch_mp_audio_player_liquid_glass", mgr_content)
        # The menu must not start a new visualizer after the player returns.
        # That window is closed by the player itself.
        self.assertNotIn('nohup "$py_bin" "$vis_py" --preset random', mgr_content)
        for name in (
            "MP_Audio_Player_Liquid_Glass_OpenGL.py",
            "MP_Audio_Player_Liquid_Glass.py",
            "MP_Audio_Player_Liquid_Glass_macOS.py",
        ):
            text = (ROOT_DIR / name).read_text(encoding="utf-8")
            self.assertIn("stop_companion_for_mode(", text)

    @patch("liquid_visualizer_session._signal_visualizer")
    @patch("liquid_visualizer_session._alive", return_value=False)
    @patch("liquid_visualizer_session.visualizer_pids", return_value=[4242])
    @patch("liquid_visualizer_session._visualizer_is_gui_companion", return_value=False)
    @patch("liquid_visualizer_session._other_host_window_running", return_value=False)
    def test_player_exit_stops_the_visualizer(self, _other, _is_gui, _pids, _alive, signal_vis):
        vis_session.stop_companion_visualizer()
        signal_vis.assert_called_once_with(4242, signal.SIGTERM)

    @patch("liquid_visualizer_session._signal_visualizer")
    @patch("liquid_visualizer_session._alive", return_value=False)
    @patch("liquid_visualizer_session.visualizer_pids", return_value=[4242])
    @patch("liquid_visualizer_session._visualizer_is_gui_companion", return_value=False)
    @patch("liquid_visualizer_session._other_host_window_running", return_value=True)
    def test_player_exit_leaves_visualizer_when_another_player_is_open(
            self, _other, _is_gui, _pids, _alive, signal_vis):
        vis_session.stop_companion_visualizer()
        signal_vis.assert_not_called()

    def test_quiet_kwargs_pin_stdin_so_a_dead_console_handle_is_not_inherited(self):
        """The close path must never inherit the host's stale stdin handle.

        The glass host AttachConsole()s the embedded player and then
        FreeConsole()s. GetStdHandle keeps returning the old values, but they
        are no longer valid for this process, so subprocess raises
            OSError: [WinError 6] The handle is invalid
        while duplicating stdin. It hit taskkill on exit and was reported as
        "MP Gui could not start".
        """
        with patch.object(vis_session.sys, "platform", "win32"):
            kwargs = vis_session._quiet_kwargs()
        self.assertEqual(kwargs.get("stdin"), subprocess.DEVNULL)
        self.assertEqual(kwargs.get("creationflags"), 0x08000000)

    def test_non_windows_quiet_kwargs_add_no_windows_only_keys(self):
        with patch.object(vis_session.sys, "platform", "darwin"):
            self.assertEqual(vis_session._quiet_kwargs(), {})


if __name__ == "__main__":
    unittest.main()
