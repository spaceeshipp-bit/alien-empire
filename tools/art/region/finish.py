"""Turns baked land pieces and place pictures into the game's files in client/art/region/.

python tools/art/region/finish.py <baked pieces> <place pictures> <vehicles.png> <world picture>
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter
from pieces import PIECES, TALL, WIDE

OUT = Path(__file__).resolve().parents[3] / "client/art/region"
PLACES = {"home": 768, "rival": 640, "guild": 640, "mine": 640, "nest": 448, "camp": 448, "gate": 448}


def noise(size: int, cells: int, octaves: int, rng) -> np.ndarray:
    """Soft noise that repeats, 0..1."""
    total = np.zeros((size, size))
    for o in range(octaves):
        n = cells * 2**o
        grid = rng.random((n, n))
        big = np.asarray(Image.fromarray(np.tile(grid, (3, 3)).astype(np.float32)).resize((size * 3, size * 3), Image.BICUBIC))
        total += big[size : 2 * size, size : 2 * size] * 0.5**o
    return (total - total.min()) / (total.max() - total.min())


def road(rng) -> Image.Image:
    """A dusty track, running left to right, that fades out at its sides."""
    wide, tall = 1024, 256
    n = noise(1024, 8, 8, rng)
    fine = noise(1024, 96, 3, rng)[:tall]
    a, b = n[:tall], n[400 : 400 + tall]
    y = np.abs(np.linspace(-1, 1, tall))[:, None] + (a - 0.5) * 0.55
    alpha = np.clip((0.92 - y) / 0.55, 0, 1) ** 1.2 * (0.55 + 0.45 * b)
    ruts = sum(np.exp(-(((np.linspace(-1, 1, tall)[:, None] - at + (n[300 : 300 + tall] - 0.5) * 0.06) / 0.045) ** 2)) for at in (-0.36, -0.13, 0.13, 0.36))
    light = 0.62 + 0.42 * b + 0.42 * fine - 0.40 * ruts * (0.35 + 0.65 * a)
    rgb = np.array([146, 120, 96])[None, None] * light[..., None]
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 235]).astype(np.uint8))


def main(baked: Path, places: Path, vehicles: Path, world: Path) -> None:
    rng = np.random.default_rng(8)
    for sub in ("land", "far", "places"):
        (OUT / sub).mkdir(parents=True, exist_ok=True)
    for name in PIECES:
        piece = Image.open(baked / f"{name}.png").convert("RGB")
        assert piece.size == (WIDE, TALL)
        piece = piece.filter(ImageFilter.UnsharpMask(1.4, 70, 1))
        piece.save(OUT / "land" / f"{name}.webp", quality=90, method=6)
        piece.resize((round(WIDE * 0.4), round(TALL * 0.4)), Image.LANCZOS).save(OUT / "far" / f"{name}.webp", quality=88, method=6)
    for name, size in PLACES.items():
        picture = Image.open(places / f"{name}.png").convert("RGBA")
        rgba = np.asarray(picture, float)
        alpha = np.clip((rgba[..., 3] - 24) / 215, 0, 1)
        # The ground each stands on fades out, so it lies in the land and not on it
        tall, wide = alpha.shape
        solid = Image.fromarray((alpha * 255).astype(np.uint8))
        soft = np.asarray(solid.filter(ImageFilter.GaussianBlur(wide * 0.022)), float) / 255
        yy = np.linspace(0, 1, tall)[:, None]
        low = np.clip((yy - 0.30) / 0.2, 0, 1)  # towers and spires above the ground keep sharp edges
        alpha *= 1 - low * (1 - np.clip((soft - 0.45) / 0.5, 0, 1))
        rgb = rgba[..., :3] * 0.92
        picture = Image.fromarray(np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8))
        picture.crop(picture.getbbox()).resize((size, round(size * picture.crop(picture.getbbox()).height / picture.crop(picture.getbbox()).width)), Image.LANCZOS).save(OUT / "places" / f"{name}.webp", quality=92, method=6, exact=False)
    Image.open(places / "horizon.png").convert("RGB").resize((2048, 878), Image.LANCZOS).crop((0, 0, 2048, 800)).save(OUT / "horizon.webp", quality=90, method=6)
    cars = np.asarray(Image.open(vehicles).convert("RGBA"), float)
    cars[:288, :, :3] *= 0.72  # battle-worn, not showroom
    Image.fromarray(cars.astype(np.uint8)).save(OUT / "vehicles.webp", quality=92, method=6)
    road(rng).save(OUT / "road.webp", quality=92, method=6)
    Image.fromarray((noise(256, 3, 6, rng) * 255).astype(np.uint8)).save(OUT / "mist.webp", quality=92, method=6)
    Image.open(world).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(OUT / "world.webp", quality=88, method=6)


if __name__ == "__main__":
    main(*(Path(p) for p in sys.argv[1:5]))
