"""The installer asks before it enables Traktor tracklist search.

The question has to come first. Saying no turns the feature off and must not
write a History folder. Saying yes scans every Traktor version, including
OneDrive Documents on Windows 10 and 11, and saves that folder.
"""

from __future__ import annotations

import os
import pty
import select
import stat
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HELPER = ROOT / "scripts" / "configure_traktor_tracklist.sh"
INSTALLER = ROOT / "scripts" / "install.sh"
INSTALLER_LINK = ROOT / "scripts" / "install.sh"
PROMPT = "Enable Traktor Tracklist Search and Create Features? [Y/n]"


def _history(home: Path, product: str = "Traktor 4", count: int = 1) -> Path:
    history = home / "Documents" / "Native Instruments" / product / "History"
    history.mkdir(parents=True)
    for index in range(count):
        (history / "history_{:02d}.nml".format(index)).write_text("<NML/>", encoding="utf-8")
    return history


def _run(args, stdin="", env=None, timeout=20):
    return subprocess.run(
        ["bash", str(HELPER), *args],
        input=stdin,
        capture_output=True,
        text=True,
        env=env,
        timeout=timeout,
    )


def _run_tty(args, stdin, env=None, timeout=20):
    """Run the helper with a terminal so the question is actually asked."""
    master, slave = pty.openpty()
    proc = subprocess.Popen(
        ["bash", str(HELPER), *args],
        stdin=slave,
        stdout=slave,
        stderr=slave,
        env=env,
        close_fds=True,
    )
    os.close(slave)
    time.sleep(0.3)
    if stdin:
        os.write(master, stdin.encode())
    chunks = []
    deadline = time.time() + timeout
    while time.time() < deadline:
        ready, _, _ = select.select([master], [], [], 0.2)
        if ready:
            try:
                data = os.read(master, 4096)
            except OSError:
                break
            if not data:
                break
            chunks.append(data)
        if proc.poll() is not None:
            break
    else:
        proc.kill()
    try:
        while True:
            ready, _, _ = select.select([master], [], [], 0.05)
            if not ready:
                break
            data = os.read(master, 4096)
            if not data:
                break
            chunks.append(data)
    except OSError:
        pass
    os.close(master)
    rc = proc.wait(timeout=5)
    return rc, b"".join(chunks).decode("utf-8", "replace")


def _env(home: Path):
    env = os.environ.copy()
    env["HOME"] = str(home)
    env.pop("MP_CONFIG", None)
    return env


def _sourced(path: Path):
    result = subprocess.run(
        [
            "bash",
            "-c",
            'set -a; source "$1"; printf "%s\\n" "${TRAKTOR_TRACKLIST_ENABLED-}"; printf "%s\\n" "${DJ_HISTORY_DIR-}"',
            "_",
            str(path),
        ],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    lines = result.stdout.splitlines()
    enabled = lines[0] if lines else ""
    directory = lines[1] if len(lines) > 1 else ""
    return enabled, directory


class TestInstallerContract(unittest.TestCase):
    def test_installer_and_helper_parse(self):
        for path in (
            INSTALLER,
            HELPER,
            ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
            ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
            ROOT / "scripts" / "Check_Find_Tracklists.sh",
        ):
            result = subprocess.run(["bash", "-n", str(path)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, "{}: {}".format(path.name, result.stderr))

    def test_installer_sh_is_the_file_the_user_runs(self):
        self.assertEqual(INSTALLER_LINK.resolve(), INSTALLER.resolve())

    def test_the_question_is_asked_before_a_folder_is_written(self):
        installer = INSTALLER.read_text(encoding="utf-8")
        helper = HELPER.read_text(encoding="utf-8")
        self.assertIn("MP_TRAKTOR_TRACKLIST=ask|always|never", installer)
        self.assertIn("configure_traktor_tracklist.sh", installer)
        self.assertLess(
            installer.index("configure_traktor_tracklist.sh"),
            installer.index("dynamic_rainbow_liquid_glass"),
        )
        self.assertIn(PROMPT, helper)
        # After the question, a no-answer exits before any folder is saved.
        after_prompt = helper[helper.index(PROMPT):]
        self.assertLess(
            after_prompt.index("No History folder was saved"),
            after_prompt.index('enable_with_dir "$dir"'),
        )
        # install.sh itself never writes the folder. The helper does, after the answer.
        self.assertNotIn("DJ_HISTORY_DIR=", installer)

    def test_conversion_honours_the_switch_and_can_discover_a_folder(self):
        for path in (
            ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
            ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
        ):
            text = path.read_text(encoding="utf-8")
            self.assertIn("_traktor_tracklists_on", text, path.name)
            self.assertIn("--best", text, path.name)
            self.assertIn("Traktor tracklist features are off", text, path.name)


class TestPromptAnswers(unittest.TestCase):
    def test_no_on_a_terminal_does_not_save_the_folder_it_found(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            found = _history(home)
            config = Path(tmp) / "config.env"
            config.write_text('DJ_HISTORY_DIR="/keep/this"\n', encoding="utf-8")
            rc, output = _run_tty(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                "n\n",
                env=_env(home),
            )
            self.assertEqual(rc, 0, output)
            self.assertIn(PROMPT, output)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "false")
            self.assertEqual(directory, "/keep/this")
            self.assertNotIn(str(found), config.read_text(encoding="utf-8"))

    def test_yes_on_a_terminal_saves_the_discovered_folder(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            found = _history(home, "Traktor Pro 3", 2)
            config = Path(tmp) / "config.env"
            rc, output = _run_tty(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                "y\n",
                env=_env(home),
            )
            self.assertEqual(rc, 0, output)
            self.assertIn(PROMPT, output)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(Path(directory).resolve(), found.resolve())
            self.assertEqual(config.read_text(encoding="utf-8").count("DJ_HISTORY_DIR="), 1)
            self.assertEqual(stat.S_IMODE(config.stat().st_mode), 0o600)

    def test_enter_on_a_terminal_means_yes(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            found = _history(home)
            config = Path(tmp) / "config.env"
            rc, output = _run_tty(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                "\n",
                env=_env(home),
            )
            self.assertEqual(rc, 0, output)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(Path(directory).resolve(), found.resolve())

    def test_a_typed_folder_is_saved_when_none_is_discovered(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "empty-home"
            home.mkdir()
            typed = Path(tmp) / "My History"
            typed.mkdir()
            (typed / "history_01.nml").write_text("<NML/>", encoding="utf-8")
            config = Path(tmp) / "config.env"
            rc, output = _run_tty(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                'y\n"{}"\n'.format(typed),
                env=_env(home),
            )
            self.assertEqual(rc, 0, output)
            self.assertIn(PROMPT, output)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(directory, str(typed))

    def test_skipping_the_typed_folder_leaves_the_feature_on_without_a_dir(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "empty-home"
            home.mkdir()
            config = Path(tmp) / "config.env"
            rc, _output = _run_tty(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                "y\n\n",
                env=_env(home),
            )
            self.assertEqual(rc, 0)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(directory, "")
            self.assertNotIn("DJ_HISTORY_DIR=", config.read_text(encoding="utf-8"))

    def test_never_turns_the_feature_off_and_keeps_an_existing_folder(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            _history(home)
            config = Path(tmp) / "config.env"
            config.write_text('DJ_HISTORY_DIR="/keep/this"\n', encoding="utf-8")
            result = _run(
                ["--choice", "never", "--home", str(home), "--config", str(config)],
                env=_env(home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn(PROMPT, result.stdout)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "false")
            self.assertEqual(directory, "/keep/this")
            self.assertEqual(config.read_text(encoding="utf-8").count("DJ_HISTORY_DIR="), 1)

    def test_always_writes_the_folder_and_a_second_run_replaces_the_key(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            found = _history(home, "Traktor 2", 3)
            config = Path(tmp) / "config.env"
            other = Path(tmp) / "user.env"
            args = [
                "--choice", "always", "--home", str(home),
                "--config", str(config), "--config", str(other),
            ]
            first = _run(args, env=_env(home))
            second = _run(args, env=_env(home))
            self.assertEqual(first.returncode, 0, first.stderr)
            self.assertEqual(second.returncode, 0, second.stderr)
            for path in (config, other):
                enabled, directory = _sourced(path)
                self.assertEqual(enabled, "true", path.name)
                self.assertEqual(Path(directory).resolve(), found.resolve(), path.name)
                text = path.read_text(encoding="utf-8")
                self.assertEqual(text.count("TRAKTOR_TRACKLIST_ENABLED="), 1, path.name)
                self.assertEqual(text.count("DJ_HISTORY_DIR="), 1, path.name)
                self.assertNotIn("\\", directory)

    def test_always_with_no_folder_does_not_invent_one(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            home.mkdir()
            config = Path(tmp) / "config.env"
            config.write_text('KEEP="yes"\n', encoding="utf-8")
            result = _run(
                ["--choice", "always", "--home", str(home), "--config", str(config)],
                env=_env(home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(directory, "")
            self.assertNotIn("DJ_HISTORY_DIR=", config.read_text(encoding="utf-8"))
            self.assertIn('KEEP="yes"', config.read_text(encoding="utf-8"))

    def test_a_scripted_ask_leaves_an_existing_setting_when_nothing_is_found(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            home.mkdir()
            config = Path(tmp) / "config.env"
            original = 'TRAKTOR_TRACKLIST_ENABLED="false"\nDJ_HISTORY_DIR="/keep/this"\n'
            config.write_text(original, encoding="utf-8")
            result = _run(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                env=_env(home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("left unchanged", result.stdout)
            self.assertEqual(config.read_text(encoding="utf-8"), original)

    def test_a_scripted_ask_saves_a_onedrive_folder_when_one_is_found(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            found = _history(home / "OneDrive - Personal", "Traktor 4", 2)
            config = Path(tmp) / "config.env"
            result = _run(
                ["--choice", "ask", "--home", str(home), "--config", str(config)],
                env=_env(home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            enabled, directory = _sourced(config)
            self.assertEqual(enabled, "true")
            self.assertEqual(Path(directory).resolve(), found.resolve())

    def test_windows_paths_are_stored_with_forward_slashes(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            bindir = Path(tmp) / "bin"
            bindir.mkdir()
            uname = bindir / "uname"
            uname.write_text(
                "#!/bin/sh\n"
                '[ "$1" = "-s" ] && echo MINGW64 && exit 0\n'
                'exec /usr/bin/uname "$@"\n',
                encoding="utf-8",
            )
            uname.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = str(bindir) + os.pathsep + env.get("PATH", "")
            backslash = _run(
                ["--normalize-dir", r"C:\Users\dj\Documents\Native Instruments\Traktor 4\History"],
                env=env,
            )
            drive = _run(
                ["--normalize-dir", "/c/Users/dj/Documents/Native Instruments/Traktor 4/History"],
                env=env,
            )
            self.assertEqual(backslash.returncode, 0, backslash.stderr)
            self.assertEqual(
                backslash.stdout.strip(),
                "C:/Users/dj/Documents/Native Instruments/Traktor 4/History",
            )
            self.assertEqual(
                drive.stdout.strip(),
                "C:/Users/dj/Documents/Native Instruments/Traktor 4/History",
            )
        mac = _run(["--normalize-dir", "/Users/dj/Documents/Native Instruments/Traktor 4/History"])
        self.assertEqual(mac.returncode, 0, mac.stderr)
        self.assertEqual(
            mac.stdout.strip(),
            "/Users/dj/Documents/Native Instruments/Traktor 4/History",
        )

    def test_a_crlf_config_stays_a_crlf_config(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            home = Path(tmp) / "home"
            home.mkdir()
            config = Path(tmp) / "config.env"
            config.write_bytes(b'KEEP="yes"\r\n')
            result = _run(
                ["--choice", "never", "--home", str(home), "--config", str(config)],
                env=_env(home),
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            data = config.read_bytes()
            self.assertIn(b'\r\nTRAKTOR_TRACKLIST_ENABLED="false"\r\n', data)
            self.assertNotIn(b'\nTRAKTOR_TRACKLIST_ENABLED="false"\n', data)


class TestCheckFindRespectsTheSwitch(unittest.TestCase):
    def test_an_off_switch_exits_before_any_scan(self):
        with tempfile.TemporaryDirectory(prefix="mp-ask-") as tmp:
            config = Path(tmp) / "config.env"
            config.write_text('TRAKTOR_TRACKLIST_ENABLED="off"\n', encoding="utf-8")
            env = os.environ.copy()
            env["MP_CONFIG"] = str(config)
            result = subprocess.run(
                ["bash", str(ROOT / "scripts" / "Check_Find_Tracklists.sh")],
                capture_output=True,
                text=True,
                env=env,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("turned off", result.stdout)
            self.assertNotIn("Searching", result.stdout)


if __name__ == "__main__":
    unittest.main()
