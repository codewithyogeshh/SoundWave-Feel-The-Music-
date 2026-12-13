"""Generate the SoundWave launcher icon (gold tile, black wave bars).

Run from the project root:
    python3 tool/generate_app_icon.py

It writes the Android mipmaps, the adaptive foreground, and the master asset.
"""

import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

MASTER = 1024
SS = 3072  # supersampled draw canvas

GOLD = (255, 212, 0)
BLACK = (0, 0, 0)

TILE_RADIUS = 0.090  # corner radius of the gold tile, fraction of the side
BAR_GAP = 0.030  # gap between two bars, fraction of the side
BAR_EDGE = 0.950  # total width of the bar group, fraction of the side

# Half the design, from the centre bar outwards: (width, height) as fractions
# of the side. The left side mirrors the same values.
BAR_HALF = [
    (0.115, 0.709),
    (0.115, 0.446),
    (0.096, 0.310),
    (0.060, 0.175),
    (0.044, 0.092),
]


def _layout():
    """Return 9 (centre_x, width, height) tuples, in fractions of the side."""
    half = []
    offset = 0.0
    prev_half = 0.0
    for index, (width, height) in enumerate(BAR_HALF):
        if index:
            offset += prev_half + BAR_GAP + width / 2
        half.append((offset, width, height))
        prev_half = width / 2
    span = 2 * (half[-1][0] + half[-1][1] / 2)
    scale = BAR_EDGE / span
    bars = []
    for cx, width, height in reversed(half[1:]):
        bars.append((-cx * scale, width * scale, height * scale))
    for cx, width, height in half:
        bars.append((cx * scale, width * scale, height * scale))
    return bars


BARS = _layout()


def _tile_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=radius, fill=255
    )
    return mask


def _draw_bars(size, scale=1.0):
    """Black bars, centred, scaled around the middle of the canvas."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx0 = cy0 = size / 2
    for cx, width, height in BARS:
        w = width * size * scale
        h = height * size * scale
        x = cx0 + cx * size * scale
        top = cy0 - h / 2
        draw.rounded_rectangle(
            [x - w / 2, top, x + w / 2, top + h],
            radius=w / 2,
            fill=BLACK + (255,),
        )
    return layer


def render_tile(size, round_shape=False):
    """Gold tile with black bars, transparent outside the tile."""
    if round_shape:
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, size - 1, size - 1], fill=255)
    else:
        mask = _tile_mask(size, size * TILE_RADIUS)
    tile = Image.new("RGBA", (size, size), GOLD + (255,))
    tile = Image.alpha_composite(tile, _draw_bars(size))
    tile.putalpha(mask)
    return tile


def render_master(size):
    """Store art: the gold tile on black, like the brand image."""
    canvas = Image.new("RGBA", (size, size), BLACK + (255,))
    return Image.alpha_composite(canvas, render_tile(size))


def render_foreground(size):
    """Adaptive foreground: bars only, inside the 66% safe zone."""
    return _draw_bars(size, scale=0.60 / BAR_EDGE)


def main():
    full = render_master(SS).resize((MASTER, MASTER), Image.LANCZOS)
    os.makedirs(os.path.join(ROOT, "assets", "icon"), exist_ok=True)
    master_path = os.path.join(ROOT, "assets", "icon", "app_icon.png")
    full.save(master_path, "PNG")
    print("wrote", master_path)

    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    big_tile = render_tile(SS)
    big_round = render_tile(SS, round_shape=True)
    big_fg = render_foreground(SS)
    for folder, px in sizes.items():
        tile = big_tile.resize((px, px), Image.LANCZOS)
        round_icon = big_round.resize((px, px), Image.LANCZOS)
        folder_path = os.path.join(RES, folder)
        os.makedirs(folder_path, exist_ok=True)
        tile.save(os.path.join(folder_path, "ic_launcher.png"), "PNG")
        round_icon.save(os.path.join(folder_path, "ic_launcher_round.png"), "PNG")

    fg_sizes = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, px in fg_sizes.items():
        fg = big_fg.resize((px, px), Image.LANCZOS)
        fg.save(os.path.join(RES, folder, "ic_launcher_foreground.png"), "PNG")

    # A preview of the foreground on the gold background, for quick checks.
    preview_size = 432
    preview = Image.new("RGBA", (preview_size, preview_size), GOLD + (255,))
    preview = Image.alpha_composite(
        preview, big_fg.resize((preview_size, preview_size), Image.LANCZOS)
    )
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    preview.save(os.path.join(ROOT, "build", "icon_foreground_preview.png"), "PNG")

    print("icons written to", RES)


if __name__ == "__main__":
    main()
