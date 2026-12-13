#!/usr/bin/env python3
"""Windows installs shortcuts and the tray into the signed-in user's profile."""

import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))


class TestWindowsUserIntegration(unittest.TestCase):
    def test_installer_does_not_need_python_on_windows(self):
        install = (ROOT / "scripts" / "install.sh").read_text(encoding="utf-8")
        windows = install.index('"$HOST_OS" = "windows"')
        helper = install.index("install_windows_user.sh", windows)
        python_required = install.index("python3 is required", helper)
        self.assertLess(helper, python_required)
        self.assertIn("mp_system_tray.py", install)
        self.assertIn("--install", install)

    def test_shortcuts_target_the_user_profile_desktop(self):
        script = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        self.assertIn("DesktopDirectory", script)
        self.assertIn("User Shell Folders", script)
        self.assertIn("explorer.exe", script)
        for name in (
            "MP Liquid Player",
            "MP Mix Manager",
            "MP Gui",
            "MP Liquid Visualizer",
        ):
            self.assertIn(name, script)
        self.assertIn("launch_liquid_glass.bat", script)
        self.assertIn("launch_liquid_visualizer.bat", script)
        self.assertIn("manager.bat", script)
        self.assertIn("launch_mp_gui.bat", script)
        self.assertIn("windows_tray.ps1", script)
        self.assertIn("Startup", script)
        self.assertIn("LogonType Interactive", script)
        self.assertIn("Stop-MpTrayProcess", script)
        self.assertIn("HideIcons", script)
        self.assertIn("Show-MpDesktopIcons", script)
        self.assertNotIn("CommonDesktopDirectory", script)
        self.assertNotIn("Public\\Desktop", script)

    def test_ensure_tray_uses_the_same_stay_open_mode_as_startup(self):
        script = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        ensure = script.split('if ($Action -eq "EnsureTray")', 1)[1].split("\n}", 1)[0]
        self.assertIn("Start-MpTray -InstallRoot $Root -Stay", ensure)

    def test_tray_icon_uses_the_windows_notification_area(self):
        tray = (ROOT / "scripts" / "windows_tray.ps1").read_text(encoding="utf-8")
        self.assertIn("NotifyIcon", tray)
        self.assertIn("Local\\MPMixManagerTray", tray)
        self.assertIn("Launch MP Gui", tray)
        self.assertIn("Launch MP Liquid Player", tray)
        self.assertIn("Launch MP Mix Manager", tray)
        self.assertIn("Close MP Mix Manager (Closes everything)", tray)
        self.assertIn("windows_liquid_glass_icon.ps1", tray)
        self.assertIn("mp_liquid_glass_icon.png", tray)
        integration = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        helper = (ROOT / "scripts" / "windows_liquid_glass_icon.ps1").read_text(encoding="utf-8")
        self.assertIn("windows_liquid_glass_icon.ps1", integration)
        self.assertIn("Get-MpLiquidGlassIconPath", integration)
        self.assertLess(
            helper.index("mp_liquid_glass_icon.png"),
            helper.index("MP_Mix_Manager_Windows_Icon.ico"),
        )
        self.assertIn("NotifyIconOverflowWindow", tray)
        self.assertIn("Shell_TrayWnd", tray)
        self.assertIn("User Promoted Notification Area", tray)
        self.assertIn("promoted already", tray)
        self.assertNotIn("EnableAutoTray", tray)
        self.assertNotIn("SetPreference", tray)

    def test_the_launcher_does_not_block_on_the_companion_start(self):
        # manager.bat used to wait for the whole desktop integration before the
        # Bash menu could draw. On Windows 10 that wait includes up to 20 s for
        # the Web Companion process plus 20 s for its port, so the terminal sat
        # blank for about a minute and looked hung.
        manager = (ROOT / "manager.ps1").read_text(encoding="utf-8")
        self.assertIn("-Quick", manager)
        self.assertNotIn("$proc.WaitForExit", manager)
        self.assertIn("Start-Process", manager)
        self.assertIn("windows_integration.err.log", manager)
        integration = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        self.assertIn("[switch]$Quick", integration)
        self.assertIn("Quick repair complete", integration)
        # A full install still waits for and starts the companion.
        self.assertIn("Start-MpCompanion -InstallRoot $Root", integration)

    def test_manager_and_tray_helper_repair_a_windows_profile(self):
        manager = (ROOT / "manager.ps1").read_text(encoding="utf-8")
        self.assertIn("windows_user_integration.ps1", manager)
        self.assertIn("-Action Install", manager)
        # The launcher only reads the stamp. The integration script writes it
        # after the shortcuts exist, so a repair that fails after Start-Process
        # is tried again on the next launch. Uninstall deletes the stamp.
        self.assertIn(".windows_integration", manager)
        self.assertIn("MP_FORCE_INTEGRATION", manager)
        self.assertNotIn("WriteAllText", manager)
        self.assertIn("function Install-MpLaunchPrerequisites", manager)
        self.assertLess(manager.index("function Find-MpBash"), manager.index("\n$Bash = Find-MpBash"))
        self.assertLess(manager.index("function Add-MpPythonToPath"), manager.index("\nAdd-MpPythonToPath"))
        self.assertIn('$integrationKey = "$Dir|$integrationVersion"', manager)
        integration = (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8")
        self.assertIn('"$InstallRoot|$version"', integration)
        self.assertIn("MP_SKIP_PREREQ_INSTALL", manager)
        self.assertIn("--id Git.Git", manager)
        self.assertIn("--id Python.Python.3.12", manager)
        self.assertIn("--scope user", manager)
        self.assertIn("Write-MpIntegrationMarker", (ROOT / "scripts" / "windows_user_integration.ps1").read_text(encoding="utf-8"))
        self.assertIn(".windows_integration", (ROOT / "scripts" / "uninstall_integration.py").read_text(encoding="utf-8"))
        shell = (ROOT / "scripts" / "mp_system_tray.sh").read_text(encoding="utf-8")
        self.assertLess(shell.index("_is_windows_host"), shell.index("import PySide6.QtWidgets"))
        self.assertIn("install_windows_user.sh", shell)
        helper = (ROOT / "scripts" / "install_windows_user.sh").read_text(encoding="utf-8")
        self.assertIn("MSYS_NO_PATHCONV", helper)
        self.assertIn("cygpath", helper)
        self.assertIn("wslpath", helper)

    def test_mix_manager_opens_at_125_percent(self):
        # Windows Terminal's built-in font is 12pt and it has no zoom flag.
        # 15pt is 125% of that, on a profile the launcher selects with -p.
        # The user's other terminals are not given a new font size.
        manager = (ROOT / "manager.ps1").read_text(encoding="utf-8")
        launch = manager.split("& $Wt", 1)[1].split("\n", 1)[0]
        self.assertIn('--title "MP Mix Archive Manager"', launch)
        self.assertIn('-p "MP Mix Archive Manager"', launch)
        self.assertIn('"$Bash"', launch)
        self.assertLess(launch.index("-p "), launch.index('"$Bash"'))
        # A desktop launch is hidden. It must open Terminal as its own window
        # instead of keeping the launcher's black console.
        self.assertIn("MP_QUIET_LAUNCH", manager)
        quiet = manager.split('if ($quiet)', 1)[1].split("} else {", 1)[0]
        self.assertIn("Start-Process -FilePath $Wt", quiet)
        self.assertIn("MP Mix Archive Manager", quiet)
        self.assertIn("Install-MpMixManagerZoomProfile", manager)
        self.assertIn(r"Fragments\MPMixManager", manager)
        self.assertNotIn("ConvertTo-Json", manager)
        self.assertNotIn("MP_CONSOLE_ZOOM", manager)
        fragment = json.loads(
            (ROOT / "scripts" / "windows_terminal" / "MPMixManager.json").read_text(encoding="utf-8")
        )
        profile = fragment["profiles"][0]
        self.assertEqual(profile["name"], "MP Mix Archive Manager")
        self.assertEqual(profile["guid"], "{bca8f977-5c1b-56aa-a983-08629f2fd027}")
        self.assertTrue(profile["hidden"])
        self.assertEqual(profile["font"]["size"], 15)
        self.assertEqual(profile["fontSize"], 15)
        self.assertEqual(profile["font"]["size"], int(round(12 * 1.25)))

    def test_launchers_skip_the_store_python_alias(self):
        finder = (ROOT / "scripts" / "windows_find_python.cmd").read_text(encoding="utf-8")
        self.assertIn("WindowsApps", finder)
        self.assertIn("anaconda3", finder)
        self.assertLess(finder.index(r"venv\Scripts\python.exe"), finder.index("anaconda3"))
        for name in ("scripts/launch_liquid_glass.bat", "scripts/launch_liquid_visualizer.bat"):
            text = (ROOT / name).read_text(encoding="utf-8")
            self.assertIn("windows_find_python.cmd", text)
            self.assertNotIn('set "PYTHON_BIN=python.exe"', text)


if __name__ == "__main__":
    unittest.main()
