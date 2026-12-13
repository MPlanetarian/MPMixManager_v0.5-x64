#!/usr/bin/env python3
"""Windows header rows for weather, planets, and audio latency."""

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


def _home():
    home = Path(tempfile.mkdtemp(prefix="mp-hdr-rows-"))
    env = os.environ.copy()
    env["HOME"] = str(home)
    env["XDG_CONFIG_HOME"] = str(home / ".config")
    env.pop("WT_SESSION", None)
    return env, home


def _bash(script, env):
    return subprocess.run(
        [BASH, "--noprofile", "--norc", "-c", script],
        cwd=str(ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


class WindowsHeaderRowsTest(unittest.TestCase):
    def test_short_windows_terminal_still_paints_weather_planets_and_latency(self):
        env, home = _home()
        proc = _bash(
            textwrap.dedent(
                r"""
                source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
                set_theme_colors retro_linux_memories
                _TERM_COLS=100
                _TERM_LINES=30
                MIX_ARCHIVE_CONFIGURED=true
                is_mix_archive_configured() { return 0; }
                _CACHED_WEATHER_DISPLAY="  Weather: Cloudy +6C (Swansea, UK)"
                _CACHED_PLANETS_DISPLAY="  Planets: Saturn"
                _CACHED_AUDIO_IFACE_DISPLAY=$'  Audio Interface: Realtek\n  Latency: 10.0ms (480 @ 48kHz)  Engine: WASAPI'
                _CACHED_ALARM_CLOCK_STATUS="  Morning Alarm Clock: Armed"
                WEATHER_ENABLED=true
                WEATHER_LOCATION="Swansea, UK"
                PLANETS_ENABLED=true
                render_main_header 96 >/dev/null
                printf '%b\n' "$_RENDERED_MAIN_HEADER"
                """
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = ANSI.sub("", proc.stdout.decode())
        self.assertIn("Weather:", visible)
        self.assertIn("Planets:", visible)
        self.assertIn("Latency:", visible)
        self.assertIn("Morning Alarm Clock:", visible)

    def test_loaded_weather_row_survives_startup(self):
        env, home = _home()
        cfg = home / ".config" / "mix-manager"
        cfg.mkdir(parents=True)
        (cfg / "header_cache.env").write_text(
            "_CACHED_WEATHER_DISPLAY=KEEPWEATHER\n_CACHED_PLANETS_DISPLAY=KEEPPLANETS\n"
            "_CACHED_AUDIO_IFACE_DISPLAY=KEEPAUDIO\n_CACHED_THEME=''\n",
            encoding="utf-8",
        )
        proc = _bash(
            textwrap.dedent(
                r"""
                source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
                printf '%s|%s|%s\n' "$_CACHED_WEATHER_DISPLAY" "$_CACHED_PLANETS_DISPLAY" "$_CACHED_AUDIO_IFACE_DISPLAY"
                """
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        self.assertEqual(
            proc.stdout.decode().strip(),
            "KEEPWEATHER|KEEPPLANETS|KEEPAUDIO",
        )

    def test_header_probes_use_the_manager_python_not_the_store_stub(self):
        env, home = _home()
        proc = _bash(
            textwrap.dedent(
                r"""
                source ./scripts/Mix_Archive_Manager.sh >/dev/null 2>&1 || true
                cat > "$HOME/fake-py" << 'EOF'
                #!/usr/bin/env bash
                case "$*" in
                  *get_planets.py*) printf '%s\n' '  Planets: Saturn from-real-python' ;;
                  *) printf '%s\n' 'Desk Speakers|8.0ms (480 @ 48kHz)|WASAPI' ;;
                esac
                EOF
                chmod +x "$HOME/fake-py"
                MP_PYTHON="$HOME/fake-py"
                MP_PY_BIN="$HOME/fake-py"
                _CACHED_AUDIO_IFACE_DISPLAY=""
                _LAST_AUDIO_IFACE_CHECK=0
                _CACHED_PLANETS_DISPLAY=""
                _LAST_PLANETS_CHECK=0
                PLANETS_ENABLED=true
                audio="$(get_active_audio_interface_display)"
                planets="$(get_planets_above_horizon)"
                printf '%s\n%s\n' "$audio" "$planets"
                """
            ),
            env,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
        visible = ANSI.sub("", proc.stdout.decode())
        self.assertIn("Desk Speakers", visible)
        self.assertIn("8.0ms", visible)
        self.assertIn("Saturn from-real-python", visible)
        self.assertNotIn("Python was not found", proc.stderr.decode())

    def test_weather_url_has_no_space_when_python_is_a_stub(self):
        env, home = _home()
        cache = ROOT / "assets" / "weather_cache.txt"
        if cache.exists():
            cache.unlink()
        try:
            proc = _bash(
                textwrap.dedent(
                    r"""
                    if command -v cygpath >/dev/null 2>&1; then
                      HOME="$(cygpath -u "$HOME")"
                      export HOME
                    fi
                    mkdir -p "$HOME"
                    cat > "$HOME/stub-py" << 'EOF'
                    #!/usr/bin/env bash
                    echo "Python was not found" >&2
                    exit 49
                    EOF
                    cat > "$HOME/curl" << 'EOF'
                    #!/usr/bin/env bash
                    printf '%s\n' "$*" > "$HOME/curl.args"
                    printf '%s\n' 'Sunny +6C'
                    EOF
                    chmod +x "$HOME/stub-py" "$HOME/curl"
                    export PATH="$HOME:$PATH"
                    export MP_PYTHON="$HOME/stub-py"
                    export WEATHER_ENABLED=true
                    export WEATHER_LOCATION="Swansea, UK"
                    bash ./scripts/get_weather.sh get
                    printf '\n---ARGS---\n'
                    cat "$HOME/curl.args"
                    """
                ),
                env,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr.decode()[-2000:])
            text = proc.stdout.decode()
            self.assertIn("Sunny +6C", text)
            args = text.split("---ARGS---", 1)[-1]
            self.assertNotIn("Swansea, UK", args)
            self.assertIn("Swansea%2C+UK", args)
        finally:
            if cache.exists():
                cache.unlink()


if __name__ == "__main__":
    unittest.main()
