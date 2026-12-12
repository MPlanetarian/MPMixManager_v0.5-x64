"""OpenGL liquid-glass window supporting wide GPU hardware (AMD Radeon, Intel, NVIDIA, older GPUs).

The glass is rendered with OpenGL (Core 3.3+ with compatibility fallback) on any available GPU.
GLFW supplies the X11 window and OpenGL context. The clear pane is achieved via KWin's
blur-behind and window opacity over the light frosted glass drawn by the GLSL shader.
"""

from __future__ import annotations

import colorsys
import ctypes
import math
import os
import platform
import re
import subprocess
import sys
import time
from ctypes import (
    CFUNCTYPE,
    POINTER,
    byref,
    c_char,
    c_char_p,
    c_double,
    c_float,
    c_int,
    c_size_t,
    c_uint,
    c_uint32,
    c_uint64,
    c_void_p,
)
from pathlib import Path

try:
    from desktop_launch_screen import place_on_main_screen, window_launch_origin
except ImportError:
    from scripts.desktop_launch_screen import place_on_main_screen, window_launch_origin

# Raspberry Pi / low-power ARM tuning. Import is cheap and stdlib-only, and
# every helper degrades to the pre-Pi behaviour on a normal desktop.
try:
    import mp_raspberry_pi
except ImportError:  # imported as scripts.liquid_glass_*
    from scripts import mp_raspberry_pi  # type: ignore

# Ensure PyOpenGL uses the correct platform backend
if sys.platform == "win32":
    os.environ.setdefault("PYOPENGL_PLATFORM", "wgl")
elif sys.platform != "darwin":
    # GLX for Linux / X11; macOS uses CGL which PyOpenGL picks up automatically
    os.environ.setdefault("PYOPENGL_PLATFORM", "glx")


def is_windows() -> bool:
    """Check if running on Windows."""
    return sys.platform == "win32" or platform.system().lower() == "windows"


def is_macos() -> bool:
    """Check if running on macOS."""
    return sys.platform == "darwin"


def raise_macos_process() -> None:
    """Bring this process onto the current Space.

    A GLFW window started from a background shell is created off the visible
    Space until the app is activated. G then looks like it did nothing.
    The macOS OpenGL host must use raise_macos_process_detached() instead:
    that file replaces ctypes.CDLL, and it fork()s before the window exists.
    """
    if not is_macos():
        return
    try:
        objc = ctypes.cdll.LoadLibrary("/usr/lib/libobjc.A.dylib")
        ctypes.cdll.LoadLibrary("/System/Library/Frameworks/AppKit.framework/AppKit")
    except OSError:
        return
    objc.objc_getClass.restype = ctypes.c_void_p
    objc.objc_getClass.argtypes = [ctypes.c_char_p]
    objc.sel_registerName.restype = ctypes.c_void_p
    objc.sel_registerName.argtypes = [ctypes.c_char_p]
    send = objc.objc_msgSend
    cls = objc.objc_getClass(b"NSRunningApplication")
    sel_pid = objc.sel_registerName(b"runningApplicationWithProcessIdentifier:")
    sel_act = objc.sel_registerName(b"activateWithOptions:")
    send.restype = ctypes.c_void_p
    send.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int]
    app = send(cls, sel_pid, os.getpid())
    if not app:
        return
    send.restype = ctypes.c_bool
    send.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ulonglong]
    # NSApplicationActivateAllWindows | NSApplicationActivateIgnoringOtherApps
    send(app, sel_act, 3)


def raise_macos_process_detached(pid: int | None = None) -> None:
    """Activate pid from a fresh interpreter.

    In-process AppKit does not raise the macOS OpenGL host over a fullscreen
    Terminal. A new Python process does, including one started in the background.
    """
    if not is_macos():
        return
    target = os.getpid() if pid is None else int(pid)
    script = (
        "import ctypes, sys\n"
        "pid = int(sys.argv[1])\n"
        "try:\n"
        "    objc = ctypes.CDLL('/usr/lib/libobjc.A.dylib')\n"
        "    ctypes.CDLL('/System/Library/Frameworks/AppKit.framework/AppKit')\n"
        "except OSError:\n"
        "    raise SystemExit(1)\n"
        "objc.objc_getClass.restype = ctypes.c_void_p\n"
        "objc.objc_getClass.argtypes = [ctypes.c_char_p]\n"
        "objc.sel_registerName.restype = ctypes.c_void_p\n"
        "objc.sel_registerName.argtypes = [ctypes.c_char_p]\n"
        "send = objc.objc_msgSend\n"
        "cls = objc.objc_getClass(b'NSRunningApplication')\n"
        "sel_pid = objc.sel_registerName(b'runningApplicationWithProcessIdentifier:')\n"
        "sel_act = objc.sel_registerName(b'activateWithOptions:')\n"
        "send.restype = ctypes.c_void_p\n"
        "send.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int]\n"
        "app = send(cls, sel_pid, pid)\n"
        "if not app:\n"
        "    raise SystemExit(1)\n"
        "send.restype = ctypes.c_bool\n"
        "send.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ulonglong]\n"
        "ok = send(app, sel_act, 3)\n"
        "raise SystemExit(0 if ok else 1)\n"
    )
    try:
        subprocess.Popen(
            [sys.executable, "-c", script, str(target)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            close_fds=True,
        )
    except OSError:
        return


def is_windows_10_or_11() -> bool:
    """Check if running on Windows 10 or Windows 11."""
    if not is_windows():
        return False
    try:
        ver = sys.getwindowsversion()
        return ver.major >= 10
    except Exception:
        return True


def windows_glfw_candidates():
    """GLFW DLL paths on Windows, including the pip `glfw` wheel.

    Bare `glfw3.dll` only works when it is already on the DLL search path.
    The pip package ships the DLL beside its own files, and a manual install
    may live under Program Files or LOCALAPPDATA.
    """
    paths = []
    seen = set()

    def add(path):
        if not path:
            return
        key = os.path.normcase(path)
        if key in seen:
            return
        seen.add(key)
        paths.append(path)

    try:
        import importlib.util
        spec = importlib.util.find_spec("glfw")
        origin = getattr(spec, "origin", None) if spec else None
        if origin and os.path.isfile(origin):
            pkg = os.path.dirname(origin)
            dll_names = {"glfw3.dll", "glfw.dll"}
            for dirpath, dirnames, filenames in os.walk(pkg):
                dirnames[:] = [name for name in dirnames if name != "__pycache__"]
                for filename in filenames:
                    if filename.lower() in dll_names:
                        add(os.path.join(dirpath, filename))
    except Exception:
        pass

    program_files = os.environ.get("ProgramFiles", r"C:\Program Files")
    program_files_x86 = os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")
    local_app = os.environ.get("LOCALAPPDATA", "")
    for full in (
        os.path.join(program_files, "glfw", "lib", "glfw3.dll"),
        os.path.join(program_files_x86, "glfw", "lib", "glfw3.dll"),
        os.path.join(local_app, "Programs", "glfw", "glfw3.dll") if local_app else "",
        os.path.join(local_app, "Programs", "glfw", "lib", "glfw3.dll") if local_app else "",
    ):
        if full and os.path.isfile(full):
            add(full)

    try:
        from ctypes.util import find_library
        for name in ("glfw3", "glfw"):
            found = find_library(name)
            if found and "glfw" in os.path.basename(found).lower():
                add(found)
    except Exception:
        pass

    add("glfw3.dll")
    add("glfw.dll")
    return paths


def load_glfw_dll():
    """Load the GLFW shared library across Windows, macOS, and Linux."""
    if is_windows():
        last_error = None
        for cand in windows_glfw_candidates():
            directory = os.path.dirname(cand) if os.path.isabs(cand) else ""
            if directory and os.path.isdir(directory):
                try:
                    os.add_dll_directory(directory)
                except (AttributeError, OSError):
                    pass
            try:
                return ctypes.CDLL(cand)
            except OSError as exc:
                last_error = exc
                continue
        raise RuntimeError(
            "Could not load GLFW on Windows. Install it with: pip install glfw "
            "(the wheel ships glfw3.dll), or put glfw3.dll in PATH."
        ) from last_error
    if is_macos():
        candidates = ["libglfw.3.dylib", "libglfw.dylib"]
        try:
            from ctypes.util import find_library
            f = find_library("glfw")
            if f and f not in candidates:
                candidates.insert(0, f)
        except Exception:
            pass
        # Also check Homebrew paths
        for prefix in ("/opt/homebrew/lib", "/usr/local/lib"):
            for name in ("libglfw.3.dylib", "libglfw.dylib"):
                full = os.path.join(prefix, name)
                if os.path.isfile(full) and full not in candidates:
                    candidates.insert(0, full)
        for cand in candidates:
            try:
                return ctypes.CDLL(cand)
            except OSError:
                continue
        raise RuntimeError(
            "Could not load GLFW on macOS. Install via: brew install glfw"
        )
    return ctypes.CDLL("libglfw.so.3")

ROOT = Path(__file__).resolve().parent.parent
SHADER_DIR = ROOT / "shaders"

# Theme colours and aliases live in one shared module. The three renderers
# used to carry separate copies, and their alias maps drifted: `cosmic
# dreamworlds` worked on Vulkan but silently fell back on the default OpenGL
# backend. Import the single table instead.
try:
    from mp_theme_palette import (
        THEME_COLORS,
        THEME_ALIASES,
        normalize_theme_name,
        theme_colors,
    )
except ImportError:  # imported as scripts.liquid_glass_*
    from scripts.mp_theme_palette import (  # type: ignore
        THEME_COLORS,
        THEME_ALIASES,
        normalize_theme_name,
        theme_colors,
    )

# GLFW Constants
GLFW_RESIZABLE = 0x00020003
GLFW_VISIBLE = 0x00020004
GLFW_DECORATED = 0x00020005
GLFW_FOCUSED = 0x00020001
GLFW_TRANSPARENT = 0x0002000A
GLFW_FOCUS_ON_SHOW = 0x0002000C
GLFW_CLIENT_API = 0x00022001
GLFW_OPENGL_API = 0x00030001
GLFW_CONTEXT_VERSION_MAJOR = 0x00022002
GLFW_CONTEXT_VERSION_MINOR = 0x00022003
GLFW_OPENGL_FORWARD_COMPAT = 0x00022006
GLFW_OPENGL_PROFILE = 0x00022008
GLFW_OPENGL_CORE_PROFILE = 0x00032001
GLFW_PLATFORM = 0x00050003
GLFW_PLATFORM_X11 = 0x00060004
GLFW_PRESS = 1
GLFW_KEY_ESCAPE = 256
GLFW_RELEASE = 0


class _GLFWvidmode(ctypes.Structure):
    """The part of GLFW's video-mode struct this module reads."""

    _fields_ = [
        ("width", c_int),
        ("height", c_int),
        ("redBits", c_int),
        ("greenBits", c_int),
        ("blueBits", c_int),
        ("refreshRate", c_int),
    ]


def monitor_refresh_hz(glfw, window=None) -> int:
    """Refresh rate of the monitor a window is on, or 0 when unknown.

    Used only to choose a vsync divisor, so a failure here is harmless: the
    caller falls back to interval 1 and its own frame deadline.

    The GLFW functions are shared by every module that loaded the same
    ``libglfw`` handle. Their prototypes must be restored after the call:
    leaving ``glfwGetVideoMode`` as a plain ``c_void_p`` made the visualizer's
    later monitor lookup fail, so fullscreen fell back to the primary screen
    and the work-area size.
    """
    video_mode = getattr(glfw, "glfwGetVideoMode", None)
    old_restype = getattr(video_mode, "restype", None)
    old_argtypes = getattr(video_mode, "argtypes", None)
    try:
        monitor = None
        if window is not None and hasattr(glfw, "glfwGetWindowMonitor"):
            glfw.glfwGetWindowMonitor.restype = c_void_p
            glfw.glfwGetWindowMonitor.argtypes = [c_void_p]
            monitor = glfw.glfwGetWindowMonitor(window)
        if not monitor:
            glfw.glfwGetPrimaryMonitor.restype = c_void_p
            glfw.glfwGetPrimaryMonitor.argtypes = []
            monitor = glfw.glfwGetPrimaryMonitor()
        if not monitor or video_mode is None:
            return 0
        video_mode.restype = POINTER(_GLFWvidmode)
        video_mode.argtypes = [c_void_p]
        mode = video_mode(monitor)
        if not mode:
            return 0
        hz = int(mode.contents.refreshRate)
        return hz if 20 <= hz <= 360 else 0
    except Exception:
        return 0
    finally:
        # Another module's ctypes view of the same function must survive this
        # probe; the visualizer's fullscreen monitor lookup depends on it.
        if video_mode is not None and old_restype is not None:
            try:
                video_mode.restype = old_restype
                if old_argtypes is not None:
                    video_mode.argtypes = old_argtypes
            except Exception:
                pass


def theme_rgb(name):
    """Colours for a theme name or label, resolved by the shared table."""
    return theme_colors(name)


def theme_uses_dark_glass(name) -> bool:
    """Match the shader's opaque dark panes.

    Into Darkness is the black void. Retro Linux Memories is the charcoal
    field #2d2d2d. Every other theme is the pale still-water field that
    MP Gui, the Liquid Player and the console manager share.
    """
    if normalize_theme_name(name) == "retro_linux_memories":
        return True
    colors = theme_rgb(name)
    blended = tuple(colors[0][i] + (colors[1][i] - colors[0][i]) * 0.42 for i in range(3))
    theme = tuple(blended[i] + (colors[2][i] - blended[i]) * 0.20 for i in range(3))
    luma = (0.299 * theme[0] + 0.587 * theme[1] + 0.114 * theme[2]) / 255.0
    return luma < 0.001


def glass_text_rgb(r: int, g: int, b: int, floor: int = 36) -> tuple[int, int, int]:
    """Pull a light glyph down toward a dark ink, keeping its hue.

    The pale liquid-glass pane is about rgb(190, 205, 220). White, ice, and
    neon cyan sit on top of that and disappear. Colors that are already dark
    enough are left alone. Cells drawn on a solid highlight keep their own
    foreground; this helper is only for text sitting on the glass.
    """
    luma = 0.299 * r + 0.587 * g + 0.114 * b
    if luma < 140:
        return int(r), int(g), int(b)
    scale = float(floor) / luma
    return (
        max(0, min(255, int(round(r * scale)))),
        max(0, min(255, int(round(g * scale)))),
        max(0, min(255, int(round(b * scale)))),
    )


def glass_foreground_rgb(theme_name) -> tuple[int, int, int]:
    """Terminal text ink that stays readable on the active glass pane.

    Most themes draw the pale still-water field, where white text disappears,
    so those use a dark ink. Into Darkness and Retro Linux Memories are
    opaque dark panes, so they keep a light ink. This mirrors
    ``theme_uses_dark_glass``.
    """
    if theme_uses_dark_glass(theme_name):
        return (236, 240, 244)
    return (24, 26, 34)


# Same hues as the manager menu text. Retro Terminal stays white.
THEME_TEXT = {
    # Dark gold, orange, amber and green: the same hues as the manager menu,
    # pulled down so they read on the light console tints.
    "stream_of_frequency": (98, 91, 5),
    "dreamworlds_ultra": (216, 180, 254),
    "dynamic_rainbow_liquid_glass": (255, 20, 237),
    "cosmic_supernova": (129, 64, 7),
    "dreamworlds_neon": (219, 20, 255),
    "retro_studio": (114, 88, 13),
    "cyber_neon": (255, 20, 20),
    "phosphor": (67, 105, 6),
    "ice_cold": (20, 147, 255),
    "retro_terminal": (255, 255, 255),
    # Deep maroon body ink for Sensorium Interface's light coral console pane. The bright
    # chartreuse stays in the glass palette and selection bar.
    "sensorium": (43, 10, 16),
    "sensorium_reimagined": (36, 18, 16),
    "retro_linux_memories": (255, 183, 20),
    "into_darkness_void_out": (255, 255, 255),
    "solarized": (219, 255, 20),
    "tokyo": (255, 75, 20),
    "monokai": (56, 255, 20),
    "emerald": (20, 255, 93),
    # MS Windows 95 GUI: black WindowText on the silver window face, matching
    # the manager's menu ink.
    "ms_windows_95_gui": (0, 0, 0),
    # Apple label graphite on the Golden Gate pinstripe.
    "apple_macos_x_classic": (29, 29, 31),
    # Deep ruby on the wine-tint pane. The same ink the manager menu uses.
    # The Whitest White paints a white console pane, so its body ink has to be
    # black. It was missing from this table, which meant theme_text_rgb fell
    # through to the pink default and drew pink rows on a white pane.
    "the_whitest_white": (0, 0, 0),
}


def theme_text_rgb(name) -> tuple[int, int, int]:
    """Return the selected theme's vivid text hue (never gray or black)."""
    key = THEME_ALIASES.get(str(name or "").strip().lower(), str(name or "").strip().lower())
    return THEME_TEXT.get(key, (255, 20, 183))


def get_dynamic_theme_state(theme_name, base_opacity=1.0, current_time=None):
    """
    For 'dynamic_rainbow_liquid_glass':
    - Dynamically cycles liquid glass through all rainbow colors slowly over time.
    - Oscillates transparency between -9% and +9% over a 6-second period.
    Returns (colors_tuple, effective_opacity, transparency_factor).
    """
    key = THEME_ALIASES.get(str(theme_name or "").strip().lower(), str(theme_name or "").strip().lower())
    if key == "dynamic_rainbow_liquid_glass":
        t = time.time() if current_time is None else current_time
        # 1. Dynamic rainbow colors: smooth 18-second sweep through all rainbow hues
        h0 = (t / 18.0) % 1.0
        hA = h0
        hB = (h0 + 0.16) % 1.0
        hC = (h0 + 0.40) % 1.0
        rA, gA, bA = [int(round(c * 255)) for c in colorsys.hsv_to_rgb(hA, 0.88, 1.0)]
        rB, gB, bB = [int(round(c * 255)) for c in colorsys.hsv_to_rgb(hB, 0.94, 0.98)]
        rC, gC, bC = [int(round(c * 255)) for c in colorsys.hsv_to_rgb(hC, 0.92, 1.0)]
        colors = ((rA, gA, bA), (rB, gB, bB), (rC, gC, bC))

        # 2. Dynamic transparency oscillation: alternating between -9% and +9% over a 6-second period
        omega = 2.0 * math.pi / 6.0
        transparency_factor = 1.0 + 0.09 * math.sin(omega * t)
        effective_opacity = max(0.01, min(1.20, float(base_opacity) * transparency_factor))
        return colors, effective_opacity, transparency_factor

    if key == "sensorium_reimagined":
        t = time.time() if current_time is None else current_time
        try:
            from sensorium_reimagined import glass_accents, read_epoch
        except ImportError:
            from scripts.sensorium_reimagined import glass_accents, read_epoch
        return glass_accents(t, read_epoch(t)), float(base_opacity), 1.0

    colors = theme_rgb(theme_name)
    return colors, float(base_opacity), 1.0


def read_player_theme(config_dir=None):
    path = Path(config_dir) if config_dir else Path.home() / ".config" / "mix-manager"
    theme_file = path / "theme"
    try:
        name = theme_file.read_text(encoding="utf-8").strip().lower()
    except OSError:
        name = "dynamic_rainbow_liquid_glass"
    return name or "dynamic_rainbow_liquid_glass"


def _rgb01(rgb):
    return (rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0)


FALLBACK_VERT_SRC = """#version 330 core
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
out vec2 vUv;
void main() {
    vUv = aUv;
    gl_Position = vec4(aPos, 0.0, 1.0);
}
"""

FALLBACK_FRAG_SRC = """#version 330 core
in vec2 vUv;
out vec4 outColor;

uniform vec4 u_res;
uniform vec4 u_themeA;
uniform vec4 u_themeB;
uniform vec4 u_themeC;
uniform vec4 u_bezel;
uniform vec4 u_panel0;
uniform vec4 u_panel1;
uniform sampler2D u_skinTex;
uniform float u_hasSkin;

struct GlassUBO_t {
    vec4 res;
    vec4 themeA;
    vec4 themeB;
    vec4 themeC;
    vec4 bezel;
    vec4 panel0;
    vec4 panel1;
};

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

float sdRoundRect(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float panelMask(vec2 frag, vec4 r) {
    if (r.z < 4.0 || r.w < 4.0) {
        return 0.0;
    }
    vec2 halfSize = 0.5 * r.zw;
    float rad = clamp(min(halfSize.x, halfSize.y) * 0.18, 8.0, 22.0);
    float d = sdRoundRect(frag - (r.xy + halfSize), halfSize, rad);
    float body = 1.0 - smoothstep(-0.5, 1.5, d);
    return body;
}

void main() {
    GlassUBO_t u = GlassUBO_t(u_res, u_themeA, u_themeB, u_themeC, u_bezel, u_panel0, u_panel1);

    vec2 frag = vUv * u.res.xy;
    vec2 center = 0.5 * u.res.xy;
    vec2 p = frag - center;
    float rad = u.bezel.y;

    vec2 halfSize = center - vec2(1.0);
    float outer = sdRoundRect(p, halfSize, rad);
    if (outer > 0.6) {
        outColor = vec4(0.0);
        return;
    }

    vec3 hi = u.themeA.rgb;
    vec3 accent = u.themeB.rgb;
    vec3 refl = u.themeC.rgb;
    vec3 theme = mix(hi, accent, 0.42);
    theme = mix(theme, refl, 0.20);

    vec2 uv = frag / u.res.xy;
    float n = fbm(uv * 4.6);
    float n2 = fbm(uv * 9.5 + vec2(3.1, 8.4));
    float caust = smoothstep(0.58, 0.86, n);
    float caustFine = smoothstep(0.74, 0.92, n2);

    float title = panelMask(frag, u.panel0);
    float library = panelMask(frag, u.panel1);
    float panel = max(title, library);

    vec3 water;
    if (u_hasSkin > 0.5) {
        // --- CRYSTAL CLEAR WATER LOOK WITH FULL-WINDOW COVER IMAGE ---
        // Aquatic optical refraction through clear water layer:
        vec2 waterWave = vec2(
            sin(uv.y * 36.0 + n * 4.0) * 0.0022 + (n2 - 0.5) * 0.0025,
            cos(uv.x * 28.0 + n2 * 4.0) * 0.0022 + (n - 0.5) * 0.0025
        );
        vec2 skinUv = clamp(uv + waterWave, 0.0, 1.0);
        vec4 skinSample = texture(u_skinTex, skinUv);

        // Pristine, crystal-clear water with bright aquatic caustics & shimmer:
        float caustClear = pow(caustFine, 1.6) * 0.38 + pow(caust, 2.0) * 0.22;
        vec3 caustGlint = mix(vec3(1.0), theme, 0.25) * caustClear;

        // Inside the panels: translucent water well for pristine terminal text readability
        vec3 clearBase = mix(skinSample.rgb, skinSample.rgb * 0.32, panel * 0.65);
        // Subtle crystalline water purity tint
        clearBase = mix(clearBase, clearBase + vec3(0.04, 0.12, 0.10), 0.12);
        clearBase += caustGlint;
        water = clearBase;
    } else {
        water = vec3(0.76, 0.80, 0.87);
        water = mix(water, theme, 0.22);
        water += theme * (caust * 0.16 + caustFine * 0.08);
        water += vec3(0.95, 0.97, 1.0) * caustFine * 0.04;
        vec3 panelCol = mix(vec3(0.20, 0.22, 0.28), theme, 0.25);
        water = mix(water, panelCol, panel * 0.88);
    }

    float panelLip = 0.0;
    if (u.panel0.z > 4.0) {
        vec2 h0 = 0.5 * u.panel0.zw;
        float d0 = sdRoundRect(frag - (u.panel0.xy + h0), h0, 14.0);
        panelLip = max(panelLip, exp(-pow((abs(d0) - 1.5) / 2.2, 2.0)));
    }
    if (u.panel1.z > 4.0) {
        vec2 h1 = 0.5 * u.panel1.zw;
        float d1 = sdRoundRect(frag - (u.panel1.xy + h1), h1, 16.0);
        panelLip = max(panelLip, exp(-pow((abs(d1) - 1.5) / 2.4, 2.0)));
    }
    if (u_hasSkin > 0.5) {
        water += mix(vec3(1.0), theme, 0.35) * panelLip * 0.32;
    } else {
        water += mix(vec3(1.0), theme, 0.45) * panelLip * 0.22;
    }

    // Sloped outer edge. Distance across the bevel changes what it reflects.
    // Clear liquid glass effect: smooth specular reflections with no frosty snow stipple.
    float edge = max(-outer, 0.0);
    float bz = max(u.bezel.x, 2.0);
    float large = exp(-pow((edge - bz * 0.5) / max(bz * 0.45, 1.0), 2.0));
    float shoulder = exp(-pow((edge - bz * 0.85) / max(bz * 0.35, 0.8), 2.0));
    float hair = 1.0 - smoothstep(0.15, min(1.2, bz * 0.35), edge);

    vec3 col = water;
    if (u_hasSkin > 0.5) {
        // Pristine clear water rim reflections & liquid caustics
        col = mix(col, mix(vec3(1.0), theme, 0.20), large * 0.72);
        col = mix(col, mix(theme, vec3(1.0), 0.35), shoulder * 0.48);
        col = mix(col, vec3(1.0), hair * 0.85);
    } else {
        col = mix(col, mix(vec3(1.0), theme, 0.28), large * 0.80);
        col = mix(col, mix(theme, vec3(1.0), 0.25), shoulder * 0.55);
        col = mix(col, vec3(1.0), hair);
    }

    vec2 m = vec2(u.themeA.w, u.themeB.w);
    vec2 lp = (m - uv) * vec2(max(u.res.w, 0.5), 1.0);
    float spec = pow(max(0.0, 1.0 - length(lp) * 1.8), 8.0);
    col += vec3(1.0) * spec * (u_hasSkin > 0.5 ? 0.36 : 0.28) * large;

    if (u.bezel.w > 0.5) {
        float margin = max(u.bezel.x, 8.0);
        vec2 cpos = vec2(u.res.x - margin * 0.72, margin * 0.62);
        float cd = length(frag - cpos);
        float cr = margin * 0.30;
        float disc = smoothstep(cr + 0.8, cr - 1.2, cd);
        vec3 discCol = mix(vec3(0.98, 0.985, 1.0), theme, 0.06);
        col = mix(col, discCol, disc);
        float ring = (1.0 - smoothstep(0.15, 1.6, abs(cd - (cr - 1.0)))) * disc;
        col = mix(col, vec3(1.0), ring);
        float xmark = min(
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) - (frag.y - cpos.y))),
            smoothstep(4.2, 1.3, abs((frag.x - cpos.x) + (frag.y - cpos.y)))
        );
        xmark *= smoothstep(cr * 0.58, cr * 0.20, cd);
        col = mix(col, vec3(0.02, 0.02, 0.025), xmark);
    }

    float alpha = mix(0.52, 0.78, panel);
    if (u.themeC.w > 0.0) {
        alpha *= u.themeC.w;
    }
    float voidOut = 1.0 - step(0.001, dot(theme, vec3(0.299, 0.587, 0.114)));
    col = mix(col, vec3(0.0), voidOut);
    alpha = mix(alpha, 1.0, voidOut);
    float rim = smoothstep(0.8, -0.4, outer);
    alpha *= rim;
    // res.z is the transparency bar. Its right end is zero transparency.
    float requested = clamp(u.res.z, 0.0, 1.0);
    float solid = smoothstep(0.84, 1.0, requested);
    alpha = mix(alpha, rim, solid);
    vec3 rgb = clamp(col, 0.0, 1.0);
    if (u.bezel.z > 0.5) {
        outColor = vec4(rgb * alpha, alpha);
    } else {
        outColor = vec4(rgb, 1.0);
    }
}
"""

SKIN_FILES = {
    # The three cover-wrapped Liquid Glass skins were retired. The shader
    # path stays for a future asset pack, but no theme registers a skin.
}


class LiquidGlassRendererOpenGL:
    """A borderless X11 window rendered via OpenGL supporting AMD, Intel, NVIDIA, and legacy GPUs."""

    bezel_px = 7  # Reduced by 86% from 52px for sleek slim borders
    radius_px = 36
    clear_opacity = 0.70

    def __init__(self, width=1280, height=820, title="MP Audio Player (Liquid Glass - OpenGL)"):
        self.width = int(width)
        self.height = int(height)
        self.title = title
        self.vendor_name = "Unknown"
        self.renderer_name = "OpenGL Generic"
        self.gl_version = "Unknown"
        self.cursor = (0.0, 0.0)
        # False once the pointer leaves the window. The cursor position stops
        # updating at that point, so hover-only UI (the transparency bar) uses
        # this flag to keep from latching on at the last interior position.
        self.cursor_inside = True
        self.panels = ((0.0, 0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0))
        self.mouse_down = False
        self.presses = []
        self.should_close = False
        self.shaped = False
        self._shape_size = (0, 0)
        self._cur_pos = (72, 64)
        self._alive = False
        self._window = None
        self._vao = 0
        self._vbo = 0
        self._skin_textures = {}
        self._prog = 0
        self._u_locs = {}
        # Set by _create_window to the context that was actually granted.
        self.requested_gl = (3, 3, "core")
        # True when the transparent framebuffer had to be dropped to get a
        # context; the glass then draws over an opaque window instead.
        self.transparency_unavailable = False
        # Filled by _init_gl once GL_VERSION is known; the shader compiles
        # against this version so a 3.1 driver gets GLSL 1.40 source.
        self.glsl_version = "330"

    @property
    def summary(self):
        return (
            f"OpenGL device: {self.renderer_name} "
            f"(vendor: {self.vendor_name}, version: {self.gl_version}, GLSL {self.glsl_version})"
        )

    def open(self):
        # Before GLFW creates the window, or the taskbar keeps pythonw's icon.
        try:
            from windows_taskbar_icon import claim_current_app
        except ImportError:
            from scripts.windows_taskbar_icon import claim_current_app
        claim_current_app()
        if is_windows():
            self._step = "glfw"
            self._glfw = load_glfw_dll()
            self._bind_glfw()
            self._x11 = None
            self._xext = None
        elif is_macos():
            self._step = "glfw"
            self._glfw = load_glfw_dll()
            self._bind_glfw()
            self._x11 = None
            self._xext = None
        else:
            self._step = "x11 threads"
            self._x11 = ctypes.CDLL("libX11.so.6")
            self._x11.XInitThreads.restype = c_int
            self._x11.XInitThreads()
            self._bind_x11()
            self._install_x_error_handler()
            self._bind_xext()

            self._step = "glfw"
            self._glfw = load_glfw_dll()
            self._bind_glfw()
            # Pin the X11 platform only on GLFW 3.4+. On 3.3 the symbol is
            # absent and glfwInit picks the available platform itself, which
            # is exactly what a Raspberry Pi OS image needs.
            if hasattr(self._glfw, "glfwInitHint"):
                self._glfw.glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_X11)

        result = self._glfw.glfwInit()
        if not result:
            raise RuntimeError("glfwInit failed")

        self._step = "window"
        self._window = self._create_window()
        if not is_windows() and not is_macos() and self.x11_window():
            place_on_main_screen(
                self.set_window_pos,
                self.x11_window(),
                72,
                64,
                flush=lambda: self._x11.XFlush(self.x11_display()) if self._x11 and self.x11_display() else None,
                title_contains=self.title,
                window_size=self.window_size(),
            )
        self._apply_window_icon()
        try:
            from windows_taskbar_icon import apply_process_windows
        except ImportError:
            from scripts.windows_taskbar_icon import apply_process_windows
        apply_process_windows()
        self._bind_input()
        self._glfw.glfwMakeContextCurrent(self._window)
        try:
            # Divide vsync when the display outruns the frame cap, so a Pi
            # blocks in the driver instead of spinning. A desktop has no cap
            # and keeps interval 1 (full refresh rate).
            self._glfw.glfwSwapInterval(
                mp_raspberry_pi.swap_interval_for_cap(
                    monitor_refresh_hz(self._glfw, self._window),
                    mp_raspberry_pi.visualizer_fps_cap(),
                )
            )
        except Exception:
            pass

        self._step = "opengl init"
        self._init_gl()
        self._create_pipeline()
        self._apply_shape()
        self._alive = True
        if is_macos():
            raise_macos_process()
            raise_macos_process_detached()
        print(self.summary, flush=True)
        return self

    def close(self):
        if not self._alive:
            self._destroy_window()
            return
        try:
            from OpenGL import GL
            if self._prog:
                GL.glDeleteProgram(self._prog)
            if self._vao:
                GL.glDeleteVertexArrays(1, [self._vao])
            if self._vbo:
                GL.glDeleteBuffers(1, [self._vbo])
        except Exception:
            pass
        self._alive = False
        self._destroy_window()

    def request_close(self):
        self.should_close = True
        if self._window:
            self._glfw.glfwSetWindowShouldClose(self._window, 1)

    def set_panels(self, panels):
        rects = []
        for rect in list(panels)[:2]:
            x, y, w, h = rect
            rects.append((float(x), float(y), float(w), float(h)))
        while len(rects) < 2:
            rects.append((0.0, 0.0, 0.0, 0.0))
        self.panels = tuple(rects)

    def window_size(self):
        if getattr(self, "_cur_size", None) is not None:
            return self._cur_size
        w, h = c_int(), c_int()
        self._glfw.glfwGetWindowSize(self._window, byref(w), byref(h))
        self._cur_size = (int(w.value), int(h.value))
        return self._cur_size

    def framebuffer_size(self):
        if getattr(self, "_cur_fb_size", None) is not None:
            return self._cur_fb_size
        w, h = c_int(), c_int()
        self._glfw.glfwGetFramebufferSize(self._window, byref(w), byref(h))
        self._cur_fb_size = (max(1, int(w.value)), max(1, int(h.value)))
        return self._cur_fb_size

    def window_pos(self):
        if getattr(self, "_cur_pos", None) is not None:
            return self._cur_pos
        x, y = c_int(), c_int()
        self._glfw.glfwGetWindowPos(self._window, byref(x), byref(y))
        pos = (int(x.value), int(y.value))
        self._cur_pos = pos
        return pos

    def set_window_pos(self, x, y):
        pos = (int(x), int(y))
        self._cur_pos = pos
        self._glfw.glfwSetWindowPos(self._window, pos[0], pos[1])

    def set_window_size(self, w, h):
        self._cur_size = (int(w), int(h))
        self._glfw.glfwSetWindowSize(self._window, int(w), int(h))
        self._resize = True

    def get_workarea(self):
        """Monitor workarea (x, y, width, height) where this window is located."""
        if not self._window:
            return 0, 0, 1920, 1080
        wx, wy = self.window_pos()
        self._glfw.glfwGetPrimaryMonitor.restype = c_void_p
        mon = self._glfw.glfwGetPrimaryMonitor()
        count = c_int()
        self._glfw.glfwGetMonitors.restype = POINTER(c_void_p)
        self._glfw.glfwGetMonitors.argtypes = [POINTER(c_int)]
        if hasattr(self._glfw, "glfwGetMonitorWorkarea"):
            self._glfw.glfwGetMonitorWorkarea.argtypes = [
                c_void_p,
                POINTER(c_int),
                POINTER(c_int),
                POINTER(c_int),
                POINTER(c_int),
            ]
            mons = self._glfw.glfwGetMonitors(byref(count))
            if mons and count.value > 0:
                for i in range(count.value):
                    m = mons[i]
                    mx, my, mw, mh = c_int(), c_int(), c_int(), c_int()
                    self._glfw.glfwGetMonitorWorkarea(m, byref(mx), byref(my), byref(mw), byref(mh))
                    if mx.value <= wx < mx.value + mw.value and my.value <= wy < my.value + mh.value:
                        return int(mx.value), int(my.value), int(mw.value), int(mh.value)
                # Fallback to primary monitor workarea
                mx, my, mw, mh = c_int(), c_int(), c_int(), c_int()
                self._glfw.glfwGetMonitorWorkarea(mon, byref(mx), byref(my), byref(mw), byref(mh))
                if mw.value > 0 and mh.value > 0:
                    return int(mx.value), int(my.value), int(mw.value), int(mh.value)
        if is_windows():
            try:
                class RECT(ctypes.Structure):
                    _fields_ = [("left", c_int), ("top", c_int), ("right", c_int), ("bottom", c_int)]
                rc = RECT()
                # SPI_GETWORKAREA = 0x0030
                if ctypes.windll.user32.SystemParametersInfoW(0x0030, 0, byref(rc), 0):
                    return int(rc.left), int(rc.top), int(rc.right - rc.left), int(rc.bottom - rc.top)
            except Exception:
                pass
        disp = self.x11_display()
        if disp and getattr(self, "_x11", None):
            try:
                screen = self._x11.XDefaultScreen(disp)
                rw = self._x11.XDisplayWidth(disp, screen)
                rh = self._x11.XDisplayHeight(disp, screen)
                return 0, 0, int(rw), int(rh)
            except Exception:
                pass
        return 0, 0, 1920, 1080

    def win32_window(self):
        if not self._window or not getattr(self, "_glfw", None):
            return None
        if hasattr(self._glfw, "glfwGetWin32Window"):
            return self._glfw.glfwGetWin32Window(self._window)
        return None

    def x11_window(self):
        if is_windows() or is_macos() or not hasattr(self._glfw, "glfwGetX11Window"):
            return 0
        return int(self._glfw.glfwGetX11Window(self._window))

    def x11_display(self):
        if is_windows() or is_macos() or not hasattr(self._glfw, "glfwGetX11Display"):
            return None
        return self._glfw.glfwGetX11Display(self._window)

    def poll(self):
        self._glfw.glfwPollEvents()
        if self._glfw.glfwWindowShouldClose(self._window):
            self.should_close = True
        return not self.should_close

    def draw_player_visualizer_background(self, fw, fh) -> bool:
        """Draw the in-window visualizer when no companion window is behind this one.

        Linux and macOS show the standalone MP Visualizer as a separate window
        bonded behind the player, so painting it a second time here would cover
        the bright window with a darker copy. Windows has the same companion,
        but only after the launcher (or the Visualization button) starts it; a
        player with no companion still needs this in-window layer, which is what
        the standalone shortcut-only launch used to rely on.

        When a companion *is* bonded on the player's exact rectangle, the scene
        behind the glass is already the full-brightness window, so this returns
        False and the glass draws over that window. The old code drew the copy
        over the companion, and because the player's layer keeps the terminal
        text guard the composite was more than twice as dark as the companion
        (55/255 against 131/255), which is the "MP Visualisation window is
        nearly black" report.
        """
        if sys.platform.startswith("linux"):
            return False
        if not getattr(self, "allow_player_visualizer", False):
            return False
        if self._companion_visualizer_is_behind():
            return False
        layer = getattr(self, "_player_vis_layer", None)
        if layer is None:
            try:
                from liquid_player_visualizer import PlayerVisualizerLayer
                layer = PlayerVisualizerLayer()
            except Exception as exc:
                if not getattr(self, "_player_vis_import_error", ""):
                    self._player_vis_import_error = str(exc)
                    print(f"MP Visualizer background unavailable: {exc}", file=sys.stderr)
                return False
            self._player_vis_layer = layer
        # The glass window draws terminal text over this background, so keep
        # the text guard on to hold the scene back behind that text.
        return bool(layer.draw(self, int(fw), int(fh)))

    def _companion_visualizer_is_behind(self) -> bool:
        """True when a bonded MP Visualizer window already fills this player.

        Windows only, and cheap enough to poll from the draw path: the check is
        a window enumeration plus one rectangle comparison, and the answer is
        cached for a fraction of a second so 60 fps is not 60 enumerations.
        A companion that appears or disappears is picked up within a few
        frames.
        """
        if not is_windows():
            return False
        now = time.monotonic()
        cached_at = getattr(self, "_companion_check_at", 0.0)
        if now - cached_at < 0.25:
            return bool(getattr(self, "_companion_behind", False))
        self._companion_check_at = now
        behind = False
        try:
            hwnd = int(self.win32_window() or 0)
        except Exception:
            hwnd = 0
        if hwnd:
            try:
                from liquid_visualizer_session import bonded_companion_behind
            except ImportError:
                from scripts.liquid_visualizer_session import bonded_companion_behind
            try:
                behind = bool(bonded_companion_behind(hwnd))
            except Exception:
                behind = False
        self._companion_behind = behind
        return behind

    def glass_draw_opacity(self, theme_name, opacity=1.0):
        """Colors, slider position, fragment alpha, and the premultiplied flag.

        Other platforms publish the slider as window opacity and leave the
        fragment at the theme's own alpha. Windows writes the slider into the
        fragment, because that is the alpha DWM composites.
        """
        from liquid_glass_slider import (
            adopt_theme_window_opacity,
            bezel_premultiplied,
            fragment_glass_opacity,
        )
        adopt_theme_window_opacity(self, theme_name)
        colors, effective_opacity, factor = get_dynamic_theme_state(theme_name, opacity)
        slider = max(0.0, min(1.0, float(getattr(self, "clear_opacity", 0.70) or 0.0)))
        if is_windows():
            theme_c = fragment_glass_opacity(slider, factor)
            return colors, slider, theme_c, bezel_premultiplied(True, theme_c)
        self.apply_clear_opacity(factor)
        return colors, slider, float(effective_opacity), False

    def sync_player_visualizer_opacity(self, active: bool) -> None:
        """Make the glass window nearly solid while the visualizer is showing.

        Windows does not take this path. Its pane alpha is the slider, written
        into the framebuffer. Pinning a layered-window alpha here used to
        replace that framebuffer and leave the window fully clear, so dragging
        the bar changed nothing above it.
        """
        if is_windows():
            return
        win = self.x11_window() if hasattr(self, "x11_window") else 0
        glfw = getattr(self, "_glfw", None)
        can_glfw = bool(
            self._window and glfw is not None and hasattr(glfw, "glfwSetWindowOpacity")
        )
        if not active:
            if getattr(self, "_vis_gl_opacity", None) is None:
                return
            self._vis_gl_opacity = None
            try:
                if win:
                    self._set_opacity(win, float(self.clear_opacity))
                elif can_glfw:
                    glfw.glfwSetWindowOpacity(
                        self._window, c_float(float(self.clear_opacity)))
            except Exception:
                pass
            return
        # The host must stay readable over the visualizer. 0.94 is the same
        # near-solid glass the other platforms use; MP_MACOS_GLASS_OPACITY
        # lets a Mac user trade a little text contrast for more of the scene.
        if is_macos():
            try:
                target = float(os.environ.get("MP_MACOS_GLASS_OPACITY", "0.94"))
            except (TypeError, ValueError):
                target = 0.94
            target = max(0.60, min(1.0, target))
        elif is_windows():
            # The Windows layered window is the only lever over the
            # visualizer, and the scene is drawn at full brightness behind the
            # text, so the pane has to stay near solid.
            try:
                target = float(os.environ.get("MP_WINDOWS_GLASS_OPACITY", "0.94"))
            except (TypeError, ValueError):
                target = 0.94
            target = max(0.75, min(1.0, target))
        else:
            target = max(float(getattr(self, "clear_opacity", 0.70)), 0.94)
        if getattr(self, "_vis_gl_opacity", None) == target:
            return
        try:
            if win:
                self._set_opacity(win, target)
            elif can_glfw:
                glfw.glfwSetWindowOpacity(self._window, c_float(target))
            else:
                return
        except Exception:
            return
        self._vis_gl_opacity = target

    def draw(self, theme_name, opacity=1.0, capture=False):
        if not self.poll():
            return None
        fw, fh = self.framebuffer_size()
        if fw < 2 or fh < 2:
            return None
        if self.window_size() != self._shape_size:
            self._apply_shape()

        GL = getattr(self, "_GL", None)
        if GL is None:
            from OpenGL import GL
            self._GL = GL

        GL.glViewport(0, 0, fw, fh)
        GL.glClearColor(0.0, 0.0, 0.0, 0.0)
        GL.glClear(GL.GL_COLOR_BUFFER_BIT)
        GL.glUseProgram(self._prog)

        colors, slider, theme_c, premul = self.glass_draw_opacity(theme_name, opacity)

        a = _rgb01(colors[0])
        b = _rgb01(colors[1])
        c = _rgb01(colors[2])
        aspect = float(fw) / max(1.0, float(fh))

        u = self._u_locs
        GL.glUniform4f(u["u_res"], float(fw), float(fh), slider, aspect)
        GL.glUniform4f(u["u_themeA"], a[0], a[1], a[2], float(self.cursor[0]) / max(1.0, float(fw)))
        GL.glUniform4f(u["u_themeB"], b[0], b[1], b[2], float(self.cursor[1]) / max(1.0, float(fh)))
        GL.glUniform4f(u["u_themeC"], c[0], c[1], c[2], float(theme_c))
        GL.glUniform4f(u["u_bezel"], float(self.bezel_px), float(self.radius_px), 1.0 if premul else 0.0, 1.0)

        p0 = self.panels[0]
        p1 = self.panels[1]
        GL.glUniform4f(u["u_panel0"], float(p0[0]), float(p0[1]), float(p0[2]), float(p0[3]))
        GL.glUniform4f(u["u_panel1"], float(p1[0]), float(p1[1]), float(p1[2]), float(p1[3]))

        skin_key = THEME_ALIASES.get(str(theme_name or "").strip().lower(), str(theme_name or "").strip().lower())
        tex_id = self._load_skin_texture(skin_key)
        if tex_id:
            GL.glActiveTexture(GL.GL_TEXTURE0)
            GL.glBindTexture(GL.GL_TEXTURE_2D, tex_id)
            if u.get("u_skinTex", -1) != -1:
                GL.glUniform1i(u["u_skinTex"], 0)
            if u.get("u_hasSkin", -1) != -1:
                GL.glUniform1f(u["u_hasSkin"], 1.0)
        else:
            if u.get("u_hasSkin", -1) != -1:
                GL.glUniform1f(u["u_hasSkin"], 0.0)

        GL.glBindVertexArray(self._vao)
        GL.glDrawArrays(GL.GL_TRIANGLES, 0, 6)

        pixels = None
        if capture:
            raw = GL.glReadPixels(0, 0, fw, fh, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE)
            pixels = self._format_capture(fw, fh, raw)

        self._glfw.glfwSwapBuffers(self._window)
        return pixels

    def _format_capture(self, w, h, raw):
        import numpy as np
        arr = np.frombuffer(raw, dtype=np.uint8).reshape((h, w, 4))
        arr_flipped = np.flipud(arr)
        bgra = np.empty_like(arr_flipped)
        bgra[:, :, 0] = arr_flipped[:, :, 2]
        bgra[:, :, 1] = arr_flipped[:, :, 1]
        bgra[:, :, 2] = arr_flipped[:, :, 0]
        bgra[:, :, 3] = arr_flipped[:, :, 3]
        return w, h, bytes(bgra.flatten())

    def _bind_x11(self):
        x = self._x11
        x.XOpenDisplay.restype = c_void_p
        x.XOpenDisplay.argtypes = [c_char_p]
        x.XReparentWindow.argtypes = [c_void_p, c_uint64, c_uint64, c_int, c_int]
        x.XMoveResizeWindow.argtypes = [c_void_p, c_uint64, c_int, c_int, c_uint32, c_uint32]
        x.XMapWindow.argtypes = [c_void_p, c_uint64]
        x.XFlush.argtypes = [c_void_p]
        x.XSync.argtypes = [c_void_p, c_int]
        x.XQueryTree.argtypes = [
            c_void_p, c_uint64, POINTER(c_uint64), POINTER(c_uint64),
            POINTER(POINTER(c_uint64)), POINTER(c_uint32),
        ]
        x.XQueryTree.restype = c_int
        x.XFree.argtypes = [c_void_p]
        x.XCloseDisplay.argtypes = [c_void_p]
        x.XCreatePixmap.argtypes = [c_void_p, c_uint64, c_uint32, c_uint32, c_uint32]
        x.XCreatePixmap.restype = c_uint64
        x.XFreePixmap.argtypes = [c_void_p, c_uint64]
        x.XCreateGC.argtypes = [c_void_p, c_uint64, c_uint64, c_void_p]
        x.XCreateGC.restype = c_void_p
        x.XFreeGC.argtypes = [c_void_p, c_void_p]
        x.XSetForeground.argtypes = [c_void_p, c_void_p, c_uint64]
        x.XFillRectangle.argtypes = [c_void_p, c_uint64, c_void_p, c_int, c_int, c_uint32, c_uint32]
        x.XFillArc.argtypes = [
            c_void_p, c_uint64, c_void_p, c_int, c_int, c_uint32, c_uint32, c_int, c_int,
        ]
        x.XSetInputFocus.argtypes = [c_void_p, c_uint64, c_int, c_uint64]
        x.XSetErrorHandler.argtypes = [c_void_p]
        x.XSetErrorHandler.restype = c_void_p
        x.XSync.restype = c_int
        x.XInternAtom.argtypes = [c_void_p, c_char_p, c_int]
        x.XInternAtom.restype = c_uint64
        x.XChangeProperty.argtypes = [
            c_void_p, c_uint64, c_uint64, c_uint64, c_int, c_int, c_void_p, c_int,
        ]
        x.XChangeProperty.restype = c_int
        x.XRaiseWindow.argtypes = [c_void_p, c_uint64]
        x.XSetTransientForHint.argtypes = [c_void_p, c_uint64, c_uint64]
        x.XSetTransientForHint.restype = c_int
        x.XGetGeometry.argtypes = [
            c_void_p, c_uint64, POINTER(c_uint64), POINTER(c_int), POINTER(c_int),
            POINTER(c_uint32), POINTER(c_uint32), POINTER(c_uint32), POINTER(c_uint32),
        ]
        x.XGetGeometry.restype = c_int
        x.XTranslateCoordinates.argtypes = [
            c_void_p, c_uint64, c_uint64, c_int, c_int,
            POINTER(c_int), POINTER(c_int), POINTER(c_uint64),
        ]
        x.XTranslateCoordinates.restype = c_int
        x.XDefaultRootWindow.argtypes = [c_void_p]
        x.XDefaultRootWindow.restype = c_uint64
        x.XGetInputFocus.argtypes = [c_void_p, POINTER(c_uint64), POINTER(c_int)]
        x.XQueryPointer.argtypes = [
            c_void_p, c_uint64,
            POINTER(c_uint64), POINTER(c_uint64),
            POINTER(c_int), POINTER(c_int),
            POINTER(c_int), POINTER(c_int),
            POINTER(c_uint32),
        ]
        x.XQueryPointer.restype = c_int

    def root_pointer(self):
        """Absolute screen coordinates of the mouse pointer."""
        if is_windows():
            try:
                class POINT(ctypes.Structure):
                    _fields_ = [("x", c_int), ("y", c_int)]
                pt = POINT()
                if ctypes.windll.user32.GetCursorPos(byref(pt)):
                    return int(pt.x), int(pt.y)
            except Exception:
                pass
            return self.window_pos()
        display = self.x11_display()
        if not display or not getattr(self, "_x11", None):
            return 0, 0
        root = self._x11.XDefaultRootWindow(display)
        root_ret = c_uint64()
        child_ret = c_uint64()
        root_x = c_int()
        root_y = c_int()
        win_x = c_int()
        win_y = c_int()
        mask = c_uint32()
        ok = self._x11.XQueryPointer(
            display,
            root,
            byref(root_ret),
            byref(child_ret),
            byref(root_x),
            byref(root_y),
            byref(win_x),
            byref(win_y),
            byref(mask),
        )
        if not ok:
            return 0, 0
        return int(root_x.value), int(root_y.value)

    def _install_x_error_handler(self):
        @ctypes.CFUNCTYPE(c_int, c_void_p, c_void_p)
        def handler(_display, _event):
            return 0

        self._x_error_handler = handler
        self._x11.XSetErrorHandler(ctypes.cast(handler, c_void_p))

    def _bind_xext(self):
        try:
            ext = ctypes.CDLL("libXext.so.6")
        except OSError:
            self._xext = None
            return
        ext.XShapeCombineMask.argtypes = [c_void_p, c_uint64, c_int, c_int, c_int, c_uint64, c_int]
        ext.XShapeQueryExtents.argtypes = [
            c_void_p, c_uint64,
            POINTER(c_int), POINTER(c_int), POINTER(c_int), POINTER(c_uint32), POINTER(c_uint32),
            POINTER(c_int), POINTER(c_int), POINTER(c_int), POINTER(c_uint32), POINTER(c_uint32),
        ]
        ext.XShapeQueryExtents.restype = c_int
        self._xext = ext

    def _apply_shape(self):
        self._shape_size = self.window_size()
        self.shaped = False
        self._apply_desktop_glass()
        if is_windows():
            hwnd = self.win32_window()
            if hwnd:
                try:
                    gdi32 = ctypes.windll.gdi32
                    user32 = ctypes.windll.user32
                    width, height = self._shape_size
                    diameter = max(16, min(int(self.radius_px * 2), width // 2, height // 2))
                    rgn = gdi32.CreateRoundRectRgn(0, 0, width + 1, height + 1, diameter, diameter)
                    if rgn:
                        user32.SetWindowRgn(hwnd, rgn, True)
                        self.shaped = True
                except Exception:
                    pass
            return
        if is_macos():
            # macOS doesn't support X11 shape extensions; the rounded corners
            # are achieved via the transparent framebuffer and the shader.
            self.shaped = True
            return
        if not getattr(self, "_xext", None):
            return
        display = self.x11_display()
        window = self.x11_window()
        width, height = self._shape_size
        if not display or not window or width < 8 or height < 8:
            return
        radius = max(8, min(int(self.radius_px), width // 2 - 1, height // 2 - 1))
        x11 = self._x11
        mask = x11.XCreatePixmap(display, window, width, height, 1)
        if not mask:
            return
        gc = x11.XCreateGC(display, mask, 0, None)
        if not gc:
            x11.XFreePixmap(display, mask)
            return
        diameter = radius * 2
        x11.SetForeground = getattr(x11, "XSetForeground", None)
        x11.XSetForeground(display, gc, 0)
        x11.XFillRectangle(display, mask, gc, 0, 0, width, height)
        x11.XSetForeground(display, gc, 1)
        x11.XFillRectangle(display, mask, gc, radius, 0, width - diameter, height)
        x11.XFillRectangle(display, mask, gc, 0, radius, width, height - diameter)
        x11.XFillArc(display, mask, gc, 0, 0, diameter, diameter, 90 * 64, 90 * 64)
        x11.XFillArc(display, mask, gc, width - diameter, 0, diameter, diameter, 0, 90 * 64)
        x11.XFillArc(display, mask, gc, 0, height - diameter, diameter, diameter, 180 * 64, 90 * 64)
        x11.XFillArc(display, mask, gc, width - diameter, height - diameter, diameter, diameter, 270 * 64, 90 * 64)
        self._xext.XShapeCombineMask(display, window, 0, 0, 0, mask, 0)
        x11.XFreeGC(display, gc)
        x11.XFreePixmap(display, mask)
        x11.XFlush(display)
        self.shaped = self._window_is_shaped()

    def _window_is_shaped(self):
        if not getattr(self, "_xext", None):
            return False
        bounding = c_int()
        clip = c_int()
        bx, by = c_int(), c_int()
        cx, cy = c_int(), c_int()
        bw, bh = c_uint32(), c_uint32()
        cw, ch = c_uint32(), c_uint32()
        ok = self._xext.XShapeQueryExtents(
            self.x11_display(), self.x11_window(),
            byref(bounding), byref(bx), byref(by), byref(bw), byref(bh),
            byref(clip), byref(cx), byref(cy), byref(cw), byref(ch),
        )
        return bool(ok and bounding.value)

    def _x_atom(self, name):
        atoms = getattr(self, "_x_atoms", None)
        if atoms is None:
            atoms = {}
            self._x_atoms = atoms
        if name not in atoms:
            atoms[name] = int(self._x11.XInternAtom(self.x11_display(), name.encode("ascii"), 0))
        return atoms[name]

    def _change_cardinal(self, window, prop, values):
        data = (ctypes.c_ulong * len(values))(*[int(value) & 0xFFFFFFFF for value in values])
        self._prop_keep = data
        self._x11.XChangeProperty(
            self.x11_display(),
            int(window),
            int(prop),
            self._x_atom("CARDINAL"),
            32,
            0,
            ctypes.cast(data, c_void_p),
            len(values),
        )

    def _apply_window_icon(self):
        icon_candidates = [
            ROOT / "assets" / "mp_liquid_glass_icon.png",
            Path.home() / ".local" / "share" / "icons" / "mp_liquid_glass_icon.png",
        ]
        icon_path = next((p for p in icon_candidates if p.is_file()), None)
        if not icon_path:
            return
        try:
            from PIL import Image
            base_img = Image.open(icon_path).convert("RGBA")
        except Exception:
            return

        # 1. Set via GLFW (works on X11 and Windows)
        if hasattr(self._glfw, "glfwSetWindowIcon") and self._window:
            try:
                class _GLFWimage(ctypes.Structure):
                    _fields_ = [
                        ("width", c_int),
                        ("height", c_int),
                        ("pixels", POINTER(ctypes.c_ubyte)),
                    ]
                sizes = (256, 128, 64, 48, 32, 16)
                c_imgs = (_GLFWimage * len(sizes))()
                keep_bufs = []
                for idx, sz in enumerate(sizes):
                    im = base_img.resize((sz, sz), Image.Resampling.LANCZOS)
                    raw = im.tobytes()
                    buf = (ctypes.c_ubyte * len(raw)).from_buffer_copy(raw)
                    keep_bufs.append(buf)
                    c_imgs[idx].width = sz
                    c_imgs[idx].height = sz
                    c_imgs[idx].pixels = ctypes.cast(buf, POINTER(ctypes.c_ubyte))
                self._icon_keep = (c_imgs, keep_bufs)
                self._glfw.glfwSetWindowIcon(self._window, len(sizes), ctypes.cast(c_imgs, c_void_p))
            except Exception:
                pass

        # 2. Set X11 _NET_WM_ICON, WM_CLASS, and _KDE_NET_WM_DESKTOP_FILE for KDE Task Panel
        if not is_windows() and self.x11_display() and self.x11_window() and getattr(self, "_x11", None):
            try:
                display = self.x11_display()
                win = int(self.x11_window())

                wm_class = b"mp_liquid\x00MP_Liquid\x00"
                wm_buf = ctypes.create_string_buffer(wm_class, len(wm_class))
                self._x11.XChangeProperty(
                    display, win, self._x_atom("WM_CLASS"), self._x_atom("STRING"),
                    8, 0, ctypes.cast(wm_buf, c_void_p), len(wm_class),
                )

                desk_str = b"MP_Liquid"
                desk_buf = ctypes.create_string_buffer(desk_str, len(desk_str))
                self._x11.XChangeProperty(
                    display, win, self._x_atom("_KDE_NET_WM_DESKTOP_FILE"), self._x_atom("UTF8_STRING"),
                    8, 0, ctypes.cast(desk_buf, c_void_p), len(desk_str),
                )

                icon_vals = []
                for sz in (128, 64, 48, 32, 16):
                    im = base_img.resize((sz, sz), Image.Resampling.LANCZOS)
                    icon_vals.append(sz)
                    icon_vals.append(sz)
                    raw = im.tobytes()
                    for i in range(0, len(raw), 4):
                        r, g, b, a = raw[i], raw[i + 1], raw[i + 2], raw[i + 3]
                        icon_vals.append(((a << 24) | (r << 16) | (g << 8) | b) & 0xFFFFFFFF)
                self._change_cardinal(win, self._x_atom("_NET_WM_ICON"), icon_vals)
                self._x11.XFlush(display)
            except Exception:
                pass

    def _set_opacity(self, window, opacity):
        """Publish window opacity on every platform.

        The X11 property write is a no-op on Windows and macOS: there is no
        display connection to change a property on, so the call silently did
        nothing and the window kept its startup opacity. GLFW implements
        glfwSetWindowOpacity with SetLayeredWindowAttributes on Windows and
        the native layer on macOS, so those platforms go through it.
        """
        try:
            value = max(0.0, min(1.0, float(opacity)))
        except (TypeError, ValueError):
            return False
        if is_windows():
            # DWM composites the transparent framebuffer. A layered-window
            # alpha replaces that per-pixel alpha, so the pane stays fully
            # clear and the slider cannot change it. The fragment alpha is
            # the slider; see glass_draw_opacity().
            return False
        if is_macos():
            glfw = getattr(self, "_glfw", None)
            if self._window and glfw is not None and hasattr(glfw, "glfwSetWindowOpacity"):
                try:
                    glfw.glfwSetWindowOpacity(self._window, c_float(value))
                    return True
                except Exception:
                    pass
            return False
        win = int(window or 0) or (self.x11_window() if hasattr(self, "x11_window") else 0)
        if not win:
            return False
        self._change_cardinal(win, self._x_atom("_NET_WM_WINDOW_OPACITY"),
                              [int(value * 0xFFFFFFFF)])
        return True

    def apply_clear_opacity(self, factor=1.0):
        """Publish ``clear_opacity * factor`` to the window, once per change.

        Every host had its own copy of this and all four carried the same
        defect: the write was guarded by ``factor != 1.0``, so a theme without
        the rainbow oscillation (every static theme) never republished the
        property. Moving the transparency slider then changed only the thumb
        drawing while the window kept its startup opacity.

        The guard is gone; the comparison is now against the value actually
        published, so any change to ``clear_opacity`` reaches the window on the
        next frame and an unchanged value costs nothing.

        Windows has no X11 window. The slider is the fragment alpha, so the
        GLFW layered-window fallback must not run there.
        """
        try:
            from liquid_glass_slider import published_window_opacity
            base = float(self.clear_opacity)
            factor = float(factor)
            opacity = published_window_opacity(base, factor)
        except (TypeError, ValueError, ImportError):
            return False
        target_op = int(opacity * 1000)
        if getattr(self, "_last_dyn_opacity", None) == target_op:
            return False
        self._last_dyn_opacity = target_op
        win = self.x11_window() if hasattr(self, "x11_window") else 0
        if win:
            self._set_opacity(win, opacity)
            return True
        if is_windows():
            return False
        if (
            self._window
            and hasattr(getattr(self, "_glfw", None), "glfwSetWindowOpacity")
        ):
            self._glfw.glfwSetWindowOpacity(
                self._window, c_float(max(0.0, min(1.0, opacity)))
            )
            return True
        return False

    def _apply_desktop_glass(self):
        if is_windows():
            hwnd = self.win32_window()
            if not hwnd:
                return
            try:
                dwmapi = ctypes.windll.dwmapi
                class MARGINS(ctypes.Structure):
                    _fields_ = [
                        ("cxLeftWidth", c_int),
                        ("cxRightWidth", c_int),
                        ("cyTopHeight", c_int),
                        ("cyBottomHeight", c_int),
                    ]
                margins = MARGINS(-1, -1, -1, -1)
                dwmapi.DwmExtendFrameIntoClientArea(hwnd, byref(margins))
                corner_pref = c_int(2)
                dwmapi.DwmSetWindowAttribute(hwnd, 33, byref(corner_pref), ctypes.sizeof(corner_pref))
            except Exception:
                pass
            return
        if is_macos():
            # macOS transparency is handled via the GLFW_TRANSPARENT framebuffer hint
            # and optional glfwSetWindowOpacity
            if hasattr(self._glfw, "glfwSetWindowOpacity") and self._window:
                self._glfw.glfwSetWindowOpacity(self._window, c_float(max(0.0, min(1.0, float(self.clear_opacity)))))
            return
        window = self.x11_window()
        if not self.x11_display() or not window or not getattr(self, "_x11", None):
            return
        width, height = self.window_size()
        self._set_opacity(window, self.clear_opacity)
        self._change_cardinal(
            window,
            self._x_atom("_KDE_NET_WM_BLUR_BEHIND_REGION"),
            [0, 0, max(int(width), 1), max(int(height), 1)],
        )
        self._x11.XFlush(self.x11_display())

    def reparent_window(self, child, x, y, width, height):
        if is_windows():
            self.place_terminal(child, x, y, width, height)
            return
        display = self.x11_display()
        self._x11.XReparentWindow(display, int(child), self.x11_window(), int(x), int(y))
        self._x11.XMoveResizeWindow(display, int(child), int(x), int(y), int(width), int(height))
        self._x11.XMapWindow(display, int(child))
        self._set_opacity(int(child), 1.0)
        self._x11.XSetInputFocus(display, int(child), 2, 0)
        self._x11.XFlush(display)

    def focus_window(self, window):
        if not window:
            return False
        if is_windows():
            # SetForegroundWindow alone is refused when this process did not
            # start from the foreground. The MP Gui console is a separate,
            # glass-owned window, so without this the glass keeps keyboard
            # focus and the arrow keys never reach the menu. Attaching to the
            # current foreground thread is the documented way past that lock.
            try:
                user32 = ctypes.windll.user32
                kernel32 = ctypes.windll.kernel32
                user32.GetForegroundWindow.restype = ctypes.c_void_p
                user32.GetWindowThreadProcessId.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
                user32.GetWindowThreadProcessId.restype = ctypes.c_uint32
                user32.BringWindowToTop.argtypes = [ctypes.c_void_p]
                user32.BringWindowToTop.restype = ctypes.c_bool
                user32.SetForegroundWindow.argtypes = [ctypes.c_void_p]
                user32.SetForegroundWindow.restype = ctypes.c_bool
                user32.SetFocus.argtypes = [ctypes.c_void_p]
                user32.SetFocus.restype = ctypes.c_void_p
                user32.AttachThreadInput.argtypes = [ctypes.c_uint32, ctypes.c_uint32, ctypes.c_bool]
                user32.AttachThreadInput.restype = ctypes.c_bool
                kernel32.GetCurrentThreadId.restype = ctypes.c_uint32
                hwnd = int(window)
                foreground = int(user32.GetForegroundWindow() or 0)
                foreground_thread = int(
                    user32.GetWindowThreadProcessId(foreground, None)
                ) if foreground else 0
                current_thread = int(kernel32.GetCurrentThreadId())
                attached = False
                if foreground_thread and foreground_thread != current_thread:
                    attached = bool(
                        user32.AttachThreadInput(current_thread, foreground_thread, True)
                    )
                try:
                    user32.BringWindowToTop(hwnd)
                    user32.SetForegroundWindow(hwnd)
                    user32.SetFocus(hwnd)
                finally:
                    if attached:
                        user32.AttachThreadInput(current_thread, foreground_thread, False)
                return True
            except Exception:
                return False
        if getattr(self, "_x11", None):
            self._x11.XSetInputFocus(self.x11_display(), int(window), 2, 0)
            self._x11.XFlush(self.x11_display())
        return True

    def take_mouse_focus(self, child=0, warp=True) -> bool:
        """Raise this window and move the pointer into the terminal."""
        try:
            from window_mouse_focus import claim_mouse_focus
        except ImportError:
            from scripts.window_mouse_focus import claim_mouse_focus
        if is_windows():
            return claim_mouse_focus(int(child or self.win32_window() or 0), warp=warp)
        return claim_mouse_focus(
            int(self.x11_window() or 0),
            child_id=int(child or 0),
            warp=warp,
            x11=getattr(self, "_x11", None),
            display=self.x11_display(),
        )

    def arm_escape_close(self):
        """Close this window when Escape is pressed on the glass frame."""
        self.close_on_escape = True
        if not self._window or not getattr(self, "_glfw", None):
            return
        self._on_key = CFUNCTYPE(None, c_void_p, c_int, c_int, c_int, c_int)(self._on_escape_key)
        glfw = self._glfw
        glfw.glfwSetKeyCallback.argtypes = [c_void_p, c_void_p]
        glfw.glfwSetKeyCallback.restype = c_void_p
        glfw.glfwSetKeyCallback(self._window, ctypes.cast(self._on_key, c_void_p))

    def _on_escape_key(self, _window, key, _scancode, action, _mods):
        if getattr(self, "close_on_escape", False) and key == GLFW_KEY_ESCAPE and action == GLFW_PRESS:
            self.request_close()

    def focused_window(self):
        if is_windows():
            try:
                return int(ctypes.windll.user32.GetForegroundWindow() or 0)
            except Exception:
                return 0
        if not getattr(self, "_x11", None):
            return 0
        window = c_uint64()
        revert = c_int()
        self._x11.XGetInputFocus(self.x11_display(), byref(window), byref(revert))
        return int(window.value)

    def window_rect(self, window):
        if not window:
            return 0, 0, 0, 0
        if is_windows():
            try:
                class RECT(ctypes.Structure):
                    _fields_ = [("left", c_int), ("top", c_int), ("right", c_int), ("bottom", c_int)]
                rc = RECT()
                if ctypes.windll.user32.GetWindowRect(int(window), byref(rc)):
                    return int(rc.left), int(rc.top), int(rc.right - rc.left), int(rc.bottom - rc.top)
            except Exception:
                pass
            return 0, 0, 0, 0
        display = self.x11_display()
        if not display or not getattr(self, "_x11", None):
            return 0, 0, 0, 0
        root = c_uint64()
        x, y = c_int(), c_int()
        width, height = c_uint32(), c_uint32()
        border, depth = c_uint32(), c_uint32()
        ok = self._x11.XGetGeometry(
            display, int(window), byref(root), byref(x), byref(y),
            byref(width), byref(height), byref(border), byref(depth),
        )
        if not ok:
            return 0, 0, 0, 0
        origin_x, origin_y = c_int(), c_int()
        child = c_uint64()
        self._x11.XTranslateCoordinates(
            display, int(window), self._x11.XDefaultRootWindow(display),
            0, 0, byref(origin_x), byref(origin_y), byref(child),
        )
        return int(origin_x.value), int(origin_y.value), int(width.value), int(height.value)

    def place_terminal(self, child, x, y, width, height):
        if not child:
            return
        if is_windows():
            try:
                # HWND_TOP and SWP_SHOWWINDOW. The console is an owned overlay, so it
                # has to stay above the glass after every move.
                # SWP_SHOWWINDOW | SWP_NOACTIVATE. Activating the console cancels a glass drag.
                ctypes.windll.user32.SetWindowPos(int(child), 0, int(x), int(y), int(width), int(height), 0x0050)
            except Exception:
                pass
            return
        display = self.x11_display()
        if not display or not getattr(self, "_x11", None):
            return
        child = int(child)
        self._x11.XSetTransientForHint(display, child, self.x11_window())
        self._set_opacity(child, 1.0)
        # Size the terminal to the well. This used to be discarded, so VTE kept
        # its own (taller) row grid and covered the transparency slider at the
        # bottom of the window.
        self._resize_x11_window(child, int(x), int(y), int(width), int(height))
        focused = self.focused_window()
        glass = self.x11_window()
        if focused in (glass, child, self.window_parent(glass), self.window_parent(child)):
            self._x11.XRaiseWindow(display, child)
        self._x11.XFlush(display)

    def _resize_x11_window(self, child, x, y, width, height) -> bool:
        """Move and resize an X11 child window to the given rectangle.

        ``XMoveResizeWindow`` is used directly because the child is a plain X11
        window owned by another toolkit; a toolkit-level resize would be
        overridden by that toolkit's own layout the way VTE's row grid was.
        """
        child = int(child or 0)
        if child <= 0 or width < 2 or height < 2:
            return False
        display = self.x11_display()
        x11 = getattr(self, "_x11", None)
        if not display or not x11:
            return False
        try:
            x11.XMoveResizeWindow(
                display, c_uint64(child), c_int(int(x)), c_int(int(y)),
                c_uint32(int(width)), c_uint32(int(height)),
            )
            x11.XFlush(display)
            return True
        except Exception:
            return False

    def window_parent(self, child):
        if not child:
            return 0
        if is_windows():
            try:
                return int(ctypes.windll.user32.GetParent(int(child)) or 0)
            except Exception:
                return 0
        display = self.x11_display()
        if not display or not getattr(self, "_x11", None):
            return 0
        root = c_uint64()
        parent = c_uint64()
        children = POINTER(c_uint64)()
        count = c_uint32()
        ok = self._x11.XQueryTree(
            display, int(child), byref(root), byref(parent), byref(children), byref(count),
        )
        if children:
            self._x11.XFree(children)
        if not ok:
            return 0
        return int(parent.value)

    def _bind_glfw(self):
        g = self._glfw
        g.glfwInit.restype = c_int
        # glfwInitHint/GLFW_PLATFORM exist only in GLFW 3.4+. Raspberry Pi OS
        # Bookworm ships libglfw3 3.3, where touching this symbol raises
        # AttributeError before any window exists. Bind it only when present.
        if hasattr(g, "glfwInitHint"):
            g.glfwInitHint.argtypes = [c_int, c_int]
        g.glfwWindowHint.argtypes = [c_int, c_int]
        if hasattr(g, "glfwWindowHintString"):
            g.glfwWindowHintString.argtypes = [c_int, c_char_p]
        if hasattr(g, "glfwSetWindowIcon"):
            g.glfwSetWindowIcon.argtypes = [c_void_p, c_int, c_void_p]
        g.glfwDefaultWindowHints.argtypes = []
        g.glfwCreateWindow.restype = c_void_p
        g.glfwCreateWindow.argtypes = [c_int, c_int, c_char_p, c_void_p, c_void_p]
        g.glfwDestroyWindow.argtypes = [c_void_p]
        g.glfwMakeContextCurrent.argtypes = [c_void_p]
        g.glfwSwapInterval.argtypes = [c_int]
        g.glfwSwapBuffers.argtypes = [c_void_p]
        g.glfwPollEvents.argtypes = []
        g.glfwWindowShouldClose.argtypes = [c_void_p]
        g.glfwWindowShouldClose.restype = c_int
        g.glfwSetWindowShouldClose.argtypes = [c_void_p, c_int]
        g.glfwGetWindowSize.argtypes = [c_void_p, POINTER(c_int), POINTER(c_int)]
        g.glfwGetFramebufferSize.argtypes = [c_void_p, POINTER(c_int), POINTER(c_int)]
        g.glfwGetWindowPos.argtypes = [c_void_p, POINTER(c_int), POINTER(c_int)]
        g.glfwSetWindowPos.argtypes = [c_void_p, c_int, c_int]
        g.glfwSetWindowSize.argtypes = [c_void_p, c_int, c_int]
        if not is_windows() and not is_macos():
            g.glfwGetX11Window.argtypes = [c_void_p]
            g.glfwGetX11Window.restype = c_uint64
            g.glfwGetX11Display.argtypes = [c_void_p]
            g.glfwGetX11Display.restype = c_void_p
        elif is_windows():
            if hasattr(g, "glfwGetWin32Window"):
                g.glfwGetWin32Window.argtypes = [c_void_p]
                g.glfwGetWin32Window.restype = c_void_p
        g.glfwSetMouseButtonCallback.argtypes = [c_void_p, c_void_p]
        g.glfwSetMouseButtonCallback.restype = c_void_p
        g.glfwSetCursorPosCallback.argtypes = [c_void_p, c_void_p]
        g.glfwSetCursorPosCallback.restype = c_void_p
        if hasattr(g, "glfwSetCursorEnterCallback"):
            g.glfwSetCursorEnterCallback.argtypes = [c_void_p, c_void_p]
            g.glfwSetCursorEnterCallback.restype = c_void_p
        g.glfwSetFramebufferSizeCallback.argtypes = [c_void_p, c_void_p]
        g.glfwSetFramebufferSizeCallback.restype = c_void_p
        g.glfwSetWindowPosCallback.argtypes = [c_void_p, c_void_p]
        g.glfwSetWindowPosCallback.restype = c_void_p
        if hasattr(g, "glfwSetWindowSizeCallback"):
            g.glfwSetWindowSizeCallback.argtypes = [c_void_p, c_void_p]
            g.glfwSetWindowSizeCallback.restype = c_void_p
        if hasattr(g, "glfwSetWindowOpacity"):
            g.glfwSetWindowOpacity.argtypes = [c_void_p, c_float]

    def _create_window(self):
        g = self._glfw
        title = self.title.encode("utf-8")
        window = None

        # Walk down the context ladder until one is accepted. A Raspberry Pi 4
        # or 5 caps out at OpenGL 3.1 core through Mesa V3D, so a fixed 3.3
        # request produced no window at all. On a PC the first attempt wins
        # and the rest of the list is never touched. The last attempt also
        # drops the transparent framebuffer, which a few drivers refuse.
        attempts = list(mp_raspberry_pi.gl_create_attempts())
        for index, (major, minor, profile) in enumerate(attempts):
            plain = index == len(attempts) - 1
            g.glfwDefaultWindowHints()
            g.glfwWindowHint(GLFW_CLIENT_API, GLFW_OPENGL_API)
            if major:
                g.glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, major)
                g.glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, minor)
            if profile == "core":
                g.glfwWindowHint(GLFW_OPENGL_PROFILE, GLFW_OPENGL_CORE_PROFILE)
            if is_macos():
                g.glfwWindowHint(GLFW_OPENGL_FORWARD_COMPAT, 1)
            g.glfwWindowHint(GLFW_RESIZABLE, 1)
            g.glfwWindowHint(GLFW_DECORATED, 0)
            g.glfwWindowHint(GLFW_FOCUS_ON_SHOW, 1)
            g.glfwWindowHint(GLFW_VISIBLE, 1)
            g.glfwWindowHint(GLFW_FOCUSED, 1)
            if not plain:
                g.glfwWindowHint(GLFW_TRANSPARENT, 1)
            if hasattr(g, "glfwWindowHintString"):
                g.glfwWindowHintString(0x00024001, b"MP_Liquid")
                g.glfwWindowHintString(0x00024002, b"mp_liquid")

            window = g.glfwCreateWindow(self.width, self.height, title, None, None)
            if window:
                self.requested_gl = (major, minor, profile)
                if plain:
                    self.transparency_unavailable = True
                break

        if not window:
            raise RuntimeError(
                "GLFW could not open a window with OpenGL support. Install the "
                "GPU driver (on Raspberry Pi OS: sudo apt install libglfw3 "
                "mesa-utils libgl1-mesa-dri) and check that X11 or XWayland is running."
            )

        origin_x, origin_y = window_launch_origin(72, 64)
        g.glfwSetWindowPos(window, origin_x, origin_y)
        self._cur_pos = (origin_x, origin_y)
        self._cur_size = (int(self.width), int(self.height))
        self._resize = False
        return window

    def _bind_input(self):
        self._on_mouse = CFUNCTYPE(None, c_void_p, c_int, c_int, c_int)(self._mouse_button)
        self._on_cursor = CFUNCTYPE(None, c_void_p, c_double, c_double)(self._cursor)
        self._on_enter = CFUNCTYPE(None, c_void_p, c_int)(self._cursor_enter)
        self._on_fb = CFUNCTYPE(None, c_void_p, c_int, c_int)(self._framebuffer)
        self._on_pos = CFUNCTYPE(None, c_void_p, c_int, c_int)(self._pos_callback)
        self._on_size = CFUNCTYPE(None, c_void_p, c_int, c_int)(self._size_callback)
        self._glfw.glfwSetMouseButtonCallback(self._window, ctypes.cast(self._on_mouse, c_void_p))
        self._glfw.glfwSetCursorPosCallback(self._window, ctypes.cast(self._on_cursor, c_void_p))
        if hasattr(self._glfw, "glfwSetCursorEnterCallback"):
            self._glfw.glfwSetCursorEnterCallback(
                self._window, ctypes.cast(self._on_enter, c_void_p))
        self._glfw.glfwSetFramebufferSizeCallback(self._window, ctypes.cast(self._on_fb, c_void_p))
        self._glfw.glfwSetWindowPosCallback(self._window, ctypes.cast(self._on_pos, c_void_p))
        if hasattr(self._glfw, "glfwSetWindowSizeCallback"):
            self._glfw.glfwSetWindowSizeCallback(self._window, ctypes.cast(self._on_size, c_void_p))

    def _size_callback(self, _window, w, h):
        self._cur_size = (int(w), int(h))

    def _pos_callback(self, _window, x, y):
        self._cur_pos = (int(x), int(y))

    def _mouse_button(self, _window, button, action, _mods):
        if button == 0:
            self.mouse_down = action == GLFW_PRESS
            if action == GLFW_PRESS:
                self.presses.append(self.cursor)

    def _cursor(self, _window, x, y):
        self.cursor = (float(x), float(y))

    def _cursor_enter(self, _window, entered):
        self.cursor_inside = bool(entered)

    def _framebuffer(self, _window, _w, _h):
        self._cur_fb_size = (max(1, int(_w)), max(1, int(_h)))
        self._resize = True

    def _init_gl(self):
        from OpenGL import GL

        vendor_b = GL.glGetString(GL.GL_VENDOR)
        renderer_b = GL.glGetString(GL.GL_RENDERER)
        version_b = GL.glGetString(GL.GL_VERSION)
        self.vendor_name = vendor_b.decode("utf-8", errors="replace") if vendor_b else "Unknown"
        self.renderer_name = renderer_b.decode("utf-8", errors="replace") if renderer_b else "OpenGL Generic"
        self.gl_version = version_b.decode("utf-8", errors="replace") if version_b else "Unknown"

        # Decide which GLSL version the pipeline may use. `GL_VERSION` is the
        # authority when it reports more than the context that was asked for:
        # a driver may grant a 3.0 compatibility context while advertising
        # 3.1 support, and using the lower number needlessly compiles a more
        # conservative shader. Take the higher of the two.
        major, minor = self.requested_gl[0], self.requested_gl[1]
        gl_major = gl_minor = 0
        match = re.search(r"(\d+)\.(\d+)", self.gl_version)
        if match:
            gl_major, gl_minor = int(match.group(1)), int(match.group(2))
        if (gl_major, gl_minor) > (major, minor):
            major, minor = gl_major, gl_minor
        if not major:
            major, minor = 3, 1 if mp_raspberry_pi.is_low_power_gpu() else 3
        self.glsl_version = mp_raspberry_pi.preferred_glsl_version(major, minor)

    def _compile_shader(self, stage, source):
        """Compile one shader stage for the version this context supports.

        The source is compiled at the target version directly rather than
        trying 3.30 first and falling back. Mesa 22.3 (the Raspberry Pi OS
        Bookworm driver) accepts a `#version 330` shader under
        `MESA_GLSL_VERSION_OVERRIDE` with `GL_COMPILE_STATUS` set, but then
        drops `main` and the *link* fails with "vertex shader lacks `main'".
        Pre-adapting removes that failure mode entirely. `adapt_glsl` is a
        no-op above 3.30, so a desktop still compiles its source unchanged.
        """
        from OpenGL import GL

        prepared = source
        if self.glsl_version not in ("330", "410"):
            prepared = mp_raspberry_pi.adapt_glsl(source, self.glsl_version)

        shader = GL.glCreateShader(stage)
        GL.glShaderSource(shader, prepared)
        GL.glCompileShader(shader)
        if GL.glGetShaderiv(shader, GL.GL_COMPILE_STATUS):
            return shader

        err = GL.glGetShaderInfoLog(shader).decode("utf-8", errors="replace")
        GL.glDeleteShader(shader)
        label = "Vertex" if stage == GL.GL_VERTEX_SHADER else "Fragment"
        raise RuntimeError(f"{label} shader compilation failed: {err}")

    def _create_pipeline(self):
        from OpenGL import GL
        import numpy as np

        vert_path = SHADER_DIR / "liquid_glass_gl.vert"
        frag_path = SHADER_DIR / "liquid_glass_gl.frag"

        vert_src = vert_path.read_text(encoding="utf-8") if vert_path.is_file() else FALLBACK_VERT_SRC
        frag_src = frag_path.read_text(encoding="utf-8") if frag_path.is_file() else FALLBACK_FRAG_SRC

        vs = self._compile_shader(GL.GL_VERTEX_SHADER, vert_src)
        fs = self._compile_shader(GL.GL_FRAGMENT_SHADER, frag_src)

        prog = GL.glCreateProgram()
        GL.glAttachShader(prog, vs)
        GL.glAttachShader(prog, fs)
        # GLSL below 3.30 has no `layout(location = ...)` qualifier, so the
        # attribute indices the renderer uses in glVertexAttribPointer have to
        # be bound by hand before linking. Doing it unconditionally is
        # harmless: the names match the declarations at every version.
        try:
            for _name, _index in mp_raspberry_pi.glsl_attribute_locations(vert_src):
                GL.glBindAttribLocation(prog, _index, _name)
        except Exception:
            pass
        # A single fragment output binds to 0 implicitly, but a 3.1 core
        # profile is stricter across drivers than a 3.3 one, so say it.
        try:
            GL.glBindFragDataLocation(prog, 0, "outColor")
        except Exception:
            pass
        GL.glLinkProgram(prog)
        if not GL.glGetProgramiv(prog, GL.GL_LINK_STATUS):
            err = GL.glGetProgramInfoLog(prog).decode("utf-8", errors="replace")
            raise RuntimeError(f"Shader program link failed: {err}")

        GL.glDeleteShader(vs)
        GL.glDeleteShader(fs)
        self._prog = prog

        # Cache uniform locations
        for u_name in [
            "u_res", "u_themeA", "u_themeB", "u_themeC",
            "u_bezel", "u_panel0", "u_panel1",
            "u_hasSkin", "u_skinTex"
        ]:
            loc = GL.glGetUniformLocation(prog, u_name)
            self._u_locs[u_name] = loc

        # Full-screen quad geometry
        quad = np.array([
            -1.0,  1.0, 0.0, 0.0,
            -1.0, -1.0, 0.0, 1.0,
             1.0, -1.0, 1.0, 1.0,
            -1.0,  1.0, 0.0, 0.0,
             1.0, -1.0, 1.0, 1.0,
             1.0,  1.0, 1.0, 0.0,
        ], dtype=np.float32)

        self._vao = GL.glGenVertexArrays(1)
        self._vbo = GL.glGenBuffers(1)

        GL.glBindVertexArray(self._vao)
        GL.glBindBuffer(GL.GL_ARRAY_BUFFER, self._vbo)
        GL.glBufferData(GL.GL_ARRAY_BUFFER, quad.nbytes, quad, GL.GL_STATIC_DRAW)

        GL.glEnableVertexAttribArray(0)
        GL.glVertexAttribPointer(0, 2, GL.GL_FLOAT, GL.GL_FALSE, 4 * 4, ctypes.c_void_p(0))
        GL.glEnableVertexAttribArray(1)
        GL.glVertexAttribPointer(1, 2, GL.GL_FLOAT, GL.GL_FALSE, 4 * 4, ctypes.c_void_p(2 * 4))
        GL.glBindVertexArray(0)

    def _load_skin_texture(self, skin_name):
            from OpenGL import GL
            if not skin_name or skin_name not in SKIN_FILES:
                return 0
            if skin_name in self._skin_textures:
                return self._skin_textures[skin_name]
            skin_file = SKIN_FILES.get(skin_name)
            if not skin_file or not skin_file.is_file():
                return 0
            try:
                from PIL import Image
                img = Image.open(skin_file).convert("RGBA")
                w, h = img.size
                data = img.tobytes("raw", "RGBA", 0, 1)

                tex_id = GL.glGenTextures(1)
                GL.glBindTexture(GL.GL_TEXTURE_2D, tex_id)
                GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_LINEAR)
                GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, GL.GL_LINEAR)
                GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_S, GL.GL_CLAMP_TO_EDGE)
                GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_T, GL.GL_CLAMP_TO_EDGE)
                GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_RGBA, w, h, 0, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE, data)
                GL.glBindTexture(GL.GL_TEXTURE_2D, 0)

                self._skin_textures[skin_name] = tex_id
                return tex_id
            except Exception:
                return 0    

    def _destroy_window(self):
        try:
            from OpenGL import GL
            for tex in self._skin_textures.values():
                if tex:
                    GL.glDeleteTextures([tex])
            self._skin_textures.clear()
        except Exception:
            pass
        if self._window and getattr(self, "_glfw", None):
            self._glfw.glfwDestroyWindow(self._window)
            self._window = None
            self._glfw.glfwTerminate()


def save_png(path, width, height, bgra, swap_rb=False):
    from PIL import Image
    raw = bytearray(bgra)
    if swap_rb:
        for i in range(0, len(raw), 4):
            raw[i], raw[i + 2] = raw[i + 2], raw[i]
    image = Image.frombytes("RGBA", (width, height), bytes(raw))
    image.save(path)
    return image


def glass_metrics(width, height, bgra):
    """Return simple colour stats used to confirm the shader actually drew."""
    def px(x, y):
        i = (y * width + x) * 4
        b, g, r, a = bgra[i:i + 4]
        return r, g, b, a

    rim = px(width // 2, min(6, height - 1))
    clear = px(width // 2, min(145, height - 1))
    panel = px(width // 2, height // 2)
    corner = px(min(2, width - 1), min(2, height - 1))
    return {"rim": rim, "clear": clear, "panel": panel, "corner": corner}


def run_self_test(png_path=None):
    renderer = LiquidGlassRendererOpenGL(720, 440, "MP Liquid Glass self-test (OpenGL)")
    try:
        renderer.open()
        renderer.set_panels(((60.0, 58.0, 600.0, 52.0), (60.0, 180.0, 600.0, 200.0)))
        pixels = None
        for i in range(6):
            pixels = renderer.draw("dreamworlds_ultra", capture=(i == 5))
        if not pixels:
            raise RuntimeError("OpenGL swapchain did not produce a readable frame")
        width, height, bgra = pixels
        if png_path:
            save_png(png_path, width, height, bgra, swap_rb=False)
        stats = glass_metrics(width, height, bgra)
        rim = stats["rim"]
        clear = stats["clear"]
        panel = stats["panel"]
        corner = stats["corner"]
        if max(rim[0], rim[1], rim[2]) < 180:
            raise RuntimeError(f"sloped rim is not catching light: {rim}")
        if min(clear[0], clear[1], clear[2]) < 140:
            raise RuntimeError(f"the water is not clear glass: {clear}")
        if clear[2] < clear[1] + 8:
            raise RuntimeError(f"the still water is missing the dreamworlds theme colour: {clear}")
        clear_luma = clear[0] + clear[1] + clear[2]
        panel_luma = panel[0] + panel[1] + panel[2]
        if panel_luma >= clear_luma:
            raise RuntimeError(f"glass panel is not darker than the water ({panel} vs {clear})")
        if panel_luma < 120:
            raise RuntimeError(f"glass panel is a solid well, not shaded glass: {panel}")
        if max(corner[0], corner[1], corner[2]) > 24:
            raise RuntimeError(f"corner outside the rounded glass is not clear: {corner}")
        if not renderer.shaped:
            raise RuntimeError("the window was not clipped to the rounded glass shape")
        print(
            f"LIQUID_GLASS_OK {renderer.summary} "
            f"frame={width}x{height} rim={rim} water={clear} panel={panel} corner={corner}",
            flush=True,
        )
        return renderer.summary
    finally:
        renderer.close()


if __name__ == "__main__":
    try:
        run_self_test()
    except Exception as exc:
        print(f"Liquid Glass (OpenGL): {exc}", file=sys.stderr)
        raise SystemExit(1)
