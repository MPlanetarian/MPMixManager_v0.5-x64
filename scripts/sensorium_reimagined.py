#!/usr/bin/env python3
"""MPlanetarians Sensorium Interface [Dreamworlds Reimagined].

The resting colours are the pearl paper and charcoal ink of the Sensorium Interface
cover, so the theme is readable the moment it is selected. After that the
pane and the ink walk the cover's own colours, one stop at a time, slowly
enough to read. Every stop keeps the ink on the opposite side of the pane.

The equaliser and the glass accents use the same walk. Their colour clock is
the clock, not the loudness of the music.
"""

from __future__ import annotations

import argparse
import os
import shutil
import sys
import time
from pathlib import Path

THEME_ID = "sensorium_reimagined"
THEME_NAME = "MPlanetarians Sensorium Interface [Dreamworlds Reimagined] (New Theme)"
EQ_STYLE = "sensorium_reimagined_eq"
CREDIT = "FREE Bonus Art Item — Designed by MPlanetarian (Dreamworlds Productions)"
HOLD_SECONDS = 48

# (name, background, ink). Slot 0 is what the theme paints before it moves.
STOPS = (
    ("Pearl Paper", (244, 232, 220), (36, 18, 16)),
    ("Rose Quartz", (236, 176, 198), (48, 12, 28)),
    ("Chartreuse Field", (214, 228, 86), (28, 36, 8)),
    ("Cyan Glass", (150, 220, 228), (8, 32, 40)),
    ("Deep Azure", (22, 42, 110), (244, 236, 228)),
    ("Tangerine", (230, 128, 36), (40, 16, 4)),
    ("Hot Magenta", (186, 36, 118), (255, 240, 246)),
    ("Lime Leaf", (118, 196, 64), (16, 32, 8)),
)

# Bright accents for the glass chrome. They stay light so dark ink still reads
# on the still-water pane while the colour slowly changes.
ACCENTS = (
    ((255, 122, 24), (200, 255, 61), (0, 210, 220)),
    ((240, 80, 160), (255, 196, 72), (120, 220, 255)),
    ((200, 255, 61), (255, 210, 40), (80, 220, 90)),
    ((0, 210, 220), (160, 240, 255), (255, 122, 24)),
    ((120, 170, 255), (200, 255, 61), (255, 180, 220)),
    ((255, 150, 40), (255, 220, 80), (255, 80, 140)),
    ((255, 80, 170), (255, 200, 80), (80, 220, 255)),
    ((140, 230, 70), (255, 210, 40), (0, 210, 220)),
)

ART_NAMES = (
    "MP_Mix_Manager_Icon_Sensorium.PNG",
    "MP_Mix_Manager_Icon_Sensorium.png",
)


def art_path(root: Path | None = None) -> Path:
    base = Path(root) if root else Path(__file__).resolve().parent.parent
    assets = base / "assets"
    for name in ART_NAMES:
        candidate = assets / name
        if candidate.is_file():
            return candidate
    return assets / ART_NAMES[0]


def slot_at(now: float, epoch: float | None = None) -> int:
    """Stop index. The first HOLD_SECONDS after the theme is chosen stay on pearl."""
    start = now if epoch is None else epoch
    elapsed = max(0.0, float(now) - float(start))
    return int(elapsed // HOLD_SECONDS) % len(STOPS)


def glass_accents(now: float, epoch: float | None = None):
    return ACCENTS[slot_at(now, epoch)]


def contrast_ratio(bg, ink) -> float:
    def channel(value: int) -> float:
        c = value / 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    def luma(rgb) -> float:
        r, g, b = (channel(int(c)) for c in rgb)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b

    light, dark = sorted((luma(bg), luma(ink)), reverse=True)
    return (light + 0.05) / (dark + 0.05)


def _epoch_path() -> Path:
    return Path.home() / ".config" / "mix-manager" / "sensorium_epoch"


def read_epoch(now: float | None = None) -> float:
    """The moment this theme started walking its stops.

    The clock has to survive the process that reads it. The Liquid Player,
    MP Gui and the CLI manager are separate processes; if a missing file was
    allowed to mean "now", every call reset the stop to Pearl Paper and the
    colour never moved. Persist the first value once, atomically, and let
    every window read the same clock.
    """
    path = _epoch_path()
    try:
        return float(path.read_text(encoding="utf-8").strip())
    except (OSError, ValueError):
        pass
    value = time.time() if now is None else float(now)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(str(path), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(f"{value:.6f}\n")
        except Exception:
            try:
                os.close(fd)
            except OSError:
                pass
        return value
    except FileExistsError:
        # Another window won the race; use the clock it published.
        try:
            return float(path.read_text(encoding="utf-8").strip())
        except (OSError, ValueError):
            return value
    except OSError:
        return value


def apply_wallpaper(root: Path | None = None, dry_run: bool = False) -> str:
    """Put the Sensorium Interface cover on the desktop, fitted, not stretched."""
    source = art_path(root)
    if not source.is_file():
        raise SystemExit(f"Sensorium Interface artwork was not found: {source}")
    dest_dir = Path.home() / ".config" / "mix-manager"
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = dest_dir / "sensorium_wallpaper.png"
    if not dry_run:
        shutil.copy2(source, dest)
    if dry_run:
        return str(dest)
    if sys.platform == "win32":
        _windows_wallpaper(dest)
    elif sys.platform == "darwin":
        _mac_wallpaper(dest)
    else:
        _linux_wallpaper(dest)
    return str(dest)


def _windows_wallpaper(path: Path) -> None:
    import ctypes
    import winreg

    with winreg.OpenKey(
        winreg.HKEY_CURRENT_USER, r"Control Panel\Desktop", 0, winreg.KEY_SET_VALUE
    ) as key:
        # 6 is Fit: the whole picture stays in frame and is not stretched.
        winreg.SetValueEx(key, "WallpaperStyle", 0, winreg.REG_SZ, "6")
        winreg.SetValueEx(key, "TileWallpaper", 0, winreg.REG_SZ, "0")
    SPIF_UPDATEINIFILE = 0x01
    SPIF_SENDCHANGE = 0x02
    ok = ctypes.windll.user32.SystemParametersInfoW(20, 0, str(path), SPIF_UPDATEINIFILE | SPIF_SENDCHANGE)
    if not ok:
        raise SystemExit("Windows did not accept the Sensorium Interface wallpaper")


def _mac_wallpaper(path: Path) -> None:
    import subprocess

    script = f'tell application "System Events" to tell every desktop to set picture to "{path}"'
    subprocess.run(["osascript", "-e", script], check=True)


def _linux_wallpaper(path: Path) -> None:
    import subprocess

    uri = path.resolve().as_uri()
    commands = [
        ["gsettings", "set", "org.gnome.desktop.background", "picture-uri", uri],
        ["gsettings", "set", "org.gnome.desktop.background", "picture-uri-dark", uri],
        ["gsettings", "set", "org.gnome.desktop.background", "picture-options", "scaled"],
    ]
    ran = False
    for cmd in commands:
        try:
            subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            ran = True
        except (OSError, subprocess.CalledProcessError):
            continue
    if not ran:
        raise SystemExit("No desktop wallpaper tool was available")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=THEME_NAME)
    parser.add_argument("--wallpaper", action="store_true")
    parser.add_argument("--root", default="")
    args = parser.parse_args(argv)
    if args.wallpaper:
        root = Path(args.root) if args.root else None
        print(apply_wallpaper(root))
        print(CREDIT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
