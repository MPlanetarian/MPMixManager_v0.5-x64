#!/usr/bin/env python3
"""The macOS overlay must render like the Windows console it mirrors.

The Liquid Player is one console program drawn into two different hosts: a
Windows conhost and a macOS OpenGL histogram texture. After the Windows 10
work the macOS host drifted in four visible ways, and each is pinned here:

  * the text looked bold, because every glyph was painted twice (a black copy
    offset by one pixel under the coloured one);
  * the equaliser came out as grey mud, because the pale-pane "darken light
    ink" rule flattened every bright spectrum hue;
  * the equaliser columns were striped instead of solid, because block glyphs
    were drawn from the font instead of filling the cell;
  * the advance was 7.8 px in a 9 px cell, so columns never lined up with the
    grid the player draws into.

These tests only need Pillow, so they run on every platform.
"""

import sys
import types
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

BASE_DIR = Path(__file__).resolve().parent.parent

# The macOS host imports pty/termios/fcntl at module scope. They do not exist on
# Windows, and the overlay code under test does not use them, so stub them.
for _name in ("pty", "termios", "fcntl"):
    if _name in sys.modules:
        continue
    # Only stub on a platform that lacks these modules (Windows). On macOS and
    # Linux the real ones must load, or a module imported later sees the stub
    # (termios.TCSAFLUSH, for example, would be missing).
    try:
        __import__(_name)
        continue
    except ImportError:
        pass
    _mod = types.ModuleType(_name)
    _mod.openpty = lambda: (0, 0)
    _mod.TIOCSWINSZ = 0
    _mod.ioctl = lambda *args, **kwargs: None
    sys.modules[_name] = _mod

if str(BASE_DIR) not in sys.path:
    sys.path.insert(0, str(BASE_DIR))
    sys.path.insert(0, str(BASE_DIR / "scripts"))


def _load_host():
    """Import the macOS host, or None when this machine cannot load its GL libs."""
    try:
        from MP_Audio_Player_Liquid_Glass_OpenGL_macOS import TerminalOverlay
        return TerminalOverlay
    except Exception:
        return None


TerminalOverlay = _load_host()


def _ink_pixels(image):
    """Count pixels that carry visible ink, whatever the image mode."""
    mask = image.convert("RGBA").getchannel("A")
    return sum(1 for value in mask.getdata() if value > 8)


def _cell_image(font, ch, size=(11, 20)):
    from PIL import ImageDraw
    image = Image.new("L", size, 0)
    ImageDraw.Draw(image).text((0, 0), ch, fill=255, font=font)
    return image


@unittest.skipIf(TerminalOverlay is None, "macOS host cannot be imported here")
class TestMacosOverlayTextWeight(unittest.TestCase):
    def test_a_glyph_is_drawn_once_not_twice(self):
        """No drop shadow: one glyph at the cell origin.

        The old pipeline drew ``d.text((1, 1), ch, black)`` and then
        ``d.text((0, 0), ch, colour)``. Two offset copies of the same outline
        read as a bold face. Drawing the same glyph once must use meaningfully
        less ink than two offset copies.
        """
        from PIL import ImageDraw

        overlay = TerminalOverlay(cols=4, rows=2)
        once = Image.new("RGBA", (13, 21), (0, 0, 0, 0))
        ImageDraw.Draw(once).text((1, 1), "H", fill=(20, 20, 20, 255),
                                  font=overlay.font)
        twice = Image.new("RGBA", (13, 21), (0, 0, 0, 0))
        draw = ImageDraw.Draw(twice)
        draw.text((1, 1), "H", fill=(0, 0, 0, 240), font=overlay.font)
        draw.text((0, 0), "H", fill=(20, 20, 20, 255), font=overlay.font)
        self.assertGreater(_ink_pixels(twice), _ink_pixels(once) * 1.3)

        # The host must use the single-pass path.
        source = (BASE_DIR / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py").read_text(
            encoding="utf-8")
        block = source.split("def _draw_glyph", 1)[1].split("\n    def ", 1)[0]
        self.assertEqual(block.count("text("), 1,
                         "a glyph must be painted exactly once")

    def test_font_advance_matches_the_cell_pitch(self):
        """The face is sized from the 9 px cell, not pinned at 13 pt.

        Menlo at 13 pt advances 7.8 px, so 120 columns drift 140 px off the
        grid; at the size chosen from the cell the advance is the cell width.
        """
        from MP_Audio_Player_Liquid_Glass_OpenGL_macOS import overlay_font_size

        size = overlay_font_size(9, 18)
        overlay = TerminalOverlay(cols=4, rows=2, char_w=9, char_h=18)
        from MP_Audio_Player_Liquid_Glass_OpenGL_macOS import load_overlay_font
        font = load_overlay_font(size)
        self.assertAlmostEqual(font.getlength("M"), 9.0, delta=0.5)
        self.assertGreaterEqual(int(getattr(font, "size", 0)), 14)
        self.assertNotEqual(size, 13)


@unittest.skipIf(TerminalOverlay is None, "macOS host cannot be imported here")
class TestMacosOverlayInk(unittest.TestCase):
    def test_equaliser_hues_survive_the_pale_pane(self):
        """Bright spectrum colours must keep their hue on the glass.

        ``glass_text_rgb`` pulled every high-luma colour toward black, so cyan
        (0, 242, 255) became (0, 51, 54) and the whole spectrum collapsed to
        dark grey-green. Only near-white should be corrected.
        """
        overlay = TerminalOverlay(cols=2, rows=1)
        overlay.set_ink("ice_cold", on_light_glass=True)
        for colour in ((0, 242, 255), (76, 217, 123), (245, 237, 106),
                       (255, 45, 142), (200, 255, 61)):
            self.assertEqual(
                overlay.ink_for_cell(colour, None), colour,
                f"equaliser colour {colour} was altered",
            )

    def test_white_body_ink_darkens_on_the_pale_pane(self):
        overlay = TerminalOverlay(cols=2, rows=1)
        overlay.set_ink("ice_cold", on_light_glass=True)
        dark = overlay.ink_for_cell((255, 255, 255), None)
        self.assertTrue(all(channel < 70 for channel in dark))
        self.assertEqual(
            overlay.ink_for_cell((255, 255, 255), (20, 20, 40)), (255, 255, 255),
            "text on a solid highlight keeps its own colour",
        )

    def test_dark_themes_keep_their_light_ink(self):
        for theme in ("retro_linux_memories", "into_darkness_void_out"):
            overlay = TerminalOverlay(cols=2, rows=1)
            overlay.set_ink(theme, on_light_glass=True)
            self.assertEqual(
                overlay.ink_for_cell((255, 255, 255), None), (255, 255, 255),
                f"{theme} is a dark pane and must keep white text",
            )


@unittest.skipIf(TerminalOverlay is None, "macOS host cannot be imported here")
class TestMacosOverlayBlocks(unittest.TestCase):
    def test_full_block_fills_the_whole_cell(self):
        overlay = TerminalOverlay(cols=2, rows=2, char_w=9, char_h=18)
        rects = overlay._block_rects("\u2588", 0, 0, 9, 18, (0, 242, 255))
        self.assertIsNotNone(rects)
        x0, y0, x1, y1, colour, alpha = rects[0]
        self.assertEqual((x0, y0, x1, y1), (0, 0, 9, 18))
        self.assertEqual(colour, (0, 242, 255))
        self.assertEqual(alpha, 255)

    def test_eighth_blocks_sit_on_the_baseline(self):
        overlay = TerminalOverlay(cols=2, rows=2, char_w=9, char_h=18)
        heights = {}
        for ch in "\u2581\u2582\u2583\u2584\u2585\u2586\u2587\u2588":
            rects = overlay._block_rects(ch, 0, 0, 9, 18, (255, 255, 255))
            self.assertIsNotNone(rects, f"{ch!r} must be a block")
            _x0, y0, _x1, y1, _c, _a = rects[0]
            heights[ch] = y1 - y0
            self.assertEqual(y1, 18, "every lower block ends on the cell floor")
        ordered = [heights[ch] for ch in "\u2581\u2582\u2583\u2584\u2585\u2586\u2587\u2588"]
        self.assertEqual(ordered, sorted(ordered))
        self.assertEqual(ordered[-1], 18)
        self.assertLess(ordered[0], ordered[1])

    def test_shade_blocks_are_translucent(self):
        overlay = TerminalOverlay(cols=2, rows=2, char_w=9, char_h=18)
        alphas = []
        for ch in "\u2591\u2592\u2593":
            rects = overlay._block_rects(ch, 0, 0, 9, 18, (255, 255, 255))
            self.assertIsNotNone(rects)
            alphas.append(rects[0][5])
        self.assertEqual(alphas, sorted(alphas))
        self.assertTrue(all(0 < a < 255 for a in alphas))

    def test_text_is_not_a_block(self):
        overlay = TerminalOverlay(cols=2, rows=2)
        self.assertIsNone(overlay._block_rects("M", 0, 0, 9, 18, (0, 0, 0)))
        self.assertIsNone(overlay._block_rects("\u2500", 0, 0, 9, 18, (0, 0, 0)))


@unittest.skipIf(TerminalOverlay is None, "macOS host cannot be imported here")
class TestMacosOverlayRaster(unittest.TestCase):
    def _render(self, lines, cols=40, rows=6):
        overlay = TerminalOverlay(cols=cols, rows=rows, char_w=9, char_h=18)
        overlay.set_ink("ice_cold", on_light_glass=True)
        overlay.feed(("\r\n".join(lines) + "\r\n").encode("utf-8"))
        overlay.img_w = cols * 9
        overlay.img_h = rows * 18
        overlay.image = Image.new("RGBA", (overlay.img_w, overlay.img_h), (0, 0, 0, 0))
        overlay._rasterise(1.0, 1.0)
        return overlay

    def test_block_row_is_solid_across_cells(self):
        """A row of full blocks must have no transparent column between cells."""
        overlay = self._render(["\u2588" * 20])
        alpha = overlay.image.getchannel("A").load()
        # Row 5 of the first cell is inside the block.
        for x in range(0, 20 * 9):
            self.assertGreater(alpha[x, 5], 200,
                               f"gap at x={x} inside the block row")

    def test_a_coloured_block_keeps_its_colour(self):
        overlay = self._render(["\033[38;2;0;242;255m\u2588\u2588\u2588\033[0m"])
        px = overlay.image.load()
        r, g, b, a = px[4, 5]
        self.assertEqual((r, g, b), (0, 242, 255))
        self.assertEqual(a, 255)

    def test_background_cells_are_filled(self):
        overlay = self._render(["\033[48;2;247;37;133m  \033[0m"])
        px = overlay.image.load()
        self.assertEqual(px[2, 2][:3], (247, 37, 133))


if __name__ == "__main__":
    unittest.main()
