#!/usr/bin/env python3
"""Puts the painted heroes together for the owner: one numbered sheet, docs/art/concept/heroes/heroes.jpg.

The pictures are in tools/art/source/heroes/: <id>.webp is the whole figure, <id>_bust.webp the portrait made from it
(docs/HEROES.md, docs/ASSET_LOG.md). Run: python3 tools/art/heroes.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/art/source/heroes"
SHEET = ROOT / "docs/art/concept/heroes/heroes.jpg"
FONTS = "/usr/share/fonts/opentype/inter/"

HEROES = [
    ("bastion", "Bastion", "Heavy front", "Leads Bulwark Mechs"),
    ("tempest", "Tempest", "Air", "Leads Hornet Gunships"),
    ("harrier", "Harrier", "Front line", "Leads Aegis Walkers"),
    ("millstone", "Millstone", "Sieges and thrones", "Leads the Breacher Titan"),
    ("hark", "Hark", "Scouting and speed", "Armies travel faster"),
    ("tally", "Tally", "Gathering", "Brings more home"),
    ("keystone", "Keystone", "Defense of the base", "Strongest at home"),
    ("suture", "Suture", "Healing", "Fewer troops lost"),
]

CELL = (600, 1130)
FIGURE = 900
COLUMNS = 4
TOP = 110
BACK, PANEL, CYAN, TEXT, MUTED = (12, 15, 22), (20, 25, 35), (94, 220, 224), (240, 244, 248), (160, 172, 186)


def font(size: int, weight: str = "SemiBold") -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(f"{FONTS}Inter-{weight}.otf", size)


def cell(number: int, hero: tuple) -> Image.Image:
    id_, name, role, does = hero
    out = Image.new("RGB", CELL, PANEL)
    draw = ImageDraw.Draw(out)
    out.paste(Image.open(SOURCE / f"{id_}.webp").convert("RGB").resize((600, FIGURE), Image.LANCZOS), (0, 0))
    out.paste(Image.open(SOURCE / f"{id_}_bust.webp").convert("RGB").resize((206, 206), Image.LANCZOS), (12, FIGURE + 12))
    draw.rectangle((12, FIGURE + 12, 217, FIGURE + 217), outline=CYAN, width=2)
    draw.rounded_rectangle((14, FIGURE - 74, 86, FIGURE - 12), 10, fill=(10, 34, 40), outline=CYAN, width=2)
    draw.text((50, FIGURE - 43), str(number), font=font(38, "Bold"), fill=TEXT, anchor="mm")
    draw.text((238, FIGURE + 22), name, font=font(48, "Bold"), fill=TEXT)
    draw.text((238, FIGURE + 92), role, font=font(28), fill=CYAN)
    draw.text((238, FIGURE + 136), does, font=font(25, "Regular"), fill=MUTED)
    return out


def main() -> None:
    gap = 12
    rows = -(-len(HEROES) // COLUMNS)
    sheet = Image.new("RGB", (COLUMNS * (CELL[0] + gap) + gap, TOP + rows * (CELL[1] + gap)), BACK)
    ImageDraw.Draw(sheet).text((28, 26), "Heroes: ideas, not in the game yet", font=font(48, "Bold"), fill=TEXT)
    for i, hero in enumerate(HEROES):
        sheet.paste(cell(i + 1, hero), (gap + i % COLUMNS * (CELL[0] + gap), TOP + i // COLUMNS * (CELL[1] + gap)))
    SHEET.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHEET, quality=88)
    print(SHEET, sheet.size)


if __name__ == "__main__":
    main()
