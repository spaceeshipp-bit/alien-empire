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
  - `world() -> {"width", "height", "sites": [{"id", "kind", "x", "y", "level", "owner", "name", "known"}]}`; kinds: `home`, `rival`, `guild`, `nest`, `monster`, `deposit`, `camp`, `rift`, `gate`, `citadel`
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
  - a lost attack that did too little to count as a hit tells only of those it killed: `sides.them` has those alone, and `towers` is `{}`
  - every battle report has `no_bed` {unit: n}: wounded of yours who died because the Hospital was full. For an army away from home it fills in when that army is back, and the report is unread again. Your attacks have `scouted`: whether you had a fresh report on the place when the army left. Attacks on your base have `integrity`: what is left after it, 0 if it was overrun
  - who wins an attack on a deposit works it: the march's order becomes `gather`
  - **the Chorus marches on the base** (the build prompt's base invasions): `invasion() -> {"coming", "first", "level", "departs", "arrives", "army" (alien id: n), "strength" {"you", "them"} as things stand now, "reward", "next_at", "blocked"}`, and while one is coming `x`, `y`, the nest it comes from. `call_invasion()` has one set out now, at most every 2 hours. Events: `invasion_incoming` {arrives, first, army} and `invasion` {won, report, first}
    - the first sets out 10 to 11 minutes after a new game and takes 3; later ones come 8 hours after the last and take 10 minutes. None arrives more than an hour after the player last did something
    - it isn't in `marches()`. Guildmates, `call_help()`, the shelter and the Ward Note work as in a raid
    - its report is a battle report on `home` with `invasion` true and `them.site` "". `loot` is the reward, {} when lost
    - losing costs the reward and wounds. No resources, no Integrity, and nobody dies: those without a bed fight on
    - each one called in the 24 hours from the first call is 15% bigger than the last: `next_called_bp` in `invasion()` is the size of the next (10000 is the usual size). What they pay counts as a hunt for the reward taper
    - `reward` and `speedup_s` are what winning would pay now, the taper included; `called_supply` is the supply one called now would bring
    - about 90% of a full army at home holds one that comes by itself, and 40% the first time
  - a beginner can always start again: healing is free below Nexus 3 (`fight.heal_free_below_nexus`), units and Nexus 3 are cheap early (`early_cost_bp`), and no site at the door is above tier 2
  - **builder's choices the owner can change** (provisional): the cuts for hitting far weaker colonies and for hitting the same one again also shrink what the army can carry; a lost attack counts as a hit on a colony only if it did partial-breach damage or killed a quarter of the garrison's HP; marches are half as long at Nexus 1 and 2 (`march.early_travel_bp`)
  - **the whole base grows:** from Nexus 5, the next Nexus level needs every other building at the Nexus's level: `others_first`. Those that cost Chorus glass don't count
  - **ground costs upkeep:** each camp and gathering team takes 2% of the base's alloy production, a held gate 10%: `upkeep` in `resources()["alloy"]`, alloy an hour. It never goes below nothing in store
  - **fights on the way** (`field.gd`): `send("ambush", march_id, army)` meets a hostile march before it gets where it's going, as early as the army can. `preview` takes the same, with `odds_bp` when we know what that march is made of (`army_known`), else -1; `blocked` is `too_late` when no point of its way can be reached in time, and `odds_bp` is always -1. If the march turns round first, the ambush misses and goes home. Its report has `site` "", `site_kind` `march`, and `x`, `y` of the place. Rivals do the same to loaded marches of ours on their way home
    - every march has `to_march` (whom an ambush is after, "" for the rest) and `with` (the other march of a joint raid). A hostile one has `at_stake`: `alloy`, `energy` and `glass` that would be taken, `troops` in supply, and `site` (the camp, deposit or gate would be lost). It is {} for a raid on the base
    - `reinforce` also works on our own camps, gathering teams and gates. The helpers come home when the camp or team packs up
    - `prowl` in the config: a rival within 24 tiles may plan to come for a team, a camp or a gate, and sets out once 20 to 55% of its time there (of 2 hours at most) has passed, when there's something to take. It may meet a loaded march on its way home at once. At most 3 an hour and 24 a day set out, and only while the player did something in the last half hour
  - **a night has a limit:** what the player loses to raids since they last did something, loot and dead troops, at home and out there, is counted together. Loot stops at 8 hours of production (`fairness.away_loss_max_h`). Once nine tenths of that are gone and the player has been away for an hour, rivals pick no new target of theirs and those on the way turn home. Only the dead of the last fight can go over it. The garrison of a throne isn't counted
  - **wrecks** (`wrecks.gd`): from Nexus 5, a Chorus ship comes down in two pieces about every 2.5 hours, seen 15 minutes before they open and open for 90. New site kind `wreck`, with `piece` (`hull` pays alloy and energy, `core` mostly glass), `opens_at`, `closes_at`, `pays` (all of it, for who holds the whole time), `owner`, `held_since` and, for ours, `stripped` (what we have so far)
    - `attack` it to take it: Chorus guard it until someone does. The march then has the order `hold` until it closes or is recalled. Earlier than `opens_at` it's `not_open`. It can be reinforced and scouted, and costs a held gate's upkeep
    - what the holder strips grows with the square of the time, up to what the army carries. It's safe only at home: a rival who takes the piece takes 60%. One may come every 10 minutes
    - none comes down while the player is away; one does 5 minutes after they're back. Events: `wreck_down`, `wreck_open`, `wreck_taken` {piece, by, name}, `wreck_closed`
  - **convoys:** scouting a deposit or wreck that a rival works also shows `holder`, `load` and `leaves_at` in `known`, and that march's load stays known on its way home. `send("ambush", ...)` works on it then, for 60% of the load. It ends protection, counts for the raid taper, and isn't allowed on someone 3 or more levels weaker
  - **the guild's goal** (`goals.gd`): `guild_goal() -> {"blocked", "id", "done", "yours" (our part of `done`), "need", "finished", "options": [{"id", "need", "reward", "speedup_s"}]}` and the command `pick_goal(id)`. `hunt`: beat nests and packs, for glass. `raid`: beat rivals at their bases or on the way, for alloy and energy. `hold`: minutes at wrecks and gates, for speed-ups. One at a time; picking another loses what was done. The next can be picked at once and needs half as much more for each one finished that day. Guildmates add a little. Event `goal_done`, also with `yours`
  - **joint raids:** two rivals of one guild may raid the base together. It counts as one raid of the day's 2. The second lands 30 seconds after the first, as its own fight with its own report, so breaking one on the way leaves only the other. Together each may bring 15% more than one march can carry (`joint_supply_bp`), both play the War Note, and the second can take 60% of the usual loot. Only while the player did something in the last half hour: a base left for the night faces one army at a time
  - a rival who takes a camp of ours keeps it, for up to 12 hours, until it's retaken; one who beats a gathering team takes up to 60% of its load and works the deposit
  - a report's reasons name `bad_matchups` or `good_matchups` only when the troops' match-ups differ by at least 15%
  - speed-ups are earned by winning fights and work on anything: `speedups() -> {"seconds"}` and the command `speed_up(what, id, seconds)`: `build` with a building id, `train` with a unit id, `heal` with "". It takes no more than the work needs. A battle report has the `speedup_s` it won
  - boosts are `war_note` and `ward_note`; `set_boost("")` stops the note. Glass is a third resource, `glass`
- The world (D-050 to D-052), all in config under `map` and `gates`:
  - `world(area = [])`: with `[x, y, width, height]` in tiles, only the sites there. It always has `width`, `height`, `land_radius` (the land is round around the middle), `canyons` [{`x`, `y`, `radius`}] and `bridges` [{`id`, `x`, `y`, `between` (two rings), `owner`}]
  - rings: 0 is the inner land around either citadel, 1 the middle, 2 the outer. Only bridges cross a canyon. A march's and a preview's `path` is its corner points, ends included, in thousandths of a tile; a march moves along it at one speed
  - **blocking a bridge:** whoever camps on one holds it. Marches not on the holder's side can't set out across it: they go another way, or get `no_way`. Marches already on their way, scouts and everyone going home pass, and the camp can be attacked from both sides. So nobody is trapped, and a block lasts as long as its camp
  - new kinds: `gate` (has `owner` and `held_since`; `attack` it, `reinforce` it when your side holds it, order `hold` for who took it) and `citadel` (`war_voice`, `ward_voice`; `sealed`). The Chorus's dead at a gate stay dead for 6 hours, so several attacks wear it down. Event `gate_taken`
  - every site has a `region`, only a name so far
  - no base stands within 6 tiles of another. Marches go slowly for the first 10 tiles and faster after
- **Room on the map.** At the start and when something comes back: 8 tiles between two bases, 5 between a base and anything else, 4 between any other two, and nothing within 13 of a citadel. Camps are free. Home is 31 tiles from its edge, just outside the big canyon. Short marches cost less per tile (14 s), so near targets take about as long as before
- **The Research Lab** (`lab.gd`, build prompt "Research"; numbers in config `lab`, provisional). New building `research_lab` from Nexus 2. It has one queue of its own; no builder waits for it
  - Four branches of three nodes, ten levels each, 1% a level. Level n needs the Lab at 2n; cost and time grow 1.35 times a level from 4 hours and 2,112 alloy and energy, and each Lab level makes research 2% faster
  - Weapons: `light_weapons` (Troopers, Hornets), `tech_weapons` (Ghosts, Aegis), `heavy_weapons` (Bulwarks, Titans): attack. Defense: `garrison`, `towers`, `walls` (and the Core). Raid: `carry`, `march_speed`, `field_care` (more of the fallen live). All of these go through the soft-capped pool. Economy: `production`, `build_speed`, `storage`, directly
  - `lab() -> {"level", "node" (running, or ""), "starts", "ends", "nodes" [{"id", "branch", "units", "level", "most", "bonus_bp", "step_bp", "cost", "seconds", "needs_lab", "blocked"}]}`, `research(node)`, `speed_up("research", "", seconds)`. New reason `lab_level`; event `researched` {node, level}
  - Rivals count as having 70% of what a Lab of their level allows
- **The war for the two thrones** (`wars.gd`, D-051; numbers in config `wars`, provisional):
  - **Guilds.** Every rival belongs to one of about five guilds of neighbors, equal in size. Members don't fight each other and raid together. `guilds() -> [{"id" ("ours" for the player's), "name", "members", "supply", "level", "throne"}]`; rivals and guildmates in `world()` have `guild`
  - **When.** A citadel is `sealed` until the first war, from day 21. Then each has a war every 7 days, three days apart, so one is on most days. A war is three windows of 3 hours, one a day, at the same hour, announced a day before. `set_war_hour(hour)` (0 to 23, in UTC) moves the wars after the one on now: on the phone the player picks the hour, online the world would
  - **The road.** To lay siege, a guild must hold one of the citadel's four relic gates: the two beside it or the two in no man's land. Each one more adds siege damage. A guildmate's camp near the target now shortens everybody's marches, not only its owner's
  - **The siege.** `send("siege", citadel_id, army, commander)` joins the guild's lines, from 30 minutes before a window opens. Every 15 minutes, all the marches in a guild's lines fight the garrison as one army. Recall works between rounds. Surviving attackers break the wall, by at most 40% a window whoever does it, shared by all guilds: from a full wall, no throne falls in under three windows. When the wall is gone, the guild that did the most of it rules, whoever struck last. Before the next war the wall half mends, and what each guild broke counts half
  - **Keeping it.** Members garrison it with `send("reinforce", citadel_id, army)`, all of them together. A guild rules at most one: a ruler can't lay siege to the other. Each war survived takes 10% off the ruler's wall, down to 60%, and adds 25% to its garrison's upkeep, up to double, and the ruler has no voice when defending the citadel. A war in which nobody came fades the voice by a fifth
  - **Ruling.** The voice (`bonus`) is every member's: attack and defense go into the soft-capped pool; march speed, healing and gathering apply directly, 10% each
  - **Everyone's part.** Being there gives war points: 10 for every round fought while troops of theirs are in the lines or the garrison, up to 3 more for damage, 10 for a step of works. At 40, 100 and 200 points in a war the player earns spoils (glass, speed-ups, commander experience, never alloy or energy) when it ends, win or lose, and half as much again if their guild rules
  - **Alloy.** `war_work(citadel_id)`: a step of rams for a guild that doesn't rule (8% siege damage in this war for the whole guild's line, six at most), or of wall for the one that does (3%, six at most). The first step costs three hours (four for wall) of the player's own alloy and energy production, the second twice that, and so on: nobody can afford every war in full. Half of those who fall go to the hospital. `fortify(march_id)`: a wall at our camp or gate, three steps of 10% defense for all who stand there, until it changes hands; the steps cost two, four and six hours of alloy production. Garrisons cost alloy production
  - `thrones() -> [{"id", "ruler" (guild id, "" for the Chorus), "ruler_name", "reign" (wars survived), "voice_bp", "bonus", "wall", "wall_max", "garrison" (supply), "gates" [ids], "state" (`sealed`, `quiet`, `announced`, `open`, `between`), "window" (1 to 3), "opens_at", "closes_at", "next_round", "sides" [{"guild", "name", "damage", "supply", "works_bp"}], "points", "yours" (our own part of the damage), "last" (our army's last round: "at", "attacking", "won", "lost", "wounded", "broke", "left"; or {}), "window_left", "picked", "next_spoils", "work" {"cost", "steps", "most", "blocked"}, "blocked" (why we can't lay siege, or "")}]`
  - `pick_war(citadel_id)`, or "": which throne our guildmates fight for, in its next war or the one on now. It is empty again after that war: without the player's word they stay home. They garrison ours without being told. A computer guild trains up for its war and does nothing else from four hours before a window
  - Computer guilds decide before each war whether they go for it (more of them the longer one guild rules), take a gate, march, and garrison what they win, with or without the player
  - Reasons: `no_gate`, `rules_one`, `works_full`. Events: `war_announced`, `war_open`, `war_closed`, `throne_taken` {throne, by, name, from}, `war_over` {throne, ruler, name, report, points, reward, speedup_s}. A war we had a part in files one more report when it ends, `kind` `war`. The rounds of one window are one battle report, `site_kind` `citadel` with `rounds` and "own" ("lost" and "wounded" of the player alone; the sides are the whole lines), that grows until the window closes
- Commands, each returning "" or a reason key: `upgrade(id)`, `build(type, slot)`, `train(unit, count)`, `heal()`, `send(order, target, army)`, `recall(march_id)`, `shelter(army)`, `unshelter()`, `set_boost(id)`
- Orders for `send`: `attack`, `scout`, `gather`, `camp` (target is a tile), `reinforce`. Recalling a camp or a reinforcement brings it home.

- The Rift and commanders (`docs/GAME_DIRECTION.md`), after the rest of the contract works:
  - `commanders() -> [{"id", "level", "xp", "xp_next", "passive", "ability", "busy"}]`; `send` takes one as an optional last argument
  - `rift() -> {"level", "best", "stage", "difficulty_bp", "first_clear", "repeat", "yield_per_hour", "waiting"}`
  - `rift_battle(level, commander) -> {"stage", "rift"}`: put `rift` into the spec `Stage.build_spec` makes, and the lane battle has the level's difficulty and the commander's bonus and ability (D-054). Send the ability with `queue_command("ability", tile)`; `ability_ready_tick` says when it's ready again
  - `finish_rift(level, commander, result) -> Dictionary` of what was earned; `collect_rift()`

A fight resolves by itself from unit types (the build prompt's cycle), numbers, towers, walls and boosts, and returns a report a player can learn from. The special enemy on the map (`rift`) and the Rift Gate building open the existing lane stages.

First version: the twelve buildings listed in `docs/GAME_DIRECTION.md`. Numbers come from the build prompt where it has them; the rest are knobs in config, marked provisional.
