#!/usr/bin/env python3
"""The Windows Liquid Player must show the bright companion, not a dark copy.

The companion MP Visualizer is a separate window bonded onto the player's exact
rectangle. The OpenGL host used to paint *its own* copy of the scene into the
player framebuffer, on top of that window. The in-window copy keeps the terminal
text guard, which lifts dark ink and washes the frame toward a near-black pane,
so the composite measured roughly 55/255 where the companion on its own measures
about 131/255. That is the "MP Visualisation window behind the player is nearly
black" report.

The fix: when a bonded companion already fills the player, the host draws only
its themed glass pane and lets the bright window show through. Linux already
worked this way; Windows now matches.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent
for _p in (ROOT, ROOT / "scripts"):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))
        sys.path.insert(0, str(_p / "scripts"))

import liquid_glass_opengl
import liquid_visualizer_session as session


class CompanionDetectionTest(unittest.TestCase):
    """``bonded_companion_behind`` matches a companion on the host rectangle."""

    def _renderer(self):
        renderer = object.__new__(liquid_glass_opengl.LiquidGlassRendererOpenGL)
        renderer.allow_player_visualizer = True
        return renderer

    def test_a_companion_on_the_player_rectangle_suppresses_the_copy(self):
        renderer = self._renderer()
        with patch.object(liquid_glass_opengl, "is_windows", return_value=True), \
             patch.object(renderer, "win32_window", return_value=0x1000), \
             patch.object(renderer, "_player_vis_layer", None, create=True), \
             patch.object(session, "bonded_companion_behind", return_value=True):
            with patch("liquid_player_visualizer.PlayerVisualizerLayer") as layer_cls:
                layer_cls.return_value.draw.return_value = True
                drew = renderer.draw_player_visualizer_background(640, 480)
        self.assertFalse(drew, "the bright companion already supplies the scene")
        layer_cls.assert_not_called()

    def test_no_companion_keeps_the_in_window_layer(self):
        renderer = self._renderer()
        layer = MagicMock()
        layer.draw.return_value = True
        renderer._player_vis_layer = layer
        with patch.object(liquid_glass_opengl, "is_windows", return_value=True), \
             patch.object(renderer, "win32_window", return_value=0x1000), \
             patch.object(session, "bonded_companion_behind", return_value=False):
            drew = renderer.draw_player_visualizer_background(640, 480)
        self.assertTrue(drew)
        layer.draw.assert_called_once()

    def test_the_answer_is_cached_between_frames(self):
        """60 fps must not enumerate every top-level window 60 times a second."""
        renderer = self._renderer()
        renderer._player_vis_layer = MagicMock()
        renderer._player_vis_layer.draw.return_value = True
        with patch.object(liquid_glass_opengl, "is_windows", return_value=True), \
             patch.object(renderer, "win32_window", return_value=0x1000), \
             patch.object(session, "bonded_companion_behind", return_value=True) as probe:
            for _ in range(30):
                renderer.draw_player_visualizer_background(640, 480)
        self.assertEqual(probe.call_count, 1)

    def test_linux_still_never_draws_the_in_window_layer(self):
        with patch.object(liquid_glass_opengl.sys, "platform", "linux"):
            self.assertFalse(
                liquid_glass_opengl.LiquidGlassRendererOpenGL.draw_player_visualizer_background(
                    self._renderer(), 640, 480))


class CompanionRectangleTest(unittest.TestCase):
    """The helper itself, independent of the host."""

    def test_a_free_floating_window_is_not_a_companion(self):
        host = {"left": 100, "top": 100, "width": 800, "height": 600}
        other = {"left": 2000, "top": 100, "width": 700, "height": 700}
        self.assertFalse(session._rects_match(host, other, 8))

    def test_the_companion_rectangle_matches_the_host(self):
        host = {"left": 72, "top": 64, "width": 1094, "height": 778}
        companion = {"left": 72, "top": 64, "width": 1094, "height": 778}
        self.assertTrue(session._rects_match(host, companion, 8))

    def test_a_near_rect_is_tolerated_but_a_small_window_is_not(self):
        host = {"left": 72, "top": 64, "width": 1094, "height": 778}
        near = {"left": 74, "top": 66, "width": 1092, "height": 776}
        small = {"left": 160, "top": 80, "width": 700, "height": 700}
        self.assertTrue(session._rects_match(host, near, 8))
        self.assertFalse(session._rects_match(host, small, 8))

    def test_a_collapsed_or_unreadable_box_never_matches(self):
        host = {"left": 72, "top": 64, "width": 1094, "height": 778}
        self.assertFalse(session._rects_match(host, {"left": 72, "top": 64, "width": 0, "height": 778}, 8))
        self.assertFalse(session._rects_match(host, {}, 8))


class ProcfsGuardTest(unittest.TestCase):
    """A stray ``proc`` directory on Windows must not enable the Linux probes.

    A test fixture left ``X:\\proc`` (with only ``nope/`` inside) on the drive
    the project lives on. ``Path("/proc").is_dir()`` then returned True under
    Windows, so the host liveness probes ran, found no Linux process entries,
    and the companion window closed itself about fifteen seconds after launch.
    """

    def test_a_windows_host_never_uses_procfs(self):
        with patch.object(session.sys, "platform", "win32"):
            self.assertFalse(session.procfs_available())

    def test_a_darwin_host_never_uses_procfs(self):
        with patch.object(session.sys, "platform", "darwin"):
            self.assertFalse(session.procfs_available())

    def test_linux_requires_the_self_entry(self):
        with patch.object(session.sys, "platform", "linux"), \
             patch.object(session.Path, "is_dir", return_value=False):
            self.assertFalse(session.procfs_available())
        with patch.object(session.sys, "platform", "linux"), \
             patch.object(session.Path, "is_dir", return_value=True):
            self.assertTrue(session.procfs_available())

    def test_the_host_liveness_probe_returns_none_off_linux(self):
        import liquid_player_visualizer as lpv
        with patch.object(lpv.sys, "platform", "win32"):
            self.assertIsNone(lpv._glass_host_running(False))
            self.assertIsNone(lpv.liquid_player_host_running())

    def test_the_bond_does_not_treat_a_stray_proc_dir_as_a_dead_host(self):
        """The regression that closed the companion: it must read None, not False."""
        import visualizer_player_bond as bond
        renderer = object.__new__(bond.PlayerBondMixin)
        with patch.object(bond.sys, "platform", "win32"), \
             patch.object(session, "procfs_available", return_value=False):
            self.assertIsNone(renderer._bond_host_running())


if __name__ == "__main__":
    unittest.main()
