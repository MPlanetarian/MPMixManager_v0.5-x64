#!/usr/bin/env python3
"""Regression tests for Windows menu resize detection and startup performance."""

import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
MANAGER = ROOT / "Mix_Archive_Manager.sh"


def _bash(body: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", body],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=60,
    )


class WindowsMenuPerformanceAndResizeTest(unittest.TestCase):
    def test_read_nav_key_on_windows_uses_timed_read_for_resize(self):
        """Windows read_nav_key must not block forever, or resize never fires."""
        source = MANAGER.read_text(encoding="utf-8", errors="replace")
        fn = source.split("read_nav_key() {", 1)[1].split("\n}\n", 1)[0]
        self.assertIn("-t ", fn.split("if [[ \"${_NAV_WIN_CON:-0}\" -eq 1 ]]; then", 1)[1].split("else", 1)[0])

        res = _bash(
            """
            source ./Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
            _gamepad_take() { return 1; }
            _NAV_WIN_CON=1
            _nav_pending=""
            _resize_pending() { return 0; }
            key=""
            read_nav_key key </dev/null
            printf 'KEY=%s\\n' "$key"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "KEY=RESIZE")

    def test_mpris_and_proc_mounts_fast_path_on_windows(self):
        """Linux-only MPRIS and /proc/mounts scans must fast-path on Windows."""
        res = _bash(
            """
            source ./Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
            OS_TYPE="windows"
            UNAME_S="MINGW64_NT-10.0-19045"
            if _mpris_player_info AUDACIOUS audacious; then echo "MPRIS=1"; else echo "MPRIS=0"; fi
            if is_remote_or_cloud_path "B:/MIX_ARCHIVE"; then echo "REMOTE=1"; else echo "REMOTE=0"; fi
            if is_remote_or_cloud_path "C:/Users/Test/GoogleDrive/Mixes"; then echo "CLOUD=1"; else echo "CLOUD=0"; fi
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("MPRIS=0", res.stdout)
        self.assertIn("REMOTE=0", res.stdout)
        self.assertIn("CLOUD=1", res.stdout)

    def test_exit_mix_manager_stops_audio_daemon_once(self):
        """exit_mix_manager must not call both _stop_mp_audio_daemon and kill_all_mp_audio_players."""
        source = MANAGER.read_text(encoding="utf-8", errors="replace")
        fn = source.split("exit_mix_manager() {", 1)[1].split("\n}\n", 1)[0]
        self.assertIn("_stop_mp_audio_daemon", fn)
        self.assertNotIn("_stop_mp_audio_daemon; kill_all_mp_audio_players", fn)

    def test_perf_cache_theme_check_in_pure_bash(self):
        """get_system_perf_stats reads cached line 1 and rejects mismatched line 2 theme."""
        with tempfile.TemporaryDirectory() as tmp:
            res = _bash(
                f"""
                export HOME="{tmp}"
                mkdir -p "$HOME/.config/mix-manager"
                printf '%s\\n%s\\n' "  CPU Load: Active  |  Disk: 100G free (10% used)" "sensorium" > "$HOME/.config/mix-manager/perf_display.cache"
                printf '%s\\n' "${{EPOCHSECONDS:-$(date +%s)}}" > "$HOME/.config/mix-manager/perf_display.stamp"
                printf '%s\\n' "sensorium" > "$HOME/.config/mix-manager/theme"
                source ./Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
                _MENU_CURSOR_LOCK=1
                out="$(get_system_perf_stats)"
                printf 'HIT=%s\\n' "$out"
                """
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("HIT=  CPU Load: Active", res.stdout)


if __name__ == "__main__":
    unittest.main()
