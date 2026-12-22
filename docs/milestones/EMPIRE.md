# The empire game on the phone: plan

Started 2026-12-22 (D-048). The map and the base come before more lane battles. `docs/GAME_DIRECTION.md` has what the owner asked for. Where that is silent, `docs/BUILD_PROMPT.md` decides ("Base, buildings and progression", "PvP raids", "Sector map", "Servers, clans and chat").

**Done when** the owner can, on a phone with no server: open to their base, collect, upgrade, train, scout a rival on the map, attack it, recall a march, set up a camp, reinforce a guildmate, be attacked, heal, and switch a boost; close the app and come back to the right state.

## Pieces

| Piece | Files | Owner |
| --- | --- | --- |
| Rules: state, time, fights, rivals and guildmates | `client/empire/`, `config/balance/empire.json` and its schema, tests | Rules agent |
| Map: the screen, its art, marches moving, orders | `client/scenes/world.*`, `client/game/world/`, `client/art/world/` | Map agent |
| Base: the screen, its art, building panels, training, reports, navigation, `en.json` | `client/scenes/base.*`, `client/game/base/`, `client/art/buildings/` | Base agent |

## The contract: `client/empire/empire.gd`

Pure logic, `extends RefCounted`, no nodes. Integers only. Time is passed in as whole seconds, never read from a clock, so tests and catch-up after the app was closed are the same code. The same state, commands and times always give the same result. It moves behind the server later (build prompt pillar 6), so screens only read state and send commands.

- `new_game(config: Dictionary, seed: int, now: int)`, `restore(saved: Dictionary, now: int) -> String`, `save() -> Dictionary`
- `advance(now: int) -> Array`: events since the last call, each `{"at", "kind", ...}`: `built`, `trained`, `healed`, `march_arrived`, `march_home`, `battle`, `scouted`, `scouted_by`, `attack_incoming`, `reinforced`, `camp_set`, `boost_ended`
- Reads, all plain Dictionaries and Arrays:
  - `resources() -> {id: {"amount", "cap", "per_hour", "safe"}}`
  - `buildings() -> [{"id", "type", "level", "slot", "upgrade_ends", "upgrade_cost", "upgrade_s", "blocked"}]` (`blocked` is "" or a reason key)
  - `troops() -> {unit_id: {"home", "away", "wounded", "sheltered", "training", "training_ends"}}`
  - `world() -> {"width", "height", "sites": [{"id", "kind", "x", "y", "level", "owner", "name", "known"}]}`; kinds: `home`, `rival`, `guild`, `nest`, `monster`, `deposit`, `camp`, `rift`
  - `marches() -> [{"id", "owner", "order", "from", "to", "x", "y", "departs", "arrives", "army", "phase"}]`; phases: `out`, `busy`, `back`
  - `reports() -> Array`, newest first; `boosts() -> [{"id", "active", "ends", "ready_at"}]`; `guild() -> Array`
- Reads the map needs:
  - `preview(order, target, army) -> {"seconds", "supply", "supply_limit", "carry", "blocked"}`: what `send` would do, without sending
  - `march_slots() -> {"used", "max"}`
  - a site's `known` is its last scout report: `{}` or `{"at", "army", "towers", "resources", "boosts"}`; deposits also have `resource`, monsters `alien`
  - site `x`, `y` are whole tiles; a march's `from` and `to` are `[x, y]` tiles, with `from_site` and `to_site` ids ("" for bare ground), and its own `x`, `y` are thousandths of a tile
  - `marches()` includes others' marches, with the owner's site id in `owner`; the army of one that isn't yours stays hidden unless your scouts or Watchtower would know it
- Reads the base needs:
  - tap to collect: each producer in `buildings()` has `waiting` and `waiting_cap` (it stops there, about 8 hours of production); the command `collect(building_id)` moves it to resources, up to the storage cap. A new game starts with some waiting. Raiders can take what is waiting, so it isn't a safe store
  - `buildable() -> [{"type", "cost", "build_s", "blocked"}]`
  - `trainable() -> [{"unit", "building", "cost", "train_s", "max", "blocked"}]`: `max` is the most `train` would accept now
  - `hospital() -> {"beds", "wounded", "heal_cost", "heal_s", "heal_ends", "blocked"}`
- Added while building the rules:
  - `REASONS` lists every reason key, `WHYS` every key in a battle report's `why` with its arguments
  - every report has `id`, `at`, `kind` (`battle`, `scout`, `scouted_by`, `gather`), `site`, `site_kind`, `place` and `read` (`read_report(id)` sets it). A battle adds `attacking`, `won`, `them` {`site`, `name`, `level`}, `sides` {`you`, `them`: {unit or tower id: {`sent`, `lost`, `wounded`, `damage`}}}, `strength`, `breach`, `base_damage_bp`, `loot` (taken from you when `attacking` is false), `overrun`, `revenge` and `why`: [{`key`, `args`}], one to three, most important first. A scout report adds `known`
  - a march also has `hostile` (on its way to attack you), `army_known`, `load`, `wounded`, `commander`, and `ends` for one that gathers, camps or reinforces
  - `status()` has the Nexus level, Integrity, protection, builders, army size and towers; `shelter_room() -> {"supply", "limit"}`
  - more events: `boost_started`, `overrun`, `guild_attacked` (a guildmate needs help); `attack_incoming` has `march`, `from_name`, `target`, `arrives` and the known part of `army`
  - `preview` of an attack also has `odds_bp`: the army against the last scout report and nothing newer (10000 is even, more is better, -1 without a report or an army)
  - `help() -> {"blocked", "coming": [march ids]}` and the command `call_help()`: asks guildmates who can be there in time to reinforce the base against the attack on its way
  - `ranking() -> {"boards": [{"id": "power" | "raids" | "rift", "rows": [{"rank", "site", "name", "kind", "level", "score"}]}]}`: the player, rivals and guildmates, best first
  - a battle report on your base has `loot_waiting`: the part of `loot` that was still in the producers
  - who wins an attack on a deposit works it: the march's order becomes `gather`
  - boosts are `war_note` and `ward_note`; `set_boost("")` stops the note. Glass is a third resource, `glass`
- Commands, each returning "" or a reason key: `upgrade(id)`, `build(type, slot)`, `train(unit, count)`, `heal()`, `send(order, target, army)`, `recall(march_id)`, `shelter(army)`, `unshelter()`, `set_boost(id)`
- Orders for `send`: `attack`, `scout`, `gather`, `camp` (target is a tile), `reinforce`. Recalling a camp or a reinforcement brings it home.

- The Rift and commanders (`docs/GAME_DIRECTION.md`), after the rest of the contract works:
  - `commanders() -> [{"id", "level", "xp", "xp_next", "passive", "ability", "busy"}]`; `send` takes one as an optional last argument
  - `rift() -> {"level", "best", "stage", "difficulty_bp", "first_clear", "repeat", "yield_per_hour", "waiting"}`
  - `finish_rift(level, commander, result) -> Dictionary` of what was earned; `collect_rift()`

A fight resolves by itself from unit types (the build prompt's cycle), numbers, towers, walls and boosts, and returns a report a player can learn from. The special enemy on the map (`rift`) and the Rift Gate building open the existing lane stages.

First version: the twelve buildings listed in `docs/GAME_DIRECTION.md`. Numbers come from the build prompt where it has them; the rest are knobs in config, marked provisional.
