#!/usr/bin/env python3
"""Cuts the painted energy falls out for the game (docs/ART.md, "The base"): what the painter changed, and nothing else.

  python3 tools/art/base/falls.py <folder with gulf.png, front.png and sides.png, painted over the ground as in prompts.json>

falls.webp is the painting of each fall with the rock and mist it lights, see-through where the ground stays as it was.
falls_flow.png, a quarter as large, says what moves: red is falling light, green how far down it is, blue the mist at its foot.
Needs pillow and numpy."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from finish import ART
from PIL import Image, ImageDraw, ImageFilter
from stand import SIDE_TILES, ALL

OUT = ART / "base"
PX = 1.25  # as in stand.py
WHOLE = ALL
FRAMES = {"gulf": (560, 1300, 1760, 2200), "front": (1250, 2250, 2350, 3717),
	"sides": ((-700, 1230, 100, 2030), (-1100, 3350, -300, 4150), (2980, 1500, 3780, 2300))}  # what each picture shows, in the base's units
# name: picture, what of the base it covers, its place on the sheet, the way down as x, y, half its width, and where the mist starts
FALLS = {
	"nexus_east": ("gulf", (1330, 1560, 1670, 2050), (464, 0), ((1512, 1634, 34), (1490, 1720, 42), (1470, 1850, 50), (1462, 2010, 52)), 1890),
	"nexus_west": ("gulf", (830, 1550, 1090, 1950), (896, 0), ((888, 1610, 18), (905, 1700, 22), (928, 1810, 24), (938, 1905, 26)), 1830),
	"reactors": ("front", (1880, 2520, 2240, 3170), (0, 0), ((2016, 2590, 34), (2030, 2720, 40), (2036, 2880, 44), (2050, 3080, 70)), 2940),
	"town": ("front", (1380, 3410, 1600, 3640), (896, 512), ((1465, 3448, 26), (1467, 3520, 28), (1470, 3622, 32)), 3560),
	"ears": ("sides", (-420, 1390, -190, 1780), (1224, 0), ((-300, 1470, 22), (-306, 1600, 26), (-315, 1745, 32)), 1660),
	"drift": ("sides", (-850, 3520, -560, 3950), (1224, 492), ((-700, 3600, 30), (-703, 3740, 38), (-705, 3900, 46)), 3790),
	"cell": ("sides", (3270, 1810, 3510, 2230), (1512, 0), ((3380, 1890, 22), (3386, 2010, 26), (3395, 2150, 32)), 2060),
}
PANELS = {"ears": 0, "drift": 1, "cell": 2}  # sides.png shows three places, two by two, 1000 pixels each, 20 between them
SHEET = (1816, 1108)


def lum(a: np.ndarray) -> np.ndarray:
	return a @ np.array([0.299, 0.587, 0.114])


def step(low: float, high: float, a: np.ndarray) -> np.ndarray:
	t = np.clip((a - low) / (high - low), 0, 1)
	return t * t * (3 - 2 * t)


def soft(a: np.ndarray, by: float) -> np.ndarray:
	return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(by)), float) / 255


def pixels(box: tuple) -> tuple:
	return tuple(round((v - WHOLE[i % 2]) * PX) for i, v in enumerate(box))


def fitted(ground: np.ndarray, painted: Image.Image, at: tuple) -> np.ndarray:
	"""The painter moves things by a pixel or two: put the part at `at` back where the ground has it."""
	x0, y0, x1, y1 = at
	want = lum(ground[y0:y1, x0:x1])
	whole = np.asarray(painted, float) / 255
	best = (1e9, 0, 0)
	edges = lambda a: np.clip(np.abs(np.diff(a, axis=0))[:, 1:] + np.abs(np.diff(a, axis=1))[1:], 0, 0.15)
	near = edges(want)
	for dy in range(-14, 15):
		for dx in range(-9, 10):
			got = whole[max(y0 + dy, 0):y1 + dy, x0 + dx:x1 + dx]
			if got.shape[:2] == want.shape:
				best = min(best, (float(np.abs(edges(lum(got)) - near).mean()), dx, dy))
	print("  moved by", best[1:], "off by", round(best[0], 4))
	return whole[y0 + best[2]:y1 + best[2], x0 + best[1]:x1 + best[1]]


def main(pictures: Path) -> None:
	ground = Image.new("RGB", (round(WHOLE[2] * PX), round(WHOLE[3] * PX)))
	for i in range(8):
		tile = Image.open(OUT / f"ground_{i}.webp").convert("RGB")
		ground.paste(tile, (1562 + i % 2 * 1600, i // 2 * 1500))
	for side, left in (("west", 0), ("east", 4762 - 4)):
		for i, (top, _) in enumerate(SIDE_TILES):
			tile = Image.open(OUT / f"ground_{side}_{i}.webp").convert("RGB")
			ground.paste(tile, (left, round((top - WHOLE[1]) * PX)))
	sheet = np.zeros((SHEET[1], SHEET[0], 4))
	flow = np.zeros((SHEET[1], SHEET[0], 3))
	for name, (picture, covers, put, way, mist) in FALLS.items():
		print(name)
		panel = PANELS.get(name)
		fx0, fy0, fx1, fy1 = pixels(FRAMES[picture] if panel is None else FRAMES[picture][panel])
		under = np.asarray(ground.crop((fx0, fy0, fx1, fy1)), float) / 255
		painted = Image.open(pictures / f"{picture}.png").convert("RGB")
		if panel is not None:
			k = painted.width / 2020
			x, y = panel % 2 * 1020, panel // 2 * 1020
			painted = painted.crop((round(x * k), round(y * k), round((x + 1000) * k), round((y + 1000) * k)))
		painted = painted.resize((fx1 - fx0, fy1 - fy0), Image.LANCZOS)
		x0, y0, x1, y1 = (v - (fx0, fy0)[i % 2] for i, v in enumerate(pixels(covers)))
		new = fitted(under, painted, (x0, y0, x1, y1))
		old = under[y0:y1, x0:x1]
		high, wide = new.shape[:2]
		yy, xx = np.mgrid[0:high, 0:wide]
		ux, uy = xx / PX + covers[0], yy / PX + covers[1]
		# the frame around it: nothing may end in a line
		rim = np.minimum.reduce([xx, yy * 1.6, wide - 1 - xx, high - 1 - yy]) / PX
		inside = step(2, 46 if name != "town" else 26, rim)
		changed = np.abs(soft(np.abs(new - old).max(axis=2), 5))
		sheet_at = (slice(put[1], put[1] + high), slice(put[0], put[0] + wide))
		ys, xs, halves = zip(*((p[1], p[0], p[2]) for p in way))
		middle, half = np.interp(uy, ys, xs), np.interp(uy, ys, halves)
		reach = 34 + half * (1.4 + 2.2 * step(mist - 120, mist, uy))  # how far its light goes: farther in the mist
		alpha = step(0.015, 0.06, changed) * inside * (1 - step(1.0, 1.5, np.abs(ux - middle) / reach))
		sheet[sheet_at] = np.dstack([new, alpha])
		lane = 1 - step(0.85, 1.5, np.abs(ux - middle) / half)
		light = step(0.10, 0.30, soft(lum(new), 1.5) - soft(lum(old), 3) * 0.6) * (uy > ys[0] - 14)
		falls = soft(np.maximum(light * lane, 0), 1.5) * (1 - step(mist - 60, ys[-1] - 20, uy))  # the light goes out in the mist
		down = np.clip((uy - ys[0]) / (ys[-1] - ys[0]), 0, 1)
		teal = np.clip((new - old)[:, :, 1] * 5, 0, 1) * step(mist - 70, mist + 40, uy)
		flow[sheet_at] = np.dstack([falls, down, soft(teal, 8) * inside])
	picture = Image.fromarray((np.clip(sheet, 0, 1) * 255).round().astype(np.uint8), "RGBA")
	picture.save(OUT / "falls.webp", quality=90, method=6, exact=True)
	Image.fromarray((np.clip(flow, 0, 1) * 255).round().astype(np.uint8)).resize((SHEET[0] // 4, SHEET[1] // 4), Image.BOX).save(OUT / "falls_flow.png")
	rows = []
	for name, (_, covers, put, way, _) in FALLS.items():
		x0, y0, x1, y1 = pixels(covers)
		at = (x0 / PX + WHOLE[0], y0 / PX + WHOLE[1], (x1 - x0) / PX, (y1 - y0) / PX)
		rows.append('\t"%s": [Rect2(%s), Rect2(%d, %d, %d, %d), %.3f],\n' % (name, ", ".join("%.1f" % v for v in at), *put, x1 - x0, y1 - y0, (way[-1][0] - way[0][0]) / (way[-1][1] - way[0][1])))
	(OUT / "falls_at.gd").write_text("extends RefCounted\n## Made by tools/art/base/falls.py: for each energy fall, what of the base it covers, where it is on falls.webp,\n## and how far it leans to the right for each unit it drops.\n\nconst AT := {\n" + "".join(rows) + "}\n")


if __name__ == "__main__":
	main(Path(sys.argv[1]))
