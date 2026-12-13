"""Linux TTY Desktop Switcher and MP Mix Manager TTY Audio Mode."""

import os
import subprocess
import textwrap
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def _bash_path(path):
    """Git Bash path for a Windows or POSIX path."""
    text = str(Path(path)).replace("\\", "/")
    if len(text) >= 2 and text[1] == ":":
        return "/" + text[0].lower() + text[2:]
    return text


def _manager_text():
    return (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")


def _tty_block():
    text = _manager_text()
    start = text.index("# MP_TTY_AUDIO_MODE_BEGIN")
    end = text.index("# MP_TTY_AUDIO_MODE_END")
    return text[start:end]


class TestMenuWiring(unittest.TestCase):
    def test_option_37_is_linux_only_and_exit_is_38(self):
        text = _manager_text()
        self.assertIn(
            'if [ "${OS_TYPE:-}" = "linux" ]; then main_opts+=("37|TTY Desktop Switcher|(Text console • TTY audio mode)"); fi; main_opts+=("38|Exit|(or q)")',
            text,
        )
        self.assertNotIn('"37|Exit Manager|(or q / exit)"', text)
        self.assertIn(
            '37|tty|tty-mode|tty-audio|desktop-cli|"Linux TTY Desktop Switcher (MP Mix Manager TTY Audio Mode)"*) manage_linux_tty_desktop_switch',
            text,
        )
        self.assertIn("38|77|[qQ]|[eE][xX][iI][tT]) exit_mix_manager", text)
        self.assertNotIn("37|77|", text)
        self.assertIn("between 0 and 38", text)
        self.assertIn("mp_tty_audio_mode_load", text)
        self.assertIn("MP Mix Manager TTY Audio Mode", text)
        self.assertIn('player="mp_audio_player"', text)
        help_text = (ROOT / "scripts" / "show_help.sh").read_text(encoding="utf-8")
        self.assertIn("TTY Desktop Switcher", help_text)
        self.assertIn("Linux only. This row is hidden", help_text)
        self.assertLess(
            help_text.index("TTY Desktop Switcher"),
            help_text.index("Exit the application"),
        )

    def test_linux_menu_hides_the_row_on_other_systems(self):
        text = _manager_text()
        start = text.index('if [ "${OS_TYPE:-}" = "linux" ]; then main_opts+=("37|')
        end = text.index('if [ -n "$CLI_INITIAL_ACTION" ]', start)
        snippet = text[start:end]
        script = textwrap.dedent(
            f"""
            build() {{
                OS_TYPE="$1"
                main_opts=()
                {snippet}
                printf '%s\\n' "${{main_opts[@]}}"
            }}
            echo '---linux---'
            build linux
            echo '---darwin---'
            build darwin
            echo '---windows---'
            build windows
            """
        )
        result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        linux, other = result.stdout.split("---darwin---", 1)
        self.assertIn("37|TTY Desktop Switcher|", linux)
        self.assertIn("38|Exit|", linux)
        self.assertNotIn("37|TTY Desktop Switcher", other)
        self.assertEqual(other.count("38|Exit|"), 2)

    def test_switch_script_parses(self):
        script = ROOT / "scripts" / "MP_Desktop_CLI_Switch.sh"
        self.assertTrue(script.is_file())
        result = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)


class TestTtyAudioMode(unittest.TestCase):
    def _run(self, body, home):
        script = _tty_block() + "\n" + textwrap.dedent(body)
        env = os.environ.copy()
        env["HOME"] = _bash_path(home)
        for key in (
            "MP_MIX_MANAGER_TTY_MODE",
            "MP_TTY_SESSION_ONLY",
            "SSH_CONNECTION",
            "SSH_CLIENT",
            "SSH_TTY",
        ):
            env.pop(key, None)
        # Git Bash on Windows truncates a bash -c argument around 8 KB, which
        # cuts this block off inside a case statement. A file keeps the whole script.
        path = Path(home) / "tty_case.sh"
        path.write_text(script, encoding="utf-8", newline="\n")
        return subprocess.run(
            ["bash", str(path)],
            capture_output=True,
            text=True,
            env=env,
        )

    def test_flag_enables_and_disables_the_mode(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { :; }
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            mp_tty_audio_mode_enable
            mp_tty_audio_mode_active && echo ACTIVE || echo INACTIVE
            printf 'env:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            mp_tty_skip_desktop "MP Gui" >/dev/null && echo SKIP || echo ALLOW
            mp_tty_audio_mode_disable
            mp_tty_audio_mode_active && echo STILL || echo CLEARED
            printf 'env:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("ACTIVE", result.stdout)
            self.assertIn("env:1", result.stdout)
            self.assertIn("SKIP", result.stdout)
            self.assertIn("CLEARED", result.stdout)
            self.assertIn("env:0", result.stdout)
            self.assertTrue((Path(home) / ".config" / "mix-manager" / "tty_audio_mode").exists() is False)

    def test_switch_target_follows_the_session(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { :; }
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            systemctl() { printf '%s\\n' "${FAKE_DEFAULT:-graphical.target}"; }
            unset DISPLAY WAYLAND_DISPLAY
            FAKE_DEFAULT=graphical.target
            _mp_tty_switch_target
            DISPLAY=:0
            _mp_tty_switch_target
            unset DISPLAY WAYLAND_DISPLAY
            FAKE_DEFAULT=multi-user.target
            _mp_tty_switch_target
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.split(), ["here", "tty", "desktop"])

    def test_desktop_confirmation_enables_the_mode_and_runs_the_switch(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            switch = Path(home) / "scripts"
            switch.mkdir()
            fake = switch / "MP_Desktop_CLI_Switch.sh"
            fake.write_text("#!/usr/bin/env bash\nprintf '%s\\n' SWITCHED\nexit 0\n", encoding="utf-8")
            fake.chmod(0o755)
            body = f"""
            press_enter() {{ echo PRESSED; }}
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            systemctl() {{ printf '%s\\n' graphical.target; }}
            OS_TYPE=linux
            SCRIPT_DIR={_bash_path(home)}
            DISPLAY=:0
            manage_linux_tty_desktop_switch <<< 'n'
            echo AFTER_NO
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo NOFLAG
            manage_linux_tty_desktop_switch <<< 'y'
            echo AFTER_YES
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo NOFLAG
            printf 'env:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            no, rest = result.stdout.split("AFTER_NO", 1)
            yes, _after = rest.split("AFTER_YES", 1)
            self.assertNotIn("SWITCHED", no)
            self.assertIn("NOFLAG", yes)
            self.assertIn("SWITCHED", yes)
            self.assertIn("FLAG", _after)
            self.assertIn("env:1", _after)
            self.assertIn("MP Mix Manager TTY Audio Mode is on.", yes)

    def test_tty_confirmation_returns_to_the_desktop_and_clears_the_mode(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            switch = Path(home) / "scripts"
            switch.mkdir()
            fake = switch / "MP_Desktop_CLI_Switch.sh"
            fake.write_text("#!/usr/bin/env bash\nprintf '%s\\n' SWITCHED\nexit 0\n", encoding="utf-8")
            fake.chmod(0o755)
            body = f"""
            press_enter() {{ :; }}
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            systemctl() {{ printf '%s\\n' multi-user.target; }}
            OS_TYPE=linux
            SCRIPT_DIR={_bash_path(home)}
            unset DISPLAY WAYLAND_DISPLAY
            mp_tty_audio_mode_enable
            manage_linux_tty_desktop_switch <<< 'y'
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo CLEARED
            printf 'env:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("SWITCHED", result.stdout)
            self.assertIn("CLEARED", result.stdout)
            self.assertIn("env:0", result.stdout)

    def test_other_systems_do_not_enable_the_mode(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { echo PRESSED; }
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            OS_TYPE=macos
            SCRIPT_DIR=/none
            DISPLAY=:0
            manage_linux_tty_desktop_switch
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo NOFLAG
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("available on Linux only", result.stdout)
            self.assertIn("NOFLAG", result.stdout)
            self.assertIn("PRESSED", result.stdout)

    def test_a_text_console_enables_the_mode_without_the_switch_script(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            switch = Path(home) / "scripts"
            switch.mkdir()
            fake = switch / "MP_Desktop_CLI_Switch.sh"
            fake.write_text("#!/usr/bin/env bash\nprintf '%s\\n' SWITCHED\nexit 9\n", encoding="utf-8")
            fake.chmod(0o755)
            body = f"""
            press_enter() {{ :; }}
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            systemctl() {{ printf '%s\\n' graphical.target; }}
            OS_TYPE=linux
            SCRIPT_DIR={_bash_path(home)}
            unset DISPLAY WAYLAND_DISPLAY
            manage_linux_tty_desktop_switch <<< 'y'
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo NOFLAG
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn("SWITCHED", result.stdout)
            self.assertIn("FLAG", result.stdout)
            self.assertIn("MP Mix Manager TTY Audio Mode is on.", result.stdout)

    def test_ssh_session_enables_the_mode_without_touching_the_console(self):
        """An SSH login is a session, not the machine's seat. Do not log out Plasma."""
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            switch = Path(home) / "scripts"
            switch.mkdir()
            fake = switch / "MP_Desktop_CLI_Switch.sh"
            fake.write_text("#!/usr/bin/env bash\nprintf '%s\\n' SWITCHED\nexit 0\n", encoding="utf-8")
            fake.chmod(0o755)
            body = f"""
            press_enter() {{ :; }}
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            systemctl() {{ printf '%s\\n' graphical.target; }}
            OS_TYPE=linux
            SCRIPT_DIR={_bash_path(home)}
            unset DISPLAY WAYLAND_DISPLAY
            export SSH_CONNECTION="198.51.100.50 51234 192.0.2.13 22"
            export SSH_TTY=/dev/pts/1
            printf 'target:%s\\n' "$(_mp_tty_switch_target)"
            manage_linux_tty_desktop_switch <<< 'y'
            test -f "$HOME/.config/mix-manager/tty_audio_mode" && echo FLAG || echo NOFLAG
            printf 'env:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("target:session", result.stdout)
            self.assertNotIn("SWITCHED", result.stdout)
            self.assertIn("NOFLAG", result.stdout)
            self.assertIn("env:1", result.stdout)
            self.assertIn("on for this session", result.stdout)

    def test_session_only_override_keeps_the_console_untouched(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { :; }
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            unset DISPLAY WAYLAND_DISPLAY SSH_CONNECTION SSH_CLIENT SSH_TTY
            MP_TTY_SESSION_ONLY=1
            printf 'target:%s\\n' "$(_mp_tty_switch_target)"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("target:session", result.stdout)

    def test_a_seated_desktop_still_targets_the_tty(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { :; }
            unset SSH_CONNECTION SSH_CLIENT SSH_TTY MP_TTY_SESSION_ONLY
            WAYLAND_DISPLAY=wayland-0
            printf 'target:%s\\n' "$(_mp_tty_switch_target)"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("target:tty", result.stdout)

    def test_session_unbuffers_python_and_restores_the_console(self):
        import tempfile

        with tempfile.TemporaryDirectory() as home:
            body = """
            press_enter() { :; }
            BOLD= CYAN= NC= YELLOW= GREEN= RED= DIM=
            mp_tty_audio_mode_enable
            printf 'py:%s\\n' "$PYTHONUNBUFFERED"
            printf 'mode:%s\\n' "$MP_MIX_MANAGER_TTY_MODE"
            """
            result = self._run(body, home)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("py:1", result.stdout)
            self.assertIn("mode:1", result.stdout)
        block = _tty_block()
        self.assertIn("stty sane", block)
        self.assertIn("mp_tty_crash_restore", block)
        self.assertIn("trap 'mp_tty_crash_restore' SEGV", block)
        self.assertIn("\\033[?25h", block)
        manager = _manager_text()
        self.assertIn("mp_tty_restore_terminal", manager)
        self.assertIn("PYTHONUNBUFFERED=1", manager)


class TestTtyKioskUnit(unittest.TestCase):
    def test_scripts_parse(self):
        for name in ("mp_tty_kiosk.sh", "MP_Desktop_CLI_Switch.sh"):
            script = ROOT / "scripts" / name
            result = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
        manager = subprocess.run(
            ["bash", "-n", str(ROOT / "scripts" / "Mix_Archive_Manager.sh")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(manager.returncode, 0, manager.stderr)

    def test_switch_installs_and_removes_the_service(self):
        text = (ROOT / "scripts" / "MP_Desktop_CLI_Switch.sh").read_text(encoding="utf-8")
        self.assertIn('bash "$kiosk" --install', text)
        self.assertIn('bash "$kiosk" --remove', text)
        self.assertIn("systemctl mask getty@tty1.service", text)
        self.assertIn("systemctl unmask getty@tty1.service", text)
        self.assertIn("getty@tty2.service", text)
        self.assertIn("FONTFACE=\"Terminus\"", text)
        self.assertIn("/etc/default/console-setup", text)

    def test_unit_binds_tty1_and_restarts(self):
        template = (ROOT / "scripts" / "systemd" / "mp-mix-manager-tty.service.in").read_text(encoding="utf-8")
        for key in (
            "TTYPath=/dev/tty1",
            "TTYReset=yes",
            "TTYVHangup=yes",
            "StandardInput=tty",
            "StandardOutput=tty",
            "StandardError=journal",
            "Restart=always",
            "RestartSec=2",
            "Nice=-10",
            "IOSchedulingClass=realtime",
            "IOSchedulingPriority=0",
            "PYTHONUNBUFFERED=1",
            "After=systemd-user-sessions.service",
        ):
            self.assertIn(key, template)
        result = subprocess.run(
            [
                "bash",
                str(ROOT / "scripts" / "mp_tty_kiosk.sh"),
                "--print-unit",
                "--user",
                "mixuser",
                "--uid",
                "1000",
                "--group",
                "mixuser",
                "--home",
                "/var/home/mixuser",
                "--manager",
                str(ROOT / "scripts" / "Mix_Archive_Manager.sh"),
            ],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("User=mixuser", result.stdout)
        self.assertIn("XDG_RUNTIME_DIR=/run/user/1000", result.stdout)
        self.assertIn(f"ExecStart=/usr/bin/bash {ROOT / 'scripts' / 'Mix_Archive_Manager.sh'}", result.stdout)
        self.assertNotIn("@USER@", result.stdout)
        self.assertIn("set -euo pipefail", (ROOT / "scripts" / "mp_tty_kiosk.sh").read_text(encoding="utf-8"))
        self.assertIn("IFS=$'\\n\\t'", (ROOT / "scripts" / "mp_tty_kiosk.sh").read_text(encoding="utf-8"))
