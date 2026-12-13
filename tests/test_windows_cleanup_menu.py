#!/usr/bin/env python3
"""Windows 10/11 has its own allow-listed cleanup menu.

The Linux maintenance page grew package-manager steps (DNF, Flatpak, ostree,
fstrim, swapoff). None of those belong on Windows. These tests pin the
replacement:

  * the maintenance entry hands Windows/WSL straight to the new page;
  * every destructive action is measured, and the complete suite asks first;
  * the PowerShell helper works from an allow-list of caches, stale temp files
    and diagnostic history, and never follows a junction;
  * MP Mix Manager's cache, MP_Error.log and the other clearable history files
    are in the list, while user data is not.
"""

import unittest
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
MGR_SH = BASE_DIR / "scripts" / "Mix_Archive_Manager.sh"
WIN_PS1 = BASE_DIR / "scripts" / "windows_cleanup.ps1"


class TestWindowsCleanupWiring(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = MGR_SH.read_text(encoding="utf-8")

    def test_windows_is_routed_to_its_own_page_before_the_generic_menu(self):
        body = self.text.split("manage_system_maintenance()", 1)[1]
        route = body[: body.find("while true;")]
        self.assertIn('"$OS_TYPE" = "windows"', route)
        self.assertIn('"$OS_TYPE" = "wsl"', route)
        self.assertIn("manage_windows_maintenance", route)
        self.assertIn("return 0", route)

    def test_windows_page_has_the_safe_actions(self):
        body = self.text.split("manage_windows_maintenance()", 1)[1].split(
            "\nmanage_system_maintenance()", 1
        )[0]
        for label in (
            "Clean MP Mix Manager Cache, Error Log & History Files",
            "Clear Stale Temporary Files",
            "Clear Windows Error Reporting (WER) History",
            "Rebuild Thumbnail & Icon Caches",
            "Clear User Crash Dumps",
            "Empty Recycle Bin for the System Drive",
            "Run Complete Safe Windows Cleanup Suite",
            "Open Windows Disk Cleanup",
        ):
            self.assertIn(label, body)
        # The page must not fall through to a Linux package-manager action.
        for linux_only in ("swapoff", "fstrim", "rpm-ostree", "flatpak uninstall"):
            self.assertNotIn(linux_only, body)

    def test_each_cleanup_step_is_measured(self):
        suite = self.text.split("mp_do_windows_cleanup_suite()", 1)[1].split(
            "\nmanage_windows_maintenance", 1
        )[0]
        self.assertGreaterEqual(suite.count("_mp_cleanup_step "), 5)
        self.assertIn("_mp_cleanup_summary", suite)

    def test_complete_suite_asks_first_and_leaves_the_recycle_bin(self):
        idx = self.text.find("mp_do_windows_cleanup_suite; press_enter")
        self.assertGreater(idx, 0)
        window = self.text[max(0, idx - 320):idx]
        self.assertIn("mp_confirm_destructive", window)
        suite = self.text.split("mp_do_windows_cleanup_suite()", 1)[1].split(
            "\nmanage_windows_maintenance", 1
        )[0]
        self.assertNotIn("_mp_win_clean_recycle_bin", suite)
        self.assertIn("Recycle Bin was not emptied", suite)

    def test_recycle_bin_has_its_own_confirmation(self):
        body = self.text.split("manage_windows_maintenance()", 1)[1].split(
            "\nmanage_system_maintenance()", 1
        )[0]
        idx = body.find("mp_do_windows_recycle_bin")
        self.assertGreater(idx, 0)
        window = body[max(0, idx - 320):idx]
        self.assertIn("mp_confirm_destructive", window)
        self.assertIn("cannot be restored", window)

    def test_windows_measurement_uses_the_system_drive(self):
        body = self.text.split("_mp_free_kb()", 1)[1].split("\n_mp_human_kb", 1)[0]
        self.assertIn("_mp_win_free_kb", body)
        self.assertIn('"${OS_TYPE:-}" = "windows"', body)
        self.assertIn('"${OS_TYPE:-}" = "wsl"', body)

    def test_powershell_wrapper_cannot_wait_on_a_prompt(self):
        body = self.text.split("_mp_win_cleanup_ps()", 1)[1].split("\n_mp_win_clean_mp_cache", 1)[0]
        self.assertIn("-NoProfile", body)
        self.assertIn("-NonInteractive", body)
        self.assertIn("ExecutionPolicy Bypass", body)
        self.assertIn("-File", body)
        self.assertIn("MP_WIN_CLEAN_DRY_RUN", body)
        self.assertIn('-CacheDir "$cache_win"', body)
        self.assertIn('-MpCacheDir "$cache2_win"', body)

    def test_old_blanket_temp_wipe_is_gone(self):
        self.assertNotIn(r"Remove-Item -Path $env:TEMP\*", self.text)
        self.assertIn("scripts/windows_cleanup.ps1", self.text)

    def test_main_menu_names_the_windows_page(self):
        self.assertIn('maintenance_label="Windows 10/11 System Cleanup"', self.text)
        self.assertIn('"32|${maintenance_label}|', self.text)


class TestWindowsCleanupHelper(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = WIN_PS1.read_text(encoding="utf-8")

    def test_helper_validates_every_action(self):
        for action in (
            "MpCache",
            "Temp",
            "Wer",
            "Thumbnails",
            "CrashDumps",
            "RecycleBin",
            "Trim",
            "DiskCleanup",
        ):
            self.assertIn(f"'{action}'", self.text)

    def test_mp_cache_and_history_files_are_allow_listed(self):
        for name in (
            "archive_scan_cache.json",
            "header_cache.env",
            "web_companion_frame_cache.json",
            "perf_display.cache",
            "menu_timing.log",
            "MP_Error.log",
            "user_activity.jsonl",
            "MP_Reporter_Email.log",
            "running_history.log",
            "IMPORT_LOGS",
            "BACKUP_LOGS",
            "VERIFY_LOGS",
        ):
            self.assertIn(name, self.text)

    def test_user_data_is_not_in_the_allow_list(self):
        for name in ("config.env", "playback_resume.json", "music_folders.json"):
            self.assertNotIn(f"'{name}'", self.text,
                             f"{name} must never be a cleanup target")
        for name in ("music_folders.json", "scheduled_mixes.json"):
            self.assertNotIn(f'"{name}"', self.text,
                             f"{name} must never be a cleanup target")

    def test_junctions_and_symlinks_are_never_followed(self):
        self.assertIn("ReparsePoint", self.text)
        self.assertIn("Remove-Item -LiteralPath", self.text)
        # A recursive wildcard on TEMP is exactly the old unsafe shape.
        self.assertNotIn("Remove-Item -Path $env:TEMP\\*", self.text)

    def test_stale_actions_honour_the_age_limit(self):
        for action in ("Clear-MpTemp", "Clear-MpWer", "Clear-MpCrashDumps"):
            body = self.text.split(f"function {action}", 1)[1].split("\nfunction ", 1)[0]
            self.assertIn("OlderThanHours", body)
        self.assertIn("LastWriteTime -lt $cutoff", self.text)

    def test_dry_run_deletes_nothing(self):
        # The branch must return before Remove-Item for the dry run.
        body = self.text.split("function Remove-MpItem", 1)[1].split("\nfunction ", 1)[0]
        dry = body.find("if ($DryRun)")
        remove = body.find("Remove-Item -LiteralPath")
        self.assertGreater(dry, 0)
        self.assertGreater(remove, dry)


if __name__ == "__main__":
    unittest.main()
