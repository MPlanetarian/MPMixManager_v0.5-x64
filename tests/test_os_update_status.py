#!/usr/bin/env python3
"""Windows OS Updates says Checking only while a Windows Update search is running."""

import os
import re
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
MANAGER = ROOT / "scripts" / "Mix_Archive_Manager.sh"


def _visible(text: str) -> str:
    return ANSI.sub("", text)


def _home() -> tuple[dict, Path]:
    home = Path(tempfile.mkdtemp(prefix="mp-os-upd-"))
    env = os.environ.copy()
    env["HOME"] = str(home)
    env["XDG_CONFIG_HOME"] = str(home / ".config")
    env["MP_OS_UPDATE_CHECK"] = "1"
    env.pop("WT_SESSION", None)
    return env, home


def _bash(script: str, env: dict) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", script],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    return proc


class WindowsUpdateStatusTest(unittest.TestCase):
    def test_loaded_status_is_not_wiped_at_startup(self):
        env, home = _home()
        cfg = home / ".config" / "mix-manager"
        cfg.mkdir(parents=True)
        (cfg / "header_cache.env").write_text(
            "_CACHED_OS_UPDATE_STATUS=KEEPME\n_CACHED_THEME=''\n",
            encoding="utf-8",
        )
        proc = _bash(
            textwrap.dedent(
                r"""
                source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
                printf '%s\n' "${_CACHED_OS_UPDATE_STATUS}"
                """
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        self.assertEqual(proc.stdout.decode().strip(), "KEEPME")

    def test_a_saved_count_is_not_called_checking(self):
        env, home = _home()
        cfg = home / ".config" / "mix-manager"
        cfg.mkdir(parents=True)
        (cfg / "windows_update_status").write_text("pending:3\n", encoding="utf-8")
        proc = _bash(self._body("printf '%s\\n' \"$(get_os_update_status)\""), env)
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = _visible(proc.stdout.decode())
        self.assertIn("3 pending", visible)
        self.assertNotIn("Checking", visible)
        self.assertFalse((cfg / "windows_update_search.pid").exists())

    def test_checking_means_a_search_is_running(self):
        env, home = _home()
        proc = _bash(
            self._body(
                textwrap.dedent(
                    r"""
                    _mp_windows_reboot_pending() { return 1; }
                    _mp_run_windows_update_search() { echo started > "$HOME/search-started"; sleep 30; printf '%s\n' 'pending:1'; }
                    printf '%s\n' "$(get_os_update_status)"
                    if [ -f "$HOME/search-started" ]; then printf 'started\n'; fi
                    pid="$(tr -d ' \r\n' < "$HOME/.config/mix-manager/windows_update_search.pid" 2>/dev/null || true)"
                    [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
                    """
                )
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = _visible(proc.stdout.decode())
        self.assertIn("Checking", visible)
        self.assertIn("started", visible)
        self.assertNotIn("pending", visible.lower())

    def test_a_finished_search_replaces_checking(self):
        env, home = _home()
        proc = _bash(
            self._body(
                textwrap.dedent(
                    r"""
                    _mp_windows_reboot_pending() { return 1; }
                    _mp_run_windows_update_search() { printf '%s\n' 'pending:4'; }
                    get_os_update_status >/dev/null
                    for _ in 1 2 3 4 5 6 7 8 9 10; do
                        [ -f "$HOME/.config/mix-manager/windows_update_status" ] && break
                        sleep 0.1
                    done
                    _CACHED_OS_UPDATE_STATUS="${DIM}Checking${NC}"
                    printf '%s\n' "$(get_os_update_status)"
                    """
                )
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = _visible(proc.stdout.decode())
        self.assertIn("4 pending", visible)
        self.assertNotIn("Checking", visible)

    def test_reboot_pending_does_not_pretend_to_check(self):
        env, home = _home()
        proc = _bash(
            self._body(
                textwrap.dedent(
                    r"""
                    _mp_windows_reboot_pending() { return 0; }
                    _mp_run_windows_update_search() { echo scanned > "$HOME/scanned"; printf '%s\n' current; }
                    printf '%s\n' "$(get_os_update_status)"
                    if [ -f "$HOME/scanned" ]; then printf 'scanned\n'; fi
                    """
                )
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = _visible(proc.stdout.decode())
        self.assertIn("Restart pending", visible)
        self.assertNotIn("Checking", visible)
        self.assertNotIn("scanned", visible)

    def test_search_script_asks_windows_update(self):
        text = (ROOT / "scripts" / "windows_update_status.ps1").read_text(encoding="utf-8")
        self.assertIn("Microsoft.Update.Session", text)
        self.assertIn(".Search(", text)
        self.assertIn("pending:", text)

    def _body(self, tail: str) -> str:
        return textwrap.dedent(
            f"""
            source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
            OS_TYPE=windows
            YELLOW=""
            GREEN=""
            DIM=""
            NC=""
            _mp_windows_reboot_pending() {{ return 1; }}
            {tail}
            """
        )


if __name__ == "__main__":
    unittest.main()
