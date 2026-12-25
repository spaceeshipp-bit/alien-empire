#!/usr/bin/env python3
"""Lays the painted terraces and the buildings that stand on them out for the game (docs/ART.md, "The base").

  python3 tools/art/base/stand.py ground <folder>      p_back.png, p_mid.png and p_front.png painted over terraces.py's
                                                       frames, and its f_depth.png and f_owner.png; the sides from
                                                       p_west_low.png, p_west_high.png, p_east_low.png, p_east_high.png
                                                       and plan_depth.png and plan_owner.png
  python3 tools/art/base/stand.py buildings <folder>   c0.png.. of cut-out buildings, three by three, named in sheets.json;
                                                       n_<building>.png of its four looks, two by two; and
                                                       again.png, two looks painted anew, named in again.json

Needs pillow and numpy."""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from finish import ART, BUILDINGS, blur, grade, rimmed
from PIL import Image, ImageFilter

OUT = ART / "base"
PX = 1.25  # pixels to a unit of the base
WHOLE = (-130, -250, 2560, 4800)  # as in terraces.py
FRAMES = {"back": (-130, -250, 2560, 1920), "mid": (-130, 1330, 2560, 1920), "front": (-130, 2000, 2560, 2560)}
# violet light down in the gaps: where, how wide, how strong
GLOW = ((985, 1330, 150, 1.0), (1320, 1010, 140, 0.8), (1330, 1700, 140, 0.9), (955, 1760, 110, 0.7), (20, 1720, 130, 0.8), (2300, 1660, 110, 0.7), (610, 330, 90, 0.7), (1690, 250, 90, 0.7), (330, 2720, 120, 1.0), (1985, 2690, 120, 0.9),
        (760, 3600, 130, 0.9), (1560, 3580, 130, 0.9), (390, 4120, 170, 0.9), (1920, 4180, 170, 0.8), (40, 3450, 140, 0.5), (2280, 3550, 140, 0.5))
# The sides of the city: what each painted, and the light low in their gaps. They meet the middle where its edge is.
SIDES = {"west": (-1380, -250, 2133, 4800), "east": (1547, -250, 2133, 4800)}
# where new bridges meet the middle
ENDS = {"west": ((100, 1210), (84, 2070), (424, 3110)), "east": ((2196, 1110), (2222, 2020), (1930, 3150))}
SIDE_FRAMES = {"low": (2320, 1600), "high": (640, 2133)}
SIDE_GLOW = {"west": ((-230, 1760, 130, 0.9), (-60, 2560, 120, 0.8), (-330, 2620, 150, 0.8), (-150, 3500, 150, 0.7), (-1130, 2900, 150, 0.5)),
             "east": ((2480, 1720, 130, 0.8), (2960, 2620, 130, 0.8), (2370, 3380, 130, 0.9), (3480, 2560, 150, 0.6), (2560, 1500, 110, 0.6))}
SHADE = ((310, 745, 280, 120, 0.42),)
ALL = (-1380, -250, 5060, 4800)
SIDE_TILES = ((370, 1200), (1570, 1200), (2770, 1230))  # top and height of the three on each side; beyond them is only fog
LOW = 0.45  # pixels to a unit of the picture under everything
# The terraces that open later, each a channel of sealed.png: the middle and how far it reaches.
SEALED = {"west": ((-430, 1165, 330, 330), (-590, 2110, 540, 420), (-590, 3150, 480, 440)),
          "east": ((2800, 1105, 330, 330), (3400, 1630, 330, 330), (2860, 2180, 560, 400), (2930, 3080, 620, 440))}
# How wide each building stands at its last look, in the base's units, and how much of that its ground is deep.
WIDE = {"command_nexus": (492, 0.30), "rift_gate": (480, 0.17), "alloy_extractor": (304, 0.31), "fusion_reactor": (306, 0.28), "barracks": (352, 0.24), "warehouse": (306, 0.29), "hospital": (352, 0.27), "vehicle_factory": (348, 0.30),
        "relay_hall": (306, 0.29), "research_lab": (322, 0.27), "watchtower": (286, 0.27), "airfield": (408, 0.32), "resonance_chamber": (344, 0.30),
        "foundry": (336, 0.30), "deep_shelter": (350, 0.26), "march_command": (376, 0.30), "command_academy": (356, 0.33), "veil_spire": (206, 0.30), "salvage_yard": (376, 0.30),
        "listening_post": (330, 0.30), "defense_grid": (350, 0.30), "glassworks": (340, 0.30), "drift_engine": (560, 0.30), "war_room": (360, 0.32),
        "interrogation_block": (300, 0.28), "siege_cannon": (266, 0.32), "drone_bay": (370, 0.30), "simulation_dome": (350, 0.31), "guild_depot": (350, 0.30)}
# What reaches out over its foot on one side stands by its foot, not by its middle.
LEANS = {"siege_cannon", "listening_post"}


# Metal that would stand out too pale on its terrace.
DARKER = {"interrogation_block": 0.70, "drift_engine_1": 0.68, "drift_engine_5": 0.80, "siege_cannon": 0.86, "listening_post_1": 0.86}
HIGHER = {"veil_spire_1": 0.78, "veil_spire_5": 0.82, "veil_spire_10": 0.98, "veil_spire_15": 1.04,  # it grows upward, not outward
          "foundry_5": 0.90, "foundry_10": 1.12,
          "interrogation_block_1": 0.88, "interrogation_block_5": 0.92, "interrogation_block_10": 1.10}


def ground(pictures: Path) -> None:
    """Three painted pictures and what terraces.py says of them (depth, owner) become one ground, in tiles."""
    left, top, wide, tall = WHOLE
    w, h = round(wide * PX), round(tall * PX)
    flat = lambda name: np.asarray(Image.open(pictures / name).convert("RGB").resize((w, h), Image.BICUBIC), np.float32) / 255
    y, x = np.mgrid[0:h, 0:w].astype(np.float32) / PX
    x, y = x + left, y + top
    owner = np.stack([ndi(c, 2.0) for c in np.moveaxis(flat("f_owner.png"), 2, 0)], 2)
    owner = np.clip((owner - 0.25) * 2, 0, 1)
    ramp = lambda a, b: np.clip((y - a) / (b - a), 0, 1)
    reach = {"back": 1 - ramp(1440, 1650), "mid": ramp(1340, 1420) * (1 - ramp(3160, 3240)), "front": ramp(2010, 2090)}
    open_ = {"back": 1 - ramp(1420, 1590), "mid": ramp(1420, 1590) * (1 - ramp(2640, 2900)), "front": ramp(2640, 2900)}
    rest = {"back": owner[..., 2] * 0, "front": owner[..., 2] * 0}  # where a painting ends, its neighbor shows the same cliff
    rest["mid"] = owner[..., 0] * (1 - reach["back"]) + owner[..., 2] * (1 - reach["front"])
    rest["back"] = owner[..., 1] * (1 - reach["mid"]) * (y < 1500)
    rest["front"] = owner[..., 1] * (1 - reach["mid"]) * (y > 3000)
    total, weight, seen = np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32), None
    for i, name in ((1, "mid"), (0, "back"), (2, "front")):
        fl, ft, fw, ft2 = FRAMES[name]
        shown = Image.open(pictures / f"p_{name}.png").convert("RGB").resize((round(fw * PX), round(ft2 * PX)), Image.LANCZOS)
        full = np.zeros((h, w, 3), np.float32)
        oy = round((ft - top) * PX)
        part = np.asarray(shown, np.float32)[: h - oy] / 255
        full[oy:oy + part.shape[0]] = part
        if name == "mid":
            seen = full
        else:  # each was painted by itself: bring it to the light of the middle one, by the ground both show
            both = (y > (1380 if name == "back" else 2060)) & (y < (1640 if name == "back" else 3200)) & (owner.sum(2) > 0.5)
            full = np.clip(full * np.clip(seen[both].mean(0) / full[both].mean(0), 0.75, 1.33) * (0.9 if name == "back" else 1.0), 0, 1)
        mine = (owner[..., i] * reach[name] + rest[name] + (1 - owner.sum(2).clip(0, 1)) * open_[name] * reach[name]) + 1e-5
        total += full * mine[..., None]
        weight += mine
    raw = total / np.maximum(weight, 1e-4)[..., None]
    del total, weight, seen, full, reach, open_, rest
    keep = ndi(np.asarray(Image.open(pictures / "f_depth.png").convert("L").resize((w, h), Image.BICUBIC), np.float32) / 255, 4) ** 0.85
    mist = banks(5, w, h)
    whole = Image.new("RGB", (round(ALL[2] * PX), h))
    whole.paste(finished(raw, keep, mist, x, y, GLOW), (round((left - ALL[0]) * PX), 0))
    far = np.zeros((h, round(ALL[2] * PX)), np.float32)
    far[:, round((left - ALL[0]) * PX):][:, :w] = 1 - keep
    for name in SIDES:
        part, deep, (x0, x1) = side(pictures, name, raw, keep, mist)
        at = round((SIDES[name][0] - ALL[0]) * PX)
        whole.paste(part.crop((x0, 0, x1, h)), (at + x0, 0))
        far[:, at + x0:at + x1] = deep[:, x0:x1]
    whole.save(pictures / "whole.png")
    tw, th = w // 2, h // 4
    middle = whole.crop((round((left - ALL[0]) * PX), 0, round((left - ALL[0]) * PX) + w, h))
    for i in range(8):  # each reaches a little under the next, so that no seam shows
        cx, cy = i % 2 * tw, i // 2 * th
        middle.crop((cx, cy, min(w, cx + tw + 8), min(h, cy + th + 8))).save(OUT / f"ground_{i}.webp", quality=88, method=6)
    for name in SIDES:
        cx = 0 if name == "west" else round((left + wide - ALL[0]) * PX) - 4
        for i, (ty, tt) in enumerate(SIDE_TILES):
            cy = round((ty - top) * PX)
            whole.crop((cx, cy, cx + 1568, cy + round(tt * PX / 4) * 4 + 8)).save(OUT / f"ground_{name}_{i}.webp", quality=88, method=6)
    whole.resize((round(ALL[2] * LOW / 4) * 4, round(ALL[3] * LOW / 4) * 4), Image.LANCZOS).save(OUT / "ground_low.webp", quality=88, method=6)
    Image.fromarray((ndi(far, 12) * 255).clip(0, 255).astype(np.uint8)).resize((316, 300), Image.LANCZOS).save(OUT / "deep.png")
    sealed(pictures)


def veil(x: np.ndarray, y: np.ndarray, mist: np.ndarray) -> np.ndarray:
    """Banks of fog above and below the terraces where the far crags of the middle end: none goes on past there."""
    off = np.minimum(np.abs(x - WHOLE[0]), np.abs(x - WHOLE[0] - WHOLE[2])) + 90 * (mist - 0.5)
    near = np.clip((330 - off) / 230, 0, 1)
    return 0.97 * near * near * (3 - 2 * near) * np.maximum(1 - np.clip((y - 560) / 230, 0, 1), np.clip((y - 3990) / 200, 0, 1))


def banks(seed: int, w: int, h: int) -> np.ndarray:
    """Banks of fog, wider than tall."""
    luck = np.random.default_rng(seed)
    mist = np.zeros((h, w), np.float32)
    for cells, share in ((3, 0.34), (6, 0.26), (13, 0.18), (28, 0.13), (60, 0.09)):
        mist += share * np.asarray(Image.fromarray((luck.random((round(cells * 3.4), cells)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    return np.clip((mist - 0.34) / 0.30, 0, 1) ** 1.2


def finished(a: np.ndarray, keep: np.ndarray, mist: np.ndarray, x: np.ndarray, y: np.ndarray, glow: tuple, gone: np.ndarray | float = 0.0) -> Image.Image:
    """The painting in the game's light: graded, wet, with fog and violet fire in the depths. gone: where only fog is left."""
    luck = np.random.default_rng(6)
    bank = veil(x, y, mist)
    gone = 1 - (1 - gone) * (1 - bank)
    fire = np.zeros(a.shape[:2], np.float32)
    for cx, cy, r, strong in glow:  # light low in the gaps
        fire += strong * np.exp(-(((x - cx) / r) ** 2 + ((y - cy) / (r * 1.5)) ** 2))
    a = np.clip(a, 0, 1) ** 0.86  # what stands on it is lit as well
    grey = a.mean(2, keepdims=True)
    a = np.clip((grey + (a - grey) * 1.12) * np.array([0.93, 1.0, 1.07], np.float32), 0, 1)
    for cx, cy, rx, ry, by in SHADE:  # too bright a floor for the name that stands there
        a = a * (1 - by * np.clip(1.6 - 1.6 * np.hypot((x - cx) / rx, (y - cy) / ry), 0, 1))[..., None]
    a = a + (a * a * (3 - 2 * a) - a) * 0.45  # wet: dark darker, shine brighter
    deep = 1 - keep
    hot = ndi(np.clip((np.minimum(a[..., 0], a[..., 2]) - a[..., 1] - 0.06) / 0.08, 0, 1), 6)[..., None] * deep[..., None]  # what glows down there glows through fog
    a = a * (1 - hot) + np.stack([ndi(c, 60) for c in np.moveaxis(a, 2, 0)], 2) * hot
    end = np.clip((y - 4290) / 230, 0, 1) * 0.85 + np.clip((-60 - y) / 190, 0, 1) * 0.6  # the way out and the far cliffs go under in it
    thick = np.clip(deep * (0.12 + 0.34 * mist), 0, 0.94)
    thick = 1 - (1 - thick) * (1 - np.clip(end, 0, 0.9)) * (1 - np.clip(gone, 0, 1))
    fog = np.array([0.036, 0.034, 0.060], np.float32) + mist[..., None] * np.array([0.082, 0.080, 0.125], np.float32)
    fog = fog + (np.clip(gone, 0, 1) * (0.35 + 0.5 * mist))[..., None] * np.array([0.022, 0.034, 0.050], np.float32)
    fog = fog + (bank * (y < 2000) * (0.45 + 0.55 * mist))[..., None] * np.array([0.040, 0.066, 0.100], np.float32)  # lit from behind, as all mist up there
    a = a * (1 - thick[..., None]) + fog * thick[..., None]
    a += (deep * fire * (0.35 + 0.65 * mist))[..., None] * np.array([0.13, 0.045, 0.24], np.float32)
    a += (luck.random((*a.shape[:2], 1), np.float32) - 0.5) * 0.012  # or the dark would show bands
    return Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8))


def side(pictures: Path, name: str, raw: np.ndarray, keep: np.ndarray, mist: np.ndarray) -> tuple:
    """One side: its two paintings brought to the light of the middle, and joined to it where the middle's cliffs end."""
    left, top, wide, tall = SIDES[name]
    w, h = round(wide * PX), raw.shape[0]
    y, x = np.mgrid[0:h, 0:w].astype(np.float32) / PX
    x, y = x + left, y + top
    out = x if name == "east" else 2300 - x  # how far out to this side, counted alike on both
    west = name == "west"
    # the middle in this side's frame; beyond its edge, the same mirrored: only seen through fog
    n = round((WHOLE[0] - left) * PX) if west else round((WHOLE[0] + WHOLE[2] - left) * PX)
    def framed(m: np.ndarray) -> np.ndarray:
        inner = m[:, : w - n] if west else m[:, -n:]
        spare = w - inner.shape[1]
        pad = ((0, 0), (spare, 0) if west else (0, spare)) + ((0, 0),) * (m.ndim - 2)
        return np.pad(inner, pad, mode="reflect")
    base = framed(raw)
    crop = lambda file, mode: Image.open(pictures / file).convert(mode)
    k = crop("plan_owner.png", "RGB").width / ALL[2]
    box = tuple(round(v * k) for v in (left - ALL[0], top - ALL[1], left - ALL[0] + wide, top - ALL[1] + tall))
    owner = np.asarray(crop("plan_owner.png", "RGB").crop(box).resize((w, h), Image.BICUBIC), np.float32) / 255
    new = ndi(np.clip(np.minimum(owner[..., 0], owner[..., 1]) * 2 - 0.6, 0, 1), 3)
    old = np.clip(owner.max(2) * 1.5, 0, 1) * (1 - new)
    depth = ndi(np.asarray(crop("plan_depth.png", "L").crop(box).resize((w, h), Image.BICUBIC), np.float32) / 255, 4) ** 0.85
    ramp = lambda v, a, b: np.clip((v - a) / (b - a), 0, 1)
    painted, weight = np.zeros_like(base), np.full((h, w), 1e-5, np.float32)
    for part, (ty, tt) in SIDE_FRAMES.items():
        im = np.asarray(crop(f"p_{name}_{part}.png", "RGB").resize((w, round(tt * PX)), Image.LANCZOS), np.float32) / 255
        oy = round((ty - top) * PX)
        full = np.pad(im, ((oy, max(0, h - oy - len(im))), (0, 0), (0, 0)), mode="edge")[:h]
        both = (old > 0.8) & (out < 2380) & (y > ty + 60) & (y < ty + tt - 60)
        full = full * np.clip(base[both].mean(0) / full[both].mean(0), 0.8, 1.25)
        mine = (1 - ramp(y, 2420, 2520) if part == "high" else ramp(y, 2420, 2520)) + 1e-5
        painted += full * mine[..., None]
        weight += mine
    painted /= weight[..., None]
    # the new part: all beyond the middle's edge, the new terraces and bridges, and where those open its walls
    mine = np.maximum(seam(base, painted, out[0]), new * ramp(out, 1900, 1940))
    for cx, cy in ENDS[name]:
        mine = np.maximum(mine, 1 - ramp(np.hypot(x - cx, (y - cy) / 0.8), 85, 125))
    mine = ndi(mine, 5) * ramp(y, 680, 800) * (1 - ramp(y, 3780, 3900))
    beyond = ramp(out, 2400, 2700)
    # above and below the paintings: more far crags, from the middle's other edge, with nothing built on them
    far = np.clip(out[0] - 2430, 0, None)
    strip = lambda d: np.clip(((2430 - d if west else d - 130) - WHOLE[0]) * PX, 0, raw.shape[1] - 1).astype(int)
    rows = np.arange(h)
    over = raw[np.clip(rows * 430 / 930, 0, h - 1).astype(int)][:, strip(far)]  # what is above every terrace, drawn out
    below = raw[:, strip(np.minimum(far, 1080 - np.minimum(far, 1080)))]
    dim = np.stack([ndi(c, 25) for c in np.moveaxis(below, 2, 0)], 2)
    clear = 1 - ramp(out, 2850, 2960)[..., None]  # no more of them than there are: farther out, fog
    below = below * clear + dim * (1 - clear)
    low = (y > 2000)[..., None]  # between them are the paintings
    fill = over * (1 - low) + below * low
    join = ramp(out, 2430, 2450)[..., None]  # under the veil
    base = base * (1 - join) + fill * join
    # what is broad, light and mist, goes over slowly; what is fine changes at the seam
    slow = np.maximum(ndi(mine, 70), ramp(out, 2430, 2560)) * ramp(y, 680, 800) * (1 - ramp(y, 3780, 3900))
    broad = [np.stack([ndi(c, 45) for c in np.moveaxis(m, 2, 0)], 2) for m in (base, painted)]
    a = (base - broad[0]) * (1 - mine[..., None]) + (painted - broad[1]) * mine[..., None] + broad[0] * (1 - slow[..., None]) + broad[1] * slow[..., None]
    middle = framed(keep)
    depth = depth * np.maximum(mine, beyond) + middle * (1 - np.maximum(mine, beyond))
    own = banks({"west": 11, "east": 12}[name], w, h)
    own = own * ramp(out, 2150, 2430) + framed(mist) * (1 - ramp(out, 2150, 2430))
    band = np.maximum(ramp(y, 300, 430) * (1 - ramp(y, 520, 800)), ramp(y, 3800, 4080) * (1 - ramp(y, 4350, 4550) * 0.4)) * 0.62
    haze = np.maximum(1 - ramp(y, 450, 700), ramp(y, 3850, 4050)) * 0.40
    gone = ndi(np.maximum(band, haze) * ramp(out, 2400, 2800), 20)
    gone = 1 - (1 - gone) * (1 - ramp(out, 3150, 3640) * np.clip((1 - depth) * 2.5, 0, 1)) * (1 - ramp(out, 3630, 3680))
    done = finished(a, depth, own, x, y, SIDE_GLOW[name] + GLOW, gone)
    return done, 1 - depth * (1 - gone), ((0, w - 20) if west else (20, w))


def seam(old: np.ndarray, new: np.ndarray, out: np.ndarray) -> np.ndarray:
    """Where the new painting takes over: along the way from top to bottom on which both show the same."""
    order = np.argsort(out)
    inside = order[(out[order] > 2215) & (out[order] < 2415)]
    differ = ndi(np.abs(old[:, inside] - new[:, inside]).sum(2) * 2, 3) + 0.004
    cost = differ.copy()
    for i in range(1, len(cost)):
        before = np.pad(cost[i - 1], 2, constant_values=1e9)
        cost[i] += np.min([before[k:k + len(inside)] for k in range(5)], axis=0)
    mine = np.zeros(old.shape[:2], np.float32)
    at = int(cost[-1].argmin())
    for i in range(len(cost) - 1, -1, -1):
        mine[i, out > out[inside[at]]] = 1
        if i:
            low = max(0, at - 2)
            at = low + int(cost[i - 1, low: at + 3].argmin())
    return ndi(mine, 3)


def sealed(pictures: Path) -> None:
    """Which ground belongs to which terrace that opens later: one channel each, the same for both sides."""
    im = Image.open(pictures / "plan_owner.png").convert("RGB")
    a = np.asarray(im, np.float32) / 255
    y, x = np.mgrid[0:im.height, 0:im.width].astype(np.float32) * ALL[2] / im.width
    x, y = x + ALL[0], y + ALL[1]
    new = np.clip(np.minimum(a[..., 0], a[..., 1]) * 2 - 0.6, 0, 1)
    out = np.zeros((*new.shape, 4), np.float32)
    for name, spots in SEALED.items():
        near = np.stack([np.hypot((x - cx) / rx, (y - cy) / ry) for cx, cy, rx, ry in spots])
        for i in range(len(spots)):
            out[..., i] += new * (near.argmin(0) == i) * np.clip((1.45 - near[i]) / 0.45, 0, 1) * ((x < 1150) == (name == "west"))
    # the middle's tiles never go dark: nothing may be where theirs begin
    inner = np.clip((np.maximum(WHOLE[0] - x, x - WHOLE[0] - WHOLE[2]) - 25) / 180, 0, 1)
    one = [ndi(c, 5) * inner for c in np.moveaxis(out, 2, 0)]
    sheet = Image.new("RGB", (316, 600))
    for k, three in enumerate((one[:3], [one[3]] * 3)):  # the first three, and below them the fourth
        sheet.paste(Image.fromarray((np.dstack(three) * 255).clip(0, 255).astype(np.uint8)).resize((316, 300), Image.BILINEAR), (0, 300 * k))
    sheet.save(OUT / "sealed.png")


def ndi(a: np.ndarray, r: float) -> np.ndarray:
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def moved(a: np.ndarray, how: tuple) -> np.ndarray:
    im = Image.fromarray((a * 255).astype(np.uint8))
    return np.asarray(im.transform(im.size, Image.AFFINE, how, Image.BILINEAR), float) / 255


def body_of(cell: Image.Image) -> tuple[Image.Image, tuple]:
    """The building, and the box its body fills without the cables that trail off it."""
    rgba = np.asarray(cell.convert("RGBA"), float)
    rgba[..., 3] = np.clip((rgba[..., 3] - 24) / 215, 0, 1) * 255
    out = Image.fromarray(rgba.astype(np.uint8))
    out = out.crop(out.getchannel("A").point(lambda v: 255 if v > 90 else 0).getbbox())
    solid = np.asarray(out)[..., 3] > 90
    across, down = np.flatnonzero(solid.sum(0) > solid.shape[0] * 0.075), np.flatnonzero(solid.sum(1) > solid.shape[1] * 0.10)
    return out, (across[0], down[0], across[-1] + 1, down[-1] + 1)


def building(cell: Image.Image, type_: str, look: str, share: float) -> str:
    body, box = body_of(cell)
    wide, deep = WIDE[type_][0] * share, WIDE[type_][1]
    if type_ in LEANS:
        foot = np.flatnonzero((np.asarray(body)[round(body.height * 0.72):, :, 3] > 90).sum(0) > body.height * 0.02)
        box = (int(foot[0]), box[1], int(foot[-1]) + 1, box[3])
    k = wide * PX / (box[2] - box[0])
    body = body.resize((round(body.width * k), round(body.height * k)), Image.LANCZOS)
    middle, bottom = (box[0] + box[2]) / 2 * k, box[3] * k
    side, low = round(wide * PX * (0.62 if body.height > body.width * 1.8 else 0.30)), round(wide * PX * 0.12)
    reach = round(max(middle, body.width - middle, wide * PX / 2 + side))
    low = max(low, 0)
    full = Image.new("RGBA", (math.ceil(reach * 2 / 4) * 4, math.ceil((body.height + low + 8) / 4) * 4))
    full.paste(body, (round(full.width / 2 - middle), 8))
    a = np.asarray(full, float) / 255
    alpha = a[..., 3]
    foot = 8 + bottom - deep * wide * PX  # the row of its ground's middle
    h, w = alpha.shape
    y, x = np.mgrid[0:h, 0:w]
    spread = np.hypot((x - w / 2) / (wide * PX * 0.54), (y - foot) / (wide * PX * 0.54 * 0.62))
    under = np.clip((1.12 - spread) / 0.42, 0, 1) ** 1.4 * 0.62  # deep below it
    near = blur(moved(alpha, (1, 0, -5 * PX, 0, 1, -5 * PX)), 3.2 * PX) * np.clip((y - foot + wide * PX * 0.12) / (wide * PX * 0.1), 0, 1) * 0.85  # at every foot
    # its shadow over the ground, away from the light: a point h above the ground falls h * 0.5 to the right
    fall, flat = 0.55, 0.30
    cast = moved(alpha, (1, fall / flat, -fall / flat * foot, 0, 1 / flat, foot - foot / flat))
    cast = blur(moved(cast, (1, 0, 0, 0, -1, 2 * foot)), 4 * PX) * np.clip((y - foot + 2) / 12, 0, 1) * 0.0 + blur(cast, 5 * PX) * 0.45
    shade = 1 - (1 - under) * (1 - near.clip(0, 1)) * (1 - cast.clip(0, 1))
    for edge in (x, w - 1 - x, h - 1 - y):
        shade *= np.clip(edge / (10 * PX), 0, 1)
    accent = np.array(BUILDINGS[type_]["color"], float)
    accent = accent / (255 if accent.max() > 1 else 1)
    metal = grade(a[..., :3], alpha, 0.25)
    colored = np.clip((metal.max(2) - metal.min(2) - 0.12) / 0.14, 0, 1)[..., None]
    metal *= np.array([0.90, 1.0, 1.13]) * (1 - colored) + colored  # as cool as the ground
    metal *= DARKER.get(f"{type_}_{look}", DARKER.get(type_, 1.0)) * (1 - colored) + colored
    metal = metal + (metal * metal * (3 - 2 * metal) - metal) * 0.35
    rgb = rimmed(metal, alpha, accent, max(2, round(1.3 * PX)), np.full(alpha.shape, 0.55))
    out = alpha + shade * (1 - alpha)
    rgb = rgb * (alpha / np.maximum(out, 1e-4))[..., None]
    Image.fromarray((np.dstack([rgb, out]).clip(0, 1) * 255).astype(np.uint8)).save(ART / "buildings" / f"{type_}_{look}.webp", quality=90, method=6, alpha_quality=92)
    shine = blur(np.clip((rgb.max(2) - 0.6) / 0.3, 0, 1) * np.clip((rgb.max(2) - rgb.min(2) - 0.2) / 0.3, 0, 1) * alpha, 11 * PX)
    gy, gx = np.unravel_index(int(shine.argmax()), shine.shape)
    return f'\t"{type_}_{look}": [Vector2({w / 2:.0f}, {foot:.0f}), Vector2({(gx - w / 2) / PX:.0f}, {(gy - foot) / PX:.0f}), {(foot - 8) / PX:.0f}, {wide:.0f}],'


def buildings(pictures: Path) -> None:
    cells = {}
    for i, names in enumerate(json.loads((pictures / "sheets.json").read_text())):
        whole = Image.open(pictures / f"c{i}.png")
        n = whole.width // 3
        for k, name in enumerate(names):
            cells[name] = whole.crop((k % 3 * n, k // 3 * n, k % 3 * n + n, k // 3 * n + n))
    own_width = lambda name: (lambda b: b[2] - b[0])(body_of(cells[name])[1])
    fours = set()
    for path in sorted(pictures.glob("n_*.png")):
        whole, type_ = Image.open(path).convert("RGBA"), path.stem[2:]
        fours.add(type_)
        n = whole.width // 2
        for k, look in enumerate((1, 5, 10, 15)):
            left, row = k % 2 * n, parted(whole, k % 2 * n, n)  # a tall one may reach up past the middle
            cells[f"{type_}_{look}"] = cleaned(type_, look, whole.crop((left, row * (k // 2), left + n, whole.height if k // 2 else row)))
    again = {}
    for sheet in sorted(pictures.glob("again*.json")):
        whole = Image.open(sheet.with_suffix(".png"))
        for k, name in enumerate(json.loads(sheet.read_text())):
            again[name] = whole.crop((k * whole.width // 2, 0, (k + 1) * whole.width // 2, whole.height))
    rows = []
    for name in sorted(cells):
        type_, look = name.rsplit("_", 1)
        own = own_width(name) / own_width(type_ + "_15") if type_ in fours else shares(pictures, name, cells) / shares(pictures, type_ + "_15", cells)
        share = max(0.66, min(1.0, own)) ** 0.7
        tall = {n: (lambda b: (b[3] - b[1]) / (b[2] - b[0]))(body_of(cells[n])[1]) for n in (name, type_ + "_15")}
        share *= HIGHER.get(name, 1.0)
        rows.append(building(again.get(name, cells[name]), type_, look, min(share, 0.92 * tall[type_ + "_15"] / tall[name]) if look == "1" else share))  # the first stage is never the tallest
    (OUT / "feet.gd").write_text("extends RefCounted\n## Made by tools/art/base/stand.py. For each painted building: the middle of its ground on its picture in pixels,\n"
                                 "## and in the base's units from there: where it glows the most, how high it reaches, how wide it is.\n\n"
                                 f"const PX := {PX}  # pixels to a unit of the base\nconst AT := {{\n" + "\n".join(rows) + "\n}\n", encoding="utf-8")


def parted(sheet: Image.Image, left: int, n: int) -> int:
    """The row between the upper and the lower building of a column: the empty one nearest to the middle."""
    full = (np.asarray(sheet.getchannel("A").crop((left, 0, left + n, sheet.height))) > 60).sum(1)
    near = np.abs(np.arange(sheet.height) - n)
    return int(np.argmin(full * 1e4 + near + (near > n * 0.35) * 1e9))


def cleaned(type_: str, look: int, cell: Image.Image) -> Image.Image:
    """What the painter left to mend."""
    a = np.asarray(cell, np.float32) / 255
    rgb, alpha = a[..., :3].copy(), a[..., 3].copy()
    if type_ == "foundry":  # the open air inside its frame came out white
        haze = np.clip((rgb.min(2) - 0.80) / 0.12, 0, 1) * np.clip((0.16 - (rgb.max(2) - rgb.min(2))) / 0.08, 0, 1)
        warm = ndi(np.clip((rgb[..., 0] - rgb[..., 2] - 0.2) / 0.1, 0, 1) * alpha, 16)  # what glows is no haze
        haze *= np.clip((0.40 - warm) / 0.12, 0, 1)
        broad = np.clip((ndi(haze, 9) - 0.45) / 0.2, 0, 1)
        haze = ndi(np.maximum(haze * np.clip(ndi(broad, 14) * 6, 0, 1), broad), 1.6)
        down = np.arange(len(alpha), dtype=np.float32)[:, None] / len(alpha)
        alpha *= 1 - np.clip(haze * 1.6, 0, 1) * np.clip((0.575 - down) / 0.02, 0, 1)  # farther down is the metal, white-hot
    if type_ == "drift_engine" and look == 1:  # its shaft hangs down into the pit: only what is over the edge shows
        y, x = np.mgrid[0:alpha.shape[0], 0:alpha.shape[1]].astype(np.float32) / alpha.shape[1]
        rim = 0.683 - ((x - 0.485) / 0.1) ** 2 * 0.016
        alpha *= 1 - np.clip((y - rim) / 0.006, 0, 1) * (np.abs(x - 0.474) < 0.098)
    if type_ == "interrogation_block":  # dark, but for the violet light in its slits
        lamp = np.clip((rgb.min(2) - 0.62) / 0.2, 0, 1) * np.clip((rgb[..., 2] - rgb[..., 1] - 0.005) / 0.03, 0, 1) * alpha
        rgb = 1 - (1 - rgb * (1 - lamp[..., None] * np.array([0.22, 0.45, 0.0], np.float32))) * (1 - np.clip(ndi(lamp, 8) * 1.3 + ndi(lamp, 34) * 1.6, 0, 0.9)[..., None] * np.array([0.42, 0.24, 1.0], np.float32))
    if type_ == "command_academy":  # its light was too weak to be known by
        gold = np.clip((rgb.min(2) - 0.42) / 0.2, 0, 1) * np.clip((rgb[..., 0] - rgb[..., 2] - 0.10) / 0.1, 0, 1) * alpha
        glow = np.array([1.0, 0.70, 0.20], np.float32)
        rgb = 1 - (1 - rgb) * (1 - np.clip(gold * 0.9 + ndi(gold, 7) * 1.5 + ndi(gold, 30) * 1.1, 0, 0.95)[..., None] * glow)
    return Image.fromarray((np.dstack([rgb, alpha]).clip(0, 1) * 255).astype(np.uint8), "RGBA")


def shares(pictures: Path, name: str, cells: dict) -> float:
    """How wide its body is against the round ground it was first painted on, which was the same for all its looks."""
    _, box = body_of(cells[name])
    disc = Image.open(pictures / "set" / f"{name}.png").getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
    k = min(920 / (disc[2] - disc[0]), 920 / (disc[3] - disc[1])) * cells[name].width / 1024
    return (box[2] - box[0]) / ((disc[2] - disc[0]) * k)


if __name__ == "__main__":
    {"ground": ground, "buildings": buildings}[sys.argv[1]](Path(sys.argv[2]))
