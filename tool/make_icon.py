"""Generate launcher icons for 预算管家.

Teal rounded square + white yen glyph, drawn geometrically so it stays crisp
at 48 px. Outputs legacy mipmaps and adaptive-icon foreground layers.
"""

from __future__ import annotations

import os

from PIL import Image, ImageDraw

BG = (46, 125, 111, 255)   # #2E7D6F, same as the app seed colour
FG = (255, 255, 255, 255)
SS = 4                     # supersampling factor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")


def stroke(draw: ImageDraw.ImageDraw, p1, p2, width: int, colour) -> None:
    draw.line([p1, p2], fill=colour, width=width)
    r = width / 2
    for x, y in (p1, p2):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=colour)


def draw_yen(draw: ImageDraw.ImageDraw, size: int, scale: float, colour) -> None:
    cx = cy = size / 2
    h = scale * size
    w = max(1, round(0.055 * size))
    top = cy - h
    bottom = cy + h * 0.95
    joint = cy - h * 0.12

    stroke(draw, (cx - h * 0.92, top), (cx, joint), w, colour)
    stroke(draw, (cx + h * 0.92, top), (cx, joint), w, colour)
    stroke(draw, (cx, joint), (cx, bottom), w, colour)
    # Two cross bars, spaced far enough apart to stay separate at 48 px.
    for fy in (0.10, 0.52):
        y = cy + h * fy
        stroke(draw, (cx - h * 0.66, y), (cx + h * 0.66, y), w, colour)


def legacy_icon(size: int) -> Image.Image:
    canvas = size * SS
    img = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle(
        [0, 0, canvas - 1, canvas - 1],
        radius=int(canvas * 0.22),
        fill=BG,
    )
    draw_yen(draw, canvas, 0.235, FG)
    return img.resize((size, size), Image.LANCZOS)


def adaptive_foreground(size: int) -> Image.Image:
    canvas = size * SS
    img = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw_yen(draw, canvas, 0.215, FG)
    return img.resize((size, size), Image.LANCZOS)


LEGACY = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

FOREGROUND = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}


def main() -> None:
    for folder, size in LEGACY.items():
        path = os.path.join(RES, folder, "ic_launcher.png")
        legacy_icon(size).save(path)
        print(f"legacy  {path}  {size}px")

    for folder, size in FOREGROUND.items():
        path = os.path.join(RES, folder, "ic_launcher_foreground.png")
        adaptive_foreground(size).save(path)
        print(f"fg      {path}  {size}px")

    preview = os.path.join(ROOT, "screens", "icon_preview.png")
    os.makedirs(os.path.dirname(preview), exist_ok=True)
    square = Image.new("RGBA", (1024, 1024), BG)
    draw = ImageDraw.Draw(square)
    draw_yen(draw, 1024, 0.215, FG)
    square.save(preview)
    print(f"preview {preview}")


if __name__ == "__main__":
    main()
