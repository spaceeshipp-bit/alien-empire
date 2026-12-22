"""Shapes one piece of land: its heights and colors on a grid, with enough land around it for shadows."""

import zlib

import numpy as np
from pieces import PIECES, SIZE
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

STEP = 2.0
BESIDE, BEHIND, AHEAD = 320, 720, 320  # land shaped around a piece: a ravine's floor shows far in front of where it is
MIDDLE = SIZE / 2
AXIS_X = np.arange(-BESIDE, SIZE + BESIDE, STEP, dtype=np.float32)
AXIS_Y = np.arange(-BEHIND, SIZE + AHEAD, STEP, dtype=np.float32)
X, Y = np.meshgrid(AXIS_X, AXIS_Y)


def smooth(lo: float, hi: float, v: np.ndarray) -> np.ndarray:
    t = np.clip((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


class Field:
    """Random hills. A shared one repeats every SIZE, so all pieces' edges agree."""

    def __init__(self, seed: int, shared: bool):
        self.rng, self.shared = np.random.default_rng(seed), shared

    def noise(self, size: float, octaves: int = 4, gain: float = 0.5, ridged: bool = False) -> np.ndarray:
        total, weight, amount = np.zeros(X.shape, np.float32), 0.0, 1.0
        for _ in range(octaves):
            n = max(1, round(SIZE / max(size, STEP * 1.5)))
            cell = SIZE / n
            count = n if self.shared else n * 3
            grid = self.rng.standard_normal((count, count)).astype(np.float32)
            rows = map_coordinates(grid, np.meshgrid((AXIS_Y + SIZE) / cell, np.arange(count), indexing="ij"), order=3, mode="grid-wrap", output=np.float32)
            layer = map_coordinates(rows, np.meshgrid(np.arange(len(AXIS_Y)), (AXIS_X + SIZE) / cell, indexing="ij"), order=3, mode="grid-wrap", output=np.float32) * 0.8
            total += amount * (1.0 - np.minimum(np.abs(layer) * 1.6, 1.0) if ridged else layer)
            weight += amount
            amount *= gain
            size *= 0.5
        return total / weight

    def blocks(self, size: float, wx: np.ndarray, wy: np.ndarray) -> tuple:
        """Breaks the land into blocks: where each is, whose spot is whose, how far from the block's edge, and a number for each."""
        n = round(SIZE / size)
        size = SIZE / n
        at = np.arange(n) * size + size / 2
        gx, gy = np.meshgrid(at, at)
        gx = gx + self.rng.uniform(-0.46, 0.46, gx.shape) * size
        gy = gy + self.rng.uniform(-0.46, 0.46, gy.shape) * size
        value = self.rng.uniform(-1, 1, gx.shape).astype(np.float32)
        seeds, values = [], []
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                seeds.append(np.stack([gx.ravel() + i * SIZE, gy.ravel() + j * SIZE], 1))
                values.append(value.ravel())
        seeds, values = np.concatenate(seeds), np.concatenate(values)
        d, i = cKDTree(seeds).query(np.stack([(X + wx * 0.2).ravel(), (Y + wy * 0.2).ravel()], 1), k=2, workers=-1)
        return seeds, i[:, 0].reshape(X.shape), (d[:, 1] - d[:, 0]).reshape(X.shape).astype(np.float32), values


def curve(points: list, step: float = 6.0) -> np.ndarray:
    out, padded = [], [points[0], *points, points[-1]]
    for i in range(1, len(padded) - 2):
        a, b, c, d = (np.array(p, float) for p in padded[i - 1 : i + 3])
        n = max(2, int(np.hypot(*(c - b)) / step))
        for k in range(n):
            t = k / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3))
    return np.array([*out, points[-1]])


def ravine_lines(sides: str, rng: np.random.Generator, bridge: bool) -> list:
    ends = {"n": (MIDDLE, 0), "s": (MIDDLE, SIZE), "w": (0, MIDDLE), "e": (SIZE, MIDDLE)}
    way = {"n": (0, -1), "s": (0, 1), "w": (-1, 0), "e": (1, 0)}
    hub = np.array([MIDDLE, MIDDLE]) + (0 if bridge else rng.uniform(-110, 110, 2))
    lines = []
    for side in sides:
        end, out = np.array(ends[side]), np.array(way[side])
        across = np.array([out[1], out[0]])
        inner = end - out * 150
        middle = (inner + hub) / 2 + across * rng.uniform(-90, 90) * (0.4 if bridge else 1)
        lines.append(curve([tuple(end + out * 1000), tuple(end + out * 60), tuple(inner), tuple(middle), tuple(hub)]))
    return lines


def shape(name: str) -> tuple:
    """Returns (height, color) for a piece. Color's fourth part is how deep into the abyss the spot lies."""
    plan = PIECES[name]
    own_rng = np.random.default_rng(zlib.crc32(name.encode()))
    all_of_them, own = Field(7, True), Field(zlib.crc32(name.encode()) + 1, False)
    from_edge = np.minimum(np.minimum(X, SIZE - X), np.minimum(Y, SIZE - Y))
    inside = smooth(40, 250, from_edge)  # 0 on the shared plain at the edges, 1 where the piece is its own

    def both(*args, **kwargs) -> np.ndarray:
        shared, mine = all_of_them.noise(*args, **kwargs), own.noise(*args, **kwargs)
        # Mixing two noises flattens them, so this keeps their strength.
        return (shared * (1 - inside) + mine * inside) / np.sqrt((1 - inside) ** 2 + inside**2)

    warp_x, warp_y = both(260, 4) * 85, both(260, 4) * 85
    big_at, big, big_edge, big_value = all_of_them.blocks(68, warp_x, warp_y)
    small_at, small, small_edge, small_value = all_of_them.blocks(27, warp_x, warp_y)
    big_value, small_value = big_value[big], small_value

    hills = both(600, 3) * 26 + both(210, 3) * 9
    height = hills
    level = plan.get("shelf", 0.15)
    shelf = both(420, 3) + both(70, 3) * 0.1 + big_value * 0.07 + small_value[small] * 0.03 - 0.75 + level * 0.9 - (1 - inside) * 1.6
    height = height + sum(smooth(cut - 0.015, cut + 0.015, shelf) * tall for cut, tall in ((0.0, 60), (0.28, 65), (0.55, 70)))

    for x, y, reach, tall in plan.get("ridges", []):
        d = np.hypot(X + warp_x - x, (Y + warp_y - y) * 0.85)
        crest = own.noise(240, 7, 0.55, ridged=True)
        crest = np.clip((crest - 0.35) / 0.5, 0, 1.2)
        rise = np.clip(1 - d / (reach * 1.2), 0, 1)
        height += tall * (rise * 0.35 + rise**0.8 * 0.95 * crest**1.4) * inside

    stony = smooth(0.62 - plan.get("stony", 0.4) * 0.9, 1.0 - plan.get("stony", 0.4) * 0.8, both(330, 3) * 0.5 + 0.5) * (0.35 + 0.65 * inside)
    broken = smooth(-0.1, 0.5, both(95, 3))  # cracks come and go
    height += stony * (big_value * 7 + broken * (small_value[small] * 4 - (1 - smooth(0.5, 3.5, big_edge)) * 4.5 - (1 - smooth(0.3, 2.0, small_edge)) * 1.5))
    height += both(75, 6, 0.62) * 9.0 + both(230, 5, 0.6, True) * 16 * (1 - 0.6 * stony)
    # Boulders and gravel, in drifts
    drift = smooth(0.0, 0.7, both(170, 3))
    _, tiny, tiny_edge, tiny_value = all_of_them.blocks(13, warp_x * 0, warp_y * 0)
    height += drift * smooth(0.55, 1.0, small_value[small]) * smooth(1.0, 7.0, small_edge) * 13
    height += (0.3 + 0.7 * drift) * smooth(0.45, 1.0, tiny_value[tiny]) * smooth(0.5, 4.0, tiny_edge) * 5

    for x, y, reach in plan.get("craters", []):
        d = (np.hypot(X - x, Y - y) + own.noise(80, 4) * reach * 0.16) / reach
        height += np.where(d < 1, (d * d - 1) * reach * 0.42, 0) + np.exp(-(((d - 1.05) / 0.17) ** 2)) * reach * 0.17

    fall = np.zeros_like(height)
    if plan["sides"]:
        tree = cKDTree(np.concatenate(ravine_lines(plan["sides"], own_rng, plan.get("bridge", False))))
        spots = [(small_at[:, 1] + BEHIND) / STEP, (small_at[:, 0] + BESIDE) / STEP]
        wx, wy = (map_coordinates(w, spots, order=1, mode="nearest") for w in (warp_x, warp_y))
        by_block = tree.query(np.stack([small_at[:, 0] + wx, small_at[:, 1] + wy], 1), workers=-1)[0].astype(np.float32) + small_value * 15
        by_spot = tree.query(np.stack([(X + warp_x).ravel(), (Y + warp_y).ravel()], 1), workers=-1)[0].reshape(X.shape).astype(np.float32)
        half = 105 + 60 * inside * np.clip(both(300, 2) + 0.35, -0.5, 1.2)
        gap = by_block[small] * 0.8 + by_spot * 0.2 - half
        if plan.get("bridge"):
            along = np.abs(Y - MIDDLE) if plan["sides"] == "ns" else np.abs(X - MIDDLE)
            keep = 1 - smooth(44, 84, along + warp_y * 0.12 + small_value[small] * 8)
            gap = np.maximum(gap, keep * 120 - 50)
        fall = smooth(3, -10, gap) * 95 + smooth(-14, -24, gap + small_value[small] * 5) * 130 + smooth(-26, -62, gap) * 330
        height = height - fall + both(13, 2) * 7 * smooth(2, -20, gap) + smooth(40, 4, np.abs(gap)) * small_value[small] * 5

    slope = np.hypot(*np.gradient(gaussian_filter(height, 1.0), STEP))
    steep = smooth(0.3, 0.8, slope)
    ash = np.clip(smooth(-0.2, 0.5, both(420, 4)) + plan.get("ash", 0), 0, 1) * (1 - steep)
    patchy = both(130, 5) * 0.5 + both(20, 3) * 0.5
    warm = smooth(0.0, 0.7, both(260, 4)) * (1 - steep)
    stone, dust, rust = (np.array(c, np.float32) for c in ((0.052, 0.053, 0.061), (0.150, 0.136, 0.126), (0.175, 0.118, 0.080)))
    color = stone * (1 + 0.45 * patchy[..., None])
    color = color * (1 + 0.9 * smooth(0.55, 1.0, small_value[small]) * stony)[..., None]  # some blocks are paler
    color = color * (1 - ash[..., None] * 0.7) + dust * (1 + 0.25 * patchy[..., None]) * ash[..., None] * 0.7
    color = color * (1 - warm[..., None] * 0.4) + rust * (1 + 0.3 * patchy[..., None]) * warm[..., None] * 0.4
    return height.astype(np.float32), np.dstack([np.clip(color, 0, 1), np.clip((fall + both(90, 3) * 70 - 90) / 480, 0, 1) ** 1.3]).astype(np.float32)
