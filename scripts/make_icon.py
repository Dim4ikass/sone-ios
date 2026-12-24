"""Draws the app icon: an "S" made of two sound waves on dark graphite.

Usage: python scripts/make_icon.py   (needs numpy and Pillow)
"""
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024
SCALE = 3  # supersampling

ROOT = Path(__file__).resolve().parent.parent
APP_ICON = ROOT / "Sone/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
REPO_ICON = ROOT / "assets/icon.png"


def arc(x, y, center, radius, half_width, start, sweep):
    """Coverage mask of a ring segment with round ends. Angles in degrees, y points down."""
    dx, dy = x - center[0], y - center[1]
    angle = (np.degrees(np.arctan2(dy, dx)) - start) % 360
    distance = np.where(angle <= sweep, np.abs(np.hypot(dx, dy) - radius), np.inf)
    for end in np.radians((start, start + sweep)):
        cap = np.hypot(dx - radius * np.cos(end), dy - radius * np.sin(end))
        distance = np.minimum(distance, cap)
    return np.clip(half_width - distance + 0.5, 0, 1)


def mix(base, color, mask):
    return base + (np.array(color, dtype=np.float32) - base) * mask[..., None]


def main():
    n = SIZE * SCALE
    axis = (np.arange(n, dtype=np.float32) + 0.5) / n
    x, y = np.meshgrid(axis, axis)

    # Graphite with soft light from the upper left.
    light = np.clip(1 - np.hypot(x - 0.22, y - 0.08) / 1.15, 0, 1) ** 1.6
    dark, bright = np.array([13, 14, 17], np.float32), np.array([58, 64, 74], np.float32)
    image = dark + (bright - dark) * light[..., None]

    px, py = x * n, y * n
    radius, half = 0.128 * n, 0.036 * n
    top, bottom = (0.5 * n, 0.5 * n - radius), (0.5 * n, 0.5 * n + radius)

    # The echo: the same waves further out, barely visible.
    for step, alpha in ((0.100, 0.20), (0.178, 0.09)):
        echo_half = half * 0.42
        image = mix(image, (200, 210, 224), alpha * arc(px, py, top, radius + step * n, echo_half, 178, 110))
        image = mix(image, (200, 210, 224), alpha * arc(px, py, bottom, radius + step * n, echo_half, -2, 110))

    # The letter: upper wave opens to the right, lower wave to the left.
    letter = np.maximum(
        arc(px, py, top, radius, half, 90, 235),
        arc(px, py, bottom, radius, half, -90, 235),
    )
    shade = np.clip((y - 0.2) / 0.6, 0, 1)[..., None]
    white = np.array([250, 251, 253], np.float32) * (1 - shade) + np.array([196, 204, 216], np.float32) * shade
    image = image + (white - image) * letter[..., None]

    # Averaged before rounding, with noise below one step of brightness. Without it the dark gradient
    # would show visible bands.
    image = image.reshape(SIZE, SCALE, SIZE, SCALE, 3).mean(axis=(1, 3))
    generator = np.random.default_rng(1)
    noise = generator.random((SIZE, SIZE, 1)) - generator.random((SIZE, SIZE, 1))
    result = Image.fromarray(np.clip(np.round(image + noise * 0.7), 0, 255).astype(np.uint8), "RGB")

    APP_ICON.parent.mkdir(parents=True, exist_ok=True)
    REPO_ICON.parent.mkdir(parents=True, exist_ok=True)
    result.save(APP_ICON, optimize=True)
    shutil.copyfile(APP_ICON, REPO_ICON)
    print(result.size, result.mode, APP_ICON.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
