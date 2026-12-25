"""The art drawn in code (D-031, D-032, D-042): the sprites in client/art/ are current,
use only what Godot's SVG importer draws, import at the agreed scale, and the
class colors stay apart for color-blind players."""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools" / "art"))
import build_art  # noqa: E402
import color_check  # noqa: E402
import sprites  # noqa: E402

ART = REPO / "client" / "art"
SVG_NS = "{http://www.w3.org/2000/svg}"

# What the sprites may use: plain shapes, gradients and opacity. Godot rasterizes
# SVG with ThorVG at import time; filters, patterns, masks, clipping, images and
# text are left out so every sprite looks the same in the game as in a browser.
ALLOWED_TAGS = {"svg", "defs", "g", "path", "circle", "ellipse", "rect", "radialGradient", "linearGradient", "stop"}
ALLOWED_ATTRS = {
    "xmlns", "width", "height", "viewBox", "id", "d", "cx", "cy", "r", "rx", "ry", "x", "y", "x1", "y1", "x2", "y2",
    "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-dasharray", "opacity",
    "transform", "offset", "stop-color", "stop-opacity",
}


def sprite_paths():
    return sorted(ART.rglob("*.svg"))


def test_client_art_is_current():
    assert build_art.problems() == []


def test_every_sprite_and_icon_is_generated():
    files = build_art.expected_files()
    for faction, cast in sprites.FACTIONS.items():
        for key, _name, _kind, _draw, _scale in cast:
            assert f"aliens/{faction}/{key}.svg" in files
    for key, _name, _draw in sprites.TOWERS:
        assert f"towers/{key}.svg" in files
    for key, _name, _kind, _draw, _scale in sprites.UNITS:
        assert f"units/{key}.svg" in files
    for kind in sprites.CLASSES:
        assert f"icons/{kind}.svg" in files


@pytest.mark.parametrize("path", sprite_paths(), ids=lambda p: p.relative_to(ART).as_posix())
def test_sprite_uses_only_what_godot_draws(path):
    root = ET.fromstring(path.read_text(encoding="utf-8"))
    ids = set()
    refs = set()
    for el in root.iter():
        tag = el.tag.replace(SVG_NS, "")
        assert tag in ALLOWED_TAGS, f"{tag} isn't drawn the same by Godot"
        for attr, value in el.attrib.items():
            assert attr in ALLOWED_ATTRS, f"{tag} has {attr}"
            refs.update(re.findall(r"url\(#([^)]+)\)", value))
        if "id" in el.attrib:
            assert el.attrib["id"] not in ids, f"duplicate id {el.attrib['id']}"
            ids.add(el.attrib["id"])
    assert refs <= ids, f"undefined references: {sorted(refs - ids)}"
    # Centered on (0, 0), as the game places sprites by their center.
    x, y, w, h = (float(v) for v in root.attrib["viewBox"].split())
    assert (x, y) == (-w / 2, -h / 2)
    assert (root.attrib["width"], root.attrib["height"]) == (sprites.f(w), sprites.f(h))


@pytest.mark.parametrize("path", sprite_paths(), ids=lambda p: p.relative_to(ART).as_posix())
def test_sprite_imports_at_the_agreed_scale(path):
    """Two texture pixels per unit (200 px a tile), three for the small icons,
    so sprites stay sharp on 1080-px-wide phones, where a tile is 120 px. A building's
    shadow is soft: half a pixel per unit does, at a sixteenth of the memory."""
    imp = path.with_name(path.name + ".import")
    assert imp.exists(), f"commit {imp.relative_to(REPO)} (import the client in Godot)"
    params = dict(line.split("=", 1) for line in imp.read_text(encoding="utf-8").splitlines() if "=" in line and not line.startswith("["))
    want = "3.0" if path.parent.name == "icons" else "0.5" if path.stem.endswith("_shadow") else "2.0"
    assert params.get("svg/scale") == want
    assert params.get("mipmaps/generate") == "true"
    assert params.get("compress/mode") == "0"  # lossless


def test_palette_matches_the_ui_kit():
    """client/ui/ui_kit.gd predates the generated palette; their shared colors must agree."""
    kit = (REPO / "client" / "ui" / "ui_kit.gd").read_text(encoding="utf-8")
    kit_colors = dict(re.findall(r"const (\w+) := Color\([^)]*\)\s+# (#[0-9a-f]{6})", kit))
    same = {"GROUND": sprites.GROUND, "PANEL": sprites.PANEL, "TEXT": sprites.TEXT, "MUTED": sprites.MUTED,
            "CYAN": sprites.YOU, "TEAL": sprites.CLAN, "AMBER": sprites.RIVAL}
    for name, value in same.items():
        assert kit_colors[name] == value, name


def test_names_match_the_balance_config():
    """Each alien, tower and class in config/balance/ has its sprite, icon and color."""
    balance = REPO / "config" / "balance"
    enemies = json.loads((balance / "enemies.json").read_text(encoding="utf-8"))["enemies"]
    towers = json.loads((balance / "towers.json").read_text(encoding="utf-8"))["towers"]
    counters = json.loads((balance / "counters.json").read_text(encoding="utf-8"))["counters"]
    for faction, cast in sprites.FACTIONS.items():
        assert {(e["id"], e["class"]) for e in enemies} == {(key, kind) for key, _n, kind, _d, _s in cast}, faction
    assert {t["id"] for t in towers} == {key for key, _n, _d in sprites.TOWERS}
    for row in counters.values():
        assert set(row) == set(sprites.CLASSES)


def test_the_game_shows_a_faction_that_exists():
    """One line in client/game/art.gd picks the aliens' look (D-042)."""
    art = (REPO / "client" / "game" / "art.gd").read_text(encoding="utf-8")
    found = re.findall(r'^const FACTION := "(\w+)"$', art, re.M)
    assert len(found) == 1 and found[0] in sprites.FACTIONS
    assert sorted(p.name for p in (ART / "aliens").iterdir()) == sorted(sprites.FACTIONS)


@pytest.mark.parametrize("faction", sprites.FACTIONS)
def test_every_alien_has_a_yellow_core_and_its_class_light(faction):
    for key, _name, kind, draw, _scale in sprites.FACTIONS[faction]:
        drawing = draw()
        assert "url(#coreLight)" in drawing or "url(#eyeHalo)" in drawing, key
        assert sprites.CLASSES[kind]["color"] in drawing, key


def test_factions_share_no_drawing():
    drawings = [draw() for cast in sprites.FACTIONS.values() for _k, _n, _c, draw, _s in cast]
    assert len(set(drawings)) == len(drawings)


def test_raid_units_cover_the_build_prompt():
    """docs/BUILD_PROMPT.md, "Raid units": one unit for each class."""
    assert {key: kind for key, _n, kind, _d, _s in sprites.UNITS} == {
        "trooper_squad": "swarm", "hornet_gunship": "air", "aegis_walker": "shielded",
        "ghost_infiltrator": "cloaked", "bulwark_mech": "armored", "breacher_titan": "titan"}


def test_what_changes_sides_is_drawn_in_cyan_only():
    """client/game/art.gd's livery turns cyan to a rival's amber, so amber drawn in would stay amber for both."""
    drawings = {key: sprites.whole_unit(key) for key, *_rest in sprites.UNITS}
    drawings |= {key: draw() for key, _n, draw in sprites.TOWERS}
    drawings |= {"base": sprites.tower_base(), "pad": sprites.pad() + sprites.pad_light(), "pad_light": sprites.pad_light(), "core": sprites.core(),
                 "wall": sprites.wall(), "dome": sprites.dome()}
    for key, drawing in drawings.items():
        # The Plasma Torch is all metal and heat; its base carries the side.
        assert key == "plasma_torch" or sprites.YOU in drawing or "url(#coreGlow)" in drawing, key
        assert sprites.RIVAL not in drawing, key


def test_the_sector_map_shows_sides_twice():
    """What belongs to a side is cyan for the game to turn, and each side has a badge with its own shape."""
    import world
    for name in world.SIDED:
        drawing = world.SPRITES[name][0]()
        assert sprites.YOU in drawing and sprites.RIVAL not in drawing, name
    badges = [world.icon(side) for side in ("yours", "guild", "rival", "chorus", "danger")]
    assert len(set(badges)) == len(badges)
    # And the sides' colors stay apart from each other and from danger, though less than the classes do.
    sides = {"you": sprites.YOU, "guild": sprites.CLAN, "rival": sprites.RIVAL, "chorus": sprites.HIVE, "danger": sprites.DANGER}
    assert color_check.pairs(sides)[0][0] >= 10.0


def test_light_cells_match_the_game():
    """client/game/art.gd's cells lie inside fx/light.svg at its import scale, without overlapping."""
    root = ET.fromstring((ART / "fx" / "light.svg").read_text(encoding="utf-8"))
    width, height = (2 * float(root.attrib[side]) for side in ("width", "height"))
    art = (REPO / "client" / "game" / "art.gd").read_text(encoding="utf-8")
    cells = [tuple(map(float, m)) for m in re.findall(r"^const [A-Z]+ := Rect2\((\d+), (\d+), (\d+), (\d+)\)", art, re.M)]
    assert len(cells) == 9
    assert all(x + w <= width and y + h <= height for x, y, w, h in cells)
    assert len({(x // 200, y // 200) for x, y, _w, _h in cells}) == 8  # the solid patch shares the puff's


def test_class_colors_stay_apart_for_color_blind_players():
    closest = color_check.pairs(color_check.class_colors())[0]
    assert closest[0] >= color_check.MIN_DISTANCE, closest


def test_color_difference_matches_published_values():
    # Sharma, Wu and Dalal (2005), table 1: pairs 1, 7, 17 and 25.
    cases = [((50.0, 2.6772, -79.7751), (50.0, 0.0, -82.7485), 2.0425),
             ((50.0, 0.0, 0.0), (50.0, -1.0, 2.0), 2.3669),
             ((50.0, 2.5, 0.0), (73.0, 25.0, -18.0), 27.1492),
             ((60.2574, -34.0099, 36.2677), (60.4626, -34.1751, 39.4387), 1.2644)]
    for a, b, want in cases:
        assert color_check.ciede2000(a, b) == pytest.approx(want, abs=1e-4)


def test_color_vision_simulation_keeps_greys_grey():
    for vision in color_check.VISION:
        out = color_check.simulate([0.5, 0.5, 0.5], vision)
        assert out == pytest.approx([0.5, 0.5, 0.5], abs=0.01), vision


def test_the_regions_pictures_are_there_and_logged():
    """Every AI-made picture of the region has its prompt, and the asset log names them."""
    prompts = json.loads((REPO / "tools/art/region/prompts.json").read_text())
    made = prompts["pictures"]
    folder = REPO / "client/art/region"
    sheet = json.loads((folder / "places.json").read_text())
    for name in made:
        assert (folder / f"{name}.webp").is_file() or (folder / f"places/{name}.webp").is_file() or name in sheet or name == "swarm", name  # the beasts are on vehicles.webp
    painted = {file.stem for file in (REPO / "tools/art/region/paint").glob("*.webp")}
    assert painted == set(prompts["paint"]) == {file.stem.split("_")[0] for file in (folder / "forts").glob("*.obj")}
    log = (REPO / "docs/ASSET_LOG.md").read_text()
    assert "tools/art/region/paint/" in log
    for name in ("places/", "places.webp", "ground.webp", "cliff.webp", "rocks.webp", "sky.webp", "vehicles.webp", "forts/", "forts.webp", "ships.webp", "forts_ground.webp"):
        assert f"client/art/region/{name}" in log, name
    assert "client/art/world/fallen_ship.webp" in log


def test_the_map_and_its_builder_agree_on_bases():
    """Gates and stages of growth are in the game and in the script that builds the models."""
    game = (REPO / "client/game/region/forts.gd").read_text()
    builder = (REPO / "tools/art/region/sites.py").read_text()
    grows = [re.search(r"GROWS[^=]*= [\[(]([\d, ]+)", text)[1] for text in (game, builder)]
    assert grows[0] == grows[1]
    ways = [float(a) for a in re.search(r"GATES: Array = \[([^]]+)", game)[1].split(",")]
    built = [float(a) for a in re.search(r"for a in \(([^)]+)\)\]  # the breaches", builder)[1].split(",")]
    assert ways == [-a for a in built]


def test_the_map_and_its_builder_agree_on_how_a_ship_lies():
    """The furrow runs the same way in the model and where the game keeps it off the canyons."""
    game = re.search(r"SHIPS: Dictionary = \{([^}]+)\}", (REPO / "client/game/region/forts.gd").read_text())[1]
    builder = re.search(r"HALVES = \{(.+?)\}", (REPO / "tools/art/region/ship.py").read_text())[1]
    lies = {kind: -float(way) for kind, way in re.findall(r'"(\w+)": (-?[\d.]+)', game)}
    assert lies == {kind: float(way) for kind, way in re.findall(r'"(\w+)": \((-?[\d.]+),', builder)}
    assert len(lies) == 2
