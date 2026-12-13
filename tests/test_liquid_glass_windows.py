"""Tests for Liquid Glass Audio Player Windows 10 & 11 support across OpenGL and Vulkan."""

import os
import platform
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

import liquid_glass_opengl
import liquid_glass_vulkan
import MP_Audio_Player
import MP_Audio_Player_Liquid_Glass
import MP_Audio_Player_Liquid_Glass_OpenGL


class TestWindowsPlatformDetection(unittest.TestCase):
    """Verifies Windows 10 and 11 platform detection logic."""

    def test_is_windows_detected(self):
        with patch("sys.platform", "win32"):
            self.assertTrue(liquid_glass_opengl.is_windows())
            self.assertTrue(liquid_glass_vulkan.is_windows())

    def test_is_not_windows_on_linux(self):
        with patch("sys.platform", "linux"), patch("platform.system", return_value="Linux"):
            self.assertFalse(liquid_glass_opengl.is_windows())
            self.assertFalse(liquid_glass_vulkan.is_windows())

    def test_windows_10_and_11_versions(self):
        # Windows 10 build 19045
        mock_win10 = MagicMock()
        mock_win10.major = 10
        mock_win10.minor = 0
        mock_win10.build = 19045

        # Windows 11 build 22631
        mock_win11 = MagicMock()
        mock_win11.major = 10
        mock_win11.minor = 0
        mock_win11.build = 22631

        # Windows 7 build 7601 (unsupported legacy)
        mock_win7 = MagicMock()
        mock_win7.major = 6
        mock_win7.minor = 1
        mock_win7.build = 7601

        with patch("sys.platform", "win32"):
            with patch("sys.getwindowsversion", return_value=mock_win10, create=True):
                self.assertTrue(liquid_glass_opengl.is_windows_10_or_11())
                self.assertTrue(liquid_glass_vulkan.is_windows_10_or_11())

            with patch("sys.getwindowsversion", return_value=mock_win11, create=True):
                self.assertTrue(liquid_glass_opengl.is_windows_10_or_11())
                self.assertTrue(liquid_glass_vulkan.is_windows_10_or_11())

            with patch("sys.getwindowsversion", return_value=mock_win7, create=True):
                self.assertFalse(liquid_glass_opengl.is_windows_10_or_11())
                self.assertFalse(liquid_glass_vulkan.is_windows_10_or_11())


class TestWindowsOpenGLRenderer(unittest.TestCase):
    """Verifies Windows-specific DLL loading and Win32 adaptations for OpenGL."""

    def test_glfw_dll_candidates_on_windows(self):
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = liquid_glass_opengl.load_glfw_dll()
                self.assertIsNotNone(dll)
                # First attempt should load glfw3.dll or resolved path
                called_arg = mock_cdll.call_args[0][0]
                self.assertTrue("glfw" in str(called_arg).lower())

    def test_win32_window_and_pointer_methods(self):
        renderer = liquid_glass_opengl.LiquidGlassRendererOpenGL(800, 600)
        renderer._window = 0x12345
        renderer._glfw = MagicMock()
        renderer._glfw.glfwGetWin32Window.return_value = 0xABCDE

        with patch("sys.platform", "win32"):
            hwnd = renderer.win32_window()
            self.assertEqual(hwnd, 0xABCDE)
            # x11_window returns 0 on win32
            self.assertEqual(renderer.x11_window(), 0)
            self.assertIsNone(renderer.x11_display())

    def test_root_pointer_win32_fallback(self):
        renderer = liquid_glass_opengl.LiquidGlassRendererOpenGL(800, 600)
        renderer._cur_pos = (120, 140)
        # On a real Windows desktop GetCursorPos succeeds and returns the
        # live cursor. The fallback under test is the failure path.
        user32 = MagicMock()
        user32.GetCursorPos.return_value = 0
        with patch("sys.platform", "win32"), \
             patch("liquid_glass_opengl.ctypes.windll", MagicMock(user32=user32), create=True):
            pos = renderer.root_pointer()
            self.assertEqual(pos, (120, 140))


class TestWindowsVulkanRenderer(unittest.TestCase):
    """Verifies Windows-specific DLL loading, GPU selection, and Win32 adaptations for Vulkan."""

    def test_vulkan_dll_loading_on_windows(self):
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = liquid_glass_vulkan.load_vulkan_dll()
                self.assertIsNotNone(dll)
                called_arg = mock_cdll.call_args[0][0]
                self.assertTrue("vulkan" in str(called_arg).lower())

    def test_select_gpu_on_windows_supports_all_vendors(self):
        devices = [
            {"name": "AMD Radeon RX 7900 XTX", "vendor_id": 0x1002, "device_type": 2},
            {"name": "Intel Arc A770", "vendor_id": 0x8086, "device_type": 2},
        ]
        with patch("sys.platform", "win32"):
            chosen = liquid_glass_vulkan.select_nvidia_device(devices)
            self.assertEqual(chosen, 0)

        # But with NVIDIA present, it prioritizes NVIDIA:
        devices_with_nvidia = [
            {"name": "AMD Radeon Graphics", "vendor_id": 0x1002, "device_type": 1},
            {"name": "NVIDIA GeForce RTX 4080", "vendor_id": 0x10DE, "device_type": 2},
        ]
        with patch("sys.platform", "win32"):
            chosen_nv = liquid_glass_vulkan.select_nvidia_device(devices_with_nvidia)
            self.assertEqual(chosen_nv, 1)

    def test_vulkan_summary_shows_correct_vendor_on_windows(self):
        renderer = liquid_glass_vulkan.LiquidGlassRenderer(800, 600)
        renderer.device_name = "AMD Radeon RX 6800 XT"
        renderer.vendor_id = 0x1002
        renderer.device_type = 2
        self.assertIn("AMD", renderer.summary)
        self.assertIn("RX 6800 XT", renderer.summary)


class TestWindowsPlayerHosts(unittest.TestCase):
    """Verifies that OpenGL and Vulkan player hosts gracefully adapt to Windows (no GTK/VTE required)."""

    def test_opengl_gtk_import_returns_none_on_windows(self):
        with patch("sys.platform", "win32"):
            glib, gtk, vte = MP_Audio_Player_Liquid_Glass_OpenGL._import_gtk()
            self.assertIsNone(glib)
            self.assertIsNone(gtk)
            self.assertIsNone(vte)

    def test_vulkan_gtk_import_returns_none_on_windows(self):
        with patch("sys.platform", "win32"):
            glib, gtk, vte = MP_Audio_Player_Liquid_Glass._import_gtk()
            self.assertIsNone(glib)
            self.assertIsNone(gtk)
            self.assertIsNone(vte)

    def test_the_windows_console_receives_keyboard_focus(self):
        """Arrow keys belong to the console, not the glass frame.

        The console is a glass-owned window. If the glass keeps focus, every
        keystroke goes to GLFW and Up/Down do nothing.
        """
        for name in (
            "MP_Audio_Player_Liquid_Glass_OpenGL.py",
            "MP_Audio_Player_Liquid_Glass.py",
        ):
            host = (ROOT / "scripts" / name).read_text(encoding="utf-8", errors="replace")
            self.assertIn("focus_window(self.child_xid)", host, name)
            windows = host.split("def _run_windows", 1)[1]
            self.assertIn("GetForegroundWindow", windows, name)
            self.assertIn("focus_at = now + 0.25", windows, name)
        opengl = (ROOT / "scripts" / "liquid_glass_opengl.py").read_text(
            encoding="utf-8", errors="replace"
        )
        focus = opengl.split("def focus_window", 1)[1].split(
            "def take_mouse_focus", 1
        )[0]
        self.assertIn("AttachThreadInput", focus)
        self.assertIn("SetForegroundWindow", focus)

    def test_glass_host_handles_none_terminal_on_windows(self):
        # On Windows, self.terminal is None (hosted via console HWND), so toggle_maximize and set_mode must not crash
        host_gl = MP_Audio_Player_Liquid_Glass_OpenGL.GlassHost(["test"], mode="NORMAL")
        host_gl.renderer = MagicMock()
        host_gl.renderer.bezel_px = 7
        host_gl.renderer.window_pos.return_value = (100, 100)
        host_gl.renderer.window_size.return_value = (1280, 820)
        host_gl.renderer.get_workarea.return_value = (0, 0, 1920, 1080)

        # Should toggle maximize without raising AttributeError or returning False
        host_gl.toggle_maximize()
        self.assertTrue(host_gl.is_maximized)
        host_gl.toggle_maximize()
        self.assertFalse(host_gl.is_maximized)

        # Mode switching without terminal
        host_gl.set_mode("MINI")
        self.assertEqual(host_gl.mode, "MINI")
        host_gl.set_mode("MICRO")
        self.assertEqual(host_gl.mode, "MICRO")
        host_gl.set_mode("NORMAL")
        self.assertEqual(host_gl.mode, "NORMAL")


class TestWindowsGlassEdgeFollowsM(unittest.TestCase):
    """M resizes the glass edge, not only the text the player draws.

    The host stores the pid of the venv python.exe it spawned. That executable
    is a redirector: it stays alive and starts the real interpreter, and the
    player publishes from that interpreter.
    """

    def _host(self, module, mode="NORMAL", child_pid=424201):
        host = module.GlassHost.__new__(module.GlassHost)
        host.mode = mode
        host.child_pid = child_pid
        host._ui_size_interpreter_pid = 0
        host.set_mode = MagicMock()
        host._follow_gui_window_shape = MagicMock()
        return host

    def test_redirector_file_resizes_without_a_process_snapshot(self):
        flag_dir = Path.home() / ".config" / "mix-manager"
        flag_dir.mkdir(parents=True, exist_ok=True)
        parent = flag_dir / "liquid_ui_size.424201"
        child = flag_dir / "liquid_ui_size.424202"
        parent.unlink(missing_ok=True)
        child.unlink(missing_ok=True)
        try:
            parent.write_text("MINI\n", encoding="utf-8")
            for module in (MP_Audio_Player_Liquid_Glass_OpenGL, MP_Audio_Player_Liquid_Glass):
                host = self._host(module)
                with patch("liquid_ui_size.interpreter_child_pids") as kids:
                    host._follow_child_ui_size()
                kids.assert_not_called()
                host.set_mode.assert_called_once_with("MINI")
        finally:
            parent.unlink(missing_ok=True)
            child.unlink(missing_ok=True)

    def test_interpreter_child_file_resizes_vertical_mini_and_micro(self):
        flag_dir = Path.home() / ".config" / "mix-manager"
        flag_dir.mkdir(parents=True, exist_ok=True)
        child = flag_dir / "liquid_ui_size.424202"
        child.unlink(missing_ok=True)
        try:
            for module in (MP_Audio_Player_Liquid_Glass_OpenGL, MP_Audio_Player_Liquid_Glass):
                child.write_text("VERTICAL\n", encoding="utf-8")
                host = self._host(module)
                with patch("liquid_ui_size.interpreter_child_pids", return_value=[424202]) as kids:
                    host._follow_child_ui_size()
                    kids.assert_called_once_with(424201)
                    host.set_mode.assert_called_once_with("VERTICAL")
                    host.mode = "VERTICAL"
                    host.set_mode.reset_mock()
                    for mode in ("MINI", "MICRO", "NORMAL"):
                        child.write_text(mode + "\n", encoding="utf-8")
                        host._follow_child_ui_size()
                        host.set_mode.assert_called_once_with(mode)
                        host.mode = mode
                        host.set_mode.reset_mock()
                    host._follow_child_ui_size()
                kids.assert_called_once()
                host.set_mode.assert_not_called()
                host.mode = "MANAGER"
                child.write_text("MICRO\n", encoding="utf-8")
                host._follow_child_ui_size()
                host.set_mode.assert_not_called()
                host._follow_gui_window_shape.assert_called_once()
                host.mode = "TRACKLIST"
                host._follow_gui_window_shape.reset_mock()
                host._follow_child_ui_size()
                host.set_mode.assert_not_called()
                host._follow_gui_window_shape.assert_not_called()
        finally:
            child.unlink(missing_ok=True)

    def test_embedded_windows_player_publishes_and_clears_the_redirector_pid(self):
        import tempfile

        scanner = MagicMock()
        scanner.get_mixes.return_value = []
        ui = MP_Audio_Player.TerminalPlayerUI(
            engine=None, scanner=scanner, is_remote=True, ui_size_mode="MICRO",
        )
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp)
            with patch.object(MP_Audio_Player, "CONFIG_DIR", config), \
                    patch.dict(os.environ, {
                        "MP_LIQUID_GLASS": "1",
                        "MP_LIQUID_GLASS_PLATFORM": "win32",
                    }):
                ui._publish_liquid_ui_size()
                own = config / f"liquid_ui_size.{os.getpid()}"
                parent = config / f"liquid_ui_size.{os.getppid()}"
                self.assertEqual(own.read_text(encoding="utf-8").strip(), "MICRO")
                if os.getppid() not in (0, os.getpid()):
                    self.assertEqual(parent.read_text(encoding="utf-8").strip(), "MICRO")
                ui._clear_liquid_ui_size()
                self.assertFalse(own.exists())
                self.assertFalse(parent.exists())
            with patch.object(MP_Audio_Player, "CONFIG_DIR", config), \
                    patch.dict(os.environ, {
                        "MP_LIQUID_GLASS": "1",
                        "MP_LIQUID_GLASS_PLATFORM": "",
                    }):
                ui.ui_size_mode = "MINI"
                ui._publish_liquid_ui_size()
                self.assertEqual(
                    (config / f"liquid_ui_size.{os.getpid()}").read_text(encoding="utf-8").strip(),
                    "MINI",
                )
                self.assertFalse((config / f"liquid_ui_size.{os.getppid()}").exists())
                ui._clear_liquid_ui_size()

    def test_venv_redirector_child_is_the_pid_the_host_reads(self):
        """The process the host spawned is not the process that writes the size."""
        import tempfile
        import time

        from liquid_ui_size import interpreter_child_pids, publish_ui_size, read_host_ui_size

        if sys.platform != "win32":
            self.assertEqual(interpreter_child_pids(os.getpid()), [])
            return
        with tempfile.TemporaryDirectory() as tmp:
            pid_path = Path(tmp) / "pid.txt"
            size_dir = Path(tmp) / "cfg"
            code = (
                "import os, pathlib, time\n"
                f"pathlib.Path({str(pid_path)!r}).write_text(str(os.getpid()))\n"
                "time.sleep(8)\n"
            )
            proc = subprocess.Popen(
                [sys.executable, "-c", code],
                creationflags=0x08000000,
            )
            real = 0
            try:
                deadline = time.time() + 5
                while time.time() < deadline:
                    if pid_path.is_file():
                        text = pid_path.read_text(encoding="utf-8").strip()
                        if text.isdigit():
                            real = int(text)
                            break
                    time.sleep(0.05)
                self.assertGreater(real, 0)
                if real != proc.pid:
                    children = interpreter_child_pids(proc.pid)
                    self.assertIn(real, children)
                    publish_ui_size(size_dir, real, "VERTICAL")
                    mode, remembered = read_host_ui_size(size_dir, proc.pid)
                    self.assertEqual(mode, "VERTICAL")
                    self.assertEqual(remembered, real)
                    again, remembered_again = read_host_ui_size(size_dir, proc.pid, remembered)
                    self.assertEqual((again, remembered_again), ("VERTICAL", real))
                else:
                    publish_ui_size(size_dir, proc.pid, "VERTICAL")
                    mode, _remembered = read_host_ui_size(size_dir, proc.pid)
                    self.assertEqual(mode, "VERTICAL")
            finally:
                subprocess.run(
                    ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
                    creationflags=0x08000000,
                    capture_output=True,
                )
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()


class TestAudioPlayerWindowsIntegration(unittest.TestCase):
    """Verifies MP_Audio_Player.py and launcher scripts support Windows 10 & 11."""

    def test_launch_liquid_glass_player_on_windows(self):
        with patch("sys.platform", "win32"):
            with patch("subprocess.Popen") as mock_popen:
                mock_proc = MagicMock()
                mock_proc.pid = 98765
                mock_popen.return_value = mock_proc

                # Test OpenGL default on Windows
                with patch.dict(os.environ, {"LIQUID_GLASS_BACKEND": "opengl"}):
                    ok = MP_Audio_Player.launch_liquid_glass_player(base_dir=ROOT)
                    self.assertTrue(ok)
                    called_args = mock_popen.call_args[0][0]
                    self.assertTrue(any("OpenGL" in str(arg) for arg in called_args))
                    # creationflags should include DETACHED_PROCESS (0x8)
                    flags = mock_popen.call_args[1].get("creationflags", 0)
                    self.assertTrue(flags & 0x00000008)

                # Test Vulkan option on Windows
                with patch.dict(os.environ, {"LIQUID_GLASS_BACKEND": "vulkan"}):
                    ok_vk = MP_Audio_Player.launch_liquid_glass_player(base_dir=ROOT)
                    self.assertTrue(ok_vk)
                    called_args_vk = mock_popen.call_args[0][0]
                    self.assertTrue(any(str(arg).endswith("MP_Audio_Player_Liquid_Glass.py") for arg in called_args_vk))

    def test_windows_launch_bat_exists_and_defaults_to_opengl(self):
        bat = ROOT / "scripts" / "launch_liquid_glass.bat"
        self.assertTrue(bat.is_file(), f"Missing {bat}")
        content = bat.read_text(encoding="utf-8")
        self.assertIn("MP Liquid Glass Audio Player", content)
        self.assertIn("Windows 10 & 11", content)
        self.assertIn('set "BACKEND=opengl"', content)
        self.assertIn("MP_Audio_Player_Liquid_Glass_OpenGL.py", content)
        self.assertIn("MP_Audio_Player_Liquid_Glass.py", content)

    def test_root_launch_bat_exists(self):
        root_bat = ROOT / "launch_liquid_glass.bat"
        self.assertTrue(root_bat.is_file(), f"Missing {root_bat}")
        content = root_bat.read_text(encoding="utf-8")
        self.assertIn("scripts\\launch_liquid_glass.bat", content)

    def test_windows_launchers_do_not_keep_a_console(self):
        """The .bat is a console program. Shortcuts and the tray must not show it."""
        quiet = (ROOT / "scripts" / "windows_quiet_launch.vbs").read_text(encoding="utf-8")
        self.assertIn("MP_QUIET_LAUNCH", quiet)
        self.assertIn("shell.Run cmd, 0, False", quiet)
        for name, role in (
            ("launch_mp_gui.bat", "gui"),
            ("launch_liquid_glass.bat", "player"),
            ("manager.bat", "manager"),
        ):
            text = (ROOT / name).read_text(encoding="utf-8")
            self.assertIn("windows_quiet_launch.vbs", text, name)
            self.assertIn(role, text, name)
            self.assertLess(text.index("windows_quiet_launch.vbs"), text.index("setlocal"))
        tray = (ROOT / "scripts" / "windows_tray.ps1").read_text(encoding="utf-8")
        start = tray.split("function Start-MpRole", 1)[1].split("\nfunction ", 1)[0]
        self.assertIn("windows_quiet_launch.vbs", start)
        for host_name in (
            "MP_Audio_Player_Liquid_Glass_OpenGL.py",
            "MP_Audio_Player_Liquid_Glass.py",
        ):
            windows = (ROOT / "scripts" / host_name).read_text(encoding="utf-8").split("def _run_windows", 1)[1]
            self.assertIn("popen_embedded_console", windows, host_name)
            self.assertIn("hide_console_window", windows, host_name)


if __name__ == "__main__":
    unittest.main()
