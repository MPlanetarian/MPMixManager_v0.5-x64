"""Player-published Full / Vertical / Mini / Micro size for the Glass window.

The glass host must not bind M itself. During search that letter is text, and
the player is the only place that knows the difference. The player writes the
size it actually applied. The host reads it and resizes.

On Windows the host's child pid is the venv ``python.exe`` it spawned. That
copy stays alive and starts the real interpreter, which is where the player
runs. The size file is read for both pids, so Vertical, Mini, and Micro move
the glass edge and not only the text inside it.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

UI_SIZES = ("NORMAL", "VERTICAL", "MINI", "MICRO")
# The order M steps through in the glass window. The tall stacked view sits
# between the full console and the two compact strips.
UI_SIZE_CYCLE = ("NORMAL", "VERTICAL", "MINI", "MICRO")
# The portrait deck: twice as tall as it is wide at the 9x18 cell, so the
# glass window fits a large clock and a tall analyser in one column.
VERTICAL_COLS, VERTICAL_ROWS = 56, 52
# The sizes a compact (non-full) window has a frame for.
COMPACT_UI_SIZES = ("VERTICAL", "MINI", "MICRO")


def size_grid(mode: str) -> tuple[int, int]:
    """Terminal columns and rows the glass host should give a mode."""
    mode = str(mode or "").strip().upper()
    if mode == "VERTICAL":
        return VERTICAL_COLS, VERTICAL_ROWS
    if mode == "MINI":
        return 74, 14
    if mode == "MICRO":
        return 74, 7
    return 120, 40


def _path(config_dir: Path, pid: int) -> Path:
    return Path(config_dir) / f"liquid_ui_size.{int(pid)}"


def publish_ui_size(config_dir: Path, pid: int, mode: str) -> None:
    mode = str(mode or "").strip().upper()
    if mode not in UI_SIZES or int(pid or 0) <= 0:
        return
    path = _path(config_dir, pid)
    try:
        if path.is_file() and path.read_text(encoding="utf-8").strip().upper() == mode:
            return
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.parent / f".liquid_ui_size.{int(pid)}.tmp"
        tmp.write_text(mode + "\n", encoding="utf-8")
        os.replace(tmp, path)
    except OSError:
        pass


def read_ui_size(config_dir: Path, pid: int) -> str:
    if int(pid or 0) <= 0:
        return ""
    try:
        mode = _path(config_dir, pid).read_text(encoding="utf-8").strip().upper()
    except OSError:
        return ""
    return mode if mode in UI_SIZES else ""


def clear_ui_size(config_dir: Path, pid: int) -> None:
    if int(pid or 0) <= 0:
        return
    try:
        _path(config_dir, pid).unlink()
    except OSError:
        pass


def _windows_parent_pid(pid: int, parent_pid: int) -> int:
    """The redirector pid a Windows player should publish beside its own.

    ``MP_LIQUID_GLASS_PLATFORM`` is set only on the console the glass host
    embeds. A standalone player, and M typed into search, do not publish at
    all. Passing ``pid`` skips the live parent lookup so a test can name both
    files without touching this process.
    """
    if os.environ.get("MP_LIQUID_GLASS_PLATFORM") != "win32":
        return 0
    parent = int(parent_pid or 0)
    own = int(pid or 0)
    if parent <= 0 and own <= 0:
        try:
            parent = int(os.getppid() or 0)
        except Exception:
            parent = 0
    if own <= 0:
        own = int(os.getpid() or 0)
    if parent <= 0 or parent == own:
        return 0
    return parent


def publish_player_ui_size(config_dir: Path, mode: str, pid: int = 0, parent_pid: int = 0) -> None:
    """Write the size the player applied, including the Windows redirector pid."""
    own = int(pid or 0) or int(os.getpid() or 0)
    publish_ui_size(config_dir, own, mode)
    parent = _windows_parent_pid(pid, parent_pid)
    if parent:
        publish_ui_size(config_dir, parent, mode)


def clear_player_ui_size(config_dir: Path, pid: int = 0, parent_pid: int = 0) -> None:
    """Remove the size files ``publish_player_ui_size`` wrote."""
    own = int(pid or 0) or int(os.getpid() or 0)
    clear_ui_size(config_dir, own)
    parent = _windows_parent_pid(pid, parent_pid)
    if parent:
        clear_ui_size(config_dir, parent)


def interpreter_child_pids(parent_pid: int) -> list[int]:
    """Python processes whose parent is ``parent_pid``.

    Empty on every platform but Windows, and empty until the redirector has
    started the interpreter. The snapshot is local; it is not a WMI query.
    """
    parent = int(parent_pid or 0)
    if sys.platform != "win32" or parent <= 0:
        return []
    try:
        import ctypes
        from ctypes import wintypes
    except Exception:
        return []

    class PROCESSENTRY32W(ctypes.Structure):
        _fields_ = [
            ("dwSize", wintypes.DWORD),
            ("cntUsage", wintypes.DWORD),
            ("th32ProcessID", wintypes.DWORD),
            ("th32DefaultHeapID", ctypes.c_size_t),
            ("th32ModuleID", wintypes.DWORD),
            ("cntThreads", wintypes.DWORD),
            ("th32ParentProcessID", wintypes.DWORD),
            ("pcPriClassBase", ctypes.c_long),
            ("dwFlags", wintypes.DWORD),
            ("szExeFile", wintypes.WCHAR * 260),
        ]

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateToolhelp32Snapshot.restype = ctypes.c_void_p
    kernel.CreateToolhelp32Snapshot.argtypes = [wintypes.DWORD, wintypes.DWORD]
    kernel.Process32FirstW.restype = wintypes.BOOL
    kernel.Process32FirstW.argtypes = [ctypes.c_void_p, ctypes.POINTER(PROCESSENTRY32W)]
    kernel.Process32NextW.restype = wintypes.BOOL
    kernel.Process32NextW.argtypes = [ctypes.c_void_p, ctypes.POINTER(PROCESSENTRY32W)]
    kernel.CloseHandle.argtypes = [ctypes.c_void_p]
    kernel.CloseHandle.restype = wintypes.BOOL

    snapshot = kernel.CreateToolhelp32Snapshot(0x00000002, 0)
    if not snapshot or snapshot in (0xFFFFFFFF, 0xFFFFFFFFFFFFFFFF):
        return []
    found: list[int] = []
    try:
        entry = PROCESSENTRY32W()
        entry.dwSize = ctypes.sizeof(PROCESSENTRY32W)
        if not kernel.Process32FirstW(snapshot, ctypes.byref(entry)):
            return []
        names = {"python.exe", "pythonw.exe"}
        while True:
            if int(entry.th32ParentProcessID) == parent:
                name = str(entry.szExeFile or "").replace("/", "\\").rsplit("\\", 1)[-1].lower()
                if name in names:
                    found.append(int(entry.th32ProcessID))
            if not kernel.Process32NextW(snapshot, ctypes.byref(entry)):
                break
    except Exception:
        return found
    finally:
        kernel.CloseHandle(snapshot)
    return found


def read_host_ui_size(config_dir: Path, pid: int, remembered: int = 0) -> tuple[str, int]:
    """Return ``(mode, interpreter_pid)`` for the process the host spawned.

    The redirector's own file wins, so a player that also publishes its
    parent pid needs no process snapshot. The snapshot runs only while the
    interpreter pid is still unknown. ``remembered`` is that pid from the
    previous call; pass 0 the first time.
    """
    host_pid = int(pid or 0)
    remembered_pid = int(remembered or 0)
    mode = read_ui_size(config_dir, host_pid)
    if mode or sys.platform != "win32" or host_pid <= 0:
        return mode, remembered_pid
    if remembered_pid <= 0:
        children = interpreter_child_pids(host_pid)
        for child in children:
            mode = read_ui_size(config_dir, child)
            if mode:
                return mode, child
        remembered_pid = children[0] if children else 0
    if remembered_pid <= 0:
        return "", 0
    return read_ui_size(config_dir, remembered_pid), remembered_pid
