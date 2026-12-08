#!/usr/bin/env python3
"""Tests for the Traktor history source (scripts/traktor_history.py).

The feature exists because a mix tracklist can only be built from Traktor's
history_*.nml session files, and those live on the DJ machine. The module has to
work out host/share/folder from whatever the user saved, find the right session
for a mix, and copy only the missing files - without a network in the tests.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import traktor_history as th  # noqa: E402


NML_HEADER = '<?xml version="1.0" encoding="UTF-8" standalone="no" ?>'


def write_history(path: Path, tracks, start_seconds=0.0) -> None:
    """Write a minimal Traktor history file with a PLAYBACK protocol list."""
    entries = []
    for index, (artist, title, duration) in enumerate(tracks):
        key = "VOL1/:MUSIC/:Artist/:{} - {}.flac".format(artist, title)
        entries.append(
            '<ENTRY TITLE="{t}" ARTIST="{a}"><LOCATION DIR="/:MUSIC/:Artist/:" '
            'FILE="{a} - {t}.flac" VOLUME="VOL1"></LOCATION></ENTRY>'.format(a=artist, t=title)
        )
        _ = key
    playlist = []
    for artist, title, duration in tracks:
        key = "VOL1/:MUSIC/:Artist/:{} - {}.flac".format(artist, title)
        playlist.append(
            '<ENTRY><PRIMARYKEY TYPE="TRACK" KEY="{k}"></PRIMARYKEY>'
            '<EXTENDEDDATA DECK="0" DURATION="{d}" EXTENDEDTYPE="HistoryData"></EXTENDEDDATA>'
            "</ENTRY>".format(k=key, d=duration)
        )
    xml = (
        NML_HEADER
        + '<NML VERSION="19"><HEAD PROGRAM="Traktor"></HEAD>'
        + '<COLLECTION ENTRIES="{}">{}</COLLECTION>'.format(len(entries), "".join(entries))
        + '<PLAYLISTS><NODE TYPE="FOLDER" NAME="$ROOT"><SUBNODES COUNT="1">'
        + '<NODE TYPE="PLAYLIST" NAME="HISTORY"><PLAYLIST ENTRIES="{}" TYPE="PROTOCOL">'
        .format(len(playlist))
        + "".join(playlist)
        + "</PLAYLIST></NODE></SUBNODES></NODE></PLAYLISTS></NML>"
    )
    path.write_text(xml, encoding="utf-8")


class TestUncPathParsing(unittest.TestCase):
    def test_windows_unc_path_splits_into_host_share_and_folder(self):
        host, share, sub = th.split_unc_path(
            r"\\192.168.1.138\mplanetarian\Documents\Native Instruments\Traktor 3.11.1\History"
        )
        self.assertEqual(host, "192.168.1.138")
        self.assertEqual(share, "mplanetarian")
        self.assertEqual(
            sub, "Documents/Native Instruments/Traktor 3.11.1/History"
        )

    def test_forward_slash_and_smb_prefix_are_accepted(self):
        for value in (
            "//192.168.1.138/mplanetarian/Documents/History",
            "smb://192.168.1.138/mplanetarian/Documents/History",
        ):
            host, share, sub = th.split_unc_path(value)
            self.assertEqual((host, share, sub), ("192.168.1.138", "mplanetarian", "Documents/History"))

    def test_incomplete_path_is_rejected(self):
        self.assertEqual(th.split_unc_path(r"\\host-only"), ("", "", ""))


class TestSourceResolution(unittest.TestCase):
    def test_unc_path_wins_and_is_split(self):
        cfg = {
            "DJ_HISTORY_SMB_PATH": r"\\10.0.0.5\music\Traktor\History",
            "DJ_SMB_USER": "dj",
            "DJ_SMB_PASSWORD": "secret",
        }
        src = th.resolve_source(cfg)
        self.assertTrue(src["configured"])
        self.assertEqual(src["host"], "10.0.0.5")
        self.assertEqual(src["share"], "music")
        self.assertEqual(src["subpath"], "Traktor/History")
        self.assertTrue(src["has_password"])

    def test_host_and_share_settings_are_used_when_no_unc_path(self):
        cfg = {
            "DJ_SMB_HOST": "192.168.1.138",
            "DJ_SMB_SHARE": "mplanetarian",
            "DJ_SMB_HISTORY_DIR": "Documents/Native Instruments/Traktor 3.11.1/History",
        }
        src = th.resolve_source(cfg)
        self.assertEqual(
            th.unc_path(src),
            r"\\192.168.1.138\mplanetarian\Documents\Native Instruments\Traktor 3.11.1\History",
        )

    def test_nothing_configured_is_not_an_error_to_construct(self):
        src = th.resolve_source({})
        self.assertFalse(src["configured"])
        self.assertEqual(th.unc_path(src), "")


class TestHistoryMatching(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="mp-traktor-")
        self.dir = Path(self.tmp.name)
        self.history = self.dir / "history_2026y10m25d_12h19m28s.nml"
        write_history(
            self.history,
            [("Solar Fields", "Electric Fluid", 300.0), ("Shingo Nakamura", "Summa", 280.0)],
        )

    def tearDown(self):
        self.tmp.cleanup()

    def _stamp(self, name, seconds=0):
        # An empty file is enough: matching uses the name, duration probing is best effort.
        path = self.dir / name
        path.write_bytes(b"\0" * 16)
        return path

    def test_mix_with_start_time_matches_the_session_started_minutes_later(self):
        mix = self._stamp("MPlanetarian - Stream of Frequency 153 2026-10-25_12h15m34.flac")
        result = th.find_history(
            mix.stem, {}, extra_dirs=[str(self.dir)], mix_path=str(mix)
        )
        self.assertEqual(Path(result["path"]).name, self.history.name)
        self.assertEqual(result["confidence"], "high")

    def test_a_session_hours_later_is_still_matched_but_reported_as_medium(self):
        mix = self._stamp("MPlanetarian - Stream of Frequency 153 2026-10-25_11h13m34.flac")
        result = th.find_history(
            mix.stem, {}, extra_dirs=[str(self.dir)], mix_path=str(mix)
        )
        self.assertEqual(Path(result["path"]).name, self.history.name)
        self.assertEqual(result["confidence"], "medium")

    def test_session_with_one_date_is_matched_without_a_time(self):
        mix = self._stamp("MPlanetarian - Stream of Frequency 153 2026-10-25.flac")
        result = th.find_history(
            mix.stem, {}, extra_dirs=[str(self.dir)], mix_path=str(mix)
        )
        self.assertEqual(Path(result["path"]).name, self.history.name)

    def test_a_mix_from_another_day_does_not_invent_a_match(self):
        mix = self._stamp("MPlanetarian - Stream of Frequency 999 2026-01-01_10h00m00.flac")
        result = th.find_history(
            mix.stem, {}, extra_dirs=[str(self.dir)], mix_path=str(mix)
        )
        self.assertEqual(result["path"], "")
        self.assertEqual(result["confidence"], "none")

    def test_history_without_a_readable_date_is_ignored(self):
        mix = self._stamp("MPlanetarian - Stream of Frequency 001.flac")
        result = th.find_history(
            mix.stem, {}, extra_dirs=[str(self.dir)], mix_path=str(mix)
        )
        self.assertEqual(result["path"], "")


class TestTracklistRendering(unittest.TestCase):
    def test_rendered_file_has_metadata_and_numbered_tracks(self):
        text = th.render_tracklist(
            title="Stream of Frequency 153",
            flac_name="mix.flac",
            tracks=["Artist One - Track One", "Artist Two - Track Two"],
            conversion_date="2026-12-06 08:00:00",
            source_files=["source.wav"],
            history_name="history_2026y10m25d_12h19m28s.nml",
        )
        self.assertIn("Title:         Stream of Frequency 153", text)
        self.assertIn("01. Artist One - Track One", text)
        self.assertIn("02. Artist Two - Track Two", text)
        self.assertIn("Traktor History: history_2026y10m25d_12h19m28s.nml", text)
        self.assertNotIn("Automatic Fallback", text)

    def test_written_tracklist_is_discoverable_by_the_existing_parser(self):
        with tempfile.TemporaryDirectory(prefix="mp-tl-") as tmp:
            path = Path(tmp) / "mix.txt"
            path.write_text(
                th.render_tracklist("T", "mix.flac", ["A - B", "C - D"], "now"),
                encoding="utf-8",
            )
            body = path.read_text(encoding="utf-8")
            self.assertGreaterEqual(len([l for l in body.splitlines() if l[:2].strip().isdigit()]), 2)


class TestConfigSaving(unittest.TestCase):
    def test_saving_writes_only_the_requested_keys_and_keeps_others(self):
        with tempfile.TemporaryDirectory(prefix="mp-cfg-") as tmp:
            target = Path(tmp) / "config.env"
            target.write_text('MIX_ARCHIVE_CONFIGURED="true"\nDJ_SMB_HOST="old"\n', encoding="utf-8")
            os.environ["MP_CONFIG"] = str(target)
            try:
                th.save_config({
                    "DJ_SMB_HOST": "192.168.1.138",
                    "DJ_SMB_SHARE": "mplanetarian",
                })
                data = target.read_text(encoding="utf-8")
            finally:
                del os.environ["MP_CONFIG"]
        self.assertIn("MIX_ARCHIVE_CONFIGURED=", data)
        self.assertIn("DJ_SMB_HOST='192.168.1.138'", data)
        self.assertIn("DJ_SMB_SHARE='mplanetarian'", data)
        self.assertEqual(data.count("DJ_SMB_HOST="), 1)

    def test_a_password_with_a_quote_survives_a_round_trip(self):
        with tempfile.TemporaryDirectory(prefix="mp-cfg-") as tmp:
            target = Path(tmp) / "config.env"
            os.environ["MP_CONFIG"] = str(target)
            try:
                th.save_config({"DJ_SMB_PASSWORD": "it's a $secret`"})
                parsed = th.parse_env_file(target)
            finally:
                del os.environ["MP_CONFIG"]
        self.assertEqual(parsed["DJ_SMB_PASSWORD"], "it's a $secret`")


class TestCommandLine(unittest.TestCase):
    def test_status_json_is_machine_readable_without_a_share(self):
        with tempfile.TemporaryDirectory(prefix="mp-cli-") as tmp:
            os.environ["MP_CONFIG"] = str(Path(tmp) / "config.env")
            os.environ["DJ_HISTORY_CACHE_DIR"] = str(Path(tmp) / "cache")
            try:
                import io
                import json
                from contextlib import redirect_stdout

                buf = io.StringIO()
                with redirect_stdout(buf):
                    rc = th.main(["--status", "--json"])
            finally:
                del os.environ["MP_CONFIG"]
                del os.environ["DJ_HISTORY_CACHE_DIR"]
        self.assertEqual(rc, 0)
        payload = json.loads(buf.getvalue())
        self.assertIn("configured", payload)
        self.assertFalse(payload["configured"])

    def test_save_from_a_unc_path_splits_it(self):
        with tempfile.TemporaryDirectory(prefix="mp-cli-") as tmp:
            target = Path(tmp) / "config.env"
            os.environ["MP_CONFIG"] = str(target)
            try:
                rc = th.main([
                    "--save", "--smb-path",
                    r"\\192.168.1.138\mplanetarian\Documents\Native Instruments\Traktor 3.11.1\History",
                ])
                parsed = th.parse_env_file(target)
            finally:
                del os.environ["MP_CONFIG"]
        self.assertEqual(rc, 0)
        self.assertEqual(parsed["DJ_SMB_HOST"], "192.168.1.138")
        self.assertEqual(parsed["DJ_SMB_SHARE"], "mplanetarian")
        self.assertEqual(
            parsed["DJ_SMB_HISTORY_DIR"], "Documents/Native Instruments/Traktor 3.11.1/History"
        )


def _make_history(root: Path, product: str, count: int) -> Path:
    """Create ``root/<product>/History`` with ``count`` session files."""
    history = root / product / "History"
    history.mkdir(parents=True)
    for index in range(count):
        (history / "history_{:02d}.nml".format(index)).write_text("<NML/>", encoding="utf-8")
    return history


class TestHistoryDiscovery(unittest.TestCase):
    def test_any_traktor_version_under_documents_is_found(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            home = Path(tmp)
            native = home / "Documents" / "Native Instruments"
            pro3 = _make_history(native, "Traktor Pro 3", 1)
            traktor2 = _make_history(native, "Traktor 2", 1)
            found = [os.path.normpath(item) for item in th.discover_history_dirs(home=str(home))]
            self.assertIn(os.path.normpath(str(pro3)), found)
            self.assertIn(os.path.normpath(str(traktor2)), found)

    def test_onedrive_personal_documents_are_found(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            home = Path(tmp)
            history = _make_history(
                home / "OneDrive - Personal" / "Documents" / "Native Instruments",
                "Traktor 4",
                2,
            )
            found = th.discover_history_dirs(home=str(home))
            self.assertEqual(found, [os.path.normpath(str(history))])

    def test_application_support_is_scanned(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            home = Path(tmp)
            history = _make_history(
                home / "Library" / "Application Support" / "Native Instruments",
                "Traktor 4",
                1,
            )
            found = th.discover_history_dirs(home=str(home))
            self.assertEqual(found, [os.path.normpath(str(history))])

    def test_empty_new_traktor_loses_to_the_folder_that_has_sessions(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            native = Path(tmp) / "Documents" / "Native Instruments"
            _make_history(native, "Traktor 4", 0)
            dj = _make_history(native, "DJ 3.11.1", 3)
            chosen = th.best_history_dir(th.discover_history_dirs(home=tmp))
            self.assertEqual(os.path.normpath(chosen), os.path.normpath(str(dj)))

    def test_a_traktor_folder_with_sessions_beats_a_larger_dj_copy(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            native = Path(tmp) / "Documents" / "Native Instruments"
            traktor = _make_history(native, "Traktor 4", 1)
            _make_history(native, "DJ 3.11.1", 6)
            chosen = th.best_history_dir(th.discover_history_dirs(home=tmp))
            self.assertEqual(os.path.normpath(chosen), os.path.normpath(str(traktor)))

    def test_the_traktor_folder_with_the_most_sessions_wins(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            native = Path(tmp) / "Documents" / "Native Instruments"
            _make_history(native, "Traktor 4", 1)
            older = _make_history(native, "Traktor 2", 4)
            chosen = th.best_history_dir(th.discover_history_dirs(home=tmp))
            self.assertEqual(os.path.normpath(chosen), os.path.normpath(str(older)))

    def test_a_higher_version_breaks_a_tie(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            native = Path(tmp) / "Documents" / "Native Instruments"
            newer = _make_history(native, "Traktor 4", 2)
            _make_history(native, "Traktor 3.11.1", 2)
            chosen = th.best_history_dir(th.discover_history_dirs(home=tmp))
            self.assertEqual(os.path.normpath(chosen), os.path.normpath(str(newer)))

    def test_a_home_scan_does_not_see_an_archive_unless_config_names_it(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            base = Path(tmp)
            home = base / "home"
            archive = base / "archive"
            _make_history(home / "Documents" / "Native Instruments", "Traktor 4", 1)
            copied = _make_history(archive, "DJ 3.11.1", 5)
            home_only = th.discover_history_dirs(home=str(home))
            self.assertNotIn(os.path.normpath(str(copied)), [os.path.normpath(item) for item in home_only])
            with_archive = th.discover_history_dirs(
                home=str(home), cfg={"MIX_ARCHIVE_DIR": str(archive)}
            )
            self.assertIn(os.path.normpath(str(copied)), [os.path.normpath(item) for item in with_archive])

    def test_msys_drive_path_becomes_a_windows_path(self):
        self.assertEqual(
            th._msys_to_windows("/c/Users/dj/Documents"),
            "C:/Users/dj/Documents",
        )
        self.assertEqual(th._msys_to_windows(r"/Users/dj"), "")

    def test_portable_dir_keeps_a_posix_directory(self):
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            text = th.portable_dir(Path(tmp))
            self.assertNotIn("\\", text)
            self.assertNotRegex(text, r"^[A-Za-z]:")
            self.assertTrue(os.path.isdir(text))

    def test_portable_dir_rewrites_git_bash_when_windows_is_detected(self):
        previous = os.environ.get("MSYSTEM")
        os.environ["MSYSTEM"] = "MINGW64"
        try:
            text = th.portable_dir(
                Path("/c/Users/dj/Documents/Native Instruments/Traktor 4/History")
            )
        finally:
            if previous is None:
                os.environ.pop("MSYSTEM", None)
            else:
                os.environ["MSYSTEM"] = previous
        self.assertEqual(
            text, "C:/Users/dj/Documents/Native Instruments/Traktor 4/History"
        )

    def test_best_cli_prints_one_folder_and_fails_when_there_is_none(self):
        script = ROOT / "scripts" / "traktor_history.py"
        with tempfile.TemporaryDirectory(prefix="mp-traktor-") as tmp:
            empty = Path(tmp) / "empty"
            empty.mkdir()
            missing = subprocess.run(
                [sys.executable, str(script), "--best", "--home", str(empty)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(missing.returncode, 3, missing.stderr)
            self.assertEqual(missing.stdout.strip(), "")

            history = _make_history(
                Path(tmp) / "home" / "Documents" / "Native Instruments",
                "Traktor 4",
                1,
            )
            # A config that points at a larger archive must not win a --home scan.
            archive = Path(tmp) / "archive"
            _make_history(archive, "DJ 3.11.1", 4)
            config = Path(tmp) / "config.env"
            config.write_text('MIX_ARCHIVE_DIR="{}"\n'.format(archive), encoding="utf-8")
            env = os.environ.copy()
            env["MP_CONFIG"] = str(config)
            found = subprocess.run(
                [sys.executable, str(script), "--best", "--home", str(Path(tmp) / "home")],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(found.returncode, 0, found.stderr)
            self.assertEqual(Path(found.stdout.strip()).resolve(), history.resolve())
            self.assertNotIn("\\", found.stdout)


if __name__ == "__main__":
    unittest.main()
