"""Windows host behaviour for the Web Companion.

A configured drive or share root is the MIX_ARCHIVE on that volume, not every
audio file on the backup. The phone must also be able to dial a player that
published a TCP port when this interpreter has no Unix socket to try.
"""

import os
import socket
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import mix_web_companion as mwc  # noqa: E402

mwc.ARCHIVE_MOUNT_GLOBS = ()


class VolumeRootCompanionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_a_volume_root_does_not_index_loose_exports(self):
        volume = self.root / "share"
        archive = volume / "EVT" / "MIX_ARCHIVE"
        archive.mkdir(parents=True)
        (archive / "mix.flac").write_bytes(b"x")
        loose = (
            volume / "EXT_004_P2" / "OTHER_CHECK_ME_LATER"
            / "M_PRODUCTION" / "AUDIO_EXPORT"
        )
        loose.mkdir(parents=True)
        (loose / "Mathew - Thank you.wav").write_bytes(b"x")
        empty = self.root / "app"
        empty.mkdir()
        resolved = volume.resolve()

        def only_this_volume(path):
            try:
                return Path(path).resolve() == resolved
            except OSError:
                return False

        def config(key, default=""):
            if key == "EXTRA_MIX_ARCHIVE_DIRS":
                return str(volume)
            return default

        with mock.patch.object(mwc, "_config_value", side_effect=config), \
             mock.patch.object(mwc, "get_base_dir", return_value=empty), \
             mock.patch.object(mwc, "_archive_mount_globs", return_value=()), \
             mock.patch.object(mwc, "_is_volume_or_share_root", side_effect=only_this_volume):
            dirs = mwc._archive_dirs()
        self.assertIn(archive.resolve(), [path.resolve() for path in dirs])
        self.assertFalse(any("AUDIO_EXPORT" in str(path) for path in dirs))
        self.assertFalse(any("Thank you" in str(path) for path in dirs))
        self.assertNotIn(resolved, [path.resolve() for path in dirs])

    def test_a_junction_inside_the_archive_is_not_walked(self):
        if sys.platform != "win32":
            self.skipTest("junctions are a Windows reparse point")
        archive = self.root / "MIX_ARCHIVE"
        archive.mkdir()
        (archive / "mix.flac").write_bytes(b"x")
        outside = self.root / "AUDIO_EXPORT"
        outside.mkdir()
        (outside / "Mathew - Thank you.wav").write_bytes(b"x")
        link = archive / "escaped"
        created = subprocess.run(
            ["cmd", "/c", "mklink", "/J", str(link), str(outside)],
            capture_output=True,
            text=True,
            creationflags=0x08000000,
        )
        if created.returncode != 0 or not link.exists():
            self.skipTest("mklink /J was not available")
        with mock.patch.object(mwc, "is_streamable_file", return_value=True):
            found = mwc._scan_dirs([archive])
        self.assertTrue(any(path.endswith("mix.flac") for path in found))
        self.assertFalse(any("Thank you" in path for path in found))


class PlayerEndpointTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.patch = mock.patch.object(mwc, "CONFIG_DIR", Path(self.tmp.name))
        self.patch.start()
        self.addCleanup(self.patch.stop)

    def test_tcp_port_is_used_when_the_unix_socket_file_is_missing(self):
        port = Path(self.tmp.name) / "mp_audio_player.port"
        port.write_text("43210", encoding="utf-8")
        real = hasattr

        def fake(obj, name):
            if obj is socket and name == "AF_UNIX":
                return True
            return real(obj, name)

        with mock.patch.object(mwc, "hasattr", fake):
            endpoints = mwc._player_endpoints()
        self.assertEqual([kind for kind, _addr in endpoints], ["tcp"])
        self.assertEqual(endpoints[0][1], ("127.0.0.1", 43210))


class QuietHelperTests(unittest.TestCase):
    def test_phone_poll_helpers_hide_their_consoles(self):
        source = (ROOT / "scripts" / "mix_web_companion.py").read_text(
            encoding="utf-8", errors="replace"
        )
        for name in ("def _decode_stream_window", "def _ffprobe_duration"):
            block = source.split(name, 1)[1].split("\ndef ", 1)[0]
            self.assertIn("_quiet_subprocess_kwargs()", block)
        player = (ROOT / "scripts" / "MP_Audio_Player.py").read_text(
            encoding="utf-8", errors="replace"
        )
        start = player.split("class PlayerIPCServer", 1)[1].split(
            "def _server_loop", 1
        )[0]
        self.assertIn('sys.platform != "win32"', start)
        daemon = player.split("def is_player_daemon_running", 1)[1].split(
            "\ndef ", 1
        )[0]
        self.assertNotIn('elif not hasattr(socket, "AF_UNIX")', daemon)
        self.assertIn("PORT_FILE.exists()", daemon)


if __name__ == "__main__":
    unittest.main()
