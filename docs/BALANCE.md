# Competitive balance: what is measured, what fails, what the owner decides

This is the balance record for the empire game (D-048 to D-052). It says what was measured, with what, how sure the result is, and what is still wrong. Sections 2 to 10 are for `config/balance/empire.json` at wt-sim commit `a2e91a7`; section 0 is for `df88395` section 0a for `545d8f8`, section 0b for `81c4df3`, section 0c for `81c4df3` to `1a862ab`, section 0d is the proposal to make hours count, and section 0e, the latest, is the thrones war at `b2a2503`. Rerun the checks after any change to that file.

**The game is not balanced yet.** At the latest commits measured, ten of eleven checkable fairness targets pass in the model, and raids, threats and the first week are on target. But from the second week an extra hour of play earns almost nothing, stores sit full, and the late hours fill mostly with scouting. Section 0c is the latest. Section 0 has the current state; section 2 has the state before the fixes. Nothing here should be read as "balanced" because one check passes.

Every number the build prompt does not give is **provisional**: it is a starting point from a model, not from players.

**Since D-123 (2026-12-26) there are four kinds of troops with a new table of strengths.** Every number below about kinds of troops is from the six before; what was measured since is in D-123.

## 0. Where it stands now (wt-sim `df88395`)

Sections 2 to 7 describe the game at `a2e91a7`, before the package in section 4 went in. They are kept because they are the evidence for it. This section is the current state. It is measured in the real game with `tools/empire_balance_pace.py` (the rules agent's pace player, 4 hours a day, 12 days, 3 seeds per setting) and in the model, which agrees with the game at `df88395`.

The package went in over three commits and was measured after each. One piece of my advice was wrong and has been reversed: unit costs at 4 times the old ones broke "Raiding pays" (1.3 times, target 5). They are now 2 times, with loads doubled.

**Fairness targets now**

| Target | Result | Measured |
| --- | --- | --- |
| Strength gap | pass | 20.4% to 34.6% raw, 17.0% after modifiers |
| Underdog, 3 and 5 levels | pass | 95% and 35% (35% is exactly the target) |
| Raiding pays | pass | Model: 5.3 times at worst. Real game: raids on rivals return 7.5 to 11 times the cost of the troops killed (86 raids, 18 lost) |
| Attacker recovery | pass | 0.5 minutes |
| Farming weaker players | **fail** | 67% at level 7, 41% at 9, 19% at 12, 15% at 15 |
| Economy | **fail** | Sources 1.4 to 2.3 times sinks above Nexus 8: alloy piles up unspent |
| Level pace | **at risk** | Nexus 10 on day 12 at 4 hours a day, in all three seeds. A long run is needed for the verdict |
| Marathon, paid progress, new players | pass in the model | Not re-measured in the real game |

The model's rival bases hold more than the game's above level 9 (about twice as much at level 12), so the model's "Raiding pays" at levels 12 and 15 is optimistic.

**What the package changed in the fight:** the defender's edge no longer grows with level. Share of all armies that beat a garrison of 40 / 60 / 80% of a march: 96 / 56 / 1 at level 5, 97 / 50 / 1 at level 9, 91 / 39 / 0 at level 13. An even, unscouted march beats 72%, 37% and 47% of rival bases at levels 5, 9 and 13; a scouted one 100%; a careless player loses money.

**Raids on the player's base, real game**

| Setting | Raids | Fell | Fell while asleep | Worst night, hours of production |
| --- | --- | --- | --- | --- |
| `513f99c`, army limit 3 per building level and 4 per Nexus level | 58 | 2 (3%) | 0 of 32 | 1.6 |
| same, 2 and 3 | 50 | 3 (6%) | 1 of 26 | 2.6 |
| same, 1 and 2 | 48 | 15 (31%) | 3 of 15 | 1.8 |
| `df88395` as configured (1 and 2, with invasions) | 42 | 2 (5%) | 1 of 9 | 1.3 |
| `df88395`, invasions at 125% of a march (proposed) | 43 | 9 (21%) | 6 of 17 | 7.9 |
| `df88395`, invasions at 150% | 52 | 17 (33%) | most | 12.6 |

The aim is about one raid in four succeeding against a careful player. Two things decide it: how many marches the player keeps at home, and whether an invasion has just thinned them. At 150% a lost invasion is followed by lost raids all night. Three seeds per row: the spread between seeds is wide (2 to 10 raids lost of 16 in one row), so read the direction, not the percent.

**A night asleep.** Proposed limit, provisional: one night may cost at most **8 hours of production** (loot taken plus troops killed), which is what the base makes in that night. `empire_balance_pace.py` prints pass or fail against it. As configured the worst night is 1.3 hours: nights are safe. The proposed invasion size reaches 7.9, the edge of the limit. Buildings and secured stock are never lost.

**Invasions are too easy.** 136 fought, 1 lost. They paid 165 hours of production in 12 days, more than half of what all other fights paid together, on demand and without a march. Proposed, untested: each invasion called within 24 hours is 15% bigger than the last, and their rewards count as hunts for the daily taper.

**Threats per hour.** 0.6 per active hour, counting fights for the player's camps and deposits. Those cost under one hour of production in 12 days all together, so they are not real threats.

**Earned speed-ups.** The build prompt wants them to cover at least a quarter of build time. Not measured: the pace player's counter adds what it asked for, not what it got. The rules agent has been asked to record seconds earned and spent. Invasions alone give about 5 hours of speed-up a day at Nexus 8; proposed 200 seconds a level, from 600.

**The first 30 minutes** (the base agent's play-through, 8 runs on 4 seeds at `5213fe4`, and one touch run at `df88395`). Every run reached Nexus 3 inside 30 minutes and lost no fight. From about minute 8 each seed had 4 to 7 gaps of 90 seconds to 5 minutes with nothing to choose. The first invasion arrives in the first quarter hour against a base at about twice its strength and pays about 1.5 times the biggest hunt seen: the same "too easy" as above, from the first session.

**For the owner, added to section 8**

7. **Two raids a day.** The build prompt limits computer raids on a base to 2 a day. One or two real threats an hour cannot come from them. It needs a higher limit, or threats away from the base that cost something, or real players. Invasions now add about 4 a day, but the player chooses when.
8. **Hospital beds.** The prompt grows beds 30% a level; armies grow by a few supply a level. From about Nexus 8 the Hospital holds the whole army and nobody dies for lack of a bed. Starting at 6 beds (now applied) only delays that.
9. **Farming.** The build prompt fixes the cut for hitting down at 20% a level beyond 2, with a 10% floor. With that cut the 25% target cannot be met below level 12. One of the two has to change. Recommendation: 29% a level beyond 2 (`modifiers.loot_down_per_level_bp` 2000 to 2900), which gives 22% at level 7, 13% at 9, 6% at 12 and 5% at 15 in the model.
10. Items 2 and 3 have been applied by the rules agent as recommended: hitting down shrinks the carry, and a lost attack is a hit only at 40% base damage or a quarter of the garrison. The owner can still say no.

**Not measured at this commit:** Nexus 15 against day 70 (a 12-hour, 30-day, 2-seed run was started), the hour-by-hour activity table, the gates and long marches in play, and anything beyond 12 days at 4 hours.

## 0a. Latest: wt-sim `545d8f8`

Three more commits went in after section 0 was written, on the coordinator's provisional decisions: invasions at 125% of a march that grow 15% with each call in a day and never arrive after the player has been away an hour; the hitting-down cut at 29% a level (D-055, a logged departure from the build prompt's 20%); rivals contesting camps and deposits 16 times a day with 60% of a beaten team's cargo at stake; upkeep on held sites and gates; from Nexus 5 the Nexus needs every other building at its level; build time growing 1.44 a level; speed-ups counted by the game itself.

Real game, 4 hours a day, 12 days, **6 seeds**:

| Measure | Result |
| --- | --- |
| Raids on the base | 74, of which 8 fell (11%). Awake: 3 of 62. Asleep: 5 of 12 |
| Worst night | 6.9 hours of production (limit 8). By seed: 0.2, 6.9, 4.3, 0.6, 4.8, 0.5 |
| Invasions | 145, of which 4 lost |
| Fights for the player's ground | 79, of which 45 lost. 0.3 to 0.8 threats per hour of play |
| Building time skipped by speed-ups | 25% to 27% (the build prompt asks for at least a quarter) |
| Nexus on day 12 | 9, in every seed |

At 12 hours a day (14 days, 2 seeds): raids 49, 1 fell; invasions 138, 15 lost, because calling them makes them grow; 29% to 32% of building time skipped; Nexus 10 on day 14.

**Raids are below the aim of one in four, and no single number fixes it.** Tried in the real game, 4 seeds each: a smaller home army (1 supply per Nexus level, from 2) gave 4 of 41; a larger invasion (135%) gave 6 of 55. The 21% to 31% measured earlier came from swarms that arrived at night and left the base open, which can no longer happen. A raider brings one march against about one and a half at home plus towers worth half a march, and a player who is awake has its armies back within minutes. What is left to try is a rule, not a number: raiders that come as more than one march.

**Each hour of play** (one seed; choices per 10 minutes, by hour of the day's play):

| Player and day | Choices per 10 minutes | Kinds of choice in the hour | Longest wait |
| --- | --- | --- | --- |
| 4 hours, day 1 | 16, 6, 7, 6 | 9 to 10 | 5 to 9 min |
| 4 hours, day 7 | 7, 7, 5, 3 | 7 to 11 | 8 to 15 min |
| 12 hours, day 1 | 16, then 4.5 to 6.7 for hours 2 to 12 | 8 to 10 | 5 to 13 min |
| 12 hours, day 7 | 4.5 to 6.8 in every hour | 7 to 11 | 5 to 15 min |
| 12 hours, day 14 | 1.7 to 4.3 | 2 to 8 | 6 to 15 min |

Hours 5 to 12 are as full as hours 2 to 4 in the first week. By day 14 play thins to about 3 choices per 10 minutes with fewer kinds. Not measured: 1 and 8 hours a day, days 30 and 60. The "choices" are the pace player's, which is one simple player.

**Nexus 15 and day 70.** Not yet measured in play; the rules agent's 60-day runs will say. From build times alone, with both builders always busy and resources never short, Nexus 15 comes on day 87 with nothing skipped and day 61 with 30% skipped. The real player is far behind that bound (Nexus 10 on day 14 against a bound of day 3.4). If it fails, the one number to change is `growth.build_time_bp`, 14400 to 14550.

**Proposed, not built:** a guild works fund where alloy extends gate and citadel bonuses. It needs screens and the owner's say.

## 0b. Latest: wt-sim `81c4df3`

Section 0a asked for raiders that bring more than one march. The rules agent added joint raids (two rivals, the second 30 seconds after the first, each up to 115% of the march limit, only if the player acted in the last half hour) and field threats on camps, gathering teams, gates and loaded marches. Two fights within a minute count here as one raid, lost if either is.

| Real game, 12 days | 4 hours a day, 6 seeds | 12 hours a day, 3 seeds |
| --- | --- | --- |
| Raids on the base that fell | 25 of 95 (26%); by seed 5, 6, 1, 5, 3, 5 | 10 of 66 (15%); by seed 6, 1, 3 |
| Awake / asleep | 17 of 74 / 8 of 21 | 10 of 65 / 0 of 1 |
| Worst night, hours of production | 6.1 (others 0.0 to 3.9); limit 8 | 1.3 |
| Threats per hour of play | 0.8 to 1.9, median 1.2 | 0.9 to 1.3 |
| Fights for the player's ground, lost | 198 of 299 | 224 of 396 |
| Invasions lost | 4 of 154 | 32 of 184 |
| Building time skipped | 28% to 31% | 27% to 31% |
| Nexus on day 12, upgrades | 9; 124 to 126 | 10; 143 to 147 |

**The aims are met for the 4-hour player:** about one raid in four succeeds, there is more than one real threat an hour, and no night costs more than 8 hours of production. Losing cargo and camps does not slow progress: Nexus and upgrades on day 12 are the same as before these threats existed, and fights still bring in 250 to 300 hours of production.

**Still short:** the 12-hour player loses only 15% of raids, and its night is nearly free because it is rarely away. Six and three seeds, 12 days: the spread between seeds is wide, and nothing past day 12 is measured at this commit.

## 0c. Latest: wt-sim `81c4df3` to `1a862ab`

**Fairness targets at `81c4df3`** (model; it agrees with the game at this commit). Ten of eleven pass.

| Target | Result | Measured |
| --- | --- | --- |
| Strength gap | pass | 20.4% to 34.6% raw, 17.0% after modifiers |
| Underdog, 3 and 5 levels | pass | 95% and 35% |
| Raiding pays | pass | 5.3 times at worst (real game: 5 to 10 times on raids against rivals) |
| Attacker recovery | pass | 0.5 minutes |
| Farming weaker players | pass | 22% at level 7, 13% at 9, 6% at 12, 5% at 15, with the 29% cut (D-055, a departure from the build prompt) |
| Marathon progress | pass | 1.05 in the model. Real game, day 60: 201 upgrades at 12 hours against 193 at 4 (1.04) |
| Paid progress | pass | 0.7%. The store is not built |
| Level pace | half | Nobody before day 70: passes. Both the 4-hour and 12-hour players are at Nexus 13 on day 60 (the rules agent's runs at `7cf97c9`, one seed each). "The 2-hour player reaches Nexus 15 around day 100" will be missed late: the last two levels need 54 builder-days at best |
| Economy | **fail** | Sources 1.4 to 2.7 times sinks above Nexus 8 in the model, which does not know upkeep. The real game agrees on the direction: stores sit at the cap from about day 30 at every playtime |
| New players | pass | 0 raids on protected players |

**Commanders and the Rift (D-054).** Rerun in section 0e with the same result. From the table: the wall is at about level 9, 23 and 36 for commander levels 1, 8 and 15, so each commander level moves it by about two Rift levels. Stages rotate with the level, and the second stage is the hardest for every commander at every level, so it sets the wall. Each commander is best on some stage (Harrier on the first, Tempest on the third, Bastion on the fourth), but the right one is worth only 1 to 4 levels. Commander level matters; commander choice hardly does.

**Each hour of play** (real game, one seed per player; choices per 10 minutes; collecting is not a choice). Days 1 to 14 are by hour of the day's play at `81c4df3`, as are the 1-hour and 8-hour players to day 60. For the 4-hour and 12-hour players, days 30 and 60 are the day's average from the rules agent's runs at `7cf97c9`, which has wrecks, convoys and goals.

| Day | 1 hour | 4 hours | 8 hours | 12 hours |
| --- | --- | --- | --- | --- |
| 1 | 16 | 6 to 16 | 4.5 to 16 | 3.3 to 16 |
| 7 | 6.3 to 6.7 | 3.7 to 7.8 | 3.8 to 5.2 | 4.7 to 7.8 |
| 14 | 4.0 to 6.0 | 4.7 to 8.2 | 2.3 to 7.3; under 3.3 from hour 4 | 1.7 to 6.2, under 2.4 from hour 8; with wrecks and convoys 3.0 to 8.7 |
| 30 | 5.3 to 5.7 | 4.8 average | 2.2 to 6.0 | 4.7 to 7.8 in every hour, about half of it scouting (`1a862ab`, 2 seeds) |
| 60 | 5.3 to 5.7 | 5.5 average | 0.7 to 5.0; two hours with one kind | 1.7 to 4.7 in one seed, 3.5 to 7.5 in the other; 22% to 62% scouting |

**Where the game runs out.** In the first week all twelve hours hold up. From the second week the game holds for three to four hours a day. After that, without wrecks and convoys, an hour has about two choices per 10 minutes of two or three kinds, with waits of 15 minutes. With them (`b268e6d`, below) the late hours of day 14 fill again, but mostly with scouting. On day 30 both the 4-hour and the 12-hour player have 5 to 8 choices per 10 minutes; by day 60 the 12-hour player has between 2 and 7 depending on the seed, and close to half of them are scouting; there are 0 to 2 upgrades a day and raids on rivals are 0 to 12 a day.

**What an extra hour earns.** Upgrades on day 60: 180 at 1 hour a day, 193 at 4, 194 at 8, 201 to 202 at 12; Nexus 12, 13, 13, 13 to 14. Twelve times the play buys 12% more. On day 60 the 12-hour player's income is 96% production and its stores are full.

**What is missing there:** something to spend on and decide about that a builder does not gate, and a reason to fight rivals once stores are full. The war for the two thrones (from day 21, contract written, not built) is meant to be both.

**Speed-ups** skip 19% of building time at 4 hours and 28% at 12 from day 30 (`7cf97c9`), against the build prompt's quarter. The 4-hour player is under it.

**Week two at `b268e6d`** (wrecks, convoys to ambush, a guild goal; 14 days; 4 seeds at 4 hours, 2 at 12).

| Measure, day 14 | 4 hours a day | 12 hours a day |
| --- | --- | --- |
| Choices per 10 minutes, by hour | 3.7 to 7.3 | 3.0 to 8.7 in every hour (was 1.7 to 2.3 in hours 8 to 12) |
| Kinds in the hour | 5 to 13 | 4 to 14 |
| Share of the commonest choice | 36% to 60% | 30% to 68% |
| Raids on the base that fell | 20 of 80 (25%) | 8 of 53 (15%) |
| Worst night, hours of production | 1.3, 2.5, **14.0**, 1.0 | 3.8, 5.1 |

- **The hours fill, but with one thing.** Scouting is 53 to 66 of about 135 choices a day at 4 hours and about 180 of 400 at 12. That is a repeated tap, not a decision each time.
- **Ambushing convoys loses.** 17 to 46 ambushes a seed in days 8 to 14, 60% to 80% lost, paying under 2 hours of production in all.
- **Wreck fights** (18 to 66 a seed, up to 13 lost): their battle loot is 1.2 to 2.6 hours of production in the week, about what the troops lost cost, against 59 to 80 hours from hunting. That is not the whole pay: a held wreck pays as the load the march brings home, growing with level, and my tool reads battle reports only. So what a wreck is worth against a hunt is **not measured yet**. The core's glass is flat at 30.
- **Not measured:** glass income against its uses; what a held wreck pays; the war for the two thrones, which the rules agent built after these runs (its own 100-day runs without a player: all five guilds ruled in every one of 4 seeds, the longest-ruling for 31% to 38% of the time).

**The night limit failed late; a rule now caps it.** Worst night seen: 14.0 hours of production (one of four seeds by day 14, `b268e6d`), 12.2 for the 8-hour player and 21.5 for the 1-hour player over 60 days (`81c4df3`), 29.8 for the 12-hour player (`7cf97c9`), against the proposed limit of 8. The cause is growth: one march carries 3.5 hours of the defender's production at Nexus 5, 13 at Nexus 13 and 19 at Nexus 15. Slower carry growth is not the fix: at 1.25 a level "Raiding pays" drops to 2.5 times. At `1a862ab` all raids since the player last acted take at most 6 hours of production together (`fairness.away_loot_max_h`). **For the owner:** this adds to the build prompt's "carry is the final cap".

Measured at `1a862ab`:

| Player | Seeds | Raids that fell | Worst night before | Worst night now |
| --- | --- | --- | --- | --- |
| 4 hours, 14 days | 4 | 20 of 80 (25%) | 1.3, 2.5, 14.0, 1.0 | 1.3, 2.5, 6.4, 1.0 |
| 12 hours, 60 days | 2 | 36 of 216 (17%); asleep 28 of 62 | 29.8 (one seed) | 11.5, 12.5 |

The rule works on loot, and the hole is much smaller. **By my measure the late game still fails the limit of 8**: the measure adds the troops killed to the loot, and counts every loss at home between one morning and the next. Either the cap should count troops too, or the owner accepts about 12. Not checked: the 1-hour and 8-hour players over 60 days with the rule.

Same two runs, 12 hours a day at `1a862ab`: Nexus 13 and 14 on day 60 (one seed reaches 14, the first to), 201 and 202 upgrades, speed-ups 22% and 25% of building time, 0.8 to 0.9 threats an hour.

## 0d. Making hours count: a second line of progress (proposal, nothing built)

Model: `tools/empire_balance_hours.py`. What goes in is measured (section 0c) except one assumption: a player who is paid for worthy fights keeps finding them. Today such fights fall to about one a day from week three. Every number is provisional and **the owner decides**.

**What the build prompt plans, and what each would add.**

| Line | In the build prompt | Gated by | Uses idle stores | 12 hours against 4, days 7, 14, 30, 60 |
| --- | --- | --- | --- | --- |
| Research Lab, four branches | yes | time on its own queue, and the Lab's level | yes: about 14 hours of production a day | 1.02, 1.01, 1.01, 1.00 |
| Clan tech by donations | yes | what members give | yes | with research: 1.04, 1.04, 1.05, 1.05 |
| Mastery | yes | play | no | 1.00: the prompt says it never adds combat stats |
| Veteran rank | **no** | play: fights against worthy rivals | no | 1.06, 1.06, 1.09, 1.10 |
| Commander growth, Rift gear | commanders yes, gear no | the Rift's wall | no | not modeled: the passive is capped at 8% to 14% in the pool |
| Siege works | built with the thrones | wars | yes: about 50 hours of alloy a war | war only |

**The finding.** Everything the prompt plans goes into the soft-capped pool, and the pool is there to keep players close. Research is as time-gated as builders. So with the prompt alone, 12 hours a day is worth at most about 5% in strength over 4 hours. Hours can only count for more with something outside the pool. That departs from the prompt's "power compression", so it is the owner's choice.

**Recommended: two things.**

1. **Research Lab** as the prompt has it, with one queue of its own: 12 nodes, 1% a level into the pool, 4 hours and 16 hours of a Nexus 2 colony's production for the first level, both growing 1.35 a level. All nodes to level 6 take 29 days of queue and about 820 hours of production. It empties idle stores. It does not make hours count.
2. **Veteran rank, paid with honours.** A win against a rival's base, camp, convoy, gate or siege line at least 70% as strong as the player pays 10 honours; monsters pay none. The day's first 10 wins pay in full, the next 20 at 60%, later ones at 40%; a lost attack costs 15. That is 21, 83, 127 and 170 honours a day at 1, 4, 8 and 12 hours. Rank n costs 60 + 30 × (n − 1) honours and adds 2% attack and health, outside the pool; 25 ranks; the rank halves every 30 days. Honours cannot be bought and there is no daily task.

| Day | Rank at 1, 4, 8, 12 hours | 12 hours against 4 | 4 hours against 1 |
| --- | --- | --- | --- |
| 7 | 1, 2, 3, 4 | 1.06 | 1.02 |
| 14 | 2, 6, 7, 9 | 1.06 | 1.08 |
| 30 | 4, 10, 13, 15 | 1.09 | 1.11 |
| 60 | 5, 12, 16, 18 | 1.10 | 1.13 |

**Against the conditions.**

- **At most 1.5 times:** the top rank is +50%, so two players of one level cannot differ by more through rank. One number, `fairness.marathon_strength_bp` 15000. With guild tech as well the model gives 1.15 at most on these days.
- **The careful 4-hour player still wins:** with day-60 ranks (12 against 18) at Nexus 9 and 13, the 4-hour player who scouts breaches the 12-hour base with 10 to 14 of 70 armies tried. In the field it beats every 12-hour army of one or two kinds, and 32 to 34 of the 40 with three or more. With the same army on both sides the 12-hour player wins.
- **Gains slow, never stop:** an extra hour pays 21 honours at first, 11 from the fifth hour, 6 from the thirteenth.
- **A reason to fight rivals with full stores:** only rivals pay honours.
- **Not known:** whether 10% is enough for the owner. It is what keeps the second condition true: at 25% the careful player loses the field to most mixed armies.

A weakness the model found on the way: in the field, at equal strength, only 3 of 70 armies beat an even mix. Choice of army hardly matters against a balanced march.

## 0e. The thrones war, the Rift rerun, and two repairs asked for

**The war for the two thrones, with a player** (the rules agent's run at wt-sim `b2a2503`, 4 hours a day, 60 days, **one seed**; machine too busy for my own seeds, so this is a first reading, not a result).

| Measure | Seen | Reading |
| --- | --- | --- |
| Wars | 11, from day 23 | one about every three days |
| Thrones changing hands | 6 times, among four computer guilds | no runaway ruler |
| The player's guild ruling | never | **to watch**: one seed, but a player who can never rule has no war to win |
| The player's points a war | 70 to 216 | top spoils (200) in 3 wars of 11, middle (100) in 8, lowest in all |
| Troops dead in wars | 22 hours of production in all; 9 at most in one war | under the 12 I would fail |
| Alloy on works and walls | about 50 hours of alloy production a war | stores are no longer full: 160,000 of 298,000 on day 60 |
| Upgrades on day 60 | 186, against 193 without wars | the war costs seven upgrades: a real choice |
| Choices a day | 75 to 101 on days without the tool's error | lower than the 114 to 133 before; the pace player also counts "pick a war" 363 times on one day, which is its own error |

**The Rift, rerun here** with the lane library from the build server (`tools/rift_depth.gd levels=1,8,15`, 3.5 minutes). It gives exactly the table in D-054: with commanders of level 1, 8 and 15 the deepest levels are 12 to 14, 25 to 27, 38 to 41 on the first stage; 8 to 9, 22 to 23, 34 to 36 on the second; 14 to 15, 27 to 30, 41 to 45 on the third; 18, 30 to 33, 44 to 47 on the fourth. Section 0c's reading stands, now checked by me: the second stage sets the wall, at 9, 23 and 36.

**Repairs sent to the rules agent, not yet built.**

- **The night.** The cap at `1a862ab` counts loot taken at home. The limit of 8 means everything lost while away for over an hour: at home and out there, loot and the cost of troops killed. Asked for: `fairness.away_loss_max_h` 8 counting all of that, after which rivals pick no new target of ours until the player acts.
- **Ambushes** lose 60% to 80% because the pace player sends 80% of whatever is home at every hostile march, and the game shows no odds for an ambush (`preview` returns none). Asked for: odds for an ambush when the march has been seen, the pace player ambushing only at odds of 1.2 or better with a counter army, and escorts of two unit kinds so that scouting finds the answer. Target: 70% or more of ambushes sent are won.

## 0f. Research Lab: the first levels are thin (proposal, not to be built until the coordinator says)

Worked out on paper; nothing was run. As built, a node's first level takes about 4 hours and gives +1%. In week one a 4-hour player finishes about 31 researches (all 12 nodes to level 2, 7 to level 3): each unit pair is +2% to +3% by day 7, and day 1 sees one research finish.

The build prompt fixes 10 levels, cost and time growing 1.35 a level, and level n needing Lab 2n. It does not say what a level is worth.

| Level | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | Total |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Worth now | 1% | 1% | 1% | 1% | 1% | 1% | 1% | 1% | 1% | 1% | 10% |
| Worth, proposed | 2.5% | 2% | 1.5% | 1% | 1% | 0.5% | 0.5% | 0.5% | 0.25% | 0.25% | 10% |
| Hours now (prompt) | 4.0 | 5.4 | 7.3 | 9.8 | 13.3 | 17.9 | 24.2 | 32.7 | 44.1 | 59.6 | 218 |
| Hours, proposed | 1 | 2 | 4 | 8 | 13.3 | 17.9 | 24.2 | 32.7 | 44.1 | 71.1 | 218 |

- **Worth more early** stays inside the prompt. The total at level 10 and the soft cap are unchanged. At the levels reachable now it gives everyone more: 8.5% a node at level 6 against 6%. Rivals get the same 70% share, so nobody gains on anybody.
- **Quicker early** departs from the prompt's 1.35 on time for levels 1 to 4 and 10, so **the owner decides**. Total queue time to level 10 is the same.
- **Day 1 to 7 with both:** day 1 has three or four researches done at +2.5% each instead of one at +1%; by day 7 all 12 nodes are at level 3, +6% each instead of +2% to +3%. The queue is then held back by the Lab's level, not by time, about half of week one.
- **Pace:** research is not something the Nexus waits for, so the Nexus is not slowed directly. But the first level costs 16 hours of a Nexus 2 colony's production, and quick levels let a player spend that much sooner, against builders. **Not measured**; it needs a pace run.
- **To check before building:** the strength gap for 3 Nexus levels (20% to 35%) with 2.5% steps early.

## 0g. Veteran rank, the Lab and the night cap, built: first readings (wt-sim `9ceba14`)

From the rules agent's 60-day runs, read by me, not rerun: **one seed each**, and not all at the same commit, so these are first readings. 1 hour a day twice, 4 hours twice, 12 hours once.

| Measure | 1 hour | 4 hours | 12 hours | Reading |
| --- | --- | --- | --- | --- |
| Upgrades, day 60 | 180, 183 | 203, 205 | 215 | hours count a little more than before (180, 193, 201) |
| Nexus, day 60 | 11, 12 | 13 | 14 | nobody near 15 before day 70 |
| Veteran rank, day 60 | 3 | 9 to 11 | 16 | rivals have 12 |
| Costliest absence, troops and all | 7.9 | 7.9, 7.9 | 7.9 | **the night limit of 8 holds** in all five runs |
| Raids on the base that fell | 60 of 84, 52 of 94 | 29 of 72, 25 of 89 | 40 of 113 | **too many**: 28% to 40% at 4 hours, 55% to 71% at 1 hour, against about 25% before |
| Ambushes won, lost | 1 and 0 sent | 28 to 0, 38 to 0 | 112 to 0 | repaired: sent only at good odds |
| Wars in which our guild ruled | 3 and 2 of 11 | 3 and 5 of 11 | 4 of 11 | repaired: was never |
| Troops dead in all 11 wars, hours of production | 5, 4 | 5, 17 | 7 | small |
| Scouting, share of the last day's choices | 43%, 41% | 61%, 69% | 68% | **worse**: the hours are filled with one tap |

**What is wrong.**

- **Rivals out-rank the players they were set by.** Rivals follow my model's 4-hour rank (12 on day 60). The real 4-hour player finds about 1.6 worthy wins a day, not the 11 I assumed, and reaches 9 to 11; the 1-hour player reaches 3 and is about 17% weaker than every rival. That is the likely cause of the raids. Asked for: rivals at about 1, 4, 7 and 8 on days 7, 14, 30 and 60, then the raids measured again. My assumption of 2.8 worthy wins an hour was wrong by a factor of five or more; the rules agent's 50 honours a win with steps at 2 and 5 wins fits what the game has.
- **The 3-level strength gap with the new Lab values** is 37.3% raw at Nexus 1 and 36.6% at Nexus 2 (the rules agent's figures), above the build prompt's 35%. My front-loaded values cause it. Asked for: 2% for the first level instead of 2.5%.
- **Scouting** is now 61% to 69% of what a 4-hour or 12-hour player does on day 60.
- **The 12-hour player's stores are full again** on day 60, wars and research included.

## 0h. After the corrections (wt-sim D-062): what holds and what does not

**60 days, the rules agent's runs read by me** (1 hour: 4 seeds; 4 hours: 2; 12 hours: 2).

| Measure | 1 hour | 4 hours | 12 hours |
| --- | --- | --- | --- |
| Raids on the base that fell | 79 of 213 (37%) | 50 of 193 (26%) | 43 of 221 (19%) |
| Costliest absence, hours of production | 7.9 in all four | 7.7, 6.8 | 5.9, 7.9 |
| Upgrades, day 60 | 180 to 187 | 197, 197 | 214, 214 |
| Nexus, day 60 | 11 to 12 | 12 | 13 |
| Veteran rank, day 60 (rivals 8) | 8 | 12, 15 | 17, 16 |
| Ambushes won, lost | 5 to 0 | 62 to 0 | 134 to 0 |
| Wars our guild ruled, of 11 | 2 to 4 | 4, 4 | 5, 4 |
| Scouting, share of the last day's choices | 15% to 31% | 25%, 26% | 26%, 41% |

Raids at 4 hours are back at the aim (about a quarter), the night limit holds in all eight runs, and the 1-hour player is no longer far weaker than every rival. Hours now buy 214 upgrades against 197 and 183, and four to five ranks (8% to 10% in strength) between 12 and 4 hours.

**14 days, my own four seeds at 4 hours** (`tools/empire_balance_pace.py`):

- **Raids in the first two weeks almost never succeed:** 6 of 88 fell (0, 2, 0, 4). The quarter in the table above comes later. A careful new player is not yet losing sometimes.
- Worst night 1.5 to 3.4 hours. Threats 1.0 to 1.7 an hour.
- The player's own attacks are lost more often: 19 to 81 of about 290, against 25 to 46 before.
- **Day 14 has fewer choices:** 1.7 to 5.7 per 10 minutes by hour, against 3.7 to 7.3 before. Part of this is honest: one scout now covers 25 tiles, so the repeated tap is gone. In one seed two of the four hours have 2 to 3 kinds of choice only.
- Nexus 8 to 9 and 127 to 132 upgrades on day 14, against 9 and 130 to 132.

**The 3-level strength gap: which reading.** The build prompt lists research in the bonus pool and then says a base 3 levels higher is "typically 20% to 35% stronger in raw stats, before the underdog modifier". I read raw as everything before the underdog modifier, research included. On that reading the gap is 37.0% at Nexus 1 and 36.1% at Nexus 2, and 33.1% or less from Nexus 3: **a fail at the two lowest levels.** It is not loosened here. It does no harm in play today, because players under Nexus 6 are protected and cannot be raided, and no Lab value fixes it (a flat 1% a level still gives 35.9%). For the owner: accept it at protected levels, or have research start at Nexus 3.

## 1. How it is measured

| Tool | What it does | Time |
| --- | --- | --- |
| `tools/empire_balance_model.py` | A second, independent copy of the fight and the economy curves, in integer math | |
| `tools/empire_balance.py agree` | Runs 400 random fights (seed 1) and every economy curve for levels 1 to 15 through both the model and the real GDScript (`tools/empire_balance_cases.gd`), and compares every integer | 1 s |
| `tools/empire_balance.py fight` | Units, best mixed strategies, numbers against quality, scouting, rival bases, exploits | 70 s |
| `tools/empire_balance_world.py targets` | The fairness targets as pass or fail checks | 110 s |
| `tools/empire_balance_world.py economy`, `raids`, `population`, `marathon`, `citadels`, `rift`, `thresholds` | The tables in this file. `--set a.b=value` tries a config change without editing the file | up to 110 s |
| `tools/empire_balance_pace.py` | The real game on several seeds at once: every battle report, raids asleep and awake, what a night costs. `--set` tries a number | 3 to 5 min for 12 days, 3 seeds |
| `tools/tests/test_empire_balance.py` | 12 tests of the tools themselves | 15 s |
| `tools/empire_pace.gd` (the rules agent's) | One player in the real game for 60 days | 10 to 25 min |

The model agrees with the game on every one of the 400 fights and every curve. The test suite fails if that stops being true, and it has already caught two rule changes.

**How sure the results are**

- Fights are deterministic, so a fight result is exact for the armies tried. The uncertainty is in *which* armies are tried. An army pool is every split of the supply limit into 3 or 4 equal parts across the unlocked units, with and without one Breacher: 70 to 140 armies a side, 4,200 to 33,600 fights per table. Going from 4 parts to 5 moved unit shares by up to 15 points, so shares in section 3 are good to about that.
- Best mixed strategies come from fictitious play. Each table reports its gap (how much a player could still gain by changing): 0.013 or less on a scale of 0 to 1.
- The population model is an abstraction: 10-minute steps, 100 to 120 players, 1 or 2 seeds. Between seeds, progress moves by about 1%. Against the real game it runs about one Nexus level slow. Read its ratios and its direction. Do not read its days.
- Real-game pace runs are one seed each, and four of them were at the commit before `a2e91a7`. They are marked.
- The Rift uses the reference lane model with each stage's reference layout and no player skill.

## 2. Fairness targets

`python3 tools/empire_balance_world.py targets --players 120 --seeds 2`

| Target (build prompt) | Result | Measured |
| --- | --- | --- |
| Strength gap: 3 levels higher is 20% to 35% stronger raw, under 20% after modifiers | pass | 21.8% to 34.3% raw, 16.7% at most after the underdog bonus. Raw = towers plus a full march at home; the prompt does not define it |
| Underdog raids, 3 levels up | **fail** | Wins against 10% of rival bases at worst |
| Underdog raids, 5 levels up | **fail** | 18% at worst |
| Raiding pays: loot at least 5 times the cost | **fail** | 37 times where a raid can be won at all. At level 15 no army tried beats any rival base |
| Attacker recovery: at most 15 minutes | pass | 0.5 minutes |
| Farming weaker players: at most 25% of even-level loot per hour | **fail** | 49% to 78% |
| Marathon progress: 12 hours at most 1.5 times the 2-hour player at day 60 | pass | 1.06 in the model. See section 6: it passes for a bad reason |
| Paid progress: at most 15% | pass | 1.6%. The store does not exist; this is the build prompt's description of the pass and packs |
| Level pace: Nexus 15 around day 100, nobody before day 70 | pass in the model, **fails in the real game** | The real 12-hour player reached Nexus 15 on day 43 (one seed, previous commit) |
| Economy: sources and sinks in balance | **fail** | Sources are 0.84 to 0.85 of sinks at Nexus 1 and 2, then 1.05 to 1.27. What overflows a full store is not counted |
| New players: protected players are not raided | pass | 0 raids landed |
| Casual pace | dropped | The owner dropped it in D-049. A 30-minute player may fall behind. The gap is in section 6 |

The underdog and raiding failures have one cause. Before `a2e91a7` these passed, because a breach counted even when every attacker died. The survivor rule is right (section 3), but with it and structure growth of 6% a level, defense now wins too often at high level. The package in section 4 is the proposed fix.

**Not testable yet, and what each waits for**

| Target | Waits for |
| --- | --- |
| Earned speed-ups cover a quarter of build time | Speed-ups. The rules have none yet |
| Pass access, paid raid power | Gems, the season pass, the store |
| Vengeance rally | Rallies |
| Tower variety | Bases the player lays out. Today a base's towers come from its level |
| PvE pace | The story acts |
| Secured resources | Nothing: it is a property of the code, tested in `client/empire/empire_tests.gd` |
| Guild targets, citadel and gate fights | Guilds with more than one real player, and citadel rules |
| Anything about real players' choices | A playtest |

## 3. The fight

**Units.** Every unit costs 9 resources per supply (the Titan 11.3). Power per supply is 15.5 to 16.0 for five units and **18.2 for the Hornet**. No unit is dead: every one appears in some best mix. Share of supply in the best open-ground mix:

| Level | Trooper | Ghost | Aegis | Bulwark | Hornet | Breacher |
| --- | --- | --- | --- | --- | --- | --- |
| 5 | 9% | 20% | 10% | 0% | 31% | 30% |
| 9 | 11% | 20% | 18% | 14% | 27% | 10% |
| 15 | 0% | 31% | 35% | 8% | 26% | 0% |

No army beats every other. The best strategy mixes two to six armies. Troopers leave the open-ground fight at level 15, but they are the best raiders of rival bases because they carry the most. An earlier version of this file's tools reported Ghosts as dead: that was a bug in the army generator, since fixed and tested.

**Numbers against quality.** With the same mix on both sides the fight follows a square law. On open ground, equal armies destroy each other. 115% wins and loses 45%. 150% loses 20%. 200% loses about 10%. The loser always loses everything. Only 11% to 12% of pairings of equal-cost armies are close (the two sides lose within 25% of each other). That is a cliff: a fight is usually decided before it starts, and the decision is the scouting and the choice of army. Whether that is the tension the owner wants is a playtest question.

**Does the choice of army matter?** Yes, in a narrow band. Share of all armies that breach an even-mix garrison and live:

| Garrison, as a share of a march | Level 5 | Level 9 | Level 13 |
| --- | --- | --- | --- |
| 40% | 99% | 81% | 0% |
| 60% | 63% | 19% | 0% |
| 80% | 6% | 0% | 0% |
| 100% | 0% | 0% | 0% |

So at level 5 skill decides fights against a garrison of 60% to 80% of a march, at level 9 against 40% to 60%, and at level 13 nothing works. An equal garrison at home is never breached by one march at any level. The defender's edge grows with level because structures grow 6% a level and units do not grow.

**Scouting pays.** Against rival bases at level 9, the one best army sent blind wins 79% and nets 2,616; the best army for each scouted base wins 100% and nets 3,812; an even mix nets 835. A scout costs 15 energy. 22 to 47 different armies are the best answer to some base, so there is no one army to memorise.

**Bonuses** (level 9, smallest even-mix march that breaches an equal garrison, as a percent of it): none 156, War Note 146, Ward Note 174, both 160, dig-in at its cap 180, revenge 150. Reinforcements work as expected. Bonuses stay inside the pool: full value to +30%, half to +90%.

**Exploits checked**

| Exploit | Result |
| --- | --- |
| Splitting a march | Loses. The whole march does 52% damage; two halves do 5% each and all die. Tested |
| One-unit attacks | Not a hit, kills nothing, costs 1. **But the battle report shows the whole garrison**, cheaper than a scout. Proposed: a lost attack reports only what it fought |
| Sham hits to close a colony | **Open.** 15 Troopers (half the supply limit) losing on purpose cost 75. Six of them (450, less than one real march) fill the daily hit budget, close the colony to real attackers for 24 hours and give +25% dig-in. Needs a friend outside the guild. See section 8 |
| Recalling to dodge | No gain. Coming back takes as long as going out |
| Sheltering everything | Not dominant. Against an equal attacker a garrison at home loses nothing and the sheltered base loses 5,455. Against 300% sheltering is right. A real choice |
| Chain attacks | After one total breach of a rival the attacker has 16 of 58 supply left and the second attack fails |
| Nexus rush | Nothing requires other buildings before the Nexus goes up. Not measured. Proposed: Nexus level N needs two other buildings at N-1 |

## 4. Numbers sent to the rules agent

Applied in `a2e91a7`: a breach needs a surviving attacker (before it, 90% to 99% of breaches of an equal garrison left no attacker alive, and still paid loot); `ward_note.defense_bp` 1500 to 2000; `level_growth_bp` 10300 to 10600.

**The last one was my mistake when applied alone.** It fixed the strength gap and broke the fights above. The replacement is a package of four, all provisional, measured in the model and not yet in the game:

| Change | Old | New | Evidence |
| --- | --- | --- | --- |
| Units gain HP and attack with level as structures do | no growth | × `level_growth_bp` per level | Removes the level drift: with it, towers and walls stop the same share of a march at every level |
| `base_defense.level_growth_bp` | 10600 | 10290 | Strength gap 20.3% to 35.8% raw, 18.1% after modifiers. The 35.8% is 0.8 over the target at one low level where a tower is added; whole towers cannot hit the band exactly |
| `towers_at_level_1`; `tower_hp_x100`; every `tower_attack_x100` | 1; 26000; as is | 3; 20800; × 0.8 | An empty base falls to 46% to 50% of a march at every level. Today it is 30% at level 1 and 118% at level 15 |
| `rivals.garrison_supply`; `garrison_supply_per_level` | 18; 2 | 34; 1 | An even, unscouted march wins 72% of rival bases at level 3, about 40% at level 5, 32% at level 9, 36% at level 13. It is a cliff: at level 5 a garrison of 36 gives 68% and 40 gives 7% |

Also sent, not yet applied:

- **Army size.** A full army at home is 1.2 marches at level 1, 3.3 at level 9, 4.1 at level 14, and attackers bring one march. So a player at home cannot lose. Proposed: `limit_supply_per_barracks_level` 4 to 2 and `limit_supply_per_nexus_level` 5 to 3, for 1.9 to 2.5 marches. In the population model this takes attacks between players from 2% won to 45% won, and loot lost from under 1% of income to 32% to 43%. That is too far the other way, so the right value is in between and needs the package first.
- **Stakes.** Units cost 9 per supply forever and production grows 25% a level, so a full army costs 1.4 hours of production at level 1 and 0.4 at level 14. Losing an army is free. Proposed: unit cost grows 25% per level of its training building, from 4 times today's base, so an army is about 6 hours of production at every level. Raiding still pays 9 times or more.
- **Hornet** attack 3800 to 3500. Untested.
- **Long marches.** The citadel ring is 27 minutes away. A march there ties a slot for 54 minutes, the time of 3.4 local hunts. Inner sites pay no more than local ones of the same tier. A far site needs to pay about (one-way minutes ÷ 8) times a local one: 3.4 times at the citadel ring, 2 times mid-ring.
- **Gates** (+1.5% each, three at most) move a fight by about 4 points on the scale above. Fine while they stay in the pool.

Asked by the rules agent and **not answered**: evidence for `ai_raids_per_day`, `hospital_beds`, `hunts_per_tier`, respawn times, and the rivals' `dare_odds_bp`, `reckless_bp` and `muster_bp`. The real game's own record says the direction: over 60 days the 2-hour player won 1,096 fights and lost 0, and held 110 raids and lost 0.

## 5. The economy

Exact tables from the cost and yield curves (`economy`):

| Nexus | Made per hour | Next level of everything, in hours of production | In builder hours | Full army, in hours of production | Full store open to loot, in hours of production |
| --- | --- | --- | --- | --- | --- |
| 1 | 318 | 17 | 0.1 | 1.4 | 25 |
| 5 | 774 | 117 | 11 | 1.5 | 49 |
| 9 | 1,893 | 195 | 169 | 0.9 | 92 |
| 13 | 4,626 | 324 | 1,085 | 0.5 | 171 |

- **Builders are the only limit after week one.** By Nexus 9 a level needs 169 builder hours and 195 hours of production, but hunting and the Rift add more income than production, so stores sit full. In the model 30% of a 2-hour player's income overflows, 50% of a 4-hour player's and 71% of a 12-hour player's.
- **Raiding pays, nearly for free:** 37 to 85 times its cost. Too generous to make a raid a decision. The stakes change in section 4 addresses it.
- **Farming pays too well.** A first hit 5 levels down earns 49% to 78% of even-level loot per hour; the target is 25%. The cause is in section 8.
- **Turtling and raiding.** In the model the turtle ends level with the 4-hour player and the raider level with the 2-hour player. Neither is always best, but only because nothing a raider wins can be spent. This is not evidence of balance.
- One monster pays 1.2 hours of production at every level. That is consistent across levels, and it is why hunting crowds out everything else.

## 6. Hours played (D-049)

**Base progress in the population model, as configured** (progress = total building levels; 120 players, 2 seeds):

| Day | 30 min | 2 h | 4 h | 8 h | 12 h | 12 h ÷ 2 h | 12 h ÷ 4 h |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 7 | 57 | 85 | 100 | 119 | 127 | 1.49 | 1.27 |
| 30 | 132 | 160 | 172 | 179 | 183 | 1.14 | 1.06 |
| 60 | 180 | 197 | 204 | 208 | 208 | 1.06 | 1.02 |

The 30-minute player is one Nexus level behind the 2-hour player at day 60, and 9% behind in progress.

**The real game** (`empire_pace.gd`, one seed each, the commit before `a2e91a7`), upgrades finished:

| Day | 2 h | 4 h | 8 h | 12 h |
| --- | --- | --- | --- | --- |
| 7 | 84 | 98 | 115 | 125 |
| 30 | 158 | 167 | 174 | 178 |
| 60 | 192 | 197 | 202 | all buildings at 15 by about day 45 |

Nexus 14 on day 60 for the 2-, 4- and 8-hour players alike.

**Does an active hour hold up? No.** After the second week an 8-hour player has 3% more than a 4-hour player. The fourth hour and the twelfth produce nothing that lasts. On day 30 the 4-hour player made 125 choices in 4 hours (about 5 every 10 minutes), 42 of 48 five-minute windows had one, and the longest gap was 11 minutes: the hour is busy. But the choices are one loop, heal, scout, hunt, train, with one upgrade in the whole day, and no fight could be lost (986 won, 0 lost). The 8-hour player's most common choice was 40% of all choices. Income on day 30 was 65% to 70% from production, 24% won, 5% to 9% from the Rift. Play does not run dry. It stops mattering.

What would make hours matter, sent to the rules agent: fights that can be lost (section 4), something to spend winnings on that builders do not gate (earned speed-ups are next on the rules agent's list), and far sites worth a long march.

**Marathon progress: three options for the owner.** The model with build times cut to a quarter and costs tripled is a world where resources are the limit, so play matters:

| | Day 7 | Day 30 | Day 60 |
| --- | --- | --- | --- |
| 2 h / 4 h / 8 h / 12 h progress | 51 / 63 / 75 / 78 | 98 / 118 / 144 / 153 | 137 / 162 / 198 / 207 |
| 12 h ÷ 2 h | 1.52 | 1.56 | 1.51 |
| 12 h ÷ 4 h | 1.24 | 1.29 | 1.28 |

- **(a) The target as written** (12 h at most 1.5 times the 2 h player). Met today at 1.06, by making hours 3 to 12 worthless. A world where play matters lands at 1.51 to 1.56: just over. Keeping (a) means holding the 8-hour player to about a fifth more than the 4-hour player.
- **(b) 12 h at most 1.5 times the 4 h player.** The world above meets it with room (1.28). It lets dedicated play pay about twice what it pays today.
- **(c) No limit.** Nothing in today's rules would produce a ratio much above 1.6, because builder time still binds.

How often does a well-played 4-hour player beat a dedicated one? In one fight, hours do not enter: only level and choices do. With a 12-hour player 0 to 2 Nexus levels ahead, a skilled attacker (best army, War Note) beats a careless garrison of up to 80% of a march at level 5 and up to 60% at level 9, where a careless attacker stops at 60% and 40%. Against a full garrison at home nobody wins. On open ground, equal marches, 4% to 10% of armies beat the even mix and the even mix beats nothing. So the skilled player wins a band of fights the careless one loses, at all three options. What the options change is how far ahead in level the dedicated player is.

**Asleep for 8 hours.** In the model nobody asleep lost a defense, under any setting tried, because a full army at home cannot be breached. The worst night possible is losing the open part of the stores: buildings are never lost, secured stock is never lost, and the daily hit budget and dig-in limit it. If army size is cut as proposed, this must be measured again: the model showed 32% to 43% of income lost to raids with the cut. That would be too much.

## 7. Tension and skill (the owner's "tense and competitive")

| Measure | Today | Proposed, provisional |
| --- | --- | --- |
| Real threats per hour of play | About 0.3 raids an hour reach a base; 0% to 4% succeed. Effectively none | 1 to 2 an hour that can succeed if ignored |
| What is at stake in one fight | An army worth 0.4 to 1.5 hours of production; loot of up to 1 to 5 hours | An army worth about 6 hours; loot capped as now |
| How often the right choice changes the result | 2% to 5% of attacks between players; a band of garrisons 20 points of a march wide against rivals | 30% to 50% of even-level fights |
| How close even fights are | 11% to 12% of equal-cost pairings are close | No proposal: the square law is the resolver's nature. A playtest should say whether the cliff feels tense or arbitrary |
| Skill gap, raiding rivals | Scouting and countering nets 1.2 to 1.8 times the blind best army, 4 times an even mix | Keep. It comes from decisions, not hours or money |
| Runaway leaders | None found: chain attacks fail, bonuses are capped, the underdog bonus holds the 3-level gap under 20% | Keep |
| Losers who cannot recover | Recovery takes under a minute, because armies are free. Buildings are never lost | With armies at 6 hours of production, a wiped army is half a day. Hurts; does not end a game |

## 8. For the owner

1. **Marathon progress against D-049.** Options (a), (b), (c) in section 6. Recommendation: (b). It keeps a ceiling, and it is the only one of the two limits that lets hours 5 to 12 be worth playing.
2. **Farming against the carry cap.** The build prompt makes carry capacity the last cap on loot, and wants farming to pay at most 25%. Both cannot hold: at even level carry already cuts loot to a quarter of what is there, so the punching-down cut on the share changes nothing. Recommendation: punching-down and repeat-hit cuts also shrink what the army can carry.
3. **Sham hits.** The prompt defines a hit as any attack with at least half the supply limit. That lets a friend close a colony cheaply. Recommendation: a lost attack counts as a hit only if it did at least partial-breach damage or destroyed at least a quarter of the garrison.
4. **A Rift-only commander bonus** (section 9). A new rule, so the owner's call.
5. **Level pace.** The real game reaches Nexus 15 on day 43 at 12 hours; the target says nobody before day 70. The rules agent has since changed costs and times; it needs measuring again.
6. **Even fights are cliffs** (section 7). Not a defect in the numbers. A question about the feel.

## 9. The Rift

The four stages' reference layouts hold alien HP up to 1.13 to 1.16 times normal with no bonus, 1.21 to 1.26 with +8% tower damage, 1.46 to 1.52 with +30%, and 1.80 to 1.87 with +60% (the pool's cap).

| Difficulty per level | Deepest level at +0% / +8% / +14% / +30% / +60% |
| --- | --- |
| × 1.09 (configured) | 2 / 3 / 4 / 5 / 7 |
| + 1% of level 1 | 13 / 22 / 31 / 46 / 82 |
| **+ 2% of level 1 (proposed)** | 7 / 13 / 16 / 25 / 40 |
| + 3% of level 1 | 5 / 8 / 10 / 16 / 28 |

The configured curve is a hard wall at level 2 to 7, while the pace tool assumes players reach level 42. The linear +2% curve gives a soft wall that moves with every bonus and ends at level 40, where `yield_levels_max` already stops the reward. Commanders give at most +8% today, which is 6 levels; a Rift-only bonus of about +3% tower damage per commander level would make commander strength the thing that moves the wall, as the owner described.

Rewards do not replace the empire: the Rift yields 35 an hour at depth 5 and 280 at depth 40, against production of 774 to 5,781, and 2% to 8% of income in the model.

Not measured: skilled tower placement, and the real lane battle, because difficulty is not wired to it yet (`battle.gd` reports every Rift attempt as cleared).

## 10. The two citadels (D-051)

Level 9, both Notes playing, smallest even-mix march that breaches an equal garrison (percent of it). No voices: 160.

| Voice strength | War holder attacks a plain guild | Plain guild attacks the Ward holder | War holder attacks Ward holder |
| --- | --- | --- | --- |
| 5% | 156 | 164 | 160 |
| 10% | 156 | 166 | 160 |
| 15% | 152 | 170 | 160 |
| 20% | 152 | 174 | 160 |

Proposed, provisional: **War Voice** +10% attack and +15% march speed; **Ward Voice** +10% defense, healing 25% faster, gathering +25%. The non-combat halves are guesses.

- **Equal value.** At 10% the War Voice is worth 4 points and the Ward Voice 6. Close, and the march speed is meant to even it.
- **No snowball.** Both sit inside the pool, so a holder already playing a Note gets less than face value above 30%. The holder gets no voice bonus when defending the citadel itself, so holding one does not make it harder to take.
- **No stalemate.** When the two holders meet, equal voices cancel exactly and the fight is the plain one. Each voice only tilts fights against everyone else.
- **Two friendly guilds taking both.** Nothing in the numbers stops it. Proposed rules: a voice fades by a fifth each day its holder has not fought the other citadel's holder, and is restored by doing so; a player who changes guild gets no voice for 7 days. Untested: needs guilds.

## 11. Not done

- The package in section 4 is measured only in the model. The fight report and the targets must be rerun when it lands.
- The rules agent's questions listed at the end of section 4.
- Speed-ups earned by winning fights landed in wt-sim `60d5b95` after these measurements. Their effect on pace and on the marathon ratio is not measured.
- Hour-by-hour activity for hours 1 to 8 on days 1, 7, 30 and 60 at the current commit. The figures in section 6 are day 30, at the previous commit.
- Guild fights, rallies, reinforcement between real players, gates and citadel sieges.
