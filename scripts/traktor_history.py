#!/usr/bin/env python3
"""Traktor / DJ History source manager.

MP Mix Manager builds mix tracklists from the ``history_*.nml`` session files
that Traktor writes.  Those files normally live on the DJ workstation (here a
Mac reachable over SMB), not on the machine running the manager.  Historically
``Make_SOF_FLAC_CONVERSION.sh`` copied them with ``smbclient``, which does not
exist on Windows, and nothing asked the user for the host on a fresh install,
so tracklist scans silently produced placeholder files.

This module is the single place that knows:

  * where the Traktor history folder is (local, cache, or an SMB share),
  * how to reach it on Windows (UNC / ``net use`` / rclone), Linux and macOS
    (``smbclient`` / rclone / an existing GVFS mount),
  * how to copy only the missing ``history_*.nml`` files into a local cache,
  * which history file belongs to a given mix, and
  * how to render the finished tracklist.

It is deliberately dependency free (standard library only) and importable on
Python 3.8, which Ubuntu 20.04 still ships as its system interpreter.

CLI (used by the manager and the shell scripts)::

    traktor_history.py --status [--json]
    traktor_history.py --test [--json]
    traktor_history.py --sync [--dest DIR] [--max-age SECONDS] [--json]
    traktor_history.py --local-dirs
    traktor_history.py --find-history "MPlanetarian ... 2026-10-25_11h13m34"
    traktor_history.py --build-tracklist --flac PATH --output PATH [--json]
    traktor_history.py --save --host H --share S --user U --history-dir D
    traktor_history.py --save --smb-path "\\\\host\\share\\folder"
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

APP_DIR = Path(__file__).resolve().parent.parent
CONFIG_DIR = Path(
    os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config")
) / "mix-manager"
CACHE_DIR = Path(
    os.path.expanduser(
        os.environ.get("DJ_HISTORY_CACHE_DIR")
        or os.environ.get("TRAKTOR_HISTORY_CACHE_DIR")
        or str(Path.home() / ".cache" / "mp-mix-manager" / "traktor_history")
    )
)
SYNC_STATE = CACHE_DIR / ".sync_state.json"
IS_WINDOWS = os.name == "nt"

# Folders Traktor uses for its History tree, in the order a fresh install is
# most likely to match.  Kept relative to the share root.
DEFAULT_HISTORY_SUBPATHS = [
    "Documents/Native Instruments/Traktor 3.11.1/History",
    "Documents/Native Instruments/Traktor 3/History",
    "Documents/Native Instruments/Traktor Pro 3/History",
    "Documents/Native Instruments/Traktor 3.10.0/History",
    "Native Instruments/Traktor 3.11.1/History",
    "Documents/Native Instruments/Traktor/History",
]

HISTORY_RE = re.compile(r"^history_(\d{4})y(\d{2})m(\d{2})d_(\d{2})h(\d{2})m(\d{2})s\.nml$", re.I)
HISTORY_ANY_RE = re.compile(r"^history_.*\.nml$", re.I)
DATE_RE = re.compile(r"(\d{4})-(\d{2})-(\d{2})")
TIME_RE = re.compile(r"(\d{4})-(\d{2})-(\d{2})[_ .T-]+(\d{1,2})h(\d{2})m?(\d{2})?")


# ---------------------------------------------------------------------------
# config.env reading / writing
# ---------------------------------------------------------------------------

def _config_candidates() -> List[Path]:
    out: List[Path] = []
    override = os.environ.get("MP_CONFIG", "").strip()
    if override:
        out.append(Path(os.path.expanduser(override)))
    # The per-user file wins over the install tree (same order as mp_config.sh).
    out.append(CONFIG_DIR / "config.env")
    out.append(APP_DIR / "config.env")
    out.append(APP_DIR / "scripts" / "config.env")
    return out


def parse_env_file(path: Path) -> Dict[str, str]:
    """Read KEY=value pairs without executing the file."""
    data: Dict[str, str] = {}
    if not path.is_file():
        return data
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return data
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        if line.startswith("export "):
            line = line[len("export "):].lstrip()
        key, value = line.split("=", 1)
        key = key.strip()
        if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", key):
            continue
        value = value.strip()
        if len(value) >= 2 and value[0] == "'" and value[-1] == "'":
            value = value[1:-1].replace("'\"'\"'", "'")
        elif len(value) >= 2 and value[0] == '"' and value[-1] == '"':
            value = value[1:-1]
        data[key] = value
    return data


def load_config() -> Dict[str, str]:
    """Merge every config file and let the real environment win."""
    merged: Dict[str, str] = {}
    for path in _config_candidates():
        merged.update(parse_env_file(path))
    for key, value in os.environ.items():
        if key in merged or key.startswith("DJ_") or key.startswith("TRAKTOR_"):
            merged[key] = value
    return merged


def _quote_env_value(value: str) -> str:
    if any(ch in value for ch in "\n\r\x00"):
        raise ValueError("The value cannot contain line breaks.")
    return "'" + value.replace("'", "'\"'\"'") + "'"


def _write_target() -> Path:
    override = os.environ.get("MP_CONFIG", "").strip()
    if override:
        return Path(os.path.expanduser(override))
    return CONFIG_DIR / "config.env"


def save_config(updates: Dict[str, str]) -> Path:
    """Write keys into the per-user config, preserving every other line."""
    target = _write_target()
    target.parent.mkdir(parents=True, exist_ok=True)
    original = (
        target.read_text(encoding="utf-8", errors="replace").splitlines()
        if target.is_file()
        else []
    )
    seen = set()
    out: List[str] = []
    for line in original:
        stripped = line.strip()
        key = None
        if stripped and not stripped.startswith("#") and "=" in stripped:
            key = stripped.split("=", 1)[0].strip()
            if key.startswith("export "):
                key = key[len("export "):].strip()
        if key in updates:
            if key not in seen:
                out.append(f"{key}={_quote_env_value(updates[key])}")
                seen.add(key)
            continue
        out.append(line)
    for key, value in updates.items():
        if key not in seen:
            out.append(f"{key}={_quote_env_value(value)}")
    tmp = target.with_name(target.name + ".tmp")
    tmp.write_text("\n".join(out) + "\n", encoding="utf-8")
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, target)
    try:
        os.chmod(target, 0o600)
    except OSError:
        pass
    return target


def _setting(cfg: Dict[str, str], *names: str) -> str:
    for name in names:
        value = (cfg.get(name) or "").strip()
        if value:
            return value
    return ""


# ---------------------------------------------------------------------------
# Source resolution
# ---------------------------------------------------------------------------

def split_unc_path(value: str) -> Tuple[str, str, str]:
    """Split ``\\\\host\\share\\sub\\dir`` (or ``//host/share/...``)."""
    raw = (value or "").strip().strip('"').strip("'")
    if not raw:
        return "", "", ""
    raw = raw.replace("\\", "/")
    if raw.startswith("smb:"):
        raw = raw[4:]
    raw = raw.lstrip("/")
    parts = [p for p in raw.split("/") if p]
    if len(parts) < 2:
        return "", "", ""
    return parts[0], parts[1], "/".join(parts[2:])


def resolve_source(cfg: Optional[Dict[str, str]] = None) -> Dict[str, Any]:
    """Work out host / share / folder / credentials from whatever is saved."""
    cfg = cfg if cfg is not None else load_config()
    smb_path = _setting(
        cfg,
        "DJ_HISTORY_SMB_PATH",
        "TRAKTOR_HISTORY_SMB_PATH",
        "TRAKTOR_HISTORY_PATH",
        "DJ_SMB_PATH",
    )
    host = share = subpath = ""
    if smb_path:
        host, share, subpath = split_unc_path(smb_path)

    host = host or _setting(cfg, "DJ_SMB_HOST", "TRAKTOR_SMB_HOST")
    share = share or _setting(cfg, "DJ_SMB_SHARE", "TRAKTOR_SMB_SHARE")
    # A saved host may itself be pasted as a full UNC path.
    if host.startswith(("\\\\", "//")):
        host, parsed_share, parsed_sub = split_unc_path(host)
        share = parsed_share or share
        subpath = subpath or parsed_sub
    # A saved share may carry the folder: "mplanetarian/Documents/...".
    if share and "/" in share:
        share, tail = share.split("/", 1)
        subpath = subpath or tail
    subpath = subpath or _setting(
        cfg, "DJ_SMB_HISTORY_DIR", "TRAKTOR_SMB_HISTORY_DIR", "DJ_HISTORY_SMB_DIR"
    )
    user = _setting(cfg, "DJ_SMB_USER", "TRAKTOR_SMB_USER", "MUSIC_SMB_USER")
    password = _setting(cfg, "DJ_SMB_PASSWORD", "TRAKTOR_SMB_PASSWORD", "MUSIC_SMB_PASSWORD")
    local_dir = _setting(cfg, "DJ_HISTORY_DIR", "TRAKTOR_HISTORY_DIR")
    return {
        "smb_path": smb_path,
        "host": host,
        "share": share,
        "subpath": subpath.strip("/"),
        "user": user,
        "password": password,
        "has_password": bool(password),
        "local_dir": local_dir,
        "cache_dir": str(CACHE_DIR),
        "configured": bool(host and share),
    }


def unc_root(src: Dict[str, Any]) -> str:
    if not src.get("host") or not src.get("share"):
        return ""
    return "\\\\{}\\{}".format(src["host"], src["share"])


def unc_path(src: Dict[str, Any]) -> str:
    root = unc_root(src)
    if not root:
        return ""
    sub = (src.get("subpath") or "").replace("/", "\\").strip("\\")
    return root + ("\\" + sub if sub else "")


# ---------------------------------------------------------------------------
# Local history folders
# ---------------------------------------------------------------------------

def _expand(value: str) -> str:
    return os.path.expandvars(os.path.expanduser(str(value or "").strip().strip('"').strip("'")))


def _msys_to_windows(text: str) -> str:
    """Turn a Git Bash path ``/c/Users/...`` into ``C:/Users/...``."""
    match = re.match(r"^/([a-zA-Z])/(.*)$", (text or "").replace("\\", "/"))
    if not match:
        return ""
    return "{}:/{}".format(match.group(1).upper(), match.group(2))


def coerce_existing_path(value: str) -> Path:
    """Return a path that exists, accepting Windows, Git Bash and POSIX forms."""
    raw = (value or "").strip().strip('"').strip("'")
    if not raw:
        return Path()
    candidates = [Path(raw), Path(raw.replace("\\", "/"))]
    win = _msys_to_windows(raw)
    if win:
        candidates.append(Path(win))
    for cand in candidates:
        try:
            if str(cand) and cand.exists():
                return cand
        except OSError:
            continue
    if os.name == "nt" and win:
        return Path(win)
    return Path(raw)


def portable_dir(path: Path) -> str:
    """A directory string both Git Bash and Windows Python can open.

    Windows Python does not open ``/c/Users/...``. Git Bash does open
    ``C:/Users/...``. Forward slashes also survive being sourced from
    config.env, where a backslash would be an escape.
    """
    try:
        text = str(path.resolve())
    except OSError:
        text = str(path)
    text = text.replace("\\", "/")
    win = _msys_to_windows(text)
    on_windows = os.name == "nt" or bool(os.environ.get("MSYSTEM")) or os.environ.get("OS", "").lower().startswith("windows")
    if win and on_windows:
        return win
    return text


def _history_file_count(directory: Path) -> int:
    try:
        return sum(1 for entry in directory.glob("history_*.nml") if entry.is_file())
    except OSError:
        return 0


def _version_tuple(name: str) -> Tuple[int, ...]:
    numbers = tuple(int(part) for part in re.findall(r"\d+", name))
    return numbers or (0,)


def best_history_dir(directories: Sequence[str]) -> str:
    """Pick the History folder a conversion should use.

    A Traktor folder that actually holds history files wins over a copied
    ``DJ x.y.z`` tree. Among those, the one with the most sessions wins, and a
    higher version number breaks a tie. An empty new install does not hide an
    older folder that has the sessions.
    """
    existing = [directory for directory in directories if directory and os.path.isdir(directory)]
    if not existing:
        return ""

    def traktor_named(directory: str) -> bool:
        return "traktor" in Path(directory).parent.name.lower()

    with_sessions = [directory for directory in existing if traktor_named(directory) and _history_file_count(Path(directory)) > 0]
    pool = with_sessions or existing

    def sort_key(directory: str) -> Tuple[int, int, Tuple[int, ...]]:
        path = Path(directory)
        return (
            _history_file_count(path),
            1 if traktor_named(directory) else 0,
            _version_tuple(path.parent.name),
        )

    return max(pool, key=sort_key)


def native_instruments_roots(home: Path) -> List[Path]:
    """Every Native Instruments folder this home might keep a Traktor in.

    Traktor's version is part of the folder name (``Traktor 3.11.1``,
    ``Traktor Pro 3``, ``Traktor 4``). Windows 10 and 11 also redirect
    Documents into ``OneDrive`` or ``OneDrive - Personal``.
    """
    roots: List[Path] = []

    def add(path: Path) -> None:
        if path not in roots:
            roots.append(path)

    add(home / "Documents" / "Native Instruments")
    add(home / "My Documents" / "Native Instruments")
    add(home / "Library" / "Application Support" / "Native Instruments")
    add(home / "Native Instruments")
    add(home / "OneDrive" / "Documents" / "Native Instruments")
    add(home / "OneDrive" / "Native Instruments")
    try:
        for child in home.iterdir():
            if child.name.lower().startswith("onedrive"):
                add(child / "Documents" / "Native Instruments")
                add(child / "Native Instruments")
    except OSError:
        pass
    return roots


def history_dirs_in_native_instruments(root: Path) -> List[str]:
    """History folders for every product version under one Native Instruments dir."""
    found: List[str] = []
    if not root.is_dir():
        return found
    try:
        children = list(root.iterdir())
    except OSError:
        return found
    for child in children:
        hist = child / "History"
        try:
            if hist.is_dir():
                found.append(str(hist))
        except OSError:
            continue
    return found


def discover_history_dirs(
    home: Optional[str] = None,
    cfg: Optional[Dict[str, str]] = None,
) -> List[str]:
    """Local History folders for any Traktor or DJ version.

    ``home`` limits the scan to one home directory (the installer passes the
    user it is installing for). Without it, the current home and, on Windows,
    ``USERPROFILE`` are both scanned. Archive trees are included only when
    ``cfg`` carries them, so a test home cannot see this machine's mixes.
    """
    cfg = cfg if cfg is not None else {}
    homes: List[Path] = []
    if home:
        homes.append(coerce_existing_path(home))
    else:
        homes.append(Path.home())
        for key in ("USERPROFILE", "HOME"):
            value = os.environ.get(key, "")
            if value:
                homes.append(coerce_existing_path(value))
    found: List[str] = []

    def add(directory: str) -> None:
        if not directory or not os.path.isdir(directory):
            return
        norm = os.path.normpath(directory)
        if norm not in found:
            found.append(norm)

    seen_homes = set()
    for home_path in homes:
        if not str(home_path):
            continue
        try:
            key = os.path.normcase(os.path.normpath(str(home_path)))
        except (OSError, ValueError):
            continue
        if key in seen_homes:
            continue
        seen_homes.add(key)
        for root in native_instruments_roots(home_path):
            for directory in history_dirs_in_native_instruments(root):
                add(directory)
    for key in ("MIX_ARCHIVE_DIR", "EXTRA_MIX_ARCHIVE_DIRS", "MIX_ARCHIVE_DIRS"):
        raw = cfg.get(key, "")
        if not raw:
            continue
        for piece in re.split(r"[;,\n]", raw):
            base = _expand(piece)
            if not base or not os.path.isdir(base):
                continue
            try:
                for child in Path(base).iterdir():
                    if child.is_dir() and (child / "History").is_dir():
                        add(str(child / "History"))
            except OSError:
                continue
    return found


def _detected_local_dirs(cfg: Dict[str, str]) -> List[str]:
    return discover_history_dirs(cfg=cfg)


def local_history_dirs(
    cfg: Optional[Dict[str, str]] = None, include_detected: bool = True
) -> List[str]:
    """Every local folder that may contain history_*.nml, best first."""
    cfg = cfg if cfg is not None else load_config()
    src = resolve_source(cfg)
    ordered: List[str] = []
    for value in (
        src.get("local_dir", ""),
        _setting(cfg, "DJ_HISTORY_CACHE_DIR", "TRAKTOR_HISTORY_CACHE_DIR"),
        str(CACHE_DIR),
    ):
        path = _expand(value)
        if path:
            ordered.append(str(Path(path)))
    if include_detected:
        ordered.extend(_detected_local_dirs(cfg))
    out: List[str] = []
    for value in ordered:
        if value and os.path.isdir(value):
            norm = os.path.normpath(value)
            if norm not in out:
                out.append(norm)
    return out


def _local_history_files(dirs: Iterable[str]) -> List[Path]:
    files: List[Path] = []
    seen = set()
    for directory in dirs:
        base = Path(directory)
        if not base.is_dir():
            continue
        try:
            for child in base.iterdir():
                if child.is_file() and HISTORY_ANY_RE.match(child.name):
                    key = child.name
                    if key in seen:
                        continue
                    seen.add(key)
                    files.append(child)
        except OSError:
            continue
    return files


# ---------------------------------------------------------------------------
# SMB backends
# ---------------------------------------------------------------------------

def _run(cmd: Sequence[str], timeout: int = 90, env: Optional[Dict[str, str]] = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        list(cmd),
        capture_output=True,
        text=True,
        timeout=timeout,
        env=env,
        stdin=subprocess.DEVNULL,
    )


def _rclone_bin() -> Optional[str]:
    exe = "rclone.exe" if IS_WINDOWS else "rclone"
    override = os.environ.get("MUSIC_RCLONE_PATH") or load_config().get("MUSIC_RCLONE_PATH", "")
    candidates = [_expand(override)] if override else []
    found = shutil.which("rclone")
    if found:
        candidates.append(found)
    home = Path.home()
    candidates.extend(
        [
            str(home / ".local" / "bin" / exe),
            str(home / "bin" / exe),
            "/usr/local/bin/" + exe,
            "/opt/homebrew/bin/" + exe,
            "/usr/bin/" + exe,
        ]
    )
    for cand in candidates:
        if cand and os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
    return None


def _rclone_remote(src: Dict[str, Any]) -> Optional[List[str]]:
    binary = _rclone_bin()
    if not binary:
        return None
    opts = ["host=" + src["host"]]
    if src.get("user"):
        opts.append("user=" + src["user"])
    if src.get("password"):
        try:
            res = _run([binary, "obscure", src["password"]], timeout=20)
            obscured = (res.stdout or "").strip()
            if obscured:
                opts.append("pass=" + obscured)
        except Exception:
            pass
    path = src["share"]
    if src.get("subpath"):
        path += "/" + src["subpath"].strip("/")
    return [binary, ":smb," + ",".join(opts) + ":" + path]


def _smbclient_bin() -> Optional[str]:
    return shutil.which("smbclient")


def _net_use(unc: str, user: str, password: str) -> Tuple[bool, str]:
    if not IS_WINDOWS or not shutil.which("net"):
        return False, "net use is not available"
    cmd = ["net", "use", unc]
    if user and password:
        cmd += [password, "/user:" + user]
    elif user:
        cmd += ["*", "/user:" + user]
    try:
        res = _run(cmd, timeout=45)
    except Exception as exc:
        return False, str(exc)
    text = (res.stdout or "") + (res.stderr or "")
    if res.returncode == 0:
        return True, "connected"
    if "1219" in text or "Multiple connections" in text:
        return False, (
            "Windows already has a connection to this server with another "
            "user name (error 1219). Disconnect it or use the same login."
        )
    first = [ln for ln in text.splitlines() if ln.strip()]
    return False, first[-1].strip() if first else "net use failed"


def _list_unc(src: Dict[str, Any]) -> Tuple[List[str], str]:
    """Windows: list the share through its UNC path, connecting if needed."""
    path = unc_path(src)
    if not path:
        return [], "No host and share are configured."
    try:
        with os.scandir(path) as it:
            return [e.name for e in it if e.is_file() and HISTORY_ANY_RE.match(e.name)], "unc"
    except OSError as first_error:
        if src.get("user") and src.get("password"):
            ok, detail = _net_use(unc_root(src), src["user"], src["password"])
            if ok:
                try:
                    with os.scandir(path) as it:
                        return [e.name for e in it if e.is_file() and HISTORY_ANY_RE.match(e.name)], "unc+net-use"
                except OSError as exc:
                    return [], "Connected, but the History folder could not be read: {}".format(exc)
            return [], detail
        return [], "Cannot read {}: {}".format(path, first_error)


def _list_rclone(src: Dict[str, Any]) -> Tuple[List[str], str]:
    remote = _rclone_remote(src)
    if not remote:
        return [], "rclone is not installed."
    try:
        res = _run(remote + ["lsf", "--files-only", "--log-level", "ERROR"], timeout=120)
    except Exception as exc:
        return [], "rclone failed: {}".format(exc)
    if res.returncode != 0:
        msg = (res.stderr or "").strip().splitlines()
        return [], "rclone: {}".format(msg[-1] if msg else "connection failed")
    names = [ln.strip() for ln in (res.stdout or "").splitlines() if ln.strip()]
    return [n for n in names if HISTORY_ANY_RE.match(n)], "rclone"


def _smbclient_auth(src: Dict[str, Any]) -> Tuple[Optional[str], Optional[str]]:
    if not src.get("user") or not src.get("password"):
        return None, "SMB username and password are required for smbclient."
    fd, path = tempfile.mkstemp(prefix="mp-smb-", suffix=".cred")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write("username={}\npassword={}\n".format(src["user"], src["password"]))
        try:
            os.chmod(path, 0o600)
        except OSError:
            pass
    except Exception as exc:
        return None, str(exc)
    return path, None


def _list_smbclient(src: Dict[str, Any]) -> Tuple[List[str], str]:
    binary = _smbclient_bin()
    if not binary:
        return [], "smbclient is not installed."
    cred, err = _smbclient_auth(src)
    if err:
        return [], err
    remote_dir = (src.get("subpath") or "").strip("/") or "."
    try:
        res = _run(
            [
                binary,
                "//{}/{}".format(src["host"], src["share"]),
                "-A",
                cred or "",
                "-t",
                "25",
                "-c",
                'cd "{}"; ls "history_*.nml"'.format(remote_dir),
            ],
            timeout=120,
        )
    except Exception as exc:
        return [], "smbclient failed: {}".format(exc)
    finally:
        if cred:
            try:
                os.remove(cred)
            except OSError:
                pass
    if res.returncode != 0:
        lines = (res.stderr or "").strip().splitlines()
        return [], "smbclient: {}".format(lines[-1] if lines else "connection failed")
    names: List[str] = []
    for line in (res.stdout or "").splitlines():
        for token in line.split():
            if HISTORY_ANY_RE.match(token) and token not in names:
                names.append(token)
    return names, "smbclient"


def remote_list(src: Dict[str, Any]) -> Tuple[List[str], str, str]:
    """Return (names, backend, error).

    The Windows UNC path is tried first because it uses the session the user
    already has (Explorer, mapped drives) and needs no extra tools. rclone is
    the fallback, and pure ``smbclient`` covers Linux and macOS.
    """
    if not src.get("configured"):
        # A cache-only or local-only install still has a usable source.
        return [], "none", "No SMB host and share are configured."
    attempts: List[Tuple[str, Any]] = []
    if IS_WINDOWS:
        attempts.append(("unc", _list_unc))
        attempts.append(("rclone", _list_rclone))
    else:
        attempts.append(("smbclient", _list_smbclient))
        attempts.append(("rclone", _list_rclone))
    errors: List[str] = []
    for name, fn in attempts:
        try:
            names, backend = fn(src)
        except Exception as exc:
            errors.append("{}: {}".format(name, exc))
            continue
        if backend.startswith("unc") or backend in ("rclone", "smbclient"):
            # A successful listing is the answer even when it is empty.
            return names, backend, ""
        errors.append("{}: {}".format(name, backend))
    detail = "; ".join(errors) if errors else "No SMB backend is available."
    return [], "none", detail


def _copy_missing_unc(src: Dict[str, Any], dest: Path, names: Sequence[str]) -> Tuple[int, List[str]]:
    source = unc_path(src)
    copied = 0
    failures: List[str] = []
    for name in names:
        target = dest / name
        if target.is_file() and target.stat().st_size > 0:
            continue
        tmp = target.with_name(target.name + ".part")
        try:
            shutil.copy2(os.path.join(source, name), str(tmp))
            os.replace(str(tmp), str(target))
            copied += 1
        except OSError as exc:
            failures.append("{}: {}".format(name, exc))
            try:
                os.remove(str(tmp))
            except OSError:
                pass
    return copied, failures


def _copy_missing_rclone(src: Dict[str, Any], dest: Path) -> Tuple[int, List[str]]:
    remote = _rclone_remote(src)
    if not remote:
        return 0, ["rclone is not installed."]
    before = {p.name for p in dest.glob("history_*.nml")}
    try:
        res = _run(
            remote
            + [
                "copy",
                "--include",
                "history_*.nml",
                "--ignore-existing",
                "--log-level",
                "ERROR",
                str(dest),
            ],
            timeout=900,
        )
    except Exception as exc:
        return 0, ["rclone copy failed: {}".format(exc)]
    if res.returncode != 0:
        lines = (res.stderr or "").strip().splitlines()
        return 0, ["rclone copy: {}".format(lines[-1] if lines else "failed")]
    after = {p.name for p in dest.glob("history_*.nml")}
    return len(after - before), []


def _copy_missing_smbclient(src: Dict[str, Any], dest: Path, names: Sequence[str]) -> Tuple[int, List[str]]:
    binary = _smbclient_bin()
    if not binary:
        return 0, ["smbclient is not installed."]
    missing = [n for n in names if not (dest / n).is_file()]
    if not missing:
        return 0, []
    cred, err = _smbclient_auth(src)
    if err:
        return 0, [err]
    remote_dir = (src.get("subpath") or "").strip("/") or "."
    script = 'cd "{}"; prompt OFF; lcd "{}";'.format(remote_dir, str(dest))
    for name in missing:
        script += ' get "{}";'.format(name)
    try:
        res = _run(
            [binary, "//{}/{}".format(src["host"], src["share"]), "-A", cred or "", "-t", "40", "-c", script],
            timeout=900,
        )
    except Exception as exc:
        return 0, ["smbclient copy failed: {}".format(exc)]
    finally:
        try:
            if cred:
                os.remove(cred)
        except OSError:
            pass
    if res.returncode != 0:
        lines = (res.stderr or "").strip().splitlines()
        return 0, ["smbclient copy: {}".format(lines[-1] if lines else "failed")]
    copied = sum(1 for n in missing if (dest / n).is_file())
    failures = [n for n in missing if not (dest / n).is_file()]
    return copied, ["Could not copy " + n for n in failures]


def _probe_remote_history_dir(src: Dict[str, Any]) -> Tuple[str, str]:
    """Try the usual Traktor folders when none was saved."""
    original = src.get("subpath", "")
    for sub in ([original] if original else []) + DEFAULT_HISTORY_SUBPATHS:
        if not sub:
            continue
        trial = dict(src, subpath=sub)
        names, _backend, error = remote_list(trial)
        if names:
            return sub, ""
        if not error:
            return sub, ""
    return original, "No History folder was found in the share."


def sync(
    cfg: Optional[Dict[str, str]] = None,
    dest: Optional[Path] = None,
    max_age: int = 0,
    force: bool = False,
) -> Dict[str, Any]:
    """Copy missing history files from the share into the local cache."""
    cfg = cfg if cfg is not None else load_config()
    src = resolve_source(cfg)
    target = Path(dest).expanduser() if dest else CACHE_DIR
    result: Dict[str, Any] = {
        "ok": False,
        "backend": "none",
        "remote_count": 0,
        "copied": 0,
        "present": 0,
        "dest": str(target),
        "host": src.get("host", ""),
        "share": src.get("share", ""),
        "subpath": src.get("subpath", ""),
        "error": "",
        "elapsed": 0.0,
        "skipped_fresh": False,
    }
    start = time.time()
    if not src.get("configured"):
        result["error"] = "No Traktor SMB host and share are configured."
        return result
    if max_age > 0 and not force and dest is None:
        try:
            state = json.loads(SYNC_STATE.read_text(encoding="utf-8"))
            if time.time() - float(state.get("epoch", 0)) < max_age and Path(state.get("dest", "")).is_dir():
                result.update(state)
                result["skipped_fresh"] = True
                result["ok"] = True
                return result
        except Exception:
            pass
    target.mkdir(parents=True, exist_ok=True)

    if not src.get("subpath"):
        subpath, probe_error = _probe_remote_history_dir(src)
        if subpath:
            src["subpath"] = subpath
            result["subpath"] = subpath
            if subpath and not _setting(cfg, "DJ_SMB_HISTORY_DIR", "TRAKTOR_SMB_HISTORY_DIR"):
                try:
                    save_config({"DJ_SMB_HISTORY_DIR": subpath})
                except Exception:
                    pass
        elif probe_error:
            result["error"] = probe_error

    names, backend, error = remote_list(src)
    result["backend"] = backend
    if error and not names:
        result["error"] = error
        result["elapsed"] = round(time.time() - start, 2)
        return result
    result["remote_count"] = len(names)
    present = [n for n in names if (target / n).is_file() and (target / n).stat().st_size > 0]
    result["present"] = len(present)
    missing = [n for n in names if n not in present]
    if missing:
        try:
            if backend.startswith("unc"):
                copied, failures = _copy_missing_unc(src, target, missing)
            elif backend == "rclone":
                copied, failures = _copy_missing_rclone(src, target)
            else:
                copied, failures = _copy_missing_smbclient(src, target, missing)
        except Exception as exc:
            copied, failures = 0, [str(exc)]
        result["copied"] = copied
        if failures:
            result["error"] = failures[0]
    result["ok"] = bool(names) or not result["error"]
    result["elapsed"] = round(time.time() - start, 2)
    if dest is None:
        try:
            state = dict(result)
            state["epoch"] = time.time()
            state["synced_at"] = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            SYNC_STATE.write_text(json.dumps(state, indent=2), encoding="utf-8")
        except OSError:
            pass
    return result


# ---------------------------------------------------------------------------
# NML parsing
# ---------------------------------------------------------------------------

def _text(value: Optional[str]) -> str:
    return (value or "").strip()


def parse_history(path: Path) -> List[str]:
    """Ordered "Artist - Title" strings for one history file."""
    try:
        root = ET.parse(str(path)).getroot()
    except Exception:
        return []
    collection: Dict[str, str] = {}
    for entry in root.findall(".//ENTRY"):
        loc = entry.find("LOCATION")
        fkey = fname = ""
        if loc is not None:
            fkey = "{}{}{}".format(loc.get("VOLUME", ""), loc.get("DIR", ""), loc.get("FILE", ""))
            fname = loc.get("FILE", "")
        artist = _text(entry.get("ARTIST"))
        title = _text(entry.get("TITLE"))
        info = "{} - {}".format(artist, title).strip(" -")
        if not info:
            continue
        if fkey:
            collection[fkey] = info
        if fname:
            collection[fname] = info
    tracks: List[str] = []
    seen = set()
    playlist = root.find(".//PLAYLIST")
    scope = playlist if playlist is not None else root
    for entry in scope.findall(".//ENTRY"):
        key_node = entry.find("PRIMARYKEY")
        if key_node is None:
            continue
        key = key_node.get("KEY", "")
        track = collection.get(key)
        if not track:
            for candidate, value in collection.items():
                if candidate and candidate in key:
                    track = value
                    break
        if not track:
            parts = [p for p in key.split("/") if p]
            if parts:
                track = re.sub(r"\.(flac|wav|mp3|aif|aiff|m4a)$", "", parts[-1], flags=re.I)
        if track and track not in seen:
            seen.add(track)
            tracks.append(track)
    return tracks


def history_duration(path: Path) -> float:
    """Total played seconds, from the EXTENDEDDATA / PLAYTIME fields."""
    try:
        root = ET.parse(str(path)).getroot()
    except Exception:
        return 0.0
    total = 0.0
    for node in root.findall(".//EXTENDEDDATA"):
        value = node.get("DURATION")
        if value:
            try:
                total += float(value)
                continue
            except ValueError:
                pass
    if total:
        return total
    for node in root.findall(".//INFO"):
        value = node.get("PLAYTIME_FLOAT") or node.get("PLAYTIME")
        if value:
            try:
                total += float(value)
            except ValueError:
                pass
    return total


def history_start(path: Path) -> Optional[datetime]:
    match = HISTORY_RE.match(path.name)
    if not match:
        return None
    try:
        y, mo, d, h, mi, s = (int(x) for x in match.groups())
        return datetime(y, mo, d, h, mi, s)
    except ValueError:
        return None


def stem_datetime(stem: str) -> Tuple[Optional[datetime], str]:
    """Date/time encoded in a mix name, plus its precision."""
    m = TIME_RE.search(stem)
    if m:
        try:
            y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
            h, mi = int(m.group(4)), int(m.group(5))
            return datetime(y, mo, d, h, mi), "minute"
        except ValueError:
            pass
    m = DATE_RE.search(stem)
    if m:
        try:
            y, mo, d = int(m.group(1)), int(m.group(2)), int(m.group(3))
            return datetime(y, mo, d), "day"
        except ValueError:
            pass
    return None, "none"


def _traktor_date(text: str) -> Optional[datetime]:
    m = re.match(r"^(\d{4})/(\d{1,2})/(\d{1,2})$", text.strip())
    if not m:
        return None
    try:
        return datetime(int(m.group(1)), int(m.group(2)), int(m.group(3)))
    except ValueError:
        return None


def probe_audio_duration(path: Path) -> Optional[float]:
    """Best-effort duration with the standard library, then ffprobe."""
    suffix = path.suffix.lower()
    try:
        if suffix == ".wav":
            import wave  # local import keeps startup fast

            with wave.open(str(path), "rb") as wav:
                frames = wav.getnframes()
                rate = wav.getframerate() or 1
                return frames / float(rate)
        if suffix == ".flac":
            return _flac_duration(path)
    except Exception:
        pass
    ffprobe = shutil.which("ffprobe")
    if ffprobe:
        try:
            res = _run(
                [ffprobe, "-v", "error", "-show_entries", "format=duration",
                 "-of", "default=nw=1:nk=1", str(path)],
                timeout=30,
            )
            value = (res.stdout or "").strip()
            if value:
                return float(value)
        except Exception:
            pass
    try:
        import mutagen  # optional dependency of the manager

        audio = mutagen.File(str(path))
        if audio is not None and audio.info is not None:
            return float(audio.info.length)
    except Exception:
        pass
    return None


def _flac_duration(path: Path) -> Optional[float]:
    """Read STREAMINFO from a FLAC header without a decoder."""
    with open(str(path), "rb") as fh:
        header = fh.read(4)
        if header != b"fLaC":
            return None
        while True:
            block_header = fh.read(4)
            if len(block_header) < 4:
                return None
            block_type = block_header[0] & 0x7F
            length = int.from_bytes(block_header[1:4], "big")
            if block_type != 0:
                fh.seek(length, os.SEEK_CUR)
                continue
            data = fh.read(length)
            if len(data) < 18:
                return None
            packed = int.from_bytes(data[10:18], "big")
            sample_rate = (packed >> 44) & 0xFFFFF
            total_samples = packed & 0xFFFFFFFFF
            if not sample_rate:
                return None
            return total_samples / float(sample_rate)


# ---------------------------------------------------------------------------
# Matching a mix to a history session
# ---------------------------------------------------------------------------

def find_history(
    stem: str,
    cfg: Optional[Dict[str, str]] = None,
    extra_dirs: Optional[Sequence[str]] = None,
    force_path: Optional[str] = None,
    mix_path: Optional[str] = None,
) -> Dict[str, Any]:
    cfg = cfg if cfg is not None else load_config()
    if force_path:
        path = Path(force_path)
        if path.is_file():
            tracks = parse_history(path)
            return {
                "path": str(path),
                "name": path.name,
                "confidence": "forced",
                "tracks": len(tracks),
                "duration_sec": history_duration(path),
                "reason": "explicit history file",
            }
        return {"path": "", "confidence": "none", "reason": "explicit history file not found"}

    dirs = local_history_dirs(cfg)
    for extra in extra_dirs or []:
        value = _expand(extra)
        if value and os.path.isdir(value) and os.path.normpath(value) not in dirs:
            dirs.insert(0, os.path.normpath(value))

    files = _local_history_files(dirs)
    if not files:
        return {"path": "", "confidence": "none", "reason": "no history files available"}

    by_date: Dict[str, List[Tuple[datetime, Path]]] = {}
    for path in files:
        start = history_start(path)
        if start is None:
            continue
        by_date.setdefault(start.strftime("%Y-%m-%d"), []).append((start, path))
    for values in by_date.values():
        values.sort()

    target, precision = stem_datetime(stem)
    if target is None:
        return {"path": "", "confidence": "none", "reason": "the mix name has no date"}

    candidates = by_date.get(target.strftime("%Y-%m-%d"), [])
    if not candidates:
        return {"path": "", "confidence": "none", "reason": "no history on that date"}

    chosen: Optional[Tuple[datetime, Path]] = None
    confidence = ""
    reason = ""

    if precision == "minute":
        # The history clock starts when recording starts, so it is normally a
        # few seconds after the mix timestamp. A small window catches that.
        near = [(start, p) for start, p in candidates
                if timedelta(minutes=-2) <= (start - target) <= timedelta(minutes=15)]
        if near:
            chosen = min(near, key=lambda item: abs((item[0] - target).total_seconds()))
            confidence = "high"
            reason = "history starts with the mix"
        if chosen is None:
            later = [(start, p) for start, p in candidates if timedelta(0) <= (start - target) <= timedelta(hours=6)]
            if later:
                chosen = min(later, key=lambda item: item[0])
                confidence = "medium"
                reason = "nearest history after the mix started"
        if chosen is None:
            near = [(start, p) for start, p in candidates
                    if abs((start - target).total_seconds()) <= 90 * 60]
            if near:
                chosen = min(near, key=lambda item: abs((item[0] - target).total_seconds()))
                confidence = "medium"
                reason = "history within 90 minutes"
        if chosen is None:
            # Long gap between the mix name and the recording: pick the session
            # whose length matches the audio instead of an arbitrary day file.
            mix_seconds = probe_audio_duration(Path(mix_path)) if mix_path and os.path.isfile(mix_path) else None
            if mix_seconds:
                scored = []
                for start, candidate_path in candidates:
                    session_seconds = history_duration(candidate_path)
                    if not session_seconds:
                        continue
                    if session_seconds >= mix_seconds * 0.9:
                        score = (session_seconds - mix_seconds) / mix_seconds
                    else:
                        score = 10.0 + (mix_seconds - session_seconds) / mix_seconds
                    scored.append((score, start, candidate_path))
                scored.sort(key=lambda item: item[0])
                if scored and scored[0][0] < 0.2:
                    _score, start, candidate_path = scored[0]
                    chosen = (start, candidate_path)
                    confidence = "medium"
                    reason = "history length matches the mix"

    if chosen is None:
        if len(candidates) == 1:
            chosen = candidates[0]
            confidence = "medium"
            reason = "only history recorded that day"
        else:
            # Several sessions share the date and the mix name has no time.
            # The recorded length is the tie breaker: the history that covers
            # the mix is the one that produced it.
            mix_seconds = probe_audio_duration(Path(mix_path)) if mix_path and os.path.isfile(mix_path) else None
            if mix_seconds:
                scored = []
                for start, candidate_path in candidates:
                    session_seconds = history_duration(candidate_path)
                    if not session_seconds:
                        continue
                    if session_seconds >= mix_seconds * 0.9:
                        score = (session_seconds - mix_seconds) / mix_seconds
                    else:
                        score = 10.0 + (mix_seconds - session_seconds) / mix_seconds
                    scored.append((score, start, candidate_path))
                scored.sort(key=lambda item: item[0])
                if scored and scored[0][0] < 0.2:
                    _score, start, candidate_path = scored[0]
                    chosen = (start, candidate_path)
                    confidence = "medium"
                    reason = "history length matches the mix"
            if chosen is None:
                return {
                    "path": "",
                    "confidence": "ambiguous",
                    "reason": "{} history sessions share that date; no start time in the mix name".format(
                        len(candidates)
                    ),
                    "candidates": [p.name for _s, p in candidates],
                }

    start, path = chosen
    tracks = parse_history(path)
    if len(tracks) < 2:
        return {
            "path": "",
            "confidence": "empty",
            "reason": "the matched history has fewer than two tracks",
            "candidates": [path.name],
        }

    # A mix recorded from part of a longer session is normal; a session that is
    # wildly longer than the audio is usually the wrong file.
    session_seconds = history_duration(path)
    mix_seconds = None
    audio_path = mix_path or stem
    if os.path.isfile(audio_path):
        mix_seconds = probe_audio_duration(Path(audio_path))
    if mix_seconds and session_seconds and session_seconds > mix_seconds * 3.0 + 1800:
        return {
            "path": "",
            "confidence": "duration-mismatch",
            "reason": "history is {:.1f}h but the mix is {:.1f}h".format(
                session_seconds / 3600.0, mix_seconds / 3600.0
            ),
            "candidates": [path.name],
        }

    return {
        "path": str(path),
        "name": path.name,
        "confidence": confidence,
        "tracks": len(tracks),
        "duration_sec": round(session_seconds, 1),
        "history_start": start.strftime("%Y-%m-%d %H:%M:%S"),
        "reason": reason,
    }


def write_tracklist(
    flac: Path,
    output: Path,
    cfg: Optional[Dict[str, str]] = None,
    title: str = "",
    source_files: Sequence[str] = (),
    conversion_date: str = "",
    force_path: Optional[str] = None,
    extra_dirs: Optional[Sequence[str]] = None,
) -> Dict[str, Any]:
    """Resolve, render and write one tracklist. Returns the match result."""
    found = find_history(
        flac.stem,
        cfg if cfg is not None else load_config(),
        extra_dirs=extra_dirs,
        force_path=force_path,
        mix_path=str(flac),
    )
    if not found.get("path"):
        return dict(found, written=False)
    tracks = parse_history(Path(found["path"]))
    if len(tracks) < 2:
        return dict(found, written=False, reason="fewer than two tracks")
    content = render_tracklist(
        title=title or flac.stem.replace("_", " "),
        flac_name=flac.name,
        tracks=tracks,
        conversion_date=conversion_date,
        source_files=source_files,
        history_name=found.get("name", ""),
    )
    output.parent.mkdir(parents=True, exist_ok=True)
    tmp = output.with_name(output.name + ".part")
    tmp.write_text(content, encoding="utf-8")
    os.replace(str(tmp), str(output))
    result = dict(found, written=True, tracks=len(tracks))
    return result


def batch_resolve(
    folder: Path,
    cfg: Optional[Dict[str, str]] = None,
    extra_dirs: Optional[Sequence[str]] = None,
    write: bool = False,
    conversion_date: str = "",
    source_map: Optional[Dict[str, Sequence[str]]] = None,
) -> List[Dict[str, Any]]:
    """Resolve every .flac in one folder without spawning a process per mix."""
    cfg = cfg if cfg is not None else load_config()
    source_map = source_map or {}
    env_sources = os.environ.get("MP_BATCH_SOURCE_WAVS", "")
    if not source_map and env_sources and os.path.isfile(env_sources):
        # One shared "session id<TAB>filename" index written by the shell.
        index: Dict[str, List[str]] = {}
        try:
            for line in Path(env_sources).read_text(encoding="utf-8", errors="ignore").splitlines():
                name = line.split("\t", 1)[-1].strip() if "\t" in line else line.strip()
                if name:
                    index.setdefault(name, []).append(name)
            source_map = {name: names for name, names in index.items()}
        except OSError:
            source_map = {}
    results: List[Dict[str, Any]] = []
    try:
        entries = sorted(folder.iterdir())
    except OSError:
        return results
    for entry in entries:
        if not entry.is_file() or entry.suffix.lower() != ".flac":
            continue
        try:
            found = find_history(entry.stem, cfg, extra_dirs=extra_dirs, mix_path=str(entry))
        except Exception as exc:  # noqa: BLE001 - one bad file must not stop the scan
            found = {"path": "", "confidence": "error", "reason": str(exc)}
        if write and found.get("path"):
            try:
                written = write_tracklist(
                    entry, entry.with_suffix(".txt"), cfg,
                    title=entry.stem.replace("_", " "),
                    conversion_date=conversion_date,
                    source_files=source_map.get(entry.name, []),
                    force_path=found["path"],
                    extra_dirs=extra_dirs,
                )
                found = written
            except Exception as exc:  # noqa: BLE001
                found = {"path": "", "confidence": "error", "reason": str(exc)}
        results.append(dict(found, file=entry.name))
    return results


def render_tracklist(
    title: str,
    flac_name: str,
    tracks: Sequence[str],
    conversion_date: str,
    source_files: Sequence[str] = (),
    history_name: str = "",
) -> str:
    lines = [
        "==================================================",
        "RELEASE INFO & SOURCE MANIFEST",
        "==================================================",
        "Artist:        MPlanetarian",
        "Album:         Stream of Frequency",
        "Title:         {}".format(title),
        "Conversion Date: {}".format(conversion_date or datetime.now().strftime("%Y-%m-%d %H:%M:%S")),
        "--------------------------------------------------",
        "Source Files Merged/Converted ({} file(s)):".format(len(source_files)),
    ]
    for name in source_files:
        lines.append(" - {}".format(name))
    if history_name:
        lines.append("Traktor History: {}".format(history_name))
    lines.extend(
        [
            "==================================================",
            "TRACKLIST (Extracted from DJ Database)",
            "==================================================",
        ]
    )
    for index, track in enumerate(tracks, start=1):
        lines.append("{:02d}. {}".format(index, track))
    lines.append("")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Status
# ---------------------------------------------------------------------------

def status(cfg: Optional[Dict[str, str]] = None) -> Dict[str, Any]:
    cfg = cfg if cfg is not None else load_config()
    src = resolve_source(cfg)
    dirs = local_history_dirs(cfg)
    files = _local_history_files(dirs)
    newest = ""
    if files:
        try:
            newest = max(files, key=lambda p: p.stat().st_mtime).name
        except OSError:
            newest = files[-1].name
    remote_count = 0
    remote_error = ""
    if src.get("configured"):
        names, _backend, remote_error = remote_list(src)
        remote_count = len(names)
    return {
        "configured": src.get("configured", False),
        "host": src.get("host", ""),
        "share": src.get("share", ""),
        "subpath": src.get("subpath", ""),
        "unc": unc_path(src),
        "user": src.get("user", ""),
        "has_password": src.get("has_password", False),
        "local_dir": src.get("local_dir", ""),
        "cache_dir": str(CACHE_DIR),
        "cache_exists": CACHE_DIR.is_dir(),
        "local_history_dirs": dirs,
        "local_count": len(files),
        "newest_local": newest,
        "remote_count": remote_count,
        "remote_error": remote_error,
        "backend_hint": "unc/rclone" if IS_WINDOWS else "smbclient/rclone",
    }


def _print_human_status(state: Dict[str, Any]) -> None:
    print("Traktor history source")
    print("  Host / share : {}".format(state["unc"] or "not configured"))
    print("  Login        : {}{}".format(
        state["user"] or "(Windows session)",
        "  password saved" if state["has_password"] else "  password not set",
    ))
    print("  Cache folder : {} ({} file(s))".format(
        state["cache_dir"],
        len([p for p in Path(state["cache_dir"]).glob("history_*.nml")]) if state["cache_exists"] else 0,
    ))
    print("  Local files  : {} in {} folder(s)".format(
        state["local_count"], len(state["local_history_dirs"])
    ))
    if state["configured"]:
        if state["remote_error"]:
            print("  Share        : unreachable - {}".format(state["remote_error"]))
        else:
            print("  Share        : reachable ({} history file(s))".format(state["remote_count"]))
    for directory in state["local_history_dirs"][:5]:
        print("    - {}".format(directory))


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Find, sync and read Traktor/DJ history files for MP Mix Manager."
    )
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--status", action="store_true", help="Show the configured source and counts.")
    action.add_argument("--test", action="store_true", help="Test the SMB connection and folder.")
    action.add_argument("--sync", action="store_true", help="Copy new history files into the local cache.")
    action.add_argument("--local-dirs", action="store_true", help="Print local history folders, one per line.")
    action.add_argument("--detect", action="store_true", help="Print detected local Traktor History folders.")
    action.add_argument("--best", action="store_true",
                        help="Print the one local History folder mix conversion should use.")
    action.add_argument("--find-history", metavar="STEM", help="Find the history file for one mix name.")
    action.add_argument("--batch-resolve", metavar="DIR",
                        help="Resolve every FLAC in one folder in a single pass.")
    parser.add_argument("--write", action="store_true",
                        help="With --batch-resolve, write each resolved tracklist beside the FLAC.")
    action.add_argument("--build-tracklist", action="store_true", help="Write the tracklist for one mix.")
    action.add_argument("--save", action="store_true", help="Save the SMB source settings.")
    parser.add_argument("--json", action="store_true", help="Machine readable output.")
    parser.add_argument("--flac", help="Mix audio file (for --build-tracklist).")
    parser.add_argument("--output", help="Tracklist file to write.")
    parser.add_argument("--title", default="", help="Human readable mix title.")
    parser.add_argument("--source-wavs", default="", help="Semicolon separated source WAV names.")
    parser.add_argument("--date", default="", help="Conversion date shown in the header.")
    parser.add_argument("--history", help="Force a specific history file.")
    parser.add_argument("--history-dir", action="append", default=[], help="Extra local history folder.")
    parser.add_argument("--dest", help="Copy history files here instead of the cache.")
    parser.add_argument("--max-age", type=int, default=0, help="Skip --sync if it ran this recently.")
    parser.add_argument("--force", action="store_true", help="Ignore --max-age.")
    parser.add_argument("--host", help="SMB host or IP.")
    parser.add_argument("--share", help="SMB share name.")
    parser.add_argument("--user", help="SMB user name.")
    parser.add_argument("--history-remote-dir", "--smb-history-dir", dest="history_remote_dir",
                        help="History folder inside the share.")
    parser.add_argument("--smb-path", help="Full UNC path to the History folder.")
    parser.add_argument("--local-dir", help="Use a local History folder instead of SMB.")
    parser.add_argument("--home", help="Home directory to scan for --best / --detect instead of the current user.")
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    cfg = load_config()

    if args.best or (args.detect and args.home):
        # A --home scan must not also see this machine's mix archive.
        scan_cfg = {} if args.home else cfg
        dirs = discover_history_dirs(home=args.home or None, cfg=scan_cfg)
        if args.best:
            chosen = best_history_dir(dirs)
            if not chosen:
                return 3
            print(portable_dir(Path(chosen)))
            return 0
        for directory in dirs:
            count = _history_file_count(Path(directory))
            print("{}  ({} history file(s))".format(portable_dir(Path(directory)), count))
        return 0

    if args.save:
        updates: Dict[str, str] = {}
        host, share, subpath = "", "", ""
        if args.smb_path:
            host, share, subpath = split_unc_path(args.smb_path)
            if not host or not share:
                print("Could not read a host and share from: {}".format(args.smb_path), file=sys.stderr)
                return 2
        if args.host:
            parsed_host, parsed_share, parsed_sub = split_unc_path(args.host)
            if parsed_share:
                host = parsed_host
                share = parsed_share
                if parsed_sub:
                    subpath = parsed_sub
            else:
                host = args.host.strip().strip("/\\")
        if args.share:
            share = args.share.strip().strip("/\\")
        if args.history_remote_dir:
            subpath = args.history_remote_dir.strip().strip("/\\")
        if args.user is not None:
            updates["DJ_SMB_USER"] = args.user
        # The password arrives in the environment so it never appears in argv
        # (and therefore never in the process list).
        password = os.environ.get("MP_TRAKTOR_SMB_PASSWORD")
        if password is not None and password != "":
            updates["DJ_SMB_PASSWORD"] = password
        if host:
            updates["DJ_SMB_HOST"] = host
        if share:
            updates["DJ_SMB_SHARE"] = share
        if subpath:
            updates["DJ_SMB_HISTORY_DIR"] = subpath
        if args.local_dir is not None:
            updates["DJ_HISTORY_DIR"] = args.local_dir
        if not updates:
            print("Nothing to save.", file=sys.stderr)
            return 2
        try:
            target = save_config(updates)
        except ValueError as exc:
            print(str(exc), file=sys.stderr)
            return 2
        if args.json:
            print(json.dumps({"ok": True, "config": str(target)}, indent=2))
        else:
            print("Saved Traktor history settings to {}".format(target))
        return 0

    if args.status:
        state = status(cfg)
        if args.json:
            print(json.dumps(state, indent=2))
        else:
            _print_human_status(state)
        return 0

    if args.test:
        src = resolve_source(cfg)
        if not src.get("configured") and not args.local_dir:
            result = {"ok": False, "error": "No SMB host and share are configured."}
        else:
            names, backend, error = remote_list(src)
            result = {
                "ok": bool(names) and not error,
                "backend": backend,
                "host": src.get("host", ""),
                "share": src.get("share", ""),
                "subpath": src.get("subpath", ""),
                "count": len(names),
                "error": error,
            }
            if not names and not error:
                result["ok"] = True  # reachable, simply empty
        if args.json:
            print(json.dumps(result, indent=2))
        else:
            if result.get("ok"):
                print("Connected: {} history file(s) in {}".format(
                    result.get("count", 0), unc_path(src)))
            else:
                print("Connection failed: {}".format(result.get("error", "unknown error")))
        return 0 if result.get("ok") else 1

    if args.sync:
        result = sync(cfg, Path(args.dest) if args.dest else None, max_age=args.max_age, force=args.force)
        if args.json:
            print(json.dumps(result, indent=2))
        else:
            if result.get("error") and not result.get("remote_count"):
                print("History sync failed: {}".format(result["error"]))
            elif result.get("skipped_fresh"):
                print("History cache is up to date ({} file(s)).".format(result.get("present", 0)))
            else:
                print("History sync: {} copied, {} already local ({} on the share, {:.1f}s, {}).".format(
                    result.get("copied", 0), result.get("present", 0),
                    result.get("remote_count", 0), result.get("elapsed", 0.0),
                    result.get("backend", "none")))
                if result.get("error"):
                    print("  Note: {}".format(result["error"]))
        return 0 if result.get("ok") else 1

    if args.local_dirs:
        for directory in local_history_dirs(cfg):
            print(directory)
        return 0

    if args.detect:
        dirs = _detected_local_dirs(cfg)
        if args.json:
            payload = []
            for directory in dirs:
                count = len([p for p in Path(directory).glob("history_*.nml") if p.is_file()])
                payload.append({"dir": directory, "count": count})
            print(json.dumps(payload, indent=2))
        else:
            for directory in dirs:
                count = len([p for p in Path(directory).glob("history_*.nml") if p.is_file()])
                print("{}  ({} history file(s))".format(directory, count))
        return 0

    if args.find_history:
        result = find_history(
            args.find_history, cfg, extra_dirs=args.history_dir,
            force_path=args.history, mix_path=args.flac,
        )
        if args.json:
            print(json.dumps(result, indent=2))
        else:
            print(result.get("path", ""))
        return 0 if result.get("path") else 3

    if args.build_tracklist:
        if not args.flac:
            print("--build-tracklist needs --flac", file=sys.stderr)
            return 2
        flac = Path(args.flac)
        stem = flac.stem
        found = find_history(
            stem, cfg, extra_dirs=args.history_dir,
            force_path=args.history, mix_path=str(flac),
        )
        if not found.get("path"):
            if args.json:
                print(json.dumps(found, indent=2))
            else:
                print("NO_MATCH|{}".format(found.get("reason", "")))
            return 3
        tracks = parse_history(Path(found["path"]))
        if len(tracks) < 2:
            if args.json:
                print(json.dumps(found, indent=2))
            else:
                print("NO_MATCH|fewer than two tracks")
            return 3
        sources = [s for s in (args.source_wavs or "").split(";") if s.strip()]
        content = render_tracklist(
            title=args.title or stem.replace("_", " "),
            flac_name=flac.name,
            tracks=tracks,
            conversion_date=args.date,
            source_files=sources,
            history_name=found.get("name", ""),
        )
        if args.output:
            target = Path(args.output)
            target.parent.mkdir(parents=True, exist_ok=True)
            tmp = target.with_name(target.name + ".part")
            tmp.write_text(content, encoding="utf-8")
            os.replace(str(tmp), str(target))
        if args.json:
            print(json.dumps(found, indent=2))
        else:
            print("RESOLVED|{}|{}|{}".format(
                found.get("name", ""), len(tracks), found.get("confidence", "")))
        return 0

    if args.batch_resolve:
        folder = Path(args.batch_resolve)
        if not folder.is_dir():
            print("Not a folder: {}".format(folder), file=sys.stderr)
            return 2
        results = batch_resolve(
            folder, cfg, extra_dirs=args.history_dir,
            write=args.write, conversion_date=args.date,
        )
        if args.json:
            print(json.dumps(results, indent=2))
        else:
            for row in results:
                print("{}\t{}\t{}\t{}".format(
                    row["file"], row.get("path", ""),
                    row.get("tracks", 0), row.get("confidence", "")))
        return 0

    return 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
