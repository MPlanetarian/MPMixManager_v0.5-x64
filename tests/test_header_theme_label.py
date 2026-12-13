#!/usr/bin/env python3
"""The main header names the active theme after the version parenthesis."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.mp_test_bash import BASH

ROOT = Path(__file__).resolve().parent.parent
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")


def _visible(text: str) -> str:
    return ANSI.sub("", text)


def _env() -> dict:
    env = os.environ.copy()
    home = tempfile.mkdtemp(prefix="mp-theme-hdr-")
    env["HOME"] = home
    env["XDG_CONFIG_HOME"] = str(Path(home) / ".config")
    for key in (
        "MP_GUI_SESSION",
        "MP_TTY_KIOSK",
        "MP_HEADER_CLI_MODE",
        "MP_MIX_MANAGER_TTY_MODE",
        "WT_SESSION",
    ):
        env.pop(key, None)
    return env


def _render(theme: str, width: int = 116, cycle: bool = False, env: dict | None = None) -> str:
    step = "cycle_menu_theme" if cycle else ":"
    script = f"""
    source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
    set_theme_colors {theme}
    {step}
    _TERM_COLS=160
    _TERM_LINES=40
    MIX_ARCHIVE_CONFIGURED=true
    is_mix_archive_configured() {{ return 0; }}
    get_manager_uptime() {{ _MANAGER_UPTIME_LINE="  Uptime: 1h"; }}
    _s4_hardware_connected() {{ return 1; }}
    render_main_header {width} >/dev/null
    printf '%b\\n' "$_RENDERED_MAIN_HEADER"
    """
    proc = subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", script],
        cwd=str(ROOT),
        env=env or _env(),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if proc.returncode != 0:
        raise AssertionError(proc.stderr.decode("utf-8", "replace")[-2000:])
    return _visible(proc.stdout.decode("utf-8", "replace"))


def _title(visible: str) -> str:
    return next(line for line in visible.splitlines() if "MP Mix Archive Manager" in line)


class HeaderThemeLabelTest(unittest.TestCase):
    def test_title_names_the_active_theme_after_the_version(self):
        title = _title(_render("retro_linux_memories"))
        self.assertIn(") - Retro Linux Memories", title)
        self.assertTrue(title.endswith("│"), title)
        self.assertEqual(len(title), 118, title)

    def test_cli_mode_stays_on_the_title_line(self):
        env = _env()
        env["MP_HEADER_CLI_MODE"] = "cli"
        title = _title(_render("retro_linux_memories", env=env))
        self.assertIn(") - Retro Linux Memories", title)
        self.assertIn("CLI Mode", title)
        self.assertNotIn("TTY CLI Mode", title)
        self.assertEqual(len(title), 118, title)
        env["MP_HEADER_CLI_MODE"] = "tty"
        tty = _title(_render("retro_linux_memories", env=env))
        self.assertIn("TTY CLI Mode", tty)
        self.assertEqual(len(tty), 118, tty)

    def test_pressing_c_changes_the_label(self):
        before = _title(_render("sensorium"))
        after = _title(_render("sensorium", cycle=True))
        self.assertIn(") - Sensorium Interface", before)
        self.assertIn("MPlanetarians Sensorium Interface", after)
        self.assertNotIn(") - Sensorium Interface", after)

    def test_dreamworlds_is_not_labelled_ultra(self):
        dream = _title(_render("dreamworlds"))
        ultra = _title(_render("dreamworlds_ultra"))
        self.assertIn(") - MPlanetarian Dreamworlds", dream)
        self.assertIn(") - Dreamworlds Ultra", ultra)
        self.assertNotIn("Dreamworlds Ultra", dream)

    def test_retired_aliases_use_the_surviving_label(self):
        # Dracula, Nord and Cyberpunk were removed. A stale setting that still
        # names them must render the theme it now resolves to, with no blank
        # suffix or leftover label.
        self.assertIn(") - Dynamic Liquid Glass [Rainbow Colours]",
                      _title(_render("dracula")))
        self.assertIn(") - Dynamic Liquid Glass [Rainbow Colours]",
                      _title(_render("nord")))
        self.assertIn(") - Dynamic Liquid Glass [Rainbow Colours]",
                      _title(_render("cyberpunk")))

    def test_long_name_stays_inside_a_narrow_panel(self):
        title = _title(_render("dynamic_rainbow_liquid_glass", width=86))
        self.assertEqual(len(title), 88, title)
        self.assertTrue(title.endswith("│"), title)
        self.assertIn(") - ", title)
        self.assertNotIn("Dynamic Liquid Glass [Rainbow Colours]", title)
        wide = _title(_render("dynamic_rainbow_liquid_glass", width=116))
        self.assertIn(") - Dynamic Liquid Glass [Rainbow Colours]", wide)
        self.assertEqual(len(wide), 118, wide)

    def test_apple_classic_keeps_the_theme_name(self):
        title = _title(_render("apple_macos_x_classic"))
        self.assertIn(") - Apple MacOS X Classic Liquid Glass (M)", title)
        self.assertEqual(len(title), 118, title)


if __name__ == "__main__":
    unittest.main()
