# From one phone to thousands of players: plan

A proposal for M4, M5 and M7 of the build prompt. Nothing is built, and the owner decides. Prices were read on the linked pages on 2026-12-23. What we have not measured is marked **not measured**.

## What there is, and what is missing

The whole empire runs on one phone: one player and about 40 computer colonies in one save. `client/empire/` already runs without a screen: whole numbers only, seeded chance, orders that give a reason when refused, and time as a number the caller gives.

What is missing is a second player: the rules name the one player in about 180 places.

| Files in `client/empire/` | On a server |
| --- | --- |
| `fight.gd`, `roads.gd`, `index.gd` | As they are |
| `lab.gd`, `veterans.gd`, `rift.gd`, `goals.gd`, `guilds.gd`, `wrecks.gd`, `world_map.gd` | Small change: ask for a colony by id instead of `home` |
| `rivals.gd`, `field.gd`, `invasion.gd`, `wars.gd` | Medium: "the player" becomes any colony; guilds hold real people |
| `empire.gd` | Large: its state splits into one world and many colonies |

The phone version stays, as a world with one real colony, so the existing tests keep guarding the rules.

## What the server must own

- **The clock, chance, stores, troops, marches, fights, honors and purchases.** The phone only sends orders ("attack this, with these troops") and shows answers.
- **What a player may see.** Today the phone holds every rival's true army. Online it gets only what its scouts and Watchtower know.
- **Rift battles.** The phone plays them and sends its list of moves; the sim worker in `worker/` replays them before paying.
- **Numbers.** The config bundle comes from the server, with its version stored with each fight.

**Shape.** Nakama (the build prompt's choice, free under [Apache 2.0](https://github.com/heroiclabs/nakama)) does accounts, chat, groups, notifications and purchases. Beside it, one "world" process per map runs our rules in headless Godot, keeps its world in memory, and writes every accepted order to PostgreSQL before answering. So the rules aren't written twice.

## Real attacks, guilds and chat

- **Attacks (M5).** Defenders are mostly offline, as now: the fight uses who is home when the march lands. The limits that protect a player from computer rivals must hold for people too: 8 hours of production at most lost in one absence, then a shield until they return. **Owner's choice:** may the base fall more than once in an absence when people attack? Computer rivals now stop after one.
- **Guilds (M7).** Up to 30 people, as Nakama groups. Help, reinforcing, war lines and garrisons exist in the rules. New: joining, ranks, and a leader's order in place of "pick a war". Computer members, marked as such, fill small guilds and leave as people join.
- **Chat.** Guild chat first, world chat later. Google requires accepted terms, reporting, blocking and steady moderation ([policy](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en)), so these ship with the first message, not after.
- **Several accounts for one person** is the main cheat left: no gifts between players at first.

## Steps

1. **Many colonies, still offline.** Split the state, and run a world with 50, 300 and 3,000 colonies in a test. Done when two colonies attack each other in a test and the phone game is unchanged. *This settles the largest unknown before any server is rented:* today 12 hours of a 40-colony world take about 0.4 seconds to work out; 3,000 colonies are **not measured**.
2. **A server for one person (M4).** Accounts, orders and answers over the network, daily backup, a restore that has been tried.
3. **The first test, 10 to 50 people.** One world, two weeks, guild chat, no purchases. People start in two or three guilds next to each other, and computer colonies fill the rest. Wars open on day 3 instead of 21.
   - It answers: do people come back on day 7, does a war bring them online together, and does anyone quit after a night raid?
   - A Google internal test allows 100 people ([limits](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en)). If the owner's account is personal and made after 13 November 2023, a closed test with 12 people for 14 days is required before release anyway ([rule](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)), so make it that one.
4. **300, then 1,000 on one world**, with world chat, moderators and a second world that opens by itself (M7). 3,000 on one map (D-052) only if step 1's numbers and this step allow it. The build prompt says 1,000: **owner's choice.**

## Running cost a month

Server prices without tax, from [Hetzner](https://www.hetzner.com/cloud/regular-performance) (Germany and Finland) and [DigitalOcean](https://www.digitalocean.com/pricing/droplets). The machine sizes are our estimate until step 1 is measured.

| Stage | Machines | Hetzner | DigitalOcean |
| --- | --- | --- | --- |
| 10 to 50 people | One: 2 cores, 4 GB, for everything | €17 to €20 | $24 |
| 1,000 active | Two: 8 cores, 16 GB for worlds; 4 cores, 8 GB for Nakama and data | €90 to €106 | $144 |
| 10,000 active, several worlds | About five of the larger, one spare | €357 to €420 | $576 |

- **Backups:** Hetzner's start at €1.10 a server; DigitalOcean's daily ones add 30%. A copy elsewhere, in [Hetzner's storage](https://www.hetzner.com/storage/object-storage/), is €6.49 with 1 TB.
- **Nakama is unlikely to be the limit:** its makers measured about 700 custom requests a second on 1 core, with the database apart ([benchmark](https://heroiclabs.com/docs/nakama/getting-started/benchmarks/)). At 100 choices a day each, as in our 4-hour runs, 10,000 players make about 12 a second on average.
- **Google Play:** $25 once ([fee](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en)).
- **Not in the table:** moderators, finding players (about $4 an install, build prompt), and someone to answer when it breaks at night.

## Decisions for the owner

1. The rules in headless Godot beside Nakama, as above, or written again in Nakama's own language?
2. 1,000 or 3,000 people on one map?
3. When people attack, how often may a base fall while its owner is away?
4. Where the first players live: it decides where the machine stands. Hetzner's US machines cost 1.7 to 2 times as much.
