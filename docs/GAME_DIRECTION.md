# Game direction: map and base first (draft)

Status: draft, 2026-12-22. The first section is what the owner said. Everything after it is the builder's proposal; the owner can change any of it. The build prompt already had the map, scouting, marches, garrisons, reinforcements and AI rivals, only later in its order (D-048). It changes the order of work in `docs/BUILD_PROMPT.md`, whose source is the owner's own doc; that copy changes when the doc does.

## What the owner said

- The game is a tower defense 4X map game in the style of mobile empire games. The lane battles are a mini-game inside the base, or a battle sequence for a special type of enemy.
- Attack and defense between players happen outside the base, seen from above.
- Troops aren't steered in real time. They take orders: attack, recall, retreat to base, set up camp, and reinforce members of your guild.
- Troops can hide, and go in and out of the base to heal. The base turns on defense and aggression bonuses.
- Players send out scouts.
- Attacks vary by the troops and vehicles trained in the base.
- The base has a wide variety of buildings that are critical and special to this game.
- The tower defense is a game inside the base. Its levels get harder and harder, how strong your commanders are matters to it, and it produces resources and other items you need to succeed.
- This isn't a casual game. It should be tense and competitive, and it needs hours a day of real playing time: 3 to 5 on average, 8 to 12 for dedicated players (D-049).

## Proposed: what tense and competitive means here

- **Real stakes.** Lost fights cost troops, unsecured resources and ground. Wins are worth the risk.
- **Pressure you can read.** Incoming marches show a countdown. There is always an answer, and never time for all of them: reinforce, shelter, switch the note, recall an army, or strike back.
- **Hard choices.** Few march slots, so an army sent out is an army not at home. One note at a time. Scouts give away interest.
- **Contested ground.** The best deposits, nests and camp sites are few, and rivals want them.
- **Rivals worth fearing.** Computer rivals scout, pick counters, hit when your army is out, and remember who attacked them.
- **Standing.** Rankings by power, raids and Rift depth, for players and guilds, with seasons later.
- **Skill decides.** Scouting, timing and the right army beat a bigger careless one. Tense never means unfair: the build prompt's pillars and fairness targets, new-player protection and secured resources stay.
- The world map must look far better than the first version, which looked "cheap and cheesy". Zoomed out, it shows the whole world, its main points of interest, and a center that is fought over in the late game, months in. The realistic renders are the look to aim for, on a bigger and more spread-out map (D-050).
- The map must fit thousands of players without everyone crowded side by side (D-052).

## Proposed: the world

Outer, middle and inner land, as in the build prompt's rings, but the inner land now surrounds each of two citadels. Names are working names.

- **Outer ring:** new players start here, with small deposits, nests and rivals.
- **Middle ring:** strongholds, big deposits, resonance storms that slow and wound armies, and six relic gates that guilds capture and hold. Holding gates opens the way inward.
- **Inner ring:** the richest and deadliest ground, for late-game bases and guild camps.
- **Two citadels, not one center** (owner's decision, D-051), equal in size, reward and difficulty, the same distance from the outer ring:
  - **The War Voice, in the west:** its rulers fight and march better. Red, jagged, loud.
  - **The Ward Voice, in the east:** its rulers defend, heal and gather better. Pale, smooth, calm.
  - A guild can hold only one, so there are always at least two ruling guilds, each with something the other wants. Both open at the same time, months into a server's life.
  - Two relic gates stand by each citadel, and two more in no man's land between them, along with the canyon bridges. Both sides need those.
  - The bonuses count toward the soft-capped pool, last only while the citadel is held, and are never sold. Exact numbers wait for the balance agent.
- **Regions** differ in terrain and risk, seen in `docs/art/concept/world_two_thrones_labeled.jpg`: the Pale Waste, the Maze, the Glasswood, the Wound, the Ash Plains and the Crater Fields.
- **Land bridges** are the only ways between rings, so they are worth blocking, camping on and breaking through.

## Proposed: how a fight goes

1. Scout a target and get a report: troops, defenses, resources, active boosts. The target is warned.
2. Pick an army from what's trained, and march. Marches cross the map in real time and can be recalled.
3. The fight resolves on its own from troop types, numbers, commanders and boosts.
4. Survivors carry loot home. The wounded go to the Hospital.

A base whose owner is offline defends with the troops at home, guild reinforcements and any boost still running.

## Proposed: buildings

"Plan" means the building is in the build prompt already.

| Group | Building | Job | Source |
| --- | --- | --- | --- |
| Core | Command Nexus | Base level; unlocks and caps the rest | Plan |
| Economy | Alloy Extractor, Fusion Reactor, Xenite Refinery | The three resources | Plan |
| Economy | Warehouse | Storage; keeps a fixed amount safe from raids | Plan |
| Army | Barracks | Troopers and Ghosts | Plan |
| Army | Vehicle Factory | Aegis, Bulwark, Breacher | New |
| Army | Airfield | Hornets | New |
| Army | Hospital | Heals the wounded | Plan |
| Army | March Command | How many marches at once, and their size | New |
| Army | Command Academy | Commanders | Plan |
| Knowledge | Research Lab, Foundry | Research; better towers | Plan |
| Defense | Wall and Gate, tower pads, Defense Grid | What attackers must break | Grid in plan |
| Defense | Watchtower | Scouts, their reports, and warnings of incoming marches | New |
| Defense | Deep Shelter | Hides troops from attack and from scouts | New |
| Guild | Relay Hall | Holds guild reinforcements; calls guild attacks | New |

### Only in this game

| Building | Job |
| --- | --- |
| The Rift Gate | A tear into the abyss at the edge of the base. Lane battles against the Chorus happen here, and winning them brings home Chorus glass. |
| Resonance Chamber | Tunes Chorus glass to one note at a time: the War Note (aggression) or the Ward Note (defense). It takes time to switch, and scouts can hear which is playing. |
| Glassworks | Shapes Chorus glass into special gear for troops and towers. |
| Veil Spire | Shows false numbers to enemy scouts for a while. |
| Listening Post | Hears the Chorus on the map: finds hidden nests and warns of swarms. |
| Simulation Dome | Home of the two planned mini-games, Red Team and Par Drills. |

Chorus glass ties the side mode to the main game. It must stay inside the build prompt's rules: bonuses count toward the soft-capped pool, and none of it is sold.

## Proposed: the Rift, the tower defense inside the base

- **Levels without end.** Opened from the Rift Gate, one after another, each harder than the last. The four stages built so far are the first maps; later levels reuse and vary them, with a Cathedral every few levels.
- **Commanders carry you further.** You pick one for each level. Their strength boosts your towers, and their ability can be fired during the battle. Difficulty depends on the level alone, never on your commanders, so a stronger commander always helps.
- **Rewards.** A first clear pays the most: resources, Chorus glass, commander XP and sometimes a commander's shards. The deepest level cleared also sets an hourly yield the Rift Gate collects for you, so going deeper keeps paying.
- **The loop.** Rift battles strengthen commanders and pay for the army; the same commanders lead marches on the map; the map pays for upgrades that take you deeper.
- **Limits.** Repeats pay little, the yield has a cap, and commanders are never sold (build prompt). This replaces the rule that mini-games pay only from the daily budget (D-038, item 9) for the Rift; the owner's build prompt needs the same change.

## Proposed: the first version, on the phone only

- One map with the player's base, computer-run rivals and guildmates, monsters and resource spots.
- The five orders, scouts, and all six trained units.
- Twelve buildings: Command Nexus, Alloy Extractor, Fusion Reactor, Warehouse, Barracks, Vehicle Factory, Airfield, Hospital, Watchtower, Relay Hall, Resonance Chamber and the Rift Gate.
- Later: guild attacks, the other buildings, then real players online.
