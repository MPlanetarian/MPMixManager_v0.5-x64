#!/usr/bin/env python3
"""The mix-archive playlist follows the configured folders and opens at once.

A drive letter in EXTRA_MIX_ARCHIVE_DIRS is the mix archive on that drive.
It is not a request to index every audio file on the mapped share, and the
cached listing must be usable without stat'ing every path before the first
frame. That stat is what left MP Liquid Player as a blank console.
"""

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import MP_Audio_Player as player


class VolumeRootTests(unittest.TestCase):
    def test_drive_and_share_roots_are_volumes(self):
        self.assertTrue(player._is_volume_or_share_root(Path("Z:/")))
        self.assertTrue(player._is_volume_or_share_root(Path("Z:\\")))
        self.assertTrue(player._is_volume_or_share_root(Path(r"\\192.168.1.13\2tb_bkp_002")))
        self.assertTrue(player._is_volume_or_share_root(Path(r"\\192.168.1.13\2tb_bkp_002\\")))

    def test_a_named_folder_is_not_a_volume(self):
        self.assertFalse(player._is_volume_or_share_root(Path("Y:/MIX_ARCHIVE")))
        self.assertFalse(player._is_volume_or_share_root(Path(r"B:\MIX_ARCHIVE")))
        self.assertFalse(player._is_volume_or_share_root(
            Path(r"\\192.168.1.13\1tb_bkp_005\MIX_ARCHIVE")))
        self.assertFalse(player._is_volume_or_share_root(
            Path(r"\\192.168.1.138\mplanetarian\Documents\TRAKTOR_RECORDINGS")))


class ArchiveFolderDiscoveryTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_a_volume_yields_the_mix_archive_two_levels_down(self):
        archive = self.root / "EVT_004_P1_1TB" / "MIX_ARCHIVE"
        archive.mkdir(parents=True)
        (archive / "mix.flac").write_bytes(b"x")
        # A sibling tree of loose audio must not become a library root.
        loose = self.root / "EXT_004_P2" / "OTHER_CHECK_ME_LATER"
        loose.mkdir(parents=True)
        (loose / "song.mp3").write_bytes(b"x")
        found = player._archive_folders_on_volume(self.root)
        self.assertEqual(found, [archive])

    def test_configured_volume_root_is_replaced_and_drives_are_not_guessed(self):
        volume = self.root / "share"
        archive = volume / "EVT" / "MIX_ARCHIVE"
        archive.mkdir(parents=True)
        scanner = player.MixArchiveScanner.__new__(player.MixArchiveScanner)
        scanner.base_dir = self.root / "app"
        scanner.base_dir.mkdir()
        resolved = volume.resolve()

        def only_this_volume(path):
            # The scanner deliberately tests the configured path before
            # resolving it (a mapped root can resolve to a UNC share), so the
            # predicate has to resolve the probe as well.
            return Path(path).resolve() == resolved

        with mock.patch.object(player, "parse_env_file", return_value={}), \
             mock.patch.dict(os.environ, {
                 "MIX_ARCHIVE_DIR": "",
                 "EXTRA_MIX_ARCHIVE_DIRS": str(volume),
                 "MIX_ARCHIVE_DIRS": "",
             }, clear=False), \
             mock.patch.object(player, "_is_volume_or_share_root", side_effect=only_this_volume):
            dirs = scanner._get_archive_dirs()
        self.assertIn(archive.resolve(), dirs)
        self.assertNotIn(resolved, dirs)
        self.assertFalse(any(str(d).upper().startswith("B:\\MIX_ARCHIVE") for d in dirs))
        self.assertFalse(any("X:" in str(d) and str(d).upper().endswith("MIX_ARCHIVE") for d in dirs))

    def test_a_remote_volume_root_is_not_walked(self):
        """A mapped/UNC root only gets the direct MIX_ARCHIVE check.

        Listing a network share two levels deep is the multi-second stall the
        player must never do before its first frame.
        """
        scanner = player.MixArchiveScanner.__new__(player.MixArchiveScanner)
        with tempfile.TemporaryDirectory() as tmp:
            scanner.base_dir = Path(tmp) / "app"
            scanner.base_dir.mkdir()
            volume = Path(tmp) / "share"
            volume.mkdir()
            with mock.patch.object(player, "parse_env_file", return_value={}), \
                 mock.patch.dict(os.environ, {
                     "MIX_ARCHIVE_DIR": "",
                     "EXTRA_MIX_ARCHIVE_DIRS": str(volume),
                     "MIX_ARCHIVE_DIRS": "",
                 }, clear=False), \
                 mock.patch.object(player, "_is_volume_or_share_root", return_value=True), \
                 mock.patch.object(player, "_is_remote_windows_path", return_value=True), \
                 mock.patch.object(player, "_archive_folders_on_volume") as walk:
                dirs = scanner._get_archive_dirs()
        walk.assert_not_called()
        self.assertEqual(dirs, [])


class ArchiveCacheTests(unittest.TestCase):
    def test_cached_rows_are_returned_without_statting_each_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "archive_scan_cache.json"
            root = Path(tmp) / "MIX_ARCHIVE"
            root.mkdir()
            rows = [{
                "name": "mix.flac",
                "path": r"\\192.168.1.13\1tb_bkp_005\MIX_ARCHIVE\mix.flac",
                "ext": "FLAC",
            }]
            with mock.patch.object(player, "ARCHIVE_SCAN_CACHE", cache):
                player._write_archive_scan_cache([root], rows)
                with mock.patch("os.path.isfile", side_effect=AssertionError("stat")):
                    loaded = player._read_archive_scan_cache([root])
            self.assertEqual(loaded, rows)
            payload = json.loads(cache.read_text(encoding="utf-8"))
            self.assertIn("signature", payload)

    def test_a_file_added_inside_a_subfolder_invalidates_the_cache(self):
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp) / "archive_scan_cache.json"
            root = Path(tmp) / "MIX_ARCHIVE"
            flac_dir = root / "FLAC_CONVERTED_OUTPUTS"
            flac_dir.mkdir(parents=True)
            old = flac_dir / "old.flac"
            old.write_bytes(b"old")
            with mock.patch.object(player, "ARCHIVE_SCAN_CACHE", cache):
                player._write_archive_scan_cache([root], [{
                    "name": "old.flac",
                    "path": str(old),
                }])
                # Adding the file updates FLAC_CONVERTED_OUTPUTS, not the
                # archive root. Pin that, so a root-only signature would still
                # call this cache fresh.
                root_stamp = root.stat().st_mtime
                later = root_stamp + 120
                os.utime(flac_dir, (later, later))
                os.utime(root, (root_stamp, root_stamp))
                loaded = player._read_archive_scan_cache([root])
            self.assertIsNone(loaded)

    def test_an_extra_archive_folder_is_part_of_the_playlist(self):
        with tempfile.TemporaryDirectory() as tmp:
            primary = Path(tmp) / "primary" / "MIX_ARCHIVE"
            extra = Path(tmp) / "extra" / "MIX_ARCHIVE"
            (primary / "FLAC_CONVERTED_OUTPUTS").mkdir(parents=True)
            (extra / "FLAC_CONVERTED_OUTPUTS").mkdir(parents=True)
            (primary / "FLAC_CONVERTED_OUTPUTS" / "primary.flac").write_bytes(b"p")
            (extra / "FLAC_CONVERTED_OUTPUTS" / "Forty_Cats.flac").write_bytes(b"e")
            scanner = player.MixArchiveScanner.__new__(player.MixArchiveScanner)
            scanner.base_dir = Path(tmp) / "app"
            with mock.patch.object(player, "ARCHIVE_SCAN_CACHE", Path(tmp) / "cache.json"), \
                 mock.patch.object(scanner, "_get_archive_dirs", return_value=[primary, extra]):
                scanner._load_and_scan()
            names = {row["name"] for row in scanner.mixes}
            self.assertIn("primary.flac", names)
            self.assertIn("Forty_Cats.flac", names)


if __name__ == "__main__":
    unittest.main()
