"""The Windows console scrollbar is the screen buffer hanging past the window."""

import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from windows_bash import find_bash  # noqa: E402
from windows_console_scroll import (  # noqa: E402
    buffer_matches_window,
    cached_console_grid,
    choose_console_cell,
    console_fit_due,
    console_grid_or_none,
    fit_attached_console,
    grow_playlist_past_corner,
    popen_embedded_console,
    read_console_grid,
    window_cells,
)


class TestWindowsConsoleScroll(unittest.TestCase):
    def test_window_cells_are_inclusive(self):
        self.assertEqual(window_cells(0, 0, 79, 39), (80, 40))

    def test_taller_buffer_is_the_scrollbar(self):
        self.assertFalse(buffer_matches_window(80, 9001, 0, 0, 79, 39))
        self.assertFalse(buffer_matches_window(120, 300, 0, 0, 119, 39))

    def test_matching_buffer_has_no_scrollbar(self):
        self.assertTrue(buffer_matches_window(80, 40, 0, 0, 79, 39))

    def test_scrolled_window_still_needs_a_fit(self):
        self.assertFalse(buffer_matches_window(80, 40, 0, 10, 79, 49))

    def test_embedded_console_starts_hidden(self):
        if sys.platform != "win32":
            self.skipTest("windows")
        with patch("subprocess.Popen") as popen:
            popen.return_value = object()
            popen_embedded_console(["cmd.exe"], cwd="x")
        kwargs = popen.call_args.kwargs
        self.assertTrue(kwargs["creationflags"] & 0x00000010)
        info = kwargs["startupinfo"]
        self.assertEqual(info.wShowWindow, 0)
        self.assertTrue(info.dwFlags & subprocess.STARTF_USESHOWWINDOW)

    def test_windows_bash_skips_the_store_alias(self):
        if sys.platform != "win32":
            self.skipTest("windows")
        found = find_bash().lower()
        self.assertNotIn("windowsapps", found)
        self.assertTrue(found.endswith("bash.exe"))
        self.assertTrue(Path(found).is_file())

    def test_suite_bash_name_is_not_the_store_alias(self):
        """Importing the tests package puts Git Bash ahead of WindowsApps."""
        if sys.platform != "win32":
            self.skipTest("windows")
        import shutil
        found = (shutil.which("bash") or "").lower()
        self.assertNotIn("windowsapps", found)
        self.assertTrue(found.endswith("bash.exe"))
        self.assertTrue(Path(found).is_file())

    def test_player_and_hosts_hide_the_bar(self):
        """A windowed restore must refit the console, not just hide the bar.

        ``SetWindowPos`` changes how many rows a console window shows but leaves
        its screen buffer at the old height. Restoring MP Gui from full screen
        therefore left a 68-row buffer behind a 45-row window: the menu drew 23
        rows below the visible area and the console told ``stty size`` the space
        was there, so the window looked cut off and stuck.
        """
        player = (ROOT / "scripts" / "MP_Audio_Player.py").read_text(encoding="utf-8")
        opengl = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(encoding="utf-8")
        vulkan = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass.py").read_text(encoding="utf-8")
        self.assertIn("_win_hide_console_scrollbar()", player)
        self.assertIn("hide_process_console_scrollbar", opengl)
        self.assertIn("hide_process_console_scrollbar", vulkan)
        self.assertIn("~0x00300000", opengl)
        # The refit runs from the same place the console is moved, and it is
        # retried while the console catches up with its new rectangle.
        self.assertIn("_fit_console_to_well()", opengl)
        self.assertIn("def _fit_console_to_well", opengl)
        self.assertIn("console_window_matches", opengl)
        fit_body = opengl.split("def _fit_console_to_well", 1)[1].split("\n    def ", 1)[0]
        self.assertIn("_console_fit_until", fit_body)

    def test_the_fit_helpers_exist_for_both_halves(self):
        from windows_console_scroll import (  # noqa: F401
            console_buffer_matches_window,
            console_window_matches,
            fit_console_buffer_for_window,
        )
        if sys.platform != "win32":
            self.assertFalse(fit_console_buffer_for_window(0))
            self.assertFalse(console_window_matches(0, 0, 0, 10, 10))
            return
        # A null handle must fail cleanly rather than raising.
        self.assertFalse(fit_console_buffer_for_window(0))
        self.assertFalse(console_window_matches(0, 0, 0, 10, 10))

    def test_the_fit_uses_the_console_window_rect_not_the_requested_one(self):
        """The retry must wait for the console to arrive, then fit twice.

        A single fit issued while the console is still at its old rectangle
        sizes the buffer to the old size and *looks* consistent, which is what
        made the first attempt pass and the menu stay cut off.
        """
        opengl = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(encoding="utf-8")
        body = opengl.split("def _fit_console_to_well", 1)[1].split("\n    def ", 1)[0]
        settle = body.index("_console_fit_until")
        window_check = body.index("console_window_matches(hwnd, *well)")
        self.assertLess(settle, window_check)
        self.assertIn("fit_console_buffer_for_window(hwnd)", body)


    def test_hide_fits_a_real_console_buffer(self):
        if sys.platform != "win32":
            self.skipTest("windows console")
        import subprocess
        script = r"""
import ctypes, sys
from ctypes import wintypes
from windows_console_scroll import buffer_matches_window, hide_attached_console_scrollbar
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
user32 = ctypes.WinDLL("user32", use_last_error=True)
kernel32.FreeConsole.restype = ctypes.c_int
kernel32.AllocConsole.restype = ctypes.c_int
kernel32.GetConsoleWindow.restype = wintypes.HWND
kernel32.FreeConsole()
if not kernel32.AllocConsole():
    sys.exit(2)
hwnd = int(kernel32.GetConsoleWindow() or 0)
if hwnd:
    user32.ShowWindow(hwnd, 0)
kernel32.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
kernel32.CreateFileW.restype = wintypes.HANDLE
handle = kernel32.CreateFileW("CONOUT$", 0xC0000000, 3, None, 3, 0, None)
class COORD(ctypes.Structure):
    _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]
class SMALL_RECT(ctypes.Structure):
    _fields_ = [("Left", ctypes.c_short), ("Top", ctypes.c_short), ("Right", ctypes.c_short), ("Bottom", ctypes.c_short)]
class INFO(ctypes.Structure):
    _fields_ = [("dwSize", COORD), ("dwCursorPosition", COORD), ("wAttributes", wintypes.WORD), ("srWindow", SMALL_RECT), ("dwMaximumWindowSize", COORD)]
kernel32.SetConsoleScreenBufferSize.argtypes = [wintypes.HANDLE, COORD]
kernel32.SetConsoleScreenBufferSize.restype = ctypes.c_int
kernel32.SetConsoleScreenBufferSize(handle, COORD(80, 400))
if not hide_attached_console_scrollbar():
    sys.exit(3)
kernel32.GetConsoleScreenBufferInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(INFO)]
kernel32.GetConsoleScreenBufferInfo.restype = ctypes.c_int
info = INFO()
if not kernel32.GetConsoleScreenBufferInfo(handle, ctypes.byref(info)):
    sys.exit(4)
if not buffer_matches_window(int(info.dwSize.X), int(info.dwSize.Y), int(info.srWindow.Left), int(info.srWindow.Top), int(info.srWindow.Right), int(info.srWindow.Bottom)):
    sys.exit(5)
if int(info.dwSize.Y) >= 400:
    sys.exit(6)
sys.exit(0)
"""
        result = subprocess.run(
            [sys.executable, "-c", script],
            cwd=str(ROOT / "scripts"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_fit_attached_console_pins_the_frame_grid(self):
        if sys.platform != "win32":
            self.skipTest("windows console")
        import subprocess
        script = r"""
import ctypes, sys
from ctypes import wintypes
from windows_console_scroll import buffer_matches_window, fit_attached_console
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
kernel32.FreeConsole.restype = ctypes.c_int
kernel32.AllocConsole.restype = ctypes.c_int
kernel32.GetConsoleWindow.restype = wintypes.HWND
kernel32.FreeConsole()
if not kernel32.AllocConsole():
    sys.exit(2)
hwnd = int(kernel32.GetConsoleWindow() or 0)
if hwnd:
    ctypes.windll.user32.ShowWindow(hwnd, 0)
kernel32.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
kernel32.CreateFileW.restype = wintypes.HANDLE
handle = kernel32.CreateFileW("CONOUT$", 0xC0000000, 3, None, 3, 0, None)
class COORD(ctypes.Structure):
    _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]
class SMALL_RECT(ctypes.Structure):
    _fields_ = [("Left", ctypes.c_short), ("Top", ctypes.c_short), ("Right", ctypes.c_short), ("Bottom", ctypes.c_short)]
class INFO(ctypes.Structure):
    _fields_ = [("dwSize", COORD), ("dwCursorPosition", COORD), ("wAttributes", wintypes.WORD), ("srWindow", SMALL_RECT), ("dwMaximumWindowSize", COORD)]
kernel32.SetConsoleScreenBufferSize.argtypes = [wintypes.HANDLE, COORD]
kernel32.GetConsoleScreenBufferInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(INFO)]
kernel32.GetConsoleScreenBufferInfo.restype = ctypes.c_int
kernel32.SetConsoleScreenBufferSize(handle, COORD(80, 400))
if not fit_attached_console(120, 50):
    sys.exit(3)
info = INFO()
if not kernel32.GetConsoleScreenBufferInfo(handle, ctypes.byref(info)):
    sys.exit(4)
if (int(info.dwSize.X), int(info.dwSize.Y)) != (120, 50):
    sys.exit(5)
if not buffer_matches_window(int(info.dwSize.X), int(info.dwSize.Y), int(info.srWindow.Left), int(info.srWindow.Top), int(info.srWindow.Right), int(info.srWindow.Bottom)):
    sys.exit(6)
if fit_attached_console(120, 50):
    sys.exit(7)
sys.exit(0)
"""
        result = subprocess.run(
            [sys.executable, "-c", script],
            cwd=str(ROOT / "scripts"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def test_cell_choice_keeps_the_font_when_the_window_is_still_9x18(self):
        self.assertEqual(choose_console_cell(8, 16, 8, 16), (8, 16))
        # A TrueType face reports width 0 once another process attaches.
        # Half the face height is the Consolas cell. The 9×18 client is the
        # glass window, not the glyph pitch, so it must not win.
        self.assertEqual(choose_console_cell(0, 16, 8, 16), (8, 16))
        self.assertEqual(choose_console_cell(0, 16, 9, 18), (8, 16))
        self.assertEqual(choose_console_cell(0, 16, 0, 0), (8, 16))
        self.assertEqual(choose_console_cell(8, 16, 0, 0), (8, 16))
        self.assertEqual(choose_console_cell(0, 0, 8, 16), (8, 16))
        self.assertEqual(choose_console_cell(0, 0, 0, 0), (0, 0))

    def test_console_grid_rejects_a_partial_read(self):
        self.assertIsNone(console_grid_or_none(10, 45, 8, 16))
        self.assertIsNone(console_grid_or_none(135, 4, 8, 16))
        self.assertIsNone(console_grid_or_none(135, 45, 3, 16))
        self.assertIsNone(console_grid_or_none(135, 45, 8, 7))
        self.assertEqual(console_grid_or_none(135, 45, 8, 16), (135, 45, 8, 16))
        self.assertIsNone(read_console_grid(0))

    def test_a_stable_size_is_not_fitted_again(self):
        self.assertTrue(console_fit_due(None, (80, 40), 10.0, 0.0))
        self.assertFalse(console_fit_due((80, 40), (80, 40), 10.0, 0.0))
        self.assertFalse(console_fit_due((80, 40), (100, 50), 10.0, 10.5))
        self.assertTrue(console_fit_due((80, 40), (100, 50), 10.5, 10.5))
        self.assertFalse(console_fit_due((80, 40), None, 20.0, 0.0))

    def test_a_measured_grid_is_not_attached_again_until_the_well_changes(self):
        holder = type("Holder", (), {"_last_well": (1, 2, 100, 80)})()
        with patch("windows_console_scroll.sys.platform", "win32"), \
             patch("windows_console_scroll.read_console_grid", return_value=(80, 40, 8, 16)) as read, \
             patch("windows_console_scroll.time.monotonic", return_value=50.0):
            self.assertEqual(cached_console_grid(holder, 5, 9), (80, 40, 8, 16))
            self.assertEqual(cached_console_grid(holder, 5, 9), (80, 40, 8, 16))
            self.assertEqual(read.call_count, 1)
            holder._last_well = (1, 2, 120, 80)
            self.assertEqual(cached_console_grid(holder, 5, 9), (80, 40, 8, 16))
            self.assertEqual(read.call_count, 2)

    def test_a_missing_grid_is_retried_after_the_short_pause(self):
        holder = type("Holder", (), {})()
        clock = {"now": 10.0}
        with patch("windows_console_scroll.sys.platform", "win32"), \
             patch("windows_console_scroll.read_console_grid", return_value=None) as read, \
             patch("windows_console_scroll.time.monotonic", side_effect=lambda: clock["now"]):
            self.assertIsNone(cached_console_grid(holder, 5, 9))
            clock["now"] = 10.1
            self.assertIsNone(cached_console_grid(holder, 5, 9))
            self.assertEqual(read.call_count, 1)
            clock["now"] = 10.3
            self.assertIsNone(cached_console_grid(holder, 5, 9))
            self.assertEqual(read.call_count, 2)

    def test_the_player_loop_does_not_fit_every_frame(self):
        player = (ROOT / "scripts" / "MP_Audio_Player.py").read_text(encoding="utf-8")
        frame = player.split("Pace by deadline", 1)[1].split("def _input_loop", 1)[0]
        self.assertIn("_win_maintain_console_scrollbar(self)", frame)
        self.assertNotIn("_win_hide_console_scrollbar()", frame)
        self.assertIn("console_fit_due", player)

    def test_windows_hosts_refit_only_while_a_resize_settles(self):
        opengl = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL.py").read_text(encoding="utf-8")
        vulkan = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass.py").read_text(encoding="utf-8")
        for name, host in (("opengl", opengl), ("vulkan", vulkan)):
            windows = host.split("def _run_windows", 1)[1]
            self.assertIn("focus_at = now + 0.25", windows, name)
            self.assertIn("focus_at = now + 2.0", windows, name)
            self.assertNotIn("scroll_at = now + 0.5", windows, name)
        self.assertIn("self._fit_console_to_well()", opengl.split("def _run_windows", 1)[1])
        self.assertIn("_console_fit_size", opengl)
        self.assertIn("_console_fit_size", vulkan)

    def test_moving_the_window_does_not_refit_the_buffer(self):
        import MP_Audio_Player_Liquid_Glass_OpenGL as host_mod

        host = host_mod.GlassHost.__new__(host_mod.GlassHost)
        host.child_xid = 5
        host._last_well = (0, 0, 400, 300)
        with patch.object(host_mod.sys, "platform", "win32"), \
             patch.object(host_mod.time, "monotonic", return_value=100.0), \
             patch("windows_console_scroll.console_window_matches", return_value=True), \
             patch("windows_console_scroll.fit_console_buffer_for_window") as fit:
            host._fit_console_to_well()
            host._last_well = (12, 12, 400, 300)
            host._fit_console_to_well()
            self.assertEqual(fit.call_count, 1)
            host._last_well = (12, 12, 800, 600)
            host._fit_console_to_well()
            self.assertEqual(fit.call_count, 2)

    def test_playlist_corner_grows_only_inside_the_well(self):
        grown = grow_playlist_past_corner((23, 311, 1048, 368), 8, 16, 1087, 745)
        self.assertEqual(grown, (23, 311, 1056, 384))
        held = grow_playlist_past_corner((23, 311, 1048, 368), 8, 16, 1071, 679)
        self.assertEqual(held, (23, 311, 1048, 368))

    def test_read_console_grid_reads_a_real_console(self):
        if sys.platform != "win32":
            self.skipTest("windows console")
        import subprocess
        script = r"""
import subprocess, sys, time
child = r'''
import ctypes, time
k = ctypes.WinDLL("kernel32", use_last_error=True)
k.FreeConsole.restype = ctypes.c_int
k.AllocConsole.restype = ctypes.c_int
k.FreeConsole()
if not k.AllocConsole():
    raise SystemExit(2)
time.sleep(20)
'''
proc = subprocess.Popen([sys.executable, "-c", child], creationflags=0x08000000)
try:
    time.sleep(0.6)
    if proc.poll() is not None:
        raise SystemExit(2)
    from windows_console_scroll import read_console_grid
    grid = read_console_grid(proc.pid)
    if grid is None:
        raise SystemExit(3)
    cols, rows, cw, ch = grid
    if cols < 20 or rows < 5 or cw < 4 or ch < 8:
        raise SystemExit(4)
finally:
    proc.kill()
raise SystemExit(0)
"""
        result = subprocess.run(
            [sys.executable, "-c", script],
            cwd=str(ROOT / "scripts"),
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)


if __name__ == "__main__":
    unittest.main()
