#!/usr/bin/env python3
"""MP_Liquid_Visualizer — Native Vulkan 3D Audio-Reactive Visualizer Engine."""
from __future__ import annotations
import shutil, argparse, ctypes, json, math, os, platform, random, signal, socket, subprocess, sys, time, zlib
from ctypes import (CFUNCTYPE, POINTER, Structure, addressof, byref, c_char, c_char_p, c_double,
                    c_float, c_int, c_int32, c_size_t, c_uint8, c_uint32, c_uint64, c_void_p, cast, memmove, sizeof, string_at)
from ctypes.util import find_library
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple, Union

# Raspberry Pi / low-power ARM tuning. Stdlib-only and cheap to import.
try:
    import mp_raspberry_pi
except ImportError:
    from scripts import mp_raspberry_pi  # type: ignore

try:
    from desktop_launch_screen import (
        fit_square_on_main,
        place_on_main_screen,
        window_launch_origin,
    )
except ImportError:
    from scripts.desktop_launch_screen import (
        fit_square_on_main,
        place_on_main_screen,
        window_launch_origin,
    )
try:
    from visualizer_monitor_span import (
        ROLE_SPAWNED,
        SPAN_FULLSCREEN_DELAY,
        MonitorSpanMixin,
        SPAN_LOG_FILE,
        SPAN_SESSION_FILE,
        clear_span_session,
        monitor_rects,
        parse_span_bounds,
        pid_alive,
        read_span_session,
        span_log,
        span_preset_plan,
        visualizer_entry_path,
        write_span_session,
    )
except ImportError:
    from scripts.visualizer_monitor_span import (
        ROLE_SPAWNED,
        SPAN_FULLSCREEN_DELAY,
        MonitorSpanMixin,
        SPAN_LOG_FILE,
        SPAN_SESSION_FILE,
        clear_span_session,
        monitor_rects,
        parse_span_bounds,
        pid_alive,
        read_span_session,
        span_log,
        span_preset_plan,
        visualizer_entry_path,
        write_span_session,
    )

try:
    from visualizer_random_mode import (
        RANDOM_PRESET_INTERVAL,
        RandomPresetMixin,
        pick_random_preset,
    )
except ImportError:
    from scripts.visualizer_random_mode import (
        RANDOM_PRESET_INTERVAL,
        RandomPresetMixin,
        pick_random_preset,
    )

try:
    from visualizer_window_shape import (
        DEFAULT_CORNER_RADIUS, RoundedWindowShaper, window_corners_enabled,
    )
except ImportError:
    from scripts.visualizer_window_shape import (
        DEFAULT_CORNER_RADIUS, RoundedWindowShaper, window_corners_enabled,
    )

try:
    from visualizer_player_bond import PlayerBondMixin
except ImportError:
    from scripts.visualizer_player_bond import PlayerBondMixin

try:
    from visualizer_z_cycle import (
        WINDOW_MODE_DEFAULT,
        WINDOW_MODE_FULLSCREEN,
        WINDOW_MODE_HALF,
        ZWindowCycleMixin,
    )
except ImportError:
    from scripts.visualizer_z_cycle import (
        WINDOW_MODE_DEFAULT,
        WINDOW_MODE_FULLSCREEN,
        WINDOW_MODE_HALF,
        ZWindowCycleMixin,
    )

ROOT = Path(__file__).resolve().parent.parent
if not (ROOT / "shaders").is_dir() and (Path(__file__).resolve().parent / "shaders").is_dir():
    ROOT = Path(__file__).resolve().parent

SHADER_DIR, ASSETS_DIR, COVERS_DIR = ROOT / "shaders", ROOT / "assets", ROOT / "COVERS"
CONFIG_DIR = Path.home() / ".config" / "mix-manager"
WINDOW_WIDTH = WINDOW_HEIGHT = 700
RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT = 1920, 1080
FOUR_K_MIN_WIDTH, FOUR_K_MIN_HEIGHT = 3840, 2160
MIN_WINDOW_SIDE = 64
# Screensaver resolution policy. Each screen is filled, but its render target
# is capped so a 4K panel is not driven at native 4K. Screens that can do
# 1920x1200 use that (its 16:10 shape matches most workstation panels); every
# other screen falls back to 1920x1080.
SAVER_MAX_WIDTH, SAVER_MAX_HEIGHT = 1920, 1200
SAVER_FALLBACK_WIDTH, SAVER_FALLBACK_HEIGHT = 1920, 1080
# The screen saver is a background effect on a machine that may be running
# something else, so it renders 80% of the capped area: one fifth of the pixels
# are simply not shaded. The river is a soft gradient, so the reduction is
# invisible at viewing distance and saves a measurable amount of GPU time.
SAVER_PIXEL_SCALE = 0.80
# The pair the screen saver cycles by default, in order.
DEFAULT_SAVER_POOL = (
    "stream_of_frequency_dynamic_waves",
    "stream_of_frequency_dynamic_waves_p2",
)
SAVER_FULLSCREEN_DELAY = 0.35
# Z cycles the window through these modes: default -> fullscreen -> half ->
# default. The constants and the cycle itself live in visualizer_z_cycle so
# the Vulkan, Metal and OpenGL backends cannot drift apart; they are imported
# above and re-exported here for the existing callers.

_BC = os.environ.get("MP_BANDCAMP_URL", "https://mplanetarian.bandcamp.com")

# Reference material (cover art and the video clips behind each preset) used to
# be pinned to one machine: the developer home and three /run/media drives.
# On any other install every extra cover silently failed to load. The
# environment variables let a user point at their own reference folder, and
# Path.home() means the fallbacks below are at least *their* home.
_HOME = Path.home()
_REF = Path(os.environ.get("MP_VISUALIZER_REF_DIR", "")
            or (_HOME / "MPlanetarian"))
_GAMES = Path(os.environ.get("MP_VISUALIZER_COVERS_DIR", "")
              or (_HOME / "MPlanetarian Bandcamp Covers"))
_WDB = _GAMES

# The two Stream of Frequency — Dynamic Waves presets. The shader dispatches on
# these ids, so they are defined here rather than written as bare numbers.
STREAM_WAVES_HORIZONTAL_ID = 11
STREAM_WAVES_VERTICAL_ID = 12


def _mk_preset(pid: int, key: str, name: str, album: str, c_asset: str, c_cov: str, extra: Optional[Path] = None,
               vid: Optional[str] = None, url: str = _BC, aliases: Tuple[str, ...] = ()) -> Dict[str, Any]:
    cover_paths = [ASSETS_DIR / c_asset, COVERS_DIR / c_cov] + ([extra] if extra else [])
    # A preset must never brick its backend because one artwork file is absent.
    fallback = ASSETS_DIR / "mp_liquid_glass_icon.png"
    if fallback.is_file():
        cover_paths.append(fallback)
    p: Dict[str, Any] = {
        "id": pid, "key": key, "name": name, "album": album, "bandcamp_url": url,
        "cover_paths": cover_paths,
        "_aliases": aliases,
    }
    if vid:
        p["video_path"], p["mplanetarian_video"] = _REF / vid, vid
    return p

VISUALIZER_PRESETS: List[Dict[str, Any]] = [
    _mk_preset(0, "cosmic_dreamworlds_liquid", "Cosmic Dreamworlds (Liquid)", "MPlanetarian - Cosmic Dreamworlds [Deluxe Edition]",
               "cosmic_dreamworlds_cover.jpg", "Cosmic_Dreamworlds_Liquid_Preset.png", url=f"{_BC}/album/mplanetarian-cosmic-dreamworlds-deluxe-edition"),
    _mk_preset(1, "orbital_void_reflux", "Orbital Void Reflux", "MPlanetarian - Orbital Void Reflux",
               "orbital_void_reflux_cover.png", "Orbital_Void_Reflux_Preset.png", _HOME / "Desktop/Cover_WMI_V2.png"),
    _mk_preset(2, "dreamworlds_ultra_mplanetarian", "Dreamworlds Ultra (MPlanetarian Biomech)", "MPlanetarian - Dreamworlds Ultra (MPlanetarian Edition)",
               "dreamworlds_ultra_mplanetarian_cover.png", "Dreamworlds_Ultra_MPlanetarian_Preset.png", _HOME / "Documents/Dreamworlds_Ultra_7.2.11_Theme/Start_Menu_Icon.png"),
    _mk_preset(3, "infinite_complexity", "Infinite Complexity", "MPlanetarian - Infinite Complexity",
               "infinite_complexity_cover.png", "Infinite_Complexity_Preset.png", _GAMES / "Cover_v4.png"),
    _mk_preset(4, "sensorium_interface", "Sensorium Interface", "MPlanetarian - Sensorium Interface",
               "sensorium_interface_cover.png", "Sensorium_Interface_Preset.png", _GAMES / "Sensorium_Interface.jpeg",
               aliases=("sensorium", "sensorium interface", "sensorium_interface", "earth_flipper", "earth flipper", "flipper", "yaporigami", "mplanetarian earth flipper")),
    _mk_preset(5, "stream_of_frequency", "Stream of Frequency", "MPlanetarian - Stream of Frequency",
               "infinite_complexity_stream037_cover.jpg", "Infinite_Complexity_Stream037_Preset.jpg",
               _WDB / "2026-05-21_MPlanetarian - Stream of Frequency 037 (Who am I- - Episode 005).jpg",
               vid="20260212 - XI-N： BIFURCATION (2026) [NMxVKbM8hU8].mkv",
               aliases=("stream_of_frequency", "stream of frequency", "stream", "frequency", "sof",
                        "stream of frequency preset", "infinite_complexity_stream037", "bifurcation",
                        "xi-n", "stream 037")),
    _mk_preset(6, "beyond_dimensions", "Beyond Dimensions", "MPlanetarian - Beyond Dimensions",
               "beyond_dimensions_cover.png", "Beyond_Dimensions_Preset.png", _WDB / "Cotangent Dimensions (In Progress) [album].png",
               vid="20231129 - BEYOND BASEL 2023： MPLANETARIAN [IoEpQ09v2l4].mkv",
               aliases=("beyond dimensions", "beyond_dimensions", "beyond", "dimensions", "cotangent", "cotangent dimensions", "beyond basel", "beyond_basel")),
    _mk_preset(7, "particle_accelerator", "Particle Accelerator", "MPlanetarian - Particle Accelerator",
               "particle_accelerator_cover.png", "Particle_Accelerator_Preset.png", _WDB / "Vortex Sync (Mateh's Version) [track].png",
               vid="20191112 - TOROID (feat. Yaporigami) [_2vtEhBzPsE].mkv",
               aliases=("particle accelerator", "particle_accelerator", "particle", "accelerator", "toroid", "vortex sync", "vortex_sync", "collider")),
    _mk_preset(8, "cosmic_universe", "Cosmic Universe", "MPlanetarian - Cosmic Universe",
               "cosmic_universe_cover.png", "Cosmic_Universe_Preset.png", _WDB / "The Cosmological Horizon (2026 Remaster) [track].png",
               vid="20120811 - Constellation (2012) [ISIu20AePHw].mkv",
               aliases=("cosmic universe", "cosmic_universe", "cosmic", "universe", "constellation", "the cosmological horizon", "cosmological horizon", "horizon")),
    _mk_preset(9, "resonant_fluid_dynamics", "Resonant Fluid Dynamics", "MPlanetarian - Resonant Fluid Dynamics",
               "resonant_fluid_dynamics_cover.png", "Resonant_Fluid_Dynamics_Preset.png", _HOME / "Documents/Resonant Fluid Dynamics.png",
               vid="20230607 - Yaporigami - Earth Flipper (2022) [KE8zIfDsloA].mkv",
               aliases=("resonant fluid dynamics", "resonant_fluid_dynamics", "resonant", "fluid dynamics", "fluid_dynamics", "earth flipper", "earth_flipper", "10", "yaporigami", "mplanetarian earth flipper")),
    _mk_preset(10, "dreamworlds_chromatic_storm", "Dreamworlds (Chromatic Storm)", "MPlanetarian - Dreamworlds [Chromatic Storm Edition]",
               "dreamworlds_chromatic_storm_cover.png", "Dreamworlds_Chromatic_Storm_Preset.png",
               _HOME / "Pictures/MPlanetarian_Dreamworlds_Lockscreen.png",
               vid="20260212 - XI-N： BIFURCATION (2026) [NMxVKbM8hU8].mkv",
               aliases=("chromatic storm", "chromatic_storm", "dreamworlds chromatic storm", "dreamworlds_chromatic_storm",
                        "storm", "chromatic", "dreamworlds storm", "dreamworlds lockscreen", "lockscreen", "11")),
    # The Dynamic Waves pair closes the library on purpose: the shader branches
    # on id > 10.5 / < 11.5, and the saver pools name them directly.
    _mk_preset(STREAM_WAVES_HORIZONTAL_ID, "stream_of_frequency_dynamic_waves",
               "Stream of Frequency — Dynamic Waves",
               "MPlanetarian - Stream of Frequency [Dynamic Waves]",
               "infinite_complexity_stream037_cover.jpg", "Infinite_Complexity_Stream037_Preset.jpg",
               _WDB / "2026-05-21_MPlanetarian - Stream of Frequency 037 (Who am I- - Episode 005).jpg",
               aliases=("dynamic waves", "dynamic_waves", "dynamic", "waves", "wave",
                        "stream_of_frequency_dynamic_waves", "sof waves", "river")),
    _mk_preset(STREAM_WAVES_VERTICAL_ID, "stream_of_frequency_dynamic_waves_p2",
               "Stream of Frequency — Dynamic Waves P2",
               "MPlanetarian - Stream of Frequency [Dynamic Waves P2]",
               "infinite_complexity_stream037_cover.jpg", "Infinite_Complexity_Stream037_Preset.jpg",
               _WDB / "2026-05-21_MPlanetarian - Stream of Frequency 037 (Who am I- - Episode 005).jpg",
               aliases=("dynamic waves p2", "dynamic_waves_p2", "p2", "matrix", "matrix rain",
                        "vertical", "vertical river", "sof p2", "stream_of_frequency_dynamic_waves_p2")),
]

# The MPlanetarian reference clips live on more than one drive. Prefer a path that
# actually exists so the inspiration source is recorded accurately.
_VIDEO_SEARCH_DIRS = (_REF, _WDB.parent / "MPlanetarian")
for _preset in VISUALIZER_PRESETS:
    _vid = _preset.get("mplanetarian_video")
    if not _vid:
        continue
    for _root in _VIDEO_SEARCH_DIRS:
        _candidate = _root / _vid
        if _candidate.is_file():
            _preset["video_path"] = _candidate
            break

# Preset 5 used to be overwritten here with one hard-coded absolute path no
# matter what the search above found, so a machine without that drive got a
# preset pointing at a file that does not exist. Only override when the clip
# is actually present, and only the presets that specify one.
for _preset in VISUALIZER_PRESETS:
    _vid = _preset.get("mplanetarian_video")
    if not _vid:
        continue
    _existing = _preset.get("video_path")
    if _existing and Path(_existing).is_file():
        continue
    for _root in _VIDEO_SEARCH_DIRS:
        _candidate = _root / _vid
        if _candidate.is_file():
            _preset["video_path"] = _candidate
            break

# Presets generated by MP_Visualization_Generator.py live in the user config
# directory and carry their own self-contained shader modules. Appending them
# here makes every existing path (number cycling, random mode, --preset,
# save_active_preset, the manager menu) see them without a second list.
try:
    from mp_visualizer_user_presets import load_user_presets as _load_user_presets
except ImportError:  # imported as scripts.mp_liquid_visualizer_vulkan
    try:
        from scripts.mp_visualizer_user_presets import load_user_presets as _load_user_presets  # type: ignore
    except ImportError:
        # The registry module must never keep the visualizer from opening. A
        # missing copy used to raise ModuleNotFoundError at import time, so
        # Launch MP Visualizer from the tray closed with no window and no
        # traceback (the .bat starts it detached).
        _load_user_presets = None  # type: ignore[assignment]
if _load_user_presets is not None:
    try:
        VISUALIZER_PRESETS.extend(_load_user_presets())
    except Exception:
        pass


def _apply_builtin_overrides() -> None:
    """Swap in a generator preset over any built-in it replaced.

    An override keeps the built-in's id, key, album and place in the library,
    so the number keys, the saved active preset and ``--preset N`` keep
    working. Only the artwork, the display name and the shader source change.
    The shader lookup itself goes through ``vulkan_spirv_for`` and friends,
    which know about overrides independently of this list.
    """
    try:
        from mp_visualizer_user_presets import load_effective_overrides
    except ImportError:  # imported as scripts.mp_liquid_visualizer_vulkan
        try:
            from scripts.mp_visualizer_user_presets import load_effective_overrides  # type: ignore
        except Exception:
            return
    try:
        overrides = load_effective_overrides()
    except Exception:
        return
    if not overrides:
        return
    for index, preset in enumerate(VISUALIZER_PRESETS):
        try:
            target_id = int(preset.get("id", -1))
        except (TypeError, ValueError):
            continue
        override = overrides.get(target_id)
        if override is None:
            continue
        merged = dict(preset)
        merged["name"] = str(override.get("name") or preset.get("name") or "")
        merged["album"] = str(override.get("album") or preset.get("album") or "")
        cover_paths = [p for p in override.get("cover_paths") or [] if Path(p).is_file()]
        if cover_paths:
            merged["cover_paths"] = cover_paths
        merged["user_override"] = True
        merged["override_key"] = override.get("key")
        VISUALIZER_PRESETS[index] = merged


_apply_builtin_overrides()

_SYS = platform.system().lower()
_IS_WIN = sys.platform == "win32" or _SYS == "windows"
_IS_MAC = sys.platform == "darwin" or _SYS == "darwin"
_IS_LINUX = sys.platform.startswith("linux") or _SYS == "linux"
_IS_ARM = _IS_MAC and platform.machine().lower() in ("arm64", "aarch64")

def preferred_window_edge() -> int:
    """Square window edge where the visualizer is not matched to the Liquid Player."""
    return WINDOW_WIDTH


# Z and the tray open free-standing windows. Without a cascade every one
# landed on the exact same rectangle and only the newest was visible, which
# looked like only one window could be open. The step is large enough that
# the next borderless window is obviously a second window, not a redraw of
# the first.
VISUALIZER_CASCADE_STEP = 96


def visualizer_cascade_offset() -> Tuple[int, int]:
    """Per-window offset supplied by the launcher for an explicit Z window."""
    try:
        index = max(0, int(os.environ.get("MP_VISUALIZER_CASCADE_INDEX", "0")))
    except (TypeError, ValueError):
        index = 0
    return index * VISUALIZER_CASCADE_STEP, index * VISUALIZER_CASCADE_STEP


def clamp_visualizer_origin(glfw, origin: Tuple[int, int],
                            size: Tuple[int, int]) -> Tuple[int, int]:
    """Keep a cascaded window on the primary monitor instead of off-screen."""
    x, y = int(origin[0]), int(origin[1])
    try:
        monitor = glfw.glfwGetPrimaryMonitor()
        mode = glfw.glfwGetVideoMode(monitor)
        if not monitor or not mode:
            return x, y
        mode_data = getattr(mode, "contents", mode)
        mode_width = int(getattr(mode_data, "width", 0) or 0)
        mode_height = int(getattr(mode_data, "height", 0) or 0)
        if mode_width <= 0 or mode_height <= 0:
            return x, y
        mx, my = c_int(), c_int()
        glfw.glfwGetMonitorPos(monitor, byref(mx), byref(my))
        max_x = int(mx.value) + max(0, mode_width - int(size[0]))
        max_y = int(my.value) + max(0, mode_height - int(size[1]))
        x = max(int(mx.value), min(x, max_x))
        y = max(int(my.value), min(y, max_y))
    except Exception:
        pass
    return x, y


def _vr_visualizer_side() -> Optional[int]:
    """Square backdrop size set by scripts/bigscreen_vr.py for VR Mode."""
    if os.environ.get("MP_VR_LAYOUT") != "1":
        return None
    try:
        side = int(os.environ.get("MP_VR_VISUALIZER_SIZE", "0"))
    except (TypeError, ValueError):
        return None
    return side if side >= 64 else None


def _vr_visualizer_offset() -> Tuple[int, int]:
    try:
        return int(os.environ["MP_VR_VISUALIZER_X"]), int(os.environ["MP_VR_VISUALIZER_Y"])
    except (KeyError, TypeError, ValueError):
        return (0, 0)

# These read the live interpreter state rather than the module-level constants
# computed at import. The constants are kept for the hot paths, but a function
# that only ever returns a snapshot cannot be exercised on another platform, and
# the cross-platform tests (and any future platform probe) need it to answer for
# the platform they claim to be on.
def is_windows() -> bool:
    return sys.platform == "win32" or platform.system().lower() == "windows"


def is_windows_10_or_11() -> bool:
    if not is_windows():
        return False
    try:
        return getattr(sys.getwindowsversion(), "major", 10) >= 10
    except AttributeError:
        return True


def is_macos() -> bool:
    return sys.platform == "darwin" or platform.system().lower() == "darwin"


def is_apple_silicon() -> bool:
    if not is_macos():
        return False
    return platform.machine().lower() in ("arm64", "aarch64")

def _load_cdll(cands: List[str], names: Tuple[str, ...], bad: Tuple[str, ...], err: str, fb: Optional[str] = None):
    try:
        for n in names:
            f = find_library(n)
            if f and not any(x in f for x in bad) and f not in cands: cands.insert(0, f)
    except Exception: pass
    for c in cands:
        try: return ctypes.CDLL(c)
        except OSError: continue
    if fb: return ctypes.CDLL(fb)
    raise RuntimeError(err)

def load_glfw_dll():
    # Branch on the live probe, not the import-time constant, so a caller that
    # forces a platform (a test, or a cross-build check) gets that platform's
    # candidate list instead of the host's.
    if is_windows():
        from liquid_glass_opengl import load_glfw_dll as _load_opengl_glfw
        return _load_opengl_glfw()
    if is_macos():
        return _load_cdll(["/opt/homebrew/lib/libglfw.3.dylib", "/opt/homebrew/lib/libglfw.dylib", "/usr/local/lib/libglfw.3.dylib",
                           "/usr/local/lib/libglfw.dylib", "libglfw.3.dylib", "libglfw.dylib"],
                          ("glfw3", "glfw"), (".so", ".dll"), "Could not load GLFW on macOS. Please install GLFW (e.g. 'brew install glfw') or ensure libglfw is available.")
    return _load_cdll(["libglfw.so.3", "libglfw.so", "/usr/lib64/libglfw.so.3", "/usr/lib/x86_64-linux-gnu/libglfw.so.3"],
                      ("glfw3", "glfw"), (".dll", ".dylib"), "", fb="libglfw.so.3")

def load_vulkan_dll():
    sdk = os.environ.get("VULKAN_SDK")
    if is_windows():
        sr = os.environ.get("SystemRoot", "C:\\Windows")
        return _load_cdll(([os.path.join(sdk, "Bin", "vulkan-1.dll")] if sdk else []) + ["vulkan-1.dll", os.path.join(sr, "System32", "vulkan-1.dll"), os.path.join(sr, "SysWOW64", "vulkan-1.dll")],
                          ("vulkan-1", "vulkan"), (".so", ".dylib"), "Could not load Vulkan loader on Windows. Ensure vulkan-1.dll is installed.")
    if is_macos():
        return _load_cdll(([os.path.join(sdk, "lib", x) for x in ("libMoltenVK.dylib", "libvulkan.1.dylib", "libvulkan.dylib")] if sdk else []) +
                          ["/opt/homebrew/lib/libvulkan.1.dylib", "/opt/homebrew/lib/libvulkan.dylib", "/opt/homebrew/lib/libMoltenVK.dylib",
                           "/usr/local/lib/libvulkan.1.dylib", "/usr/local/lib/libvulkan.dylib", "/usr/local/lib/libMoltenVK.dylib",
                           "libvulkan.1.dylib", "libvulkan.dylib", "libMoltenVK.dylib"],
                          ("vulkan", "MoltenVK"), (".so", ".dll"), "Could not load Vulkan loader or MoltenVK on macOS. Please install MoltenVK or the Vulkan SDK (e.g. 'brew install molten-vk' or LunarG Vulkan SDK).")
    return _load_cdll(["libvulkan.so.1", "libvulkan.so", "/usr/lib64/libvulkan.so.1", "/usr/lib/x86_64-linux-gnu/libvulkan.so.1"],
                      ("vulkan-1", "vulkan"), (".dll", ".dylib"), "", fb="libvulkan.so.1")

def macos_vulkan_runtime(prefixes: Optional[List[str]] = None) -> Dict[str, str]:
    """Environment GLFW needs before it dlopens the Vulkan loader.

    Homebrew puts libvulkan and MoltenVK in /opt/homebrew/lib. dyld does not
    search that directory unless the process was started with it on
    DYLD_FALLBACK_LIBRARY_PATH. Setting the variable later is too late.
    """
    if prefixes is None:
        if not _IS_MAC:
            return {}
        prefixes = ["/opt/homebrew", "/usr/local"]
        sdk = os.environ.get("VULKAN_SDK")
        if sdk:
            prefixes.insert(0, sdk)
    lib_dir = ""
    icd = ""
    for prefix in prefixes:
        lib = os.path.join(prefix, "lib")
        if any(os.path.isfile(os.path.join(lib, name)) for name in ("libvulkan.1.dylib", "libvulkan.dylib")):
            lib_dir = lib
        for parts in (
            ("etc", "vulkan", "icd.d", "MoltenVK_icd.json"),
            ("share", "vulkan", "icd.d", "MoltenVK_icd.json"),
        ):
            candidate = os.path.join(prefix, *parts)
            if os.path.isfile(candidate):
                icd = candidate
                break
        if lib_dir and icd:
            break
    if not lib_dir:
        return {}
    default_fallback = os.pathsep.join([
        os.path.join(os.path.expanduser("~"), "lib"),
        "/usr/local/lib",
        "/usr/lib",
    ])
    current = os.environ.get("DYLD_FALLBACK_LIBRARY_PATH", "")
    parts = [p for p in (current or default_fallback).split(os.pathsep) if p]
    if lib_dir not in parts:
        parts.insert(0, lib_dir)
    env = {"DYLD_FALLBACK_LIBRARY_PATH": os.pathsep.join(parts)}
    existing_icd = os.environ.get("VK_ICD_FILENAMES") or os.environ.get("VK_DRIVER_FILES") or ""
    if icd and icd not in [p for p in existing_icd.split(os.pathsep) if p]:
        env["VK_ICD_FILENAMES"] = icd if not existing_icd else existing_icd + os.pathsep + icd
    elif existing_icd:
        env["VK_ICD_FILENAMES"] = existing_icd
    return env

def ensure_macos_vulkan_loader() -> None:
    """Start again with the Vulkan loader visible to GLFW, when it is installed."""
    if not _IS_MAC or os.environ.get("MP_VISUALIZER_VULKAN_READY") == "1":
        return
    extra = macos_vulkan_runtime()
    if not extra:
        return
    env = os.environ.copy()
    dyld_changed = extra.get("DYLD_FALLBACK_LIBRARY_PATH") != env.get("DYLD_FALLBACK_LIBRARY_PATH")
    env.update(extra)
    env["MP_VISUALIZER_VULKAN_READY"] = "1"
    if dyld_changed:
        os.execve(sys.executable, [sys.executable, *sys.argv], env)
    os.environ.update(env)

_RAND_KEYS = {"random", "rand", "rnd", "-1", "any", "shuffle"}

# Bare library words that now mean the Dynamic Waves river. They are checked
# before the generic exact-match pass because "stream_of_frequency" would
# otherwise win the prefix comparison.
_SOF_WAVES_ALIASES = frozenset({
    "dynamic waves", "dynamic_waves", "dynamic", "waves", "wave",
    "12", "stream", "sof", "stream of frequency", "frequency",
    "river", "sof waves",
})

# The presets bound to number keys 1-9, in slot order. Extra entries in
# VISUALIZER_PRESETS beyond these are reachable with the +/- cycle keys.
KEY_SLOTS: List[str] = [
    "cosmic_dreamworlds_liquid",
    "orbital_void_reflux",
    "dreamworlds_ultra_mplanetarian",
    "infinite_complexity",
    "sensorium_interface",
    "stream_of_frequency",
    "beyond_dimensions",
    "particle_accelerator",
    "cosmic_universe",
]


def presets_by_slot() -> List[Dict[str, Any]]:
    """Return the keyboard-numbered presets, ordered by slot 1..9."""
    by_key = {p["key"]: p for p in VISUALIZER_PRESETS}
    return [by_key[k] for k in KEY_SLOTS if k in by_key]


def _key_slot(preset: Dict[str, Any]) -> int:
    """1-based keyboard slot for a preset, or 0 when it is not on a number key."""
    try:
        return KEY_SLOTS.index(preset.get("key", "")) + 1
    except ValueError:
        return 0


def cycle_preset(current: Dict[str, Any], direction: int) -> Optional[Dict[str, Any]]:
    """Next/previous preset across the whole list, wrapping at both ends.

    Used by the +/- keys inside the MP Visualizer window. Direction is +1 for
    forward and -1 for backward.
    """
    keys = [p["key"] for p in VISUALIZER_PRESETS]
    try:
        idx = keys.index(current.get("key", ""))
    except ValueError:
        return VISUALIZER_PRESETS[0] if VISUALIZER_PRESETS else None
    if not VISUALIZER_PRESETS:
        return None
    return VISUALIZER_PRESETS[(idx + (1 if direction >= 0 else -1)) % len(VISUALIZER_PRESETS)]


def get_active_preset(preset_arg: Optional[str] = None) -> Dict[str, Any]:
    t = str(preset_arg or "").strip().lower()
    if t in _RAND_KEYS: return random.choice(VISUALIZER_PRESETS)
    if not t:
        try:
            t = (CONFIG_DIR / "visualizer_preset").read_text(encoding="utf-8").strip().lower()
            if t in _RAND_KEYS: return random.choice(VISUALIZER_PRESETS)
        except OSError: pass
    if not t:
        try:
            th = (CONFIG_DIR / "theme").read_text(encoding="utf-8").strip().lower()
            if th in ("sensorium", "sensorium_interface", "sensorium interface", "earth_flipper", "earth flipper"): t = "sensorium_interface"
            elif th in ("stream_of_frequency", "stream", "frequency", "sof", "frequency_stream"): t = "stream_of_frequency"
        except OSError: pass
    if t:
        # The Dynamic Waves pair owns the bare "stream"/"sof"/"frequency" words.
        # It is the newest thing those words mean, and the older
        # stream_of_frequency preset keeps its explicit key.
        if t in _SOF_WAVES_ALIASES:
            for p in VISUALIZER_PRESETS:
                if p["key"] == "stream_of_frequency_dynamic_waves":
                    return p
        for p in VISUALIZER_PRESETS:
            kl = p["key"].lower()
            if t in (str(p["id"] + 1), str(p["id"]), kl, p["name"].lower(), kl.replace("_", "-"), kl.replace("_", " ")) or t in p.get("_aliases", ()): return p
        for p in VISUALIZER_PRESETS:
            if t in p["key"].lower() or t in p["name"].lower(): return p
    return VISUALIZER_PRESETS[0]

def save_active_preset(preset_key_or_name: str) -> Dict[str, Any]:
    p = get_active_preset(preset_key_or_name)
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        (CONFIG_DIR / "visualizer_preset").write_text(p["key"], encoding="utf-8")
    except OSError: pass
    return p

def load_preset_cover_rgba(preset: Dict[str, Any], tex_size: int = 1024) -> Tuple[int, int, bytes]:
    from PIL import Image
    for cp in preset.get("cover_paths", []):
        p = Path(cp)
        if p.is_file():
            with Image.open(p) as im:
                return tex_size, tex_size, im.convert("RGBA").resize((tex_size, tex_size), Image.Resampling.LANCZOS).tobytes()
    # The Dynamic Waves rivers never sample the texture -- they are drawn from
    # stream telemetry -- so a missing cover must not be fatal there. The page
    # is paper white, so that is the fill.
    if str(preset.get("key", "")).startswith("stream_of_frequency_dynamic_waves"):
        return tex_size, tex_size, bytes([0xFF]) * (tex_size * tex_size * 4)
    # Cover art is a texture accent, not a dependency of the raymarch. A
    # preset whose artwork is missing used to raise here and stop the Vulkan
    # backend from opening at all; use the abyssal indigo pane instead.
    return tex_size, tex_size, bytes((8, 7, 17, 255)) * (tex_size * tex_size)


def shared_track_base(path: Any) -> float:
    """A stable phase offset for one track's shared visualizer clock.

    Two visualizer windows that open at different times still have to show the
    same frame of the same preset. The playback position is the shared clock,
    but using it raw would reset every preset to time zero on every track
    change. A hash of the track path gives each track its own stable origin, so
    a window opened half way through the song joins the others in the same
    place instead of starting from the beginning.
    """
    text = str(path or "")
    if not text:
        return 0.0
    try:
        return float(zlib.crc32(text.encode("utf-8", "replace")) % 1000)
    except Exception:
        return 0.0


class AudioTelemetryBridge:
    __slots__ = (
        "config_dir", "state_file", "socket_path", "port_file", "_state_str", "_sock_str", "is_playing", "accum_time", "dynamic_time",
        "bass_phase", "mid_phase", "high_phase", "beat_pulse", "_prev_bass", "_last_poll",
        "_last_state_mtime_ns", "_last_state_stamp",
        "_cached_status", "bands16", "sub_bass", "bass", "low_mid", "mid", "high_mid", "treble", "air", "rms_energy", "pitch_factor",
        "_timeline_anchor", "_timeline_pos", "_timeline_mtime", "_timeline_path",
    )

    def __init__(self, config_dir: Optional[Path] = None):
        c = Path(config_dir) if config_dir else CONFIG_DIR
        self.config_dir, self.state_file, self.socket_path, self.port_file = c, c / "mp_player_state.json", c / "mp_audio_player.sock", c / "mp_audio_player.port"
        self._state_str, self._sock_str = str(self.state_file), str(self.socket_path)
        self.is_playing = False
        self.accum_time = self.dynamic_time = self.bass_phase = self.mid_phase = self.high_phase = self.beat_pulse = self._prev_bass = self._last_poll = 0.0
        self._last_state_mtime_ns = 0
        self._last_state_stamp = None
        # Wall-clock time the current status snapshot was written (or fetched
        # over the socket). The shared clock extrapolates the reported playback
        # position from this anchor, so every visualizer process computes the
        # same time from the same snapshot.
        self._timeline_anchor = 0.0
        # Last accepted playback snapshot. The player's status writer
        # occasionally publishes a position ~0.3 s behind the one before it
        # (it samples the decoder while the output buffer is being refilled).
        # Feeding that straight into the shared clock made the scene lurch
        # backwards every few hundred milliseconds. A jump of about a second
        # or more is a seek (Left/Right move the song by 10 s). That jump
        # belongs to the song. The picture keeps the motion it already has.
        self._timeline_pos: Optional[float] = None
        self._timeline_mtime = 0.0
        self._timeline_path = ""
        self._cached_status: Dict[str, Any] = {}
        self.bands16: List[float] = [0.0] * 16
        self.sub_bass = self.bass = self.low_mid = self.mid = self.high_mid = self.treble = self.air = self.rms_energy = 0.0
        self.pitch_factor = 1.0

    def _query_player_state(self) -> Dict[str, Any]:
        now = time.monotonic()
        changed, st_stat = False, None
        try:
            st_stat = os.stat(self._state_str)
            # st_mtime_ns alone is not a change token: on a filesystem with
            # coarse timestamps two writes inside the same tick look identical,
            # and the bridge then serves a stale state. The size and the mtime
            # together catch the common case, and both are cheap.
            stamp = (st_stat.st_mtime_ns, st_stat.st_size)
            if stamp != getattr(self, "_last_state_stamp", None):
                changed = True
                self._last_state_stamp = stamp
                self._last_state_mtime_ns = st_stat.st_mtime_ns
        except OSError:
            pass

        if not changed and (now - self._last_poll < 0.025) and self._cached_status:
            return self._cached_status
        self._last_poll = now

        if st_stat is not None and (time.time() - st_stat.st_mtime < 3.0):
            try:
                with open(self._state_str, "rb") as f:
                    data = json.loads(f.read())
                if isinstance(data, dict):
                    self._cached_status = data
                    self._timeline_anchor = float(st_stat.st_mtime)
                    return data
            except Exception: pass

        use_unix = hasattr(socket, "AF_UNIX") and os.path.exists(self._sock_str)
        if use_unix or self.port_file.exists():
            try:
                with socket.socket(socket.AF_UNIX if use_unix else socket.AF_INET, socket.SOCK_STREAM) as s:
                    s.settimeout(0.05)
                    s.connect(self._sock_str if use_unix else ("127.0.0.1", int(self.port_file.read_text().strip())))
                    s.sendall(b'{"cmd": "status"}')
                    raw = s.recv(16384)
                if raw:
                    resp = json.loads(raw)
                    if isinstance(resp.get("data"), dict):
                        self._cached_status = resp["data"]
                        # The socket answer is live: anchor it to the moment we
                        # asked, because there is no file mtime to use.
                        self._timeline_anchor = time.time()
                        return self._cached_status
            except Exception: pass

        self._cached_status = {"running": False, "state": "stopped"}
        return self._cached_status

    def _shared_timeline(self, st: Dict[str, Any], pitch: float) -> Optional[float]:
        """The playback clock every visualizer process agrees on.

        The player publishes ``position_sec`` and writes the state file. The
        snapshot was accurate when it was written, so the current position is
        that value plus the age of the file times the pitch factor. Every
        window reads the same file and the same anchor, which makes the scene
        time identical everywhere instead of integrating its own clock from
        whatever moment the window happened to open.

        ``None`` means the snapshot cannot provide a shared clock (not playing,
        no position, or a hand-written test state), and the caller keeps the
        old per-window integration.
        """
        if str(st.get("state", "")).strip().lower() != "playing":
            return None
        try:
            position = float(st.get("position_sec"))
        except (TypeError, ValueError):
            return None
        if not math.isfinite(position) or position < 0.0:
            return None
        try:
            anchor = float(getattr(self, "_timeline_anchor", 0.0) or 0.0)
        except (TypeError, ValueError):
            anchor = 0.0
        if anchor <= 0.0:
            return None
        path = str(st.get("path") or "")
        if path != self._timeline_path:
            # A new track gets its own stable origin and its own snapshot.
            self._timeline_path = path
            self._timeline_pos = None
            self._timeline_mtime = 0.0
        rate = max(0.1, min(4.0, float(pitch)))
        now = time.time()

        def projected(pos: float, mtime: float) -> float:
            """Where the scene is if this snapshot is still the one we trust."""
            age = now - mtime
            if not math.isfinite(age) or age < 0.0:
                age = 0.0
            elif age > 3.0:
                # A stopped writer must not let the scene run away.
                age = 3.0
            return float(pos) + age * rate

        if self._timeline_pos is None:
            self._timeline_pos = position
            self._timeline_mtime = anchor
        elif anchor != self._timeline_mtime:
            # Compare the new sample with the time already on screen, not with
            # the raw previous position. The player clock lags the speakers by
            # a fraction of a second (the output buffer). Taking that sample
            # and zeroing the extrapolation rewound the scene on every write.
            # A sample within about a second of the picture is the song
            # keeping time, and a forward one is accepted. Left and Right in
            # the player seek by 10 s. Following that jump teleports the
            # swirls and makes the motion look like a different one. The
            # picture stays where it is and keeps moving; the seek does not.
            shown = projected(self._timeline_pos, self._timeline_mtime)
            sample = projected(position, anchor)
            delta = sample - shown
            if delta >= 0.9 or delta <= -0.9:
                self._timeline_pos = shown
                self._timeline_mtime = now
            elif delta > 0.0:
                self._timeline_pos = position
                self._timeline_mtime = anchor
        return shared_track_base(path) + projected(self._timeline_pos, self._timeline_mtime)

    def _apply_shared_clock(self, timeline: float) -> None:
        """Put every window on the same scene clock and the same musical phase.

        ``accum_time`` and ``dynamic_time`` are the two clocks the shader sees
        (``u.res.z`` and ``u.preset.w``). They were integrated locally, so two
        windows opened seconds apart showed different moments of the same
        preset forever. Deriving them from the shared playback clock keeps all
        of them on the same frame.

        The three audio phases are the same kind of clock. Leaving them to
        integrate from zero made each window spin on its own and left the
        swirls unhooked from the song. They are derived from this timeline,
        plus the smoothed bands, so a beat still tugs the motion and a window
        opened later joins the others. ``timeline`` is already monotonic, so a
        band change cannot rewind the scene underneath the phase.
        """
        self.accum_time = float(timeline)
        self.dynamic_time = float(timeline)
        self.bass_phase = timeline * 1.2 + self.sub_bass * 2.4
        self.mid_phase = timeline * 1.0 + self.mid * 2.0
        self.high_phase = timeline * 0.9 + self.treble * 2.0

    def update(self, dt: float, force_playing: Optional[bool] = None, synthetic_audio: bool = False, _sin=math.sin, _cos=math.cos):
        dt = 0.0 if dt < 0.0 else (0.1 if dt > 0.1 else dt)
        if synthetic_audio:
            self.is_playing = True if force_playing is None else bool(force_playing)
            if self.is_playing:
                self.accum_time += dt
                t = self.accum_time
                self.dynamic_time += dt * (1.0 + 0.55 * _sin(t * 0.09) * _cos(t * 0.045) + 0.25 * _sin(t * 0.18))
                self._apply_bands([0.55 + 0.40 * _sin(t * 3.2 + i * 0.45) ** 2 for i in range(16)], 0.62, 1.0, dt)
            return

        st = self._query_player_state()
        playing = bool(st.get("running", True)) and str(st.get("state", "stopped")).lower() == "playing" and not bool(st.get("muted", False))
        self.is_playing = playing if force_playing is None else bool(force_playing)
        if not self.is_playing: return

        p = float(st.get("pitch_factor", 1.0) or 1.0)
        self.pitch_factor = p = 0.5 if p < 0.5 else (1.5 if p > 1.5 else p)
        timeline = self._shared_timeline(st, p)
        if timeline is not None:
            # Shared playback clock: every visualizer shows the same moment.
            self.accum_time = float(timeline)
        else:
            self.accum_time += dt * p
        t = self.accum_time
        rms = float(st.get("rms_level", 0.0) or 0.0)
        rc = 0.0 if rms < 0.0 else (1.0 if rms > 0.5 else rms * 2.0)
        if timeline is not None:
            self.dynamic_time = float(timeline)
        else:
            self.dynamic_time += dt * (1.0 + 0.65 * _sin(t * 0.082) * _cos(t * 0.041) + 0.35 * _sin(t * 0.173)) * (0.85 + 0.30 * rc) * p

        lv = st.get("levels")
        if isinstance(lv, list) and len(lv) >= 8:
            n = len(lv) - 1
            raw16 = [0.0] * 16
            for i in range(16):
                f = (i / 15.0) * n
                i0 = int(f)
                v = float(lv[i0]) * (1.0 - (f - i0)) + float(lv[i0 + 1 if i0 < n else n]) * (f - i0)
                raw16[i] = 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)
        else:
            # No spectrum was published. Drive the stand-in from the scene
            # clock, not from position_sec, so a Left/Right seek cannot retune
            # the motion by jumping the song position.
            raw16 = [0.25 + 0.20 * _sin(t * (2.5 + i * 0.3) + i) ** 2 for i in range(16)]
            if rms < 0.28: rms = 0.28
        self._apply_bands(raw16, rms, p, dt)
        if timeline is not None:
            # Re-seat the phases from the shared clock after the bands have been
            # smoothed, so every window lands on the same value this frame.
            self._apply_shared_clock(timeline)

    def _apply_bands(self, raw16: List[float], rms: float, pitch: float, dt: float):
        # Runs once per rendered frame, so the smoothing loop is unrolled over
        # the fixed band count and the constants are kept local.
        b = self.bands16
        b0, b1, b2, b3, b4, b5, b6, b7 = b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]
        b8, b9, b10, b11, b12, b13, b14, b15 = b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
        r0, r1, r2, r3, r4, r5, r6, r7 = raw16[0], raw16[1], raw16[2], raw16[3], raw16[4], raw16[5], raw16[6], raw16[7]
        r8, r9, r10, r11, r12, r13, r14, r15 = raw16[8], raw16[9], raw16[10], raw16[11], raw16[12], raw16[13], raw16[14], raw16[15]

        b[0] = n0 = b0 + (r0 - b0) * (0.68 if r0 > b0 else 0.22)
        b[1] = n1 = b1 + (r1 - b1) * (0.68 if r1 > b1 else 0.22)
        b[2] = n2 = b2 + (r2 - b2) * (0.68 if r2 > b2 else 0.22)
        b[3] = n3 = b3 + (r3 - b3) * (0.68 if r3 > b3 else 0.22)
        b[4] = n4 = b4 + (r4 - b4) * (0.68 if r4 > b4 else 0.22)
        b[5] = n5 = b5 + (r5 - b5) * (0.68 if r5 > b5 else 0.22)
        b[6] = n6 = b6 + (r6 - b6) * (0.68 if r6 > b6 else 0.22)
        b[7] = n7 = b7 + (r7 - b7) * (0.68 if r7 > b7 else 0.22)
        b[8] = n8 = b8 + (r8 - b8) * (0.68 if r8 > b8 else 0.22)
        b[9] = n9 = b9 + (r9 - b9) * (0.68 if r9 > b9 else 0.22)
        b[10] = n10 = b10 + (r10 - b10) * (0.68 if r10 > b10 else 0.22)
        b[11] = n11 = b11 + (r11 - b11) * (0.68 if r11 > b11 else 0.22)
        b[12] = n12 = b12 + (r12 - b12) * (0.68 if r12 > b12 else 0.22)
        b[13] = n13 = b13 + (r13 - b13) * (0.68 if r13 > b13 else 0.22)
        b[14] = n14 = b14 + (r14 - b14) * (0.68 if r14 > b14 else 0.22)
        b[15] = n15 = b15 + (r15 - b15) * (0.68 if r15 > b15 else 0.22)

        third = 0.3333333333333333
        sub_bass = (n0 + n1) * 0.5
        bass = (n1 + n2 + n3) * third
        self.sub_bass = sub_bass
        self.bass = bass
        self.low_mid = (n4 + n5 + n6) * third
        mid = (n6 + n7 + n8 + n9) * 0.25
        self.mid = mid
        self.high_mid = (n10 + n11 + n12) * third
        treble = (n12 + n13 + n14) * third
        self.treble = treble
        self.air = n15
        e = rms * 2.2 + bass * 0.35
        self.rms_energy = 0.0 if e < 0.0 else (1.0 if e > 1.0 else e)

        bd = bass - self._prev_bass
        self._prev_bass = bass
        bp = (self.beat_pulse + bd * 3.2) if bd > 0.065 else (self.beat_pulse - dt * 2.8)
        beat_pulse = 0.0 if bp < 0.0 else (1.0 if bp > 1.0 else bp)
        self.beat_pulse = beat_pulse

        self.bass_phase += dt * (1.2 + sub_bass * 4.2 + beat_pulse * 2.0) * pitch
        self.mid_phase += dt * (1.0 + mid * 3.6) * pitch
        self.high_phase += dt * (0.9 + treble * 4.0) * pitch


NVIDIA_VENDOR_ID, DISCRETE_GPU = 0x10DE, 2
(ST_APPLICATION_INFO, ST_INSTANCE_CREATE_INFO, ST_DEVICE_QUEUE_CREATE_INFO, ST_DEVICE_CREATE_INFO, ST_SUBMIT_INFO,
 ST_MEMORY_ALLOCATE_INFO, ST_FENCE_CREATE_INFO, ST_SEMAPHORE_CREATE_INFO, ST_BUFFER_CREATE_INFO, ST_IMAGE_CREATE_INFO,
 ST_IMAGE_VIEW_CREATE_INFO, ST_SHADER_MODULE_CREATE_INFO, ST_PIPELINE_SHADER_STAGE, ST_PIPELINE_VERTEX_INPUT,
 ST_PIPELINE_INPUT_ASSEMBLY, ST_PIPELINE_VIEWPORT, ST_PIPELINE_RASTER, ST_PIPELINE_MULTISAMPLE, ST_PIPELINE_COLOR_BLEND,
 ST_PIPELINE_DYNAMIC, ST_GRAPHICS_PIPELINE, ST_PIPELINE_LAYOUT, ST_SAMPLER_CREATE_INFO, ST_DESCRIPTOR_SET_LAYOUT,
 ST_DESCRIPTOR_POOL, ST_DESCRIPTOR_SET_ALLOCATE, ST_WRITE_DESCRIPTOR_SET, ST_FRAMEBUFFER, ST_RENDER_PASS,
 ST_COMMAND_POOL, ST_COMMAND_BUFFER_ALLOCATE, ST_COMMAND_BUFFER_BEGIN, ST_RENDER_PASS_BEGIN, ST_BUFFER_MEMORY_BARRIER,
 ST_IMAGE_MEMORY_BARRIER, ST_SWAPCHAIN_CREATE, ST_PRESENT_INFO) = (
    0, 1, 2, 3, 4, 5, 8, 9, 12, 14, 15, 16, 18, 19, 20, 22, 23, 24, 26, 27, 28, 30, 31, 32, 33, 34, 35, 37, 38, 39, 40, 42, 43, 44, 45, 1000001000, 1000001001
)

QUEUE_GRAPHICS = IMAGE_USAGE_TRANSFER_SRC = BUFFER_USAGE_TRANSFER_SRC = COMPOSITE_OPAQUE = VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR = TRANSFORM_IDENTITY = IMAGE_TYPE_2D = IMAGE_VIEW_2D = IMAGE_ASPECT_COLOR = SAMPLE_1 = LOAD_CLEAR = STORE_DONT = STAGE_TOP = STAGE_VERTEX_BIT = CMD_ONE_TIME = FENCE_SIGNALED = DYNAMIC_SCISSOR = DESCRIPTOR_COMBINED_IMAGE_SAMPLER = SHADER_VERTEX = MEMORY_DEVICE_LOCAL = FILTER_LINEAR = SAMPLER_MIPMAP_LINEAR = GLFW_TRUE = GLFW_PRESS = 1
IMAGE_USAGE_TRANSFER_DST = BUFFER_USAGE_TRANSFER_DST = COMPOSITE_PRE_MULTIPLIED = PRESENT_FIFO = LOAD_DONT = LAYOUT_COLOR = CMD_POOL_RESET = MEMORY_HOST_VISIBLE = 2
SHARING_EXCLUSIVE = TILING_OPTIMAL = STORE_STORE = LAYOUT_UNDEFINED = DYNAMIC_VIEWPORT = SUCCESS = SAMPLER_ADDRESS_REPEAT = GLFW_NO_API = GLFW_FALSE = 0
IMAGE_USAGE_SAMPLED = COMPOSITE_POST_MULTIPLIED = MEMORY_HOST_COHERENT = 4
COMPOSITE_INHERIT = ACCESS_UNIFORM = 8
IMAGE_USAGE_COLOR = BUFFER_USAGE_UNIFORM = STAGE_FRAGMENT_BIT = SHADER_FRAGMENT = 0x10
FORMAT_R8G8B8A8_UNORM, FORMAT_B8G8R8A8_UNORM, FORMAT_B8G8R8A8_SRGB = 37, 44, 50
LAYOUT_SHADER_READ_ONLY, LAYOUT_TRANSFER_SRC, LAYOUT_TRANSFER_DST, LAYOUT_PRESENT = 5, 6, 7, 1000001002
SUBPASS_EXTERNAL = QUEUE_FAMILY_IGNORED = 0xFFFFFFFF
STAGE_FRAGMENT, STAGE_COLOR_OUT, STAGE_TRANSFER, STAGE_BOTTOM, STAGE_HOST = 0x80, 0x400, 0x1000, 0x2000, 0x4000
ACCESS_SHADER_READ, ACCESS_COLOR_WRITE, ACCESS_TRANSFER_READ, ACCESS_TRANSFER_WRITE, ACCESS_HOST_WRITE, ACCESS_MEMORY_READ = 0x20, 0x100, 0x800, 0x1000, 0x4000, 0x8000
TOPOLOGY_TRIANGLE_LIST, COLOR_WRITE_ALL, DESCRIPTOR_UNIFORM = 3, 0xF, 6
SUBOPTIMAL, OUT_OF_DATE = 1000001003, -1000001004

GLFW_CLIENT_API, GLFW_RESIZABLE, GLFW_VISIBLE, GLFW_DECORATED = 0x00022001, 0x00020003, 0x00020004, 0x00020005
GLFW_FOCUSED, GLFW_AUTO_ICONIFY, GLFW_FLOATING, GLFW_ICONIFIED = 0x00020001, 0x00020006, 0x00020007, 0x00020002
GLFW_FOCUS_ON_SHOW, GLFW_PLATFORM, GLFW_PLATFORM_X11, GLFW_DONT_CARE = 0x0002000C, 0x00050003, 0x00060004, -1
GLFW_KEY_ESCAPE, GLFW_KEY_Q, GLFW_KEY_Z, GLFW_KEY_SPACE = 256, 81, 90, 32
# R toggles random mode: a new random preset every RANDOM_PRESET_INTERVAL secs.
GLFW_KEY_H = 72
# W opens an MP Black Glass pane at the window's own size, matching the other
# three MP windows. It is the same GLFW key code in every backend.
GLFW_KEY_W = 87
GLFW_KEY_R = 82
GLFW_KEY_1, GLFW_KEY_2, GLFW_KEY_3, GLFW_KEY_4, GLFW_KEY_5, GLFW_KEY_6, GLFW_KEY_7, GLFW_KEY_8, GLFW_KEY_9 = range(49, 58)
# Preset cycle keys. GLFW reports the "=" key as 61 (shifted it produces "+"),
# 45 is "-", and the numeric keypad sends 334 ("+") / 333 ("-").
GLFW_KEY_EQUAL, GLFW_KEY_MINUS, GLFW_KEY_KP_ADD, GLFW_KEY_KP_SUBTRACT = 61, 45, 334, 333
# The arrow keys also step through presets, wrapping at both ends. The MP
# Liquid Player binds the same keys while its visualizer is on, so the two
# windows behave alike; the player keeps +/- for the track's pitch.
GLFW_KEY_LEFT, GLFW_KEY_RIGHT = 263, 262
# F10 spans every other monitor with a plain preset; F11 does the same in
# random mode. Pressing either again (in any of the spanned windows) tears the
# span down again.
GLFW_KEY_F10, GLFW_KEY_F11 = 299, 300

# Mouse double-click detection (matches the Liquid Player caption behavior).
DOUBLE_CLICK_SECONDS = 0.45
DOUBLE_CLICK_SLOP_PX = 35

# Frame pacing for the draw loops. The visualizer presents with FIFO, so the
# refresh interval is the natural cadence; this is only used as the deadline
# the loop sleeps toward and is refreshed from the real monitor when known.
_FRAME_INTERVAL = 1.0 / 60.0

U32, I32, U64, F32, VP, CP = c_uint32, c_int32, c_uint64, c_float, c_void_p, c_char_p
def _S(n: str, *f: Tuple[str, Any]): return type(n, (Structure,), {"_fields_": list(f)})

GLFWvidmode = _S("GLFWvidmode", ("width", c_int), ("height", c_int), ("redBits", c_int), ("greenBits", c_int), ("blueBits", c_int), ("refreshRate", c_int))
VkApplicationInfo = _S("VkApplicationInfo", ("sType", U32), ("pNext", VP), ("pApplicationName", CP), ("applicationVersion", U32), ("pEngineName", CP), ("engineVersion", U32), ("apiVersion", U32))
VkInstanceCreateInfo = _S("VkInstanceCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("pApplicationInfo", VP), ("enabledLayerCount", U32), ("ppEnabledLayerNames", VP), ("enabledExtensionCount", U32), ("ppEnabledExtensionNames", VP))
VkDeviceQueueCreateInfo = _S("VkDeviceQueueCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("queueFamilyIndex", U32), ("queueCount", U32), ("pQueuePriorities", VP))
VkDeviceCreateInfo = _S("VkDeviceCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("queueCreateInfoCount", U32), ("pQueueCreateInfos", VP), ("enabledLayerCount", U32), ("ppEnabledLayerNames", VP), ("enabledExtensionCount", U32), ("ppEnabledExtensionNames", VP), ("pEnabledFeatures", VP))
VkExtent2D = _S("VkExtent2D", ("width", U32), ("height", U32))
VkExtent3D = _S("VkExtent3D", ("width", U32), ("height", U32), ("depth", U32))
VkOffset2D = _S("VkOffset2D", ("x", I32), ("y", I32))
VkOffset3D = _S("VkOffset3D", ("x", I32), ("y", I32), ("z", I32))
VkRect2D = _S("VkRect2D", ("offset", VkOffset2D), ("extent", VkExtent2D))
VkSurfaceCapabilitiesKHR = _S("VkSurfaceCapabilitiesKHR", ("minImageCount", U32), ("maxImageCount", U32), ("currentExtent", VkExtent2D), ("minImageExtent", VkExtent2D), ("maxImageExtent", VkExtent2D), ("maxImageArrayLayers", U32), ("supportedTransforms", U32), ("currentTransform", U32), ("supportedCompositeAlpha", U32), ("supportedUsageFlags", U32))
VkSurfaceFormatKHR = _S("VkSurfaceFormatKHR", ("format", U32), ("colorSpace", U32))
VkSwapchainCreateInfoKHR = _S("VkSwapchainCreateInfoKHR", ("sType", U32), ("pNext", VP), ("flags", U32), ("surface", U64), ("minImageCount", U32), ("imageFormat", U32), ("imageColorSpace", U32), ("imageExtent", VkExtent2D), ("imageArrayLayers", U32), ("imageUsage", U32), ("imageSharingMode", U32), ("queueFamilyIndexCount", U32), ("pQueueFamilyIndices", VP), ("preTransform", U32), ("compositeAlpha", U32), ("presentMode", U32), ("clipped", U32), ("oldSwapchain", U64))
VkImageCreateInfo = _S("VkImageCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("imageType", U32), ("format", U32), ("extent", VkExtent3D), ("mipLevels", U32), ("arrayLayers", U32), ("samples", U32), ("tiling", U32), ("usage", U32), ("sharingMode", U32), ("queueFamilyIndexCount", U32), ("pQueueFamilyIndices", VP), ("initialLayout", U32))
VkImageViewCreateInfo = _S("VkImageViewCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("image", U64), ("viewType", U32), ("format", U32), ("r", U32), ("g", U32), ("b", U32), ("a", U32), ("aspectMask", U32), ("baseMipLevel", U32), ("levelCount", U32), ("baseArrayLayer", U32), ("layerCount", U32))
VkSamplerCreateInfo = _S("VkSamplerCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("magFilter", U32), ("minFilter", U32), ("mipmapMode", U32), ("addressModeU", U32), ("addressModeV", U32), ("addressModeW", U32), ("mipLodBias", F32), ("anisotropyEnable", U32), ("maxAnisotropy", F32), ("compareEnable", U32), ("compareOp", U32), ("minLod", F32), ("maxLod", F32), ("borderColor", U32), ("unnormalizedCoordinates", U32))
VkAttachmentDescription = _S("VkAttachmentDescription", ("flags", U32), ("format", U32), ("samples", U32), ("loadOp", U32), ("storeOp", U32), ("stencilLoadOp", U32), ("stencilStoreOp", U32), ("initialLayout", U32), ("finalLayout", U32))
VkAttachmentReference = _S("VkAttachmentReference", ("attachment", U32), ("layout", U32))
VkSubpassDescription = _S("VkSubpassDescription", ("flags", U32), ("pipelineBindPoint", U32), ("inputAttachmentCount", U32), ("pInputAttachments", VP), ("colorAttachmentCount", U32), ("pColorAttachments", VP), ("pResolveAttachments", VP), ("pDepthStencilAttachment", VP), ("preserveAttachmentCount", U32), ("pPreserveAttachments", VP))
VkSubpassDependency = _S("VkSubpassDependency", ("srcSubpass", U32), ("dstSubpass", U32), ("srcStageMask", U32), ("dstStageMask", U32), ("srcAccessMask", U32), ("dstAccessMask", U32), ("dependencyFlags", U32))
VkRenderPassCreateInfo = _S("VkRenderPassCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("attachmentCount", U32), ("pAttachments", VP), ("subpassCount", U32), ("pSubpasses", VP), ("dependencyCount", U32), ("pDependencies", VP))
VkFramebufferCreateInfo = _S("VkFramebufferCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("renderPass", U64), ("attachmentCount", U32), ("pAttachments", VP), ("width", U32), ("height", U32), ("layers", U32))
VkShaderModuleCreateInfo = _S("VkShaderModuleCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("codeSize", c_size_t), ("pCode", VP))
VkPipelineShaderStageCreateInfo = _S("VkPipelineShaderStageCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("stage", U32), ("module", U64), ("pName", CP), ("pSpecializationInfo", VP))
VkPipelineVertexInputStateCreateInfo = _S("VkPipelineVertexInputStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("vertexBindingDescriptionCount", U32), ("pVertexBindingDescriptions", VP), ("vertexAttributeDescriptionCount", U32), ("pVertexAttributeDescriptions", VP))
VkPipelineInputAssemblyStateCreateInfo = _S("VkPipelineInputAssemblyStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("topology", U32), ("primitiveRestartEnable", U32))
VkPipelineViewportStateCreateInfo = _S("VkPipelineViewportStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("viewportCount", U32), ("pViewports", VP), ("scissorCount", U32), ("pScissors", VP))
VkPipelineRasterizationStateCreateInfo = _S("VkPipelineRasterizationStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("depthClampEnable", U32), ("rasterizerDiscardEnable", U32), ("polygonMode", U32), ("cullMode", U32), ("frontFace", U32), ("depthBiasEnable", U32), ("depthBiasConstantFactor", F32), ("depthBiasClamp", F32), ("depthBiasSlopeFactor", F32), ("lineWidth", F32))
VkPipelineMultisampleStateCreateInfo = _S("VkPipelineMultisampleStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("rasterizationSamples", U32), ("sampleShadingEnable", U32), ("minSampleShading", F32), ("pSampleMask", VP), ("alphaToCoverageEnable", U32), ("alphaToOneEnable", U32))
VkPipelineColorBlendAttachmentState = _S("VkPipelineColorBlendAttachmentState", ("blendEnable", U32), ("srcColorBlendFactor", U32), ("dstColorBlendFactor", U32), ("colorBlendOp", U32), ("srcAlphaBlendFactor", U32), ("dstAlphaBlendFactor", U32), ("alphaBlendOp", U32), ("colorWriteMask", U32))
VkPipelineColorBlendStateCreateInfo = _S("VkPipelineColorBlendStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("logicOpEnable", U32), ("logicOp", U32), ("attachmentCount", U32), ("pAttachments", VP), ("blendConstants", F32 * 4))
VkPipelineDynamicStateCreateInfo = _S("VkPipelineDynamicStateCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("dynamicStateCount", U32), ("pDynamicStates", VP))
VkPipelineLayoutCreateInfo = _S("VkPipelineLayoutCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("setLayoutCount", U32), ("pSetLayouts", VP), ("pushConstantRangeCount", U32), ("pPushConstantRanges", VP))
VkGraphicsPipelineCreateInfo = _S("VkGraphicsPipelineCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("stageCount", U32), ("pStages", VP), ("pVertexInputState", VP), ("pInputAssemblyState", VP), ("pTessellationState", VP), ("pViewportState", VP), ("pRasterizationState", VP), ("pMultisampleState", VP), ("pDepthStencilState", VP), ("pColorBlendState", VP), ("pDynamicState", VP), ("layout", U64), ("renderPass", U64), ("subpass", U32), ("basePipelineHandle", U64), ("basePipelineIndex", I32))
VkDescriptorSetLayoutBinding = _S("VkDescriptorSetLayoutBinding", ("binding", U32), ("descriptorType", U32), ("descriptorCount", U32), ("stageFlags", U32), ("pImmutableSamplers", VP))
VkDescriptorSetLayoutCreateInfo = _S("VkDescriptorSetLayoutCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("bindingCount", U32), ("pBindings", VP))
VkDescriptorPoolSize = _S("VkDescriptorPoolSize", ("type", U32), ("descriptorCount", U32))
VkDescriptorPoolCreateInfo = _S("VkDescriptorPoolCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("maxSets", U32), ("poolSizeCount", U32), ("pPoolSizes", VP))
VkDescriptorSetAllocateInfo = _S("VkDescriptorSetAllocateInfo", ("sType", U32), ("pNext", VP), ("descriptorPool", U64), ("descriptorSetCount", U32), ("pSetLayouts", VP))
VkDescriptorBufferInfo = _S("VkDescriptorBufferInfo", ("buffer", U64), ("offset", U64), ("range", U64))
VkDescriptorImageInfo = _S("VkDescriptorImageInfo", ("sampler", U64), ("imageView", U64), ("imageLayout", U32))
VkWriteDescriptorSet = _S("VkWriteDescriptorSet", ("sType", U32), ("pNext", VP), ("dstSet", U64), ("dstBinding", U32), ("dstArrayElement", U32), ("descriptorCount", U32), ("descriptorType", U32), ("pImageInfo", VP), ("pBufferInfo", VP), ("pTexelBufferView", VP))
VkBufferCreateInfo = _S("VkBufferCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("size", U64), ("usage", U32), ("sharingMode", U32), ("queueFamilyIndexCount", U32), ("pQueueFamilyIndices", VP))
VkMemoryAllocateInfo = _S("VkMemoryAllocateInfo", ("sType", U32), ("pNext", VP), ("allocationSize", U64), ("memoryTypeIndex", U32))
VkMemoryRequirements = _S("VkMemoryRequirements", ("size", U64), ("alignment", U64), ("memoryTypeBits", U32))
VkMemoryType = _S("VkMemoryType", ("propertyFlags", U32), ("heapIndex", U32))
VkMemoryHeap = _S("VkMemoryHeap", ("size", U64), ("flags", U32), ("_pad", U32))
VkPhysicalDeviceMemoryProperties = _S("VkPhysicalDeviceMemoryProperties", ("memoryTypeCount", U32), ("memoryTypes", VkMemoryType * 32), ("memoryHeapCount", U32), ("memoryHeaps", VkMemoryHeap * 16))
VkQueueFamilyProperties = _S("VkQueueFamilyProperties", ("queueFlags", U32), ("queueCount", U32), ("timestampValidBits", U32), ("minImageTransferGranularity", VkExtent3D))
VkCommandPoolCreateInfo = _S("VkCommandPoolCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("queueFamilyIndex", U32))
VkCommandBufferAllocateInfo = _S("VkCommandBufferAllocateInfo", ("sType", U32), ("pNext", VP), ("commandPool", U64), ("level", U32), ("commandBufferCount", U32))
VkCommandBufferBeginInfo = _S("VkCommandBufferBeginInfo", ("sType", U32), ("pNext", VP), ("flags", U32), ("pInheritanceInfo", VP))
VkClearValue = _S("VkClearValue", ("color", F32 * 4))
VkRenderPassBeginInfo = _S("VkRenderPassBeginInfo", ("sType", U32), ("pNext", VP), ("renderPass", U64), ("framebuffer", U64), ("renderArea", VkRect2D), ("clearValueCount", U32), ("pClearValues", VP))
VkViewport = _S("VkViewport", ("x", F32), ("y", F32), ("width", F32), ("height", F32), ("minDepth", F32), ("maxDepth", F32))
VkSubmitInfo = _S("VkSubmitInfo", ("sType", U32), ("pNext", VP), ("waitSemaphoreCount", U32), ("pWaitSemaphores", VP), ("pWaitDstStageMask", VP), ("commandBufferCount", U32), ("pCommandBuffers", VP), ("signalSemaphoreCount", U32), ("pSignalSemaphores", VP))
VkPresentInfoKHR = _S("VkPresentInfoKHR", ("sType", U32), ("pNext", VP), ("waitSemaphoreCount", U32), ("pWaitSemaphores", VP), ("swapchainCount", U32), ("pSwapchains", VP), ("pImageIndices", VP), ("pResults", VP))
VkBufferMemoryBarrier = _S("VkBufferMemoryBarrier", ("sType", U32), ("pNext", VP), ("srcAccessMask", U32), ("dstAccessMask", U32), ("srcQueueFamilyIndex", U32), ("dstQueueFamilyIndex", U32), ("buffer", U64), ("offset", U64), ("size", U64))
VkImageSubresourceRange = _S("VkImageSubresourceRange", ("aspectMask", U32), ("baseMipLevel", U32), ("levelCount", U32), ("baseArrayLayer", U32), ("layerCount", U32))
VkImageMemoryBarrier = _S("VkImageMemoryBarrier", ("sType", U32), ("pNext", VP), ("srcAccessMask", U32), ("dstAccessMask", U32), ("oldLayout", U32), ("newLayout", U32), ("srcQueueFamilyIndex", U32), ("dstQueueFamilyIndex", U32), ("image", U64), ("subresourceRange", VkImageSubresourceRange))
VkImageSubresourceLayers = _S("VkImageSubresourceLayers", ("aspectMask", U32), ("mipLevel", U32), ("baseArrayLayer", U32), ("layerCount", U32))
VkBufferImageCopy = _S("VkBufferImageCopy", ("bufferOffset", U64), ("bufferRowLength", U32), ("bufferImageHeight", U32), ("imageSubresource", VkImageSubresourceLayers), ("imageOffset", VkOffset3D), ("imageExtent", VkExtent3D))
VkImageBlit = _S("VkImageBlit", ("srcSubresource", VkImageSubresourceLayers), ("srcOffsets", VkOffset3D * 2), ("dstSubresource", VkImageSubresourceLayers), ("dstOffsets", VkOffset3D * 2))
VkFenceCreateInfo = _S("VkFenceCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32))
VkSemaphoreCreateInfo = _S("VkSemaphoreCreateInfo", ("sType", U32), ("pNext", VP), ("flags", U32))
VisualizerUBO = _S("VisualizerUBO", ("res", F32 * 4), ("audio0", F32 * 4), ("audio1", F32 * 4), ("audio2", F32 * 4), ("bands0", F32 * 4), ("bands1", F32 * 4), ("bands2", F32 * 4), ("bands3", F32 * 4), ("preset", F32 * 4), ("stream", F32 * 4))
_VkExtProp = _S("_VkExtProp", ("extensionName", c_char * 256), ("specVersion", U32))
_WinPOINT = _S("_WinPOINT", ("x", c_int), ("y", c_int))

def _api_version(major, minor, patch=0): return (major << 22) | (minor << 12) | patch
def _check(result, what):
    if result != SUCCESS: raise RuntimeError(f"{what} failed with Vulkan result {result}")
    return result
def _addr(obj): return cast(byref(obj), VP)
def _load(getter, owner, name, restype, argtypes):
    raw = getter(owner, name.encode())
    if not raw: raise RuntimeError(f"Vulkan entry point {name} is missing")
    return CFUNCTYPE(restype, *argtypes)(raw)

def select_vulkan_device(devices: List[Dict[str, Any]]) -> int:
    nvidia = [i for i, d in enumerate(devices) if int(d["vendor_id"]) == NVIDIA_VENDOR_ID]
    if nvidia:
        disc = [i for i in nvidia if int(devices[i].get("device_type", -1)) == DISCRETE_GPU]
        return (disc or nvidia)[0]
    disc = [i for i, d in enumerate(devices) if int(d.get("device_type", -1)) == DISCRETE_GPU]
    if disc: return disc[0]
    if devices: return 0
    raise RuntimeError("MP_Liquid_Visualizer requires a Vulkan-capable GPU.")


def saver_render_cap(monitor_width: int, monitor_height: int) -> Tuple[int, int]:
    """The pre-reduction cap: 1920x1200, 1920x1080, or the panel's own size."""
    mw, mh = max(1, int(monitor_width)), max(1, int(monitor_height))
    if mw >= SAVER_MAX_WIDTH and mh >= SAVER_MAX_HEIGHT:
        return SAVER_MAX_WIDTH, SAVER_MAX_HEIGHT
    if mw >= SAVER_FALLBACK_WIDTH and mh >= SAVER_FALLBACK_HEIGHT:
        return SAVER_FALLBACK_WIDTH, SAVER_FALLBACK_HEIGHT
    return mw, mh


def saver_target_resolution(monitor_width: int, monitor_height: int) -> Tuple[int, int]:
    """The pixels actually shaded for one saver screen.

    The cap above is the contract ceiling; this applies the 80% pixel budget on
    top of it. Scaling both axes by sqrt keeps the aspect ratio, so the picture
    is identical, just cheaper to draw.
    """
    width, height = saver_render_cap(monitor_width, monitor_height)
    scale = math.sqrt(SAVER_PIXEL_SCALE)
    return (max(1, int(width * scale) & ~1), max(1, int(height * scale) & ~1))


def saver_screen_plan(monitors: List[Tuple[str, Tuple[int, int, int, int]]]) -> List[Dict[str, Any]]:
    """Build one screensaver placement per connected monitor.

    Each entry carries the monitor's desktop rect (for window placement) and
    the capped render size the visualizer should draw at.
    """
    plan: List[Dict[str, Any]] = []
    for index, (name, rect) in enumerate(monitors):
        try:
            x, y, w, h = (int(v) for v in rect)
        except (TypeError, ValueError):
            continue
        if w < MIN_WINDOW_SIDE or h < MIN_WINDOW_SIDE:
            continue
        rw, rh = saver_render_cap(w, h)
        plan.append({
            "index": index,
            "name": name,
            "bounds": [x, y, w, h],
            "render": [rw, rh],
        })
    return plan


class LiquidVisualizerVulkanRenderer(MonitorSpanMixin, RandomPresetMixin, PlayerBondMixin,
                                     ZWindowCycleMixin):
    width = WINDOW_WIDTH
    height = WINDOW_HEIGHT

    @property
    def preset(self) -> Dict[str, Any]:
        return self._preset

    @preset.setter
    def preset(self, value: Dict[str, Any]) -> None:
        """Keep the presets' shader id cached as a float.

        ``_write_ubo`` runs every frame and publishes the preset id as part of
        the uniform block, so converting it once per preset switch avoids an
        int lookup and a float conversion per frame.
        """
        self._preset = value
        self._preset_id_float = float(value.get("id", 0)) if isinstance(value, dict) else 0.0

    def __init__(self, preset_name: Optional[str] = None, fullscreen: bool = False, target_4k: bool = False,
                 span_bounds: Optional[Tuple[int, int, int, int]] = None, span_role: str = "",
                 saver_render: Optional[Tuple[int, int]] = None):
        self.preset = get_active_preset(preset_name)
        # A preset named on the command line is a deliberate choice, so the
        # player-bond sync must not drag this window back to the player's
        # preset. Without the pin, ``--preset 3`` opened the saved P2 river.
        # "random" is not a choice: it must keep following the player bond and
        # its own auto-advance, or three launchers that pass ``--preset random``
        # would freeze on the first pick.
        self._preset_pinned = bool(preset_name) and str(preset_name).strip().lower() not in _RAND_KEYS
        self.title = "MP Liquid Visualizer"
        self.target_4k = target_4k
        self.fullscreen_on_start = fullscreen or target_4k
        self._user_toggled_windowed = self.should_close = self.mouse_down = self._drag_active = self.is_fullscreen = self._resize = self._alive = self._is_4k_cached = False
        self._last_monitor = self._readback_ptr = None
        # F10/F11 monitor span support. "owner" is the window the user started
        # on; "spawned" windows are the extra copies it created.
        self._init_span_state(span_bounds, span_role)
        # Screensaver mode draws fullscreen but marches at a capped resolution,
        # then blits up. None means "follow the normal per-platform rule".
        self._saver_render = (int(saver_render[0]), int(saver_render[1])) if saver_render else None
        self.device_name = ""
        self.vendor_id = self._frame = self._swapchain = self._tex_image = self._tex_memory = self._tex_view = self._tex_sampler = self._readback_buffer = self._readback_memory = self._readback_bytes = 0
        self.device_type = -1
        self.format = FORMAT_B8G8R8A8_UNORM
        self.cursor = (0.0, 0.0)
        self._drag_origin = self._drag_press_screen = (0, 0)
        self._last_click_at = 0.0
        self._last_click_pos: Optional[Tuple[int, int]] = None
        vr_side = _vr_visualizer_side()
        if vr_side:
            # VR Mode: one large square centered behind the MP Liquid Player.
            self._windowed_size = (int(vr_side), int(vr_side))
            self._windowed_offset = _vr_visualizer_offset()
        elif _IS_MAC:
            try:
                from liquid_player_visualizer import macos_liquid_player_window_size
            except ImportError:
                from scripts.liquid_player_visualizer import macos_liquid_player_window_size
            player_w, player_h = macos_liquid_player_window_size()
            self._windowed_size = (int(player_w), int(player_h))
            # Same corner offset the fitter uses when the square fits. The
            # size matches the Liquid Player; this only keeps the old position.
            self._windowed_offset = (160, 80)
        elif _IS_LINUX:
            try:
                from liquid_player_visualizer import linux_visualizer_match_window_size
            except ImportError:
                from scripts.liquid_player_visualizer import linux_visualizer_match_window_size
            player_w, player_h = linux_visualizer_match_window_size()
            self._windowed_size = (int(player_w), int(player_h))
            # The offset stays the historical corner value; the window is moved
            # to the centre of the main monitor once it exists (see
            # place_on_main_screen with window_size below).
            self._windowed_offset = (72, 64)
        else:
            fitted_w, fitted_h, fitted_x, fitted_y = fit_square_on_main(preferred_window_edge())
            self._windowed_size = (int(fitted_w), int(fitted_h))
            self._windowed_offset = (int(fitted_x), int(fitted_y))
        if span_bounds:
            # F10/F11 spawn: start on the assigned monitor, sized to that
            # monitor, before the two-second delayed fullscreen switch.
            bx, by, bw, bh = (int(v) for v in span_bounds)
            cover = min(bw, bh)
            self._windowed_size = (cover, cover)
            self._windowed_offset = (bx + (bw - cover) // 2, by + (bh - cover) // 2)
        self._player_match_at = 0.0
        # Bond to the Liquid Player. The companion window the player starts is
        # locked behind it; a window opened later stays free.
        self._init_player_bond()
        # Screensaver mode: any key or mouse input wakes and closes the window.
        self.screensaver = False
        self._wake_event = False
        # R toggles random mode: one new random preset per minute.
        self.init_random_mode()
        # The window shares the Liquid Player's rounded silhouette, so the
        # player's corners do not expose square visualizer wedges behind it.
        self._shaper = RoundedWindowShaper(DEFAULT_CORNER_RADIUS)
        half_side_w = max(MIN_WINDOW_SIDE, int(self._windowed_size[0]) // 2)
        half_side_h = max(MIN_WINDOW_SIDE, int(self._windowed_size[1]) // 2)
        self._default_windowed_size = tuple(self._windowed_size)
        self._default_windowed_offset = tuple(self._windowed_offset)
        self._half_windowed_size = (half_side_w, half_side_h)
        self._half_windowed_offset = (
            int(self._windowed_offset[0]) + (self._windowed_size[0] - half_side_w) // 2,
            int(self._windowed_offset[1]) + (self._windowed_size[1] - half_side_h) // 2,
        )
        self._user_selected_window_mode = False
        self.window_mode = WINDOW_MODE_FULLSCREEN if self.fullscreen_on_start else WINDOW_MODE_DEFAULT
        # The Z cycle remembers the shape the window had when the user first
        # pressed Z on this window, which is what the third press restores.
        self._z_original_size: Optional[Tuple[int, int]] = None
        self._z_original_pos: Optional[Tuple[int, int]] = None
        self.width, self.height = self._windowed_size
        self._cur_pos = self._saved_window_pos = self._windowed_offset
        self._images, self._views, self._framebuffers, self._image_available, self._render_finished, self._fences, self._cmd = [], [], [], [], [], [], []
        self._extent = self._windowed_size
        self._march_extent = self._windowed_size
        self._needs_upscale = False
        self._can_blit = False
        self._march_image = self._march_memory = self._march_view = self._march_fb = self._march_pass = 0
        self._folded_spv = None
        self._preset_pipelines = {}
        # VisualizerUBO is 40 floats (res/audio0-2/bands0-3/preset/stream).
        # A 36-float staging buffer silently dropped the whole ``stream`` vec4
        # on the path where the mapped buffer is unavailable, so the river
        # presets lost their PID phase and heat.
        self._ubo_flat = (F32 * (sizeof(VisualizerUBO) // 4))()
        self._ubo_flat_ptr = byref(self._ubo_flat)
        # Hot-loop caches. The framebuffer size only changes when GLFW fires
        # its resize callback, so querying it every frame (a syscall into the
        # window system) is wasted work; the corner mask only has to be
        # reapplied when its key changes; and the preset id is written to the
        # UBO as a float every frame.
        self._fb_size: Optional[Tuple[int, int]] = None
        self._win_size: Optional[Tuple[int, int]] = None
        self._fb_query = (c_int(), c_int())
        self._win_query = (c_int(), c_int())
        self._size_lock_at = 0.0
        # The X11 window id and display pointer are stable per GLFW window.
        self._x11_handle: Optional[int] = None
        self._x11_display_handle: Any = None
        self._preset_id_float = float(self.preset.get("id", 0))
        # Written directly into the mapped uniform buffer when the driver
        # supports it, which removes a staging copy + memmove per frame.
        self._ubo_mapped = None
        self._march_width = float(self._march_extent[0])
        self._march_height = float(self._march_extent[1])

    @property
    def summary(self) -> str:
        return f"MP_Liquid_Visualizer Vulkan device: {self.device_name} (vendor 0x{self.vendor_id:04x}, {'discrete' if self.device_type == DISCRETE_GPU else 'gpu'}) | Preset: {self.preset['name']} | Window: {self.width}x{self.height} Fixed Borderless"

    def _apply_window_shape(self) -> bool:
        """Clip the window to the Liquid Player's rounded corners.

        The bonded window sits exactly behind the player at the same size, so
        without this the square corners showed as black wedges through the
        player's rounded ones. A screensaver, a VR backdrop and an unbonded
        fullscreen window keep their plain rectangle. A window bonded to the
        player stays rounded, including in the player's Full Screen.

        The shaper caches the last applied geometry, so a frame with nothing
        moved costs only the cache lookup. Both the window id and the live size
        handed to it are cached here as well.
        """
        shaper = getattr(self, "_shaper", None)
        window = getattr(self, "_window", None)
        if shaper is None or not window:
            return False
        x11_window = self.x11_window()
        if not window_corners_enabled(self):
            # Screensaver, VR and an unbonded fullscreen window fill their
            # area. A player-bonded window keeps the rounded silhouette,
            # including while the player is in Full Screen.
            return shaper.apply(width=1, height=1, enabled=False,
                                x11_window=x11_window, x11_display=self.x11_display(),
                                win32_window=self.win32_window(), cocoa_window=self.cocoa_window())
        width, height = self._live_window_size()
        return shaper.apply(
            width=width,
            height=height,
            enabled=True,
            x11_window=x11_window,
            x11_display=self.x11_display(),
            win32_window=self.win32_window(),
            cocoa_window=self.cocoa_window(),
        )

    def _live_window_size(self) -> Tuple[int, int]:
        """The window's real size from GLFW, not the logical target size.

        ``window_size()`` reports ``_windowed_size`` while windowed, which can
        be a frame ahead of the window manager. The corner mask has to match
        the pixels GLFW actually owns. ``_on_ws`` keeps this cached as the
        window manager reports changes.
        """
        size = getattr(self, "_win_size", None)
        if size is not None:
            return size
        g, w = getattr(self, "_glfw", None), getattr(self, "_window", None)
        if g is not None and w:
            try:
                lw, lh = getattr(self, "_win_query", None) or (c_int(), c_int())
                g.glfwGetWindowSize(w, byref(lw), byref(lh))
                if lw.value >= 8 and lh.value >= 8:
                    size = (int(lw.value), int(lh.value))
                    self._win_size = size
                    self._win_query = (lw, lh)
                    return size
            except Exception:
                pass
        size = getattr(self, "_windowed_size", None) or (self.width, self.height)
        return max(8, int(size[0])), max(8, int(size[1]))

    def _set_windowed_size(self, width: int, height: int, apply: bool = False) -> None:
        width, height = int(width), int(height)
        if width < 64 or height < 64:
            return
        if (width, height) == tuple(self._windowed_size) and not apply:
            return
        # The corner mask is built from `_win_size`, which `_live_window_size`
        # prefers over `_windowed_size`. A bond resize goes through here, and
        # the window-manager size callback can land a frame later or not at
        # all, so without this the mask kept the previous window's shape and
        # the old corners stayed square on the new rectangle -- exactly what a
        # bonded visualizer showed after the player switched to Vertical.
        self._win_size = (width, height)
        changed = (width, height) != tuple(self._windowed_size)
        self._windowed_size = (width, height)
        if not self.is_fullscreen:
            self.width, self.height = width, height
        window = getattr(self, "_window", None)
        glfw = getattr(self, "_glfw", None)
        if not apply or not window or not glfw or self.is_fullscreen:
            return
        if not changed:
            return
        try:
            glfw.glfwSetWindowSizeLimits(window, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE)
        except Exception:
            pass
        glfw.glfwSetWindowSize(window, width, height)
        try:
            glfw.glfwSetWindowSizeLimits(window, width, height, width, height)
        except Exception:
            pass
        self._resize = True

    def _apply_bonded_size_limits(self, width: int, height: int) -> None:
        """Pin the size while bonded, so the window cannot be resized away."""
        window = getattr(self, "_window", None)
        glfw = getattr(self, "_glfw", None)
        if not window or not glfw:
            return
        try:
            glfw.glfwSetWindowSizeLimits(window, int(width), int(height),
                                         int(width), int(height))
        except Exception:
            pass

    def _match_player_window(self, wait: bool = False) -> None:
        """Use the fitted player window, or the MP Gui window when MP Gui started this visualizer."""
        if _vr_visualizer_side() or self._span_role == ROLE_SPAWNED:
            # VR Mode: the backdrop keeps its own square. It must not adopt the player's size.
            # A spawned F10/F11 window is pinned to its own monitor instead.
            return
        if not wait:
            now = time.monotonic()
            if now < getattr(self, "_player_match_at", 0.0):
                return
            self._player_match_at = now + 0.2
        try:
            from liquid_player_visualizer import (
                read_published_gui_window_size,
                read_published_player_window_size,
                visualizer_matches_gui,
                wait_for_published_gui_window_size,
                wait_for_published_player_window_size,
            )
        except ImportError:
            from scripts.liquid_player_visualizer import (
                read_published_gui_window_size,
                read_published_player_window_size,
                visualizer_matches_gui,
                wait_for_published_gui_window_size,
                wait_for_published_player_window_size,
            )
        match_gui = visualizer_matches_gui()
        if wait and _IS_LINUX and not self.target_4k and not self.fullscreen_on_start:
            size = wait_for_published_gui_window_size() if match_gui else wait_for_published_player_window_size()
        else:
            size = read_published_gui_window_size() if match_gui else read_published_player_window_size()
        if not size:
            return
        self._set_windowed_size(size[0], size[1], apply=bool(getattr(self, "_window", None)))

    def open(self):
        # The player refits after its font is measured. Wait for that size
        # before the window is shown, or the visualizer stays at the guess.
        try:
            from windows_taskbar_icon import claim_current_app
        except ImportError:
            from scripts.windows_taskbar_icon import claim_current_app
        claim_current_app()
        self._match_player_window(wait=True)
        self._silence_overlays()
        self._x11 = None
        if not is_windows() and not is_macos():
            try:
                self._x11 = ctypes.CDLL("libX11.so.6")
                self._x11.XInitThreads.restype = c_int
                self._x11.XInitThreads()
                self._bind_x11()
            except Exception:
                self._x11 = None

        self._glfw = load_glfw_dll()
        self._bind_glfw()
        if self._x11 is not None and hasattr(self._glfw, "glfwInitHint"):
            try: self._glfw.glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_X11)
            except Exception: pass

        if not self._glfw.glfwInit(): raise RuntimeError("glfwInit failed")
        if not self._glfw.glfwVulkanSupported():
            if _IS_MAC:
                raise RuntimeError(
                    "GLFW reports Vulkan is unavailable. Install MoltenVK and the Vulkan loader "
                    "(brew install molten-vk vulkan-loader), then open MP Liquid Visualizer again."
                )
            raise RuntimeError("GLFW reports Vulkan is unavailable")

        self._window = self._create_window()
        try:
            from windows_taskbar_icon import apply_process_windows
        except ImportError:
            from scripts.windows_taskbar_icon import apply_process_windows
        apply_process_windows()
        if _IS_MAC:
            try:
                from liquid_glass_opengl import raise_macos_process
            except ImportError:
                from scripts.liquid_glass_opengl import raise_macos_process
            raise_macos_process()
        if not self.target_4k and not _IS_WIN and not _IS_MAC and self._span_role != ROLE_SPAWNED:
            try:
                offset_x, offset_y = self._windowed_offset
                place_on_main_screen(
                    self.set_window_pos,
                    self.x11_window() or 0,
                    offset_x,
                    offset_y,
                    title_contains=self.title,
                    window_size=self._windowed_size,
                )
            except Exception:
                pass
        self._apply_window_shape()
        self._bind_input()
        self._vulkan = load_vulkan_dll()
        self._bind_loader()
        self._create_instance()
        self._load_instance()

        surface = U64()
        _check(self._glfw.glfwCreateWindowSurface(self._instance, self._window, None, byref(surface)), "glfwCreateWindowSurface")
        self._surface = surface.value

        self._pick_device()
        self._create_device()
        self._load_device()
        self._create_swapchain()
        self._create_commands()
        self._create_cover_texture()
        self._create_pipeline()
        self._create_descriptors()
        self._init_hotloop_structs()
        self._alive = True

        if getattr(self, "fullscreen_on_start", False):
            self.toggle_fullscreen()
        if self._span_role == ROLE_SPAWNED:
            # Start the two-second clock once the window is actually on screen,
            # not while Vulkan is still initialising.
            self._span_fullscreen_at = time.monotonic() + SPAN_FULLSCREEN_DELAY
        return self

    def _silence_overlays(self):
        os.environ.update({
            "DISABLE_MANGOHUD": "1", "MANGOHUD": "0", "DISABLE_VKBASALT": "1", "GALLIUM_HUD": "", "DXVK_HUD": "0",
            "VK_LOADER_LAYERS_DISABLE": "VK_LAYER_MANGOHUD_overlay_x86_64,VK_LAYER_MANGOHUD_overlay_x86,VK_LAYER_VKBASALT_post_processing,VK_LAYER_OBS_vkcapture_64,VK_LAYER_VALVE_steam_overlay_64,VK_LAYER_VALVE_steam_fossilize_64,VK_LAYER_MESA_overlay"
        })

    def _bind_x11(self):
        self._x11.XDefaultRootWindow.argtypes, self._x11.XDefaultRootWindow.restype = [VP], U64
        self._x11.XQueryPointer.argtypes = [VP, U64, POINTER(U64), POINTER(U64), POINTER(c_int), POINTER(c_int), POINTER(c_int), POINTER(c_int), POINTER(U32)]
        self._x11.XQueryPointer.restype = c_int

    def _bind_glfw(self):
        g, CI, PI = self._glfw, c_int, POINTER(c_int)
        for name, res, args in (
            ("glfwInit", CI, []), ("glfwInitHint", None, [CI, CI]), ("glfwWindowHint", None, [CI, CI]),
            ("glfwVulkanSupported", CI, []), ("glfwCreateWindow", VP, [CI, CI, CP, VP, VP]), ("glfwDestroyWindow", None, [VP]),
            ("glfwTerminate", None, []), ("glfwPollEvents", None, []), ("glfwWindowShouldClose", CI, [VP]),
            ("glfwSetWindowShouldClose", None, [VP, CI]), ("glfwSetWindowPos", None, [VP, CI, CI]),
            ("glfwSetWindowSize", None, [VP, CI, CI]), ("glfwSetWindowSizeLimits", None, [VP, CI, CI, CI, CI]),
            ("glfwGetWindowSize", None, [VP, PI, PI]), ("glfwGetWindowPos", None, [VP, PI, PI]),
            ("glfwSetWindowSizeCallback", VP, [VP, VP]),
            ("glfwGetFramebufferSize", None, [VP, PI, PI]), ("glfwGetPrimaryMonitor", VP, []),
            ("glfwGetMonitors", POINTER(VP), [PI]), ("glfwGetMonitorPos", None, [VP, PI, PI]),
            ("glfwGetVideoMode", POINTER(GLFWvidmode), [VP]), ("glfwGetMonitorName", CP, [VP]),
            ("glfwSetWindowMonitor", None, [VP, VP, CI, CI, CI, CI, CI]),
            ("glfwGetRequiredInstanceExtensions", POINTER(CP), [POINTER(U32)]),
            ("glfwCreateWindowSurface", CI, [VP, VP, VP, POINTER(U64)]),
            ("glfwSetKeyCallback", VP, [VP, VP]), ("glfwSetMouseButtonCallback", VP, [VP, VP]),
            ("glfwSetCursorPosCallback", VP, [VP, VP]), ("glfwSetFramebufferSizeCallback", VP, [VP, VP]),
            ("glfwSetWindowPosCallback", VP, [VP, VP]), ("glfwSetWindowAttrib", None, [VP, CI, CI]),
            ("glfwGetWindowAttrib", CI, [VP, CI]), ("glfwRestoreWindow", None, [VP]), ("glfwFocusWindow", None, [VP]),
            # The Liquid Player's Visualization button hides and shows the
            # companion through these; hiding keeps the context and the bond.
            ("glfwHideWindow", None, [VP]), ("glfwShowWindow", None, [VP]),
            ("glfwSetWindowIconifyCallback", VP, [VP, VP]), ("glfwWindowHintString", None, [CI, CP]),
            ("glfwGetWin32Window", VP, [VP]), ("glfwGetCocoaWindow", VP, [VP]),
            ("glfwGetX11Display", VP, [VP]), ("glfwGetX11Window", U64, [VP]),
        ):
            if hasattr(g, name):
                try:
                    fn = getattr(g, name)
                    fn.restype, fn.argtypes = res, args
                except Exception: pass

    def win32_window(self):
        # Probe the live platform: returning a host-platform snapshot means the
        # Mac/Windows branches cannot be exercised (or cross-checked) anywhere
        # else, and the guards below are the only thing keeping a GLFW call off
        # a platform where it does not exist.
        if not is_windows() or not getattr(self, "_window", 0):
            return 0
        glfw = getattr(self, "_glfw", None)
        if glfw is None or not hasattr(glfw, "glfwGetWin32Window"):
            return 0
        return glfw.glfwGetWin32Window(self._window)

    def cocoa_window(self):
        if not is_macos() or not getattr(self, "_window", 0):
            return 0
        glfw = getattr(self, "_glfw", None)
        if glfw is None or not hasattr(glfw, "glfwGetCocoaWindow"):
            return 0
        return glfw.glfwGetCocoaWindow(self._window)
    def x11_window(self):
        # A GLFW window's X11 id never changes while it is alive, so the first
        # lookup is cached. This is called several times per frame by the
        # corner mask and the player-bond logic.
        if not is_windows() and not is_macos() and getattr(self, "_window", None):
            cached = getattr(self, "_x11_handle", None)
            if cached is not None:
                return cached
            if hasattr(self._glfw, "glfwGetX11Window"):
                try:
                    self._x11_handle = int(self._glfw.glfwGetX11Window(self._window))
                    return self._x11_handle
                except Exception:
                    pass
            self._x11_handle = 0
        return 0
    def x11_display(self):
        if not is_windows() and not is_macos() and getattr(self, "_window", None):
            cached = getattr(self, "_x11_display_handle", None)
            if cached is not None:
                return cached
            if hasattr(self._glfw, "glfwGetX11Display"):
                try:
                    self._x11_display_handle = self._glfw.glfwGetX11Display(self._window)
                    return self._x11_display_handle
                except Exception:
                    pass
            self._x11_display_handle = 0
        return None

    def _create_window(self):
        g = self._glfw
        # A locked companion opens straight onto the player it sits behind, so
        # it never flashes in the corner and then snaps into place.
        bond_geometry = None
        if not getattr(self, "_saver_bounds", None) and not getattr(self, "_span_bounds", None):
            bond_geometry = self._bond_initial_geometry()
        bonded_start = bool(bond_geometry)
        if _IS_LINUX and not bonded_start and not getattr(self, "_bond_detached", False):
            # Only the owned companion withholds focus. A window the user
            # opened with Z (``_bond_detached``) is their own window: it must
            # take focus and come to the front, or it looks like nothing
            # happened. This used to read the state file unconditionally, so
            # every Z window opened unfocused while a companion was active.
            try:
                from liquid_player_visualizer import read_player_visualizer_state
                bonded_start = bool(read_player_visualizer_state().get("active"))
            except Exception:
                pass
        focus = GLFW_FALSE if bonded_start else GLFW_TRUE
        # The owned companion opens unmapped when the Visualization button is
        # already off, so no frame flashes before the first poll hides it.
        visible = GLFW_FALSE if self._bond_should_start_hidden() else GLFW_TRUE
        for k, v in ((GLFW_CLIENT_API, GLFW_NO_API), (GLFW_RESIZABLE, GLFW_FALSE), (GLFW_DECORATED, GLFW_FALSE),
                     (GLFW_FOCUS_ON_SHOW, focus), (GLFW_VISIBLE, visible), (GLFW_FOCUSED, focus), (GLFW_AUTO_ICONIFY, GLFW_FALSE)):
            g.glfwWindowHint(k, v)
        if hasattr(g, "glfwWindowHintString"):
            try:
                g.glfwWindowHintString(0x00024001, b"MP_Visualizer")
                g.glfwWindowHintString(0x00024002, b"mp_visualizer")
            except Exception: pass

        ww, wh = self._windowed_size
        if bond_geometry:
            ww = max(MIN_WINDOW_SIDE, int(bond_geometry[2]))
            wh = max(MIN_WINDOW_SIDE, int(bond_geometry[3]))
            self._windowed_size = (ww, wh)
        w = g.glfwCreateWindow(ww, wh, self.title.encode("utf-8"), None, None)
        if not w: raise RuntimeError("GLFW could not open a borderless window for Vulkan")
        self._companion_visible = bool(visible)
        if hasattr(g, "glfwSetWindowAttrib"):
            try: g.glfwSetWindowAttrib(w, GLFW_AUTO_ICONIFY, GLFW_FALSE)
            except Exception: pass
        try: g.glfwSetWindowSizeLimits(w, ww, wh, ww, wh)
        except Exception: pass

        saver_bounds = getattr(self, "_saver_bounds", None)
        if saver_bounds:
            # Screensaver: sit exactly on the assigned monitor and size the
            # window to that monitor's full desktop rect.
            bx, by = int(saver_bounds[0]), int(saver_bounds[1])
            bw, bh = max(MIN_WINDOW_SIDE, int(saver_bounds[2])), max(MIN_WINDOW_SIDE, int(saver_bounds[3]))
            try:
                g.glfwSetWindowSize(w, bw, bh)
            except Exception:
                pass
            g.glfwSetWindowPos(w, bx, by)
            self._cur_pos = (bx, by)
            self.width, self.height = bw, bh
            return w

        if bond_geometry:
            # Exact player origin in GLFW's own coordinate space, verbatim.
            bx, by = int(bond_geometry[0]), int(bond_geometry[1])
            g.glfwSetWindowPos(w, bx, by)
            self._cur_pos = (bx, by)
            self.width, self.height = ww, wh
            return w

        ox, oy = self._windowed_offset
        ix, iy = window_launch_origin(ox, oy)
        if _vr_visualizer_side():
            # VR Mode places the backdrop itself; do not move it to the corner.
            ix, iy = int(ox), int(oy)
        if self._span_bounds:
            # F10/F11: the spawner passed exact monitor bounds in GLFW's own
            # coordinate space, so place it verbatim instead of re-mapping it.
            ix, iy = int(ox), int(oy)
        if getattr(self, "target_4k", False):
            m4k = self._find_4k_monitor()
            if m4k:
                mx, my = c_int(), c_int()
                g.glfwGetMonitorPos(m4k, byref(mx), byref(my))
                ix, iy = mx.value, my.value
        cascade_x, cascade_y = visualizer_cascade_offset()
        if cascade_x or cascade_y:
            ix, iy = clamp_visualizer_origin(
                g, (ix + cascade_x, iy + cascade_y), (ww, wh))
        g.glfwSetWindowPos(w, ix, iy)
        self._cur_pos = (ix, iy)
        return w

    def apply_saver_geometry(self) -> None:
        """Resize and move an already-open window onto its screensaver monitor."""
        bounds = getattr(self, "_saver_bounds", None)
        if not bounds or not getattr(self, "_window", None):
            return
        g = getattr(self, "_glfw", None)
        if not g:
            return
        bx, by = int(bounds[0]), int(bounds[1])
        bw, bh = max(MIN_WINDOW_SIDE, int(bounds[2])), max(MIN_WINDOW_SIDE, int(bounds[3]))
        try:
            g.glfwSetWindowSizeLimits(self._window, GLFW_DONT_CARE, GLFW_DONT_CARE,
                                      GLFW_DONT_CARE, GLFW_DONT_CARE)
        except Exception:
            pass
        try:
            g.glfwSetWindowSize(self._window, bw, bh)
            g.glfwSetWindowPos(self._window, bx, by)
        except Exception:
            pass
        self.width, self.height = bw, bh
        self._cur_pos = (bx, by)
        self._resize = True

    def _bind_input(self):
        self._on_key_cb = CFUNCTYPE(None, VP, c_int, c_int, c_int, c_int)(self._on_key)
        self._on_mouse_cb = CFUNCTYPE(None, VP, c_int, c_int, c_int)(self._on_mouse)
        self._on_cursor_cb = CFUNCTYPE(None, VP, c_double, c_double)(self._on_cursor)
        self._on_fb_cb = CFUNCTYPE(None, VP, c_int, c_int)(self._on_fb)
        self._on_ws_cb = CFUNCTYPE(None, VP, c_int, c_int)(self._on_ws)
        self._on_pos_cb = CFUNCTYPE(None, VP, c_int, c_int)(self._on_pos)
        self._on_iconify_cb = CFUNCTYPE(None, VP, c_int)(self._on_iconify)

        g, w = self._glfw, self._window
        g.glfwSetKeyCallback(w, cast(self._on_key_cb, VP))
        g.glfwSetMouseButtonCallback(w, cast(self._on_mouse_cb, VP))
        g.glfwSetCursorPosCallback(w, cast(self._on_cursor_cb, VP))
        g.glfwSetFramebufferSizeCallback(w, cast(self._on_fb_cb, VP))
        if hasattr(g, "glfwSetWindowSizeCallback"):
            g.glfwSetWindowSizeCallback(w, cast(self._on_ws_cb, VP))
        g.glfwSetWindowPosCallback(w, cast(self._on_pos_cb, VP))
        if hasattr(g, "glfwSetWindowIconifyCallback"):
            g.glfwSetWindowIconifyCallback(w, cast(self._on_iconify_cb, VP))
        # Seed the caches from the freshly created window so the first frame
        # does not have to ask GLFW for them.
        size = self._win_query
        g.glfwGetWindowSize(w, byref(size[0]), byref(size[1]))
        if size[0].value > 0 and size[1].value > 0:
            self._win_size = (int(size[0].value), int(size[1].value))
        fb = self._fb_query
        g.glfwGetFramebufferSize(w, byref(fb[0]), byref(fb[1]))
        if fb[0].value > 0 and fb[1].value > 0:
            self._fb_size = (int(fb[0].value), int(fb[1].value))
        self._is_4k_cached = self.is_4k_display()

    def _on_iconify(self, _w, iconified):
        if iconified and self.is_fullscreen and hasattr(self._glfw, "glfwRestoreWindow"):
            try: self._glfw.glfwRestoreWindow(self._window)
            except Exception: pass

    def _on_key(self, _w, key, _sc, action, _mods):
        if action != GLFW_PRESS: return
        if self.screensaver:
            # Screensaver swallows every keypress: the first one only wakes it.
            self._wake_event = True
            self.request_close()
            return
        if key == GLFW_KEY_ESCAPE:
            self.request_close()
        elif key == GLFW_KEY_Q:
            if not self._player_bonded: self.request_close()
        elif self.handle_span_key(key):
            # F10 spans every other monitor with the current preset; F11 does
            # the same with a random preset per spawned window. Pressing either
            # key again closes the spawned windows and keeps this one.
            return
        elif key == GLFW_KEY_Z:
            # Z cycles: fullscreen -> half size -> default size.
            self._cycle_window_mode_for_user()
        elif key == GLFW_KEY_H:
            # Hidden Mode: hide or restore every MP window.
            try:
                import mp_hidden_mode as hidden
                hidden.toggle()
            except Exception:
                pass
        elif key == GLFW_KEY_R:
            # R toggles random mode: switch to a new random preset every
            # RANDOM_PRESET_INTERVAL seconds. Pressing it again stops the
            # rotation and leaves the current preset on screen.
            forward = self.toggle_random_mode()
            print(f"[LiquidVisualizer] Random mode {'on' if forward else 'off'}",
                  file=sys.stderr)
        elif key == GLFW_KEY_W:
            # W opens an MP Black Glass pane at exactly this window's size, so
            # the visualizer offers the same W as the player, MP Gui and the
            # mixer it sits behind.
            self._open_black_glass_pane()
        elif key == 75 and (_mods & 1):
            if is_windows():
                # No WINDOWTITLE sweep: the player titles its console "MP Audio
                # Player" and runs inside the manager's terminal, so that filter
                # matched the manager and closed its window. Stop the process by
                # its command line instead.
                subprocess.run('powershell.exe -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like \'*MP_Audio_Player*\' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }" >nul 2>&1', shell=True)
            else:
                subprocess.run('pkill -9 -f "MP_Audio_Player"', shell=True)
        elif GLFW_KEY_1 <= key <= GLFW_KEY_9:
            idx = key - GLFW_KEY_1
            slots = presets_by_slot()
            if 0 <= idx < len(slots): self.switch_preset(slots[idx])
        elif key in (GLFW_KEY_EQUAL, GLFW_KEY_KP_ADD, GLFW_KEY_MINUS, GLFW_KEY_KP_SUBTRACT):
            # Cycle through every preset. This binding lives only in the MP
            # Visualizer window — the MP Liquid Player already owns +/- for its
            # own volume and mode controls, so it must never share these keys.
            forward = key in (GLFW_KEY_EQUAL, GLFW_KEY_KP_ADD)
            nxt = cycle_preset(self.preset, 1 if forward else -1)
            if nxt is not None: self.switch_preset(nxt)
        elif key in (GLFW_KEY_LEFT, GLFW_KEY_RIGHT):
            # Left/Right step through the whole library too, wrapping at both
            # ends. These preset keys live only in this window: the MP Liquid
            # Player keeps its own Left/Right for ±10 s seeking, so an arrow
            # pressed there can never change the theme out from under a video.
            nxt = cycle_preset(self.preset, 1 if key == GLFW_KEY_RIGHT else -1)
            if nxt is not None: self.switch_preset(nxt)

    def is_4k_display(self, mon=None) -> bool:
        g = getattr(self, "_glfw", None)
        if not g: return False
        mon = mon or self._current_monitor()
        if not mon: return False
        try:
            mp = g.glfwGetVideoMode(mon)
            if mp and (mp.contents.width >= FOUR_K_MIN_WIDTH or mp.contents.height >= FOUR_K_MIN_HEIGHT): return True
            if hasattr(g, "glfwGetMonitorName"):
                nb = g.glfwGetMonitorName(mon)
                if nb and any(k in nb.decode("utf-8", errors="ignore").lower() for k in ("4k", "uhd", "hisense")): return True
        except Exception: pass
        return False

    def _find_4k_monitor(self):
        g = getattr(self, "_glfw", None)
        if not g: return None
        try:
            c = c_int()
            mons = g.glfwGetMonitors(byref(c))
            if mons and c.value > 0:
                for i in range(c.value):
                    if self.is_4k_display(mons[i]): return mons[i]
        except Exception: pass
        return None

    def _current_monitor(self):
        """The monitor under this window, not the primary one.

        The Vulkan and OpenGL renderers must both fullscreen onto the display
        the user moved the window to. The overlap calculation lives in
        :class:`MonitorSpanMixin`, which uses the live GLFW position and size;
        duplicating it here let the two backends drift apart.
        """
        if not getattr(self, "_window", None) or not getattr(self, "_glfw", None):
            return None
        g = self._glfw
        try:
            mon, _rect = self._window_monitor()
            if mon is not None:
                return mon
        except Exception:
            pass
        try:
            return g.glfwGetPrimaryMonitor()
        except Exception:
            return None

    def toggle_fullscreen(self) -> bool:
        if not getattr(self, "_window", None) or not getattr(self, "_glfw", None):
            self.is_fullscreen = not self.is_fullscreen
            self.width, self.height = (RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT) if self.is_fullscreen else self._windowed_size
            return self.is_fullscreen

        g, w = self._glfw, self._window
        self._drag_active = False
        if not self.is_fullscreen:
            self._saved_window_pos = self.window_pos()
            mon = self.span_monitor() or self._current_monitor()
            fw, fh, ref = RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT, 60
            if mon:
                mp = g.glfwGetVideoMode(mon)
                if mp:
                    md = mp.contents
                    if not (self.is_4k_display(mon) or md.width >= FOUR_K_MIN_WIDTH or md.height >= FOUR_K_MIN_HEIGHT) and md.width > 0 and md.height > 0:
                        fw, fh = int(md.width), int(md.height)
                    if md.refreshRate > 0: ref = int(md.refreshRate)
            self.is_fullscreen, self._user_toggled_windowed = True, False
            self.width, self.height = fw, fh
            try: g.glfwSetWindowSizeLimits(w, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE)
            except Exception: pass
            if mon: g.glfwSetWindowMonitor(w, mon, 0, 0, fw, fh, ref)
            else:
                g.glfwSetWindowPos(w, 0, 0)
                g.glfwSetWindowSize(w, fw, fh)
            if hasattr(g, "glfwSetWindowAttrib"):
                try:
                    g.glfwSetWindowAttrib(w, GLFW_AUTO_ICONIFY, GLFW_FALSE)
                    g.glfwSetWindowAttrib(w, GLFW_FLOATING, GLFW_TRUE)
                except Exception: pass
            self._resize = True
        else:
            rx, ry = getattr(self, "_saved_window_pos", self._windowed_offset)
            ww, wh = self._windowed_size
            self.is_fullscreen, self._user_toggled_windowed = False, True
            self.width, self.height = ww, wh
            if hasattr(g, "glfwSetWindowAttrib"):
                try: g.glfwSetWindowAttrib(w, GLFW_FLOATING, GLFW_FALSE)
                except Exception: pass
            g.glfwSetWindowMonitor(w, None, int(rx), int(ry), ww, wh, 0)
            try: g.glfwSetWindowSizeLimits(w, ww, wh, ww, wh)
            except Exception: pass
            g.glfwSetWindowSize(w, ww, wh)
            g.glfwSetWindowPos(w, int(rx), int(ry))
            self._cur_pos = (int(rx), int(ry))
            self._resize = True
            try: g.glfwPollEvents()
            except Exception: pass
        self._is_4k_cached = self.is_4k_display()
        return self.is_fullscreen

    def _toggle_fullscreen_for_user(self) -> bool:
        """Fullscreen toggle shared by a window double-click.

        While the visualizer is bonded behind the Liquid Player the window is
        owned by the player, so there is nothing to toggle. The locked
        companion must also never cover the player it sits behind.
        """
        if self._player_bonded or self._bond_is_locked():
            return self.is_fullscreen
        return self.toggle_fullscreen()

    # -- ZWindowCycleMixin primitives -------------------------------------
    def _z_window_size(self) -> Tuple[int, int]:
        """The live windowed size, not the constructor's guess.

        ``_windowed_size`` is what the per-frame size lock enforces and what
        the player bond keeps in step, so it is the shape the user is looking
        at when they first press Z.
        """
        return int(self._windowed_size[0]), int(self._windowed_size[1])

    def _z_window_pos(self) -> Tuple[int, int]:
        return self.window_pos()

    def _z_apply_windowed(self, width: int, height: int, x: int, y: int) -> None:
        """Place the borderless window at width/height/x/y and stay windowed."""
        self._set_windowed_size(int(width), int(height))
        self._leave_fullscreen_at((int(width), int(height)), (int(x), int(y)))

    def _leave_fullscreen_at(self, size: Tuple[int, int], offset: Tuple[int, int]) -> None:
        """Leave fullscreen (if needed) and place the borderless window at size/offset."""
        g, w = getattr(self, "_glfw", None), getattr(self, "_window", None)
        width, height = int(size[0]), int(size[1])
        x, y = int(offset[0]), int(offset[1])
        if g and w:
            if self.is_fullscreen:
                self._leave_fullscreen()
            try: g.glfwSetWindowSizeLimits(w, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE)
            except Exception: pass
            g.glfwSetWindowMonitor(w, None, x, y, width, height, 0)
            g.glfwSetWindowSize(w, width, height)
            g.glfwSetWindowPos(w, x, y)
            try: g.glfwSetWindowSizeLimits(w, width, height, width, height)
            except Exception: pass
        self.is_fullscreen = False
        self._user_toggled_windowed = True
        self.width, self.height = width, height
        self._cur_pos = self._saved_window_pos = (x, y)
        self._win_size = (width, height)
        self._resize = True

    def _leave_fullscreen(self) -> None:
        """Drop GLFW fullscreen attributes without resizing the window."""
        g, w = getattr(self, "_glfw", None), getattr(self, "_window", None)
        if not g or not w:
            return
        if hasattr(g, "glfwSetWindowAttrib"):
            try: g.glfwSetWindowAttrib(w, GLFW_FLOATING, GLFW_FALSE)
            except Exception: pass
        self._is_4k_cached = self.is_4k_display()

    def _screen_pointer(self) -> Tuple[int, int]:
        rx, ry = self.root_pointer()
        if rx or ry:
            return int(rx), int(ry)
        wx, wy = self.window_pos()
        return int(wx + self.cursor[0]), int(wy + self.cursor[1])

    def _take_double_click(self, x: int, y: int) -> bool:
        """Return True when this press completes a double-click, and consume it."""
        now = time.monotonic()
        last, at = self._last_click_at, self._last_click_pos
        if last > 0.0 and at is not None and now - last < DOUBLE_CLICK_SECONDS:
            if abs(x - at[0]) <= DOUBLE_CLICK_SLOP_PX and abs(y - at[1]) <= DOUBLE_CLICK_SLOP_PX:
                self._last_click_at, self._last_click_pos = 0.0, None
                return True
        self._last_click_at, self._last_click_pos = now, (int(x), int(y))
        return False

    def _on_mouse(self, _w, button, action, _mods):
        if self.screensaver:
            if action == GLFW_PRESS:
                self._wake_event = True
                self.request_close()
            return
        if button != 0:
            return
        self.mouse_down = action == GLFW_PRESS
        if not self.mouse_down:
            self._drag_active = False
            return
        rx, ry = self._screen_pointer()
        if self._take_double_click(rx, ry):
            # A double-click is a window action, never the start of a drag.
            self._drag_active = False
            self._toggle_fullscreen_for_user()
            return
        if not self.is_fullscreen:
            self._drag_active = True
            self._drag_origin = self.window_pos()
            self._drag_press_screen = (rx, ry)
        else:
            self._drag_active = False

    def _on_cursor(self, _w, x, y):
        if self.screensaver:
            # Ignore the first cursor event; GLFW reports a position as soon as
            # the window appears, which would close the saver immediately.
            if getattr(self, "_saver_cursor_primed", False):
                self._wake_event = True
                self.request_close()
            self._saver_cursor_primed = True
            return
        self.cursor = (float(x), float(y))
        if self._drag_active and self.mouse_down and not self.is_fullscreen:
            rx, ry = self.root_pointer()
            if rx or ry:
                self.set_window_pos(int(self._drag_origin[0] + (rx - self._drag_press_screen[0])), int(self._drag_origin[1] + (ry - self._drag_press_screen[1])))

    def _on_fb(self, _w, _fw, _fh):
        # GLFW owns the framebuffer-size truth: cache it here so draw() can be
        # a pure lookup instead of a per-frame round trip into the window
        # system. A zero size means the window is iconified/minimised.
        self._fb_size = (int(_fw), int(_fh)) if _fw > 0 and _fh > 0 else None
        self._resize = True

    def _on_ws(self, _w, width, height):
        # Mirror of _on_fb for the logical window size, which is what the
        # rounded-corner mask is built from.
        self._win_size = (int(width), int(height)) if width > 0 and height > 0 else None

    def _on_pos(self, _w, x, y):
        self._cur_pos = (int(x), int(y))
        cm = self._current_monitor()
        if cm != getattr(self, "_last_monitor", None):
            self._last_monitor = cm
            self._is_4k_cached = self.is_4k_display(cm)
            # An explicit Z choice (half/default) must survive a monitor change.
            if self._is_4k_cached and not self._user_selected_window_mode:
                self._user_toggled_windowed = False

    def root_pointer(self) -> Tuple[int, int]:
        if _IS_WIN:
            try:
                pt = _WinPOINT()
                if ctypes.windll.user32.GetCursorPos(byref(pt)): return int(pt.x), int(pt.y)
            except Exception: pass
            return self.window_pos()
        if not _IS_MAC:
            d = self.x11_display()
            if d and getattr(self, "_x11", None):
                try:
                    r, c, rx, ry, wx, wy, m = U64(), U64(), c_int(), c_int(), c_int(), c_int(), U32()
                    if self._x11.XQueryPointer(d, self._x11.XDefaultRootWindow(d), byref(r), byref(c), byref(rx), byref(ry), byref(wx), byref(wy), byref(m)):
                        return int(rx.value), int(ry.value)
                except Exception: pass
        try:
            wx, wy = self.window_pos()
            return int(wx + self.cursor[0]), int(wy + self.cursor[1])
        except Exception:
            return self.window_pos()

    def window_size(self) -> Tuple[int, int]:
        w, h = self._win_query
        self._glfw.glfwGetWindowSize(self._window, byref(w), byref(h))
        if not self.is_fullscreen: return self._windowed_size
        if self._is_4k_cached or w.value >= FOUR_K_MIN_WIDTH or h.value >= FOUR_K_MIN_HEIGHT:
            return RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT
        return int(w.value), int(h.value)

    def framebuffer_size(self) -> Tuple[int, int]:
        """Current drawable size, without a per-frame window-system round trip.

        ``_on_fb`` receives every framebuffer resize from GLFW, so the cached
        value is authoritative while the window is alive. Only when nothing
        has reported a size yet (first frame before any resize event) does
        this fall back to asking GLFW once.
        """
        size = self._fb_size
        if size is None:
            w, h = self._fb_query
            self._glfw.glfwGetFramebufferSize(self._window, byref(w), byref(h))
            size = (max(1, int(w.value)), max(1, int(h.value)))
            if w.value > 0 and h.value > 0:
                self._fb_size = size
        w, h = size
        if not self.is_fullscreen: return max(1, w), max(1, h)
        if self._is_4k_cached:
            return RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT
        # A 4K surface (a compositor that did not take the 1080p mode request,
        # or a TV left at 2160p) is drawn at 1080p and scaled by the swapchain,
        # so the march never runs at native 4K.
        try:
            from liquid_player_visualizer import fullscreen_render_cap
        except ImportError:
            from scripts.liquid_player_visualizer import fullscreen_render_cap
        return fullscreen_render_cap(max(1, w), max(1, h), True)

    def window_pos(self) -> Tuple[int, int]:
        if getattr(self, "_window", None) and getattr(self, "_glfw", None):
            try:
                x, y = c_int(), c_int()
                self._glfw.glfwGetWindowPos(self._window, byref(x), byref(y))
                self._cur_pos = (int(x.value), int(y.value))
            except Exception: pass
        return self._cur_pos

    def set_window_pos(self, x: int, y: int):
        self._cur_pos = (int(x), int(y))
        self._glfw.glfwSetWindowPos(self._window, int(x), int(y))

    def request_close(self):
        self.should_close = True
        if getattr(self, "_window", None): self._glfw.glfwSetWindowShouldClose(self._window, 1)

    # The window-size lock and player-bond checks only need to run a few times
    # a second: a user cannot drag the window faster than that, and the checks
    # cost a round trip into the window system. The event pump still runs
    # every frame, so input stays responsive.
    _GEOMETRY_POLL_INTERVAL = 0.05

    def poll(self) -> bool:
        g, w = self._glfw, self._window
        g.glfwPollEvents()
        if g.glfwWindowShouldClose(w): self.should_close = True
        now = time.monotonic()
        if now < getattr(self, "_size_lock_at", 0.0):
            return not self.should_close
        self._size_lock_at = now + self._GEOMETRY_POLL_INTERVAL
        self._sync_player_bond()
        self.poll_monitor_span()
        if getattr(self, "_saver_bounds", None):
            # Screensaver windows own their geometry: never let the player
            # bonding, 4K auto-fullscreen or window-mode lock resize them.
            return not self.should_close
        if self._span_role == ROLE_SPAWNED and not self.is_fullscreen:
            # A spawned F10/F11 window is placed and filled by the span timer;
            # the player bond, the 4K rule and the window-mode lock must not
            # drag it back to the owner's size or position. Once it is
            # fullscreen the normal fullscreen checks apply again.
            return not self.should_close
        if not self.is_fullscreen:
            if self._player_bonded and not getattr(self, "_user_selected_window_mode", False):
                # A bonded window follows the Liquid Player through Normal,
                # Mini, and Micro. Its size and position belong to the player,
                # so the default/half lock must not pull it back to the size
                # the visualizer had when it opened.
                self.width, self.height = self._windowed_size
            else:
                if not getattr(self, "_user_selected_window_mode", False):
                    self._match_player_window(wait=False)
                if self._is_4k_cached and not getattr(self, "_user_toggled_windowed", False):
                    self.toggle_fullscreen()
                else:
                    ww, wh = getattr(self, "_win_query", (c_int(), c_int()))
                    g.glfwGetWindowSize(w, byref(ww), byref(wh))
                    locked = self._half_windowed_size if self.window_mode == WINDOW_MODE_HALF else self._default_windowed_size
                    locked_w, locked_h = locked
                    if (ww.value, wh.value) != (locked_w, locked_h):
                        g.glfwSetWindowSize(w, locked_w, locked_h)
                        self._resize = True
                    self.width, self.height = locked_w, locked_h
        else:
            if hasattr(g, "glfwGetWindowAttrib") and hasattr(g, "glfwRestoreWindow"):
                try:
                    if g.glfwGetWindowAttrib(w, GLFW_ICONIFIED): g.glfwRestoreWindow(w)
                except Exception: pass
            ww, wh = self.window_size()
            if ww > 0 and wh > 0:
                self.width, self.height = (RENDER_1080P_WIDTH, RENDER_1080P_HEIGHT) if (self._is_4k_cached or ww >= FOUR_K_MIN_WIDTH or wh >= FOUR_K_MIN_HEIGHT) else (ww, wh)
        return not self.should_close

    def view_hidden(self) -> bool:
        """True while the window is minimized or hidden, so no frame can be seen.

        GLFW keeps both states from window-manager events, so these are local
        lookups rather than window-system round trips.
        """
        g, w = getattr(self, "_glfw", None), getattr(self, "_window", None)
        if g is None or not w or not hasattr(g, "glfwGetWindowAttrib"):
            return False
        try:
            return (g.glfwGetWindowAttrib(w, GLFW_ICONIFIED) == GLFW_TRUE
                    or g.glfwGetWindowAttrib(w, GLFW_VISIBLE) == GLFW_FALSE)
        except Exception:
            return False

    def _bind_loader(self):
        v = self._vulkan
        v.vkGetInstanceProcAddr.restype, v.vkGetInstanceProcAddr.argtypes = VP, [VP, CP]
        v.vkGetDeviceProcAddr.restype, v.vkGetDeviceProcAddr.argtypes = VP, [VP, CP]
        v.vkCreateInstance.restype, v.vkCreateInstance.argtypes = I32, [VP, VP, POINTER(VP)]
        if hasattr(v, "vkEnumerateInstanceExtensionProperties"):
            v.vkEnumerateInstanceExtensionProperties.restype, v.vkEnumerateInstanceExtensionProperties.argtypes = I32, [CP, POINTER(U32), VP]

    def _create_instance(self):
        c = U32()
        ptr = self._glfw.glfwGetRequiredInstanceExtensions(byref(c))
        names = [ptr[i] for i in range(c.value)]

        avail = set()
        if hasattr(self._vulkan, "vkEnumerateInstanceExtensionProperties"):
            ec = U32(0)
            self._vulkan.vkEnumerateInstanceExtensionProperties(None, byref(ec), None)
            if ec.value > 0:
                ap = (_VkExtProp * ec.value)()
                self._vulkan.vkEnumerateInstanceExtensionProperties(None, byref(ec), ap)
                avail = {p.extensionName.split(b"\x00")[0] for p in ap}

        flags = 0
        if b"VK_KHR_portability_enumeration" in avail or is_macos():
            if b"VK_KHR_portability_enumeration" not in names: names.append(b"VK_KHR_portability_enumeration")
            flags |= VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR
        if b"VK_KHR_get_physical_device_properties2" in avail and b"VK_KHR_get_physical_device_properties2" not in names:
            names.append(b"VK_KHR_get_physical_device_properties2")

        self._ext_names = names
        self._ext_arr = arr = (CP * len(names))(*names)
        self._app = app = VkApplicationInfo(ST_APPLICATION_INFO, None, b"MP Liquid Visualizer", _api_version(0, 4, 0), b"mp-liquid-visualizer-vulkan", 1, _api_version(1, 2, 0))
        self._instance_info = info = VkInstanceCreateInfo(ST_INSTANCE_CREATE_INFO, None, flags, _addr(app), 0, None, len(names), cast(arr, VP))
        inst = VP()
        _check(self._vulkan.vkCreateInstance(_addr(info), None, byref(inst)), "vkCreateInstance")
        self._instance = inst

    def _load_instance(self):
        g, inst, PU32 = self._vulkan.vkGetInstanceProcAddr, self._instance, POINTER(U32)
        self._i = type("I", (), {})()
        for attr, name, res, args in (
            ("DestroyInstance", "vkDestroyInstance", None, [VP, VP]),
            ("DestroySurfaceKHR", "vkDestroySurfaceKHR", None, [VP, U64, VP]),
            ("EnumeratePhysicalDevices", "vkEnumeratePhysicalDevices", I32, [VP, PU32, POINTER(VP)]),
            ("GetPhysicalDeviceProperties", "vkGetPhysicalDeviceProperties", None, [VP, VP]),
            ("GetPhysicalDeviceQueueFamilyProperties", "vkGetPhysicalDeviceQueueFamilyProperties", None, [VP, PU32, VP]),
            ("GetPhysicalDeviceMemoryProperties", "vkGetPhysicalDeviceMemoryProperties", None, [VP, VP]),
            ("GetSurfaceSupport", "vkGetPhysicalDeviceSurfaceSupportKHR", I32, [VP, U32, U64, PU32]),
            ("GetSurfaceCaps", "vkGetPhysicalDeviceSurfaceCapabilitiesKHR", I32, [VP, U64, VP]),
            ("GetSurfaceFormats", "vkGetPhysicalDeviceSurfaceFormatsKHR", I32, [VP, U64, PU32, VP]),
            ("GetSurfaceModes", "vkGetPhysicalDeviceSurfacePresentModesKHR", I32, [VP, U64, PU32, VP]),
            ("CreateDevice", "vkCreateDevice", I32, [VP, VP, VP, POINTER(VP)]),
            ("EnumerateDeviceExtensionProperties", "vkEnumerateDeviceExtensionProperties", I32, [VP, CP, PU32, VP]),
        ):
            setattr(self._i, attr, _load(g, inst, name, res, args))

    def _device_header(self, phys) -> Dict[str, Any]:
        buf = (c_uint8 * 16384)()
        self._i.GetPhysicalDeviceProperties(phys, buf)
        api, drv, ven, dev, dt = cast(buf, POINTER(U32 * 5)).contents
        return {"api": int(api), "driver": int(drv), "vendor_id": int(ven), "device_id": int(dev), "device_type": int(dt),
                "name": string_at(addressof(buf) + 20, 256).split(b"\0", 1)[0].decode("utf-8", "replace")}

    def _pick_device(self):
        c = U32()
        _check(self._i.EnumeratePhysicalDevices(self._instance, byref(c), None), "enumerate devices")
        if c.value == 0: raise RuntimeError("Vulkan reported no physical devices")
        raw = (VP * c.value)()
        _check(self._i.EnumeratePhysicalDevices(self._instance, byref(c), raw), "enumerate devices")
        hdrs = [self._device_header(raw[i]) for i in range(c.value)]
        idx = select_vulkan_device(hdrs)
        self._physical, ch = raw[idx], hdrs[idx]
        self.device_name, self.vendor_id, self.device_type = ch["name"], ch["vendor_id"], ch["device_type"]
        self._queue_family = self._present_family(self._physical)

    def _present_family(self, phys) -> int:
        c, sup = U32(), U32()
        self._i.GetPhysicalDeviceQueueFamilyProperties(phys, byref(c), None)
        props = (VkQueueFamilyProperties * c.value)()
        self._i.GetPhysicalDeviceQueueFamilyProperties(phys, byref(c), props)
        for i in range(c.value):
            if props[i].queueFlags & QUEUE_GRAPHICS:
                _check(self._i.GetSurfaceSupport(phys, i, self._surface, byref(sup)), "surface support")
                if sup.value: return i
        raise RuntimeError(f"{self.device_name} has no Vulkan graphics queue that can present")

    def _create_device(self):
        self._priority = prio = (F32 * 1)(1.0)
        self._queue_info = q = VkDeviceQueueCreateInfo(ST_DEVICE_QUEUE_CREATE_INFO, None, 0, self._queue_family, 1, cast(prio, VP))
        exts = [b"VK_KHR_swapchain"]
        if hasattr(self._i, "EnumerateDeviceExtensionProperties"):
            ec = U32(0)
            self._i.EnumerateDeviceExtensionProperties(self._physical, None, byref(ec), None)
            if ec.value > 0:
                ap = (_VkExtProp * ec.value)()
                self._i.EnumerateDeviceExtensionProperties(self._physical, None, byref(ec), ap)
                if b"VK_KHR_portability_subset" in {p.extensionName.split(b"\x00")[0] for p in ap}:
                    exts.append(b"VK_KHR_portability_subset")

        self._dev_ext = ext = (CP * len(exts))(*exts)
        self._device_info = info = VkDeviceCreateInfo(ST_DEVICE_CREATE_INFO, None, 0, 1, _addr(q), 0, None, len(exts), cast(ext, VP), None)
        dev = VP()
        _check(self._i.CreateDevice(self._physical, _addr(info), None, byref(dev)), "vkCreateDevice")
        self._device = dev

    def _load_device(self):
        g, dev, P, H, PH, PU32 = self._vulkan.vkGetDeviceProcAddr, self._device, VP, U64, POINTER(U64), POINTER(U32)
        self._vk = vk = type("D", (), {})()
        for attr, res, args in (
            ("GetDeviceQueue", None, [P, U32, U32, POINTER(P)]), ("DeviceWaitIdle", I32, [P]), ("DestroyDevice", None, [P, P]),
            ("CreateSwapchainKHR", I32, [P, P, P, PH]), ("DestroySwapchainKHR", None, [P, H, P]),
            ("GetSwapchainImagesKHR", I32, [P, H, PU32, PH]), ("CreateImage", I32, [P, P, P, PH]), ("DestroyImage", None, [P, H, P]),
            ("GetImageMemoryRequirements", None, [P, H, P]), ("BindImageMemory", I32, [P, H, H, U64]),
            ("CreateImageView", I32, [P, P, P, PH]), ("DestroyImageView", None, [P, H, P]),
            ("CreateSampler", I32, [P, P, P, PH]), ("DestroySampler", None, [P, H, P]),
            ("CreateRenderPass", I32, [P, P, P, PH]), ("DestroyRenderPass", None, [P, H, P]),
            ("CreateFramebuffer", I32, [P, P, P, PH]), ("DestroyFramebuffer", None, [P, H, P]),
            ("CreateShaderModule", I32, [P, P, P, PH]), ("DestroyShaderModule", None, [P, H, P]),
            ("CreatePipelineLayout", I32, [P, P, P, PH]), ("DestroyPipelineLayout", None, [P, H, P]),
            ("CreateGraphicsPipelines", I32, [P, H, U32, P, P, PH]), ("DestroyPipeline", None, [P, H, P]),
            ("CreateDescriptorSetLayout", I32, [P, P, P, PH]), ("DestroyDescriptorSetLayout", None, [P, H, P]),
            ("CreateDescriptorPool", I32, [P, P, P, PH]), ("DestroyDescriptorPool", None, [P, H, P]),
            ("AllocateDescriptorSets", I32, [P, P, PH]), ("UpdateDescriptorSets", None, [P, U32, P, U32, P]),
            ("CreateBuffer", I32, [P, P, P, PH]), ("DestroyBuffer", None, [P, H, P]),
            ("GetBufferMemoryRequirements", None, [P, H, P]), ("AllocateMemory", I32, [P, P, P, PH]),
            ("FreeMemory", None, [P, H, P]), ("BindBufferMemory", I32, [P, H, H, U64]),
            ("MapMemory", I32, [P, H, U64, U64, U32, POINTER(P)]), ("UnmapMemory", None, [P, H]),
            ("CreateCommandPool", I32, [P, P, P, PH]), ("DestroyCommandPool", None, [P, H, P]),
            ("AllocateCommandBuffers", I32, [P, P, POINTER(P)]), ("BeginCommandBuffer", I32, [P, P]),
            ("EndCommandBuffer", I32, [P]), ("ResetCommandBuffer", I32, [P, U32]),
            ("CmdBeginRenderPass", None, [P, P, U32]), ("CmdEndRenderPass", None, [P]),
            ("CmdBindPipeline", None, [P, U32, H]), ("CmdBindDescriptorSets", None, [P, U32, H, U32, U32, P, U32, P]),
            ("CmdDraw", None, [P, U32, U32, U32, U32]), ("CmdSetViewport", None, [P, U32, U32, P]),
            ("CmdSetScissor", None, [P, U32, U32, P]), ("CmdPipelineBarrier", None, [P, U32, U32, U32, U32, P, U32, P, U32, P]),
            ("CmdCopyBufferToImage", None, [P, H, H, U32, U32, P]), ("CmdCopyImageToBuffer", None, [P, H, U32, H, U32, P]),
            ("CmdBlitImage", None, [P, H, U32, H, U32, U32, P, U32]),
            ("CreateSemaphore", I32, [P, P, P, PH]), ("DestroySemaphore", None, [P, H, P]),
            ("CreateFence", I32, [P, P, P, PH]), ("DestroyFence", None, [P, H, P]),
            ("WaitForFences", I32, [P, U32, P, U32, U64]), ("ResetFences", I32, [P, U32, P]),
            ("AcquireNextImageKHR", I32, [P, H, U64, H, H, PU32]), ("QueueSubmit", I32, [P, U32, P, H]),
            ("QueuePresentKHR", I32, [P, P]), ("QueueWaitIdle", I32, [P]),
        ):
            setattr(vk, attr, _load(g, dev, f"vk{attr}", res, args))
        q = VP()
        vk.GetDeviceQueue(self._device, self._queue_family, 0, byref(q))
        self._queue = q

    def _surface_choices(self):
        caps = VkSurfaceCapabilitiesKHR()
        _check(self._i.GetSurfaceCaps(self._physical, self._surface, _addr(caps)), "surface caps")
        c = U32()
        _check(self._i.GetSurfaceFormats(self._physical, self._surface, byref(c), None), "surface formats")
        fmts = (VkSurfaceFormatKHR * c.value)()
        _check(self._i.GetSurfaceFormats(self._physical, self._surface, byref(c), fmts), "surface formats")
        chosen = fmts[0]
        for w in (FORMAT_B8G8R8A8_UNORM, FORMAT_R8G8B8A8_UNORM, FORMAT_B8G8R8A8_SRGB):
            for f in fmts:
                if f.format == w: chosen = f; break
            else: continue
            break
        mn = U32()
        _check(self._i.GetSurfaceModes(self._physical, self._surface, byref(mn), None), "present modes")
        modes = (U32 * mn.value)()
        _check(self._i.GetSurfaceModes(self._physical, self._surface, byref(mn), modes), "present modes")
        return caps, chosen, PRESENT_FIFO if any(modes[i] == PRESENT_FIFO for i in range(mn.value)) else modes[0]

    def _create_swapchain(self, old=0):
        caps, fmt, present = self._surface_choices()
        self.format, self._colorspace = int(fmt.format), int(fmt.colorSpace)
        # ``framebuffer_size`` already applies the 1080p fullscreen policy, so
        # the swapchain is created at the size the march will draw. Deriving a
        # second, different size here made a 4K surface march at 1080p into a
        # 4K swapchain and recreate it on every frame.
        fw, fh = self.framebuffer_size()
        ext = (min(max(fw, caps.minImageExtent.width), caps.maxImageExtent.width),
               min(max(fh, caps.minImageExtent.height), caps.maxImageExtent.height))
        if ext[0] == 0 or ext[1] == 0: ext = (fw, fh)

        ic = max(caps.minImageCount, 3)
        if caps.maxImageCount: ic = min(ic, caps.maxImageCount)

        self._can_readback = bool(caps.supportedUsageFlags & IMAGE_USAGE_TRANSFER_SRC)
        self._can_blit = bool(caps.supportedUsageFlags & IMAGE_USAGE_TRANSFER_DST)
        usage = IMAGE_USAGE_COLOR | (IMAGE_USAGE_TRANSFER_SRC if self._can_readback else 0)
        if self._can_blit:
            usage |= IMAGE_USAGE_TRANSFER_DST

        ca = COMPOSITE_OPAQUE
        if not (caps.supportedCompositeAlpha & COMPOSITE_OPAQUE):
            for cand in (COMPOSITE_PRE_MULTIPLIED, COMPOSITE_POST_MULTIPLIED, COMPOSITE_INHERIT):
                if caps.supportedCompositeAlpha & cand: ca = cand; break

        self._swap_info = info = VkSwapchainCreateInfoKHR(
            ST_SWAPCHAIN_CREATE, None, 0, self._surface, ic, self.format, self._colorspace,
            VkExtent2D(ext[0], ext[1]), 1, usage, SHARING_EXCLUSIVE, 0, None,
            caps.currentTransform or TRANSFORM_IDENTITY, ca, present, 1, old
        )
        swap = U64()
        _check(self._vk.CreateSwapchainKHR(self._device, _addr(info), None, byref(swap)), "vkCreateSwapchainKHR")
        if old: self._vk.DestroySwapchainKHR(self._device, old, None)
        self._swapchain, self._extent = swap.value, ext

        c = U32()
        _check(self._vk.GetSwapchainImagesKHR(self._device, self._swapchain, byref(c), None), "swapchain images")
        imgs = (U64 * c.value)()
        _check(self._vk.GetSwapchainImagesKHR(self._device, self._swapchain, byref(c), imgs), "swapchain images")
        self._images = [int(imgs[i]) for i in range(c.value)]
        self._views, self._framebuffers = [], []

        for img in self._images:
            vi = VkImageViewCreateInfo(ST_IMAGE_VIEW_CREATE_INFO, None, 0, img, IMAGE_VIEW_2D, self.format, 0, 0, 0, 0, IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
            v = U64()
            _check(self._vk.CreateImageView(self._device, _addr(vi), None, byref(v)), "image view")
            self._views.append(v.value)

        if not getattr(self, "_render_pass", 0): self._create_render_pass()
        self._create_framebuffers()
        self._ensure_march_target()

    def _create_render_pass(self):
        att = VkAttachmentDescription(0, self.format, SAMPLE_1, LOAD_CLEAR, STORE_STORE, LOAD_DONT, STORE_DONT, LAYOUT_UNDEFINED, LAYOUT_PRESENT)
        ref = VkAttachmentReference(0, LAYOUT_COLOR)
        sub = VkSubpassDescription(0, 0, 0, None, 1, _addr(ref), None, None, 0, None)
        deps = (VkSubpassDependency * 2)(
            VkSubpassDependency(SUBPASS_EXTERNAL, 0, STAGE_COLOR_OUT, STAGE_COLOR_OUT, 0, ACCESS_COLOR_WRITE, 0),
            VkSubpassDependency(0, SUBPASS_EXTERNAL, STAGE_COLOR_OUT, STAGE_BOTTOM, ACCESS_COLOR_WRITE, 0, 0),
        )
        info = VkRenderPassCreateInfo(ST_RENDER_PASS, None, 0, 1, _addr(att), 1, _addr(sub), 2, cast(deps, VP))
        self._rp_keep = (att, ref, sub, deps, info)
        rp = U64()
        _check(self._vk.CreateRenderPass(self._device, _addr(info), None, byref(rp)), "render pass")
        self._render_pass = rp.value

    def _create_framebuffers(self):
        self._fb_keeps = []
        for view in self._views:
            vs = (U64 * 1)(view)
            info = VkFramebufferCreateInfo(ST_FRAMEBUFFER, None, 0, self._render_pass, 1, cast(vs, VP), self._extent[0], self._extent[1], 1)
            fb = U64()
            self._fb_keeps.append((vs, info))
            _check(self._vk.CreateFramebuffer(self._device, _addr(info), None, byref(fb)), "framebuffer")
            self._framebuffers.append(fb.value)

    def _destroy_march_target(self):
        vk = getattr(self, "_vk", None)
        dev = getattr(self, "_device", 0)
        if not vk or not dev:
            return
        if getattr(self, "_march_fb", 0):
            vk.DestroyFramebuffer(dev, self._march_fb, None)
        if getattr(self, "_march_view", 0):
            vk.DestroyImageView(dev, self._march_view, None)
        if getattr(self, "_march_image", 0):
            vk.DestroyImage(dev, self._march_image, None)
        if getattr(self, "_march_memory", 0):
            vk.FreeMemory(dev, self._march_memory, None)
        if getattr(self, "_march_pass", 0):
            vk.DestroyRenderPass(dev, self._march_pass, None)
        self._march_fb = self._march_view = self._march_image = self._march_memory = self._march_pass = 0
        self._blit = None

    def _create_march_pass(self):
        att = VkAttachmentDescription(0, self.format, SAMPLE_1, LOAD_CLEAR, STORE_STORE, LOAD_DONT, STORE_DONT, LAYOUT_UNDEFINED, LAYOUT_TRANSFER_SRC)
        ref = VkAttachmentReference(0, LAYOUT_COLOR)
        sub = VkSubpassDescription(0, 0, 0, None, 1, _addr(ref), None, None, 0, None)
        deps = (VkSubpassDependency * 2)(
            VkSubpassDependency(SUBPASS_EXTERNAL, 0, STAGE_TOP, STAGE_COLOR_OUT, 0, ACCESS_COLOR_WRITE, 0),
            VkSubpassDependency(0, SUBPASS_EXTERNAL, STAGE_COLOR_OUT, STAGE_TRANSFER, ACCESS_COLOR_WRITE, ACCESS_TRANSFER_READ, 0),
        )
        info = VkRenderPassCreateInfo(ST_RENDER_PASS, None, 0, 1, _addr(att), 1, _addr(sub), 2, cast(deps, VP))
        self._march_pass_keep = (att, ref, sub, deps, info)
        rp = U64()
        _check(self._vk.CreateRenderPass(self._device, _addr(info), None, byref(rp)), "march render pass")
        self._march_pass = rp.value

    def _resolve_frag_spv(self) -> Path:
        """Folded preset shader, so the march contains the selected scene.

        Linux and macOS use these folded modules, and so does Windows: the
        shipped ``shaders/presets/p*.frag.spv`` files carry only one scene,
        while the unfolded shader carries all thirteen and forced the old
        224-pixel cap. The digest check in ``vulkan_preset_spirv`` keeps a
        stale module from being used.
        """
        folded = None
        # User-generated presets ship their own already-specialised module, so
        # they do not go through the thirteen-scene folding path.
        user_module = None
        try:
            try:
                from mp_visualizer_user_presets import vulkan_spirv_for
            except ImportError:
                from scripts.mp_visualizer_user_presets import vulkan_spirv_for  # type: ignore
            user_module = vulkan_spirv_for(self.preset)
        except Exception:
            # A missing or damaged user-preset registry falls back to the
            # built-in shaders instead of closing the window.
            user_module = None
        if user_module:
            folded = user_module
        else:
            try:
                from liquid_player_visualizer import vulkan_preset_spirv
            except ImportError:
                from scripts.liquid_player_visualizer import vulkan_preset_spirv
            folded = vulkan_preset_spirv(int(self.preset.get("id", 0)))
        self._folded_spv = folded
        if folded:
            return Path(folded)
        return SHADER_DIR / "mp_liquid_visualizer.frag.spv"

    @staticmethod
    def _scale_to_fit(fw: int, fh: int, cap_w: int, cap_h: int) -> Tuple[int, int]:
        """Largest size with the framebuffer's aspect ratio that fits the cap.

        The blit stretches the march to the full window, so matching the
        framebuffer aspect keeps the picture undistorted.
        """
        fw, fh = max(2, int(fw)), max(2, int(fh))
        cap_w, cap_h = max(2, int(cap_w)), max(2, int(cap_h))
        if fw <= cap_w and fh <= cap_h:
            return fw, fh
        scale = min(cap_w / fw, cap_h / fh)
        return max(2, int(round(fw * scale))), max(2, int(round(fh * scale)))

    def _ensure_march_target(self):
        """Draw the raymarch, and scale it up only when it is smaller.

        Linux marches at the framebuffer size. macOS uses a 768 long edge,
        so a 1094×734 window marches at 768×515. A full-window march is
        about 9 fps through MoltenVK.
        """
        self._destroy_march_target()
        try:
            from liquid_player_visualizer import march_target_size
        except ImportError:
            from scripts.liquid_player_visualizer import march_target_size
        fw, fh = self._extent
        self._resolve_frag_spv()
        if self._saver_render:
            # Screensaver: fill the screen, but never march above the cap.
            cap_w = min(int(self._saver_render[0]), fw)
            cap_h = min(int(self._saver_render[1]), fh)
            self._march_extent = self._scale_to_fit(fw, fh, cap_w, cap_h)
        else:
            fallback_cap = None
            if _IS_WIN and not self._folded_spv:
                # No folded per-preset module: the shader still carries all
                # thirteen scenes, so keep the old 224 cap instead of dropping
                # to single-digit frame rates.
                fallback_cap = 224
            self._march_extent = march_target_size(fw, fh, long_edge=fallback_cap)
        self._needs_upscale = bool(self._can_blit and tuple(self._march_extent) != (fw, fh))
        if not self._needs_upscale:
            return
        mw, mh = self._march_extent
        vk = self._vk
        ii = VkImageCreateInfo(
            ST_IMAGE_CREATE_INFO, None, 0, IMAGE_TYPE_2D, self.format, VkExtent3D(mw, mh, 1),
            1, 1, SAMPLE_1, TILING_OPTIMAL, IMAGE_USAGE_COLOR | IMAGE_USAGE_TRANSFER_SRC,
            SHARING_EXCLUSIVE, 0, None, LAYOUT_UNDEFINED,
        )
        img, mem, req = U64(), U64(), VkMemoryRequirements()
        _check(vk.CreateImage(self._device, _addr(ii), None, byref(img)), "march image")
        self._march_image = img.value
        vk.GetImageMemoryRequirements(self._device, self._march_image, _addr(req))
        try:
            mt = self._memory_type(req.memoryTypeBits, MEMORY_DEVICE_LOCAL)
        except Exception:
            mt = self._memory_type(req.memoryTypeBits, 0)
        alloc = VkMemoryAllocateInfo(ST_MEMORY_ALLOCATE_INFO, None, req.size, mt)
        _check(vk.AllocateMemory(self._device, _addr(alloc), None, byref(mem)), "march memory")
        self._march_memory = mem.value
        _check(vk.BindImageMemory(self._device, self._march_image, self._march_memory, 0), "bind march image")
        self._march_image_keep = (ii, alloc, req)

        self._create_march_pass()
        vi = VkImageViewCreateInfo(ST_IMAGE_VIEW_CREATE_INFO, None, 0, self._march_image, IMAGE_VIEW_2D, self.format, 0, 0, 0, 0, IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
        view = U64()
        _check(vk.CreateImageView(self._device, _addr(vi), None, byref(view)), "march image view")
        self._march_view = view.value
        vs = (U64 * 1)(self._march_view)
        fb_info = VkFramebufferCreateInfo(ST_FRAMEBUFFER, None, 0, self._march_pass, 1, cast(vs, VP), mw, mh, 1)
        fb = U64()
        self._march_fb_keep = (vi, vs, fb_info)
        _check(vk.CreateFramebuffer(self._device, _addr(fb_info), None, byref(fb)), "march framebuffer")
        self._march_fb = fb.value

        layers = VkImageSubresourceLayers(IMAGE_ASPECT_COLOR, 0, 0, 1)
        blit = VkImageBlit()
        blit.srcSubresource = layers
        blit.srcOffsets[0] = VkOffset3D(0, 0, 0)
        blit.srcOffsets[1] = VkOffset3D(mw, mh, 1)
        blit.dstSubresource = layers
        blit.dstOffsets[0] = VkOffset3D(0, 0, 0)
        blit.dstOffsets[1] = VkOffset3D(fw, fh, 1)
        self._blit = blit
        self._blit_ptr = _addr(blit)
        span = VkImageSubresourceRange(IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
        self._dst_barriers, self._present_barriers = [], []
        for image in self._images:
            self._dst_barriers.append(VkImageMemoryBarrier(
                ST_IMAGE_MEMORY_BARRIER, None, 0, ACCESS_TRANSFER_WRITE, LAYOUT_UNDEFINED, LAYOUT_TRANSFER_DST,
                QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, image, span,
            ))
            self._present_barriers.append(VkImageMemoryBarrier(
                ST_IMAGE_MEMORY_BARRIER, None, ACCESS_TRANSFER_WRITE, 0, LAYOUT_TRANSFER_DST, LAYOUT_PRESENT,
                QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, image, span,
            ))
        self._upscale_keep = (layers, span)
        self._dst_ptrs = [_addr(barrier) for barrier in self._dst_barriers]
        self._present_ptrs = [_addr(barrier) for barrier in self._present_barriers]

    def _destroy_swapchain_views(self):
        for fb in self._framebuffers: self._vk.DestroyFramebuffer(self._device, fb, None)
        for v in self._views: self._vk.DestroyImageView(self._device, v, None)
        self._framebuffers, self._views = [], []

    def _recreate_swapchain(self):
        self._vk.DeviceWaitIdle(self._device)
        self._destroy_swapchain_views()
        self._create_swapchain(self._swapchain)
        self._resize = False
        self._destroy_readback()
        if hasattr(self, "_hot_rp"): self._sync_hotloop_extent()

    def _memory_type(self, bits: int, flags: int) -> int:
        props = VkPhysicalDeviceMemoryProperties()
        self._i.GetPhysicalDeviceMemoryProperties(self._physical, _addr(props))
        for i in range(props.memoryTypeCount):
            if bits & (1 << i) and (props.memoryTypes[i].propertyFlags & flags) == flags: return i
        raise RuntimeError("No compatible Vulkan memory type found on device")

    def _create_buffer(self, size: int, usage: int, mem_flags: int = MEMORY_HOST_VISIBLE | MEMORY_HOST_COHERENT):
        info = VkBufferCreateInfo(ST_BUFFER_CREATE_INFO, None, 0, size, usage, SHARING_EXCLUSIVE, 0, None)
        buf, mem, req = U64(), U64(), VkMemoryRequirements()
        _check(self._vk.CreateBuffer(self._device, _addr(info), None, byref(buf)), "buffer")
        self._vk.GetBufferMemoryRequirements(self._device, buf.value, _addr(req))
        alloc = VkMemoryAllocateInfo(ST_MEMORY_ALLOCATE_INFO, None, req.size, self._memory_type(req.memoryTypeBits, mem_flags))
        _check(self._vk.AllocateMemory(self._device, _addr(alloc), None, byref(mem)), "memory")
        _check(self._vk.BindBufferMemory(self._device, buf.value, mem.value, 0), "bind memory")
        return buf.value, mem.value, int(req.size)

    def _create_commands(self):
        pi = VkCommandPoolCreateInfo(ST_COMMAND_POOL, None, CMD_POOL_RESET, self._queue_family)
        pool = U64()
        _check(self._vk.CreateCommandPool(self._device, _addr(pi), None, byref(pool)), "command pool")
        self._pool = pool.value

        self._cmd_alloc = alloc = VkCommandBufferAllocateInfo(ST_COMMAND_BUFFER_ALLOCATE, None, self._pool, 0, 2)
        self._cmd_keep = cmds = (VP * 2)()
        _check(self._vk.AllocateCommandBuffers(self._device, _addr(alloc), cmds), "command buffers")
        self._cmd = [cmds[0], cmds[1]]

        si, fi = VkSemaphoreCreateInfo(ST_SEMAPHORE_CREATE_INFO, None, 0), VkFenceCreateInfo(ST_FENCE_CREATE_INFO, None, FENCE_SIGNALED)
        self._sync_info = (si, fi)
        for _ in range(2):
            s1, s2, f = U64(), U64(), U64()
            _check(self._vk.CreateSemaphore(self._device, _addr(si), None, byref(s1)), "semaphore")
            _check(self._vk.CreateSemaphore(self._device, _addr(si), None, byref(s2)), "semaphore")
            _check(self._vk.CreateFence(self._device, _addr(fi), None, byref(f)), "fence")
            self._image_available.append(s1.value)
            self._render_finished.append(s2.value)
            self._fences.append(f.value)
        self._frame = 0

    def _submit_one_time_cmd(self, record_fn):
        vk = self._vk
        alloc = VkCommandBufferAllocateInfo(ST_COMMAND_BUFFER_ALLOCATE, None, self._pool, 0, 1)
        cmd = VP()
        _check(vk.AllocateCommandBuffers(self._device, _addr(alloc), byref(cmd)), "alloc one-time cmd")
        begin = VkCommandBufferBeginInfo(ST_COMMAND_BUFFER_BEGIN, None, CMD_ONE_TIME, None)
        _check(vk.BeginCommandBuffer(cmd, _addr(begin)), "begin one-time cmd")
        keep = record_fn(cmd)
        _check(vk.EndCommandBuffer(cmd), "end one-time cmd")
        sub = VkSubmitInfo(ST_SUBMIT_INFO, None, 0, None, None, 1, cast(byref(cmd), VP), 0, None)
        _check(vk.QueueSubmit(self._queue, 1, _addr(sub), 0), "submit one-time cmd")
        _check(vk.QueueWaitIdle(self._queue), "wait one-time cmd")
        return keep

    def _upload_cover_image(self):
        tw, th, rgba = load_preset_cover_rgba(self.preset, tex_size=1024)
        blen = len(rgba)
        sbuf, smem, _ = self._create_buffer(blen, BUFFER_USAGE_TRANSFER_SRC)
        ptr = VP()
        _check(self._vk.MapMemory(self._device, smem, 0, blen, 0, byref(ptr)), "map staging")
        memmove(ptr, rgba, blen)
        self._vk.UnmapMemory(self._device, smem)

        ii = VkImageCreateInfo(ST_IMAGE_CREATE_INFO, None, 0, IMAGE_TYPE_2D, FORMAT_R8G8B8A8_UNORM, VkExtent3D(tw, th, 1),
                               1, 1, SAMPLE_1, TILING_OPTIMAL, IMAGE_USAGE_TRANSFER_DST | IMAGE_USAGE_SAMPLED, SHARING_EXCLUSIVE, 0, None, LAYOUT_UNDEFINED)
        timg, tmem, req = U64(), U64(), VkMemoryRequirements()
        _check(self._vk.CreateImage(self._device, _addr(ii), None, byref(timg)), "create cover image")
        self._tex_image = timg.value

        self._vk.GetImageMemoryRequirements(self._device, self._tex_image, _addr(req))
        try: mt = self._memory_type(req.memoryTypeBits, MEMORY_DEVICE_LOCAL)
        except Exception: mt = self._memory_type(req.memoryTypeBits, 0)
        alloc = VkMemoryAllocateInfo(ST_MEMORY_ALLOCATE_INFO, None, req.size, mt)
        _check(self._vk.AllocateMemory(self._device, _addr(alloc), None, byref(tmem)), "alloc cover mem")
        self._tex_memory = tmem.value
        _check(self._vk.BindImageMemory(self._device, self._tex_image, self._tex_memory, 0), "bind cover mem")

        sr = VkImageSubresourceRange(IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
        def _rec(cmd):
            b1 = VkImageMemoryBarrier(ST_IMAGE_MEMORY_BARRIER, None, 0, ACCESS_TRANSFER_WRITE, LAYOUT_UNDEFINED, LAYOUT_TRANSFER_DST, QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, self._tex_image, sr)
            self._vk.CmdPipelineBarrier(cmd, STAGE_TOP, STAGE_TRANSFER, 0, 0, None, 0, None, 1, _addr(b1))
            reg = VkBufferImageCopy(0, 0, 0, VkImageSubresourceLayers(IMAGE_ASPECT_COLOR, 0, 0, 1), VkOffset3D(0, 0, 0), VkExtent3D(tw, th, 1))
            self._vk.CmdCopyBufferToImage(cmd, sbuf, self._tex_image, LAYOUT_TRANSFER_DST, 1, _addr(reg))
            b2 = VkImageMemoryBarrier(ST_IMAGE_MEMORY_BARRIER, None, ACCESS_TRANSFER_WRITE, ACCESS_SHADER_READ, LAYOUT_TRANSFER_DST, LAYOUT_SHADER_READ_ONLY, QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, self._tex_image, sr)
            self._vk.CmdPipelineBarrier(cmd, STAGE_TRANSFER, STAGE_FRAGMENT, 0, 0, None, 0, None, 1, _addr(b2))
            return (b1, reg, b2)

        self._submit_one_time_cmd(_rec)
        self._vk.DestroyBuffer(self._device, sbuf, None)
        self._vk.FreeMemory(self._device, smem, None)

        vi = VkImageViewCreateInfo(ST_IMAGE_VIEW_CREATE_INFO, None, 0, self._tex_image, IMAGE_VIEW_2D, FORMAT_R8G8B8A8_UNORM, 0, 0, 0, 0, IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
        tv = U64()
        _check(self._vk.CreateImageView(self._device, _addr(vi), None, byref(tv)), "cover image view")
        self._tex_view = tv.value

    def _create_cover_texture(self):
        self._upload_cover_image()
        si = VkSamplerCreateInfo(ST_SAMPLER_CREATE_INFO, None, 0, FILTER_LINEAR, FILTER_LINEAR, SAMPLER_MIPMAP_LINEAR,
                                 SAMPLER_ADDRESS_REPEAT, SAMPLER_ADDRESS_REPEAT, SAMPLER_ADDRESS_REPEAT, 0.0, 0, 1.0, 0, 0, 0.0, 1.0, 0, 0)
        samp = U64()
        _check(self._vk.CreateSampler(self._device, _addr(si), None, byref(samp)), "cover sampler")
        self._tex_sampler = samp.value

    def _open_black_glass_pane(self) -> bool:
        """W: open a Black Glass pane at exactly this visualizer's size."""
        try:
            from black_glass_window import spawn_black_glass
        except ImportError:
            try:
                from scripts.black_glass_window import spawn_black_glass
            except ImportError:
                return False
        try:
            width, height = self.window_size()
            x, y = self.window_pos()
        except Exception:
            return False
        return spawn_black_glass(int(width), int(height), int(x), int(y),
                                 "MP Liquid Visualizer") == "opened"

    def switch_preset(self, preset: Dict[str, Any]):
        if preset.get("id") == self.preset.get("id"): return
        self.preset = preset
        self._preset_id_float = float(preset.get("id", 0))
        # A partitioned window is a viewer, not the user's saved choice: F10/F11
        # copies and screensaver windows must not rewrite the active preset.
        if self._span_role != ROLE_SPAWNED and not getattr(self, "screensaver", False):
            save_active_preset(self.preset["key"])
            # A bonded companion is the same visualizer the player shows, so
            # publish the choice back or the player's next bond poll would
            # switch it straight back.
            self._publish_bonded_preset(self.preset)
        if hasattr(self, "_device") and self._device and getattr(self, "_tex_sampler", 0):
            try:
                self._vk.QueueWaitIdle(self._queue)
                if getattr(self, "_tex_view", None): self._vk.DestroyImageView(self._device, self._tex_view, None); self._tex_view = None
                if getattr(self, "_tex_image", None): self._vk.DestroyImage(self._device, self._tex_image, None); self._tex_image = None
                if getattr(self, "_tex_memory", None): self._vk.FreeMemory(self._device, self._tex_memory, None); self._tex_memory = None
                self._upload_cover_image()
                ii = VkDescriptorImageInfo(self._tex_sampler, self._tex_view, LAYOUT_SHADER_READ_ONLY)
                w = VkWriteDescriptorSet(ST_WRITE_DESCRIPTOR_SET, None, self._dset, 1, 0, 1, DESCRIPTOR_COMBINED_IMAGE_SAMPLER, _addr(ii), None, None)
                self._desc_switch_keep = (ii, w)
                self._vk.UpdateDescriptorSets(self._device, 1, _addr(w), 0, None)
            except Exception as e:
                print(f"[LiquidVisualizer] Warning: failed to switch cover texture: {e}", file=sys.stderr)
        if getattr(self, "_pipeline", 0):
            try:
                self._vk.DeviceWaitIdle(self._device)
                self._create_pipeline()
            except Exception as e:
                print(f"[LiquidVisualizer] Warning: failed to switch preset shader: {e}", file=sys.stderr)

    def _shader_module(self, path: Path) -> int:
        data = Path(path).read_bytes()
        if len(data) % 4: raise RuntimeError(f"{path} is not aligned SPIR-V")
        buf = (c_uint8 * len(data)).from_buffer_copy(data)
        info = VkShaderModuleCreateInfo(ST_SHADER_MODULE_CREATE_INFO, None, 0, len(data), cast(buf, VP))
        mod = U64()
        self._shader_keep = getattr(self, "_shader_keep", [])
        self._shader_keep.append((buf, info))
        _check(self._vk.CreateShaderModule(self._device, _addr(info), None, byref(mod)), f"shader {path.name}")
        return mod.value

    def _create_pipeline(self):
        preset_id = int(self.preset.get("id", 0))
        cached = self._preset_pipelines.get(preset_id)
        if cached:
            self._pipeline, self._modules = cached
            return
        vert = self._shader_module(SHADER_DIR / "mp_liquid_visualizer.vert.spv")
        frag = self._shader_module(self._resolve_frag_spv())
        self._modules = [vert, frag]

        stages = (VkPipelineShaderStageCreateInfo * 2)(
            VkPipelineShaderStageCreateInfo(ST_PIPELINE_SHADER_STAGE, None, 0, SHADER_VERTEX, vert, b"main", None),
            VkPipelineShaderStageCreateInfo(ST_PIPELINE_SHADER_STAGE, None, 0, SHADER_FRAGMENT, frag, b"main", None),
        )
        vertex = VkPipelineVertexInputStateCreateInfo(ST_PIPELINE_VERTEX_INPUT, None, 0, 0, None, 0, None)
        assembly = VkPipelineInputAssemblyStateCreateInfo(ST_PIPELINE_INPUT_ASSEMBLY, None, 0, TOPOLOGY_TRIANGLE_LIST, 0)
        vp = VkViewport(0, 0, float(self._extent[0]), float(self._extent[1]), 0.0, 1.0)
        sc = VkRect2D(VkOffset2D(0, 0), VkExtent2D(self._extent[0], self._extent[1]))
        viewport = VkPipelineViewportStateCreateInfo(ST_PIPELINE_VIEWPORT, None, 0, 1, _addr(vp), 1, _addr(sc))
        raster = VkPipelineRasterizationStateCreateInfo(ST_PIPELINE_RASTER, None, 0, 0, 0, 0, 0, 0, 0, 0.0, 0.0, 0.0, 1.0)
        multi = VkPipelineMultisampleStateCreateInfo(ST_PIPELINE_MULTISAMPLE, None, 0, SAMPLE_1, 0, 0.0, None, 0, 0)
        blend_att = VkPipelineColorBlendAttachmentState(0, 0, 0, 0, 0, 0, 0, COLOR_WRITE_ALL)
        blend = VkPipelineColorBlendStateCreateInfo(ST_PIPELINE_COLOR_BLEND, None, 0, 0, 0, 1, _addr(blend_att), (F32 * 4)(0, 0, 0, 0))
        dynamics = (U32 * 2)(DYNAMIC_VIEWPORT, DYNAMIC_SCISSOR)
        dynamic = VkPipelineDynamicStateCreateInfo(ST_PIPELINE_DYNAMIC, None, 0, 2, cast(dynamics, VP))

        bindings = (VkDescriptorSetLayoutBinding * 2)(
            VkDescriptorSetLayoutBinding(0, DESCRIPTOR_UNIFORM, 1, STAGE_VERTEX_BIT | STAGE_FRAGMENT_BIT, None),
            VkDescriptorSetLayoutBinding(1, DESCRIPTOR_COMBINED_IMAGE_SAMPLER, 1, STAGE_FRAGMENT_BIT, None),
        )
        set_info = VkDescriptorSetLayoutCreateInfo(ST_DESCRIPTOR_SET_LAYOUT, None, 0, 2, cast(bindings, VP))
        pipeline = U64()
        if not getattr(self, "_desc_layout", 0):
            dl, layout = U64(), U64()
            _check(self._vk.CreateDescriptorSetLayout(self._device, _addr(set_info), None, byref(dl)), "descriptor layout")
            self._desc_layout = dl.value
            layouts = (U64 * 1)(self._desc_layout)
            pli = VkPipelineLayoutCreateInfo(ST_PIPELINE_LAYOUT, None, 0, 1, cast(layouts, VP), 0, None)
            _check(self._vk.CreatePipelineLayout(self._device, _addr(pli), None, byref(layout)), "pipeline layout")
            self._layout = layout.value
            self._layout_keep = (bindings, set_info, layouts, pli)
        else:
            layouts = (U64 * 1)(self._desc_layout)
            pli = None

        gp = VkGraphicsPipelineCreateInfo(
            ST_GRAPHICS_PIPELINE, None, 0, 2, cast(stages, VP), _addr(vertex), _addr(assembly), None,
            _addr(viewport), _addr(raster), _addr(multi), None, _addr(blend), _addr(dynamic),
            self._layout, self._render_pass, 0, 0, -1
        )
        self._pipe_keep = getattr(self, "_pipe_keep_all", [])
        self._pipe_keep.append((stages, vertex, assembly, vp, sc, viewport, raster, multi, blend_att, blend, dynamics, dynamic, layouts, pli, gp))
        self._pipe_keep_all = self._pipe_keep
        _check(self._vk.CreateGraphicsPipelines(self._device, 0, 1, _addr(gp), None, byref(pipeline)), "graphics pipeline")
        self._pipeline = pipeline.value
        self._preset_pipelines[preset_id] = (self._pipeline, list(self._modules))

    def _create_descriptors(self):
        us = sizeof(VisualizerUBO)
        self._ubo, self._ubo_memory, _ = self._create_buffer(us, BUFFER_USAGE_UNIFORM)
        ptr = VP()
        _check(self._vk.MapMemory(self._device, self._ubo_memory, 0, us, 0, byref(ptr)), "map ubo")
        self._ubo_ptr = ptr
        # The uniform buffer stays mapped for the life of the renderer, so the
        # telemetry can be written through this view of it instead of staging
        # a copy and memmoving it across every frame.
        try:
            self._ubo_mapped = (F32 * 36).from_address(ptr.value)
        except (TypeError, ValueError):
            self._ubo_mapped = None

        ps = (VkDescriptorPoolSize * 2)(VkDescriptorPoolSize(DESCRIPTOR_UNIFORM, 1), VkDescriptorPoolSize(DESCRIPTOR_COMBINED_IMAGE_SAMPLER, 1))
        pi = VkDescriptorPoolCreateInfo(ST_DESCRIPTOR_POOL, None, 0, 1, 2, cast(ps, VP))
        pool, dset = U64(), U64()
        _check(self._vk.CreateDescriptorPool(self._device, _addr(pi), None, byref(pool)), "descriptor pool")
        self._desc_pool = pool.value

        layouts = (U64 * 1)(self._desc_layout)
        ai = VkDescriptorSetAllocateInfo(ST_DESCRIPTOR_SET_ALLOCATE, None, self._desc_pool, 1, cast(layouts, VP))
        self._desc_keep = (ps, pi, layouts, ai)
        _check(self._vk.AllocateDescriptorSets(self._device, _addr(ai), byref(dset)), "descriptor set")
        self._dset = dset.value

        bi = VkDescriptorBufferInfo(self._ubo, 0, us)
        ii = VkDescriptorImageInfo(self._tex_sampler, self._tex_view, LAYOUT_SHADER_READ_ONLY)
        writes = (VkWriteDescriptorSet * 2)(
            VkWriteDescriptorSet(ST_WRITE_DESCRIPTOR_SET, None, self._dset, 0, 0, 1, DESCRIPTOR_UNIFORM, None, _addr(bi), None),
            VkWriteDescriptorSet(ST_WRITE_DESCRIPTOR_SET, None, self._dset, 1, 0, 1, DESCRIPTOR_COMBINED_IMAGE_SAMPLER, _addr(ii), None, None),
        )
        self._write_keep = (bi, ii, writes)
        self._vk.UpdateDescriptorSets(self._device, 2, cast(writes, VP), 0, None)

    def _init_hotloop_structs(self):
        self._ubo_size = sizeof(VisualizerUBO)
        self._hot_begin = VkCommandBufferBeginInfo(ST_COMMAND_BUFFER_BEGIN, None, CMD_ONE_TIME, None)
        self._hot_begin_ptr = _addr(self._hot_begin)

        self._hot_barrier = VkBufferMemoryBarrier(ST_BUFFER_MEMORY_BARRIER, None, ACCESS_HOST_WRITE, ACCESS_UNIFORM, QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, self._ubo, 0, self._ubo_size)
        self._hot_barrier_ptr = _addr(self._hot_barrier)

        self._hot_clear = VkClearValue((F32 * 4)(0.0, 0.0, 0.0, 1.0))
        march_w, march_h = self._march_extent if self._needs_upscale else self._extent
        self._hot_rp = VkRenderPassBeginInfo(ST_RENDER_PASS_BEGIN, None, self._march_pass if self._needs_upscale else self._render_pass, 0, VkRect2D(VkOffset2D(0, 0), VkExtent2D(march_w, march_h)), 1, _addr(self._hot_clear))
        self._hot_rp_ptr = _addr(self._hot_rp)

        self._hot_view = VkViewport(0.0, 0.0, float(march_w), float(march_h), 0.0, 1.0)
        self._hot_view_ptr = VP(addressof(self._hot_view))
        self._hot_scissor = VkRect2D(VkOffset2D(0, 0), VkExtent2D(march_w, march_h))
        self._hot_scissor_ptr = VP(addressof(self._hot_scissor))

        self._hot_dset = U64(self._dset)
        self._hot_dset_ptr = cast(byref(self._hot_dset), VP)

        self._hot_fences = [U64(f) for f in self._fences]
        self._hot_fence_ptrs = [byref(f) for f in self._hot_fences]
        self._hot_wait_sems = [U64(s) for s in self._image_available]
        self._hot_sig_sems = [U64(s) for s in self._render_finished]
        self._hot_wait_stage = U32(STAGE_COLOR_OUT)
        self._hot_cmd_keeps = [VP(c) for c in self._cmd]

        self._hot_submits, self._hot_submit_ptrs = [], []
        self._hot_index = U32()
        self._hot_index_ptr = byref(self._hot_index)
        self._hot_swap = U64(self._swapchain)
        self._hot_presents, self._hot_present_ptrs = [], []
        for i in range(2):
            sub = VkSubmitInfo(ST_SUBMIT_INFO, None, 1, cast(byref(self._hot_wait_sems[i]), VP), cast(byref(self._hot_wait_stage), VP), 1, cast(byref(self._hot_cmd_keeps[i]), VP), 1, cast(byref(self._hot_sig_sems[i]), VP))
            self._hot_submits.append(sub)
            self._hot_submit_ptrs.append(_addr(sub))
            pr = VkPresentInfoKHR(ST_PRESENT_INFO, None, 1, cast(byref(self._hot_sig_sems[i]), VP), 1, cast(byref(self._hot_swap), VP), cast(self._hot_index_ptr, VP), None)
            self._hot_presents.append(pr)
            self._hot_present_ptrs.append(_addr(pr))

        vk = self._vk
        self._fn_wait_fences, self._fn_acquire, self._fn_reset_fences = vk.WaitForFences, vk.AcquireNextImageKHR, vk.ResetFences
        self._fn_reset_cmd, self._fn_begin_cmd, self._fn_end_cmd = vk.ResetCommandBuffer, vk.BeginCommandBuffer, vk.EndCommandBuffer
        self._fn_barrier, self._fn_begin_rp, self._fn_end_rp = vk.CmdPipelineBarrier, vk.CmdBeginRenderPass, vk.CmdEndRenderPass
        self._fn_bind_pipe, self._fn_set_vp, self._fn_set_sc = vk.CmdBindPipeline, vk.CmdSetViewport, vk.CmdSetScissor
        self._fn_bind_ds, self._fn_draw, self._fn_submit, self._fn_present = vk.CmdBindDescriptorSets, vk.CmdDraw, vk.QueueSubmit, vk.QueuePresentKHR

    def _sync_hotloop_extent(self):
        ew, eh = self._march_extent if self._needs_upscale else self._extent
        self._march_width, self._march_height = float(ew), float(eh)
        self._hot_rp.renderPass = self._march_pass if self._needs_upscale else self._render_pass
        self._hot_rp.renderArea.extent.width, self._hot_rp.renderArea.extent.height = ew, eh
        self._hot_view.width, self._hot_view.height = float(ew), float(eh)
        self._hot_scissor.extent.width, self._hot_scissor.extent.height = ew, eh
        self._hot_swap.value = self._swapchain

    def _stream_vector(self, bridge: AudioTelemetryBridge):
        """The ``u.stream`` vector for this frame.

        The screen saver has no player, so it is driven by new Linux PIDs; the
        player window is driven by beats. Both come from pid_stream, which owns
        one driver per window so two windows keep separate clocks.
        """
        try:
            import pid_stream
        except Exception:
            return (0.0, 0.0, 0.0, 0.0)
        mode = "pid" if getattr(self, "screensaver", False) else "audio"
        now = float(getattr(bridge, "accum_time", 0.0) or 0.0)
        dt = 1.0 / 60.0
        try:
            dt = float(getattr(bridge, "frame_dt", dt) or dt)
        except (TypeError, ValueError):
            pass
        return pid_stream.stream_vector(
            mode, int(self._preset_id_float), now, dt,
            bridge=bridge, key=f"viz-{id(self)}",
        )

    def _write_ubo(self, bridge: AudioTelemetryBridge):
        """Publish one frame of telemetry. Partial writes go into a staging
        struct first, but the staging copy is skipped once the mapped buffer
        can be written directly (see ``_create_descriptors``)."""
        u = self._ubo_mapped if self._ubo_mapped is not None else self._ubo_flat
        u[0] = self._march_width
        u[1] = self._march_height
        u[2] = bridge.accum_time
        u[3] = 1.0 if bridge.is_playing else 0.0
        u[4] = bridge.sub_bass
        u[5] = bridge.bass
        u[6] = bridge.low_mid
        u[7] = bridge.mid
        u[8] = bridge.high_mid
        u[9] = bridge.treble
        u[10] = bridge.air
        u[11] = bridge.rms_energy
        u[12] = bridge.beat_pulse
        u[13] = bridge.bass_phase
        u[14] = bridge.mid_phase
        u[15] = bridge.high_phase
        b16 = bridge.bands16
        u[16] = b16[0]
        u[17] = b16[1]
        u[18] = b16[2]
        u[19] = b16[3]
        u[20] = b16[4]
        u[21] = b16[5]
        u[22] = b16[6]
        u[23] = b16[7]
        u[24] = b16[8]
        u[25] = b16[9]
        u[26] = b16[10]
        u[27] = b16[11]
        u[28] = b16[12]
        u[29] = b16[13]
        u[30] = b16[14]
        u[31] = b16[15]
        u[32] = self._preset_id_float
        u[33] = bridge.pitch_factor
        u[34] = 1.0
        u[35] = getattr(bridge, "dynamic_time", bridge.accum_time)
        # Dynamic Waves: the river reads this vector. Other presets get zeros,
        # so nothing else changes behaviour. Guard the width because a test
        # double (or an older staging buffer) may be exactly 36 floats.
        sid, sprime, sheat, sserial = self._stream_vector(bridge)
        if len(u) >= 40:
            u[36] = sid
            u[37] = sprime
            u[38] = sheat
            u[39] = sserial
        if self._ubo_mapped is None:
            memmove(self._ubo_ptr, self._ubo_flat_ptr, self._ubo_size)

    def draw(self, bridge: AudioTelemetryBridge, capture: bool = False):
        if not self.poll(): return None
        # A minimized or hidden window shows no frame, so it is not rendered.
        # The readback self-test still renders: it is the one caller that reads
        # the pixels back.
        if not capture and self.view_hidden(): return None
        # Random mode advances here so it follows the real render clock and
        # never fires while the window is hidden or the screensaver is up.
        self.poll_random_mode()
        fb = self._fb_size
        if fb is None:
            fb = self.framebuffer_size()
        fw, fh = fb
        if fw < 2 or fh < 2: return None
        if self._resize or (fw, fh) != self._extent: self._recreate_swapchain()
        # Keep the corner mask in step with every resize, window-mode change,
        # and fullscreen toggle. The shaper caches, so this is a no-op when
        # nothing moved.
        self._apply_window_shape()
        # Keep the scene alive when no audio is playing. Without this the
        # raymarch clock stays at zero and the window is a still image, which
        # is what the desktop shortcut showed while the player was idle.
        try:
            from liquid_player_visualizer import march_advance
        except ImportError:
            from scripts.liquid_player_visualizer import march_advance
        march_advance(bridge, self._frame_dt())
        self._write_ubo(bridge)
        return self._render(capture)

    def _frame_dt(self) -> float:
        """Seconds since the previous draw, clamped to a sane step."""
        now = time.monotonic()
        last = getattr(self, "_last_draw_at", 0.0)
        self._last_draw_at = now
        if last <= 0.0:
            return 1.0 / 60.0
        return max(0.0, min(0.05, now - last))

    def _render(self, capture: bool):
        # Bind everything the frame needs to locals: this method runs once per
        # frame and attribute lookups on ``self`` dominate its Python cost.
        dev, frame = self._device, self._frame
        fence, fence_ptr = self._fences[frame], self._hot_fence_ptrs[frame]
        wait_fences, acquire, reset_fences = self._fn_wait_fences, self._fn_acquire, self._fn_reset_fences
        reset_cmd, begin_cmd, end_cmd = self._fn_reset_cmd, self._fn_begin_cmd, self._fn_end_cmd
        barrier, begin_rp, end_rp = self._fn_barrier, self._fn_begin_rp, self._fn_end_rp
        bind_pipe, set_vp, set_sc = self._fn_bind_pipe, self._fn_set_vp, self._fn_set_sc
        bind_ds, draw, submit, present = self._fn_bind_ds, self._fn_draw, self._fn_submit, self._fn_present
        queue = self._queue
        hot_rp = self._hot_rp
        hot_rp_ptr = self._hot_rp_ptr
        hot_index = self._hot_index

        if wait_fences(dev, 1, fence_ptr, 1, 2_000_000_000) != SUCCESS:
            raise RuntimeError("wait fence failed")

        acq = acquire(dev, self._swapchain, 2_000_000_000, self._image_available[frame], 0, self._hot_index_ptr)
        if acq == OUT_OF_DATE:
            self._recreate_swapchain()
            return None
        if acq != SUCCESS and acq != SUBOPTIMAL: _check(acq, "acquire")
        elif acq == SUBOPTIMAL: self._resize = True

        reset_fences(dev, 1, fence_ptr)
        cmd = self._cmd[frame]
        reset_cmd(cmd, 0)
        begin_cmd(cmd, self._hot_begin_ptr)

        barrier(cmd, STAGE_HOST, STAGE_FRAGMENT, 0, 0, None, 1, self._hot_barrier_ptr, 0, None)
        idx = hot_index.value
        upscale = self._needs_upscale
        if upscale:
            hot_rp.renderPass = self._march_pass
            hot_rp.framebuffer = self._march_fb
        else:
            hot_rp.renderPass = self._render_pass
            hot_rp.framebuffer = self._framebuffers[idx]
        begin_rp(cmd, hot_rp_ptr, 0)
        bind_pipe(cmd, 0, self._pipeline)
        set_vp(cmd, 0, 1, self._hot_view_ptr)
        set_sc(cmd, 0, 1, self._hot_scissor_ptr)
        bind_ds(cmd, 0, self._layout, 0, 1, self._hot_dset_ptr, 0, None)
        draw(cmd, 3, 1, 0, 0)
        end_rp(cmd)
        if upscale:
            barrier(cmd, STAGE_TOP, STAGE_TRANSFER, 0, 0, None, 0, None, 1, self._dst_ptrs[idx])
            self._vk.CmdBlitImage(cmd, self._march_image, LAYOUT_TRANSFER_SRC, self._images[idx], LAYOUT_TRANSFER_DST, 1, self._blit_ptr, FILTER_LINEAR)
            barrier(cmd, STAGE_TRANSFER, STAGE_BOTTOM, 0, 0, None, 0, None, 1, self._present_ptrs[idx])
        end_cmd(cmd)

        submit(queue, 1, self._hot_submit_ptrs[frame], fence)

        pixels = None
        if capture and self._can_readback:
            wait_fences(dev, 1, fence_ptr, 1, 2_000_000_000)
            pixels = self._read_image(self._images[idx])

        pres = present(queue, self._hot_present_ptrs[frame])
        if pres in (OUT_OF_DATE, SUBOPTIMAL): self._resize = True
        elif pres != SUCCESS: _check(pres, "present")

        self._frame = (frame + 1) & 1
        return pixels

    def _ensure_readback(self):
        bc = self._extent[0] * self._extent[1] * 4
        if self._readback_buffer and self._readback_bytes >= bc: return
        self._destroy_readback()
        buf, mem, size = self._create_buffer(bc, BUFFER_USAGE_TRANSFER_DST)
        ptr = VP()
        _check(self._vk.MapMemory(self._device, mem, 0, size, 0, byref(ptr)), "map readback")
        self._readback_buffer, self._readback_memory, self._readback_ptr, self._readback_bytes = buf, mem, ptr, bc

    def _destroy_readback(self):
        if self._readback_memory:
            self._vk.UnmapMemory(self._device, self._readback_memory)
            self._vk.DestroyBuffer(self._device, self._readback_buffer, None)
            self._vk.FreeMemory(self._device, self._readback_memory, None)
        self._readback_buffer = self._readback_memory = self._readback_bytes = 0
        self._readback_ptr = None

    def _read_image(self, image: int):
        self._ensure_readback()
        sr = VkImageSubresourceRange(IMAGE_ASPECT_COLOR, 0, 1, 0, 1)
        def _rec(cmd):
            b1 = VkImageMemoryBarrier(ST_IMAGE_MEMORY_BARRIER, None, ACCESS_MEMORY_READ, ACCESS_TRANSFER_READ, LAYOUT_PRESENT, LAYOUT_TRANSFER_SRC, QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, image, sr)
            self._vk.CmdPipelineBarrier(cmd, STAGE_BOTTOM, STAGE_TRANSFER, 0, 0, None, 0, None, 1, _addr(b1))
            reg = VkBufferImageCopy(0, 0, 0, VkImageSubresourceLayers(IMAGE_ASPECT_COLOR, 0, 0, 1), VkOffset3D(0, 0, 0), VkExtent3D(self._extent[0], self._extent[1], 1))
            self._vk.CmdCopyImageToBuffer(cmd, image, LAYOUT_TRANSFER_SRC, self._readback_buffer, 1, _addr(reg))
            b2 = VkImageMemoryBarrier(ST_IMAGE_MEMORY_BARRIER, None, ACCESS_TRANSFER_READ, ACCESS_MEMORY_READ, LAYOUT_TRANSFER_SRC, LAYOUT_PRESENT, QUEUE_FAMILY_IGNORED, QUEUE_FAMILY_IGNORED, image, sr)
            self._vk.CmdPipelineBarrier(cmd, STAGE_TRANSFER, STAGE_BOTTOM, 0, 0, None, 0, None, 1, _addr(b2))
            return (b1, reg, b2)

        self._read_keep = self._submit_one_time_cmd(_rec)
        return self._extent[0], self._extent[1], string_at(self._readback_ptr, self._extent[0] * self._extent[1] * 4)

    def close(self):
        # Never leave F10/F11 copies behind when the owning window closes.
        if not self._alive:
            self.shutdown_monitor_span()
            self._destroy_window()
            return
        vk, dev = self._vk, self._device
        try: vk.DeviceWaitIdle(dev)
        except Exception: pass
        self._destroy_readback()
        self._destroy_march_target()
        if self._tex_sampler: vk.DestroySampler(dev, self._tex_sampler, None)
        if self._tex_view: vk.DestroyImageView(dev, self._tex_view, None)
        if self._tex_image: vk.DestroyImage(dev, self._tex_image, None)
        if self._tex_memory: vk.FreeMemory(dev, self._tex_memory, None)
        for f in self._fences: vk.DestroyFence(dev, f, None)
        for s in self._image_available + self._render_finished: vk.DestroySemaphore(dev, s, None)
        if getattr(self, "_pool", 0): vk.DestroyCommandPool(dev, self._pool, None)
        self._destroy_swapchain_views()
        seen = set()
        for pipe, mods in getattr(self, "_preset_pipelines", {}).values():
            if pipe and pipe not in seen:
                vk.DestroyPipeline(dev, pipe, None)
                seen.add(pipe)
            for mod in mods:
                if mod and mod not in seen:
                    vk.DestroyShaderModule(dev, mod, None)
                    seen.add(mod)
        self._preset_pipelines = {}
        self._modules = []
        if getattr(self, "_pipeline", 0) and self._pipeline not in seen:
            vk.DestroyPipeline(dev, self._pipeline, None)
        if getattr(self, "_layout", 0): vk.DestroyPipelineLayout(dev, self._layout, None)
        if getattr(self, "_render_pass", 0): vk.DestroyRenderPass(dev, self._render_pass, None)
        if getattr(self, "_desc_pool", 0): vk.DestroyDescriptorPool(dev, self._desc_pool, None)
        if getattr(self, "_desc_layout", 0): vk.DestroyDescriptorSetLayout(dev, self._desc_layout, None)
        if getattr(self, "_ubo", 0):
            vk.UnmapMemory(dev, self._ubo_memory)
            vk.DestroyBuffer(dev, self._ubo, None)
        if getattr(self, "_ubo_memory", 0): vk.FreeMemory(dev, self._ubo_memory, None)
        if self._swapchain: vk.DestroySwapchainKHR(dev, self._swapchain, None)
        vk.DestroyDevice(dev, None)
        self._i.DestroySurfaceKHR(self._instance, self._surface, None)
        self._i.DestroyInstance(self._instance, None)
        self._alive = False
        try:
            self.shutdown_monitor_span()
        finally:
            self._destroy_window()

    def _destroy_window(self):
        if getattr(self, "_window", None) and getattr(self, "_glfw", None):
            self._glfw.glfwDestroyWindow(self._window)
            self._window = None
            self._glfw.glfwTerminate()


def save_png(path: Union[str, Path], width: int, height: int, bgra: bytes, swap_rb: bool = True):
    from PIL import Image
    if swap_rb:
        raw = bytearray(bgra)
        raw[0::4], raw[2::4] = raw[2::4], raw[0::4]
        bgra = bytes(raw)
    img = Image.frombytes("RGBA", (width, height), bgra)
    img.save(path)
    return img


def run_self_test(png_path: Optional[Union[str, Path]] = None, preset_name: Optional[str] = None,
                  backend: Optional[str] = None) -> str:
    try:
        from visualizer_backend import BACKEND_METAL, BACKEND_OPENGL, resolve
    except ImportError:
        from scripts.visualizer_backend import BACKEND_METAL, BACKEND_OPENGL, resolve
    chosen = resolve(backend)
    if chosen == BACKEND_METAL:
        return _run_metal_self_test(png_path, preset_name)
    if chosen == BACKEND_OPENGL:
        return _run_opengl_self_test(png_path, preset_name)

    renderer = LiquidVisualizerVulkanRenderer(preset_name or get_active_preset()["name"])
    bridge = AudioTelemetryBridge()
    try:
        renderer.open()
        ww, wh = renderer.window_size()
        expected_w, expected_h = renderer._windowed_size
        if (ww, wh) != (expected_w, expected_h) or min(ww, wh) < 64:
            raise RuntimeError(f"Expected a {expected_w}x{expected_h} window, got {ww}x{wh}")

        for _ in range(5):
            bridge.update(0.12, force_playing=True, synthetic_audio=True)
            renderer.draw(bridge, capture=False)
        t_playing = bridge.accum_time
        if t_playing <= 0.0: raise RuntimeError("accum_time did not advance while playing")

        bridge.update(0.50, force_playing=False, synthetic_audio=True)
        if bridge.accum_time != t_playing: raise RuntimeError("accum_time advanced while music was stopped/paused")

        bridge.update(0.15, force_playing=True, synthetic_audio=True)
        pixels = renderer.draw(bridge, capture=True)
        if not pixels: raise RuntimeError(f"Vulkan swapchain did not produce a readable {ww}x{wh} frame")
        w, h, bgra = pixels
        if (w, h) != (ww, wh): raise RuntimeError(f"Expected {ww}x{wh} framebuffer, got {w}x{h}")

        if png_path:
            save_png(png_path, w, h, bgra, swap_rb=(renderer.format != FORMAT_R8G8B8A8_UNORM))

        print(f"MP_LIQUID_VISUALIZER_OK {renderer.summary}", flush=True)
        return renderer.summary
    finally:
        renderer.close()


def _run_opengl_self_test(png_path: Optional[Union[str, Path]] = None,
                          preset_name: Optional[str] = None) -> str:
    """The OpenGL half of ``run_self_test``, with the same pause check."""
    try:
        from liquid_player_visualizer import LiquidVisualizerOpenGLRenderer
    except ImportError:
        from scripts.liquid_player_visualizer import LiquidVisualizerOpenGLRenderer
    renderer = LiquidVisualizerOpenGLRenderer(preset_name or get_active_preset()["name"])
    bridge = AudioTelemetryBridge()
    try:
        renderer.open()
        ww, wh = renderer.window_size()
        if min(ww, wh) < 64:
            raise RuntimeError(f"Expected an OpenGL window of at least 64x64, got {ww}x{wh}")

        for _ in range(5):
            bridge.update(0.12, force_playing=True, synthetic_audio=True)
            renderer.draw(bridge, capture=False)
        t_playing = bridge.accum_time
        if t_playing <= 0.0:
            raise RuntimeError("accum_time did not advance while playing")

        bridge.update(0.50, force_playing=False, synthetic_audio=True)
        if bridge.accum_time != t_playing:
            raise RuntimeError("accum_time advanced while music was stopped/paused")

        bridge.update(0.15, force_playing=True, synthetic_audio=True)
        pixels = renderer.draw(bridge, capture=True)
        if not pixels:
            raise RuntimeError(f"OpenGL did not produce a readable {ww}x{wh} frame")
        w, h, rgba = pixels
        if (w, h) != (ww, wh):
            raise RuntimeError(f"Expected {ww}x{wh} framebuffer, got {w}x{h}")
        if png_path:
            save_png(png_path, w, h, rgba, swap_rb=False)
        print(f"MP_LIQUID_VISUALIZER_OK {renderer.summary}", flush=True)
        return renderer.summary
    finally:
        renderer.close()


def _run_metal_self_test(png_path: Optional[Union[str, Path]] = None,
                         preset_name: Optional[str] = None) -> str:
    """The Metal half of ``run_self_test``, with the same pause check.

    It runs the real renderer - real window, real Metal device, real raymarch -
    and reads the finished frame back, so a passing self-test means the whole
    path from the GLSL source to the GPU output works, not just that the module
    imports.
    """
    try:
        from mp_liquid_visualizer_metal import LiquidVisualizerMetalRenderer
    except ImportError:
        from scripts.mp_liquid_visualizer_metal import LiquidVisualizerMetalRenderer
    renderer = LiquidVisualizerMetalRenderer(preset_name or get_active_preset()["name"])
    bridge = AudioTelemetryBridge()
    try:
        renderer.open()
        ww, wh = renderer.window_size()
        if min(ww, wh) < 64:
            raise RuntimeError(f"Expected a Metal window of at least 64x64, got {ww}x{wh}")

        for _ in range(5):
            bridge.update(0.12, force_playing=True, synthetic_audio=True)
            renderer.draw(bridge, capture=False)
        t_playing = bridge.accum_time
        if t_playing <= 0.0:
            raise RuntimeError("accum_time did not advance while playing")

        bridge.update(0.50, force_playing=False, synthetic_audio=True)
        if bridge.accum_time != t_playing:
            raise RuntimeError("accum_time advanced while music was stopped/paused")

        bridge.update(0.15, force_playing=True, synthetic_audio=True)
        pixels = renderer.draw(bridge, capture=True)
        if not pixels:
            raise RuntimeError(f"Metal did not produce a readable {ww}x{wh} frame")
        w, h, bgra = pixels
        if min(w, h) < 16:
            raise RuntimeError(f"Metal returned a {w}x{h} frame, which is not usable")
        # A frame of pure black means the raymarch ran but produced nothing,
        # which is the failure mode a "did the call return" check would miss.
        if not any(bgra[i] for i in range(0, min(len(bgra), 4 * 4096), 97)):
            raise RuntimeError("Metal produced an all-black frame")
        if png_path:
            save_png(png_path, w, h, bgra, swap_rb=True)
        print(f"MP_LIQUID_VISUALIZER_OK {renderer.summary}", flush=True)
        return renderer.summary
    finally:
        renderer.close()


def _autoplay_bridge(min_energy: float = 0.55) -> "AudioTelemetryBridge":
    """Telemetry bridge that always reports playing audio for the screensaver.

    A screensaver runs with no player, so the bridge would otherwise freeze the
    scene on its first frame. This keeps the visualiser self-animating while it
    is a saver, and lets real player audio take over if one is running.
    """
    bridge = AudioTelemetryBridge()
    bridge._saver_min_energy = float(min_energy)
    return bridge


def _wayland_session() -> bool:
    """True when the visualizer is talking to a Wayland compositor."""
    return (bool(os.environ.get("WAYLAND_DISPLAY"))
            or str(os.environ.get("XDG_SESSION_TYPE", "")).lower() == "wayland")


def _make_renderer(preset_name: Optional[str] = None, max_seconds: Optional[float] = None,
                   fullscreen: bool = False, target_4k: bool = False,
                   backend: Optional[str] = None,
                   span_bounds: Optional[Tuple[int, int, int, int]] = None,
                   span_role: str = ""):
    """Pick the renderer class for the requested backend and build it."""
    try:
        from visualizer_backend import (BACKEND_METAL, BACKEND_OPENGL, BACKEND_VULKAN,
                                        normalise, renderer_class, resolve)
    except ImportError:
        from scripts.visualizer_backend import (BACKEND_METAL, BACKEND_OPENGL,
                                                BACKEND_VULKAN, normalise,
                                                renderer_class, resolve)
    chosen = resolve(backend)
    if (not fullscreen and sys.platform.startswith("linux") and _wayland_session()
            and chosen != BACKEND_OPENGL):
        # KWin's Wayland compositor does not clip an XWayland window from its
        # XShape mask. The Vulkan surface therefore keeps square corners behind
        # the player. The OpenGL renderer can create an ARGB window and cut the
        # same 36 px silhouette in its shader, which every compositor honours.
        print("[LiquidVisualizer] Wayland cannot clip an X11 window shape; "
              "using OpenGL for the rounded window corners.", file=sys.stderr)
        chosen = BACKEND_OPENGL
    try:
        renderer = renderer_class(chosen)(preset_name, fullscreen=fullscreen,
                                          target_4k=target_4k,
                                          span_bounds=span_bounds, span_role=span_role)
    except (ImportError, OSError, RuntimeError) as exc:
        # A configured backend can still be unrunnable on the machine in front
        # of us: vendor ids get misdetected, a loader is installed with no ICD
        # behind it, or PyOpenGL was never installed on macOS. Rather than
        # crashing out of the launcher, fall back to one that does work and say
        # so on stderr. An explicit ``--backend`` is the user's decision and is
        # never overridden silently.
        explicit = normalise(backend) if backend else BACKEND_OPENGL
        fallback = _fallback_backend(chosen, explicit != chosen)
        if fallback is None or fallback == chosen:
            raise
        print(f"[LiquidVisualizer] {chosen} backend is unavailable ({exc}); "
              f"using {fallback} instead.", file=sys.stderr)
        chosen = fallback
        renderer = renderer_class(chosen)(preset_name, fullscreen=fullscreen,
                                          target_4k=target_4k,
                                          span_bounds=span_bounds, span_role=span_role)
    # Remembered so spawned F10/F11 windows use the same drawing backend.
    renderer._span_backend = chosen
    return renderer


def _open_with_fallback(renderer, preset_name=None, backend=None, **kwargs):
    """``renderer.open()``, retrying on a Runnable backend when the first fails.

    Construction rarely fails but opening does: ``open()`` is where GLFW, the
    GPU device and the shader compiler are touched. A backend can be detected
    correctly and still be unusable in this environment (Metal in a VM with no
    GPU, Vulkan with a loader and no ICD, OpenGL without PyOpenGL on macOS), and
    the user should get a window rather than a traceback.
    """
    try:
        renderer.open()
        return renderer
    except (ImportError, OSError, RuntimeError) as exc:
        chosen = getattr(renderer, "_span_backend", None)
        if chosen is None:
            raise
        fallback = _fallback_backend(chosen, was_explicit=False)
        if fallback is None or fallback == chosen:
            raise
        print(f"[LiquidVisualizer] {chosen} backend failed to open ({exc}); "
              f"using {fallback} instead.", file=sys.stderr)
        try:
            renderer.close()
        except Exception:
            pass
        try:
            from visualizer_backend import renderer_class
        except ImportError:
            from scripts.visualizer_backend import renderer_class
        renderer = renderer_class(fallback)(preset_name, **kwargs)
        renderer._span_backend = fallback
        renderer.open()
        return renderer


def _fallback_backend(failed: str, was_explicit: bool) -> Optional[str]:
    """The backend to try when ``failed`` cannot run here.

    Metal is preferred on macOS, then Vulkan, then OpenGL. A failure of an
    explicitly requested backend still falls back, because leaving the user
    with a traceback and no window is worse than drawing with another GPU
    path; the message on stderr explains what happened.
    """
    try:
        from visualizer_backend import (BACKEND_METAL, BACKEND_OPENGL,
                                        BACKEND_VULKAN, metal_available,
                                        vulkan_available)
    except ImportError:
        from scripts.visualizer_backend import (BACKEND_METAL, BACKEND_OPENGL,
                                                BACKEND_VULKAN, metal_available,
                                                vulkan_available)
    order = [BACKEND_METAL, BACKEND_VULKAN, BACKEND_OPENGL]
    available = {
        BACKEND_METAL: metal_available,
        BACKEND_VULKAN: vulkan_available,
        BACKEND_OPENGL: lambda: True,
    }
    for candidate in order:
        if candidate == failed:
            continue
        check = available[candidate]
        try:
            if check():
                return candidate
        except Exception:
            continue
    return None


def _make_saver_renderer(preset_name: Optional[str], bounds, render, backend: Optional[str] = None):
    """Build a renderer for one screensaver screen.

    Both backends accept the window placement through ``_saver_bounds`` and the
    march cap through ``_saver_render``; this sets them before ``open()``.
    """
    renderer = _make_renderer(preset_name, fullscreen=False, target_4k=False, backend=backend)
    renderer.screensaver = True
    if render is not None:
        renderer._saver_render = tuple(render)
    if bounds is not None:
        renderer._saver_bounds = tuple(bounds)
    return renderer


def _parse_pair(text: Optional[str]) -> Optional[Tuple[int, int]]:
    """Parse a ``width,height`` pair used for the screensaver render cap."""
    if not text:
        return None
    try:
        parts = [int(float(piece.strip())) for piece in str(text).split(",")]
    except (TypeError, ValueError):
        return None
    if len(parts) != 2 or parts[0] < 2 or parts[1] < 2:
        return None
    return parts[0], parts[1]


def _saver_hide_cursor(renderer) -> None:
    """Hide the pointer so the screen looks genuinely idle.

    ``glfwSetInputMode`` has to be given explicit ctypes argtypes before it is
    called. Calling it unbound passes the pointer through varargs, which
    corrupts the call and segfaults inside libglfw.
    """
    glfw = getattr(renderer, "_glfw", None)
    window = getattr(renderer, "_window", None)
    if not glfw or not window:
        return
    try:
        fn = glfw.glfwSetInputMode
        fn.argtypes = [VP, c_int, c_int]
        fn.restype = None
        GLFW_CURSOR, GLFW_CURSOR_HIDDEN = 0x00033001, 0x00034003
        fn(window, GLFW_CURSOR, GLFW_CURSOR_HIDDEN)
    except Exception:
        pass


def _saver_loop(renderer, dwell: float, cycle_to_next: bool,
                shared_session: Optional[Dict[str, Any]] = None,
                preset_pool: Optional[List[str]] = None,
                already_open: bool = False,
                stop_flag: Optional[Dict[str, bool]] = None) -> int:
    """The per-window screensaver draw loop, with preset cycling and wake-exit."""
    bridge = AudioTelemetryBridge()
    if not already_open:
        renderer = _open_with_fallback(renderer, renderer.preset.get("key"),
                                       getattr(renderer, "_span_backend", None))
    _saver_hide_cursor(renderer)

    monotonic = time.monotonic
    last_t = start_t = monotonic()
    last_switch = start_t
    session_started = float((shared_session or {}).get("started_at") or 0.0)
    pace = [last_t + _FRAME_INTERVAL, monitor_refresh_interval(renderer)]
    update, draw = bridge.update, renderer.draw
    companion_host = _companion_host_pid()
    try:
        while not renderer.should_close:
            if stop_flag and stop_flag.get("flag"):
                break
            # The player this window belongs behind has exited: go with it.
            if _companion_host_gone(companion_host):
                break
            now = monotonic()
            dt = now - last_t
            last_t = now
            # Force "playing" so the scene animates with no audio player.
            update(dt, force_playing=True, synthetic_audio=True)
            draw(bridge, False)

            # A spawned screen exits when the owner closes (or is woken).
            if shared_session is not None:
                live = read_span_session()
                if live is None:
                    break
                owner_pid = int(getattr(renderer, "_saver_owner_pid", 0) or 0)
                is_owner = bool(getattr(renderer, "_saver_is_owner", False))
                if is_owner:
                    live_pid = int(live.get("owner_pid", 0) or 0)
                    newer = (live.get("started_at") or 0) > (session_started or 0)
                    if live_pid != owner_pid and newer:
                        if pid_alive(live_pid):
                            # A live newer wall has taken over: step down so it
                            # can own the screen.
                            break
                        # The newer owner is gone. Reclaim the file rather than
                        # leaving the machine with no saver at all.
                        reclaimed = dict(shared_session)
                        reclaimed["owner_pid"] = owner_pid
                        write_span_session(reclaimed)
                elif owner_pid and not pid_alive(owner_pid):
                    break

            if cycle_to_next and dwell > 0 and (now - last_switch) >= dwell:
                last_switch = now
                try:
                    if preset_pool:
                        # Every screen advances through the same ordered pool so
                        # the wall of screens stays in step.
                        try:
                            idx = preset_pool.index(renderer.preset["key"])
                        except (ValueError, KeyError):
                            idx = -1
                        nxt_key = preset_pool[(idx + 1) % len(preset_pool)]
                        nxt = get_active_preset(nxt_key)
                    else:
                        nxt = cycle_preset(renderer.preset, 1)
                    if nxt is not None:
                        renderer.switch_preset(nxt)
                except Exception as exc:
                    print(f"[Screensaver] preset switch failed: {exc}", file=sys.stderr)
            _frame_sleep(renderer, pace)
    except KeyboardInterrupt:
        pass
    finally:
        try:
            renderer.close()
        except Exception:
            pass

    # A woken owner takes the whole wall down with it -- but only its own
    # session. A newer wall may have replaced the file, and deleting that would
    # close a saver the user is still watching.
    if shared_session is not None and renderer._wake_event:
        live = read_span_session()
        ours = (
            live is not None
            and int(live.get("owner_pid", 0) or 0) == int(
                getattr(renderer, "_saver_owner_pid", 0) or 0)
            and live.get("started_at") == shared_session.get("started_at")
        )
        if ours:
            clear_span_session()
    return 0


def run_screensaver_screen(preset_name: Optional[str] = None, dwell: float = 45.0,
                           bounds: Optional[Tuple[int, int, int, int]] = None,
                           render: Optional[Tuple[int, int]] = None,
                           cycle_to_next: bool = True,
                           backend: Optional[str] = None,
                           preset_pool: Optional[Sequence[str]] = None) -> int:
    """Drive one spawned screensaver window on a specific monitor.

    ``bounds`` is that monitor's desktop rect, so the window can be placed and
    filled without a fullscreen mode switch (which would fight the owner
    window). ``render`` is the capped render resolution for this screen.
    """
    signal.signal(signal.SIGTERM, _exit_when_player_closes)
    hangup = getattr(signal, "SIGHUP", None)
    if hangup is not None:
        signal.signal(hangup, _exit_when_player_closes)

    renderer = _make_saver_renderer(
        preset_name or get_active_preset()["name"], bounds, render, backend=backend
    )
    pool = list(preset_pool or DEFAULT_SAVER_POOL) if cycle_to_next else None
    session = read_span_session() or {}
    owner_pid = int(session.get("owner_pid", 0) or 0)
    if owner_pid:
        renderer._saver_owner_pid = owner_pid
    return _saver_loop(renderer, dwell, cycle_to_next, shared_session=session, preset_pool=pool)


def _saver_monitor_rects(renderer) -> List[Tuple[str, Tuple[int, int, int, int]]]:
    """Connected monitor rects, falling back to [] when unavailable."""
    try:
        rects = renderer.monitor_rects()
    except Exception:
        rects = []
    return list(rects or [])


def run_screensaver(preset_name: Optional[str] = None, dwell: float = 45.0,
                    fullscreen: bool = True, target_4k: bool = False,
                    cycle_to_next: bool = True, backend: Optional[str] = None,
                    all_screens: bool = True,
                    preset_pool: Optional[Sequence[str]] = None) -> int:
    """Run the visualizer as a screensaver across every connected screen.

    Behaviour:
      - fills **every** attached display with its own window
      - caps the render target at 1920x1200 (or 1920x1080 on panels that
        cannot do 1920x1200), then scales the picture up to fill the screen
      - advances through the preset list every ``dwell`` seconds, in step
        across all screens
      - keeps the scene animating even with no audio player running
      - exits on the first keypress or mouse event, on any screen
    """
    # The saver cycles the Dynamic Waves pair by default rather than the whole
    # library, so the wall reads as one effect. An explicit preset still locks
    # it, and an explicit pool wins over both.
    if not preset_pool and not preset_name:
        preset_pool = DEFAULT_SAVER_POOL
    # A screensaver owner must clean up its child windows on a normal stop, so
    # SIGTERM sets a flag the loop honours instead of exiting immediately and
    # orphaning the windows on the other screens.
    _stop = {"flag": False}

    def _saver_stop(_signum, _frame):
        _stop["flag"] = True

    signal.signal(signal.SIGTERM, _saver_stop)
    signal.signal(signal.SIGINT, _saver_stop)
    hangup = getattr(signal, "SIGHUP", None)
    if hangup is not None:
        signal.signal(hangup, _saver_stop)

    first = preset_name or get_active_preset()["name"]

    # Discover the monitors. GLFW must be initialised to enumerate them. We do
    # that once, then resize the SAME window onto the first monitor rather than
    # tearing GLFW down and starting it again (that cycle is not reliable).
    screens: List[Dict[str, Any]] = []
    renderer = _make_saver_renderer(first, None, None, backend=backend)
    try:
        renderer = _open_with_fallback(renderer, first, backend)
        if all_screens:
            screens = saver_screen_plan(_saver_monitor_rects(renderer))
    except Exception as exc:
        print(f"[Screensaver] monitor discovery failed: {exc}", file=sys.stderr)
        screens = []

    # Place the already-open owner window onto the first monitor at its capped
    # render size. Doing it after open() means the window is resized in place
    # instead of being created at the wrong size.
    if screens:
        first_sc = screens[0]
        renderer._saver_render = tuple(first_sc["render"])
        renderer._saver_bounds = tuple(first_sc["bounds"])
        try:
            renderer.apply_saver_geometry()
        except Exception as exc:
            print(f"[Screensaver] could not place the owner window: {exc}", file=sys.stderr)

    # Single-screen fallback: fill the default display.
    if len(screens) <= 1:
        pool = list(preset_pool or DEFAULT_SAVER_POOL) if cycle_to_next else None
        return _saver_loop(renderer, dwell, cycle_to_next, preset_pool=pool,
                           already_open=True, stop_flag=_stop)

    # Multi-screen: the first screen is owned by this process; every other
    # screen gets a child process pinned to that monitor.
    entry = visualizer_entry_path()
    if entry is None:
        print("[Screensaver] launcher not found; falling back to one screen", file=sys.stderr)
        renderer = _make_saver_renderer(first, None, None, backend=backend)
        return _saver_loop(renderer, dwell, cycle_to_next)

    pool = list(preset_pool or DEFAULT_SAVER_POOL) if cycle_to_next else None
    session = {
        "owner_pid": os.getpid(),
        "mode": "screensaver",
        "monitors": [sc["bounds"] for sc in screens],
        "renders": [sc["render"] for sc in screens],
        "started_at": time.time(),
        "children": [],
    }
    write_span_session(session)

    log = None
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        log = open(SPAN_LOG_FILE, "a", encoding="utf-8")
    except OSError:
        log = None

    children: List[subprocess.Popen] = []
    owner_preset_key = (pool[0] if pool else (get_active_preset(first)["key"]))
    try:
        # Screens after the first get their own window.
        for sc in screens[1:]:
            cmd = [
                sys.executable, str(entry),
                "--screensaver",
                "--saver-dwell", str(dwell),
                "--saver-bounds", ",".join(str(int(v)) for v in sc["bounds"]),
                "--saver-render", ",".join(str(int(v)) for v in sc["render"]),
                "--saver-role", "spawned",
            ]
            if preset_name:
                cmd += ["--saver-preset", str(preset_name)]
            try:
                proc = subprocess.Popen(
                    cmd, cwd=str(ROOT), stdin=subprocess.DEVNULL,
                    stdout=log or subprocess.DEVNULL, stderr=log or subprocess.DEVNULL,
                    start_new_session=True,
                )
            except Exception as exc:
                span_log(f"Screensaver could not open a window on {sc['bounds']}: {exc}")
                continue
            children.append(proc)
            session["children"].append(proc.pid)
            span_log(f"Screensaver window on {sc['name']} {sc['bounds']} at {sc['render']} (PID {proc.pid})")
        write_span_session(session)

        # This process drives the first screen with the renderer that already
        # enumerated the monitors and is already sitting on monitor one.
        renderer.screensaver = True
        print(f"[Screensaver] {len(screens)} screen(s); first at {screens[0]['render']}", file=sys.stderr, flush=True)
        return _saver_loop(renderer, dwell, cycle_to_next,
                           shared_session=session, preset_pool=pool,
                           already_open=True, stop_flag=_stop)
    finally:
        if log is not None:
            try:
                log.close()
            except OSError:
                pass
        for proc in children:
            _stop_saver_child(proc)
        # Only the wall that still owns the file may delete it. A newer saver
        # that took over must keep its session, or both walls die.
        live = read_span_session()
        ours = (
            live is None
            or (
                int(live.get("owner_pid", 0) or 0) == os.getpid()
                and live.get("started_at") == session.get("started_at")
            )
        )
        if ours:
            clear_span_session()


def _stop_saver_child(proc: subprocess.Popen) -> None:
    """Terminate one screensaver child, escalating if it ignores the signal."""
    try:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
    except Exception:
        pass


def _windows_idle_seconds() -> float:
    """Seconds since the last keyboard or mouse input via GetLastInputInfo."""
    try:
        class LASTINPUTINFO(ctypes.Structure):
            _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_ulong)]

        info = LASTINPUTINFO()
        info.cbSize = ctypes.sizeof(LASTINPUTINFO)
        user32 = ctypes.windll.user32
        kernel32 = ctypes.windll.kernel32
        if not user32.GetLastInputInfo(ctypes.byref(info)):
            return 0.0
        # GetTickCount and dwTime are both 32-bit DWORDs and wrap together, so
        # mask the subtraction to keep the result correct across the 49-day wrap.
        tick = int(kernel32.GetTickCount()) & 0xFFFFFFFF
        elapsed = (tick - int(info.dwTime)) & 0xFFFFFFFF
        return max(0.0, elapsed / 1000.0)
    except Exception:
        return 0.0


def idle_seconds() -> float:
    """Seconds since the last user input, best-effort per platform.

    Returns 0.0 when idle time cannot be determined, which callers treat as
    "user is active" so the saver never starts unexpectedly.
    """
    import shutil as _shutil
    if _IS_WIN:
        return _windows_idle_seconds()
    if _IS_MAC:
        try:
            out = subprocess.run(["ioreg", "-c", "IOHIDSystem"], capture_output=True, text=True, timeout=3).stdout
            import re as _re
            m = _re.search(r'"HIDIdleTime"\s*=\s*(\d+)', out)
            if m:
                return int(m.group(1)) / 1_000_000_000.0
        except Exception:
            return 0.0
        return 0.0
    # Linux / BSD: try xprintidle (X11), then the ConsoleKit/LoginD idle hint.
    if _shutil.which("xprintidle") and os.environ.get("DISPLAY"):
        try:
            out = subprocess.run(["xprintidle"], capture_output=True, text=True, timeout=3).stdout.strip()
            if out.isdigit():
                return int(out) / 1000.0
        except Exception:
            pass
    try:
        sessions = subprocess.run(["loginctl", "list-sessions", "--no-legend"],
                                  capture_output=True, text=True, timeout=3).stdout.split()
        for sid in sessions:
            props = subprocess.run(["loginctl", "show-session", sid, "-p", "IdleHint", "-p", "IdleSinceHint"],
                                   capture_output=True, text=True, timeout=3).stdout
            if "IdleHint=yes" in props:
                import re as _re
                m = _re.search(r"IdleSinceHint=(\d+)", props)
                if m:
                    return max(0.0, time.time() - int(m.group(1)) / 1_000_000.0)
    except Exception:
        pass
    return 0.0


def _exit_when_player_closes(signum, _frame):
    """Leave no visualizer window behind when the player or GUI sends SIGTERM."""
    os._exit(0)


def monitor_refresh_interval(renderer) -> float:
    """Seconds per frame the draw loop should sleep toward.

    The visualizer presents with FIFO, so this is normally the display's
    refresh cadence. A low-power GPU (Raspberry Pi) is capped lower: the
    raymarch cannot hold 60 Hz, and running the loop faster than it can draw
    only produces dropped frames and heat. ``MP_VISUALIZER_FPS_CAP`` overrides
    the cap; 0 disables it. Falls back to ``_FRAME_INTERVAL`` when GLFW cannot
    report a sensible refresh rate.
    """
    interval = _FRAME_INTERVAL
    g = getattr(renderer, "_glfw", None)
    if g is not None:
        try:
            mon = None
            finder = getattr(renderer, "span_monitor", None)
            if callable(finder):
                mon = finder()
            if not mon:
                current = getattr(renderer, "_current_monitor", None)
                if callable(current):
                    mon = current()
            if not mon:
                mon = g.glfwGetPrimaryMonitor()
            mode = g.glfwGetVideoMode(mon) if mon else None
            hz = int(mode.contents.refreshRate) if mode else 0
            if 20 <= hz <= 360:
                interval = 1.0 / float(hz)
        except Exception:
            pass

    cap = mp_raspberry_pi.visualizer_fps_cap()
    if cap > 0:
        capped = 1.0 / float(cap)
        # Never slow the loop below the cap; only lower the target when the
        # display is faster than the cap.
        if interval < capped:
            interval = capped
    return interval


# Power policy for the draw loop. While nothing is playing the scene only creeps
# (see march_advance), so it is drawn at IDLE_FPS_DEFAULT rather than at the
# display rate. A window that is minimized or hidden shows nothing, so it draws
# nothing and the loop only checks at HIDDEN_POLL_INTERVAL for it coming back.
IDLE_FPS_DEFAULT = 20
HIDDEN_POLL_INTERVAL = 0.25


def idle_fps() -> int:
    """Frame rate used while audio is not playing, or 0 to keep the display rate.

    ``MP_VISUALIZER_IDLE_FPS`` overrides it; ``0`` disables the reduction. The
    value is clamped to 5..60 so a typo cannot freeze the window.
    """
    raw = (os.environ.get("MP_VISUALIZER_IDLE_FPS") or "").strip()
    if not raw:
        return IDLE_FPS_DEFAULT
    try:
        value = int(raw)
    except ValueError:
        return IDLE_FPS_DEFAULT
    if value <= 0:
        return 0
    return max(5, min(60, value))


def paced_interval(active: float, playing: bool, hidden: bool) -> float:
    """Seconds between draws for the window's and the audio's current state.

    ``active`` is the display's refresh interval and is never shortened; these
    rules only slow the loop down. A hidden window polls at HIDDEN_POLL_INTERVAL
    until it is shown again, and a paused one is drawn at the idle rate.
    """
    active = max(1e-6, float(active))
    if hidden:
        return max(active, HIDDEN_POLL_INTERVAL, _idle_interval(active))
    if playing:
        return active
    return _idle_interval(active)


def _idle_interval(active: float) -> float:
    fps = idle_fps()
    if fps <= 0:
        return active
    return max(active, 1.0 / float(fps))


def loop_interval(renderer, bridge, active: float) -> float:
    """The draw interval for this frame, from the renderer and the telemetry bridge."""
    view_hidden = getattr(renderer, "view_hidden", None)
    hidden = bool(view_hidden()) if callable(view_hidden) else False
    return paced_interval(active, bool(getattr(bridge, "is_playing", True)), hidden)


def _frame_sleep(renderer, deadline: List[float]) -> float:
    """Yield the rest of the current refresh interval, then return the next one.

    The renderer presents with FIFO (vsync), so ``draw`` already blocks until
    the display is ready. Sleeping a fixed 8 ms *after* that block simply
    pushes the next frame past its refresh slot, which shows up as periodic
    25 ms frames even though no work was slow. Sleeping only the slack that is
    genuinely left over — and capping it — keeps the loop on the display's
    cadence without burning CPU in a spin.

    ``deadline`` is a one-element list holding the next intended present time,
    which lets the caller carry pacing state across frames.
    """
    mono = time.monotonic
    interval = deadline[1] if len(deadline) > 1 else _FRAME_INTERVAL
    now = mono()
    if now < deadline[0]:
        # Only sleep when there is enough slack for the sleep to be accurate;
        # below roughly a millisecond the syscall overhead and the scheduler's
        # timer resolution overshoot more than they save.
        slack = deadline[0] - now
        if slack > 0.0015:
            time.sleep(slack - 0.0006)
            now = mono()
    if now > deadline[0]:
        # Late: do not try to catch up by shortening the next interval, just
        # re-anchor so a single long frame cannot cause a burst.
        deadline[0] = now + interval
    else:
        deadline[0] += interval
    return now


def run_visualizer(preset_name: Optional[str] = None, max_seconds: Optional[float] = None,
                   fullscreen: bool = False, target_4k: bool = False,
                   backend: Optional[str] = None,
                   span_bounds: Optional[Tuple[int, int, int, int]] = None,
                   span_role: str = "",
                   stop_flag: Optional[Dict[str, bool]] = None) -> int:
    # One choke point for every launcher: the console menu, MP Gui, the Liquid
    # Player, the mixer, the Web Companion's Visualizer button and the tray all
    # end up here. A Raspberry Pi cannot drive this renderer, so it is refused
    # before a window is created rather than opened at an unusable frame rate.
    try:
        import mp_raspberry_pi as _pi
        if not _pi.visualizer_supported():
            print(_pi.visualizer_unsupported_reason(), file=sys.stderr)
            return 1
    except Exception:
        pass
    # Every launcher funnels through here, so the window cap cannot be
    # bypassed by a shortcut, a tray action or a second host. Count the other
    # visualizers, not this process, so the sixteenth window is still allowed.
    try:
        try:
            from liquid_visualizer_session import (
                MAX_VISUALIZER_WINDOWS,
                visualizer_window_limit_reached,
            )
        except ImportError:
            from scripts.liquid_visualizer_session import (
                MAX_VISUALIZER_WINDOWS,
                visualizer_window_limit_reached,
            )
        if visualizer_window_limit_reached(exclude_pid=os.getpid()):
            print(
                f"MP Visualizer: {MAX_VISUALIZER_WINDOWS} visualizer windows are "
                "already open. Close one before opening another.",
                file=sys.stderr,
            )
            return 1
    except Exception:
        pass
    signal.signal(signal.SIGTERM, _exit_when_player_closes)
    # Windows has no SIGHUP. Registering it aborted the visualizer before the window opened.
    hangup = getattr(signal, "SIGHUP", None)
    if hangup is not None:
        signal.signal(hangup, _exit_when_player_closes)
    renderer = _make_renderer(preset_name, fullscreen=fullscreen, target_4k=target_4k,
                              backend=backend, span_bounds=span_bounds, span_role=span_role)
    bridge = AudioTelemetryBridge()
    # The Web Companion's Visualizer button owns exactly one window. When this
    # process was started for it, the instance token in the environment is
    # published with the pid so the companion can toggle and close this window
    # and no other visualizer that happens to be running.
    #
    # The handlers are installed *before* open(), because the signals have
    # destructive defaults: an early SIGUSR1 would kill the process outright.
    # A command that arrives while the window is still being created is held
    # as a flag and applied by the first pump() after open().
    control = _window_control()
    control.install()
    renderer = _open_with_fallback(renderer, preset_name, backend,
                                   fullscreen=fullscreen, target_4k=target_4k,
                                   span_bounds=span_bounds, span_role=span_role)
    control.opened(renderer)
    monotonic = time.monotonic
    last_t = start_t = monotonic()
    active_interval = monitor_refresh_interval(renderer)
    pace = [last_t + _FRAME_INTERVAL, active_interval]
    update, draw = bridge.update, renderer.draw
    companion_host = _companion_host_pid()
    try:
        while not renderer.should_close:
            control.pump(renderer)
            if stop_flag and stop_flag.get("flag"):
                break
            # The player this window belongs behind has exited: go with it.
            if _companion_host_gone(companion_host):
                break
            now = monotonic()
            dt = now - last_t
            last_t = now
            if max_seconds is not None and (now - start_t) >= max_seconds: break
            update(dt)
            draw(bridge, False)
            interval = loop_interval(renderer, bridge, active_interval)
            if interval < pace[1]:
                # Coming out of a slow state: do not sleep out the old deadline.
                pace[0] = min(pace[0], monotonic() + interval)
            pace[1] = interval
            _frame_sleep(renderer, pace)
    except KeyboardInterrupt: pass
    finally:
        control.closed()
        renderer.close()
    return 0


def _companion_host_pid() -> int:
    """PID of the host that owns this companion window, or 0.

    Set by the glass host when it spawns its companion (the Liquid Player or
    MP Gui). A window the user opened with Z or from the desktop shortcut has
    no such owner and must outlive the player, so it never reports one.
    """
    if os.environ.get("MP_VISUALIZER_DETACHED") == "1":
        return 0
    raw = (os.environ.get("MP_VISUALIZER_HOST_PID") or "").strip()
    try:
        pid = int(raw)
    except (TypeError, ValueError):
        return 0
    return pid if pid > 1 and pid != os.getpid() else 0


def _companion_host_gone(host_pid: int) -> bool:
    """True when the owning host has exited.

    The companion is the background of the host's window, so it must never
    outlive it. Closing the player used to leave the visualizer on the
    desktop: the host retires its companion on the way out, but any path that
    skips that call -- Escape, Q, Alt+F4, a crash, a killed process -- left
    the window behind. Polling the owner's PID makes the companion clean up
    after itself whatever the reason.
    """
    if host_pid <= 0:
        return False
    try:
        return not pid_alive(host_pid)
    except Exception:
        return False


def _window_control():
    """The Web Companion channel for this window, or an inert stand-in."""
    try:
        from mp_visualizer_control import WindowControl
    except ImportError:
        from scripts.mp_visualizer_control import WindowControl
    return WindowControl()


def main(argv: Optional[List[str]] = None) -> int:
    p = argparse.ArgumentParser(prog="MP_Liquid_Visualizer", description="MP Liquid Visualizer — Native Vulkan borderless 3D audio-reactive visualizer (1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere)")
    p.add_argument("--preset", type=str, default=None, help="Select visualizer preset by name, key, or ID")
    p.add_argument("--random", "--random-preset", dest="random_preset", action="store_true", help="Launch with a random visualizer preset")
    p.add_argument("--set-preset", type=str, default=None, help="Persist active preset and exit")
    p.add_argument("--list-presets", action="store_true", help="List available visualizer presets and exit")
    p.add_argument("--fullscreen", "-fs", action="store_true", help="Launch visualizer in fullscreen mode (rendered at 1920x1080 on 4K)")
    p.add_argument("--4k", "--screen-4k", dest="target_4k", action="store_true", help="Launch visualizer on 4K display in fullscreen (rendered at 1920x1080)")
    p.add_argument("--screen", type=str, default=None, help="Target screen or monitor (e.g. '4k', 'hdmi', 'primary')")
    p.add_argument("--self-test", action="store_true", help="Run Vulkan render and pause/play verification")
    p.add_argument("--png", type=str, default=None, help="Output PNG path when running --self-test")
    p.add_argument("--max-seconds", type=float, default=None, help="Optional maximum runtime in seconds")
    p.add_argument("--backend", type=str, default=None, choices=("auto", "opengl", "vulkan", "metal", "gl", "vk", "mtl"),
                   help="Render backend: auto (default), metal (macOS), opengl, or vulkan. auto picks Metal on macOS, Vulkan for an NVIDIA driver, and OpenGL otherwise")
    p.add_argument("--screensaver", action="store_true", help="Run as a screensaver: fullscreen, auto-cycling presets, exits on any key or mouse input")
    p.add_argument("--saver-dwell", type=float, default=45.0, help="Seconds to hold each preset while in screensaver mode (default: 45)")
    p.add_argument("--saver-preset", type=str, default=None, help="Lock screensaver mode to one preset instead of cycling")
    p.add_argument("--saver-presets", type=str, default=None,
                   help="Comma-separated preset keys the screensaver cycles (default: the Dynamic Waves pair)")
    p.add_argument("--saver-windowed", action="store_true", help="Run the screensaver in a window instead of fullscreen")
    p.add_argument("--saver-bounds", type=str, default=None, help=argparse.SUPPRESS)
    p.add_argument("--saver-render", type=str, default=None, help=argparse.SUPPRESS)
    p.add_argument("--saver-role", type=str, default=None, help=argparse.SUPPRESS)
    # Internal flags used by F10 (mirror) and F11 (random) monitor spanning.
    p.add_argument("--span-bounds", type=str, default=None, help=argparse.SUPPRESS)
    p.add_argument("--span-role", type=str, default=None, help=argparse.SUPPRESS)
    # The Web Companion's MP Visualizer button stamps its instance token into
    # the command line so the pid in the state file can be verified as ours.
    p.add_argument("--web-instance", type=str, default=None, help=argparse.SUPPRESS)
    # The tray passes this on the command line as well as in the environment.
    # A launcher console between the tray and pythonw can drop the variable,
    # and every window would then open on the same rectangle.
    p.add_argument("--cascade-index", type=int, default=None, help=argparse.SUPPRESS)
    args = p.parse_args(argv)
    if args.cascade_index is not None:
        os.environ["MP_VISUALIZER_CASCADE_INDEX"] = str(max(0, int(args.cascade_index)))

    # A window started for the Web Companion's MP Visualizer button owns a
    # control channel (see mp_visualizer_control). The token doubles as the
    # command-line marker that proves the recorded pid is this window.
    if args.web_instance:
        try:
            from mp_visualizer_control import ENV_INSTANCE
        except ImportError:
            from scripts.mp_visualizer_control import ENV_INSTANCE
        os.environ[ENV_INSTANCE] = str(args.web_instance)

    if args.random_preset: args.preset = "random"
    if args.list_presets:
        active = get_active_preset()
        for pr in VISUALIZER_PRESETS:
            # Slots 1-9 are on the number keys; everything else is reachable
            # with the +/- cycle keys, so show a slot only when one exists.
            slot = _key_slot(pr)
            tag = f"{slot}." if slot else f" {pr['id'] + 1}."
            mark = "*" if pr["key"] == active["key"] else " "
            print(f"[{mark}] {tag} {pr['name']} ({pr['key']}) — Cover: {pr['album']}")
        return 0
    if args.set_preset is not None:
        saved = save_active_preset(args.set_preset)
        print(f"Active Preset set to: {saved['name']} ({saved['key']})")
        return 0
    if (args.preset is not None and args.preset.lower() not in _RAND_KEYS
            and (args.span_role or "").strip() != ROLE_SPAWNED):
        # Spawned F10/F11 windows only display their assigned preset.
        save_active_preset(args.preset)
    if args.self_test:
        # Forward the preset: dropping it here meant --preset only changed the
        # saved file, so the self-test always rendered whatever was saved last.
        preset_name = args.preset if args.preset and args.preset.lower() not in _RAND_KEYS else None
        run_self_test(args.png, preset_name=preset_name, backend=args.backend)
        return 0
    target_4k = bool(args.target_4k) or bool(args.screen and any(k in args.screen.lower() for k in ("4k", "hdmi", "uhd", "hisense")))

    if args.screensaver:
        # An explicit preset (or --saver-preset) locks the saver to one theme;
        # otherwise it tours the whole preset library.
        locked = args.saver_preset or (args.preset if args.preset and args.preset.lower() not in _RAND_KEYS else None)

        # A spawned screen is one window of a multi-monitor saver. It fills its
        # assigned monitor and marches at the capped resolution, then exits when
        # the owner closes the session (or when the user wakes the saver here).
        # --saver-presets names the pool to tour when no single preset is locked.
        pool = None
        if not locked and getattr(args, "saver_presets", None):
            pool = [k.strip() for k in str(args.saver_presets).split(",") if k.strip()]

        if (args.saver_role or "").strip() == "spawned":
            return run_screensaver_screen(
                preset_name=locked,
                dwell=max(0.0, float(args.saver_dwell)),
                bounds=parse_span_bounds(args.saver_bounds),
                render=_parse_pair(args.saver_render),
                cycle_to_next=not bool(locked),
                backend=args.backend,
                preset_pool=pool,
            )

        return run_screensaver(
            preset_name=locked,
            dwell=max(0.0, float(args.saver_dwell)),
            fullscreen=not args.saver_windowed,
            target_4k=target_4k,
            cycle_to_next=not bool(locked),
            backend=args.backend,
            preset_pool=pool,
        )

    return run_visualizer(
        preset_name=args.preset,
        max_seconds=args.max_seconds,
        fullscreen=bool(args.fullscreen),
        target_4k=target_4k,
        backend=args.backend,
        span_bounds=parse_span_bounds(args.span_bounds),
        span_role=(args.span_role or "").strip(),
    )

if __name__ == "__main__":
    ensure_macos_vulkan_loader()
    raise SystemExit(main())