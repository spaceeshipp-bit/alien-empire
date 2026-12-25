"""Turns the AI-made pictures (prompts.json), the rendered vehicles and the shot of the whole world (world.gd) into the game's files in client/art/region/.

python tools/art/region/finish.py <folder of pictures> <vehicles.png> <world picture>
"""

import sys
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parents[3] / "client/art/region"
# About one and a half times as wide as each is ever drawn on a 720 px screen
PLACES = {"camp": 304, "stray": 240}
GAP = 16  # between pictures on the sheet, so that small versions of it don't run together


def noise(size: int, cells: int, octaves: int, rng) -> np.ndarray:
    """Soft noise that repeats, 0..1."""
    total = np.zeros((size, size))
    for o in range(octaves):
        n = cells * 2**o
        grid = rng.random((n, n))
        big = np.asarray(Image.fromarray(np.tile(grid, (3, 3)).astype(np.float32)).resize((size * 3, size * 3), Image.BICUBIC))
        total += big[size : 2 * size, size : 2 * size] * 0.5**o
    return (total - total.min()) / (total.max() - total.min())


def repeats(picture: Image.Image, size: int, keep: float) -> Image.Image:
    """Evens out the light of a texture and makes it repeat without a seam, by fading in its own other half at the edges."""
    a = np.asarray(picture.convert("RGB").resize((size, size), Image.LANCZOS), float)
    soft = np.asarray(Image.fromarray(a.astype(np.uint8)).filter(ImageFilter.GaussianBlur(size / 7)), float)
    a = a - (soft - a.mean((0, 1))) * keep
    t = np.minimum(np.arange(size), size - 1 - np.arange(size)) / (size * 0.13)
    t = np.clip(t, 0, 1)
    t = t * t * (3 - 2 * t)
    a = a * t[None, :, None] + np.roll(a, size // 2, 1) * (1 - t[None, :, None])
    a = a * t[:, None, None] + np.roll(a, size // 2, 0) * (1 - t[:, None, None])
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def from_orbit(shot: Image.Image, rng) -> Image.Image:
    """The whole world: stronger light and shade than up close, glowing canyons, and night around it."""
    side = 1024
    a = np.asarray(shot.resize((side, side), Image.LANCZOS), float) / 255
    y, x = np.mgrid[0:side, 0:side] / (side / 2) - 1
    away = np.hypot(x, y)
    deep = np.clip((a[..., 2] - a[..., 1] * 1.6 - 0.05) / 0.12, 0, 1)
    rock = a * (1 - deep[..., None])
    solid = np.asarray(Image.fromarray(((1 - deep) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), float) / 255
    land = (1 - deep) * (away < 1)
    rise = np.asarray(Image.fromarray((np.tanh(rock.mean(2) * 6) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)), float) / 255
    slope = np.roll(rise, 2, (0, 1)) - np.roll(rise, -2, (0, 1))
    broad = noise(side, 5, 4, rng)
    light = (0.45 + 1.1 * broad) * np.clip(1 - slope * 1.1, 0.45, 1.6) * (1.1 - 0.4 * x - 0.3 * y) * (0.35 + 0.65 * solid)
    warm = np.array([1.12, 1.0, 0.90]) * broad[..., None] + np.array([0.90, 0.96, 1.10]) * (1 - broad[..., None])
    out = rock * 1.05 * light[..., None] * warm
    glow = deep * np.clip((0.965 - away) / 0.03, 0, 1)

    def spread(r: float) -> np.ndarray:
        return np.asarray(Image.fromarray((glow * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), float)[..., None] / 255

    # Darkest at the rims, brightest where a canyon is wide; a little of it lights the land around
    out += np.array([0.36, 0.17, 0.66]) * glow[..., None] * np.clip(spread(5) - 0.35, 0, 1) * (0.7 + 0.8 * broad[..., None])
    out += np.array([0.16, 0.07, 0.30]) * (spread(9) * 0.5 + spread(28) * 0.45)
    rim = np.exp(-(((away - 0.97) / 0.045) ** 2)) * (1 - land)
    out = np.where((land + glow)[..., None] > 0.02, out, 0) + np.array([0.09, 0.07, 0.15]) * rim[..., None] + np.array([0.010, 0.014, 0.024])
    return Image.fromarray((out.clip(0, 1) ** 0.95 * 255).astype(np.uint8))


def sheet(pictures: dict[str, Image.Image]) -> None:
    """The places that are pictures, in one, so any number of them is one draw call, and where each is on it."""
    side = 576
    tops = np.zeros(side, int)  # how far down each column is taken
    spots = {}
    for name in sorted(pictures, key=lambda n: -pictures[n].height):
        w, h = pictures[name].width + GAP, pictures[name].height + GAP
        x = min(range(0, side - w + 1, 8), key=lambda at: (tops[at:at + w].max(), at))
        y = int(tops[x:x + w].max())
        tops[x:x + w] = y + h
        spots[name] = [x, y, w - GAP, h - GAP]
    out = Image.new("RGBA", (side, -(-int(tops.max()) // 16) * 16))
    for name, (x, y, _w, _h) in spots.items():
        out.paste(pictures[name], (x, y))
    out.save(OUT / "places.webp", quality=92, method=6)
    (OUT / "places.json").write_text(json.dumps(spots, indent=1) + "\n", encoding="utf-8")


def cut_out(places: Path) -> dict[str, Image.Image]:
    pictures = {}
    for name, size in PLACES.items():
        picture = Image.open(places / f"{name}.png").convert("RGBA")
        rgba = np.array(picture, float)
        if name == "stray":  # its dust came out icy
            r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
            icy = (np.clip((np.minimum(g, b) - r - 2) / 14, 0, 1) * (b <= g + 25))[..., None]
            rgba[..., :3] = rgba[..., :3] * (1 - icy) + rgba[..., :3].mean(2, keepdims=True) * (0.62, 0.56, 0.5) * icy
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
        pictures[name] = picture.crop(picture.getbbox()).resize((size, round(size * picture.crop(picture.getbbox()).height / picture.crop(picture.getbbox()).width)), Image.LANCZOS)
    return pictures


def shine(cars: np.ndarray) -> np.ndarray:
    """Rendered machines, 96 pixels a cell, with grain and a faint halo around their lamps."""
    cars = cars.copy()
    steel = cars[..., :3]
    lit = np.clip((np.minimum(steel[..., 1], steel[..., 2]) - steel[..., 0]) / 255 * 4 - 0.3, 0, 1)
    mask = Image.fromarray((lit * 255).astype(np.uint8))
    core, halo = (np.asarray(mask.filter(ImageFilter.GaussianBlur(r)), float)[..., None] / 255 for r in (0.8, 2.2))
    grain = np.random.default_rng(3).normal(1.0, 0.04, lit.shape)[..., None]
    lit = lit[..., None]
    cyan = np.array([0.0, 1.0, 1.0]) * 255
    cars[..., :3] = (steel * grain * (1 - lit) + cyan * (lit * (0.7 + 0.3 * core) + (1 - lit) * halo * 0.3)).clip(0, 255)
    # A shadow fades before its cell ends
    y, x = np.mgrid[:lit.shape[0], :lit.shape[1]] % 96
    edge = np.clip((np.minimum.reduce([x, y, 95 - x, 95 - y]) - 1) / 16, 0, 1)
    shadow = cars[..., :3].max(axis=2) < 26
    cars[..., 3] *= np.where(shadow & (cars[..., 3] < 235), edge, 1.0)
    return cars


def armies(vehicles: Image.Image, beast: Image.Image) -> Image.Image:
    """The rendered vehicles, and the Chorus beast in the last row."""
    cars = np.asarray(vehicles.convert("RGBA"), float).copy()
    cars[:-96] = shine(cars[:-96])
    out = Image.fromarray(cars.astype(np.uint8))
    out.paste(beast.resize((192, 96), Image.LANCZOS), (96, out.height - 96))
    return out


def main(places: Path, vehicles: Path, world: Path) -> None:
    rng = np.random.default_rng(8)
    (OUT / "places").mkdir(parents=True, exist_ok=True)
    for name in ("ground", "cliff"):
        repeats(Image.open(places / f"{name}.png"), 1024, 0.85).save(OUT / f"{name}.webp", quality=92, method=6)
    for name in ("war", "ward"):
        Image.open(places / f"{name}.png").convert("RGBA").resize((576, 768), Image.LANCZOS).save(OUT / "places" / f"{name}.webp", quality=92, method=6)
    Image.open(places / "rocks.png").convert("RGBA").save(OUT / "rocks.webp", quality=92, method=6)
    sheet(cut_out(places))
    Image.open(places / "sky.png").convert("RGB").resize((1536, 658), Image.LANCZOS).save(OUT / "sky.webp", quality=90, method=6)
    beast = np.asarray(Image.open(places / "swarm.png").convert("RGB"), float)  # it came on white
    clear = np.clip((beast.min(axis=2) - 150) / 90, 0, 1)
    beast = np.dstack([beast * (1 - clear[..., None] * 0.6), (1 - clear) * 255]).clip(0, 255).astype(np.uint8)
    armies(Image.open(vehicles), Image.fromarray(beast[205:770, 0:1024])).save(OUT / "vehicles.webp", quality=94, method=6)
    Image.fromarray((noise(256, 3, 6, rng) * 255).astype(np.uint8)).save(OUT / "mist.webp", quality=92, method=6)
    from_orbit(Image.open(world).convert("RGB"), rng).save(OUT / "world.webp", quality=88, method=6)


if __name__ == "__main__":
    main(*(Path(p) for p in sys.argv[1:4]))
