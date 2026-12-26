# Builder handoff

**Read this section first. Saved 2026-12-26.** The parts below it, from 2026-12-22, still hold for M0, M1 and M2.

## To continue

Say: "Continue Alien Empire on branch `ccr-edeea856-qdqkn8`. Read `docs/HANDOFF.md` first."

Then read, in this order: this section, [GAME_DIRECTION.md](GAME_DIRECTION.md) (what the owner wants), [the approved look](art/approved/README.md), [milestones/EMPIRE.md](milestones/EMPIRE.md) (the rules' contract), `docs/BUILDINGS.md` (only on `wt-rules` until it is merged; see "What is not merged yet"), and [DECISIONS.md](DECISIONS.md) from D-060 on.

### Where it stopped (2026-12-26, evening)

**Paused by the owner, who will answer about the stealth troops when they are back.** Ask nothing new before that answer; start with "The next step" below.

**The army:** Aegis Walker, Bulwark, Hornet, Breacher (D-123); the scout is the runner (D-122). All 24 evolution looks are confirmed: [Walker](art/concept/evolutions/walker_v3.jpg), [Bulwark](art/concept/evolutions/bulwark_v3.jpg), [Hornet](art/concept/evolutions/hornet_v3.jpg), [Breacher](art/concept/evolutions/breacher_v2.jpg). All six Walkers and the first Bulwark, Hornet and Breacher are moving models in `tools/art/source/`. **The game still shows the old pictures.**

**Generic troops.** The owner sees a benefit in marches that hide a troop's level, disliked the old generic vehicles, and asked for a better set. Three styles were drawn ([shrouded](art/concept/generics/shrouded.jpg), [stealth](art/concept/generics/stealth.jpg), [shadow](art/concept/generics/shadow.jpg)). The owner then asked to see stealth in motion, and after that for **two stealth sets**:

- **Set 1, cyan, for evolutions 1 to 3:** the stealth shell set. Its four moving models are in `tools/art/source/stealth_*`; the clips are in [handoff/film](handoff/film/README.md).
- **Set 2, purple, for evolutions 4 to 6, "more badass":** mockups only, in three directions: [1 Blade](art/concept/generics/set2_blade.jpg), [2 Cracked](art/concept/generics/set2_cracked.jpg), [3 Crowned](art/concept/generics/set2_crowned.jpg). Suggested to the owner: a mix, Blade's shapes with Cracked's glow.

**Heroes.** All 14 champions are in the game's screens with approved looks (D-124); 11 are locked. Specialties and gear in place of stars are a proposal only: [HERO_ENHANCEMENT.md](HERO_ENHANCEMENT.md).

**The next step: the owner's answer on set 2**

1. If it is the mix, draw it for all four troops first and get a yes; there is no picture of it yet. If it is 1, 2 or 3, use the mockups in `tools/art/source/generics/set2_*`.
2. Draw the two other views of each troop, make the models and skeletons by [tools/art/hyper3d](../tools/art/hyper3d/README.md), and film set 2 beside set 1, close up and on the map, with the kit in [handoff/film](handoff/film/README.md).
3. After a yes to both sets, and to the second question below: render every direction and put the troops in the game. Set 1 has only directions 8 to 11 so far. A sheet may not pass 4096 pixels a side on phones, so this needs a second texture, or loading by evolution.
4. Send a new phone build, then make the 15 evolution models still missing: K2 to K6, H2 to H6, B2 to B6, each shown first.

**What the owner has to answer**

1. Set 2: the mix, or 1, 2 or 3 as shown.
2. May the new moving troops go into the game? Suggested: real looks for your own, your guild's and scouted armies; stealth for enemies the Watchtower spots; plain carriers for unknown ones. The carrier, turret and hauler still need new looks.
3. Heroes: should Bastion be drawn with all four pieces of gear at each of four stages, before any of it is built?
4. Heroes: calling champions. Suggested: the player picks whom to call, the first in week one, all 14 in about three months, and one of Keystone and Loom stays at home.
5. What brings an evolution? Suggested: the level of the building that trains the troop, purple as the sign of the late game.
6. Purple is also the Chorus's color. On the map the lamps show whose an army is. The purple set makes this more pressing: suggested is purple plates and cracks, with the ring on top in the owner's color.

**Also open:** hero bonuses keep 16% for speed, gathering and loot, while attack and defense stop at 14%; and fewer fights were lost with the new lineup (22 against 49), which needs a look when the balance is measured.

**After that:** write the evolutions' rules (what each costs and adds, next to weapons research and veteran ranks), and merge the branches below with the balance work, so it is measured once.

### What the owner has settled

- A tense, competitive 4X war game, played 3 to 5 hours a day on average. The lane battles are a side mode inside the base (the Rift).
- **The look is approved** (D-110) and **the base layout is final** (D-111). Nothing is repainted, replaced or moved without the owner's yes. New versions are shown beside the old ones.
- **Nothing is deleted**: files, pictures or branches.
- **All graphics go through Higgsfield, and Hyper3D** for models, skeletons and animation (D-120).
- Nothing merges into `main` before M0 passes on the owner's phone. Work is pushed only to the session branch. No pull requests unless asked.
- Pictures of other projects stay out: the digging game ("Dig" in Higgsfield), the December 19 groups and the eight alien maps.

### What is on this branch and ready to play

- The base twice as wide, with all 29 kinds of building in their final places. The sixteen new ones are drawn but hidden until the rules offer them.
- Panels for the Deep Shelter, the Salvage Yard and the Veil Spire, which can't open before the rules below are merged.
- The heavier Fallen Ship and the walking Aegis Walker on the map (D-121). The owner saw the walk and likes it.
- Three touch checks that failed now and then are fixed; the faults were in the checks. "12 hours catch up quickly" fails only on an overloaded machine: 365 ms on a calm one, limit 3,000.
- The hero screens with 14 champions, and the hero skills in the Rift.
- The phone file is `aetd-m0-debug.apk`, from the newest green CI run of this branch. The last one sent to the owner is from commit 2fc0ddb; only pictures and notes have changed since.

### What is not merged yet

The work of the other branches is in [`handoff/branches.bundle`](handoff/branches.bundle), because only this branch may be pushed. To get them all back, with their history:

```
git fetch --unshallow   # only if the clone is shallow
git fetch docs/handoff/branches.bundle 'refs/heads/*:refs/heads/*'
```

| Branch | What it holds | State |
| --- | --- | --- |
| `wt-rules` | The later buildings' rules (all closed), the panels for the Foundry, March Command and the Command Academy, and the critic's fixes D-100 to D-106 | 1,935 rule checks pass. The client and touch tests haven't run on it. |
| `wt-sim` | Faster first research, troops lost for good, earning the Fallen Ship (D-066, D-067) | Rule checks pass. The last numbers for losses and the ship are not measured. |
| `wt-art` | Nothing more: all of it is on this branch, so it isn't in the bundle. `tools/art/region/debris_wip/debris.patch` is a draft of debris fields | The patch has never been run. |
| `wt-play` | The critic's fixes alone; all of it is in `wt-rules` | Kept for its history |

**D-106 is not settled.** It makes marches shorter, the way home twice as fast, and gives the third march slot at Nexus 6. It works in the live game without a switch. Orders per 10 minutes went from 1.2 to 2.6 on day 7, but speed-ups won by day 14 rose from 52 to 88 hours, which was not wanted. It also clashes with March Command, which gives its third slot at level 8. Tune it, or revert its commit (dcdbb7e), before a merge.

### Next steps, in order

1. **Merge the rules.** Settle D-106, then merge `wt-rules`, then `wt-sim`. `building_panel.gd` needs one `WINGS` list of all six panels. Keep both sides in `DECISIONS.md`. Never merge the config bundle by hand: run `python3 tools/gen_battles.py`. Then the full checks. `handoff/empire_only.gd` runs only the rule checks: `godot --headless --path client --script <its full path>`.
2. **Measure.** Losses for good and the ship: 4 worlds each at 1, 4 and 12 hours a day; the commands are at the end of EMPIRE.md on `wt-sim`. The first try let slightly too many raids break in (27% against a limit of 26%, and 30% against 25%). If they still miss, lower `graves.per_level_bp` first. Then 60 days with all buildings open.
3. **The troops.** The plan is under "Where it stopped", and comes first. The Walker's own rows take 1536x3072 of the map's sheet, and phones are safe only up to 4096 a side, so the next unit needs its own sheet or smaller cells.
4. **Screens still missing:** panels for the Listening Post, Defense Grid, Glassworks and the last seven; earning the Fallen Ship; the warning before troops are lost for good; the research times; sending a march for debris.
5. **Open the buildings**, one or two at a time, each only with its rules, panel, picture and texts.
6. **Going online:** [milestones/ONLINE.md](milestones/ONLINE.md).

### Waiting on the owner

- The questions under "Where it stopped", above.
- Which phone they use, and whether the base and the map feel smooth on it.
- The M0 phone check ("Owner actions outstanding", below).
- Before release: Higgsfield's and Hyper3D's commercial-use terms.

### Setting up a new machine

- Godot 4.7.2 (`docs/ENGINEERING.md`). Never build the sim library locally; CI does.
- Hyper3D: `npm install --global @hyper3d/cli`, then its sign-in, which the owner approves by link. Higgsfield is a connector on the owner's account.
- The source paintings are in [tools/art/source](../tools/art/source/README.md).
- The work was split among agents, each in its own git worktree: rules, base, map, balance, later buildings, critic. A few heavy runs at once make the timing checks fail.
- `handoff/critic_trials.tar.gz` has the critic's play trials (`sum.sh` in it sums one up), and `handoff/rules_trials.tar.gz` the logs of the 60-day trials.

---

# The handoff of 2026-12-22

Updated 2026-12-22. Read this first, then `docs/ENGINEERING.md` (the standing rules and quality bar), `docs/milestones/M0.md` and `M2.md`, `docs/DECISIONS.md` and the "Working rules for the AI builder" in `docs/BUILD_PROMPT.md`. This file is the current plan only: replace each step as it lands. Commits are named by subject, because cherry-picks give them new IDs on the milestone branch.

## Where things stand

- **Resumed, 2026-12-22, and M2 is under way** on the session branch (D-040). `docs/milestones/M2.md` says what's built, what isn't, and the known problems. The game now has four stages and an offline raid against three bases, on sim version 5.
- **M0 is built and green in CI** on `m0-foundations`. `docs/milestones/M0.md` names the green `m0-foundations` run for this code.
- **M0 is not done.** It's done when the owner's phone shows **Sim tests: ALL CHECKS PASS** and every Plugin Lab check passes (`docs/PLUGINS.md`). Nothing merges into `main` before that. Don't put M1 code on `m0-foundations`.
- **M1 has started, on the builder's session branch** (D-033). The owner asked to be told when the game is ready to test, so M1 uses the recommended answers in `docs/milestones/M1.md`. The session branch no longer matches `m0-foundations`. A fix for M0 goes on the session branch as its own commit and is cherry-picked onto `m0-foundations`; M1 commits are never cherry-picked there.
- **M1's battle was built on sim version 3** (D-036). The owner approved every design-review recommendation (D-038):
  - the Railgun targets the toughest alien;
  - the next wave can be called early for a bonus;
  - a wave with no leak pays a bonus;
  - Landfall 01 is rebuilt with 13 pads and hairpins, and tuned so the reference builder clears with 14 of 20 lives (D-037).

  The battle screen has the matching buttons. Every result is checked three ways: the core, the Python model, and the GDScript loaders with the library. The next step is the owner's playtest.
- **Placeholder art is in** (D-031, D-032). Sprites drawn in code by `tools/art/sprites.py` are written to `client/art/`, with class colors checked for color-blind players. Final art comes later, when the owner says. The rules are in `docs/ART.md`.
- **The sim is C++ in a GDExtension** (D-026). GDScript parses and checks inputs and wraps the core. The build prompt's "pure GDScript" line waits on the owner's doc (see Owner actions).
- **What the phone checks on `m0-foundations`:**
  - 35 unit tests;
  - 4 hand-written goldens;
  - 40 generated battles whose results come from an independent reference model (D-028), with 912 checkpoints.

  The screen names its build ("build 2601 · abc1234"), so a screenshot ties to a commit. It also shows the sim's speed in ns per alien-tick, which fills M0's last empty speed row.
- **Reviews done.** Two rounds this session, each with one reviewer for the code and one for the docs. Every finding was checked by reproducing it before it was fixed.
  - The first round reviewed the previous session's fixes and its plan. The second reviewed this session's own work.
  - Every confirmed problem is fixed. See the commits from "Sim tests: fail a test file that doesn't compile" through "Sim tests: every checkpoint must match; record and JSON gaps closed", "Core check: blame crashes on their battle; shrink with the failing build" and the docs corrections.
  - The fixes were checked against Godot 4.7.2 itself, using CI's built library locally. One suggested fix wouldn't have worked: Godot reports a failed compile only on the script with the error, not on scripts that depend on it.
  - The hardening the previous handoff planned is done: D-028's model and fuzz, the `core-agree` job, the version-skew guard, the missing-library note, the phone speed line and `docs/LICENSES.md`.
  - The second review also found the sim library was built with an older NDK than the C++ runtime Godot ships in the APK. It's now built with Godot's NDK, and CI checks it will load on Android (D-030).

## Plan

### Step 1. The owner's phone check (now)

Tell the owner the APK to install is the newest green CI run on `m0-foundations`. Steps 1 to 8 of the walkthrough in `docs/PLUGINS.md`; screenshots come back.

When they arrive:
1. Check the build line on the Sim tests screenshot matches the newest commit on `m0-foundations`. If it's older, ask for Sim tests again on the newest build. Only the build that merges counts (rule 9 in `docs/ENGINEERING.md`).
2. If a check fails, fix it on the session branch, with a test that would have caught it where one can exist. Review the fix, cherry-pick it onto `m0-foundations`, and send that run's APK. Don't work around a failing check.

### Step 2. Finish M0 when the phone passes

After the phone passes, only docs may change before the merge. Anything else means a new APK and a new phone run (rule 9).

1. In `docs/milestones/M0.md`, record:
   - the build line from the screenshot, and the merge commit's CI run;
   - the Sim tests result: unit tests, the 4 goldens and the 40 generated battles;
   - the phone's ns per alien-tick, in the speed table;
   - each Plugin Lab check.
2. Tick the last boxes. Write the close-out the working rules ask for: what changed, how to try it, open issues.
3. Run the review protocol over everything since the last review (`docs/ENGINEERING.md`). If a fix touches anything but docs, it needs a new APK and phone run first.
4. Ask the owner to confirm. Then merge `m0-foundations` into `main` with a merge commit, and branch `m1-pve-slice` from `main`.

### Step 3. M1 PvE slice (built, waiting on the owner's playtest)

The plan is `docs/milestones/M1.md`: scope, the questions with the recommendations M1 uses for now (D-033), defaults, systems with their files and tests, order of work and risks.

1. Build on the session branch in M1.md's order, with the full quality bar on every system. Each rule change raises `SIM_VERSION` and follows "Changing a sim rule" in `docs/ENGINEERING.md`.
2. The reference model changes character in M1. Combat decides who lives, so it steps tick by tick, but it keeps its own structures, such as brute-force targeting. Keep generated battles small enough for CI.
3. CI builds an APK for every push, the session branch included. When the battle is playable, tell the owner it's ready to test and which run's APK to install.
4. If the owner changes an answer, record it in `docs/DECISIONS.md` and update M1.md and the config.
5. Once M0 has merged into `main`, branch `m1-pve-slice` from `main` (with the owner's go-ahead to push it) and bring the M1 commits across.

### Now: the empire game on the phone (D-048)

The owner put the map and the base ahead of more lane battles. Follow `docs/milestones/EMPIRE.md`. Step 4's open items wait.

### Step 4. M2 full combat (in progress)

Follow `docs/milestones/M2.md`. Next:
1. The owner's answer on raid balance: version B in `docs/proposals/raid_balance.md`.
2. The owner's playtest of defending and raiding, and the phone's 60 fps check.

### Later milestones

Follow the build prompt's order. Standing concerns to carry forward:

- **M2:** measure the raid replay budget on the real sim as soon as raid units exist; don't wait for M4's formal check.
- **M4:**
  - The worker loads a build of the same sim source and `SIM_VERSION` as the phone. The server keeps every `SIM_VERSION` still in use, so plan before the first live battle record how old libraries are stored and chosen.
  - Security: the worker parses specs and command logs that come from clients. The generator already builds out-of-range battles for the C++ setup. Before exposing anything, add malformed JSON and malformed fields for the GDScript loaders.
- **M9:**
  - Real AdMob IDs, the EU consent flow and a notification icon.
  - A credits screen from `docs/LICENSES.md`, with the exact dependency list generated from the release build.
  - Exclude the AdMob addon's editor and sample assets from release exports: 2.4 MB of logos, a font and music that the game doesn't use (`docs/LICENSES.md`).
- **Windows and macOS editors** need `tools/build_sim_native.sh` and `sim/aetd_sim.gdextension` extended. Do it only when someone needs it.

## Owner actions outstanding

| What | Why | Where |
| --- | --- | --- |
| Install the newest APK from `m0-foundations`. Run Sim tests and AdMob (step 1), do the one-time console setup and the other four checks (steps 2 to 7), and send screenshots (step 8). | Finishes M0 | `docs/PLUGINS.md` |
| Until your upload key exists (step 2), uninstall the old app before installing a newer build: each build has a new throwaway key. | Android refuses to update an app signed with a different key | `docs/PLUGINS.md` step 1 |
| Update your build prompt's Sim core line | D-026 changed it; the proposed wording is in D-026 | Your build prompt doc |
| Change any of M1's answers if you want: M1 uses the recommendations for now (D-033) | Optional, any time before the M1 playtest ends | `docs/milestones/M1.md` |
| Share the concept boards, if you'd like the placeholders to follow them more closely | Optional; final art later (D-031) | `docs/ART.md` |
| Play the four stages and the raids from the newest green CI run on the session branch, and run Performance test on your low-end phone (gear button > Developer menu) | M1's and M2's playtest and the 60 fps check | `docs/milestones/M2.md` |
| Fold your design-review approvals into your build prompt: tower targeting defaults, calling a wave early, the clean-wave bonus, the Plasma Torch's 2.2 tiles and the mini-game rules | They change the build prompt (working rule 4); the proposed wording is in D-038 | Your build prompt doc |
| Say which phone is your low-end test phone (M1-D) | M1 must hold 60 fps on a low-end phone | `docs/milestones/M1.md` |
| Q8, Gradle cache terms | Optional | `docs/DECISIONS.md` |
