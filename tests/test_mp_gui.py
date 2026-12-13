"""MP Mix Manager GUI: Retro Linux Memories theme, menu option 36, and shutdown."""

import os
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

import liquid_visualizer_session as vis_session
from liquid_glass_metal import theme_rgb as metal_theme_rgb
from liquid_glass_opengl import theme_rgb as opengl_theme_rgb
from liquid_glass_vulkan import theme_rgb as vulkan_theme_rgb

CHARCOAL = ((45, 45, 45), (21, 83, 158), (26, 30, 33))
MANAGER_THEMES = (
    "stream_of_frequency",
    "dreamworlds",
    "sensorium",
    "dynamic_rainbow_liquid_glass",
    "dreamworlds_ultra",
    "cosmic_supernova",
    "retro_linux_memories",
    "retro_terminal",
    "solarized",
    "tokyo",
    "monokai",
    "emerald",
    "classic",
)


class TestCharcoalVaultTheme(unittest.TestCase):
    def test_glass_palettes_match_the_veracrypt_screenshot(self):
        for theme_rgb in (opengl_theme_rgb, vulkan_theme_rgb, metal_theme_rgb):
            self.assertEqual(theme_rgb("retro_linux_memories"), CHARCOAL)
            self.assertEqual(theme_rgb("Retro Linux Memories"), CHARCOAL)
            self.assertEqual(theme_rgb("veracrypt"), CHARCOAL)
            self.assertEqual(theme_rgb("charcoal_vault"), CHARCOAL)

    def test_builtin_manager_themes_resolve_to_their_own_glass(self):
        ultra = opengl_theme_rgb("dreamworlds_ultra")
        for name in MANAGER_THEMES:
            colors = opengl_theme_rgb(name)
            self.assertEqual(len(colors), 3)
            self.assertTrue(all(len(rgb) == 3 for rgb in colors))
            if name not in ("dreamworlds", "dreamworlds_ultra", "default"):
                self.assertNotEqual(colors, ultra, name)


class TestMpGuiHelp(unittest.TestCase):
    def test_help_prints_usage_and_does_not_open_the_host(self):
        bash = None
        for cand in (
            os.path.join(os.environ.get("ProgramFiles", ""), "Git", "bin", "bash.exe"),
            os.path.join(os.environ.get("ProgramFiles(x86)", ""), "Git", "bin", "bash.exe"),
            shutil.which("bash") or "",
        ):
            if cand and os.path.isfile(cand) and "WindowsApps" not in cand:
                bash = cand
                break
        self.assertIsNotNone(bash)
        tmp = tempfile.mkdtemp(prefix="mp_gui_help_")
        try:
            env = os.environ.copy()
            env["HOME"] = tmp
            env["USERPROFILE"] = tmp
            res = subprocess.run(
                [bash, str(ROOT / "scripts" / "MP_Gui.sh"), "--help"],
                cwd=str(ROOT),
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("Usage: MP_Gui.sh", res.stdout)
            self.assertIn("--keep-theme", res.stdout)
            self.assertIn("--no-visualizer", res.stdout)
            self.assertFalse((Path(tmp) / ".config" / "mix-manager" / "theme").exists())
            self.assertNotIn("Liquid Glass", res.stderr)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


class TestManagerMenu(unittest.TestCase):
    def test_option_36_launches_the_gui_without_moving_exit(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        self.assertIn(
            "36|MP Mix Manager GUI|(Liquid Glass • player UI • themes)",
            text,
        )
        self.assertLess(
            text.index('"MP|MP GUI Mix Manager|(Press G • Liquid Glass window)"'),
            text.index('"0|Desktop Shortcuts|'),
        )
        self.assertIn(
            'MP|"MP GUI Mix Manager (New)"*) launch_mp_gui_from_menu',
            text,
        )
        self.assertIn('36|mp-gui|gui|MP_Gui|g|G|"MP Mix Manager GUI"*) launch_mp_gui_from_menu', text)
        self.assertIn("launch_mp_gui_from_menu", text)
        self.assertIn('CURRENT_THEME="retro_linux_memories"', text)
        self.assertNotIn('CURRENT_THEME="charcoal_vault"', text)
        self.assertNotIn("23|Charcoal Vault", text)
        self.assertIn("MP_GUI_SESSION", text)
        self.assertIn("38|77|", text)
        self.assertNotIn("37|77|", text)
        self.assertNotIn("36|77|", text)
        self.assertIn("between 0 and 38", text)
        self.assertIn("37|TTY Desktop Switcher|(Text console • TTY audio mode)", text)
        self.assertIn(
            '"Linux TTY Desktop Switcher (MP Mix Manager TTY Audio Mode)"*) manage_linux_tty_desktop_switch',
            text,
        )

    def test_shell_parses(self):
        result = subprocess.run(
            ["bash", "-n", str(ROOT / "scripts" / "Mix_Archive_Manager.sh")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)


class TestGuiThemeKey(unittest.TestCase):
    def test_c_cycles_the_same_theme_list_as_the_player(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = text.index("cycle_menu_theme() {")
        end = text.index("_sync_btop_theme()", start)
        fn = text[start:end]
        self.assertIn("save_theme", fn)
        self.assertIn('cycle_menu_theme; typed_buffer=""', text)
        self.assertIn("[C] Theme", text)
        script = fn + """
save_theme() { printf '%s\\n' "$1"; }
CURRENT_THEME=retro_linux_memories
cycle_menu_theme
CURRENT_THEME=ara
cycle_menu_theme
CURRENT_THEME=dreamworlds
cycle_menu_theme
CURRENT_THEME=retro_terminal
cycle_menu_theme
"""
        result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout.splitlines(),
            [
                # the_whitest_white sits directly after retro_linux_memories
                # and before into_darkness_void_out in both the manager's and
                # the player's cycle list. An unknown name resets to the
                # rainbow default's neighbour, which is stream_of_frequency.
                "the_whitest_white",
                "stream_of_frequency",
                "dynamic_rainbow_liquid_glass",
                "sensorium",
            ],
        )

    def test_c_cycle_is_the_players_theme_order(self):
        """Both C keys must walk one list, or the two windows drift apart."""
        import MP_Audio_Player as player

        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = text.index("cycle_menu_theme() {")
        fn = text[start:text.index("_sync_btop_theme()", start)]
        listed = fn[fn.index("local -a _cycle=(") + len("local -a _cycle=("):]
        listed = listed[:listed.index(")")]
        manager_cycle = listed.split()
        self.assertEqual(manager_cycle, list(player.EqualizerVisualizer.THEMES))
        # Every theme on the cycle has a navigation-bar colour, through the
        # player's palette or its default fallback (Dreamworlds Ultra).
        for theme in manager_cycle:
            self.assertIn(theme, fn + text, theme)
            pal = player._THEME_PALETTES.get(theme, player._DEFAULT_PALETTE)
            self.assertTrue(pal.get("highlight"), theme)


class TestGuiLauncher(unittest.TestCase):
    def test_manager_sh_opens_the_cli(self):
        text = (ROOT / "scripts" / "manager.sh").read_text(encoding="utf-8")
        self.assertIn('exec bash "scripts/Mix_Archive_Manager.sh" "$@"', text)
        result = subprocess.run(
            ["bash", "-n", str(ROOT / "scripts" / "manager.sh")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_mp_gui_opens_full_screen(self):
        """MP Gui must maximise itself on both hosts before the child starts."""
        needle = 'if self.mode == "MANAGER":\n            self.toggle_maximize()'
        for host in ("MP_Audio_Player_Liquid_Glass.py",
                     "MP_Audio_Player_Liquid_Glass_OpenGL.py"):
            text = (ROOT / "scripts" / host).read_text(encoding="utf-8")
            self.assertGreaterEqual(text.count(needle), 2,
                                    f"{host} does not maximise MP Gui at both startup paths")

    def test_mp_gui_starts_the_manager_host(self):
        path = ROOT / "scripts" / "MP_Gui.sh"
        self.assertTrue(path.is_file())
        # Windows stat does not carry the Unix executable bit. bash still
        # runs the script; bash -n below is the check that matters here.
        if sys.platform != "win32":
            self.assertTrue(path.stat().st_mode & stat.S_IXUSR)
        text = path.read_text(encoding="utf-8")
        self.assertIn("--manager", text)
        self.assertIn("windows_find_python.cmd", text)
        self.assertIn('exec "$MP_PY"', text)
        self.assertNotIn("exec python3 ", text)
        self.assertIn('THEME_NAME="dynamic_rainbow_liquid_glass"', text)
        self.assertNotIn("charcoal_vault", text)
        self.assertIn("--keep-theme", text)
        self.assertIn("scripts/mp_gui_focus.sh", text)
        focus = (ROOT / "scripts" / "mp_gui_focus.sh").read_text(encoding="utf-8")
        self.assertIn('MP Mix Manager (Liquid Glass', focus)
        result = subprocess.run(["bash", "-n", str(path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_darwin_gui_prefers_the_opengl_window_host(self):
        text = (ROOT / "scripts" / "MP_Gui.sh").read_text(encoding="utf-8")
        darwin = text.index('uname -s)" = "Darwin"')
        opengl = text.index("MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py", darwin)
        metal = text.index("MP_Audio_Player_Liquid_Glass_macOS.py", opengl)
        self.assertLess(opengl, metal)
        self.assertIn("Intel Macs are not supported", text[darwin:metal + 200])
        self.assertNotIn("! command -v wmctrl", text)
        manager = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = manager.index("launch_mp_gui_from_menu() {")
        fn = manager[start:manager.index("\nlaunch_mp_liquid_visualizer()", start)]
        self.assertIn("mp_gui_focus_if_open", fn)
        self.assertNotIn("! command -v wmctrl", fn)
        opengl = (ROOT / "scripts" / "liquid_glass_opengl.py").read_text(encoding="utf-8")
        self.assertIn("def raise_macos_process", opengl)
        self.assertIn("def raise_macos_process_detached", opengl)
        opened = opengl[opengl.index("def open(self):"):opengl.index("def close(self):")]
        self.assertIn("raise_macos_process()", opened)
        self.assertIn("raise_macos_process_detached()", opened)
        self.assertIn("mp_gui_raise_host", fn)
        host = (ROOT / "scripts" / "MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py").read_text(encoding="utf-8")
        self.assertIn("raise_macos_process_detached()", host)

    def test_detached_raise_uses_a_fresh_interpreter(self):
        import liquid_glass_opengl as gl

        with patch.object(gl, "is_macos", return_value=True), patch.object(gl.subprocess, "Popen") as popen:
            gl.raise_macos_process_detached(42473)
        cmd = popen.call_args.args[0]
        self.assertEqual(cmd[0], sys.executable)
        self.assertEqual(cmd[1], "-c")
        self.assertIn("activateWithOptions:", cmd[2])
        self.assertEqual(cmd[3], "42473")
        self.assertTrue(popen.call_args.kwargs["start_new_session"])

    def test_hosts_stop_playback_and_the_visualizer_for_the_manager(self):
        """MP Gui closes the GUI's companion, not the player's.

        Both hosts share one visualizer process list. The GUI companion carries
        MP_VISUALIZER_MATCH_GUI=1, and passing ``for_gui=True`` is what keeps a
        GUI close from blanking the background behind an open Liquid Player.

        Every host now routes that decision through ``stop_companion_for_mode``
        so the companion is retired *before* the exit movie, not after it.
        """
        import liquid_visualizer_session as sess
        from unittest.mock import patch

        for name in (
            "MP_Audio_Player_Liquid_Glass_OpenGL.py",
            "MP_Audio_Player_Liquid_Glass.py",
            "MP_Audio_Player_Liquid_Glass_macOS.py",
            "MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py",
        ):
            text = (ROOT / "scripts" / name).read_text(encoding="utf-8")
            self.assertIn('os.environ["MP_GUI_SESSION"] = "1"', text)
            self.assertIn("stop_companion_for_mode(", text)

        with patch.object(sess, "stop_companion_playback") as playback, \
             patch.object(sess, "stop_companion_visualizer") as visualizer:
            sess.stop_companion_for_mode("MANAGER")
        playback.assert_called_once_with()
        visualizer.assert_called_once_with(for_gui=True)

        # A player close retires only the player's companion, and leaves
        # playback to the player daemon.
        with patch.object(sess, "stop_companion_playback") as playback, \
             patch.object(sess, "stop_companion_visualizer") as visualizer:
            sess.stop_companion_for_mode("NORMAL")
        playback.assert_not_called()
        visualizer.assert_called_once_with()

        # The tracklist viewer is not a player window: it must not close a
        # player's companion.
        with patch.object(sess, "stop_companion_playback") as playback, \
             patch.object(sess, "stop_companion_visualizer") as visualizer:
            sess.stop_companion_for_mode("TRACKLIST", player_gui=False)
        playback.assert_not_called()
        visualizer.assert_not_called()


class TestMpGuiFocusWithoutWmctrl(unittest.TestCase):
    def _run(self, body: str) -> subprocess.CompletedProcess:
        script = f"""
        set -e
        source "{ROOT / "scripts" / "mp_gui_focus.sh"}"
        {body}
        """
        return subprocess.run(["bash", "-c", script], capture_output=True, text=True, timeout=20)

    def test_metal_manager_is_not_an_open_window(self):
        res = self._run(r"""
        command() {
            if [ "$1" = "-v" ] && [ "$2" = "wmctrl" ]; then return 1; fi
            builtin command "$@"
        }
        pgrep() { printf '%s\n' "24253 python MP_Audio_Player_Liquid_Glass_macOS.py --manager"; return 0; }
        if mp_gui_focus_if_open; then echo OPEN; else echo CLOSED; fi
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), "CLOSED")

    def test_opengl_manager_counts_as_open_without_wmctrl(self):
        res = self._run(r"""
        command() {
            if [ "$1" = "-v" ] && [ "$2" = "wmctrl" ]; then return 1; fi
            builtin command "$@"
        }
        uname() { printf '%s\n' "Darwin"; }
        python3() { printf '%s\n' "$*" >> "$HOME/activated"; return 0; }
        export HOME="$(mktemp -d)"
        pgrep() { printf '%s\n' "77 python MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py --manager"; return 0; }
        if mp_gui_focus_if_open; then echo OPEN; else echo CLOSED; fi
        cat "$HOME/activated"
        rm -rf "$HOME"
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("OPEN", res.stdout)
        self.assertIn("77", res.stdout)

    def test_player_raise_skips_the_manager_and_activates_the_player(self):
        res = self._run(r"""
        uname() { printf '%s\n' "Darwin"; }
        python3() { printf '%s\n' "$*" >> "$HOME/activated"; return 0; }
        export HOME="$(mktemp -d)"
        pgrep() {
            printf '%s\n' "10 python MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py --manager"
            printf '%s\n' "11 python MP_Audio_Player_Liquid_Glass_macOS.py"
            printf '%s\n' "12 python MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
            return 0
        }
        if mp_player_raise_host; then echo RAISED; else echo MISSING; fi
        cat "$HOME/activated"
        rm -rf "$HOME"
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("RAISED", res.stdout)
        self.assertIn("12", res.stdout)
        self.assertNotIn("10", res.stdout)
        self.assertNotIn("11", res.stdout)

    def test_darwin_process_lines_use_fl_so_the_command_is_visible(self):
        res = self._run(r"""
        uname() { printf '%s\n' "Darwin"; }
        pgrep() { printf '%s\n' "$*"; }
        _mp_glass_process_lines
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("-fl", res.stdout)

    def test_wmctrl_match_focuses_and_does_not_need_a_process(self):
        res = self._run(r"""
        command() {
            if [ "$1" = "-v" ] && [ "$2" = "wmctrl" ]; then return 0; fi
            builtin command "$@"
        }
        wmctrl() {
            if [ "$1" = "-l" ]; then printf '%s\n' "0x1 0 host MP Mix Manager (Liquid Glass - OpenGL)"; return 0; fi
            if [ "$1" = "-a" ]; then printf '%s\n' "FOCUS:$2"; return 0; fi
            return 1
        }
        pgrep() { echo "pgrep should not run" >&2; return 99; }
        if mp_gui_focus_if_open; then echo OPEN; else echo CLOSED; fi
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("FOCUS:MP Mix Manager (Liquid Glass", res.stdout)
        self.assertIn("OPEN", res.stdout)

    def test_stop_windowless_kills_only_the_metal_host(self):
        res = self._run(r"""
        killed=""
        pkill() { return 0; }
        kill() { killed="$killed $1"; }
        pgrep() {
            printf '%s\n' "10 python MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py --manager"
            printf '%s\n' "11 python MP_Audio_Player_Liquid_Glass_macOS.py --manager"
            printf '%s\n' "12 python MP_Audio_Player_Liquid_Glass.py --manager"
            return 0
        }
        mp_gui_stop_windowless_hosts
        printf '%s\n' "$killed"
        """)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.split(), ["11"])

    def test_reposition_ignores_missing_wmctrl(self):
        import desktop_launch_screen as screen

        with patch.object(screen, "_wmctrl_windows", return_value=[]), \
             patch.object(screen.subprocess, "run", side_effect=FileNotFoundError("wmctrl")):
            screen.reposition_off_hisense()


class TestGuiDoesNotBlockLiquidPlayer(unittest.TestCase):
    def test_manager_host_is_not_counted_as_the_player(self):
        script = r"""
        set -e
        export HOME="$(mktemp -d)"
        eval "$(sed -n '/^_mp_liquid_glass_process_lines() {/,/^}/p' scripts/Mix_Archive_Manager.sh)"
        eval "$(sed -n '/^_liquid_glass_claim_launch() {/,/^}/p' scripts/Mix_Archive_Manager.sh)"
        eval "$(sed -n '/^_liquid_glass_release_launch() {/,/^}/p' scripts/Mix_Archive_Manager.sh)"
        pgrep() { printf '%s\n' "4242 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py --manager"; }
        if _liquid_glass_claim_launch; then echo GUI:YES; else echo GUI:NO; fi
        _liquid_glass_release_launch
        pgrep() { printf '%s\n' "5252 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py"; }
        if _liquid_glass_claim_launch; then echo ONE:YES; else echo ONE:NO; fi
        _liquid_glass_release_launch
        pgrep() {
            printf '%s\n' "6001 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py"
            printf '%s\n' "6002 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py"
            printf '%s\n' "6003 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py"
            printf '%s\n' "6004 python3 MP_Audio_Player_Liquid_Glass_OpenGL.py"
        }
        if _liquid_glass_claim_launch; then echo FOUR:YES; else echo FOUR:NO; fi
        rm -rf "$HOME"
        """
        res = subprocess.run(
            ["bash", "-c", script],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn("GUI:YES", res.stdout)
        # One player still leaves room for another window.
        self.assertIn("ONE:YES", res.stdout)
        # A fifth MP Liquid Player window is refused.
        self.assertIn("FOUR:NO", res.stdout)

    def test_gui_startup_does_not_open_the_player(self):
        script = r"""
        set -e
        export HOME="$(mktemp -d)"
        export MP_GUI_SESSION=1
        eval "$(sed -n '/^_open_startup_audio_windows() {/,/^}/p' scripts/Mix_Archive_Manager.sh)"
        launch_mp_audio_player_liquid_glass() { echo LAUNCH; }
        execute_startup_autoplay() { echo AUTOPLAY; }
        _open_startup_audio_windows
        rm -rf "$HOME"
        """
        res = subprocess.run(
            ["bash", "-c", script],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertNotIn("LAUNCH", res.stdout)
        self.assertNotIn("AUTOPLAY", res.stdout)

    def test_launchers_ignore_the_manager_host(self):
        for name in ("scripts/launch-liquid-glass", "scripts/launch_liquid_glass.sh"):
            text = (ROOT / name).read_text(encoding="utf-8")
            # The four-window cap replaces the old single-instance pgrep gate.
            self.assertIn("mp_instance_claim player", text)
            self.assertIn("mp_instance_notify_limit player", text)
            self.assertNotIn('pgrep -f "MP_Audio_Player_Liquid_Glass"', text)
            darwin = text.index('uname -s)" = "Darwin"')
            opengl = text.index("MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py", darwin)
            metal = text.index("MP_Audio_Player_Liquid_Glass_macOS.py", opengl)
            self.assertLess(opengl, metal)

    def test_g_on_the_menu_launches_mp_gui(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        start = text.index("CHAR:g|CHAR:G)")
        arm = text[start:text.index(";;", start)]
        self.assertIn("launch_mp_gui_from_menu", arm)
        self.assertIn("search_mode", arm)
        script = """
        launch_mp_gui_from_menu() { echo LAUNCH; }
        _find_menu_search_match() { echo "SEARCH:$1"; }
        _last_menu_frame=keep
        _MENU_FRAME_FRESH=1
        search_mode=0
        search_query=""
        key_action="CHAR:g"
        attempts=0
        while [ "$attempts" -lt 1 ]; do
            attempts=$((attempts + 1))
            case "$key_action" in
            __ARM__ ;;
            *) echo NOMATCH ;;
            esac
            echo FELL_LAUNCH
            break
        done
        echo "FRAME:$_last_menu_frame"
        search_mode=1
        key_action="CHAR:G"
        attempts=0
        while [ "$attempts" -lt 1 ]; do
            attempts=$((attempts + 1))
            case "$key_action" in
            __ARM__ ;;
            *) echo NOMATCH ;;
            esac
            echo FELL_SEARCH
            break
        done
        """.replace("__ARM__", arm)
        result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("LAUNCH", result.stdout)
        self.assertNotIn("FELL_LAUNCH", result.stdout)
        self.assertIn("FRAME:", result.stdout)
        self.assertNotIn("keep", result.stdout.split("FRAME:", 1)[-1].splitlines()[0])
        self.assertIn("SEARCH:G", result.stdout)
        self.assertNotIn("FELL_SEARCH", result.stdout)
        self.assertEqual(result.stdout.count("LAUNCH"), 1)

    def test_l_from_the_gui_opens_a_separate_player(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        self.assertIn('CHAR:l|CHAR:L)', text)
        self.assertIn("[lL]) launch_mp_audio_player_liquid_glass", text)
        self.assertIn('"${MP_GUI_SESSION:-0}" = "1"', text)
        self.assertIn("env -u MP_GUI_SESSION", text)


class TestGuiEscapeAndPlayerFocus(unittest.TestCase):
    def test_escape_on_the_main_menu_closes_only_the_gui(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        self.assertIn(
            'ESC) [ "${MP_GUI_SESSION:-0}" = "1" ] && exit_mix_manager ;;',
            text,
        )
        self.assertIn('0|[qQ]|[eE][xX][iI][tT]|ESC) return 0 ;;', text)
        self.assertIn('_menu_exit_hint="q or Esc to close"', text)
        script = r"""
        exit_mix_manager() { echo EXIT; }
        choice=ESC
        MP_GUI_SESSION=1
        case $choice in
        ESC) [ "${MP_GUI_SESSION:-0}" = "1" ] && exit_mix_manager ;;
        esac
        echo DONE
        MP_GUI_SESSION=0
        case $choice in
        ESC) [ "${MP_GUI_SESSION:-0}" = "1" ] && exit_mix_manager ;;
        esac
        echo STAY
        """
        result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["EXIT", "DONE", "STAY"])

    def test_gui_launch_gives_the_player_mouse_focus(self):
        text = (ROOT / "scripts" / "Mix_Archive_Manager.sh").read_text(encoding="utf-8")
        self.assertIn("MP_TAKE_MOUSE_FOCUS=1", text)
        self.assertIn("scripts/window_mouse_focus.py", text)
        start = text.index("# Inside MP Gui the manager is the VTE child.")
        block = text[start:text.index("launch_liquid_glass_from_menu()", start)]
        self.assertIn("MP_TAKE_MOUSE_FOCUS=1", block)
        self.assertIn("_focus_mp_liquid_player", block)
        focus = text[text.index("_focus_mp_liquid_player() {"):text.index("launch_mp_audio_player_liquid_glass() {")]
        self.assertIn("mp_player_raise_host", focus)
        self.assertIn('uname -s)" = "Darwin"', focus)
        self.assertNotIn("[ \"$_lg_focus_rc\" -eq 0 ] && break", text)
        for name in (
            "MP_Audio_Player_Liquid_Glass_OpenGL.py",
            "MP_Audio_Player_Liquid_Glass.py",
        ):
            host = (ROOT / "scripts" / name).read_text(encoding="utf-8")
            self.assertIn("MP_TAKE_MOUSE_FOCUS", host)
            self.assertIn("take_mouse_focus", host)
            self.assertIn("arm_escape_close", host)

    def test_mouse_focus_targets_the_player_and_warps_into_the_terminal(self):
        from unittest.mock import Mock

        import window_mouse_focus as focus

        rows = focus.parse_wmctrl_lp(
            "0x01000001  0 10 host MP Mix Manager (Liquid Glass - OpenGL)\n"
            "0x01000002  0 20 host MP Audio Player (Liquid Glass - OpenGL)\n"
            "0x01000003  0 20 host \n"
        )
        self.assertEqual(focus.choose_focus_target(rows), (0x01000002, 0x01000003))
        self.assertEqual(focus.choose_focus_target(rows[:1]), (0, 0))

        x11 = Mock()

        def fill(_display, _window, _root, _x, _y, width, height, _border, _depth):
            width._obj.value = 180
            height._obj.value = 90
            return 1

        x11.XGetGeometry.side_effect = fill
        self.assertTrue(focus.stack_and_point(x11, object(), 0x01000002, 0x01000003, warp=True))
        raised = [int(call.args[1].value) for call in x11.XRaiseWindow.call_args_list]
        self.assertEqual(raised, [0x01000002, 0x01000003])
        focused = int(x11.XSetInputFocus.call_args.args[1].value)
        self.assertEqual(focused, 0x01000003)
        warp = x11.XWarpPointer.call_args.args
        self.assertEqual(int(warp[2].value), 0x01000003)
        self.assertEqual((warp[7], warp[8]), (90, 45))


class TestGuiShutdown(unittest.TestCase):
    @patch("liquid_visualizer_session._signal_visualizer")
    @patch("liquid_visualizer_session._alive", return_value=False)
    @patch("liquid_visualizer_session.visualizer_pids", return_value=[4242])
    @patch("liquid_visualizer_session.other_liquid_player_running", return_value=True)
    def test_forced_close_stops_the_visualizer_while_another_host_is_open(self, _other, _pids, _alive, signal_vis):
        vis_session.stop_companion_visualizer(force=True)
        signal_vis.assert_called_once_with(4242, signal.SIGTERM)

    @patch("liquid_visualizer_session._signal_visualizer")
    @patch("liquid_visualizer_session._playback_engine_pids", return_value=[5150])
    @patch("liquid_visualizer_session._send_player_stop")
    @patch("liquid_visualizer_session._alive", return_value=False)
    def test_gui_close_stops_playback_engines(self, _alive, send_stop, _pids, signal_vis):
        vis_session.stop_companion_playback()
        send_stop.assert_called_once_with()
        signal_vis.assert_called_once_with(5150, signal.SIGTERM)


if __name__ == "__main__":
    unittest.main()
