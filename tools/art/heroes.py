#!/usr/bin/env python3
"""Puts the painted heroes together for the owner, on numbered sheets in docs/art/concept/heroes/:
heroes_approved.jpg (all fourteen, as the owner approved them), and what led there: heroes.jpg (the first eight, with
the Harrier the owner turned down), heroes_14.jpg (fourteen, Harrier open) and harrier_options.jpg (three ideas for it).

The pictures are in tools/art/source/heroes/: <id>.webp is the whole figure, <id>_bust.webp the portrait made from it
(docs/HEROES.md, docs/ASSET_LOG.md). It also makes the game's one sheet of small portraits, client/art/portraits/heroes.webp,
in the order of ORDER in client/game/hero_portrait.gd. Another picture for a hero: put it in place of its portrait and run
this again. Run: python3 tools/art/heroes.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/art/source/heroes"
SHEETS = ROOT / "docs/art/concept/heroes"
FONTS = "/usr/share/fonts/opentype/inter/"

FIRST = [
    ("bastion", "Bastion", "Heavy front", "Leads Bulwark Mechs"),
    ("tempest", "Tempest", "Air", "Leads Hornet Gunships"),
    ("harrier", "Harrier", "Front line", "Leads Aegis Walkers"),
    ("millstone", "Millstone", "Sieges and thrones", "Leads the Breacher Titan"),
    ("hark", "Hark", "Scouting and speed", "Armies travel faster"),
    ("tally", "Tally", "Gathering", "Brings more home"),
    ("keystone", "Keystone", "Defense of the base", "Strongest at home"),
    ("suture", "Suture", "Healing", "Fewer troops lost"),
]

NEW = [
    ("undertow", "Undertow", "Ambushes", "Strongest on the road"),
    ("cairn", "Cairn", "Holding ground", "Strongest in camp"),
    ("latch", "Latch", "Raiding", "Carries more loot away"),
    ("knell", "Knell", "Hunting the Chorus", "Breaks nests and swarms"),
    ("quorum", "Quorum", "Helping the guild", "Strongest beside guildmates"),
    ("loom", "Loom", "Building", "Everything is done sooner"),
]
OPTIONS = [
    ("harrier_3a", "3A", "The machine", "Two shields that close into a prow"),
    ("harrier_3b", "3B", "The alien", "A runner behind a prow of bone"),
    ("harrier_3c", "3C", "The human", "Nobody has seen the face"),
]

GAME = ROOT / "client/art/portraits/heroes.webp"
SMALL, COLUMNS = 256, 5
LOOKS = {"harrier": "harrier_3b"}  # the approved one

CELL = (600, 1130)
FIGURE = 900
TOP = 110
BACK, PANEL, CYAN, TEXT, MUTED = (12, 15, 22), (20, 25, 35), (94, 220, 224), (240, 244, 248), (160, 172, 186)


def font(size: int, weight: str = "SemiBold") -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(f"{FONTS}Inter-{weight}.otf", size)


def cell(number: str, hero: tuple, bust: bool = True) -> Image.Image:
    id_, name, role, does = hero
    out = Image.new("RGB", CELL, PANEL)
    draw = ImageDraw.Draw(out)
    left = 24
    if id_:
        out.paste(Image.open(SOURCE / f"{id_}.webp").convert("RGB").resize((600, FIGURE), Image.LANCZOS), (0, 0))
    else:
        draw.rectangle((0, 0, 600, FIGURE), fill=(30, 38, 52))
        draw.multiline_text((300, 430), "New look\ncoming", font=font(56, "Bold"), fill=MUTED, anchor="mm", align="center")
        draw.text((300, 530), "Pick 3A, 3B or 3C", font=font(30), fill=CYAN, anchor="mm")
    if id_ and bust:
        left = 238
        out.paste(Image.open(SOURCE / f"{id_}_bust.webp").convert("RGB").resize((206, 206), Image.LANCZOS), (12, FIGURE + 12))
        draw.rectangle((12, FIGURE + 12, 217, FIGURE + 217), outline=CYAN, width=2)
    draw.rounded_rectangle((14, FIGURE - 74, 26 + 30 * (len(number) + 1), FIGURE - 12), 10, fill=(10, 34, 40), outline=CYAN, width=2)
    draw.text((20 + 15 * (len(number) + 1), FIGURE - 43), number, font=font(38, "Bold"), fill=TEXT, anchor="mm")
    draw.text((left, FIGURE + 22), name, font=font(48, "Bold"), fill=TEXT)
    size = 28
    while font(size).getlength(role) > CELL[0] - left - 14:
        size -= 1
    draw.text((left, FIGURE + 92), role, font=font(size), fill=CYAN)
    size = 25
    while font(size, "Regular").getlength(does) > CELL[0] - left - 14:
        size -= 1
    draw.text((left, FIGURE + 136), does, font=font(size, "Regular"), fill=MUTED)
    return out


def sheet(name: str, title: str, cells: list, columns: int) -> None:
    gap = 12
    rows = -(-len(cells) // columns)
    out = Image.new("RGB", (columns * (CELL[0] + gap) + gap, TOP + rows * (CELL[1] + gap)), BACK)
    ImageDraw.Draw(out).text((28, 26), title, font=font(48, "Bold"), fill=TEXT)
    for i, picture in enumerate(cells):
        out.paste(picture, (gap + i % columns * (CELL[0] + gap), TOP + i // columns * (CELL[1] + gap)))
    SHEETS.mkdir(parents=True, exist_ok=True)
    out.save(SHEETS / name, quality=88)
    print(SHEETS / name, out.size)


def portraits() -> Image.Image:
    heroes = [hero[0] for hero in FIRST + NEW]
    out = Image.new("RGB", (SMALL * COLUMNS, SMALL * -(-len(heroes) // COLUMNS)), PANEL)
    for i, id_ in enumerate(heroes):
        one = Image.open(SOURCE / f"{LOOKS.get(id_, id_)}_bust.webp").convert("RGB").resize((SMALL, SMALL), Image.LANCZOS)
        out.paste(one.filter(ImageFilter.UnsharpMask(1.2, 60, 2)), (i % COLUMNS * SMALL, i // COLUMNS * SMALL))
    return out


def main() -> None:
    portraits().save(GAME, quality=88, method=6)
    now = [("", *hero[1:]) if hero[0] == "harrier" else hero for hero in FIRST] + NEW
    done = [("harrier_3b", *hero[1:]) if hero[0] == "harrier" else hero for hero in FIRST] + NEW
    sheet("heroes_approved.jpg", "The 14 heroes, looks approved on 2026-12-26", [cell(str(i + 1), hero) for i, hero in enumerate(done)], 5)
    sheet("heroes.jpg", "Heroes: ideas, not in the game yet", [cell(str(i + 1), hero) for i, hero in enumerate(FIRST)], 4)
    sheet("heroes_14.jpg", "All 14 heroes: ideas, not in the game yet", [cell(str(i + 1), hero) for i, hero in enumerate(now)], 5)
    sheet("harrier_options.jpg", "Harrier, front line: three new ideas", [cell(option[1], (option[0], option[2], "Harrier leads Aegis Walkers", option[3]), False) for option in OPTIONS], 3)


if __name__ == "__main__":
    main()
