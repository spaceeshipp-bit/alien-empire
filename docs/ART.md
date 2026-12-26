# Art

How the game looks and the rules its art follows. The art is drawn in code, with final art later (D-031). The previews are [`docs/art/cast_sheet.png`](art/cast_sheet.png) (the Chorus, which the game shows now) [`docs/art/cast_sheet_hive.png`](art/cast_sheet_hive.png) (the hive) and [`docs/art/cast_sheet_raid.png`](art/cast_sheet_raid.png) (raids).

## The look

- Top-down. Flat, bright shapes on dark ground, with glow (the build prompt's art direction).
- Portrait. Lanes run from the top of the screen to the Core at the bottom.
- Motion comes from code, not frame-by-frame animation: recoil, muzzle flashes, hit flashes, pulses, and each alien's own way of moving.
- The aliens: violet bodies with a glowing yellow core or eyes, and light in their class color. Each has its own silhouette, so they stay apart at phone size.
- Your towers: white-and-cyan machines on a dark octagonal base with a cyan rim and a bolted turntable, on machined pads.
- The ground: dark stone plates floating over a violet abyss. Its target picture is [`battle_chorus_abyss.jpg`](art/concept/battle_chorus_abyss.jpg).

### Two alien factions

The enemy ids, classes and stats are the same for both. `FACTION` in `client/game/art.gd` picks the look with one line. It is `"chorus"` for now; the owner decides whether the Chorus replaces the hive or joins it (D-042).

| Enemy id | Class | The Chorus | How it moves | The hive (walks with a bob) |
| --- | --- | --- | --- | --- |
| `swarmer` | Swarm | **Chime**: a ring of glass shards around a spark | Spins. A pack flies in three ranks across the lane, not in single file | Swarmer |
| `carapace_brute` | Armored | **Geode**: a boulder broken open on amethyst, fire in its cracks | Rolls the way it travels: a shader wraps its two sides around a ball | Carapace Brute |
| `shield_drone` | Shielded | **Bell**: a glass bell in a ringed bubble | Sways, with ripples under it | Shield Drone |
| `skimmer` | Air | **Ribbon**: one twisting wave of glass | Undulates (a small shader). A flight parts to either side of its route, so it doesn't cover the towers under it | Skimmer |
| `phaser` | Cloaked | **Lens**: a clear disc, seen by its rim | A faint shimmer until a Sensor Beacon reveals it, then solid in a cyan ring | Phaser |
| `hive_carrier` | Titan | **Cathedral**: organ pipes and spires around a furnace | Leans and sinks as it walks, sends out rings of sound, and carries its splinters around it (below) | Hive Carrier |

The Chorus breaks into glass splinters when killed; the hive bursts into sparks.

### The Cathedral

A Titan is 2.3 tiles across, so `client/game/titan_view.gd` gives it more than the others get:

- **Arrival:** it enters sunk to its door, then rises to its full height 0.8 tiles in, once its crown fits on the map. Three rings of sound and thrown-up crystal go with it, for about a second.
- **Wear:** at 75%, 50% and 25% health its sprite changes (`fx/cathedral_1.svg` to `_3.svg`): cracks open, spires snap, and more firelight leaks out. Glass flies each time.
- **Death:** its ruin sinks and fades in 0.9 seconds. The six Chimes it releases fly out of it, then keep to a ring; the sim has all six on one spot.
- **Staying out of the way:** it is drawn under towers and all other aliens. A hit makes it glint instead of flashing white, because something this big hit this often would strobe. Nothing flashes the whole screen.

### What the towers do to them

| Effect | How it looks |
| --- | --- |
| Slowed | Tinted cold blue, trailing blue light, and moving in slow motion |
| Revealed (cloaked aliens only) | Solid, ringed in cyan, with a flash when first caught |
| Marked | Four cyan corners around it |
| Ion Disruptor | A forked blue bolt |
| Flak Battery | A burst with puffs across its real splash radius, and a ring at the edge |
| Sensor Beacon | A cyan fan turning over its real range, with a thin rim. The fan is only for looks: the whole circle reveals and marks all the time |

Slows, reveals and marks come from `battle.status_view()`, four integers an alien. The map reads it every tick, and only while an Ion Disruptor or Sensor Beacon stands, or for as long after as the config lets an effect last.

### The ground

`client/game/ground.gd` works the ground out from a stage's layout, so every stage gets it without its own art, and a stage always looks the same:

- **Plates and abyss:** irregular plates, with some missing where no lane, pad or Core needs them. The mist and stars of the abyss show through.
- **Lanes:** dark channels with crisp magenta edges, arrows, and sparks running toward the Core. Lanes that cross or ring an island join up.
- **Tethers:** cyan lines from pad to pad. They go around lanes, and never lie along the air route.
- **Growths:** up to nine crystal clusters, glass curls and one rift, off the lanes, pads and tethers. Their glass is never yellow, because yellow marks an alien.

`setup()` takes one of three grounds. Lanes glow in the color of whoever walks them:

| Ground | When | Colony | Lanes | Stone and abyss |
| --- | --- | --- | --- | --- |
| `HOME` | Campaign | Cyan | Magenta | Blue-gray over violet |
| `RAIDED` | A rival attacks you | Cyan | Amber | As at home |
| `RIVAL_BASE` | You attack a rival | Amber | Cyan | Warm brown over embers |

### Raids

The raid screen (`client/scenes/raid.gd`, D-046) and the scouting screen show all of it.

- **Two liveries, one drawing.** Units, towers, pads, walls and the Core are drawn in cyan. `Art.livery("rival")` is a shared material that turns the cyan to amber and the pale plating to brass. A rival's units use `Art.unit_livery()`: a deeper amber with a bright amber outline, so the garrison stands out among yours. Never draw amber into one of these sprites (a tool test checks).
- **Portraits** (`client/art/portraits/`, `client/game/unit_portrait.gd`): the painted pictures of the same units on the base's and the map's screens, from 34 to 200 px. Steel stays steel for everyone; the lights and the frame take the color of whoever the unit belongs to. All six units have one; without one, a unit shows its drawn sprite. The tower battle and the raid use only the sprites. Made by `tools/art/units.py`.
- **Units** (`client/art/units/`, `client/game/unit_view.gd`) walk by how far they are moved, so a unit that stops stands still:

| Unit | Class | Looks like | Moves |
| --- | --- | --- | --- |
| Trooper Squad | Swarm | Four soldiers | Marches, and loses a soldier with each quarter of its health |
| Hornet Gunship | Air | Twin-rotor gunship | Rotors spin; its shadow falls far off |
| Aegis Walker | Shielded | Two-legged walker with a round emitter | Legs swing; its dome is drawn at its real radius, under the units and clear in the middle, so two domes over each other hide nobody |
| Ghost Infiltrator | Cloaked | Dark soldier breaking into squares | Flickers. Yours stay easy to follow, a rival's barely show until revealed |
| Bulwark Mech | Armored | Squat four-legged mech | Opposite legs step together |
| Breacher Titan | Titan | Tracked siege machine, 1.7 tiles | Treads run and the drill turns |

- **Damage** (`damage_view.gd`): scorches and cracks come up as health falls, smoke starts below half and flames below a quarter. Towers, walls and the Core share it, with a health bar.
- **Destroyed:** a tower leaves a split, burning plate, and a wall leaves rubble.
- **Disabled** by a Ghost: the tower's head goes dark and droops, static crawls over it, and a blue ring empties as the lockout runs out.
- **The Core falls** (`core_view.gd`): it pulls its light in, bursts, and is left dark and burning.

### The sector map (old look)

The map (`client/scenes/world.gd`, `client/game/world/`, D-048) uses the same stone and abyss, seen from much higher.

- **Ground** (`world_ground.gd`): islands of plates in square pieces. Pieces are made as they come near the screen, one a frame, and dropped again when far away. Each is two still meshes. Every site stands on stone, the edges fray into the abyss, and the stone turns violet toward the middle.
- **Sites** (`client/art/world/`, drawn by `tools/art/world.py`): a colony grows through four looks at levels 1, 4, 8 and 12: outpost, settlement, walled town, citadel. Nests have two sizes (the bigger from level 6). Deposits differ by shape: ingots, orbs, shards.
- **Whose it is shows twice:** by color and by the shape of the badge on its plaque. You are a cyan hexagon, your guild a teal shield, rivals an amber star, the Chorus a magenta shard. Cyan parts turn amber or teal by material (`world_art.gd`), like the raid art.
- **Marches** (`march_lines.gd`, `march_mark.gd`): a round frame with the unit that leads the army, a badge with the order and the time left. The line tells the order:

| Order | Line |
| --- | --- |
| Attack | solid, with chevrons |
| Scout | dots |
| Gather | short dashes |
| Set up camp | long dash, dot |
| Reinforce | two lines side by side |
| Coming home | faint dashes |

- **An attack on you** is never drawn like anything else: a wide red pulsing line, a red frame, rings closing in on your base, and a red arrow at the screen's edge when it's out of sight. Its frame has spikes, and the edges of the screen swell red, faster in the last 30 seconds. They never flash. An army you know nothing about shows a question mark.
- **Fights play where they happen** (`battle_show.gd`): about four seconds of fire while the counts run down, then the result. It is a replay of the report and decides nothing. A tap opens the report. The look is a first pass.
- **Contested ground:** a deposit someone works takes the color and badge of who holds it, with a bar on its plaque. Labels and cards have cut corners, not round ones.
- **Risk is said out loud:** the army picker warns when a target is unscouted or its report is old, and says what is left to defend home. Warnings carry a sign as well as a color.
- **Text thins out as you zoom out:** first names go, then levels; the badges stay.

### The map

The live map (`client/game/region/region_view.gd`, D-050 to D-052). The flat look described under "The sector map" stays in the Developer menu ("Map, old look") until a phone has proved this one; both answer to the same screen (`client/scenes/world.gd`) through `client/game/world/map_base.gd`. The target is `docs/art/concept/world_region_wide.jpg`.

- **The rules' world, never a picture of it.** The rules give the round canyons, the bridges, the edge and every place. `land_plan.gd` lets the canyons wander about their circles with gullies, and tears chasms in the empty land between, rolled from the spot they lie at. The rules know nothing of chasms: `way()` leads roads and armies around them and over the bridges.
- **Any size.** Land, roads, chasms and places are worked out for what's near the screen and forgotten again. A test runs it at 600 by 600 tiles with 3,000 bases.
- **The map looks toward the heart of the world.** For a base in the north the land is turned halfway round, so both citadels stand on everyone's horizon, each in its true direction.
- **Real height.** `land_form.gd` shapes plateaus, mesas in steps, ledges, craters, bridges and sheer walls: a light 3D mesh for each piece of 8 by 8 tiles, made on worker threads, coarser far away and with flat ground in big tiles. Light and shadow are worked out once, so the phone does no lighting.
- **The first look.** Nothing tall stands between a base and the canyon before it, the canyon is wider there, and a citadel past the edge of the screen stands at it, on its own side.
- **Regions differ** in how torn they are, how high their mesas stand, their craters and their tint (`REGIONS` in `region_view.gd`).
- **Roads** (`road_net.gd`) ring the canyons, cross the bridges, reach the citadels and tie each cluster of places to them. They are worn dirt tracks, never strips laid on the land:
  - Every spot of the land shifts whoever passes it, always the same way (`_winding()` in `land_plan.gd`), so roads and marches wind alike, side by side, the same for everyone. Straight only over bridges, calm near a rim.
  - They fork, and run into each other at a slant; none crosses square. They set out from a gate the way it faces, and spread there.
  - Their color is the ground's own, a little lighter. Edges, ruts and bare stretches hang on the spot in the land, so nothing repeats, and the ground's cracks stay visible.
- **Color:** dark gray-brown rock in gray haze; violet only in the depths and at what the Chorus owns.
- **High ground crumbles:** bays and spurs in its sides, a broken upper edge, and rubble at its foot.
- **Armies go around high rock** (`detour.gd`), in the picture only: where a way runs over a mesa, that stretch is laid anew on open ground. High rock stands back from every rim, so there is a way along it. Roads clear their own ground. Where the rules put a nest on a great road, or a nest or a stray pack on a brink, it is drawn beside it (`_step_aside()` in `region_view.gd`), and roads swing past nests (`_past()` in `road_net.gd`).
- **Armies are made of their own units** (`columns.gd`): a machine for each kind that marches, in the metal of the portraits, as many as its share of the army; haulers with whoever gathers, the four-legged runner for a scout (D-122). An army whose troops nobody has seen is a column of carriers.
  - Whose it is shows three ways: the machines' lamps and the light on the ground under them, the frame around the leading unit's picture, and the shape of the sign beside the time. `LIGHTS` in `world_art.gd` has the lamps' colors.
  - Machines, dust, beasts and the light on the ground, under places too, are one picture (`vehicles.webp`) and one draw; the leaders' pictures are one more (`badges.webp`).
  - **A walker that takes steps** is on by `walks` in `columns.gd` (D-121); off shows the still one. `walker.py` renders Hyper3D's model from the same 16 sides in 32 frames of a step (with 8 it looked jerky) into `vehicles_walk.webp`, under a copy of today's rows, so it stays one picture and one draw. A step covers `STEP` land units, so its feet stay where they're put; each in a column is at another point of its step. The ring in its neck is ours: from behind it shows whose it is.
  - **The scout runs** (`scout.py`): the same 32 frames and 16 sides, in the right half of that picture. A bound covers `LEAP` land units. After a new `walker.py` sheet, run `scout.py sheet <cells>` again.
  - They belong to the land: dark metal with the ground's own dust on it, the same sun as the rocks, a dark patch where they touch the ground. The owner's color stays in slits, visors and rings. None is wider than a fifth of a base, and a column never shows more of a kind than the army has.
  - Fights on the map (`battle_show.gd`) use the same machines, and a turret for any gun of a base. Shots, flashes, embers and smoke are the soft puff of the same picture, so they cost no draw of their own.
- **Nests keep off the brink.** One the rules put at a canyon's edge is drawn a little beside it, and armies go to where it's drawn (`_step_aside()` in `region_view.gd`). The rules know nothing of it.
- **One eye, one sun.** `lens.gd` looks down at 45 degrees and sets the 3D camera from the same numbers, so flat pictures (armies, strays, signs) stand exactly on the ground. The sun is in the upper left.
- **Air:** haze, banks of mist between near and far land, violet light in the depths, dust behind every column (small and thin close up, so it hides no base), a sea of cloud past the world's edge.
- **Signs** (`marks.gd`) are thin: a shape and a color for each side, a level, a name and a rule under them. Hexagon: you. Shield: guild. Star: rival. Shard: Chorus. Ring: gate. Red triangle: an attack on you. No sign covers another, a button or a battle; the least important gives way.
- **Places never cover each other** (`places.gd`). They are drawn bigger in the distance as landmarks, share the room when they're close, and where that leaves too little the one that matters less isn't drawn. 
- **Places are part of the land** (`forts.gd`), not pictures on it. Bases, pits, nests, gates, camps, rifts and wrecks are 3D models of 1,300 to 8,200 triangles up close, in four sizes; the smallest have 130 to 300. (Godot's own counter counts a model once, however many copies are drawn.) Every place of a kind is drawn at once.
  - `sites.py` has their shapes, from the kit in `kit.py`. A base is built on a seat, which gives its rock and its building ground: `crater` now, `mountain` as the other choice (`forts.py look home:mountain` shows it).
  - Their surfaces are painted. The map's camera never turns, so `forts.py look` renders each model from the player's eye, a painter works over that picture, `forts.py take` lines it up again (painters drift by a few pixels), and the bake lays it on the model. What the picture can't see keeps the baked light, brought to the paint's colors. `paint/` has the pictures.
  - Light and shadow are in the surface, since neither the sun nor the camera turns; there's no separate normal map. Bright saturated paint shines (alpha above a half), and the light in a bowl climbs its walls (`CLIMBS`).
  - Kinds differ by outline, not only by light: yours is round with a spire, a rival's is torn and staked around a furnace, a guild's is a hexagon of walls around a dome.
  - Bases grow at levels 4, 9 and 15 (`GROWS`, the same in `forts.gd` and `sites.py`). A point's red says which stage it belongs to; the shader folds away what isn't built yet.
  - The land's haze, tint and depth do the rest, so cliffs and rubble hide what's behind them. Right in front of a place nothing tall stands.
  - What lies below the ground is drawn just above it, in its own order, so the land needs no hole.
  - **The Fallen Ship** (D-070) is the rare look of a base: `look` says `fallen_ship` on its site; without it a base is a crater. `ship.py` has it in two ways to lie, and the map picks one by the site's id, or the one whose furrow keeps off the canyons (`Forts.lie()`). One model serves every side: the shader turns its blue light orange for a rival and green for a guild (`DYE`). It's a quarter wider than a crater, needs 0.9 of its width as open ground, and has its own surface sheet (`ships.webp`), loaded with the first one in sight. Fights for it play on the open ground behind it, since a hull fills the hole. From orbit it's a small ship in its owner's sign, and the card of the base shows a picture of it.
  - Each throws its shadow and lamplight on the ground around it (`forts_ground.webp`), and nests and rifts split it with burning cracks. Nothing falls on an open canyon.
  - Roads and armies go in and out through the gate that faces their way; `GATES` is the same in `forts.gd` and `sites.py`.
- **The war for a throne** (`throne_war.gd`) shows what `thrones()` says: the wall and its breaches, each guild's siege lines and their fire, and the ruler's banners. A guild has a color of its own and its first letter on its banner. From afar fire flickers at the citadel's foot while a window is open.
- **Orders** (`paths.gd`) keep the lines of the table above. An ambush is long dashes with chevrons. A bridge held against you is barred at both ends: a crossed barrier between two posts, so its shape says closed too, in the rival color. One your guild holds has no barrier. The army screen says when such a camp makes a march longer, and by how much (`game/world/detour.gd`).
- **Three ranges:** a fortress close up, the region with its horizon, and the world from orbit (`world_picture.gd`).
- **Enemies** carry crossed red blades beside their name, and sworn ones blades cut out of a red plate, so the two differ by shape (`_blades()` in `marks.gd`). Their signs find room before other rivals'. A gate of ours or a friend's counts down its garrison's last hour.
- **What the worst view costs** (zoom 0.3, sampled over random worlds): 145 to 165 draws, 100,000 to 120,000 triangles. Coarse chunks are joined four to a mesh, and their even ground takes bigger tiles (`EVEN` in `land_form.gd`). Not yet measured on a phone.
- **Low detail** comes by itself when frames run long: coarser land, fewer mist banks, one puff of dust, the 3D land at three quarters of the size and without edge smoothing. The Performance test plays the player's own world with 30 armies at both levels.

To rebuild the art: `pip install bpy scipy pillow`, then in `tools/art/region/` run `vehicles.py`, `finish.py`, `forts.py` (about 10 minutes; name kinds to redo only those, `shapes` for the models without the light; after a change of shape, `look`, paint and `take` first), and `world.gd` for the picture from orbit (again whenever the canyons or the land's rules change). Most pictures are AI-made and listed in the [asset log](ASSET_LOG.md).

### The base

The base (`client/scenes/base.gd`, `client/game/base/`, D-053, D-063) is a city of raised terraces over the violet abyss, joined by bridges, seen from above at a slant: 4700 by 4400 units, about four screens wide and nearly three tall where it opens, on the Nexus. The player drags and pinches to look around. It follows [`base_terrace_city.jpg`](art/concept/base_terrace_city.jpg) (D-065, D-068). The drawn base from before is in the Developer menu, as "Base, old look".

- **The ground is one painted place** (`client/art/base/ground_0..7.webp`): `tools/art/base/terraces.py` models the terraces, walls, bridges, foundations and cliffs at the places `plan.gd` gives, a painter works over three renders of it, and `stand.py ground` joins them, sinks the depths in fog and cuts the tiles. **To move a lot or change a wall, change the model and paint its frame again.** `terraces.py walls` writes where the walls run and turrets may stand (`walls.gd`). Over the painting move only drifting fog and thin rain (both off at low detail), and the light each building throws (`painted_ground.gd`).
- **The sides** (`ground_west_*`, `ground_east_*`, D-071) are painted beside the finished middle: the painter gets a cut with today's city on one edge and the model on the other. `stand.py` finds the line on which both paintings show the same and joins them there; light and mist cross over slowly. The middle's far cliffs end in banks of fog.
- **Sealed terraces:** `sealed.png` says which ground belongs to which terrace, and the side tiles' shader puts out its light until a building of `Plan.OPENS` stands there.
- **Energy falls** (`client/art/base/falls.webp`): painted into the ground's own picture, then `falls.py` keeps only what the painter changed: the outlet, the light, the rock it lights and the mist. `falls_flow.png` says which of it moves. `falls.gd` slides the painted light down in a shader, all seven in one draw; low detail leaves them still. A new one: mark its place on a cut of the ground, paint it, add a row to `FALLS`.
- **Painted buildings have no ground of their own.** `stand.py buildings` cuts them out and writes `feet.gd`: where each one's foot is, its glow, its height and its width.
- **Names are never covered.** Squads, walkers, barges and craft keep to ways clear of them; a client test walks and flies all of those ways. In the town the tall buildings stand in the back row. Names lie over everything, also over what flies, and the bubbles of the front row stay below the names of the row behind.

- **Buildings** (`client/art/buildings/`, drawn by `tools/art/buildings.py`): thirteen in play and sixteen more ready for their rules, each told apart by its outline, with a new look at levels 1, 5, 10 and 15.
- **To replace a building's art**, put pictures next to the `.svg` ones, as `.webp` or `.png`, at any size. They're used instead, with no change to code:
  - `<building>_<look>`: the building, without its shadow on the ground. It can be taller than the stand-in and grows upward from the same foot;
  - `<building>_<look>_shadow`: its shadow, under every building;
  - `<building>_<look>_light`: its lights, added over it and breathing slowly;
  - `<building>_<look>_anim`: its moving parts, as frames side by side, 12 a second.

  The last three are drawn on the building's own canvas. Without the look in the name (`warehouse_shadow`), one serves all four looks. A painted building drops the stand-in's code-drawn lights and moving parts. Sizes, heights and those parts are in `client/game/base/dress.gd`.
- **Where things stand** is data in `client/game/base/plan.gd`: the terraces, the bridges, the gate, every building's lot, and in `LATER` the ten lots on the terraces that open later. One big terrace and no bridges makes one walled city. A test checks that every lot fits on its terrace with open ground around it.
- **The wall** (`rampart.gd`) follows every edge that faces outward, open at the bridges and the gate, and carries the towers the base really has, the first ones by the gate. At rest its light is a dim cyan. While an attack is on its way it turns red, the guns sweep and beacons swell. It never flashes.
- **The button to every building** (`buildings_panel.gd`) is in the lower left corner; marks at the edge stay clear of it.
- **Marks at the screen's edge** (`edge_marks.gd`) point to an attack at the gate and to buildings where a job is done, when they're out of sight. A tap goes there, and a job's mark goes once its building has been seen.
- **Text and touch:** the build prompt gives no sizes, so Android's are used, at 2 px to 1 dp on the 720 px layout. Text is at least 22 px (11 sp), and building names stay 24 px on screen at any zoom. Buttons are at least 96 px (48 dp) tall, except in the top bar and the ranking rows, which are a little shorter (`look.gd`).
- **What it costs now**, measured on the builder's machine, which has no graphics chip. The milliseconds only compare screens with each other; draws and memory are the same everywhere.

  | Screen | Frame | Draws | Video memory | Scripts |
  | --- | --- | --- | --- | --- |
  | Base, day 21, painted | 143 ms | 114 | 41 MB | |
  | Base, level 15 with all 29 kinds of building, painted | | 55 to 110 | 85 MB (at 1440 by 2560) | |
  | Base, day 21, old look | 176 ms | 165 | 47 MB | |
  | Base, day 7, under attack, painted | | 163 | 66 MB (at 1440 by 2560) | |
  | Battle, before the first wave | 236 ms | 43 | 20 MB | |
  | Sector map (opened after the base, whose textures were still loaded) | 155 ms | 147 | 61 MB | |

- **Budget:** at most 200 draws and 64 MB of video memory on a phone's 720 px layout. All painted textures are compressed (`compress/mode=2`): the ground takes about 13 MB, a building 0.3 to 1.6 MB. They add about 18 MB to the download.
- **What you see is true:** the note playing colors the Resonance Chamber; the turrets on the wall are the towers owned, each kind with its own outline and light, one of each in turn from the gate outward, up to 15; the Warehouse's glass columns rise with the resource closest to its limit, dark when empty and all bright yellow when something is full (`Dress.GAUGE`); and a bubble over a building always means something to do there. A yellow one is full or urgent.

### Keeping it cheap

- The ground is two vertex-colored meshes (`client/game/sketch.gd`), built once: two draw calls. Only nine mists and the lane sparks move.
- Glows, sound rings, tracers, sparks and splinters are cells of one texture, `fx/light.svg`. Each effect is one of 420 instances of one mesh. It is written once, and a shader flies, turns and fades it by its age, so playing effects cost no script time.
- In a crowd (over 90 aliens or 40 raid units), each body moves every other frame, half of them at a time. They still travel every frame.
- Aliens are drawn up to 0.42 of a tile from where the sim has them, to spread packs out. Shots, bursts and kills go to where they are drawn; nothing feeds back.
- Set an alien's color in what it draws, not with `modulate`: each different `modulate` splits the batch.
- **Low detail** (`client/game/detail.gd`) drops what only decorates: about 60% of the sparks and splinters, plain glows, sound rings, cast shadows, most of a Cathedral's splinters and its shafts of light, the drifting mist and the lane sparks. It comes on by itself once at least half the frames take over 21 ms for four seconds in a row, and stays on until the app restarts. `Detail.set_mode(AUTO, HIGH or LOW)` is the player's switch, saved on the phone.
- **The performance screen** (`client/scenes/perf.gd`) measures a crowded real battle (300 entities) and a raid (60 units a side), each at full and low detail, and ends with one RESULT line. Its draw calls were about 1,330 before the Chorus art; the crowded battle now takes about 120.
- **Reading statuses** used to be its worst moment, a Dictionary for every alien. `battle.status_view()` packs them, so the map reads them every tick for about the same script time as before.

## Colors

What each color means. Use a color only for its meaning.

| Color | Hex | Means |
| --- | --- | --- |
| Cyan | `#7cf3ff` | You: your towers, your units, your colony |
| Teal | `#2ec4b6` | Your clan |
| Amber | `#f5a524` | Rivals |
| Magenta | `#ff4fd8` | The AI and the aliens: alien lanes, AI colonies |
| Violet | `#6b3fe6`, lighter `#9b7dff`, darker `#35208a` and `#22145e` | Alien shells and crystal |
| Yellow | `#ffe14d` | Alien eyes and cores |
| Red | `#ff5a5f` | Danger and failures in the interface |
| Ground and panels | `#0b1626`, `#0e1b30`, `#13213a`, `#1b2d4d` | Backgrounds |
| Text | `#e8f1ff`, muted `#9db0c8` | Text |
| Metal, heat and ion | `#dbe7f5`, `#ff8a3d`, `#4aa8ff` | Tower details |

### Class colors

Every class color comes with its icon. Never tell classes apart by color alone (build prompt, accessibility).

| Class | Color | Icon |
| --- | --- | --- |
| Swarm | `#a5ef58` lime | Three dots |
| Armored | `#f04b12` red-orange | Hexagon with two bars |
| Shielded | `#1791c5` blue | Shield |
| Air | `#f6f3eb` white | Double chevron |
| Cloaked | `#edbbfb` lavender | Crossed-out eye |
| Titan | `#f08c8e` coral | Crown |

The colors were chosen with a color-vision check (D-032). `python3 tools/art/color_check.py` simulates the three main kinds of color blindness, and every pair of class colors must stay at least 15 apart (CIEDE2000). The closest pair is 16.3 apart: shielded and cloaked, for someone with protanopia. Two class colors sit near other colors for some players: cloaked near your cyan with deuteranopia, and swarm near the eye yellow with protanopia. Class colors appear only on class icons and on aliens' spots and glow, where the icons tell them apart.

## Sprites

| What | Where |
| --- | --- |
| Source, drawn in code | `tools/art/sprites.py` |
| The sprites the game loads (generated, don't edit) | `client/art/`: `aliens/<faction>/`, `towers/`, `core/`, `icons/`, `fx/`, `units/`, `walls/` |
| The palette for game code (generated) | `client/art/palette.gd` |
| The cast sheet previews | `tools/art/sheets.py`, rendered to `docs/art/cast_sheet.png` `cast_sheet_hive.png` and `cast_sheet_raid.png` |
| The ground, drawn by the game | `client/game/ground.gd`, with `client/game/sketch.gd` |

```sh
python3 tools/art/build_art.py            # write client/art/
python3 tools/art/build_art.py --check    # fail if client/art/ is out of date (a tool test runs this)
python3 tools/art/build_art.py --preview  # also render the cast sheets (needs Node and Playwright with Chromium)
```

After adding a sprite, import the client in Godot to create its `.import` file, set the scale below, and commit both. Importing rewrites `client/project.godot`, so revert that file afterwards (D-025).

Rules for every sprite:

- **Units.** 100 units is one tile, and a sprite is centered on (0, 0). Aliens are 100 units across (`hive_carrier` 170), raid units 100 (`breacher_titan` 170), tower heads 140, the tower base and the pad 100, the Core 200 and class icons 26.
- **Facing.** Aliens face down, toward the Core. The Bell, the Lens and the Cathedral stay upright whichever way they travel. Tower heads and raid units are drawn facing up; the game turns units to the way they walk.
- **Towers have two parts.** `towers/base.svg` stays still. Each tower's head turns to aim, around (0, 0).
- **Glow is drawn into the sprite** as radial gradients: cores, eyes, spots, nozzles. The game adds each alien's class-colored glow under it, from `fx/light.svg`.
- **Only what Godot draws.** Godot turns SVG into textures with its built-in renderer (ThorVG) when it imports them. Sprites use shapes (path, circle, ellipse, rect), groups, linear and radial gradients, opacity and dashed lines. They don't use filters, patterns, masks, clip paths, images or text. A tool test enforces the list.
- **Import scale.** 2 texture pixels per unit (3 for icons), with mipmaps and lossless compression. A tile is 80 px at the 720-px base width and 120 px on a 1080-px-wide phone, so a 200-px tile texture stays sharp. A tool test checks every `.import` file.

Checked on 2026-11-23:

- Godot 4.7.2 drew all 21 sprites the way Chromium draws them, through the same SVG renderer its importer uses.
- In the hive cast sheet's bottom strip, at 120 px a tile, each alien keeps a distinct silhouette:
  - the Swarmer is a small beetle;
  - the Brute is a wide plated shell;
  - the Shield Drone sits in a ring;
  - the Skimmer is a wide wing;
  - the Phaser is a thin dashed outline;
  - the Hive Carrier is the biggest.

Checked on 2026-12-22, for the Chorus: Godot draws the new sprites as Chromium does, and the six silhouettes stay apart at 63 and 120 px a tile:

- the Chime is a small open ring;
- the Geode is a dark spiked boulder;
- the Bell is a bell in a blue bubble;
- the Ribbon is a tall S;
- the Lens is a faint disc;
- the Cathedral is the biggest, a crown of spires.

## Final art, later

- **When:** the owner decides (D-031). The build prompt's default is a style test after M2: one tower, one alien and one tile in finished art, checked at phone size. Full production follows by M9.
- **Drop-in replacements:** final art keeps the file names, sizes, centers and facing above, so it replaces the placeholders file by file without code changes.
- **AI-generated art** is fine with a commercial license, from tools such as Scenario or PixelLab. Never prompt with another game's name, characters or art; every alien design is original.
- **Log every asset** in [`docs/ASSET_LOG.md`](ASSET_LOG.md): file, tool, prompt, date and license.
- **The concept boards** belong to the owner and aren't in the repo yet. The style test redoes their map and raid screens in portrait.
- **Concept art (approved direction, D-039):** seven pieces in [`docs/art/concept/`](art/concept/README.md), made with Higgsfield from the designs above:
  - the battle screen;
  - a boss battle;
  - key art;
  - the hive;
  - the towers;
  - the colony base;
  - the raid units.

  Final art aims for their look: the same silhouettes, colors and layout as the placeholders, with painted shading, worn alien rock, magenta-veined lanes and a lot more detail. They are references, not game assets. Their README lists the prompts, the departures from the design, and the license check needed before anything traced from them ships.
