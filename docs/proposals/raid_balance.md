# Proposal: raid balance

A proposal for the owner to decide on after playing. Nothing here is applied: `config/balance/raids.json` is unchanged, and no rule was built. **Version B is the recommended one.** It keeps every unit's identity from the build prompt. Version A, at the end, didn't.

## What's wrong now

Measured with `tools/raid_balance.py`, which plays about 7,000 raids in the C++ core in under half a minute:

- **The Breacher is required.** Without one, 0 to 1% of armies win. In the same slot, a Breacher adds 35 to 89 points of win rate over the best other use of its supply.
- **Hornets, Troopers and Ghosts are never the best thing to bring beside it.**
- **Wins are slow**: the middle win takes 139 to 170 s of a 180 s limit.
- **The garrison is all out of the Core** 6 to 12 s after the first landing.

The cause: towers have so much HP that only a siege unit, which stands still and deals triple damage, can bring them down. The rest walk past under fire and reach a Core too tough for whoever is left.

## Version B

| Change | Why |
|---|---|
| Tower HP to about a third: 300 to 105, Plasma Torch 350 to 120, Sensor Beacon 250 to 90 | Any army can break some towers as it passes |
| Breacher damage 50 to 17, still ×3 against towers and walls | With weaker towers it stays the best wrecker without clearing the base alone. Against a unit or the Core it now hits like a Bulwark, half as often |
| Damage: Troopers 8 to 12, Hornets 15 to 30, Bulwarks 12 to 16 | Each is worth its supply |
| HP: Troopers ×1.5, Ghosts ×2 | They live to reach the towers |
| Aegis shield 80 to 200 HP | Its ability is its reason to come |
| Limits per army: 15 Troopers, 4 Hornets, 5 Aegis, 3 Ghosts, 4 Bulwarks | Without any one of these, some army of that one type wins |
| Core HP: Twin Forks 2000 to 1500, Long Gallery 2000 to 750, Three Gates 3000 to 1500 | Shorter raids |
| Garrison: one unit every 3 s, not every 1 s | It comes out over the raid, not in one clump |
| Three Gates' garrison: 6 Ghosts, 4 Troopers, 2 Hornets, 2 Bulwarks (was 2, 5, 3, 2) | Troopers beat Ghosts, so Troopers have a base that suits them |

That's 25 changed numbers, 6 of them tower HP and 5 the limits. Walls, bases' towers and attack plans stay as they are.

### Against the build prompt

Kept as the prompt has them: every supply cost and the supply limit, 180 s, the unit-versus-unit cycle at 1.5 and 0.5, Titans weak against every unit, the Breacher's triple damage, siege targeting and one per raid, and the Ghost's 5 s. Only the Breacher has a bonus against structures. The Breacher is still the slowest unit, the Bulwark still has the most armor of all and the most HP after the Breacher, and Hornets are no tougher than now.

Needs the owner's approval:

- **Limits for units other than the Breacher.** The prompt limits only the Breacher, and says Troopers come in numbers. 15 Trooper Squads use 30 of the 46 to 58 supply.
- **The Breacher's damage.** The prompt fixes the ×3, not the base, so this isn't against it, but a Breacher hit on a tower goes from 150 to 51.

Not from this proposal, but seen while checking: the prompt gives colonies 2 lanes, and 3 from Nexus 10. The sample base Long Gallery (Nexus 6) has 1 and Three Gates (Nexus 9) has 3.

### Before and after

400 armies drawn for each base, each played with every unit in the same slot (`--seed 1`). "Contributes" is a unit's win rate minus the best other unit's in the same slot, in points.

| | Twin Forks | Long Gallery | Three Gates |
|---|---|---|---|
| Win rate with a Breacher | 82% → 48% | 65% → 58% | 33% → 43% |
| Win rate without | 0% → 31% | 1% → 42% | 1% → 37% |
| What the Breacher contributes | +89 → +13 | +66 → +10 | +35 → +11 |
| Middle win, seconds (10th to 90th percentile) | 143 (112–149) → 101 (67–150) | 170 (126–178) → 121 (92–175) | 139 (104–175) → 94 (62–145) |
| Fastest win found, seconds | 66 → 41 | 94 → 71 | 69 → 33 |
| Raids where a wall held someone | 69% → 88% | 100% → 100% | 79% → 91% |
| What walls cost attackers, points | 3 → 8 | 12 → 9 | 5 → 9 |
| What disabling is worth to armies with Ghosts, points | 5 → 4 | 1 → 5 | 3 → 6 |
| Garrison all out of the Core at | 7 → 17 s | 6 → 16 s | 12 → 40 s |
| Last garrison unit seen at (middle raid) | 89 → 83 s | 100 → 97 s | 80 → 77 s |
| One-type armies that win, of 36 | 0 → 0 | 0 → 0 | 0 → 0 |
| Attack plan breaches at | 92 → 91 s | 108 → 99 s | 103 → 121 s |

Where each unit is the best pick, on a larger draw that wasn't used for tuning (`--samples 1500 --seed 20`). Without a Breacher, the other units are compared among themselves:

| Unit | Best at | Contributes |
|---|---|---|
| Breacher | Every base: Twin Forks, Long Gallery, Three Gates | +8, +15, +11 |
| Ghost | Twin Forks, in an army without a Breacher | +8 |
| Bulwark | Twin Forks and Long Gallery, beside a Breacher | +6, +6 |
| Aegis | Long Gallery, in an army without a Breacher | +4 |
| Troopers | Three Gates, in an army without a Breacher | +2 |
| Hornets | Three Gates, beside a Breacher | +1 (+10 on `--seed 1`) |

### Targets it misses

- **Long Gallery's slowest wins.** 1 win in 10 there takes 174 s or more, against a target of 150. Its lane is 33 tiles long. A Core of 1000 HP brought that to 156 s while tuning, but then walls helped attackers by 10 points, so I kept 750.
- **The fastest raids.** The 10th to 90th percentiles start at 62 s or later, but single armies win in 31 to 71 s, often a rush of 8 to 15 Trooper Squads with a few others.
- **Troopers and Hornets lead narrowly.** They compete for Three Gates, and 1 or 2 points is within the noise of a draw.

The armies are drawn at random, so a practiced player will win more often than these rates. The numbers say nothing about how a raid feels.

### The change

Checked in a copy of the repo: the config validates, `tools/raid_sim.py --check` passes (all three plans breach, all 108 one-type armies lose), and so do the raid tests. The client wasn't run with it.

To try it, save the diff, run `git apply` on it, then `python3 tools/gen_battles.py` to refresh the client's bundle. To measure any other `raids.json` without applying it, run `python3 tools/raid_balance.py --raids FILE`.

```diff
--- a/config/balance/raids.json
+++ b/config/balance/raids.json
@@ -7,5 +7,5 @@
       "supply": 2,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 40000, "shield_bp": 10000, "speed_bp": 7000 },
-      "damage_x100": 800,
+      "max_per_army": 15,
+      "pvp": { "hp_bp": 60000, "shield_bp": 10000, "speed_bp": 7000 },
+      "damage_x100": 1200,
       "attacks_per_s_x100": 100,
@@ -21,5 +21,5 @@
       "supply": 4,
-      "max_per_army": 0,
+      "max_per_army": 4,
       "pvp": { "hp_bp": 30000, "shield_bp": 10000, "speed_bp": 10000 },
-      "damage_x100": 1500,
+      "damage_x100": 3000,
       "attacks_per_s_x100": 100,
@@ -35,3 +35,3 @@
       "supply": 5,
-      "max_per_army": 0,
+      "max_per_army": 5,
       "pvp": { "hp_bp": 30000, "shield_bp": 10000, "speed_bp": 8000 },
@@ -42,3 +42,3 @@
       "siege": false,
-      "abilities": [{"type": "shield_aura", "radius_mt": 2000, "shield_x100": 8000}]
+      "abilities": [{"type": "shield_aura", "radius_mt": 2000, "shield_x100": 20000}]
     },
@@ -49,4 +49,4 @@
       "supply": 5,
-      "max_per_army": 0,
-      "pvp": { "hp_bp": 15000, "shield_bp": 10000, "speed_bp": 10000 },
+      "max_per_army": 3,
+      "pvp": { "hp_bp": 30000, "shield_bp": 10000, "speed_bp": 10000 },
       "damage_x100": 1800,
@@ -63,5 +63,5 @@
       "supply": 6,
-      "max_per_army": 0,
+      "max_per_army": 4,
       "pvp": { "hp_bp": 17000, "shield_bp": 10000, "speed_bp": 12000 },
-      "damage_x100": 1200,
+      "damage_x100": 1600,
       "attacks_per_s_x100": 100,
@@ -79,3 +79,3 @@
       "pvp": { "hp_bp": 15000, "shield_bp": 10000, "speed_bp": 14000 },
-      "damage_x100": 5000,
+      "damage_x100": 1700,
       "attacks_per_s_x100": 50,
@@ -140,11 +140,11 @@
   "time_limit_ms": 180000,
-  "garrison_interval_ms": 1000,
+  "garrison_interval_ms": 3000,
   "towers": {
     "hp_x100": {
-      "pulse_turret": 30000,
-      "plasma_torch": 35000,
-      "railgun": 30000,
-      "ion_disruptor": 30000,
-      "flak_battery": 30000,
-      "sensor_beacon": 25000
+      "pulse_turret": 10500,
+      "plasma_torch": 12000,
+      "railgun": 10500,
+      "ion_disruptor": 10500,
+      "flak_battery": 10500,
+      "sensor_beacon": 9000
     },
@@ -160,3 +160,3 @@
       "core": [4, 14],
-      "core_hp_x100": 200000,
+      "core_hp_x100": 150000,
       "lanes": [
@@ -217,3 +217,3 @@
       "core": [4, 14],
-      "core_hp_x100": 200000,
+      "core_hp_x100": 75000,
       "lanes": [
@@ -267,3 +267,3 @@
       "core": [5, 14],
-      "core_hp_x100": 300000,
+      "core_hp_x100": 150000,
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

## The smallest rule change, if playing says the garrison still leaves too early

Version B doesn't need it. Today the garrison starts coming out on the first tick an attacker is on the field. The rule would be: **the first garrison unit waits until an attacker is within `garrison_alert_mt` of the Core along its lane; after that they come out as now.** It's one new config number and one test in `send_out_garrison`, in the C++ core and the reference model, plus a `SIM_VERSION` bump and new goldens. A throwaway build on top of version A, with 12 tiles, kept the garrison 15 s longer at Long Gallery and 2 to 4 s longer elsewhere, and made attacking easier. It would need its own tuning.

## Considered: version A

Version A gave the triple structure damage to the Bulwark, took it from the Breacher and doubled it for the rest, along with 10 s of disabling and stronger walls: 30 numbers. It reached similar win rates without a Breacher (40 to 54%) and shorter raids. It's not recommended: the build prompt makes the Breacher the wrecker and the Bulwark the tank, and this swapped them. The Breacher was also the wrong pick on two of three bases (−18 and −24 points), walls cost attackers only 1 point at Three Gates, and that base's plan took 165 s. Its diff is in this file's history, at commit 52458d5.
