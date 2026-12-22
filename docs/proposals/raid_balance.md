# Proposal: raid balance

A proposal for the owner to decide on after playing. Nothing here is applied: `config/balance/raids.json` is unchanged, and no rule was built.

> **Builder's note, 2026-12-22: not recommended as it stands.** The build prompt gives the Breacher triple damage to towers and walls. This version takes that away and gives it to the Bulwark, which changes what both units are for. Beside other units the Breacher then costs an army win rate on two of three bases. A second version that keeps the Breacher's triple damage is being worked out.

## What's wrong now

Measured with `tools/raid_balance.py`, which plays about 7,000 raids in the C++ core in under half a minute:

- **The Breacher is required.** Without one, 0 to 1% of armies win. In the same army, a Breacher adds 35 to 89 points of win rate over the best other use of its supply.
- **Nothing else is worth its supply for its own sake.** Ghosts' disabling is worth 1 to 5 points. Hornets, Troopers and Ghosts are never the best pick.
- **Wins are slow**: the middle win takes 139 to 170 s of a 180 s limit.
- **The garrison is all out of the Core** 6 to 12 s after the first landing.

The cause is in the rules' shape. Only a siege unit stands still to shoot towers. The rest walk past under fire, at a third of the Breacher's bonus against structures, and reach a Core with too much HP for whoever is left.

## What the proposal does

| Change | Why |
|---|---|
| Structure damage: Breacher 300% to 100%; Bulwark 100% to 300%; the others 100% to 200% | Any army can break towers, and the Breacher is one way of several |
| Limits per army: 12 Troopers, 4 Hornets, 4 Aegis, 4 Ghosts, 5 Bulwarks | With everyone stronger, armies of one type would win. The limits stop that without weakening mixed armies |
| More HP for Troopers, Hornets, Aegis and Ghosts, less for Bulwarks; more damage for Troopers, Hornets and Bulwarks | Units live long enough to matter. HP and damage also apply to garrisons |
| Aegis shield 80 to 200 HP; Ghost reach 2 to 2.5 tiles, disabling 5 to 10 s | Their abilities decide raids |
| Walls: 400 to 600 HP, hold 4 to 6 s | Units reach a wall before it falls |
| Garrison: one unit every 4 s, not every 1 s | It comes out over the raid, not in one clump |
| Core HP: Twin Forks 2000 to 1200, Long Gallery 2000 to 700 | Shorter raids |
| Three Gates' garrison: 6 Ghosts, 4 Troopers, 2 Hornets, 2 Bulwarks (was 2, 5, 3, 2) | Troopers beat Ghosts, so Troopers have a base that suits them |

It's 30 numbers in one file. Tried on an almost identical set, putting each change back on its own showed no large part to drop: most cost some unit its niche, let a one-type army win or slowed raids. The Ghost's reach and time, the wall's hold and Long Gallery's Core matter least.

## Before and after

400 armies drawn for each base, each played with every unit in the same slot (`--seed 1`). "Contributes" is a unit's win rate minus the best other unit's in the same slot, in points.

| | Twin Forks | Long Gallery | Three Gates |
|---|---|---|---|
| Win rate with a Breacher | 82% → 72% | 65% → 35% | 33% → 31% |
| Win rate without | 0% → 40% | 1% → 40% | 1% → 54% |
| What the Breacher contributes | +89 → +21 | +66 → −18 | +35 → −24 |
| Middle win, seconds (10th to 90th percentile) | 143 (112–149) → 88 (53–138) | 170 (126–178) → 102 (80–145) | 139 (104–175) → 82 (61–135) |
| Fastest win found, seconds | 66 → 36 | 94 → 59 | 69 → 40 |
| Raids where a wall held someone | 69% → 97% | 100% → 100% | 79% → 93% |
| What walls cost attackers, points | 3 → 6 | 12 → 13 | 5 → 1 |
| What disabling is worth to armies with Ghosts, points | 5 → 10 | 1 → 7 | 3 → 12 |
| Garrison all out of the Core at | 7 → 22 s | 6 → 21 s | 12 → 53 s |
| Last garrison unit seen at (middle raid) | 89 → 62 s | 100 → 79 s | 80 → 71 s |
| One-type armies that win, of 36 | 0 → 0 | 0 → 0 | 0 → 0 |
| Attack plan breaches at | 92 → 81 s | 108 → 115 s | 103 → 165 s |

Where each unit is the best pick after the change, with its contribution on a second, larger draw that wasn't used for tuning (`--samples 1500 --seed 12`):

| Unit | Best at | Contributes |
|---|---|---|
| Breacher | Twin Forks | +20 |
| Bulwark | Long Gallery, beside a Breacher | +12 |
| Aegis | Long Gallery, with no Breacher | +6 |
| Hornets | Twin Forks, beside a Breacher | +5 |
| Ghost | Three Gates | +1 to +3 |
| Troopers | Three Gates, level with the Ghost | −1 to −3 |

## What it doesn't fix

- **Troopers and Ghosts share a niche.** On the `--seed 1` draw Troopers lead at Three Gates by 4 points beside a Breacher; on the larger draw Ghosts lead by 1. Treat them as level.
- **Some raids are under 60 s.** At Twin Forks 1 win in 10 is over in 53 s, and the fastest found takes 32 s. Losing armies can also last less: 12 Troopers and 3 Hornets rushing Long Gallery die in 18 s, with 6 towers down instead of 2. The 20 Troopers and 3 Hornets seen on screen are no longer allowed.
- **Three Gates favors armies without a Breacher**, 54% to 31%. That's the base where it's the wrong pick. It also makes the shipped plan for it slow, at 165 s; the plan should be redrawn if this is adopted.
- **Walls hardly matter at Three Gates** (1 point), where three lanes have one wall each. Another wall a lane would be the next thing to try.
- The armies are drawn at random and the numbers say nothing about how a raid feels. A practiced player will win more often than these rates.

## The smallest rule change, if playing says the garrison still leaves too early

The proposal doesn't need it. Today the garrison starts coming out on the first tick an attacker is on the field. The rule would be: **the first garrison unit waits until an attacker is within `garrison_alert_mt` of the Core along its lane; after that they come out as now.**

It's one new config number and one test at the top of `send_out_garrison`, in the C++ core and the reference model, plus a `SIM_VERSION` bump and new goldens. The needed distances are already worked out there. In a throwaway build with 12 tiles, on top of the proposal, the last garrison unit was seen at 94 s instead of 79 at Long Gallery, and 2 to 4 s later on the other two. It made attacking easier (Twin Forks 81% and 46%, with and without a Breacher), and the shipped plan for Three Gates ran out of time. So it would need its own tuning.

## The change

Checked in a copy of the repo: the config validates, `tools/raid_sim.py --check` passes (all three plans breach, all 108 one-type armies lose), and so do the raid tests. The client wasn't run with it.

To try it, save the diff, run `git apply` on it, then `python3 tools/gen_battles.py` to refresh the client's bundle. To measure any other `raids.json` without applying it, run `python3 tools/raid_balance.py --raids FILE`.

```diff
--- a/config/balance/raids.json
+++ b/config/balance/raids.json
@@ -7,8 +7,8 @@
       "supply": 2,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 40000, "shield_bp": 10000, "speed_bp": 7000 },
-      "damage_x100": 800,
+      "max_per_army": 12,
+      "pvp": { "hp_bp": 60000, "shield_bp": 10000, "speed_bp": 7000 },
+      "damage_x100": 1400,
       "attacks_per_s_x100": 100,
       "range_mt": 1500,
-      "structure_bp": 10000,
+      "structure_bp": 20000,
       "siege": false,
@@ -21,8 +21,8 @@
       "supply": 4,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 30000, "shield_bp": 10000, "speed_bp": 10000 },
-      "damage_x100": 1500,
+      "max_per_army": 4,
+      "pvp": { "hp_bp": 45000, "shield_bp": 10000, "speed_bp": 10000 },
+      "damage_x100": 2300,
       "attacks_per_s_x100": 100,
       "range_mt": 2000,
-      "structure_bp": 10000,
+      "structure_bp": 20000,
       "siege": false,
@@ -35,4 +35,4 @@
       "supply": 5,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 30000, "shield_bp": 10000, "speed_bp": 8000 },
+      "max_per_army": 4,
+      "pvp": { "hp_bp": 45000, "shield_bp": 10000, "speed_bp": 8000 },
       "damage_x100": 1000,
@@ -40,5 +40,5 @@
       "range_mt": 2000,
-      "structure_bp": 10000,
+      "structure_bp": 20000,
       "siege": false,
-      "abilities": [{"type": "shield_aura", "radius_mt": 2000, "shield_x100": 8000}]
+      "abilities": [{"type": "shield_aura", "radius_mt": 2000, "shield_x100": 20000}]
     },
@@ -49,4 +49,4 @@
       "supply": 5,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 15000, "shield_bp": 10000, "speed_bp": 10000 },
+      "max_per_army": 4,
+      "pvp": { "hp_bp": 33000, "shield_bp": 10000, "speed_bp": 10000 },
       "damage_x100": 1800,
@@ -54,5 +54,5 @@
       "range_mt": 1500,
-      "structure_bp": 10000,
+      "structure_bp": 20000,
       "siege": false,
-      "abilities": [{"type": "disable_tower", "reach_mt": 2000, "duration_ms": 5000}]
+      "abilities": [{"type": "disable_tower", "reach_mt": 2500, "duration_ms": 10000}]
     },
@@ -63,8 +63,8 @@
       "supply": 6,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 17000, "shield_bp": 10000, "speed_bp": 12000 },
-      "damage_x100": 1200,
+      "max_per_army": 5,
+      "pvp": { "hp_bp": 12000, "shield_bp": 10000, "speed_bp": 12000 },
+      "damage_x100": 1800,
       "attacks_per_s_x100": 100,
       "range_mt": 1500,
-      "structure_bp": 10000,
+      "structure_bp": 30000,
       "siege": false,
@@ -82,3 +82,3 @@
       "range_mt": 2500,
-      "structure_bp": 30000,
+      "structure_bp": 10000,
       "siege": true,
@@ -140,3 +140,3 @@
   "time_limit_ms": 180000,
-  "garrison_interval_ms": 1000,
+  "garrison_interval_ms": 4000,
   "towers": {
@@ -152,3 +152,3 @@
   },
-  "walls": { "hp_x100": 40000, "hold_ms": 4000 },
+  "walls": { "hp_x100": 60000, "hold_ms": 6000 },
   "bases": [
@@ -160,3 +160,3 @@
       "core": [4, 14],
-      "core_hp_x100": 200000,
+      "core_hp_x100": 120000,
       "lanes": [
@@ -217,3 +217,3 @@
       "core": [4, 14],
-      "core_hp_x100": 200000,
+      "core_hp_x100": 70000,
       "lanes": [
@@ -306,5 +306,5 @@
       "garrison": [
-        { "unit": "ghost_infiltrator", "count": 2 },
-        { "unit": "trooper_squad", "count": 5 },
-        { "unit": "hornet_gunship", "count": 3 },
+        { "unit": "ghost_infiltrator", "count": 6 },
+        { "unit": "trooper_squad", "count": 4 },
+        { "unit": "hornet_gunship", "count": 2 },
         { "unit": "bulwark_mech", "count": 2 }
```
