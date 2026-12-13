"""A finished SOF encode counts as success, on macOS and on Windows.

The batch status used to stay at 1 after ffmpeg returned 0, so both platforms
printed "did not complete" and never published the staged file. Windows cover
paths were also fed to `eval echo`, which deleted every backslash.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOF_COPIES = (
    ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
    ROOT / "scripts" / "Make_SOF_FLAC_CONVERSION.sh",
)
CONVERT_COPIES = (
    ROOT / "scripts" / "convert_audio_format.sh",
    ROOT / "scripts" / "convert_audio_format.sh",
)


def _bash() -> str:
    override = os.environ.get("MP_TEST_BASH", "").strip()
    if override:
        return override
    found = shutil.which("bash")
    if found:
        low = found.lower()
        if "windowsapps" not in low and not low.endswith("\\system32\\bash.exe"):
            return found
    for candidate in (
        Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Git" / "bin" / "bash.exe",
        Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "Git" / "bin" / "bash.exe",
        Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "Git" / "bin" / "bash.exe",
        Path(r"C:\msys64\usr\bin\bash.exe"),
        Path("/opt/homebrew/bin/bash"),
        Path("/usr/local/bin/bash"),
        Path("/bin/bash"),
    ):
        if candidate.is_file():
            return str(candidate)
    return "bash"


BASH = _bash()

# The sourced script turns set -e on. Assertions run after set +e, and each
# status is captured on the same line as the call.
_STATUS_SCRIPT = r"""
source "$1" >/dev/null
set +e
sob_batch_failed 0 1 0; printf 'produced:%s\n' $?
sob_batch_failed 1 1 0; printf 'badstatus:%s\n' $?
sob_batch_failed 0 0 0; printf 'empty:%s\n' $?
sob_batch_failed 0 0 1; printf 'skipped:%s\n' $?
got="$(_sob_normalize_dropped_path "$COVER_WIN" || true)"
printf 'win:%s\n' "$got"
got="$(_sob_normalize_dropped_path "$COVER_QUOTED" || true)"
if [ -f "$got" ]; then printf 'quoted:found\n'; else printf 'quoted:missing:%s\n' "$got"; fi
d=$(mktemp -d)
printf x > "$d/My Cover (1).jpg"
got="$(_sob_normalize_dropped_path "$d/My\ Cover\ \(1\).jpg" || true)"
if [ "$got" = "$d/My Cover (1).jpg" ] && [ -f "$got" ]; then printf 'mac:ok\n'; else printf 'mac:fail:%s\n' "$got"; fi
rm -rf "$d"
got="$(_sob_normalize_dropped_path '~/Cover2.jpg' || true)"
if [ "$got" = "$HOME/Cover2.jpg" ]; then printf 'tilde:ok\n'; else printf 'tilde:fail:%s\n' "$got"; fi
got="$(_sob_normalize_dropped_path "$COVER_UNC" || true)"
printf 'unc:%s\n' "$got"
"""


class SofBatchPublishTests(unittest.TestCase):
    def test_both_copies_publish_a_finished_encode(self):
        for path in SOF_COPIES:
            text = path.read_text(encoding="utf-8")
            self.assertIn("\nconversion_status=0\n", text, path.name)
            self.assertIn("sob_batch_failed ", text, path.name)
            self.assertNotIn('$(eval echo', text, path.name)
            self.assertNotIn('eval echo "$', text, path.name)
            self.assertNotIn(
                "conversion_status -ne 0 ] || [ ${#group_produced[@]} -eq 0 ]",
                text,
                path.name,
            )

    def test_format_converter_does_not_eval_cover_paths(self):
        for path in CONVERT_COPIES:
            text = path.read_text(encoding="utf-8")
            self.assertIn("_sob_normalize_dropped_path", text, path.name)
            self.assertNotIn('$(eval echo', text, path.name)
            self.assertNotIn('eval echo "$', text, path.name)

    def test_syntax(self):
        for path in SOF_COPIES + CONVERT_COPIES:
            res = subprocess.run(
                [BASH, "-n", str(path)],
                capture_output=True, text=True, cwd=str(ROOT),
            )
            self.assertEqual(res.returncode, 0, f"{path.name}: {res.stderr}")

    def test_status_and_dropped_paths(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        cover = Path(tmp.name) / "Cover2.jpg"
        cover.write_bytes(b"jpg")
        env = os.environ.copy()
        env["MSYS_NO_PATHCONV"] = "1"
        env["COVER_WIN"] = r"B:\MIX_ARCHIVE\Cover2.jpg"
        env["COVER_QUOTED"] = '"' + str(cover) + '"'
        env["COVER_UNC"] = "\\\\server\\share\\Cover2.jpg"
        for path in SOF_COPIES:
            res = subprocess.run(
                [BASH, "--noprofile", "--norc", "-c", _STATUS_SCRIPT, "sof-batch", str(path)],
                capture_output=True, text=True, cwd=str(ROOT), env=env,
                timeout=60,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            out = res.stdout
            self.assertIn("produced:1\n", out, path.name)
            self.assertIn("badstatus:0\n", out, path.name)
            self.assertIn("empty:0\n", out, path.name)
            self.assertIn("skipped:1\n", out, path.name)
            self.assertIn("win:B:/MIX_ARCHIVE/Cover2.jpg\n", out, path.name)
            self.assertNotIn("B:MIX_ARCHIVECover2.jpg", out, path.name)
            self.assertIn("quoted:found\n", out, path.name)
            self.assertIn("mac:ok\n", out, path.name)
            self.assertIn("tilde:ok\n", out, path.name)
            self.assertIn("unc://server/share/Cover2.jpg\n", out, path.name)


if __name__ == "__main__":
    unittest.main()
