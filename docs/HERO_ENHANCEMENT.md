# How heroes grow, and how new ones are won

Status: 2026-12-26, a proposal for the owner. **Nothing of it is built.** The heroes are in [HEROES.md](HEROES.md). Times come from a model (`tools/hero_growth.py`) fed with what a test player earned in 45 days of the real game.

## The idea in short

Heroes grow in two ways, **levels** and **stars**. New ones are won at the Rift Gate with **beacons**. The player picks which hero to call for, sees the odds, and has that hero for certain by the 25th call. Beacons are earned only by playing. Heroes, beacons and shards are never sold and never in a paid box; skins may be sold.

## New heroes: one beacon, one call

| Earned with | Beacons |
| --- | --- |
| The day's first guild goal | 1 |
| The day's second win against a worthy enemy | 1 |
| A war with 200 points or more, up to two a week | 3 |
| Every fifth Rift level, the first time | 2 |

So a day pays for its first goal and its first two wins, not for the twentieth.

**A call:** pick one of the heroes you don't have. It comes at once with a chance of **4%**. If not, you get 4 shards.

| Chance to have the hero by call | 1 | 5 | 10 | 17 | 24 | 25 |
| --- | --- | --- | --- | --- | --- | --- |
| | 4% | 18% | 34% | 50% | 62% | **100%** |

- 16 calls on average. A colony's **first** new hero is certain by the 10th call.
- The count stays when you pick another hero and never runs out. The screen always shows it.
- No duplicates. Once you have all 14, every call gives 6 shards.

## Growing: levels and stars

**Levels (1 to 15) stay as they are.** The hero who fights learns. The skill on the map grows from 5% to 8%, or 10% to 16% for speed, gathering and loot; towers in the Rift get stronger.

**Stars (1 to 5) are new.** One kind of shard serves all heroes: 20, 40, 80 and 120 shards for the four steps, 260 in all.

- **Each star** makes the hero's Rift ability 5% stronger and ready 5% sooner. At five stars in the test that was worth 2 Rift levels on average, but at most 1 on the stage where players get stuck.
- **The third star** opens a small second skill, picked from three: armies travel 4% faster, carry 5% more, or bring 2 more of every 100 fallen troops home wounded. It can be changed at home.
- **The fifth star** puts a gold rim on the portrait, which rivals see too.
- **Stars never add attack or defense on the map.**

**Catching up: the student.** Today the main hero reaches level 15 in under four weeks, while the others are still at 2 or 3. So one hero at a time is the student: it learns everything the leading hero earns, until it is two levels behind the best one. That works from the first day, costs nothing, and goes on when the main hero has nothing more to learn. The last two levels take fighting. The planned Command Academy fits in: whoever studies there is the student, and gets the hours of study on top.

## Asked for by the owner on 2026-12-26: specialties and gear (a proposal, not built)

The owner asked for "different levels of specialties" and for helmets, gauntlets, armor and weapons that can be leveled. This would **replace stars**, so there are three things to grow and not four: levels, specialties, gear. Beacons and calls stay as they are above; shards pay for gear.

**Specialties.** Each hero has three paths of five ranks. A level gives one point, so level 15 has 14 of the 15 points: two full paths, and never all three. Rank 3 of a path adds a small rule, rank 5 changes the hero's Rift ability. Points can be moved at the Command Academy, for a price and some hours. Bastion as the example:

| Path | Ranks 1 to 5 | Rank 5 |
| --- | --- | --- |
| Siegebreaker | More damage to walls and towers | Orbital Strike hits twice |
| Shieldwall | The army holds ground better | Orbital Strike also slows what survives |
| Field Marshal | Faster marches, more wounded saved | Orbital Strike is ready much sooner |

**Gear.** Four places: helmet (march speed and sight), gauntlets (the Rift ability), armor (more fallen come home wounded), weapon (damage of the hero's own troop).

- **Made from what you beat.** The Glassworks forges pieces from trophies: Chorus nests, monsters, Rift bosses, wrecks, thrones. The trophy decides what a piece is good at, and the piece keeps the date and the place.
- **It learns by doing its job.** A weapon grows in won fights, armor in hard ones, a helmet on the road, gauntlets in the Rift. Every fifth of 20 levels it has to be reforged with shards and Xenite, and looks different: steel, cyan glow, heavier, purple.
- **Four pieces of one kind make a set** with one bonus of its own.
- **Risk.** A hero whose army is wiped out comes home with damaged gear, which has to be repaired. It is never stolen or lost.

**Limits.** Levels, specialties and gear together reach at most 14% for damage and defense, the build prompt's own top for commanders, and count toward the soft cap. Gear, trophies and shards are never sold and never in a paid box; looks may be. The numbers have to be run through `tools/hero_growth.py` and the season simulation before anything is built.

## How long it takes

Day of play for the middle player; in brackets, the day by which nine in ten are there.

| Step | 3 to 5 hours a day | 8 to 12 hours a day |
| --- | --- | --- |
| Beacons | 13 a week | 17 a week |
| First new hero | 5 (6) | 4 (5) |
| Third new hero | 23 (33) | 18 (27) |
| **All 14** | **89 (110)** | **71 (86)** |
| Main hero at 5 stars | 39 (43) | 31 (33) |
| All 14 at 5 stars | about a year | about nine months |
| Student from 1 to level 5 / 10 / 13 | 1 / 5 / 12 days | under 1 / 2 / 5 days |
| All 14 at level 13 or more | about 5 months | about 3 months |

Three times the hours bring heroes and stars only about a fifth sooner; a student's levels come more than twice as fast. With study in the Academy, the 12 days become 9.

## A new player against one of six months

| | New, day 1 | New, day 30 | Six months |
| --- | --- | --- | --- |
| Heroes | 3 | 6 | 14 |
| At 5 stars | 0 | 0 | 6 to 8 |
| Best hero | level 7 | level 15 | level 15 |
| That hero's troops | +6% | +8% | +8% |

**The most a hero can ever add over another player's same hero is 3 points of strength, and that gap is gone within a month.** What the older player keeps is choice: the right hero for each job, six second skills or more, and a slightly deeper Rift. Each march still takes only one hero.

## Limits

- Bonuses count toward the same soft cap as research. No hero does two jobs at once.
- **Left out on purpose:** rarity classes, heroes that can be won only for a week, and anything paid.

**What the test doesn't show.** The 12-hour player is one colony, the 4-hour player two, and all days after 45 are the last days repeated. A player without a guild has no goals and wars, and needs about 7 months for all 14 instead of 3. The eleven new heroes' own abilities are not measured, and Harrier's gains the least from stars, so each needs its own numbers.

## Three questions for the owner

1. **Pick the hero, or be surprised?** *I suggest: pick.* Luck then decides only when a hero comes, not who.
2. **Is the pace right: the first new hero in the first week, all 14 after about three months?** *I suggest: yes.* Stars then carry on for the rest of the year. Slower is one number.
3. **May only one of Keystone and Loom hold the post at home at a time?** *I suggest: yes,* so a player chooses between a safe base and a fast one.
