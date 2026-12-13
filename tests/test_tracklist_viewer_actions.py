#!/usr/bin/env python3
"""
Unit tests for Tracklist Viewer (scripts/view_tracklist_console.sh & MP_Audio_Player.py):
- Pressing E edits tracklist in VI and reloads from disk
- Pressing G opens existing Spek immediately if it already exists, or generates and opens Spek if not
"""

import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT))
sys.path.insert(0, str(REPO_ROOT / "scripts"))

import MP_Audio_Player as mp_player


class TestTracklistViewerActions(unittest.TestCase):
    def setUp(self):
        self.tmp_dir = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp_dir.name)
        self.bin_dir = self.base / "bin"
        self.bin_dir.mkdir(parents=True, exist_ok=True)
        self.viewer_sh = REPO_ROOT / "scripts" / "view_tracklist_console.sh"

    def tearDown(self):
        self.tmp_dir.cleanup()

    def _make_executable(self, path: Path, content: str):
        path.write_text(content, encoding="utf-8")
        path.chmod(path.stat().st_mode | stat.S_IEXEC)

    def test_footer_shows_e_vi_and_g_spek(self):
        tl = self.base / "Mix_001.txt"
        tl.write_text("01. Artist One - Track One\n", encoding="utf-8")

        res = subprocess.run(
            ["bash", str(self.viewer_sh), str(tl)],
            input="q",
            text=True,
            capture_output=True,
            timeout=10,
        )
        self.assertEqual(res.returncode, 0)
        self.assertIn("[E]", res.stdout)
        self.assertIn("Edit Tracklist in VI", res.stdout)
        self.assertIn("[G]", res.stdout)
        self.assertIn("Generate & Open Spek", res.stdout)
        self.assertIn("[D]", res.stdout)
        self.assertIn("Extract & Copy Mix Audio", res.stdout)

    def test_press_d_extracts_and_copies_mix_audio(self):
        mix_dir = self.base / "MIX_ARCHIVE_COPY"
        flac_dir = mix_dir / "FLAC_CONVERTED_OUTPUTS"
        flac_dir.mkdir(parents=True, exist_ok=True)

        audio_file = flac_dir / "Stream_of_Frequency_101.flac"
        audio_content = b"FLAC_AUDIO_STREAM_PAYLOAD_101"
        audio_file.write_bytes(audio_content)

        tl_file = flac_dir / "Stream_of_Frequency_101.txt"
        tl_file.write_text("01. DJ Test - Frequency 101\n", encoding="utf-8")

        dest_dir = self.base / "Extracted_Mixes"

        env = os.environ.copy()
        env["MIX_ARCHIVE_DIR"] = str(mix_dir)

        res = subprocess.run(
            ["bash", str(self.viewer_sh), str(tl_file)],
            input=f"d{dest_dir}\nq",
            text=True,
            capture_output=True,
            env=env,
            timeout=10,
        )
        self.assertEqual(res.returncode, 0)
        copied_file = dest_dir / "Stream_of_Frequency_101.flac"
        self.assertTrue(copied_file.is_file(), "Mix audio file should be copied to destination directory")
        self.assertEqual(copied_file.read_bytes(), audio_content)
        self.assertIn("Mix audio file extracted and copied to:", res.stdout)

    def test_press_e_edits_tracklist_in_vi(self):
        tl = self.base / "Mix_002.txt"
        tl.write_text("01. Old Artist - Old Title\n", encoding="utf-8")
        vi_log = self.base / "vi_called.txt"

        self._make_executable(
            self.bin_dir / "vi",
            f'#!/usr/bin/env bash\necho "$1" > "{vi_log}"\necho "02. Added By VI - New Track" >> "$1"\nexit 0\n',
        )

        env = os.environ.copy()
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"

        res = subprocess.run(
            ["bash", str(self.viewer_sh), str(tl)],
            input="eq",
            text=True,
            capture_output=True,
            env=env,
            timeout=10,
        )
        self.assertEqual(res.returncode, 0)
        self.assertTrue(vi_log.is_file(), "vi should have been invoked when pressing E")
        self.assertEqual(vi_log.read_text(encoding="utf-8").strip(), str(tl))
        self.assertIn("Added By VI", tl.read_text(encoding="utf-8"))
        self.assertIn("Tracklist edited in VI and reloaded from disk", res.stdout)

    def test_press_g_opens_existing_spek_immediately(self):
        mix_dir = self.base / "MIX_ARCHIVE"
        flac_dir = mix_dir / "FLAC_CONVERTED_OUTPUTS"
        spek_dir = mix_dir / "SPEK_OUTPUTS"
        flac_dir.mkdir(parents=True, exist_ok=True)
        spek_dir.mkdir(parents=True, exist_ok=True)

        audio_file = flac_dir / "Stream_of_Frequency_099.flac"
        audio_file.write_bytes(b"RIFF_DUMMY_AUDIO")
        tl_file = flac_dir / "Stream_of_Frequency_099.txt"
        tl_file.write_text("01. DJ Test - Frequency 099\n", encoding="utf-8")

        existing_spek = spek_dir / "Stream_of_Frequency_099_spectrogram.png"
        existing_spek.write_bytes(b"\x89PNG\r\n\x1a\nEXISTING_SPEK_DATA")

        viewer_log = self.base / "viewer_opened.txt"
        ffmpeg_log = self.base / "ffmpeg_called.txt"

        self._make_executable(
            self.bin_dir / "gwenview",
            f'#!/usr/bin/env bash\necho "$1" > "{viewer_log}"\nexit 0\n',
        )
        # macOS opens the image with `open -a Preview`; a fake `open` keeps the
        # test from launching Preview and records the path the same way.
        self._make_executable(
            self.bin_dir / "open",
            f'#!/usr/bin/env bash\nshift 2\necho "$1" > "{viewer_log}"\nexit 0\n',
        )
        self._make_executable(
            self.bin_dir / "ffmpeg",
            f'#!/usr/bin/env bash\necho "CALLED" > "{ffmpeg_log}"\nexit 0\n',
        )

        env = os.environ.copy()
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"
        env["MIX_ARCHIVE_DIR"] = str(mix_dir)

        res = subprocess.run(
            ["bash", str(self.viewer_sh), str(tl_file), str(audio_file)],
            input="gq",
            text=True,
            capture_output=True,
            env=env,
            timeout=10,
        )
        self.assertEqual(res.returncode, 0)
        self.assertIn("Spek already exists! Opened:", res.stdout)
        self.assertFalse(ffmpeg_log.exists(), "ffmpeg should not run when Spek already exists")
        for _ in range(20):
            if viewer_log.is_file():
                break
            import time
            time.sleep(0.05)
        self.assertTrue(viewer_log.is_file(), "Image viewer should be launched for existing Spek")
        self.assertEqual(Path(viewer_log.read_text(encoding="utf-8").strip()).resolve(), existing_spek.resolve())

    def test_press_g_generates_and_opens_spek_when_missing(self):
        mix_dir = self.base / "MIX_ARCHIVE_GEN"
        flac_dir = mix_dir / "FLAC_CONVERTED_OUTPUTS"
        spek_dir = mix_dir / "SPEK_OUTPUTS"
        flac_dir.mkdir(parents=True, exist_ok=True)

        audio_file = flac_dir / "Stream_of_Frequency_100.flac"
        audio_file.write_bytes(b"RIFF_DUMMY_AUDIO")
        tl_file = flac_dir / "Stream_of_Frequency_100.txt"
        tl_file.write_text("01. DJ Test - Frequency 100\n", encoding="utf-8")

        viewer_log = self.base / "viewer_gen_opened.txt"
        self._make_executable(
            self.bin_dir / "gwenview",
            f'#!/usr/bin/env bash\necho "$1" > "{viewer_log}"\nexit 0\n',
        )
        # macOS opens the image with `open -a Preview`; a fake `open` keeps the
        # test from launching Preview and records the path the same way.
        self._make_executable(
            self.bin_dir / "open",
            f'#!/usr/bin/env bash\nshift 2\necho "$1" > "{viewer_log}"\nexit 0\n',
        )
        self._make_executable(
            self.bin_dir / "ffmpeg",
            '#!/usr/bin/env bash\n'
            'out="${@: -1}"\n'
            'mkdir -p "$(dirname "$out")"\n'
            'printf "GENERATED_PNG_DATA" > "$out"\n'
            'exit 0\n',
        )

        env = os.environ.copy()
        env["PATH"] = f"{self.bin_dir}:{env.get('PATH', '')}"
        env["MIX_ARCHIVE_DIR"] = str(mix_dir)

        res = subprocess.run(
            ["bash", str(self.viewer_sh), str(tl_file)],
            input="gq",
            text=True,
            capture_output=True,
            env=env,
            timeout=15,
        )
        self.assertEqual(res.returncode, 0)
        expected_spek = spek_dir / "Stream_of_Frequency_100_spectrogram.png"
        self.assertTrue(expected_spek.is_file(), "Spek spectrogram should be generated in SPEK_OUTPUTS")
        self.assertIn("Spek generated and opened:", res.stdout)
        for _ in range(20):
            if viewer_log.is_file():
                break
            import time
            time.sleep(0.05)
        self.assertTrue(viewer_log.is_file(), "Image viewer should be launched for newly generated Spek")
        self.assertEqual(Path(viewer_log.read_text(encoding="utf-8").strip()).resolve(), expected_spek.resolve())

    def test_mp_audio_player_reuses_existing_spek(self):
        audio_file = self.base / "Test_Mix_Ep55.flac"
        audio_file.write_bytes(b"DUMMY_FLAC")
        spek_dir = self.base / "SPEK_OUTPUTS"
        spek_dir.mkdir(parents=True, exist_ok=True)
        existing_spek = spek_dir / "Test_Mix_Ep55_spectrogram.png"
        existing_spek.write_bytes(b"EXISTING_PNG")

        found = mp_player.find_existing_spek(str(audio_file), output_dir=spek_dir)
        self.assertEqual(found, str(existing_spek.resolve()))

        with patch("MP_Audio_Player.subprocess.run") as mock_run:
            ok, res = mp_player.generate_track_spek(str(audio_file), output_dir=spek_dir)
            self.assertTrue(ok)
            self.assertEqual(res, str(existing_spek.resolve()))
            ffmpeg_calls = [c for c in mock_run.call_args_list if c.args and c.args[0] and c.args[0][0] == "ffmpeg"]
            self.assertEqual(len(ffmpeg_calls), 0)

    def test_viewer_applies_user_selected_theme_from_config_file(self):
        tl = self.base / "Mix_Theme.txt"
        tl.write_text("01. Artist One - Track One (Remix)\n", encoding="utf-8")
        theme_file = self.base / "theme"

        theme_checks = [
            ("cosmic_supernova", "Cosmic Supernova", "\033[38;2;224;86;253m", "\033[38;2;76;201;240m"),
            ("dreamworlds_ultra", "Dreamworlds Ultra", "\033[38;2;166;77;255m", "\033[38;2;153;153;255m"),
            ("sensorium", "Sensorium Interface", "\033[38;2;92;36;0m", "\033[38;2;10;58;72m"),
            ("retro_terminal", "Retro Terminal", "\033[1;37m", "\033[1;37m"),
        ]

        for theme_id, display_name, expected_magenta, expected_cyan in theme_checks:
            theme_file.write_text(f"{theme_id}\n", encoding="utf-8")
            env = os.environ.copy()
            env["MP_THEME_FILE"] = str(theme_file)
            env.pop("CURRENT_THEME", None)
            env.pop("MP_TRACKLIST_THEME", None)

            res = subprocess.run(
                ["bash", str(self.viewer_sh), str(tl)],
                input="q",
                text=True,
                capture_output=True,
                env=env,
                timeout=10,
            )
            self.assertEqual(res.returncode, 0)
            self.assertIn(display_name, res.stdout)
            self.assertIn(f"({theme_id})", res.stdout)
            self.assertIn(expected_magenta, res.stdout)
            self.assertIn(expected_cyan, res.stdout)

    def test_viewer_accepts_cli_and_env_theme_and_cycles_with_t(self):
        tl = self.base / "Mix_Cycle.txt"
        tl.write_text("01. Solar Fields - Mirror\n", encoding="utf-8")
        theme_file = self.base / "theme"
        theme_file.write_text("dreamworlds\n", encoding="utf-8")

        env = os.environ.copy()
        env["MP_THEME_FILE"] = str(theme_file)
        env.pop("CURRENT_THEME", None)
        env.pop("MP_TRACKLIST_THEME", None)

        res = subprocess.run(
            ["bash", str(self.viewer_sh), "--theme", "dreamworlds", str(tl)],
            input="tq",
            text=True,
            capture_output=True,
            env=env,
            timeout=10,
        )
        self.assertEqual(res.returncode, 0)
        self.assertIn("Theme switched to: Dreamworlds Ultra (dreamworlds_ultra)", res.stdout)
        self.assertEqual(theme_file.read_text(encoding="utf-8").strip(), "dreamworlds_ultra")

    def test_windows_t_opens_the_console_viewer_not_notepad(self):
        """t on Windows must open the same console editor Mac and Linux use."""
        tl = self.base / "Mix_Win.txt"
        tl.write_text("01. Artist - Track\n", encoding="utf-8")
        audio = self.base / "Mix_Win.flac"
        audio.write_bytes(b"FLAC")
        bash = r"C:\Program Files\Git\bin\bash.exe"
        wt = r"C:\WindowsTerminal\wt.exe"

        with patch.object(mp_player.sys, "platform", "win32"), \
             patch.object(mp_player, "_windows_git_bash", return_value=bash), \
             patch.object(mp_player, "_windows_terminal_exe", return_value=wt), \
             patch.object(mp_player.os, "startfile", side_effect=AssertionError("notepad")), \
             patch.object(mp_player.subprocess, "Popen") as popen, \
             patch.dict(os.environ, {"TRACKLIST_VIEWER": "console", "MP_LIQUID_GLASS": "0"}):
            popen.return_value.pid = 99
            ok = mp_player.open_tracklist_window(tl, audio, theme="sensorium")

        self.assertTrue(ok)
        argv = popen.call_args.args[0]
        self.assertEqual(argv[:5], [wt, "-w", "-1", "--title", "Mix Tracklist Viewer"])
        self.assertEqual(argv[5], bash)
        joined = " ".join(argv)
        self.assertIn("view_tracklist_console.sh", joined.replace("\\", "/"))
        self.assertIn("--theme", argv)
        self.assertIn("sensorium", argv)
        self.assertIn("Mix_Win.txt", joined.replace("\\", "/"))
        self.assertIn("Mix_Win.flac", joined.replace("\\", "/"))
        self.assertNotIn("\\", " ".join(argv[6:]))

    def test_windows_tracklist_falls_back_to_a_new_console_without_terminal(self):
        tl = self.base / "Mix_Con.txt"
        tl.write_text("01. Artist - Track\n", encoding="utf-8")
        bash = r"C:\Program Files\Git\bin\bash.exe"

        with patch.object(mp_player.sys, "platform", "win32"), \
             patch.object(mp_player, "_windows_git_bash", return_value=bash), \
             patch.object(mp_player, "_windows_terminal_exe", return_value=""), \
             patch.object(mp_player.os, "startfile", side_effect=AssertionError("notepad")), \
             patch.object(mp_player.subprocess, "Popen") as popen, \
             patch.dict(os.environ, {"TRACKLIST_VIEWER": "console", "MP_LIQUID_GLASS": "0"}):
            popen.return_value.pid = 99
            ok = mp_player.open_tracklist_window(tl, theme="sensorium")

        self.assertTrue(ok)
        argv = popen.call_args.args[0]
        self.assertEqual(argv[0], bash)
        self.assertEqual(popen.call_args.kwargs.get("creationflags"), 0x00000010)
        self.assertNotIn("stdin", popen.call_args.kwargs)

    def test_windows_tracklist_uses_notepad_only_without_git_bash(self):
        tl = self.base / "Mix_Pad.txt"
        tl.write_text("01. Artist - Track\n", encoding="utf-8")

        with patch.object(mp_player.sys, "platform", "win32"), \
             patch.object(mp_player, "_windows_git_bash", return_value=""), \
             patch.object(mp_player.os, "startfile", return_value=None) as startfile, \
             patch.dict(os.environ, {"TRACKLIST_VIEWER": "console", "MP_LIQUID_GLASS": "0"}):
            ok = mp_player.open_tracklist_window(tl, theme="sensorium")

        self.assertTrue(ok)
        startfile.assert_called_once()

    def test_manager_windows_tracklist_launches_git_bash(self):
        text = (REPO_ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        fn = text.split("open_tracklist_window() {", 1)[1].split("\nfind_mix_tracklist()", 1)[0]
        self.assertIn("_windows_git_bash", fn)
        self.assertIn('wt.exe -w -1 --title "$tl_title" "$_tl_bash"', fn)
        self.assertNotIn('wt.exe -w new --title "$tl_title" bash ', fn)

    def test_open_tracklist_window_renders_with_liquid_glass_when_in_liquid_player(self):
        tl = self.base / "Mix_Liquid.txt"
        tl.write_text("01. Carbon Based Lifeforms - MOS 6581\n", encoding="utf-8")
        audio = self.base / "Mix_Liquid.flac"
        audio.write_bytes(b"FLAC_DATA")

        with patch.dict(os.environ, {"MP_LIQUID_GLASS": "1"}):
            with patch("MP_Audio_Player.launch_liquid_glass_tracklist", return_value=True) as mock_launch:
                ok = mp_player.open_tracklist_window(tl, audio, theme="dreamworlds_ultra")
                self.assertTrue(ok)
                mock_launch.assert_called_once()
                call_args, call_kwargs = mock_launch.call_args
                self.assertEqual(call_args[0], tl.resolve())
                self.assertEqual(call_kwargs.get("audio_path"), str(audio.resolve()))
                self.assertEqual(call_kwargs.get("theme"), "dreamworlds_ultra")

    def test_launch_liquid_glass_tracklist_builds_correct_cmd(self):
        from unittest.mock import MagicMock
        tl = self.base / "Mix_Cmd.txt"
        tl.write_text("01. Solar Fields - Sol\n", encoding="utf-8")
        audio = self.base / "Mix_Cmd.flac"
        audio.write_bytes(b"FLAC_DATA")

        with patch("MP_Audio_Player.subprocess.Popen") as mock_popen:
            mock_proc = MagicMock()
            mock_proc.pid = 4321
            mock_popen.return_value = mock_proc

            ok = mp_player.launch_liquid_glass_tracklist(
                tl,
                audio_path=audio,
                theme="cosmic_supernova",
                base_dir=REPO_ROOT,
            )
            self.assertTrue(ok)
            mock_popen.assert_called_once()
            called_cmd = mock_popen.call_args[0][0]
            self.assertIn("--tracklist", called_cmd)
            self.assertIn(str(tl.resolve()), called_cmd)
            self.assertIn("--audio", called_cmd)
            self.assertIn(str(audio.resolve()), called_cmd)
            self.assertIn("--theme", called_cmd)
            self.assertIn("cosmic_supernova", called_cmd)


if __name__ == "__main__":
    unittest.main()
