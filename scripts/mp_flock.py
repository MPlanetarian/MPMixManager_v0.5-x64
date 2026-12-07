"""Cross-process exclusive file lock.

POSIX uses ``fcntl.flock``, which the kernel drops when the holder exits.
Windows has no ``flock``. ``LockFileEx`` follows the same rule: the system
releases the range when every handle in the holding process closes.

The locked byte sits far past the end of the file. Windows range locks are
mandatory, so locking byte 0 would make another program's read of a lock
file fail. A POSIX flock never does that. The byte past the end is also
valid on an empty file, which ``msvcrt.locking`` rejects.
"""

from __future__ import annotations

import errno
import sys

if sys.platform != "win32":
    import fcntl

    LOCK_SH = fcntl.LOCK_SH
    LOCK_EX = fcntl.LOCK_EX
    LOCK_UN = fcntl.LOCK_UN
    LOCK_NB = fcntl.LOCK_NB
    flock = fcntl.flock
else:
    import ctypes
    import msvcrt
    from ctypes import wintypes

    LOCK_SH = 1
    LOCK_EX = 2
    LOCK_NB = 4
    LOCK_UN = 8

    # One byte, far past any content a lock file stores.
    _LOCK_OFFSET = 0xFFFF0000
    _LOCKFILE_FAIL_IMMEDIATELY = 0x1
    _LOCKFILE_EXCLUSIVE_LOCK = 0x2
    _ERROR_LOCK_VIOLATION = 33
    _ERROR_SHARING_VIOLATION = 32

    class _OVERLAPPED(ctypes.Structure):
        _fields_ = [
            ("Internal", ctypes.c_void_p),
            ("InternalHigh", ctypes.c_void_p),
            ("Offset", wintypes.DWORD),
            ("OffsetHigh", wintypes.DWORD),
            ("hEvent", wintypes.HANDLE),
        ]

    _kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _kernel32.LockFileEx.argtypes = [
        wintypes.HANDLE, wintypes.DWORD, wintypes.DWORD,
        wintypes.DWORD, wintypes.DWORD, ctypes.POINTER(_OVERLAPPED),
    ]
    _kernel32.LockFileEx.restype = wintypes.BOOL
    _kernel32.UnlockFileEx.argtypes = [
        wintypes.HANDLE, wintypes.DWORD,
        wintypes.DWORD, wintypes.DWORD, ctypes.POINTER(_OVERLAPPED),
    ]
    _kernel32.UnlockFileEx.restype = wintypes.BOOL

    def _handle(fh):
        fd = fh.fileno() if hasattr(fh, "fileno") else int(fh)
        return msvcrt.get_osfhandle(fd)

    def _overlapped():
        ov = _OVERLAPPED()
        ov.Offset = _LOCK_OFFSET
        ov.OffsetHigh = 0
        ov.hEvent = None
        return ov

    def flock(fh, operation: int) -> None:
        handle = _handle(fh)
        ov = _overlapped()
        if operation & LOCK_UN:
            _kernel32.UnlockFileEx(handle, 0, 1, 0, ctypes.byref(ov))
            return
        flags = 0
        if operation & LOCK_NB:
            flags |= _LOCKFILE_FAIL_IMMEDIATELY
        if (operation & LOCK_EX) or not (operation & LOCK_SH):
            flags |= _LOCKFILE_EXCLUSIVE_LOCK
        ok = _kernel32.LockFileEx(handle, flags, 0, 1, 0, ctypes.byref(ov))
        if ok:
            return
        err = ctypes.get_last_error()
        if err in (_ERROR_LOCK_VIOLATION, _ERROR_SHARING_VIOLATION):
            raise BlockingIOError(errno.EAGAIN, "file lock busy")
        raise OSError(err, "LockFileEx failed")
