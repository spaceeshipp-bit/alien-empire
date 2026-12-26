"""The game client's text: every string key the code asks for is in the table."""
import json
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CLIENT = REPO / "client"


def test_every_string_key_exists():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    used = set()
    for path in list((CLIENT / "game").rglob("*.gd")) + list((CLIENT / "scenes").glob("*.gd")):
        used |= set(re.findall(r'\b(?:S|Strings)\.t\("([a-z0-9_.]+)"', path.read_text(encoding="utf-8")))
    used = {key for key in used if not key.endswith(".")}  # "tower." + id: test_tower_names_cover_the_config
    assert used, "no string keys found"
    assert sorted(used - set(table)) == []


def test_tower_names_cover_the_config():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    towers = json.loads((REPO / "config" / "balance" / "towers.json").read_text(encoding="utf-8"))["towers"]
    assert [t["id"] for t in towers if f"tower.{t['id']}" not in table] == []


def test_targeting_names_cover_the_schema():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    schema = json.loads((REPO / "config" / "schema" / "towers.schema.json").read_text(encoding="utf-8"))
    rules = schema["$defs"]["tower"]["properties"]["targeting"]["enum"]
    assert rules and [r for r in rules if f"targeting.{r}" not in table] == []


def test_alien_and_stage_names_cover_the_config():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    balance = REPO / "config" / "balance"
    enemies = json.loads((balance / "enemies.json").read_text(encoding="utf-8"))["enemies"]
    stages = json.loads((balance / "stages.json").read_text(encoding="utf-8"))["stages"]
    assert [e["id"] for e in enemies if f"enemy.{e['id']}" not in table] == []
    wanted = [f"stage.{s['id']}{part}" for s in stages for part in ("", ".hint")]
    assert [key for key in wanted if key not in table] == []


def test_every_targeting_rule_has_a_short_name():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    rules = {key.split(".")[1] for key in table if key.startswith("targeting.")}
    assert rules >= {"first", "strongest", "weakest", "fastest"}
    assert [r for r in sorted(rules) if f"targeting.{r}.short" not in table] == []


def test_the_sector_map_has_words_for_everything():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    orders = ["attack", "scout", "gather", "camp", "reinforce"]
    wanted = [f"world.order.{o}" for o in [*orders, "base", "rift"]] + [f"world.sent.{o}" for o in orders]
    wanted += [f"world.march.{o}{busy}" for o in orders for busy in ("", ".busy")] + ["world.march.back"]
    wanted += [f"world.deposit.{r}" for r in ("alloy", "energy", "glass")]
    wanted += [f"world.about.{k}" for k in ("home", "rival", "guild", "nest", "monster", "deposit", "camp", "rift", "ground")]
    wanted += [f"world.kind.{k}" for k in ("rival", "guild", "nest", "camp", "rift")]
    wanted += [f"world.whose.{w}" for w in ("yours", "guild", "rival", "chorus", "nobody")]
    wanted += ["world.army.strong", "world.army.weak"]
    assert [key for key in wanted if key not in table] == []


def test_the_heroes_portraits_are_in_the_rules_order():
    """The sheet is made by tools/art/heroes.py and cut up by hero_portrait.gd: both must go by the rules' order."""
    rules = json.loads((REPO / "config" / "balance" / "empire.json").read_text(encoding="utf-8"))["commanders"]
    ids = [row["id"] for row in rules["list"]]
    order = re.search(r"const ORDER := (\[.*\])", (CLIENT / "game" / "hero_portrait.gd").read_text(encoding="utf-8"))
    assert json.loads(order.group(1)) == ids
    tool = (REPO / "tools" / "art" / "heroes.py").read_text(encoding="utf-8")
    assert re.findall(r'^    \("([a-z]+)", "[A-Z]', tool, re.M)[:len(ids)] == ids


def test_texts_take_the_word_for_heroes_from_one_place():
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    said = [key for key, text in table.items() if re.search(r"\b(hero|heroes|champions?)\b", re.sub(r"\{.*?\}", "", text), re.I)]
    assert sorted(said) == ["word.hero", "word.heroes"]


def test_the_base_has_words_for_everything():
    """The rules' refusals and reasons are checked in Godot (client_tests.gd); these come from the config."""
    table = json.loads((CLIENT / "strings" / "en.json").read_text(encoding="utf-8"))["strings"]
    balance = REPO / "config" / "balance"
    empire = json.loads((balance / "empire.json").read_text(encoding="utf-8"))
    buildings = [b["id"] for b in empire["buildings"]]
    assert len(buildings) == 13
    wanted = [f"building.{b}{part}" for b in buildings for part in ("", ".about")]
    wanted += [f"news.{n}" for n in ("built", "trained", "battle.won", "battle.lost", "scouted", "scouted_by", "guild_attacked", "overrun")]
    wanted += [f"research.{n['id']}{part}" for n in empire["lab"]["nodes"] for part in ("", ".about")]
    wanted += [f"research.branch.{n['branch']}" for n in empire["lab"]["nodes"]] + ["news.researched"]
    wanted += [f"guide.{step}" for step in ("collect", "upgrade", "train", "send_scout", "send_attack")]
    wanted += [f"answer.{a}" for a in ("help", "shelter", "ward", "recall")]
    wanted += [f"region.{r["id"]}" for r in empire["map"]["regions"]] + ["lost.save_version", "lost.save_damaged"]
    wanted += [f"ranks.{b}{part}" for b in ("power", "raids", "rift") for part in ("", ".about")]
    assert [key for key in wanted if key not in table] == []


def test_every_building_has_its_looks():
    empire = json.loads((REPO / "config" / "balance" / "empire.json").read_text(encoding="utf-8"))
    art = CLIENT / "art" / "buildings"
    missing = [f"{b['id']}_{look}" for b in empire["buildings"] for look in (1, 5, 10, 15)
               if not any((art / f"{b['id']}_{look}{kind}").exists() for kind in (".webp", ".png", ".svg"))]
    assert missing == []
