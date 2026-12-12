"""Put the desktop shortcut icon on the Windows taskbar button.

The shortcuts start through wscript.exe, and the windows themselves belong
to pythonw.exe or Windows Terminal. Windows then draws those programs'
icons on the taskbar. Each MP app has its own AppUserModelID, the same id
is stored on its shortcut, and the window is given the Sensorium Interface icon
(assets\\MP_Mix_Manager_Icon_Sensorium.ico, or the historical
assets\\mp_liquid_glass_icon.ico name when that copy is the one on disk).
"""

from __future__ import annotations

import ctypes
import sys
import uuid
from ctypes import wintypes
from pathlib import Path

APP_IDS = {
    "player": "MPlanetarian.MPMixManager.LiquidPlayer",
    "gui": "MPlanetarian.MPMixManager.Gui",
    "visualizer": "MPlanetarian.MPMixManager.Visualizer",
    "mixer": "MPlanetarian.MPMixManager.Mixer",
    "manager": "MPlanetarian.MPMixManager.Manager",
}

DISPLAY_NAMES = {
    APP_IDS["player"]: "MP Liquid Player",
    APP_IDS["gui"]: "MP Gui",
    APP_IDS["visualizer"]: "MP Liquid Visualizer",
    APP_IDS["mixer"]: "MP Liquid Mixer",
    APP_IDS["manager"]: "MP Mix Manager",
}

SHORTCUT_APP_IDS = {name: app_id for app_id, name in DISPLAY_NAMES.items()}

# System.AppUserModel.* live in this property set. The pid is the
# property index inside that set, not an icon index.
_APPUSERMODEL_FMTID = "9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"
_PID_RELAUNCH_ICON = 3
_PID_RELAUNCH_NAME = 4
_PID_APPID = 5

_HELD_ICONS: list[int] = []


def app_id_for_shortcut(name: str) -> str:
    return SHORTCUT_APP_IDS.get(name or "", "")


def current_app_id() -> str:
    """Which MP window this process is.

    A child inherits the parent's environment, so the script name and
    ``--manager`` decide. MP Gui and MP Liquid Player are the same host
    program; ``--manager`` is the flag the Gui launcher passes.
    """
    script = Path(sys.argv[0]).name.lower()
    args = [item.lower() for item in sys.argv[1:]]
    if "visualizer" in script:
        return APP_IDS["visualizer"]
    if "mixer" in script:
        return APP_IDS["mixer"]
    if "liquid_glass" in script or script.startswith("mp_audio_player_liquid"):
        if "--manager" in args:
            return APP_IDS["gui"]
        return APP_IDS["player"]
    return APP_IDS["player"]


def icon_file() -> str:
    assets = Path(__file__).resolve().parent.parent / "assets"
    for name in ("MP_Mix_Manager_Icon_Sensorium.ico", "mp_liquid_glass_icon.ico"):
        candidate = assets / name
        if candidate.is_file():
            return str(candidate)
    return ""


def claim_current_app(app_id: str = "") -> str:
    """Separate this process from pythonw.exe before any window exists."""
    if sys.platform != "win32":
        return ""
    chosen = str(app_id or current_app_id())
    try:
        shell32 = ctypes.WinDLL("shell32", use_last_error=True)
        shell32.SetCurrentProcessExplicitAppUserModelID.argtypes = [ctypes.c_wchar_p]
        shell32.SetCurrentProcessExplicitAppUserModelID.restype = ctypes.HRESULT
        if shell32.SetCurrentProcessExplicitAppUserModelID(chosen) < 0:
            return ""
    except Exception:
        return ""
    return chosen


def apply_process_windows(app_id: str = "") -> int:
    """Paint the shortcut icon onto this process's top-level windows."""
    if sys.platform != "win32":
        return 0
    chosen = str(app_id or current_app_id())
    painted = 0
    for hwnd in _windows_for_pid(os_getpid()):
        if _window_title(hwnd) and apply_hwnd(hwnd, chosen):
            painted += 1
    return painted


def apply_manager_taskbar_icon() -> bool:
    """The manager window belongs to Windows Terminal, not to this process."""
    if sys.platform != "win32":
        return False
    painted = False
    for hwnd, title in _visible_windows():
        if "MP Mix Archive Manager" not in title:
            continue
        if apply_hwnd(hwnd, APP_IDS["manager"]):
            painted = True
    console = _console_window()
    if console and apply_hwnd(console, APP_IDS["manager"]):
        painted = True
    return painted


def apply_hwnd(hwnd: int, app_id: str) -> bool:
    """Set one window's icon and the taskbar identity Windows reads."""
    if sys.platform != "win32" or not hwnd or not app_id:
        return False
    try:
        painted = _set_window_icon(int(hwnd))
        _set_window_properties(int(hwnd), app_id)
    except Exception:
        return False
    return painted


def stamp_shortcut(path, app_id: str) -> bool:
    """Store the AppUserModelID on a .lnk so a pin uses the shortcut icon.

    A current .lnk starts with the shell-link header. Older ones are OLE
    compound files. The shell opens either, and a file it cannot open is
    left unchanged.
    """
    if sys.platform != "win32" or not path or not app_id:
        return False
    link = str(path)
    if not Path(link).is_file():
        return False
    try:
        return _stamp_link(link, str(app_id))
    except Exception:
        return False


def read_shortcut_app_id(path) -> str:
    if sys.platform != "win32" or not path:
        return ""
    try:
        return _read_link_app_id(str(path))
    except Exception:
        return ""


def os_getpid() -> int:
    import os
    return int(os.getpid())


class _GUID(ctypes.Structure):
    _fields_ = [
        ("Data1", ctypes.c_ulong),
        ("Data2", ctypes.c_ushort),
        ("Data3", ctypes.c_ushort),
        ("Data4", ctypes.c_ubyte * 8),
    ]


def _guid(text: str) -> _GUID:
    return _GUID.from_buffer_copy(uuid.UUID(text).bytes_le)


class _PROPERTYKEY(ctypes.Structure):
    _fields_ = [("fmtid", _GUID), ("pid", ctypes.c_ulong)]


class _PROPVARIANT(ctypes.Structure):
    _fields_ = [
        ("vt", ctypes.c_ushort),
        ("r1", ctypes.c_ushort),
        ("r2", ctypes.c_ushort),
        ("r3", ctypes.c_ushort),
        ("data", ctypes.c_void_p),
        ("pad", ctypes.c_ulonglong),
    ]


assert ctypes.sizeof(_PROPVARIANT) == 24


def _slots(pointer):
    table = ctypes.cast(pointer, ctypes.POINTER(ctypes.c_void_p))[0]
    return ctypes.cast(table, ctypes.POINTER(ctypes.c_void_p))


def _user32():
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    user32.LoadImageW.argtypes = [
        wintypes.HINSTANCE, wintypes.LPCWSTR, wintypes.UINT,
        ctypes.c_int, ctypes.c_int, wintypes.UINT,
    ]
    user32.LoadImageW.restype = wintypes.HANDLE
    user32.SendMessageW.argtypes = [
        wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM,
    ]
    user32.SendMessageW.restype = ctypes.c_ssize_t
    user32.GetWindowTextLengthW.argtypes = [wintypes.HWND]
    user32.GetWindowTextLengthW.restype = ctypes.c_int
    user32.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    user32.GetWindowTextW.restype = ctypes.c_int
    user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user32.GetWindowThreadProcessId.restype = wintypes.DWORD
    user32.IsWindowVisible.argtypes = [wintypes.HWND]
    user32.IsWindowVisible.restype = wintypes.BOOL
    user32.GetParent.argtypes = [wintypes.HWND]
    user32.GetParent.restype = wintypes.HWND
    return user32


def _window_title(hwnd: int) -> str:
    user32 = _user32()
    length = int(user32.GetWindowTextLengthW(hwnd) or 0)
    if length <= 0:
        return ""
    buffer = ctypes.create_unicode_buffer(length + 1)
    user32.GetWindowTextW(hwnd, buffer, length + 1)
    return buffer.value


def _enum_windows():
    user32 = _user32()
    found: list[int] = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def visit(hwnd, _lparam):
        found.append(int(hwnd))
        return True

    user32.EnumWindows.argtypes = [ctypes.c_void_p, wintypes.LPARAM]
    user32.EnumWindows.restype = wintypes.BOOL
    _enum_windows._visit = visit
    user32.EnumWindows(visit, 0)
    return found


def _windows_for_pid(pid: int) -> list[int]:
    user32 = _user32()
    owned = []
    for hwnd in _enum_windows():
        if user32.GetParent(hwnd):
            continue
        got = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(got))
        if int(got.value) == int(pid):
            owned.append(hwnd)
    return owned


def _visible_windows() -> list[tuple[int, str]]:
    user32 = _user32()
    rows = []
    for hwnd in _enum_windows():
        if not user32.IsWindowVisible(hwnd):
            continue
        title = _window_title(hwnd)
        if title:
            rows.append((hwnd, title))
    return rows


def _console_window() -> int:
    try:
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.GetConsoleWindow.restype = wintypes.HWND
        return int(kernel32.GetConsoleWindow() or 0)
    except Exception:
        return 0


def _set_window_icon(hwnd: int) -> bool:
    path = icon_file()
    if not path:
        return False
    user32 = _user32()
    # 0 is the system small icon, 1 is the big one the taskbar scales.
    # The handles stay in this process. Destroying them clears the button.
    WM_SETICON = 0x0080
    LR_LOADFROMFILE = 0x00000010
    IMAGE_ICON = 1
    painted = False
    for which, size in ((1, 32), (0, 16)):
        handle = user32.LoadImageW(None, path, IMAGE_ICON, size, size, LR_LOADFROMFILE)
        if not handle:
            continue
        _HELD_ICONS.append(int(handle))
        user32.SendMessageW(hwnd, WM_SETICON, which, int(handle))
        painted = True
    return painted


def _set_window_properties(hwnd: int, app_id: str) -> None:
    shell32 = ctypes.WinDLL("shell32", use_last_error=True)
    iid = _guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")
    store = ctypes.c_void_p()
    shell32.SHGetPropertyStoreForWindow.argtypes = [
        wintypes.HWND, ctypes.POINTER(_GUID), ctypes.POINTER(ctypes.c_void_p),
    ]
    shell32.SHGetPropertyStoreForWindow.restype = ctypes.HRESULT
    if shell32.SHGetPropertyStoreForWindow(hwnd, ctypes.byref(iid), ctypes.byref(store)) < 0 or not store:
        return
    held = []
    try:
        held.append(_store_string(store, _PID_APPID, app_id))
        icon = icon_file()
        if icon:
            held.append(_store_string(store, _PID_RELAUNCH_ICON, icon + ",0"))
        name = DISPLAY_NAMES.get(app_id, "")
        if name:
            held.append(_store_string(store, _PID_RELAUNCH_NAME, name))
        commit = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p)(_slots(store)[7])
        commit(store)
    finally:
        del held
        release = ctypes.WINFUNCTYPE(ctypes.c_ulong, ctypes.c_void_p)(_slots(store)[2])
        release(store)


def _store_string(store, pid: int, text: str):
    """Write one string property. The returned buffer must stay alive until Commit."""
    key = _PROPERTYKEY(_guid(_APPUSERMODEL_FMTID), pid)
    buffer = ctypes.create_unicode_buffer(text)
    variant = _PROPVARIANT()
    variant.vt = 31  # VT_LPWSTR
    variant.data = ctypes.cast(buffer, ctypes.c_void_p)
    set_value = ctypes.WINFUNCTYPE(
        ctypes.HRESULT, ctypes.c_void_p, ctypes.POINTER(_PROPERTYKEY), ctypes.POINTER(_PROPVARIANT),
    )(_slots(store)[6])
    set_value(store, ctypes.byref(key), ctypes.byref(variant))
    return buffer


def _coinit() -> None:
    ole32 = ctypes.WinDLL("ole32", use_last_error=True)
    ole32.CoInitializeEx.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    ole32.CoInitializeEx.restype = ctypes.HRESULT
    ole32.CoInitializeEx(None, 2)


def _open_link(path: str, mode: int):
    """Return (object, persist, store) for an existing .lnk."""
    _coinit()
    ole32 = ctypes.WinDLL("ole32", use_last_error=True)
    ole32.CoCreateInstance.argtypes = [
        ctypes.POINTER(_GUID), ctypes.c_void_p, ctypes.c_ulong,
        ctypes.POINTER(_GUID), ctypes.POINTER(ctypes.c_void_p),
    ]
    ole32.CoCreateInstance.restype = ctypes.HRESULT
    clsid = _guid("00021401-0000-0000-C000-000000000046")
    unknown = _guid("00000000-0000-0000-C000-000000000046")
    obj = ctypes.c_void_p()
    hr = ole32.CoCreateInstance(
        ctypes.byref(clsid), None, 1, ctypes.byref(unknown), ctypes.byref(obj),
    )
    if hr < 0 or not obj:
        raise OSError(f"ShellLink was not created ({hr})")
    query = ctypes.WINFUNCTYPE(
        ctypes.HRESULT, ctypes.c_void_p, ctypes.POINTER(_GUID), ctypes.POINTER(ctypes.c_void_p),
    )(_slots(obj)[0])
    persist = ctypes.c_void_p()
    if query(obj, ctypes.byref(_guid("0000010b-0000-0000-C000-000000000046")), ctypes.byref(persist)) < 0:
        raise OSError("IPersistFile was not found")
    load = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_ulong)(
        _slots(persist)[5]
    )
    if load(persist, path, mode) < 0:
        raise OSError("the shortcut could not be opened")
    store = ctypes.c_void_p()
    if query(obj, ctypes.byref(_guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")), ctypes.byref(store)) < 0:
        raise OSError("IPropertyStore was not found")
    return obj, persist, store


def _release(pointer) -> None:
    if not pointer:
        return
    release = ctypes.WINFUNCTYPE(ctypes.c_ulong, ctypes.c_void_p)(_slots(pointer)[2])
    release(pointer)


def _stamp_link(path: str, app_id: str) -> bool:
    obj, persist, store = _open_link(path, 2)  # STGM_READWRITE
    saved = False
    try:
        held = _store_string(store, _PID_APPID, app_id)
        commit = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p)(_slots(store)[7])
        if commit(store) < 0:
            return False
        del held
        save = ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_int)(
            _slots(persist)[6]
        )
        saved = save(persist, path, 1) >= 0
        return saved
    finally:
        _release(store)
        _release(persist)
        _release(obj)
        if saved:
            _notify_shortcut(path)


def _notify_shortcut(path: str) -> None:
    """Ask Explorer to reread one shortcut. A full icon-cache flush is not required."""
    try:
        shell32 = ctypes.WinDLL("shell32", use_last_error=True)
        shell32.SHChangeNotify.argtypes = [
            wintypes.LONG, wintypes.UINT, ctypes.c_wchar_p, ctypes.c_void_p,
        ]
        shell32.SHChangeNotify.restype = None
        # SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSHNOWAIT
        shell32.SHChangeNotify(0x00002000, 0x0005 | 0x2000, path, None)
    except Exception:
        return


def _read_link_app_id(path: str) -> str:
    obj, persist, store = _open_link(path, 0)  # STGM_READ
    try:
        key = _PROPERTYKEY(_guid(_APPUSERMODEL_FMTID), _PID_APPID)
        variant = _PROPVARIANT()
        get_value = ctypes.WINFUNCTYPE(
            ctypes.HRESULT, ctypes.c_void_p, ctypes.POINTER(_PROPERTYKEY), ctypes.POINTER(_PROPVARIANT),
        )(_slots(store)[5])
        if get_value(store, ctypes.byref(key), ctypes.byref(variant)) < 0:
            return ""
        if variant.vt != 31 or not variant.data:
            return ""
        return ctypes.wstring_at(variant.data)
    finally:
        _release(store)
        _release(persist)
        _release(obj)
