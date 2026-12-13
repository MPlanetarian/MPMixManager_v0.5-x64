#!/usr/bin/env python3
"""Regression tests for Windows menu resize detection and startup performance."""

import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
MANAGER = ROOT / "scripts" / "Mix_Archive_Manager.sh"


def _bash(body: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", body],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=60,
    )


class WindowsMenuPerformanceAndResizeTest(unittest.TestCase):
    def test_windows_key_read_uses_a_short_timeout(self):
        """Arrow input must not wait on the old 250-400 ms console timeout."""
        source = MANAGER.read_text(encoding="utf-8", errors="replace")
        fn = source.split("read_nav_key() {", 1)[1].split("\n}\n", 1)[0]
        self.assertIn('local _win_to="0.05"', fn)
        self.assertNotIn('local _win_to="0.4"', fn)
        # A row on the last console line must still use the two-row paint.
        # Rejecting it forced a full frame rebuild on every arrow.
        self.assertIn('[ "$_menu_status_row" -le "$_TERM_LINES" ]', source)
        self.assertIn('success with an empty byte', fn)
        self.assertIn('_menu_jump_section', source)
        self.assertIn(
            'if [ "${_NAV_WIN_CON:-0}" -ne 1 ]; then _defer_buffered_vertical_arrows; fi',
            source,
        )

    def test_tab_jumps_to_the_next_section(self):
        """Tab and Shift+Tab move by section, which is how a long menu stays quick."""
        res = _bash(
            r"""
            source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
            _opts_ref=(
                "SECTION|ONE|"
                "1|Alpha|"
                "2|Beta|"
                "SECTION|TWO|"
                "3|Gamma|"
            )
            total_opts=5
            cur_idx=1
            typed_buffer=""
            _menu_jump_section 1
            echo "FWD=$cur_idx"
            _menu_jump_section -1
            echo "BACK=$cur_idx"
            """
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("FWD=4", res.stdout)
        self.assertIn("BACK=1", res.stdout)

    def test_read_nav_key_on_windows_uses_timed_read_for_resize(self):
        """Windows read_nav_key must not block forever, or resize never fires."""
        source = MANAGER.read_text(encoding="utf-8", errors="replace")
        fn = source.split("read_nav_key() {", 1)[1].split("\n}\n", 1)[0]
        self.assertIn("-t ", fn.split("if [[ \"${_NAV_WIN_CON:-0}\" -eq 1 ]]; then", 1)[1].split("else", 1)[0])

        res = _bash(
            """
            source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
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

    def test_maximize_publishes_the_grid_before_the_buffer_call(self):
        """A double-click maximize must not wait on SetConsoleScreenBufferSize.

        Windows Terminal resizes its own buffer. Calling that API while the
        host is maximizing can stall the size helper for several seconds, and
        the menu reflows only after the helper rewrites console_size. The file
        has to be published first, and the call skipped under Windows Terminal.
        """
        source = MANAGER.read_text(encoding="utf-8", errors="replace")
        hider = source.split("cat <<'PY' > \"$hider_py\"", 1)[1].split("\nPY\n", 1)[0]
        write_at = hider.index("os.replace(tmp, size_path)")
        set_at = hider.index("SetConsoleScreenBufferSize(h,")
        self.assertLess(write_at, set_at)
        self.assertIn('if not os.environ.get("WT_SESSION"):', hider)
        self.assertIn("time.sleep(0.05)", hider)
        self.assertNotIn("time.sleep(0.15)", hider)

    def test_winch_uses_stty_while_the_helper_file_is_still_old(self):
        """SIGWINCH plus a new ioctl size reflows before console_size changes."""
        with tempfile.TemporaryDirectory() as tmp:
            res = _bash(
                f"""
                export HOME="{tmp}"
                mkdir -p "$HOME/.config/mix-manager"
                printf '40 120\\n' > "$HOME/.config/mix-manager/console_size"
                source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
                _WIN_CURSOR_HIDER_PID=""
                OS_TYPE="windows"
                UNAME_S="MINGW64_NT-10.0"
                _TERM_LINES=40
                _TERM_COLS=120
                _TERM_RESIZED=1
                STTY_SIZE="60 200"
                stty() {{
                    if [ "${{1:-}}" = "size" ]; then
                        printf '%s\\n' "$STTY_SIZE"
                    fi
                    return 0
                }}
                if _resize_pending; then echo PENDING=1; else echo PENDING=0; fi
                update_terminal_geometry 0
                echo "STTY=${{_TERM_LINES}}x${{_TERM_COLS}} FLAG=${{_TERM_RESIZED}}"
                # The helper file is the grid once it actually moves, even
                # when the ioctl is still the previous size.
                printf '70 220\\n' > "$HOME/.config/mix-manager/console_size"
                _TERM_RESIZED=0
                STTY_SIZE="60 200"
                update_terminal_geometry 0
                echo "FILE=${{_TERM_LINES}}x${{_TERM_COLS}} FLAG=${{_TERM_RESIZED}}"
                # A WINCH whose ioctl still matches must stay pending so a
                # later poll can see the file. Forcing the settle clears it.
                _TERM_RESIZED=1
                STTY_SIZE="70 220"
                rc=0
                update_terminal_geometry 0 || rc=$?
                echo "HOLD=$rc FLAG=${{_TERM_RESIZED}} GEO=${{_TERM_LINES}}x${{_TERM_COLS}}"
                update_terminal_geometry 1
                echo "FORCE=${{_TERM_RESIZED}}"
                """
            )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("PENDING=1", res.stdout)
        self.assertIn("STTY=60x200 FLAG=0", res.stdout)
        self.assertIn("FILE=70x220 FLAG=0", res.stdout)
        self.assertIn("HOLD=1 FLAG=1 GEO=70x220", res.stdout)
        self.assertIn("FORCE=0", res.stdout)

    def test_winch_then_tick_without_a_helper_file(self):
        """The Linux resize contract: WINCH, RESIZE, settle, then TICK."""
        with tempfile.TemporaryDirectory() as tmp:
            res = _bash(
                f"""
                export HOME="{tmp}"
                mkdir -p "$HOME/.config/mix-manager"
                source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
                _WIN_CURSOR_HIDER_PID=""
                exec 0< <(sleep 30)
                update_terminal_geometry 1
                k=""
                read_nav_key k
                [ "$k" = "TICK" ] || {{ echo "IDLE=$k"; exit 3; }}
                _on_winch
                [ "$_TERM_RESIZED" -eq 1 ] || exit 4
                k=""
                read_nav_key k
                [ "$k" = "RESIZE" ] || {{ echo "WINCH=$k"; exit 5; }}
                update_terminal_geometry 1
                _TERM_RESIZED=0
                k=""
                read_nav_key k
                [ "$k" = "TICK" ] || {{ echo "AFTER=$k"; exit 7; }}
                echo SUCCESS
                """
            )
        self.assertEqual(res.returncode, 0, res.stderr + res.stdout)
        self.assertIn("SUCCESS", res.stdout)

    def test_mpris_and_proc_mounts_fast_path_on_windows(self):
        """Linux-only MPRIS and /proc/mounts scans must fast-path on Windows."""
        res = _bash(
            """
            source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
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
                source ./scripts/Mix_Archive_Manager.sh </dev/null >/dev/null 2>&1
                _MENU_CURSOR_LOCK=1
                out="$(get_system_perf_stats)"
                printf 'HIT=%s\\n' "$out"
                """
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("HIT=  CPU Load: Active", res.stdout)


if __name__ == "__main__":
    unittest.main()
