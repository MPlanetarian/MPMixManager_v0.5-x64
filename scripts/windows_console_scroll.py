"""Remove the vertical scrollbar from a Windows console.

Conhost draws that bar when the screen buffer is taller than the window.
The Liquid Player embeds that console, so the bar sits on the right of the
player. Matching the buffer to the visible window removes it.
"""

from __future__ import annotations

import sys
import time

SB_BOTH = 3
WS_HSCROLL = 0x00100000
WS_VSCROLL = 0x00200000
# A fit rewrites the screen buffer. Doing it again before the console has
# settled clears the menu and stalls the next key. This is the gap.
CONSOLE_FIT_GAP = 0.75
SWP_NOMOVE = 0x0002
SWP_NOSIZE = 0x0001
SWP_NOZORDER = 0x0004
SWP_NOACTIVATE = 0x0010
SWP_FRAMECHANGED = 0x0020
STD_OUTPUT_HANDLE = -11
CREATE_NEW_CONSOLE = 0x00000010
SW_HIDE = 0


def popen_embedded_console(argv, **kwargs):
    """Start the terminal UI without a free-floating black window.

    ``CREATE_NEW_CONSOLE`` gives the child a console the glass can adopt.
    Leaving that console visible opens it as its own black terminal, then
    the host drags it onto the glass a moment later. ``SW_HIDE`` keeps it
    off the desktop until ``place_terminal`` shows it already in the frame.
    """
    import subprocess

    startup = kwargs.pop("startupinfo", None) or subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = SW_HIDE
    flags = int(kwargs.pop("creationflags", 0) or 0) | CREATE_NEW_CONSOLE
    return subprocess.Popen(argv, startupinfo=startup, creationflags=flags, **kwargs)


def hide_console_window(hwnd) -> None:
    """Keep a just-created console hidden until the glass has placed it."""
    if not hwnd or sys.platform != "win32":
        return
    try:
        import ctypes

        ctypes.windll.user32.ShowWindow(int(hwnd), SW_HIDE)
    except Exception:
        return


def console_hwnd_for_pid(pid: int, timeout: float = 5.0) -> int:
    """HWND of the console created for ``pid``, or 0.

    On Windows 10 the top-level console window belongs to ``conhost.exe``,
    so a search by the child's process id finds nothing. Attaching to that
    console and asking ``GetConsoleWindow`` returns the real HWND, including
    while the window is still hidden.
    """
    if sys.platform != "win32" or not pid:
        return 0
    try:
        import ctypes

        user32 = ctypes.windll.user32
        user32.GetConsoleWindow.restype = ctypes.c_void_p
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.AttachConsole.argtypes = [ctypes.c_uint32]
        kernel32.AttachConsole.restype = ctypes.c_int
        kernel32.FreeConsole.restype = ctypes.c_int
        own_console = int(user32.GetConsoleWindow() or 0)
        deadline = time.monotonic() + max(0.2, float(timeout))
        while time.monotonic() < deadline:
            if not own_console:
                if kernel32.AttachConsole(ctypes.c_uint32(int(pid))):
                    hwnd = int(user32.GetConsoleWindow() or 0)
                    kernel32.FreeConsole()
                    if hwnd:
                        return hwnd
                elif ctypes.get_last_error() == 5:
                    kernel32.FreeConsole()
            time.sleep(0.05)
    except Exception:
        return 0
    return 0


def window_cells(left: int, top: int, right: int, bottom: int) -> tuple[int, int]:
    """Inclusive console window rect, in cells."""
    return int(right) - int(left) + 1, int(bottom) - int(top) + 1


def buffer_matches_window(buf_w: int, buf_h: int, left: int, top: int, right: int, bottom: int) -> bool:
    """True when the buffer is exactly the visible window, anchored at 0,0.

    A taller buffer is the scrollbar. A window that does not start at the
    origin still scrolls, so that also needs a fit.
    """
    width, height = window_cells(left, top, right, bottom)
    if width < 1 or height < 1:
        return True
    return int(buf_w) == width and int(buf_h) == height and int(left) == 0 and int(top) == 0


def _fit_buffer(kernel32, handle, buf_w: int, buf_h: int, left: int, top: int, right: int, bottom: int) -> bool:
    width, height = window_cells(left, top, right, bottom)
    if width < 1 or height < 1:
        return False
    if buffer_matches_window(buf_w, buf_h, left, top, right, bottom):
        return False
    import ctypes
    from ctypes import wintypes

    class COORD(ctypes.Structure):
        _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]

    class SMALL_RECT(ctypes.Structure):
        _fields_ = [
            ("Left", ctypes.c_short),
            ("Top", ctypes.c_short),
            ("Right", ctypes.c_short),
            ("Bottom", ctypes.c_short),
        ]

    kernel32.SetConsoleWindowInfo.argtypes = [wintypes.HANDLE, wintypes.BOOL, ctypes.POINTER(SMALL_RECT)]
    kernel32.SetConsoleWindowInfo.restype = wintypes.BOOL
    kernel32.SetConsoleScreenBufferSize.argtypes = [wintypes.HANDLE, COORD]
    kernel32.SetConsoleScreenBufferSize.restype = wintypes.BOOL
    kernel32.SetConsoleCursorPosition.argtypes = [wintypes.HANDLE, COORD]
    kernel32.SetConsoleCursorPosition.restype = wintypes.BOOL

    # The buffer cannot be smaller than the window. Grow first when the
    # visible window is already larger than the buffer, then pin both.
    if int(buf_w) < width or int(buf_h) < height:
        kernel32.SetConsoleScreenBufferSize(handle, COORD(max(int(buf_w), width), max(int(buf_h), height)))
    kernel32.SetConsoleCursorPosition(handle, COORD(0, 0))
    rect = SMALL_RECT(0, 0, width - 1, height - 1)
    kernel32.SetConsoleWindowInfo(handle, True, ctypes.byref(rect))
    kernel32.SetConsoleScreenBufferSize(handle, COORD(width, height))
    return True


def fit_attached_console(columns: int, rows: int) -> bool:
    """Make the attached console buffer and viewport exactly columns x rows.

    A player started while the host is still resizing can see an old 80x24
    screen buffer, or a mixed grid such as the old width with the new height.
    Drawing a full-height frame into that short buffer scrolls the top of the
    player out of view and leaves blank rows underneath. Grow the buffer to at
    least the requested grid, pin the visible window to 0,0, then shrink the
    buffer to the frame so nothing can scroll.

    Returns True only when a change was made. A console that already matches
    is left alone, so the caller can use this as "did the grid move?".
    """
    if sys.platform != "win32":
        return False
    try:
        columns, rows = int(columns), int(rows)
    except (TypeError, ValueError):
        return False
    if columns < 20 or rows < 5:
        return False
    import ctypes
    from ctypes import wintypes

    class COORD(ctypes.Structure):
        _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]

    class SMALL_RECT(ctypes.Structure):
        _fields_ = [
            ("Left", ctypes.c_short), ("Top", ctypes.c_short),
            ("Right", ctypes.c_short), ("Bottom", ctypes.c_short),
        ]

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.SetConsoleScreenBufferSize.argtypes = [wintypes.HANDLE, COORD]
    kernel32.SetConsoleScreenBufferSize.restype = wintypes.BOOL
    kernel32.SetConsoleWindowInfo.argtypes = [
        wintypes.HANDLE, wintypes.BOOL, ctypes.POINTER(SMALL_RECT),
    ]
    kernel32.SetConsoleWindowInfo.restype = wintypes.BOOL
    kernel32.SetConsoleCursorPosition.argtypes = [wintypes.HANDLE, COORD]
    kernel32.SetConsoleCursorPosition.restype = wintypes.BOOL

    handle, close_handle = _console_output_handle(kernel32)
    if not _valid_handle(handle):
        return False
    try:
        info = _read_buffer(kernel32, handle)
        if info is None:
            return False
        window = info.srWindow
        win_w, win_h = window_cells(
            window.Left, window.Top, window.Right, window.Bottom
        )
        cur_w, cur_h = int(info.dwSize.X), int(info.dwSize.Y)
        if (cur_w == columns and cur_h == rows
                and int(window.Left) == 0 and int(window.Top) == 0
                and int(window.Right) == columns - 1
                and int(window.Bottom) == rows - 1):
            return False

        # The buffer cannot be smaller than the window. Grow it first, then
        # move the visible window, then shrink the buffer to the frame.
        grow_w = max(cur_w, win_w, columns)
        grow_h = max(cur_h, win_h, rows)
        if grow_w != cur_w or grow_h != cur_h:
            if not kernel32.SetConsoleScreenBufferSize(
                handle, COORD(grow_w, grow_h)
            ):
                return False
        rect = SMALL_RECT(0, 0, columns - 1, rows - 1)
        if not kernel32.SetConsoleWindowInfo(handle, True, ctypes.byref(rect)):
            return False
        if cur_w != columns or cur_h != rows:
            if not kernel32.SetConsoleScreenBufferSize(handle, COORD(columns, rows)):
                return False
        kernel32.SetConsoleCursorPosition(handle, COORD(0, 0))
        return True
    except Exception:
        return False
    finally:
        if close_handle:
            kernel32.CloseHandle(handle)


def console_fit_due(previous, visible, now: float, not_before: float) -> bool:
    """True when the console buffer should be fitted again.

    Fitting on every frame rewrote the buffer while the menu was painting, so
    the window went blank and the next key stalled. A stable size is left
    alone. A real change waits out ``CONSOLE_FIT_GAP`` so a fit that itself
    shifts the reported size cannot run again on the next frame.
    """
    if visible is None or visible == previous:
        return False
    if previous is not None and float(now) < float(not_before):
        return False
    return True


def _hide_scrollbar_style(user32, hwnd: int) -> None:
    import ctypes

    if not hwnd:
        return
    get_long = getattr(user32, "GetWindowLongPtrW", None) or user32.GetWindowLongW
    set_long = getattr(user32, "SetWindowLongPtrW", None) or user32.SetWindowLongW
    get_long.restype = ctypes.c_ssize_t
    get_long.argtypes = [ctypes.c_void_p, ctypes.c_int]
    set_long.restype = ctypes.c_ssize_t
    set_long.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_ssize_t]
    style = int(get_long(int(hwnd), -16) or 0)
    # ShowScrollBar forces a non-client repaint. On the layered color-key
    # console that repaint blanks the menu, so it runs only while the bar
    # style is still set.
    if style and not (style & (WS_HSCROLL | WS_VSCROLL)):
        return
    user32.ShowScrollBar.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int]
    user32.ShowScrollBar.restype = ctypes.c_int
    user32.ShowScrollBar(int(hwnd), SB_BOTH, 0)
    if not style:
        return
    cleared = style & ~WS_HSCROLL & ~WS_VSCROLL
    if cleared == style:
        return
    set_long(int(hwnd), -16, cleared)
    user32.SetWindowPos.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_int,
        ctypes.c_int, ctypes.c_int, ctypes.c_uint,
    ]
    user32.SetWindowPos.restype = ctypes.c_int
    user32.SetWindowPos(
        int(hwnd), 0, 0, 0, 0, 0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED,
    )


def _valid_handle(handle) -> bool:
    if not handle:
        return False
    try:
        value = int(handle)
    except (TypeError, ValueError):
        return False
    return value not in (0, -1, 0xFFFFFFFF, 0xFFFFFFFFFFFFFFFF)


def _console_output_handle(kernel32):
    """The console screen, even when stdout is a pipe."""
    import ctypes
    from ctypes import wintypes

    kernel32.CreateFileW.argtypes = [
        wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p,
        wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE,
    ]
    kernel32.CreateFileW.restype = wintypes.HANDLE
    handle = kernel32.CreateFileW(
        "CONOUT$",
        0x80000000 | 0x40000000,
        0x00000001 | 0x00000002,
        None,
        3,
        0,
        None,
    )
    if _valid_handle(handle):
        return handle, True
    kernel32.GetStdHandle.restype = wintypes.HANDLE
    kernel32.GetStdHandle.argtypes = [wintypes.DWORD]
    return kernel32.GetStdHandle(STD_OUTPUT_HANDLE), False


def _read_buffer(kernel32, handle):
    import ctypes
    from ctypes import wintypes

    class COORD(ctypes.Structure):
        _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]

    class SMALL_RECT(ctypes.Structure):
        _fields_ = [
            ("Left", ctypes.c_short),
            ("Top", ctypes.c_short),
            ("Right", ctypes.c_short),
            ("Bottom", ctypes.c_short),
        ]

    class INFO(ctypes.Structure):
        _fields_ = [
            ("dwSize", COORD),
            ("dwCursorPosition", COORD),
            ("wAttributes", wintypes.WORD),
            ("srWindow", SMALL_RECT),
            ("dwMaximumWindowSize", COORD),
        ]

    kernel32.GetConsoleScreenBufferInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(INFO)]
    kernel32.GetConsoleScreenBufferInfo.restype = wintypes.BOOL
    info = INFO()
    if not kernel32.GetConsoleScreenBufferInfo(handle, ctypes.byref(info)):
        return None
    return info


def hide_attached_console_scrollbar(extra_hwnd: int = 0) -> bool:
    """Fit the console this process is attached to and hide its scrollbar."""
    if sys.platform != "win32":
        return False
    import ctypes
    from ctypes import wintypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    kernel32.GetConsoleWindow.restype = wintypes.HWND
    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel32.CloseHandle.restype = wintypes.BOOL
    handle, close_handle = _console_output_handle(kernel32)
    if not _valid_handle(handle):
        return False
    try:
        info = _read_buffer(kernel32, handle)
        hwnd = int(kernel32.GetConsoleWindow() or 0)
        if info is not None:
            window = info.srWindow
            _fit_buffer(
                kernel32, handle,
                int(info.dwSize.X), int(info.dwSize.Y),
                int(window.Left), int(window.Top), int(window.Right), int(window.Bottom),
            )
        _hide_scrollbar_style(user32, hwnd)
        if extra_hwnd and int(extra_hwnd) != hwnd:
            _hide_scrollbar_style(user32, int(extra_hwnd))
        return info is not None or bool(hwnd)
    finally:
        if close_handle:
            kernel32.CloseHandle(handle)


def hide_process_console_scrollbar(pid: int, hwnd: int = 0) -> bool:
    """Fit a child console. The caller keeps its own console if it has one."""
    if sys.platform != "win32" or not pid:
        return False
    import ctypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.AttachConsole.argtypes = [ctypes.c_uint32]
    kernel32.AttachConsole.restype = ctypes.c_int
    kernel32.FreeConsole.restype = ctypes.c_int
    if not kernel32.AttachConsole(ctypes.c_uint32(int(pid))):
        if ctypes.get_last_error() != 5:
            if hwnd:
                _hide_scrollbar_style(ctypes.WinDLL("user32", use_last_error=True), int(hwnd))
            return False
        kernel32.FreeConsole()
        if not kernel32.AttachConsole(ctypes.c_uint32(int(pid))):
            if hwnd:
                _hide_scrollbar_style(ctypes.WinDLL("user32", use_last_error=True), int(hwnd))
            return False
    try:
        return hide_attached_console_scrollbar(int(hwnd or 0))
    finally:
        kernel32.FreeConsole()


def console_window_matches(hwnd: int, x: int, y: int, width: int, height: int,
                           tolerance: int = 8) -> bool:
    """True when a console window already sits at the requested rectangle."""
    if sys.platform != "win32" or not hwnd:
        return False
    import ctypes

    user32 = ctypes.WinDLL("user32", use_last_error=True)

    class RECT(ctypes.Structure):
        _fields_ = [("left", ctypes.c_long), ("top", ctypes.c_long),
                    ("right", ctypes.c_long), ("bottom", ctypes.c_long)]

    rect = RECT()
    if not user32.GetWindowRect(ctypes.c_void_p(int(hwnd)), ctypes.byref(rect)):
        return False
    return (abs(int(rect.left) - int(x)) <= tolerance
            and abs(int(rect.top) - int(y)) <= tolerance
            and abs((int(rect.right) - int(rect.left)) - int(width)) <= tolerance
            and abs((int(rect.bottom) - int(rect.top)) - int(height)) <= tolerance)


def fit_console_buffer_for_window(hwnd: int) -> bool:
    """Make a console's screen buffer match its window, given the window handle.

    The glass host moves and resizes the embedded console with ``SetWindowPos``.
    That changes how many rows the window can *show* but leaves the console's
    screen buffer at its previous height, so a windowed restore from full
    screen left a 68-row buffer behind a 45-row window: the menu drew its
    whole 68-row frame, 23 rows of it scrolled out of sight, and the console
    reported 68 rows to ``stty size`` so the menu believed the space existed.

    This attaches to the console that owns ``hwnd`` and fits the buffer to the
    visible window, so the child reads the true grid and paints inside it. The
    pid is read from the window, so a caller needs no bookkeeping.

    ``SetWindowPos`` on a console owned by another thread is not guaranteed to
    have taken effect by the time the caller asks, so the return value says
    whether the buffer matches the window *now*; a caller that gets False
    should try again on a later frame.
    """
    if sys.platform != "win32" or not hwnd:
        return False
    import ctypes

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    pid = ctypes.c_ulong()
    user32.GetWindowThreadProcessId.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_ulong)]
    user32.GetWindowThreadProcessId(ctypes.c_void_p(int(hwnd)), ctypes.byref(pid))
    if not pid.value:
        return False
    hide_process_console_scrollbar(int(pid.value), int(hwnd))
    return console_buffer_matches_window(int(pid.value))


def choose_console_cell(font_w: int, font_h: int, client_w: int, client_h: int) -> tuple[int, int]:
    """Pixel size of one console cell.

    The font is the size conhost advances by. Attaching to another process's
    console makes a TrueType face report a zero width; the cell is half the
    face height, which is how Consolas is sized. The client rectangle is only
    a fallback. Dividing it by the column count is wrong while the window is
    still the 9×18 size and the console has not reflowed, because that
    division comes back as 9×18 — the pitch that put the playlist outside
    the glass.
    """
    font_w, font_h = int(font_w), int(font_h)
    client_w, client_h = int(client_w), int(client_h)
    if font_w < 4 and font_h >= 8:
        font_w = font_h // 2
    if font_w >= 4 and font_h >= 8:
        return font_w, font_h
    if client_w >= 4 and client_h >= 8:
        return client_w, client_h
    return 0, 0


def console_grid_or_none(cols: int, rows: int, cell_w: int, cell_h: int):
    """A usable console grid, or None when the numbers cannot be a player."""
    cols, rows, cell_w, cell_h = int(cols), int(rows), int(cell_w), int(cell_h)
    if cols < 20 or rows < 5 or cell_w < 4 or cell_h < 8:
        return None
    return cols, rows, cell_w, cell_h


def grow_playlist_past_corner(playlist, cell_w: int, cell_h: int, right_limit: int, bottom_limit: int):
    """One extra cell of glass past the playlist box, when the well has room.

    The footer is the last row of that box. The glass corner is 36px, so it
    cuts the end of the footer. The extra row is the blank already drawn
    under the footer. The extra column stays inside the bezel. A cell that
    would pass the well is left off, and the status line after the blank
    stays outside.
    """
    px, py, pw, ph = (int(v) for v in playlist)
    cell_w, cell_h = int(cell_w), int(cell_h)
    right_limit, bottom_limit = int(right_limit), int(bottom_limit)
    if cell_w > 0 and px + pw + cell_w <= right_limit:
        pw += cell_w
    if cell_h > 0 and py + ph + cell_h <= bottom_limit:
        ph += cell_h
    return px, py, pw, ph


def _attach_console(kernel32, pid: int) -> bool:
    """Attach to ``pid``'s console. The caller frees it afterwards."""
    import ctypes

    kernel32.AttachConsole.argtypes = [ctypes.c_uint32]
    kernel32.AttachConsole.restype = ctypes.c_int
    kernel32.FreeConsole.restype = ctypes.c_int
    if kernel32.AttachConsole(ctypes.c_uint32(int(pid))):
        return True
    # 5 is ERROR_ACCESS_DENIED: this process already owns a console.
    if ctypes.get_last_error() != 5:
        return False
    kernel32.FreeConsole()
    return bool(kernel32.AttachConsole(ctypes.c_uint32(int(pid))))


def _console_font_cell(kernel32, handle) -> tuple[int, int]:
    """Font cell in pixels from the console font APIs, or (0, 0)."""
    import ctypes
    from ctypes import wintypes

    class COORD(ctypes.Structure):
        _fields_ = [("X", ctypes.c_short), ("Y", ctypes.c_short)]

    class FONT_EX(ctypes.Structure):
        _fields_ = [
            ("cbSize", wintypes.ULONG),
            ("nFont", wintypes.DWORD),
            ("dwFontSize", COORD),
            ("FontFamily", wintypes.UINT),
            ("FontWeight", wintypes.UINT),
            ("FaceName", ctypes.c_wchar * 32),
        ]

    cw = ch = 0
    try:
        get_ex = getattr(kernel32, "GetCurrentConsoleFontEx", None)
        if get_ex is not None:
            get_ex.argtypes = [wintypes.HANDLE, wintypes.BOOL, ctypes.POINTER(FONT_EX)]
            get_ex.restype = wintypes.BOOL
            info = FONT_EX()
            info.cbSize = ctypes.sizeof(FONT_EX)
            if get_ex(handle, False, ctypes.byref(info)):
                cw, ch = int(info.dwFontSize.X), int(info.dwFontSize.Y)
                if cw < 4 or ch < 8:
                    get_size = getattr(kernel32, "GetConsoleFontSize", None)
                    if get_size is not None:
                        get_size.argtypes = [wintypes.HANDLE, wintypes.DWORD]
                        get_size.restype = COORD
                        size = get_size(handle, wintypes.DWORD(int(info.nFont)))
                        if int(size.X) >= 4:
                            cw = int(size.X)
                        if int(size.Y) >= 8:
                            ch = int(size.Y)
    except Exception:
        cw = ch = 0
    return cw, ch


def _console_client_cell(kernel32, cols: int, rows: int, hwnd: int = 0) -> tuple[int, int]:
    """Cell size implied by the console client rectangle, or (0, 0)."""
    import ctypes
    from ctypes import wintypes

    if cols < 1 or rows < 1:
        return 0, 0
    try:
        kernel32.GetConsoleWindow.restype = wintypes.HWND
        # GetConsoleWindow is 0 after AttachConsole on Windows 10. The host
        # already found the console HWND, so that one is the fallback.
        found = int(kernel32.GetConsoleWindow() or 0) or int(hwnd or 0)
        if not found:
            return 0, 0
        hwnd = found
        user32 = ctypes.WinDLL("user32", use_last_error=True)

        class RECT(ctypes.Structure):
            _fields_ = [("left", ctypes.c_long), ("top", ctypes.c_long),
                        ("right", ctypes.c_long), ("bottom", ctypes.c_long)]

        rect = RECT()
        user32.GetClientRect.argtypes = [wintypes.HWND, ctypes.POINTER(RECT)]
        user32.GetClientRect.restype = wintypes.BOOL
        if not user32.GetClientRect(hwnd, ctypes.byref(rect)):
            return 0, 0
        return int(rect.right - rect.left) // int(cols), int(rect.bottom - rect.top) // int(rows)
    except Exception:
        return 0, 0


def _read_attached_grid(kernel32, hwnd: int = 0):
    """Grid of the console this process is attached to, or None."""
    from ctypes import wintypes

    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel32.CloseHandle.restype = wintypes.BOOL
    handle, close_handle = _console_output_handle(kernel32)
    if not _valid_handle(handle):
        return None
    try:
        info = _read_buffer(kernel32, handle)
        if info is None:
            return None
        window = info.srWindow
        cols, rows = window_cells(window.Left, window.Top, window.Right, window.Bottom)
        font_w, font_h = _console_font_cell(kernel32, handle)
        client_w, client_h = _console_client_cell(kernel32, cols, rows, hwnd)
        cell_w, cell_h = choose_console_cell(font_w, font_h, client_w, client_h)
        return console_grid_or_none(cols, rows, cell_w, cell_h)
    finally:
        if close_handle:
            kernel32.CloseHandle(handle)


def read_console_grid(pid: int, hwnd: int = 0):
    """``(cols, rows, cell_w, cell_h)`` of a console process, or None.

    The glass window is sized for a 9×18 cell. The Windows console font is
    smaller, so the same well holds more rows and the player lays its text
    out on that real grid. Panels that stay on 9×18 start below the playlist
    and end above its footer. ``hwnd`` is the console window when the caller
    already has it; ``GetConsoleWindow`` is 0 after ``AttachConsole``.
    """
    if sys.platform != "win32" or not pid:
        return None
    import ctypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    if not _attach_console(kernel32, int(pid)):
        return None
    try:
        return _read_attached_grid(kernel32, int(hwnd or 0))
    finally:
        kernel32.FreeConsole()


def cached_console_grid(holder, pid: int, hwnd: int = 0):
    """The child console grid, read once per console position.

    Attaching to the console on a timer stalls the player's read and printf,
    and the menu stops answering. A measured grid is kept until the well
    moves. A miss is remembered briefly, so a console that is not ready yet
    is not queried on every frame. Each window keeps its own cache.
    """
    if sys.platform != "win32":
        return None
    try:
        pid = int(pid or 0)
        hwnd = int(hwnd or 0)
    except (TypeError, ValueError):
        return None
    if pid <= 0:
        return None
    now = time.monotonic()
    # The well is part of the key so a resize reads again. A measured grid
    # stays until then: attaching on a timer stalls the player's read/printf
    # and is what made the window stop answering.
    well = getattr(holder, "_last_well", None)
    key = (pid, hwnd, well)
    cached = getattr(holder, "_console_grid_cache", None)
    if cached is not None and cached[0] == key:
        expires, grid = cached[1], cached[2]
        if grid is not None or now < expires:
            return grid
    try:
        grid = read_console_grid(pid, hwnd)
    except Exception:
        grid = None
    holder._console_grid_cache = (key, now + (0.5 if grid is not None else 0.2), grid)
    return grid


def console_buffer_matches_window(pid: int) -> bool:
    """True when a console's screen buffer is exactly its visible window."""
    if sys.platform != "win32" or not pid:
        return False
    import ctypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.AttachConsole.argtypes = [ctypes.c_uint32]
    kernel32.AttachConsole.restype = ctypes.c_int
    kernel32.FreeConsole.restype = ctypes.c_int
    kernel32.AttachConsole(ctypes.c_uint32(int(pid)))
    try:
        handle, close_handle = _console_output_handle(kernel32)
        if not _valid_handle(handle):
            return False
        try:
            info = _read_buffer(kernel32, handle)
            if info is None:
                return False
            window = info.srWindow
            return buffer_matches_window(
                int(info.dwSize.X), int(info.dwSize.Y),
                int(window.Left), int(window.Top),
                int(window.Right), int(window.Bottom),
            )
        finally:
            if close_handle:
                kernel32.CloseHandle(handle)
    finally:
        kernel32.FreeConsole()


