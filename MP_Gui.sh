#!/usr/bin/env bash
# ==============================================================================
# MP Mix Manager GUI
# Opens Mix Archive Manager inside the MP Liquid Player liquid-glass window.
# The same glass, bezel, opacity slider, and VTE terminal are used, and the
# window follows ~/.config/mix-manager/theme (the built-in themes).
#
# The shared theme file is set to Dynamic Liquid Glass [Rainbow Colours] on
# launch so the window matches that theme immediately. That also changes an
# already-open terminal manager, which uses the same file. Pass --keep-theme
# to leave it alone. Pass --theme NAME to write a different theme instead.
#
# Closing this window stops playback and closes the MP Liquid Visualizer,
# even when the Liquid Player window is still open.
#
#   MP_Gui.sh --help
#   MP_Gui.sh --keep-theme
#   MP_Gui.sh --theme NAME
#   MP_Gui.sh --no-visualizer
# ==============================================================================

# Help has to win before theme writes, the tray, and the Liquid Glass host.
# Sourced helpers keep their own arguments; only a direct launch prints this.
case "$0" in
    *MP_Gui.sh|*MP_Gui)
        for _arg in "$@"; do
            case "$_arg" in
                -h|--help)
                    cat <<'EOF'
MP Mix Manager GUI

Usage: MP_Gui.sh [--keep-theme] [--theme NAME] [--no-visualizer]

  --keep-theme       Leave ~/.config/mix-manager/theme unchanged
  --theme NAME       Write NAME as the shared theme, then open the window
  --no-visualizer    Do not start the background visualizer
  -h, --help         Show this help and exit
EOF
                    exit 0
                    ;;
            esac
        done
        ;;
esac

_RESOLVED_SRC="${BASH_SOURCE[0]}"
while [ -h "$_RESOLVED_SRC" ]; do
    _RESOLVED_DIR="$(cd -P "$(dirname "$_RESOLVED_SRC")" >/dev/null 2>&1 && pwd)"
    _RESOLVED_SRC="$(readlink "$_RESOLVED_SRC")"
    [[ $_RESOLVED_SRC != /* ]] && _RESOLVED_SRC="$_RESOLVED_DIR/$_RESOLVED_SRC"
done
BASE_DIR="$(cd -P "$(dirname "$_RESOLVED_SRC")" >/dev/null 2>&1 && pwd)"
[ ! -f "$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL.py" ] && [ ! -f "$BASE_DIR/MP_Audio_Player_Liquid_Glass.py" ] && [ ! -f "$BASE_DIR/Mix_Archive_Manager.sh" ] && BASE_DIR="$(dirname "$BASE_DIR")"
unset _RESOLVED_SRC _RESOLVED_DIR

CONFIG_FILE="$HOME/.config/mix-manager/config.env"
[ ! -f "$CONFIG_FILE" ] && CONFIG_FILE="$BASE_DIR/config.env"

# The setup prompt and the Settings menu can turn off the background MP
# Visualizer for both MP Gui and the Liquid Player. Unset/unknown keeps the
# historical default (enabled), so a machine without the key behaves as before.
_mp_visualizer_companion_enabled() {
    local value="${MP_VISUALIZER_COMPANION_ENABLED:-}"
    if [ -z "$value" ] && [ -f "$CONFIG_FILE" ]; then
        value="$(grep -E '^MP_VISUALIZER_COMPANION_ENABLED=' "$CONFIG_FILE" 2>/dev/null \
            | tail -n 1 | cut -d'=' -f2- | tr -d '"'\'' ' | tr '[:upper:]' '[:lower:]')"
    fi
    case "$value" in
        0|no|false|off|disabled|none) return 1 ;;
    esac
    return 0
}

# Raspberry Pi / low-power ARM detection and defaults. See
# scripts/lib/mp_pi_detect.sh for what these helpers decide.
_PI_LIB="$BASE_DIR/scripts/lib/mp_pi_detect.sh"
[ ! -f "$_PI_LIB" ] && _PI_LIB="$(dirname "$BASE_DIR")/scripts/lib/mp_pi_detect.sh"
# shellcheck source=/dev/null
[ -f "$_PI_LIB" ] && . "$_PI_LIB"
if command -v mp_pi_apply_defaults >/dev/null 2>&1; then
    mp_pi_apply_defaults
fi

TARGET_PY=""
# Renderer backend for the standalone visualizer spawned below. macOS keeps
# "auto": the Metal/OpenGL host picks for itself and the visualizer probes.
BACKEND="auto"

# Same host order as scripts/launch_liquid_glass.sh. The Metal macOS file
# loads a device pointer and writes the manager to stdout; it does not open
# a window. OpenGL macOS is the host that draws this GUI.
if [ "$(uname -s)" = "Darwin" ]; then
    TARGET_PY="$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
    [ ! -f "$TARGET_PY" ] && TARGET_PY="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL_macOS.py"
    if [ ! -f "$TARGET_PY" ]; then
        if [ "$(uname -m)" != "arm64" ]; then
            echo "Error: MP Mix Manager GUI Liquid Glass Metal requires Apple Silicon (M1/M2/M3/M4+). Intel Macs are not supported." >&2
            exit 1
        fi
        TARGET_PY="$BASE_DIR/MP_Audio_Player_Liquid_Glass_macOS.py"
        [ ! -f "$TARGET_PY" ] && TARGET_PY="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_macOS.py"
    fi
fi

if [ -z "$TARGET_PY" ]; then
    BACKEND="opengl"
    if [ -f "$CONFIG_FILE" ]; then
        VAL=$(grep -E "^LIQUID_GLASS_BACKEND=" "$CONFIG_FILE" 2>/dev/null | cut -d'=' -f2- | tr -d '"'\'' ')
        [ -n "$VAL" ] && BACKEND="$(echo "$VAL" | tr '[:upper:]' '[:lower:]')"
    fi
    # A Raspberry Pi has no NVIDIA device, and liquid_glass_vulkan.py refuses
    # every other GPU, so a `vulkan` config used to open a dead window. Fall
    # back to the OpenGL (Mesa V3D) host there.
    if command -v mp_renderer_backend >/dev/null 2>&1; then
        _RESOLVED_BACKEND="$(mp_renderer_backend "$BACKEND")"
        if [ "$_RESOLVED_BACKEND" != "$BACKEND" ]; then
            echo "MP Gui: $BACKEND is not supported on $(mp_pi_summary | cut -d'|' -f1 | sed 's/ *$//'); using OpenGL." >&2
        fi
        BACKEND="$_RESOLVED_BACKEND"
    fi
    if [ "$BACKEND" = "vulkan" ]; then
        TARGET_PY="$BASE_DIR/MP_Audio_Player_Liquid_Glass.py"
        [ ! -f "$TARGET_PY" ] && TARGET_PY="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass.py"
    fi

    if [ -z "$TARGET_PY" ] || [ ! -f "$TARGET_PY" ]; then
        TARGET_PY="$BASE_DIR/MP_Audio_Player_Liquid_Glass_OpenGL.py"
        [ ! -f "$TARGET_PY" ] && TARGET_PY="$BASE_DIR/scripts/MP_Audio_Player_Liquid_Glass_OpenGL.py"
    fi

    if [ ! -f "$TARGET_PY" ]; then
        TARGET_PY="$BASE_DIR/MP_Audio_Player_Liquid_Glass.py"
    fi
fi

if [ ! -f "$TARGET_PY" ] || [ ! -f "$BASE_DIR/Mix_Archive_Manager.sh" ]; then
    echo "Error: MP Mix Manager GUI could not find the Liquid Glass host or Mix_Archive_Manager.sh." >&2
    exit 1
fi

# Git Bash on Windows resolves python3 to the Microsoft Store alias, which
# prints "No installed Python found!" and never starts the window. The project
# venv and windows_find_python.cmd are the same search the .bat launchers use.
#
# On Linux and macOS the window needs PyGObject. Homebrew's python3 sits first
# on PATH but has no "gi", so preferring the name python3 made every MP Gui
# shortcut exit with "No module named 'gi'". mp_gui_python_bin picks the first
# interpreter that can actually import Gtk.
_mp_python() {
    if [ "$(uname -s 2>/dev/null)" = "Darwin" ] && [ -f "$BASE_DIR/scripts/ensure_mp_python_env.sh" ]; then
        bash "$BASE_DIR/scripts/ensure_mp_python_env.sh" && return 0
    fi
    local resolver="$BASE_DIR/scripts/resolve_mp_python.sh"
    if [ -f "$resolver" ]; then
        # shellcheck disable=SC1090
        source "$resolver"
        local resolved
        if resolved="$(mp_gui_python_bin 2>/dev/null)" && [ -n "$resolved" ]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    fi
    if [ -n "${MP_PYTHON:-}" ] && [ -x "${MP_PYTHON}" ]; then
        printf '%s\n' "$MP_PYTHON"
        return 0
    fi
    case "$(uname -s 2>/dev/null)" in
        MINGW*|MSYS*|CYGWIN*)
            local candidate="$BASE_DIR/venv/Scripts/python.exe"
            if [ -x "$candidate" ]; then
                printf '%s\n' "$candidate"
                return 0
            fi
            local finder="$BASE_DIR/scripts/windows_find_python.cmd"
            if [ -f "$finder" ] && command -v cmd.exe >/dev/null 2>&1; then
                local win_root="$BASE_DIR"
                if command -v cygpath >/dev/null 2>&1; then
                    win_root="$(cygpath -w "$BASE_DIR" 2>/dev/null | tr -d '\r')"
                fi
                local found
                found="$(MSYS_NO_PATHCONV=1 cmd.exe //d //c "call \"${win_root}\\scripts\\windows_find_python.cmd\"" 2>/dev/null | tr -d '\r' | head -n 1)"
                case "$found" in
                    *WindowsApps*) found="" ;;
                esac
                if [ -n "$found" ]; then
                    if command -v cygpath >/dev/null 2>&1; then
                        cygpath -u "$found"
                    else
                        printf '%s\n' "$found"
                    fi
                    return 0
                fi
            fi
            ;;
    esac
    local py=""
    if command -v python3 >/dev/null 2>&1; then
        py="$(command -v python3)"
    elif command -v python >/dev/null 2>&1; then
        py="$(command -v python)"
    fi
    case "$py" in
        *WindowsApps*) py="" ;;
    esac
    if [ -n "$py" ]; then
        printf '%s\n' "$py"
        return 0
    fi
    printf '%s\n' python3
}
MP_PY="$(_mp_python)"
export MP_PY

# Reset the shared equalizer on Linux asynchronously whenever MP Gui is opened directly.
if [ "$(uname -s 2>/dev/null)" = "Linux" ] && [ -f "$BASE_DIR/MP_Audio_Player.py" ]; then
    "$MP_PY" "$BASE_DIR/MP_Audio_Player.py" --reset-eq >/dev/null 2>&1 &
fi

KEEP_THEME=0
THEME_NAME=""
NO_VISUALIZER=0
NEW_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --keep-theme)
            KEEP_THEME=1
            shift
            ;;
        --no-visualizer)
            NO_VISUALIZER=1
            NEW_ARGS+=("$1")
            shift
            ;;
        --theme|-t)
            if [ $# -ge 2 ]; then
                THEME_NAME="$2"
                shift 2
            else
                shift
            fi
            ;;
        --theme=*)
            THEME_NAME="${1#--theme=}"
            shift
            ;;
        *)
            NEW_ARGS+=("$1")
            shift
            ;;
    esac
done

# Four MP Gui windows at most. The claim is atomic: two shortcuts pressed
# together cannot both take the last slot. Each launch opens another window
# until the fourth; only a fifth focuses a window that is already up.
_LIMIT_SH="$BASE_DIR/scripts/mp_instance_limit.sh"
if [ -f "$_LIMIT_SH" ]; then
    # shellcheck disable=SC1090
    source "$_LIMIT_SH"
    if ! mp_instance_claim gui; then
        case "$(uname -s 2>/dev/null)" in
            MINGW*|MSYS*|CYGWIN*)
                if [ -f "$BASE_DIR/scripts/mp_gui_focus_win.py" ]; then
                    "$MP_PY" "$BASE_DIR/scripts/mp_gui_focus_win.py" || true
                fi
                ;;
        esac
        if [ -f "$BASE_DIR/scripts/mp_gui_focus.sh" ]; then
            # shellcheck disable=SC1091
            source "$BASE_DIR/scripts/mp_gui_focus.sh"
            mp_gui_focus_if_open || true
        fi
        mp_instance_focus gui || true
        mp_instance_notify_limit gui
        exit 0
    fi
fi
unset _LIMIT_SH

if [ -f "$BASE_DIR/scripts/mp_gui_focus.sh" ]; then
    # shellcheck disable=SC1091
    source "$BASE_DIR/scripts/mp_gui_focus.sh"
    mp_gui_stop_windowless_hosts
fi

# One tray icon shared with the console manager and MP Liquid Player.
if [ -f "$BASE_DIR/scripts/mp_system_tray.sh" ]; then
    if command -v setsid >/dev/null 2>&1; then
        setsid bash "$BASE_DIR/scripts/mp_system_tray.sh" --ensure >/dev/null 2>&1 </dev/null &
    else
        nohup bash "$BASE_DIR/scripts/mp_system_tray.sh" --ensure >/dev/null 2>&1 </dev/null &
    fi
    disown 2>/dev/null || true
fi

mkdir -p "$HOME/.config/mix-manager" 2>/dev/null || true
if [ "$KEEP_THEME" -eq 0 ]; then
    # Preserve the shared theme selected by the CLI manager. Dynamic Liquid
    # Glass [Rainbow Colours] is the first-run default, while --theme stays
    # explicit.
    if [ -z "$THEME_NAME" ]; then
        THEME_NAME="$(tr -d ' \t\n\r' < "$HOME/.config/mix-manager/theme" 2>/dev/null)"
        [ -n "$THEME_NAME" ] || THEME_NAME="dynamic_rainbow_liquid_glass"
    fi
    printf '%s\n' "$THEME_NAME" > "$HOME/.config/mix-manager/theme"
fi

#if command -v wpctl >/dev/null 2>&1; then
#    wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 2>/dev/null || true
#    wpctl set-volume @DEFAULT_AUDIO_SINK@ 1.0 2>/dev/null || true
#if 

#if command -v pactl >/dev/null 2>&1; then
#    pactl set-sink-mute @DEFAULT_SINK@ 0 2>/dev/null || true
#    pactl set-sink-volume @DEFAULT_SINK@ 100% 2>/dev/null || true
#fi

("$MP_PY" - "$BASE_DIR" << 'PY' >/dev/null 2>&1 || true
import sys
from pathlib import Path
sys.path.insert(0, str(Path(sys.argv[1]) / "scripts"))
from desktop_launch_screen import reposition_off_hisense
reposition_off_hisense()
PY
) &

#
# Only a *companion* the GUI owns means one is already attached. The player's
# own companion, and a window the user opened with Z (MP_VISUALIZER_DETACHED=1),
# must not count: the first belongs behind a different window, and the second is
# a free window that sits on top of the menu. Counting either made MP Gui skip
# spawning its own companion, leaving the menu with no background window.
# The first MP Gui window plays Exit_MP_Video.mp4 once, before the glass and
# its companion visualizer, so the movie is the only thing on screen. It
# closes when the clip ends. A second, third, or fourth MP Gui never shows
# it. The host repeats the election for launch paths that skip this script;
# MP_GUI_INTRO_DONE tells that host this launch already had its movie.
if command -v mp_instance_is_first_gui >/dev/null 2>&1 && mp_instance_is_first_gui; then
    _mp_intro_sh="$BASE_DIR/scripts/display_loader_video.sh"
    if [ -f "$_mp_intro_sh" ]; then
        bash "$_mp_intro_sh" --intro || true
        export MP_GUI_INTRO_DONE=1
    fi
    unset _mp_intro_sh
fi

_mp_gui_vis_running() {
    "$MP_PY" - "$BASE_DIR" <<'PYVIS' >/dev/null 2>&1
import sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / "scripts"))
from liquid_player_visualizer import companion_visualizer_running
raise SystemExit(0 if companion_visualizer_running(True) else 1)
PYVIS
}
if [ "$NO_VISUALIZER" -eq 0 ] && _mp_visualizer_companion_enabled && ! _mp_gui_vis_running; then
    VIS_PY="$BASE_DIR/MP_Liquid_Visualizer.py"
    [ ! -f "$VIS_PY" ] && VIS_PY="$BASE_DIR/scripts/mp_liquid_visualizer_vulkan.py"
    if [ -f "$VIS_PY" ]; then
        # Mark it active before the child starts, so its first poll already
        # knows it belongs behind MP Gui instead of opening free-floating.
        "$MP_PY" - "$BASE_DIR" <<'PYVIS' >/dev/null 2>&1 || true
import sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root))
sys.path.insert(0, str(root / "scripts"))
try:
    from liquid_player_visualizer import mark_player_visualizer_attached
    mark_player_visualizer_attached()
except Exception:
    pass
PYVIS
        # The standalone visualizer picks its own renderer. Forward the
        # host backend we chose above so the window behind MP Gui uses the
        # same GPU path as the window in front of it.
        # MP_VISUALIZER_COMPANION makes it the owned companion, which stays
        # bonded behind MP Gui and cannot be detached. MP_VISUALIZER_MATCH_GUI
        # keeps it at the GUI's size.
        MP_VISUALIZER_COMPANION=1 MP_VISUALIZER_MATCH_GUI=1 \
            nohup "$MP_PY" "$VIS_PY" --preset random --backend "$BACKEND" >> "$HOME/.config/mix-manager/liquid_visualizer.log" 2>&1 &
    fi
fi

_VTE_BASE="${HOME}/.local/lib/mp-liquid-glass"
if [ -f "$_VTE_BASE/girepository-1.0/Vte-2.91.typelib" ]; then
    export LD_LIBRARY_PATH="${_VTE_BASE}/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export GI_TYPELIB_PATH="${_VTE_BASE}/girepository-1.0${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}"
fi
cd "$BASE_DIR" || exit 1
exec "$MP_PY" "$TARGET_PY" --manager "${NEW_ARGS[@]}"
