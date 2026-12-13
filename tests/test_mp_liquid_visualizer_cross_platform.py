#!/usr/bin/env python3
"""Cross-platform unit tests for MP Liquid Visualizer on Windows 10/11 and macOS (Darwin/MoltenVK)."""

from __future__ import annotations

import ctypes
import os
import platform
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

import MP_Liquid_Visualizer as vis_entry
import MP_Audio_Player
from scripts import mp_liquid_visualizer_vulkan as vis


class TestPlatformDetection(unittest.TestCase):
    """Verifies Windows 10/11 and macOS platform detection helpers."""

    def test_windows_platform_detection(self):
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            self.assertTrue(vis.is_windows())
            self.assertTrue(vis_entry.is_windows())
            self.assertFalse(vis.is_macos())
            self.assertFalse(vis_entry.is_macos())

    def test_windows_10_and_11_detection(self):
        # Windows 10 build 19045
        win10 = MagicMock()
        win10.major = 10
        win10.minor = 0
        win10.build = 19045

        # Windows 11 build 22631
        win11 = MagicMock()
        win11.major = 10
        win11.minor = 0
        win11.build = 22631

        # Windows 7 build 7601 (unsupported)
        win7 = MagicMock()
        win7.major = 6
        win7.minor = 1
        win7.build = 7601

        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("sys.getwindowsversion", return_value=win10, create=True):
                self.assertTrue(vis.is_windows_10_or_11())
                self.assertTrue(vis_entry.is_windows_10_or_11())

            with patch("sys.getwindowsversion", return_value=win11, create=True):
                self.assertTrue(vis.is_windows_10_or_11())
                self.assertTrue(vis_entry.is_windows_10_or_11())

            with patch("sys.getwindowsversion", return_value=win7, create=True):
                self.assertFalse(vis.is_windows_10_or_11())
                self.assertFalse(vis_entry.is_windows_10_or_11())

    def test_macos_platform_detection(self):
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            self.assertTrue(vis.is_macos())
            self.assertTrue(vis_entry.is_macos())
            self.assertFalse(vis.is_windows())
            self.assertFalse(vis.is_windows_10_or_11())

    def test_apple_silicon_detection(self):
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            with patch("platform.machine", return_value="arm64"):
                self.assertTrue(vis.is_apple_silicon())
                self.assertTrue(vis_entry.is_apple_silicon())

            with patch("platform.machine", return_value="aarch64"):
                self.assertTrue(vis.is_apple_silicon())

            with patch("platform.machine", return_value="x86_64"):
                self.assertFalse(vis.is_apple_silicon())


class TestLibraryLoading(unittest.TestCase):
    """Verifies GLFW and Vulkan DLL loading candidate paths across Windows, macOS, and Linux."""

    def test_glfw_loading_candidates_on_windows(self):
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = vis.load_glfw_dll()
                self.assertIsNotNone(dll)
                called_path = str(mock_cdll.call_args[0][0]).lower()
                self.assertIn("glfw", called_path)

    def test_glfw_loading_candidates_on_macos(self):
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = vis.load_glfw_dll()
                self.assertIsNotNone(dll)
                called_path = str(mock_cdll.call_args[0][0])
                self.assertTrue("glfw" in called_path and (".dylib" in called_path or "opt" in called_path))

    def test_vulkan_loading_candidates_on_windows(self):
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = vis.load_vulkan_dll()
                self.assertIsNotNone(dll)
                called_path = str(mock_cdll.call_args[0][0]).lower()
                self.assertIn("vulkan", called_path)

    def test_vulkan_loading_candidates_on_macos(self):
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            with patch("ctypes.CDLL") as mock_cdll:
                mock_cdll.return_value = MagicMock()
                dll = vis.load_vulkan_dll()
                self.assertIsNotNone(dll)
                called_path = str(mock_cdll.call_args[0][0])
                self.assertTrue("vulkan" in called_path or "MoltenVK" in called_path)


class TestRendererWindowHandlesAndPointer(unittest.TestCase):
    """Verifies native window handles and mouse query adaptations on Windows and macOS."""

    def test_win32_window_handle(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()
        renderer._window = 0x54321
        renderer._glfw = MagicMock()
        renderer._glfw.glfwGetWin32Window.return_value = 0x99999

        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            self.assertEqual(renderer.win32_window(), 0x99999)
            self.assertEqual(renderer.cocoa_window(), 0)
            self.assertEqual(renderer.x11_window(), 0)
            self.assertIsNone(renderer.x11_display())

    def test_cocoa_window_handle(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()
        renderer._window = 0x54321
        renderer._glfw = MagicMock()
        renderer._glfw.glfwGetCocoaWindow.return_value = 0x77777

        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            self.assertEqual(renderer.cocoa_window(), 0x77777)
            self.assertEqual(renderer.win32_window(), 0)
            self.assertEqual(renderer.x11_window(), 0)
            self.assertIsNone(renderer.x11_display())

    def test_root_pointer_win32_fallback(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()
        renderer._cur_pos = (200, 300)
        # ``_IS_WIN`` is fixed at import time, so patching sys.platform alone
        # only simulated the other platforms on a Linux or macOS host. Ask
        # GetCursorPos to fail so the documented fallback is what runs here.
        user32 = MagicMock()
        user32.GetCursorPos.return_value = 0
        with patch("sys.platform", "win32"), \
             patch("platform.system", return_value="Windows"), \
             patch.object(vis, "_IS_WIN", True), \
             patch.object(vis, "_IS_MAC", False), \
             patch.object(vis, "_IS_LINUX", False), \
             patch("ctypes.windll", MagicMock(user32=user32), create=True):
            pos = renderer.root_pointer()
            self.assertEqual(pos, (200, 300))

    def test_root_pointer_macos_fallback(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()
        renderer._cur_pos = (150, 250)
        renderer.cursor = (50.0, 75.0)
        with patch("sys.platform", "darwin"), \
             patch("platform.system", return_value="Darwin"), \
             patch.object(vis, "_IS_WIN", False), \
             patch.object(vis, "_IS_MAC", True), \
             patch.object(vis, "_IS_LINUX", False):
            pos = renderer.root_pointer()
            self.assertEqual(pos, (200, 325))

    def test_open_skips_x11_on_macos_and_windows(self):
        """Renderer.open() must not load libX11.so on Windows or macOS."""
        renderer = vis.LiquidVisualizerVulkanRenderer()

        # On Windows
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("scripts.mp_liquid_visualizer_vulkan.load_glfw_dll") as mock_lg:
                mock_lg.return_value = MagicMock()
                mock_lg.return_value.glfwInit.return_value = 0  # Fail early after init
                with self.assertRaises(RuntimeError):
                    renderer.open()
                self.assertIsNone(renderer._x11)

        # On macOS
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            with patch("scripts.mp_liquid_visualizer_vulkan.load_glfw_dll") as mock_lg:
                mock_lg.return_value = MagicMock()
                mock_lg.return_value.glfwInit.return_value = 0  # Fail early after init
                with self.assertRaises(RuntimeError):
                    renderer.open()
                self.assertIsNone(renderer._x11)


class TestMoltenVKAndPortabilitySupport(unittest.TestCase):
    """Verifies MoltenVK portability flags and extensions on macOS."""

    def test_moltenvk_portability_instance_flag_on_macos(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()
        renderer._glfw = MagicMock()
        renderer._vulkan = MagicMock()
        renderer._vulkan.vkCreateInstance.return_value = 0

        # Simulate GLFW required instance extensions
        req_exts = [b"VK_KHR_surface"]
        count = ctypes.c_uint32(len(req_exts))
        arr = (ctypes.c_char_p * len(req_exts))(*req_exts)
        renderer._glfw.glfwGetRequiredInstanceExtensions.return_value = arr

        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            renderer._create_instance()
            info = renderer._instance_info
            # Flag VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR = 0x00000001 must be set
            self.assertTrue(bool(info.flags & vis.VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR))
            self.assertIn(b"VK_KHR_portability_enumeration", renderer._ext_names)


class TestCrossPlatformKeyHandlingAndLaunchers(unittest.TestCase):
    """Verifies cross-platform keybindings, player termination, and launcher scripts."""

    def test_shift_k_kill_command_cross_platform(self):
        renderer = vis.LiquidVisualizerVulkanRenderer()

        # On Windows: stops the player by command line, never by window title.
        # The player titles its console "MP Audio Player" and runs inside the
        # manager's terminal, so a WINDOWTITLE kill also closed the manager.
        with patch("sys.platform", "win32"), patch("platform.system", return_value="Windows"):
            with patch("subprocess.run") as mock_run:
                renderer._on_key(None, 75, 0, vis.GLFW_PRESS, 1)  # Shift+K
                self.assertEqual(mock_run.call_count, 1)
                first_call = str(mock_run.call_args_list[0])
                self.assertIn("MP_Audio_Player", first_call)
                self.assertNotIn("WINDOWTITLE", first_call)

        # On macOS / Linux: uses pkill
        with patch("sys.platform", "darwin"), patch("platform.system", return_value="Darwin"):
            with patch("subprocess.run") as mock_run:
                renderer._on_key(None, 75, 0, vis.GLFW_PRESS, 1)  # Shift+K
                self.assertEqual(mock_run.call_count, 1)
                call_str = str(mock_run.call_args_list[0])
                self.assertIn("pkill", call_str)

    def test_windows_launch_liquid_visualizer_bat_exists(self):
        root_bat = ROOT / "launch_liquid_visualizer.bat"
        scripts_bat = ROOT / "scripts" / "launch_liquid_visualizer.bat"
        self.assertTrue(root_bat.is_file(), "launch_liquid_visualizer.bat must exist in root")
        self.assertTrue(scripts_bat.is_file(), "launch_liquid_visualizer.bat must exist in scripts")

        content = scripts_bat.read_text(encoding="utf-8")
        self.assertIn("MP Liquid Visualizer", content)
        self.assertIn("MP_Liquid_Visualizer.py", content)

    def test_launch_liquid_visualizer_sh_cross_platform(self):
        sh_script = ROOT / "scripts" / "launch_liquid_visualizer.sh"
        self.assertTrue(sh_script.is_file())
        self.assertTrue(os.access(sh_script, os.X_OK))

        content = sh_script.read_text(encoding="utf-8")
        self.assertIn("/opt/homebrew/bin", content)
        self.assertIn("MP_Liquid_Visualizer.py", content)

    def test_shortcut_launcher_marks_its_window_as_standalone(self):
        """The desktop shortcut must not inherit the player's bond state.

        ``liquid_player_visualizer.json`` records ``"active": true`` while the
        Liquid Player wants a companion, and nothing clears it when the player
        exits. A standalone window that honoured that stale flag opened
        unfocused, then bonded "behind" a player that was not running. With no
        player window to stack against, ``_lower_below_player`` falls back to
        ``XLowerWindow`` and drops the visualizer to the bottom of the stack,
        under every other application -- so clicking the shortcut looked like
        it did nothing.

        ``MP_VISUALIZER_DETACHED=1`` is the flag the player's own free-window
        path uses; the shortcut launcher has to set it too.
        """
        for name in ("scripts/launch_liquid_visualizer.sh",
                     "scripts/launch_liquid_visualizer.bat"):
            content = (ROOT / name).read_text(encoding="utf-8")
            self.assertIn(
                "MP_VISUALIZER_DETACHED",
                content,
                f"{name} must mark the shortcut window standalone",
            )
        sh = (ROOT / "scripts" / "launch_liquid_visualizer.sh").read_text(encoding="utf-8")
        self.assertIn("export MP_VISUALIZER_DETACHED=1", sh)
        # The player spawns its companion directly; this launcher must not mark
        # itself as one (a comment mentioning the name is fine, an export is not).
        self.assertNotIn("MP_VISUALIZER_COMPANION=1", sh)

    def test_mix_archive_manager_visualizer_cli_command(self):
        mam_sh = ROOT / "scripts" / "Mix_Archive_Manager.sh"
        content = mam_sh.read_text(encoding="utf-8")
        self.assertIn("visualizer|--visualizer|vis|--vis", content)
        self.assertIn("launch_mp_liquid_visualizer", content)

        bin_script = ROOT / "bin" / "mix-archive-manager"
        bin_content = bin_script.read_text(encoding="utf-8")
        self.assertIn('"visualizer"', bin_content)
        self.assertIn("MP_Liquid_Visualizer.py", bin_content)


class TestMacOSVulkanLoaderPath(unittest.TestCase):
    def test_runtime_adds_loader_directory_and_moltenvk_icd(self):
        with tempfile.TemporaryDirectory() as tmp:
            prefix = Path(tmp)
            lib = prefix / "lib"
            icd_dir = prefix / "etc" / "vulkan" / "icd.d"
            lib.mkdir()
            icd_dir.mkdir(parents=True)
            (lib / "libvulkan.1.dylib").write_bytes(b"")
            icd = icd_dir / "MoltenVK_icd.json"
            icd.write_text("{}\n", encoding="utf-8")
            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("DYLD_FALLBACK_LIBRARY_PATH", None)
                os.environ.pop("VK_ICD_FILENAMES", None)
                os.environ.pop("VK_DRIVER_FILES", None)
                env = vis.macos_vulkan_runtime([str(prefix)])
            self.assertIn(str(lib), env["DYLD_FALLBACK_LIBRARY_PATH"].split(os.pathsep))
            self.assertIn(str(Path.home() / "lib"), env["DYLD_FALLBACK_LIBRARY_PATH"])
            self.assertEqual(env["VK_ICD_FILENAMES"], str(icd))

    def test_runtime_is_empty_without_a_loader(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(vis.macos_vulkan_runtime([tmp]), {})


if __name__ == "__main__":
    unittest.main()
