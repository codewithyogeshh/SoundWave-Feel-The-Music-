"""Generate the SoundWave launcher icon (black glass tile, gold wave).

Run from the project root:
    python3 tool/generate_app_icon.py

The `.github/workflows/icons.yml` job runs this script and commits the PNGs,
so the repo holds the real icon files that the APK build uses.
"""

import math
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

MASTER = 1024
SS = 2048  # supersampled draw canvas

BAR_HEIGHTS = [0.060, 0.115, 0.180, 0.250, 0.400, 0.250, 0.180, 0.115, 0.060]
BAR_STEP = 0.088
BAR_WIDTH = 0.052
BAR_WIDTH_CENTER = 0.064
RING_RADIUS = 0.365
RING_WIDTH = 0.011
GOLD = (255, 190, 30)


def _gradient(size, top, bottom):
    img = Image.new("RGB", (1, size))
    px = img.load()
    for y in range(size):
        t = y / max(1, size - 1)
        px[0, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return img.resize((size, size))


def _rounded_mask(size, box, radius):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
    return mask


def _bar_gradient(size):
    stops = [
        (0.00, (255, 240, 180)),
        (0.18, (255, 214, 90)),
        (0.55, (255, 176, 10)),
        (1.00, (206, 112, 0)),
    ]
    img = Image.new("RGB", (1, size))
    px = img.load()
    for y in range(size):
        t = y / max(1, size - 1)
        for i in range(len(stops) - 1):
            a, ca = stops[i]
            b, cb = stops[i + 1]
            if a <= t <= b:
                f = (t - a) / max(1e-6, b - a)
                px[0, y] = tuple(
                    int(ca[k] + (cb[k] - ca[k]) * f) for k in range(3)
                )
                break
    return img.resize((size, size))


def _draw_ring(size, scale=1.0, offset=(0.5, 0.5)):
    """Gold ring with two bright lobes, drawn as short arcs."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx, cy = size * offset[0], size * offset[1]
    r = size * RING_RADIUS * scale
    w = max(1, int(size * RING_WIDTH * scale))
    steps = 360
    for i in range(steps):
        a0 = i * 360.0 / steps
        a1 = a0 + 360.0 / steps + 0.6
        theta = math.radians(a0)
        lobe1 = max(0.0, math.cos(theta + math.pi / 2))
        lobe2 = max(0.0, math.cos(theta - math.radians(150)))
        bright = 0.25 + 0.55 * (lobe1**2) + 0.55 * (lobe2**2)
        bright = min(1.0, bright)
        color = (
            int(120 + 135 * bright),
            int(80 + 135 * bright),
            int(15 + 90 * bright),
            int(105 + 150 * bright),
        )
        draw.arc(
            [cx - r, cy - r, cx + r, cy + r],
            start=a0,
            end=a1,
            fill=color,
            width=w,
        )
    return layer


def _draw_bars(size, scale=1.0, offset=(0.5, 0.5), glow=True):
    """Gold equalizer bars, with bloom."""
    bars = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx, cy = size * offset[0], size * offset[1]
    for i, h in enumerate(BAR_HEIGHTS):
        width = size * (BAR_WIDTH_CENTER if i == 4 else BAR_WIDTH) * scale
        height = size * h * scale
        x = cx + (i - 4) * size * BAR_STEP * scale
        top = cy - height / 2
        box = [x - width / 2, top, x + width / 2, top + height]
        radius = width / 2

        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
        grad = _bar_gradient(size).convert("RGBA")
        bar = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        bar.paste(grad, (0, 0), mask)
        bars = Image.alpha_composite(bars, bar)

        # Bright gloss on the top cap.
        gloss = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        gw = width * 0.55
        ImageDraw.Draw(gloss).ellipse(
            [x - gw / 2, top + width * 0.05, x + gw / 2, top + width * 0.55],
            fill=(255, 250, 225, 235),
        )
        bars = Image.alpha_composite(bars, gloss.filter(
            ImageFilter.GaussianBlur(size * 0.002)))

    if not glow:
        return bars

    bloom = bars.filter(ImageFilter.GaussianBlur(size * 0.018))
    wide = bars.filter(ImageFilter.GaussianBlur(size * 0.050))
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out = Image.alpha_composite(out, _tint(wide, 190))
    out = Image.alpha_composite(out, _tint(bloom, 245))
    out = Image.alpha_composite(out, bars)
    return out


def _tint(layer, alpha):
    r, g, b, a = layer.split()
    a = a.point(lambda v: int(v * alpha / 255))
    return Image.merge("RGBA", (r, g, b, a))


def _draw_tile(size):
    tile = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    m = size * 0.02
    box = [m, m, size - m, size - m]
    radius = size * 0.225

    mask = _rounded_mask(size, box, radius)

    base = _gradient(size, (16, 16, 16), (0, 0, 0)).convert("RGBA")
    tile.paste(base, (0, 0), mask)

    # Thin glass sheen along the top left edge only.
    sheen = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sheen)
    sd.arc(
        box,
        start=150,
        end=300,
        fill=(255, 255, 255, 90),
        width=max(2, int(size * 0.010)),
    )
    sheen = sheen.filter(ImageFilter.GaussianBlur(size * 0.012))
    tile = Image.alpha_composite(tile, _clip(sheen, mask))

    # Thin glass sheen along the bottom right edge.
    rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(rim).arc(
        box,
        start=-30,
        end=120,
        fill=(255, 255, 255, 120),
        width=max(2, int(size * 0.009)),
    )
    rim = rim.filter(ImageFilter.GaussianBlur(size * 0.010))
    tile = Image.alpha_composite(tile, _clip(rim, mask))

    # Gold edge light, stronger at the top right and lower left.
    edge = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ed = ImageDraw.Draw(edge)
    steps = 720
    for i in range(steps):
        a = i * 360.0 / steps
        theta = math.radians(a)
        bright = 0.30 + 0.70 * max(
            0.0, math.cos(theta - math.radians(-55))
        ) ** 2
        ed.arc(
            box,
            start=a - 1,
            end=a + 1,
            fill=(255, int(150 + 80 * bright), int(20 + 60 * bright),
                  int(70 + 120 * bright)),
            width=max(2, int(size * 0.006)),
        )
    edge = edge.filter(ImageFilter.GaussianBlur(size * 0.004))
    tile = Image.alpha_composite(tile, _clip(edge, mask))

    # Outer gold glow.
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(glow).rounded_rectangle(
        box, radius=radius, outline=(255, 170, 20, 150),
        width=max(2, int(size * 0.006)),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.018))
    out = Image.alpha_composite(glow, tile)
    return out


def _clip(layer, mask):
    out = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    out.paste(layer, (0, 0), mask)
    return out


def render_full(size):
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    canvas = Image.alpha_composite(canvas, _draw_tile(size))
    ring = _draw_ring(size)
    ring_glow = ring.filter(ImageFilter.GaussianBlur(size * 0.022))
    canvas = Image.alpha_composite(canvas, _tint(ring_glow, 230))
    canvas = Image.alpha_composite(canvas, ring)
    canvas = Image.alpha_composite(canvas, _draw_bars(size))
    return canvas


def render_foreground(size):
    """Adaptive foreground: ring and bars only, inside the safe zone."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    scale = 0.86
    ring = _draw_ring(size, scale)
    ring_glow = ring.filter(ImageFilter.GaussianBlur(size * 0.022))
    canvas = Image.alpha_composite(canvas, _tint(ring_glow, 170))
    canvas = Image.alpha_composite(canvas, ring)
    canvas = Image.alpha_composite(canvas, _draw_bars(size, scale))
    return canvas


def main():
    full = render_full(SS).resize((MASTER, MASTER), Image.LANCZOS)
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
    for folder, px in sizes.items():
        out = full.resize((px, px), Image.LANCZOS)
        folder_path = os.path.join(RES, folder)
        os.makedirs(folder_path, exist_ok=True)
        out.save(os.path.join(folder_path, "ic_launcher.png"), "PNG")

        round_mask = Image.new("L", (px, px), 0)
        ImageDraw.Draw(round_mask).ellipse([0, 0, px - 1, px - 1], fill=255)
        round_icon = Image.new("RGBA", (px, px), (0, 0, 0, 255))
        round_icon.paste(out, (0, 0), round_mask)
        round_icon.save(os.path.join(folder_path, "ic_launcher_round.png"), "PNG")

    fg_sizes = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, px in fg_sizes.items():
        fg = render_foreground(px * 4).resize((px, px), Image.LANCZOS)
        fg.save(os.path.join(RES, folder, "ic_launcher_foreground.png"), "PNG")

    print("icons written to", RES)


if __name__ == "__main__":
    main()
