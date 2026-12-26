# Heroes

**The owner approved all 14 looks on 2026-12-26** ("all champions you made look phemominal"), with Harrier as the alien, idea 3B ("I like the alien for the harrier"). Nothing about these looks changes without the owner's yes (D-124). The pictures may go into the game.

The game's files call heroes commanders. All fourteen have rules, a portrait and a place on the heroes' screen in the game (D-124). Every colony has Bastion, Tempest and Harrier (D-054); the other eleven are locked. How heroes are won and how they grow is still open: [HERO_ENHANCEMENT.md](HERO_ENHANCEMENT.md) is the proposal.

- **The approved fourteen on one numbered sheet: [heroes_approved.jpg](art/concept/heroes/heroes_approved.jpg)**
- What led there: [the first eight](art/concept/heroes/heroes.jpg), with the Harrier that was turned down, [fourteen with Harrier open](art/concept/heroes/heroes_14.jpg), and [three ideas for Harrier](art/concept/heroes/harrier_options.jpg)

## The fourteen

| # | Hero | Role | Leads | On the map | In the Rift | Countered by |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | **Bastion** | Heavy front | Bulwark Mech | Iron Front: Bulwarks hit 5% harder, 8% at level 15 | Orbital Strike; stronger Railguns | Tempest's Hornets |
| 2 | **Tempest** | Air | Hornet Gunship | High Wind: the same for Hornets | EMP Pulse; stronger Flak Batteries and Ion Disruptors | Harrier's Walkers |
| 3 | **Harrier** | Front line | Aegis Walker | On Me: the same for Walkers | Rally; stronger Pulse Turrets | Bastion's Bulwarks |
| 4 | **Millstone** | Sieges and thrones | Breacher Titan | Wallbreaker: the same for the Breacher, and the whole army does more damage to walls and towers | Hammerfall: one crushing blow on a small spot; stronger Plasma Torches | Any army that meets it in open ground |
| 5 | **Hark** | Scouting and speed | Any | Long Stride: the army travels 10% faster, 16% at level 15 | Quickstep: towers fire much faster for a moment; stronger Flak Batteries | Any equal army that meets it at its goal: Hark adds no strength |
| 6 | **Tally** | Gathering | Any | Full Load: at a deposit the army gathers faster and carries more, by the same 10% to 16% | Double Shift: towers fire a little faster for a long time; stronger Pulse Turrets | Ambushes, Undertow's above all |
| 7 | **Keystone** | Defense of the base | Towers and walls | Hold the Wall: while she is at home, towers and walls are 5% stronger, 8% at level 15 | Lockdown: every alien on the map stops for a moment; stronger Railguns | Millstone, and luring her out on a march |
| 8 | **Suture** | Healing | Any | Field Surgery: of every 100 troops that fall, 5 more come home wounded instead of lost, 8 at level 15 | Sedate: a small circle of aliens stops, often; stronger Ion Disruptors | A stronger army: Suture saves troops but wins no fights |
| 9 | **Undertow** | Ambushes | Any | Dark Water: when it meets a march on the road, the army hits 5% harder, 8% at level 15 | Harpoon: a small blow, again and again; stronger Flak Batteries | Hark, who is gone before the trap closes, and any fight at a base |
| 10 | **Cairn** | Holding ground | Any | Stand Fast: an army that stays at a camp, wreck, gate or deposit defends 5% better, 8% at level 15 | Rockfall: a wide, softer blow; stronger Railguns | The right troops under Bastion, Tempest or Harrier, and going around it: Cairn adds nothing to an attack |
| 11 | **Latch** | Raiding | Any | Empty Shelves: the army carries 10% more loot out of a base, 16% at level 15. What a base protects stays protected | Grab and Run: towers fire faster in short bursts, often; stronger Pulse Turrets | Keystone: no loot without a won fight, and Latch adds no strength |
| 12 | **Knell** | Hunting the Chorus | Any | Counter-note: against nests, swarms and invasions the army hits 5% harder, 8% at level 15 | Low Note: a wide circle of aliens stops for an instant, often; stronger Ion Disruptors | Every rival: against people Knell adds nothing |
| 13 | **Quorum** | Helping the guild | Any | One of Us: troops that stand with a guildmate fight 5% better, 8% at level 15 | All Together: the longest strong boost for towers, and the longest wait; stronger Pulse Turrets | Undertow, on the road to the guildmate, and whoever finds the home base empty |
| 14 | **Loom** | Building and research | Nobody | Steady Hands: while Loom is at home, building and research finish 5% sooner, 8% at level 15 | Snare: a small circle of aliens stops for a long time, seldom; stronger Plasma Torches | A raid: Loom defends nothing, and takes the post Keystone would have |

**One post at home.** The idea is that Keystone or Loom can hold it, never both, so a player chooses between a safe base and a fast one. It is a question to the owner and not built: in the rules both work while they lead no march.

Bastion, Harrier and Tempest beat each other in a ring, as their troops do: Bulwarks beat Walkers, Walkers beat Hornets, Hornets beat Bulwarks (D-123).

**What keeps it fair.** The bonuses are small, count toward the soft-capped pool, and reach no more than the build prompt's 8% for damage and defense. Speed, gathering and loot can't win a fight on their own, so they go higher, up to 16%. Undertow, Cairn, Knell and Quorum give the same 5% to 8% as the troop leaders, for every kind of troop but only in their own kind of fight. The bonuses on the map are first guesses and not measured.

**How the Rift abilities compare.** The highest Rift level a sensible player clears on each stage with the hero at level 15 (`tools/rift_depth.gd levels=15`, 2026-12-26). The Rift goes through the four stages in turn, so the lowest number is where a player stops.

| Hero | Landfall 1 | 2 | 3 | 4 | Stops at |
| --- | --- | --- | --- | --- | --- |
| Nobody | 11 | 7 | 10 | 13 | **7** |
| Bastion | 39 | 34 | 43 | 47 | **34** |
| Tempest | 38 | 36 | 45 | 44 | **36** |
| Harrier | 41 | 34 | 41 | 46 | **34** |
| Millstone | 43 | 35 | 46 | 46 | **35** |
| Hark | 38 | 36 | 41 | 49 | **36** |
| Tally | 41 | 33 | 39 | 49 | **33** |
| Keystone | 39 | 35 | 41 | 44 | **35** |
| Suture | 38 | 36 | 52 | 45 | **36** |
| Undertow | 42 | 37 | 39 | 55 | **37** |
| Cairn | 39 | 34 | 44 | 45 | **34** |
| Latch | 41 | 35 | 40 | 47 | **35** |
| Knell | 39 | 36 | 47 | 53 | **36** |
| Quorum | 41 | 35 | 41 | 48 | **35** |
| Loom | 41 | 35 | 42 | 39 | **35** |

The new eleven stop between 33 and 37, today's three between 34 and 36, so none of them is needed to go deeper. On a single stage some stand out: Suture on the third, Undertow and Knell on the fourth, and Loom is weakest on the fourth. If the stages change, measure again.

**Every hero has a cost.** One hero leads one march. Taking Hark for speed means not taking Bastion for strength, and Keystone helps only while she leads nobody.

**The new abilities in the Rift** use the three effects the battle already has (a blow, a hold, faster towers) with other sizes, strengths and waiting times. New effects, such as Tally paying credits or Suture saving a life at the Core, would need a new version of the battle's native engine.

## Who they are

**1. Bastion.** She held the gate at Landfall for nine hours with a door she had torn off a transport, and has carried it since. She speaks little and never says "retreat"; she says "not yet".
*Look:* a broad woman of fifty-five, gray cropped hair, an old burn on the jaw. Armor like a walking gate, two faded white stripes, a breach shield as high as her chest. *Outline:* a wide rectangle.

**2. Tempest.** The colony's best pilot, grounded twice for flying into storms and promoted once for coming back out. He reads the wind before he reads a report.
*Look:* a lean man of thirty-five with a dark beard and a charcoal turban, in a flight suit. A folded rig with two ring fans rises from his back; copper coils spark on one gauntlet. *Outline:* a wide V over a narrow body.

**3. Harrier.** It runs in front of the line so that the Walkers behind know where to go. Every scar on the bone is from the front; it has never been hit from behind. Nobody gave it the order. It saw a line that was about to break, ran past it, and the line followed.
*Look:* a lean alien with dark creased hide, in a harness from the colony, bent forward to run. A long scarred prow of black bone, cracked once and stapled, where a face would be, with two points of light under its rim. *Outline:* a low arrow with long arms.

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

**9. Undertow.** It hunted in an ocean without light, where the first thing prey saw was a lamp. Here it hangs a colony lamp on the same stalk and waits beside the road.
*Look:* a legless black body as thick as a tree, banded with gunmetal, rising from its own coil; no eyes, a blunt head with a closed X for a mouth. *Outline:* a rearing S with a lamp on a rod.

**10. Cairn.** A ring of stones and one light. Somebody chained it once, and the chain is what broke. Where it stops, it stays.
*Look:* splinters of black basalt that hover in a tall broken ring around a small cyan spark, two of them still in iron bands. *Outline:* an open ring.

**11. Latch.** It was found inside the colony's best vault, which had not been opened. It was offered a job.
*Look:* a dark, many-armed being that wears a torn-off vault door as its shell, one gold eye in the shadow under the rim. *Outline:* a low dome on a wide skirt of arms.

**12. Knell.** The Chorus is glass that sings. Knell knows one note, and glass does not survive it. It carries splinters of the ones that tried.
*Look:* a heavy, creased, four-legged body without a head; two straight prongs of dark bone rise from its chest like a tuning fork. *Outline:* a fork on a prowling beast.

**13. Quorum.** Thousands of small repair machines from ships that never landed. None of them can think. Together they voted, and the vote was to stay and help.
*Look:* a faceless figure of dark folded plates, leaning into flight, that comes apart into a stream of loose ones behind it. *Outline:* a comet with a hand.

**14. Loom.** It weaves steel the way others weave cloth, and has not said why it wants the colony finished. The work is very good.
*Look:* a tall pleated column with a head of pale porous stone, one glowing slit, and two endless arms from which steel threads hang into half-woven armor. *Outline:* a wide T with a curtain.

## Reading them at a glance

- **Next to the troops:** troops are bare gunmetal, cyan for evolutions 1 to 3 and purple for 4 to 6. Heroes keep only small cyan lights, never purple, and most have one material no troop has: skin, canvas, pale cloth, ceramic, bone.
- **Next to each other:** four people (two women, two men), one native being, two machines, one mind made of thousands of machines, and six strange beings. All outlines were compared side by side, filled in black: no two alike. The portraits were compared at 56 pixels. Harrier and Knell are both dark beasts with a big shape on top, but one is a low wedge with two white lights and the other two upright prongs with a single cyan one.

## For the owner to know

- **Hark's people are new to the story.** Nothing written so far says that anyone lived here before the Chorus.
- **Did the strange ones come through the Rift?** That is an idea for Undertow, Cairn, Latch, Knell and Loom, and it would explain why heroes can be called at the Rift Gate. It is new to the story, so it stays out of the game's text until the owner answers, and Harrier's story above doesn't say where it comes from.
- The names are ordinary words picked for this game. They were not searched for in other games or as trademarks.
- Weak spots: Millstone's portrait is dark at the smallest size, because its head is small under the wheel. Suture's top arm holds an odd, crossed tool. Latch's gold eye is lost at the smallest size. Suture and Loom both have a pale, blank head with a cyan light, one of ceramic and one of stone. In Harrier's portrait the two lights are drawn a little larger than in the figure, or they would be lost at the smallest size. Quorum's tail leaves the picture on the left.

## The files

The game uses one small sheet, `client/art/portraits/heroes.webp`, 256 pixels for each portrait, made by `tools/art/heroes.py` in the order of the rules. Names and texts are in `client/strings/en.json` (`commander.<id>`, `hero.<id>.*`); the word "hero" itself stands there once, in `word.hero` and `word.heroes`. `tools/ci/shot_heroes.gd` takes pictures of the screens, with three heroes and with all fourteen.

`tools/art/source/heroes/` holds the full figures and the portraits made from them; `hark_not_chosen.webp` is a second idea for Hark's head, Harrier is `harrier_3b.webp` with `harrier_3b_bust.webp`; `harrier.webp` with its portrait is the one that was turned down, `harrier_3a.webp` and `harrier_3c.webp` are the ideas not chosen. They are kept. `tools/art/heroes.py` puts the sheets together. The jobs are in [ASSET_LOG.md](ASSET_LOG.md).
