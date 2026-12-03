"""Golden Gate window surface and the 90% opening opacity for this theme."""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))


class TestGoldenGateWindowOpacity(unittest.TestCase):
    def test_this_theme_opens_at_ninety_percent(self):
        from liquid_glass_slider import adopt_theme_window_opacity, theme_window_opacity
        from scripts.liquid_glass_opengl import LiquidGlassRendererOpenGL
        from scripts.liquid_glass_vulkan import LiquidGlassRenderer as Vulkan

        self.assertEqual(theme_window_opacity("apple_macos_x_classic"), 0.90)
        self.assertEqual(theme_window_opacity("golden gate"), 0.90)
        self.assertEqual(theme_window_opacity("Apple MacOS X Classic Liquid Glass (M)"), 0.90)
        self.assertIsNone(theme_window_opacity("dreamworlds_ultra"))
        self.assertIsNone(theme_window_opacity("ms_windows_95_gui"))
        # The shared default stays put. Only this theme moves the slider.
        self.assertEqual(LiquidGlassRendererOpenGL.clear_opacity, 0.70)
        self.assertEqual(Vulkan.clear_opacity, 0.70)

    def test_selecting_the_theme_sets_the_pane_and_the_thumb(self):
        from liquid_glass_slider import adopt_theme_window_opacity

        class Pane:
            clear_opacity = 0.70
            slider_val = 0.80

        pane = Pane()
        self.assertTrue(adopt_theme_window_opacity(pane, "apple_macos_x_classic"))
        self.assertEqual(pane.clear_opacity, 0.90)
        self.assertEqual(pane.slider_val, 0.90)
        pane.clear_opacity = 0.40
        pane.slider_val = 0.40
        self.assertFalse(adopt_theme_window_opacity(pane, "apple_macos_x_classic"))
        self.assertEqual(pane.clear_opacity, 0.40)

    def test_a_drag_is_not_overwritten(self):
        from liquid_glass_slider import adopt_theme_window_opacity

        class Pane:
            clear_opacity = 0.70
            slider_val = 0.70
            _slider_dragging = True

        pane = Pane()
        self.assertFalse(adopt_theme_window_opacity(pane, "golden_gate"))
        self.assertEqual(pane.clear_opacity, 0.70)

    def test_another_theme_does_not_move_a_chosen_opacity(self):
        from liquid_glass_slider import adopt_theme_window_opacity

        class Pane:
            clear_opacity = 0.90
            slider_val = 0.90

        pane = Pane()
        self.assertFalse(adopt_theme_window_opacity(pane, "sensorium"))
        self.assertEqual(pane.clear_opacity, 0.90)


class TestGoldenGateWindowSurface(unittest.TestCase):
    def test_every_backend_paints_the_pinstripe_and_the_traffic_lights(self):
        gl = (ROOT / "shaders" / "liquid_glass_gl.frag").read_text(encoding="utf-8")
        vk = (ROOT / "shaders" / "liquid_glass.frag").read_text(encoding="utf-8")
        metal = (ROOT / "shaders" / "liquid_glass_metal.metal").read_text(encoding="utf-8")
        for name, src in (("OpenGL", gl), ("Vulkan", vk), ("Metal", metal)):
            self.assertIn("goldenGate", src, name)
            self.assertIn("0.1020, 0.3922, 0.7686", src, name)
            self.assertIn("0.8941, 0.9333, 0.9725", src, name)
            self.assertIn("Clear liquid glass effect", src, name)
            self.assertNotIn("float bead", src, name)
            self.assertNotIn("float glint", src, name)
        for src in (gl, vk):
            self.assertIn("float alpha = 0.50 *", src)
            self.assertIn("alpha *= u.themeC.w;", src)
            self.assertIn("smoothstep(0.84, 1.0, requested)", src)
            self.assertIn("alpha = mix(alpha, rim, solid)", src)

    def test_the_close_control_stays_on_the_mp_corner(self):
        gl = (ROOT / "shaders" / "liquid_glass_gl.frag").read_text(encoding="utf-8")
        self.assertIn("u.res.x - margin * 0.72", gl)
        self.assertLess(gl.index("goldenGate > 0.5"), gl.index("u.res.x - margin * 0.72"))
