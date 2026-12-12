#!/usr/bin/env python3
"""Build the MP Mix Manager icon from the Sensorium Interface artwork.

``assets/MP_Mix_Manager_Icon_Sensorium.PNG`` is the drawing. Windows shortcuts,
the tray, and the installer need a real .ico, and every desktop entry still
resolves the historical name ``mp_liquid_glass_icon``. This writes both.
"""

from __future__ import annotations

import base64
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
SOURCE_NAMES = (
    "MP_Mix_Manager_Icon_Sensorium.PNG",
    "MP_Mix_Manager_Icon_Sensorium.png",
)
ICO_SIZES = (16, 24, 32, 48, 64, 128, 256)
SHARED_PNG = ASSETS / "mp_liquid_glass_icon.png"
SHARED_SVG = ASSETS / "mp_liquid_glass_icon.svg"
SHARED_ICO = ASSETS / "mp_liquid_glass_icon.ico"
SENSORIUM_ICO = ASSETS / "MP_Mix_Manager_Icon_Sensorium.ico"
WINDOWS_ICO = ASSETS / "MP_Mix_Manager_Windows_Icon.ico"
# Historical name still present in older installs and the reward helper.
# It must not keep the pre-Sensorium Interface drawing just because the PNG/SVG beside
# it are the Aurora artwork.
AURORA_ICO = ASSETS / "dreamworld_aurora.ico"


def source_path() -> Path:
    for name in SOURCE_NAMES:
        candidate = ASSETS / name
        if candidate.is_file():
            return candidate
    raise SystemExit("assets/MP_Mix_Manager_Icon_Sensorium.PNG is missing")


def square_image(source: Image.Image) -> Image.Image:
    """Centre the artwork on a square canvas so the icon is not stretched."""
    image = source.convert("RGBA")
    side = max(image.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    x = (side - image.size[0]) // 2
    y = (side - image.size[1]) // 2
    canvas.paste(image, (x, y), image)
    return canvas


def shared_png(source: Image.Image) -> Image.Image:
    return square_image(source).resize((512, 512), Image.Resampling.LANCZOS)


def write_svg(png: Image.Image, dest: Path) -> None:
    buffer = Path(dest).with_suffix(".png.tmp")
    png.save(buffer, format="PNG", optimize=True)
    try:
        encoded = base64.b64encode(buffer.read_bytes()).decode("ascii")
    finally:
        buffer.unlink(missing_ok=True)
    dest.write_text(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 512 512\" "
        "width=\"512\" height=\"512\">\n"
        "  <title>MP Mix Manager Sensorium Interface</title>\n"
        f"  <image width=\"512\" height=\"512\" href=\"data:image/png;base64,{encoded}\"/>\n"
        "</svg>\n",
        encoding="utf-8",
    )


def write_icons() -> None:
    source = Image.open(source_path())
    png = shared_png(source)
    png.save(SHARED_PNG, format="PNG", optimize=True)
    png.save(
        SENSORIUM_ICO,
        format="ICO",
        sizes=[(size, size) for size in ICO_SIZES],
    )
    data = SENSORIUM_ICO.read_bytes()
    SHARED_ICO.write_bytes(data)
    WINDOWS_ICO.write_bytes(data)
    AURORA_ICO.write_bytes(data)
    write_svg(png, SHARED_SVG)
    print(f"source : {source_path().name} {source.size[0]}x{source.size[1]}")
    print(f"png    : {SHARED_PNG.name} 512x512")
    print(
        "ico    : "
        + ", ".join(
            path.name
            for path in (SENSORIUM_ICO, SHARED_ICO, WINDOWS_ICO, AURORA_ICO)
        )
    )


if __name__ == "__main__":
    write_icons()
