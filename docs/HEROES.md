# Heroes

Status: 2026-12-26, for the owner to judge. The game calls them commanders. Bastion, Tempest and Harrier have rules today (D-054) but no faces; the other five are new. **No look is approved yet, and none of the pictures is in the game.** All eight on one numbered sheet: [heroes.jpg](art/concept/heroes/heroes.jpg).

How heroes grow and how new ones are won is a separate proposal that comes next (`docs/HERO_ENHANCEMENT.md`).

## The eight

| # | Hero | Role | Leads | On the map | In the Rift | Countered by |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | **Bastion** | Heavy front | Bulwark Mech | Iron Front: Bulwarks hit 5% harder, 8% at level 15 | Orbital Strike; stronger Railguns | Tempest's Hornets |
| 2 | **Tempest** | Air | Hornet Gunship | High Wind: the same for Hornets | EMP Pulse; stronger Flak Batteries and Ion Disruptors | Harrier's Walkers |
| 3 | **Harrier** | Front line | Aegis Walker | On Me: the same for Walkers | Rally; stronger Pulse Turrets | Bastion's Bulwarks |
| 4 | **Millstone** | Sieges and thrones | Breacher Titan | Wallbreaker: the same for the Breacher, and the whole army does more damage to walls and towers | Hammerfall: one crushing blow on a small spot; stronger Plasma Torches | Any army that meets it in open ground |
| 5 | **Hark** | Scouting and speed | Any | Long Stride: the army travels 10% faster, 16% at level 15 | Quickstep: towers fire much faster for a moment; stronger Flak Batteries | Any equal army that catches it: Hark adds no strength |
| 6 | **Tally** | Gathering | Any | Full Load: the army gathers faster and carries more, by the same 10% to 16% | Double Shift: towers fire a little faster for a long time; stronger Pulse Turrets | Ambushes, Hark's above all |
| 7 | **Keystone** | Defense of the base | Towers and walls | Hold the Wall: while she is at home, towers and walls are 5% stronger, 8% at level 15 | Lockdown: every alien on the map stops for a moment; stronger Railguns | Millstone, and luring her out on a march |
| 8 | **Suture** | Healing | Any | Field Surgery: of every 100 troops that fall, 5 more come home wounded instead of lost, 8 at level 15 | Sedate: a small circle of aliens stops, often; stronger Ion Disruptors | A stronger army: Suture saves troops but wins no fights |

Bastion, Harrier and Tempest beat each other in a ring, as their troops do: Bulwarks beat Walkers, Walkers beat Hornets, Hornets beat Bulwarks (D-123).

**What keeps it fair.** The bonuses are small, count toward the soft-capped pool, and reach no more than the build prompt's 8% for damage and defense. Speed, gathering and healing can't win a fight on their own, so speed and gathering go higher. All numbers are first guesses and not measured.

**Every hero has a cost.** One hero leads one march. Taking Hark for speed means not taking Bastion for strength, and Keystone helps only while she leads nobody.

**The new abilities in the Rift** use the three effects the battle already has (a blow, a hold, faster towers) with other sizes, strengths and waiting times. New effects, such as Tally paying credits or Suture saving a life at the Core, would need a new version of the battle's native engine.

## Who they are

**1. Bastion.** She held the gate at Landfall for nine hours with a door she had torn off a transport, and has carried it since. She speaks little and never says "retreat"; she says "not yet".
*Look:* a broad woman of fifty-five, gray cropped hair, an old burn on the jaw. Armor like a walking gate, two faded white stripes, a breach shield as high as her chest. *Outline:* a wide rectangle.

**2. Tempest.** The colony's best pilot, grounded twice for flying into storms and promoted once for coming back out. He reads the wind before he reads a report.
*Look:* a lean man of thirty-five with a dark beard and a charcoal turban, in a flight suit. A folded rig with two ring fans rises from his back; copper coils spark on one gauntlet. *Outline:* a wide V over a narrow body.

**3. Harrier.** She lost both legs in the first week and had a wrecked Walker's fitted instead. She runs in front of the line so that the machines behind her know where to go.
*Look:* an athletic woman of twenty-eight with cornrows and thin scars, steel runner's legs, and a tall signal mast with a torn red pennant. *Outline:* a leaning sprinter under a flag.

**4. Millstone.** A siege machine older than the colony. It was ordered to shut down when the last war ended, and answered that the wall was still standing.
*Look:* a huge, hunched iron body on its knuckles, a tiny helmet of a head with one slit of light, a toothed steel wheel on its back. *Outline:* a boulder with a wheel.

**5. Hark.** One of the few left of the people who lived here before the Chorus came. Hark hears marching through a day's walk of rock, and has never told the colony how old it is.
*Look:* tall and thin, skin like gray stone, black eyes over a plain steel half mask, a crest of pale reeds that it listens with, a patched canvas mantle and a long staff. *Outline:* a heron with a crest.

**6. Tally.** The quartermaster. He has counted every canister that ever came through the gate, and remembers who came back without theirs.
*Look:* a heavy man of sixty-five with a gray beard and a worn work coat, under a cargo frame twice as wide as he is, a cyan lamp swinging from it. *Outline:* a loaded square on two legs.

**7. Keystone.** She designed the wall, and has never forgiven anyone for the parts that were built without her. When she stopped walking she built herself something better.
*Look:* a thin, upright woman of seventy-five with white hair and round glasses, in a pale coat, seated in a command chair on four steel legs with five armor plates behind it. *Outline:* a small fortress on legs.

**8. Suture.** A field surgeon machine that was built for one war and has worked through three. It keeps the name of every patient, and says them quietly while it works.
*Look:* tall and thin, worn bone-white ceramic, a blank bowed face with one small lens, six fine surgical arms spread behind it, a waxed apron. *Outline:* an open fan.

## Reading them at a glance

- **Next to the troops:** troops are bare gunmetal, cyan for evolutions 1 to 3 and purple for 4 to 6. Heroes keep only small cyan lights, never purple, and most have one material no troop has: skin, canvas, pale cloth, ceramic, a red pennant.
- **Next to each other:** five people (three women, two men), one native being and two machines. The filled outlines were compared side by side, and the portraits at 56 pixels.

## For the owner to know

- **Hark's people are new to the story.** Nothing written so far says that anyone lived here before the Chorus.
- The names are ordinary words picked for this game. They were not searched for in other games or as trademarks.
- Weak spots: Millstone's portrait is dark at the smallest size, because its head is small under the wheel. Harrier's scars look fresh rather than old up close. Suture's top arm holds an odd, crossed tool.

## The files

`tools/art/source/heroes/` holds the full figures and the portraits made from them; `hark_not_chosen.webp` is a second idea for Hark's head. `tools/art/heroes.py` puts the sheet together. The jobs are in [ASSET_LOG.md](ASSET_LOG.md).
