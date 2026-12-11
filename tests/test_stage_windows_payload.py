#!/usr/bin/env python3
"""The Windows MSI payload is a product, not a copy of the development tree."""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import stage_windows_payload as stage  # noqa: E402


class PayloadExclusions(unittest.TestCase):
    def test_runtime_config_and_backups_are_not_shipped(self):
        for name in (
            "config.env",
            "config.env.bak-20261207",
            "mixer_settings.py.bak",
            "notes.orig",
            "patch.rej",
            "build.log",
            "DELETE",
            "nodeids",
        ):
            self.assertFalse(stage.is_payload_root_file(name), name)

    def test_the_product_files_are_shipped(self):
        for name in (
            "config.env.example",
            "Mix_Archive_Manager.sh",
            "manager.ps1",
            "README.md",
        ):
            self.assertTrue(stage.is_payload_root_file(name), name)

    def test_dev_trees_are_not_copied_whole(self):
        self.assertNotIn("tests", stage.WHOLE_DIRS)
        self.assertNotIn(".pytest_cache", stage.WHOLE_DIRS)
        self.assertNotIn(".vscode", stage.WHOLE_DIRS)
        self.assertIn("config.env", stage.ROOT_SKIP_NAMES)

    def test_x86_msi_drops_the_x64_launcher(self):
        build = (ROOT / "scripts" / "build_windows_msi.sh").read_text(encoding="utf-8")
        branch = build.split('if [ "$ARCH" = "x86" ]; then', 1)[1].split("\n    fi", 1)[0]
        self.assertIn('rm -f "$STAGE/manager.exe" "$STAGE/MP_Mix_Manager.exe"', branch)
        wxs = (ROOT / "scripts" / "wix" / "Product.wxs").read_text(encoding="utf-8")
        self.assertIn('Target="[INSTALLFOLDER]manager.bat"', wxs)
        self.assertIn("user-scope winget install", wxs)
        rc = (ROOT / "scripts" / "windows_launcher.rc").read_text(encoding="utf-8")
        self.assertIn("FILEVERSION     0,5,5,0", rc)
        self.assertIn("PRODUCTVERSION  0,5,5,0", rc)
        self.assertNotIn("0,5,4,0", rc)


if __name__ == "__main__":
    unittest.main()
