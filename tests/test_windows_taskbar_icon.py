#!/usr/bin/env python3
"""The Windows taskbar button uses the same icon as the desktop shortcut.

These tests do not open MP Liquid Player, MP Gui, the visualizer, the mixer,
or MP Mix Manager.
"""

import ctypes
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from windows_taskbar_icon import (  # noqa: E402
    APP_IDS,
    _PROPVARIANT,
    app_id_for_shortcut,
    apply_hwnd,
    current_app_id,
    icon_file,
    read_shortcut_app_id,
    stamp_shortcut,
)

PYTHON = ROOT / "venv" / "Scripts" / "python.exe"
PYTHONW = ROOT / "venv" / "Scripts" / "pythonw.exe"
HOSTS = (
    (ROOT / "scripts" / "liquid_glass_opengl.py", "self._window = self._create_window()"),
    (ROOT / "scripts" / "liquid_glass_vulkan.py", "self._window = self._create_window()"),
    (ROOT / "scripts" / "mp_liquid_visualizer_vulkan.py", "self._window = self._create_window()"),
    (ROOT / "scripts" / "liquid_player_visualizer.py", "self._window = window"),
    (ROOT / "MP_Liquid_Mixer" / "MP_Liquid_Mixer.py", "window = Gtk.Window()"),
)


def _powershell():
    root = os.environ.get("SystemRoot") or r"C:\Windows"
    return str(Path(root) / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe")


class TestTaskbarIdentity(unittest.TestCase):
    def test_propvariant_is_the_64_bit_layout(self):
        self.assertEqual(ctypes.sizeof(_PROPVARIANT), 24)

    def test_shortcut_names_map_to_distinct_ids(self):
        expected = {
            "MP Liquid Player": APP_IDS["player"],
            "MP Gui": APP_IDS["gui"],
            "MP Liquid Visualizer": APP_IDS["visualizer"],
            "MP Liquid Mixer": APP_IDS["mixer"],
            "MP Mix Manager": APP_IDS["manager"],
        }
        self.assertEqual(len(set(expected.values())), 5)
        for name, app_id in expected.items():
            self.assertEqual(app_id_for_shortcut(name), app_id)
        self.assertEqual(app_id_for_shortcut("MP Mix Manager Tray"), "")
        self.assertEqual(app_id_for_shortcut("MP Web Companion"), "")
        self.assertEqual(app_id_for_shortcut("MPlanetarian Dreamworlds Simulator"), "")

    def test_script_name_wins_over_an_inherited_id(self):
        inherited = {
            "MP_APP_USER_MODEL_ID": APP_IDS["player"],
            "MP_GUI_SESSION": "1",
        }
        cases = (
            (["MP_Liquid_Visualizer.py"], APP_IDS["visualizer"]),
            (["mp_liquid_visualizer_vulkan.py"], APP_IDS["visualizer"]),
            (["MP_Liquid_Mixer.py"], APP_IDS["mixer"]),
            (["MP_Audio_Player_Liquid_Glass_OpenGL.py", "--manager"], APP_IDS["gui"]),
            (["liquid_glass_vulkan.py", "--manager"], APP_IDS["gui"]),
            (["MP_Audio_Player_Liquid_Glass_OpenGL.py"], APP_IDS["player"]),
            (["liquid_glass_opengl.py"], APP_IDS["player"]),
        )
        with patch.dict(os.environ, inherited, clear=False):
            for argv, app_id in cases:
                with patch.object(sys, "argv", argv):
                    self.assertEqual(current_app_id(), app_id, argv)

    def test_ids_are_shared_by_the_quiet_launcher(self):
        module = (ROOT / "scripts" / "windows_taskbar_icon.py").read_text(encoding="utf-8")
        launcher = (ROOT / "scripts" / "windows_quiet_launch.vbs").read_text(encoding="utf-8")
        for app_id in APP_IDS.values():
            self.assertIn(app_id, module)
            self.assertIn(app_id, launcher)

    def test_hosts_claim_an_id_before_the_window_exists(self):
        for path, marker in HOSTS:
            text = path.read_text(encoding="utf-8")
            claim = text.index("claim_current_app()")
            window = text.index(marker, claim)
            apply = text.index("apply_process_windows()", window)
            self.assertLess(claim, window, path.name)
            self.assertLess(window, apply, path.name)

    def test_glass_hosts_still_name_the_png(self):
        for name in ("scripts/liquid_glass_opengl.py", "scripts/liquid_glass_vulkan.py"):
            text = (ROOT / name).read_text(encoding="utf-8")
            self.assertIn('"mp_liquid_glass_icon.png"', text)

    def test_manager_helper_paints_the_terminal_and_publishes_the_grid_first(self):
        source = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        hider = source.split("cat <<'PY' > \"$hider_py\"", 1)[1].split("\nPY\n", 1)[0]
        self.assertIn("from windows_taskbar_icon import apply_manager_taskbar_icon", hider)
        self.assertIn('MP_SCRIPTS_DIR="$SCRIPT_DIR/scripts"', source)
        self.assertIn("_taskbar_icon_tries in (20, 40)", hider)
        self.assertLess(
            hider.index("os.replace(tmp, size_path)"),
            hider.index("SetConsoleScreenBufferSize(h,"),
        )
        self.assertIn('if not os.environ.get("WT_SESSION"):', hider)
        self.assertIn("time.sleep(0.05)", hider)
        self.assertNotIn("time.sleep(0.15)", hider)

    def test_installers_stamp_the_five_apps_only(self):
        installer = (ROOT / "scripts" / "install_desktop_shortcuts.py").read_text(encoding="utf-8")
        windows = installer.split('elif platform_name == "windows":', 1)[1].split("else:", 1)[0]
        self.assertLess(windows.index("writer("), windows.index("_stamp_windows_shortcut_identity"))
        integration = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        loop = integration.split("foreach ($item in $items)", 1)[1].split("$trayScript", 1)[0]
        self.assertIn("Set-MpShortcutAppId", loop)
        self.assertIn("windows_taskbar_icon", integration)
        after_tray = integration.split("$trayScript", 1)[1]
        self.assertNotIn("Set-MpShortcutAppId", after_tray)
        manager = (ROOT / "manager.ps1").read_text(encoding="utf-8")
        self.assertIn("mp_liquid_glass_icon.ico", manager)
        self.assertNotIn("ConvertTo-Json", manager)
        fragment = (ROOT / "scripts" / "windows_terminal" / "MPMixManager.json").read_text(encoding="utf-8")
        self.assertNotIn('"icon"', fragment)

    def test_a_stand_in_lnk_is_not_opened_as_a_shortcut(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "MP Liquid Player.lnk"
            path.write_text("shortcut\n", encoding="utf-8")
            self.assertFalse(stamp_shortcut(path, APP_IDS["player"]))
            self.assertFalse(stamp_shortcut(Path(tmp) / "missing.lnk", APP_IDS["player"]))


@unittest.skipUnless(sys.platform == "win32", "windows taskbar")
class TestTaskbarIconOnWindows(unittest.TestCase):
    def test_the_shortcut_icon_file_loads(self):
        path = icon_file()
        self.assertTrue(path, "assets/mp_liquid_glass_icon.ico is missing")
        user32 = ctypes.WinDLL("user32", use_last_error=True)
        user32.LoadImageW.argtypes = [
            ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_uint,
            ctypes.c_int, ctypes.c_int, ctypes.c_uint,
        ]
        user32.LoadImageW.restype = ctypes.c_void_p
        user32.DestroyIcon.argtypes = [ctypes.c_void_p]
        user32.DestroyIcon.restype = ctypes.c_int
        for size in (16, 32):
            handle = user32.LoadImageW(None, path, 1, size, size, 0x10)
            self.assertTrue(handle, size)
            user32.DestroyIcon(handle)

    def test_a_hidden_window_receives_the_shortcut_icon(self):
        user32 = ctypes.WinDLL("user32", use_last_error=True)
        user32.CreateWindowExW.argtypes = [
            ctypes.c_ulong, ctypes.c_wchar_p, ctypes.c_wchar_p, ctypes.c_ulong,
            ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
            ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
        ]
        user32.CreateWindowExW.restype = ctypes.c_void_p
        user32.DestroyWindow.argtypes = [ctypes.c_void_p]
        user32.DestroyWindow.restype = ctypes.c_int
        user32.SendMessageW.argtypes = [
            ctypes.c_void_p, ctypes.c_uint, ctypes.c_size_t, ctypes.c_ssize_t,
        ]
        user32.SendMessageW.restype = ctypes.c_ssize_t
        hwnd = user32.CreateWindowExW(
            0, "STATIC", "MP taskbar icon probe", 0,
            0, 0, 0, 0, None, None, None, None,
        )
        self.assertTrue(hwnd, ctypes.get_last_error())
        try:
            self.assertTrue(apply_hwnd(hwnd, APP_IDS["player"]))
            icon = user32.SendMessageW(hwnd, 0x007F, 1, 0)
            self.assertNotEqual(int(icon), 0)
        finally:
            user32.DestroyWindow(hwnd)

    def test_stamping_keeps_the_target_and_stores_the_id(self):
        icon = ROOT / "assets" / "mp_liquid_glass_icon.ico"
        self.assertTrue(icon.is_file())
        integration = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        code = integration.split("$code = '", 1)[1].split("'", 1)[0]
        self.assertIn("stamp_shortcut", code)
        flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        with tempfile.TemporaryDirectory() as tmp:
            link = Path(tmp) / "MP Liquid Player.lnk"
            env = os.environ.copy()
            env["MP_TEST_LNK"] = str(link)
            env["MP_TEST_ICON"] = str(icon)
            created = subprocess.run(
                [
                    _powershell(), "-NoProfile", "-Command",
                    "$s = New-Object -ComObject WScript.Shell; "
                    "$l = $s.CreateShortcut($env:MP_TEST_LNK); "
                    "$l.TargetPath = Join-Path $env:SystemRoot 'System32\\wscript.exe'; "
                    "$l.Arguments = 'player'; "
                    "$l.IconLocation = ($env:MP_TEST_ICON + ',0'); "
                    "$l.Save()",
                ],
                env=env, check=False, capture_output=True, text=True, timeout=30,
                creationflags=flags,
            )
            self.assertEqual(created.returncode, 0, created.stderr)
            before = _lnk_fields(link)
            stamped = subprocess.run(
                [str(PYTHON), "-c", code, str(ROOT / "scripts"), str(link), "MP Liquid Player"],
                check=False, capture_output=True, text=True, timeout=30,
                creationflags=flags,
            )
            self.assertEqual(stamped.returncode, 0, stamped.stderr)
            self.assertEqual(read_shortcut_app_id(link), APP_IDS["player"])
            after = _lnk_fields(link)
            self.assertEqual(after, before)
            self.assertIn("wscript.exe", after[0].lower())
            self.assertIn("mp_liquid_glass_icon.ico", after[2].lower())


def _lnk_fields(path: Path):
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    env = os.environ.copy()
    env["MP_TEST_LNK"] = str(path)
    result = subprocess.run(
        [
            _powershell(), "-NoProfile", "-Command",
            "$s = New-Object -ComObject WScript.Shell; "
            "$l = $s.CreateShortcut($env:MP_TEST_LNK); "
            "Write-Output ($l.TargetPath + '|' + $l.Arguments + '|' + $l.IconLocation)",
        ],
        env=env, check=False, capture_output=True, text=True, timeout=30,
        creationflags=flags,
    )
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    target, arguments, icon = result.stdout.strip().split("|", 2)
    return target, arguments, icon


if __name__ == "__main__":
    unittest.main()
