"""Reference model of a raid, for checking the C++ sim core (D-028, D-045).

Written from the rules, not from the C++: every search looks at every unit, and
what the core keeps as counters is worked out here from when things happened.
sim_model.run plays a case with a raid through this module.

A raid is an attacker's army against a defender's saved base: a Core, towers
with levels, walls and a garrison. Both sides' units are made from an alien's
stats and the unit's own PvP multipliers (each product truncated, HP and speed
at least 1). The tick counter c starts at 0; a tick does, in order:

1. Deploys. Each deploy command for tick c, in log order, puts one unit of the
   type at the entrance of the lane (its air route for an air unit). If the
   army has none of that type left, it's refused and counted. Units of both
   sides share one id sequence, 1, 2, 3, ...
2. The garrison. While any attacker is alive, one garrison unit leaves the Core
   every garrison_interval_ticks, in the base's order, the first on the first
   tick an attacker stands on the field. It takes the lane whose closest
   attacker has the least distance left to the Core (the lower lane on a tie)
   and starts at the end of its own route there.
3. Attackers move, in id order, at their speed under slows as in sim_model.
   - One that stands doesn't move: a unit whose target (chosen last tick) is a
     unit or the Core, and for a siege unit a tower, a wall or the Core. Others
     shoot as they walk.
   - A wall holds a ground unit that reaches it: the unit stops at the wall and
     stays for the next wall_hold_ticks moves, or until the wall falls. Each
     wall holds each unit once, so no lane is ever sealed. A fallen wall holds
     nobody.
   - At the end of its route it stops. Stopping at a wall or at the end drops
     the movement remainder.
   Then the garrison moves, in id order. A unit with a target stands. Any other
   walks toward the attacker on its lane with the least distance left, along its
   own route, out or back, until its own distance left is the same. With no
   attacker on its lane it stays.
4. Auras. A unit within aura_radius of another unit of its side with an aura
   has aura_shield more full shield (the largest, if several reach it). The
   first time ever, it also gets that much shield. Then what's over its full
   shield is lost.
5. Shields regenerate, both sides, as in sim_model.
6. Beacons, then towers in id order, as in sim_model, against the attackers.
   A tower that fell or is disabled does neither and doesn't charge. Attackers'
   classes, cloaks included, count as the aliens' do. The garrison is safe from
   its own towers.
7. Units of both sides act, in id order; one that died this tick doesn't.
   - Disable: an attacker with it that hasn't used it turns off the nearest
     standing tower that isn't off already, within disable_reach (lower id on a
     tie), for the next disable_ticks ticks.
   - Target: it keeps its target while that stands and is in range and c is
     before its re-pick time. A unit without a target waits for that time too.
     Otherwise it picks, and the re-pick time becomes c + retarget_ticks. The
     order: the nearest enemy unit, the nearest tower, the nearest wall, the
     Core; for a siege unit the nearest enemy unit comes last. The garrison has
     only units to shoot. Nearest is by exact distance to a tower's tile center
     or a wall's spot, lower id (or index) on a tie. The Core is in range from
     within range of its tile's center, and always from the end of the route.
     Units see cloaked units.
   - Fire: with a charge of 2000 and a target it fires, as towers do. A unit
     takes damage x versus[shooter's class][its class] // 10000, then the mark,
     its shield (x1) and its armor as in sim_model. A tower or wall loses
     max(damage x structure_bp // 10000, the 1-point floor), the Core
     max(damage, the floor). At 0 they fall.
   - It gains attacks_per_s_x100 charge, up to 2000. It joins fully charged.
8. The dead leave. The counter rises by one; every 100 ticks comes a checkpoint.
   The raid is breached when the Core is at 0, repelled when no attacker is
   alive or undeployed, and otherwise times out at max_ticks. Only a breach is
   the attacker's win.
"""
from __future__ import annotations

import hashlib
import struct
from dataclasses import dataclass, field

from gen_vectors import Rng
from reference import sim_model as pve

NOTHING, UNIT, TOWER, WALL, CORE = 0, 1, 2, 3, 4


@dataclass
class Unit:
    id: int
    kind: object  # the sim_cases.Unit it is
    type_index: int
    lane: int
    ours: bool  # an attacker
    path: pve.LanePath
    hp: int
    shield: int
    born: int
    distance: int = 0
    carry: int = 0
    x: int = 0
    y: int = 0
    charge: int = pve.SHOT_CHARGE
    aim: tuple[int, int] = (NOTHING, 0)
    next_pick: int = 0
    walls_met: int = 0
    wall_until: int = -1  # the last tick whose move it misses
    lent: int = 0
    lent_ever: bool = False
    disabled_one: bool = False
    dead: bool = False
    # what towers do to it, as sim_model.Alien keeps it
    last_hit: int = 0
    regen: int = 0
    slows: dict = field(default_factory=dict)
    seen: int | None = None
    marked: bool = False
    held_until: int = 0  # an EMP Pulse's, which no raid has

    # The names sim_model.Alien uses, so its slow arithmetic serves here too.
    @property
    def speed(self) -> int:
        return self.kind.speed_mtps

    live_slows = pve.Alien.live_slows
    pace = pve.Alien.pace

    @property
    def left(self) -> int:
        return self.path.length - self.distance

    @property
    def full_shield(self) -> int:
        return self.kind.shield_x100 + self.lent

    def put(self) -> None:
        self.x, self.y = self.path.position(self.distance)


@dataclass
class Post:
    """A base tower."""
    id: int
    type_index: int
    level: int
    col: int
    row: int
    rule: int
    hp: int
    charge: int = pve.SHOT_CHARGE
    target: int = 0
    next_pick: int = 0
    off_until: int = -1

    @property
    def x(self) -> int:
        return self.col * 1000 + 500

    @property
    def y(self) -> int:
        return self.row * 1000 + 500


@dataclass
class Barrier:
    lane: int
    at: int
    x: int
    y: int
    hp: int


def tower_hp(rules, type_index: int, level: int) -> int:
    hp = rules.tower_hp_x100[type_index]
    for _ in range(level - 1):
        hp = max(1, min(hp * rules.tower_hp_growth_bp // 10000, pve.MAX_STAT))
    return hp


def apart(a, b) -> int:
    return (a.x - b.x) ** 2 + (a.y - b.y) ** 2


def run(case, trace=None) -> pve.Result:
    """Plays a raid (a sim_cases.Case with a raid that the core accepts). With
    trace, calls trace(tick, state) after every tick, for tools and tests."""
    raid, rules, up = case.raid, case.rules, case.upgrades
    kinds, rr = raid.units, raid.rules
    routes = [(pve.build_path(lane.ground), pve.build_path(lane.air)) for lane in case.lanes]
    if any(p is None for pair in routes for p in pair):
        raise ValueError("the model only plays battles the core accepts")
    rng_words = list(Rng(case.seed).s)  # a raid draws nothing
    c = 0
    ids = iter(range(1, 10**9))
    issued = 0
    army = list(raid.army)
    waiting = list(raid.garrison)
    next_out = 0
    attackers: list[Unit] = []
    guards: list[Unit] = []
    posts = [Post(i + 1, t.tower_index, t.level, t.col, t.row, t.targeting, tower_hp(rr, t.tower_index, t.level))
             for i, t in enumerate(raid.towers)]
    barriers = [Barrier(lane, at, *routes[lane][0].position(at), rr.wall_hp_x100) for lane, at in raid.walls]
    on_lane = [sorted((b for b in barriers if b.lane == i), key=lambda b: b.at) for i in range(len(case.lanes))]
    core = raid.core_hp_x100
    core_x, core_y = raid.core_col * 1000 + 500, raid.core_row * 1000 + 500
    kills = guards_lost = refused = spawned = updates = done_commands = 0
    outcome, checkpoints = "running", []
    reuse_had_aliens = None

    def join(type_index: int, lane: int, ours: bool) -> None:
        nonlocal issued
        issued = next(ids)
        kind = kinds[type_index]
        unit = Unit(issued, kind, type_index, lane, ours, routes[lane][1 if kind.air else 0], kind.hp_x100, kind.shield_x100, c)
        unit.last_hit = c
        unit.distance = 0 if ours else unit.path.length
        unit.put()
        (attackers if ours else guards).append(unit)

    def standing(u: Unit) -> bool:
        on = u.aim[0]
        return on == CORE or (on in (TOWER, WALL) if u.kind.siege else on == UNIT)

    def fronts() -> dict[int, int]:
        out: dict[int, int] = {}
        for a in attackers:
            out[a.lane] = min(a.left, out.get(a.lane, a.left))
        return out

    def works(p: Post) -> bool:
        return p.hp > 0 and c > p.off_until

    def struck(target: Unit, damage: int, shield_mult: int, pierce: int) -> bool:
        """The damage after any counter and cloak share: mark, shield, armor, floor."""
        target.last_hit, target.regen = c, 0
        target.shield, hull = pve.hit_result(damage, 10000, False, 0, target.shield, shield_mult, target.kind.armor, pierce,
                                             rules, rules.mark_bp if target.marked else 0)
        target.hp -= hull
        target.dead = bool(hull) and target.hp <= 0
        return target.dead

    def hidden(a: Unit) -> bool:
        return a.kind.class_index == pve.CLOAKED and (a.seen is None or c - a.seen > rules.reveal_ticks)

    def tower_can_hit(t, a: Unit) -> bool:
        return not a.dead and t.rating_bp[a.kind.class_index] > 0 and (t.unrevealed_bp > 0 or not hidden(a))

    def tower_acts(p: Post) -> None:
        nonlocal kills
        t = case.towers[p.type_index]
        reach = pve.level_range(t, up, p.level)
        if p.charge >= pve.SHOT_CHARGE:
            choices = [a for a in attackers if tower_can_hit(t, a) and apart(p, a) <= reach * reach]
            target = next((a for a in choices if a.id == p.target and c < p.next_pick), None)
            if target is None:
                def key(a: Unit) -> tuple[int, int, int]:
                    toughness = a.kind.hp_x100 + a.full_shield
                    first = (0, -toughness, toughness, -a.pace(c + 1, rules.slow_max_bp))[p.rule]
                    return first, a.left, a.id
                target = min(choices, key=key, default=None)
                p.target, p.next_pick = target.id if target else 0, c + rules.retarget_ticks
            if target is not None:
                p.charge -= pve.SHOT_CHARGE
                hits = [target]
                if t.splash_mt:
                    hits = [a for a in attackers if tower_can_hit(t, a) and apart(target, a) <= t.splash_mt**2]
                for a in hits:
                    damage = pve.level_damage(t, up, p.level) * t.rating_bp[a.kind.class_index] // 10000
                    if hidden(a):
                        damage = damage * t.unrevealed_bp // 10000
                    if t.slow_bp:
                        a.slows[p.id] = (t.slow_bp, c, t.slow_ticks)
                    kills += struck(a, damage, t.shield_mult_bp, t.pierce_bp)
        p.charge = min(p.charge + t.shots_per_s_x100, pve.SHOT_CHARGE)

    def in_sight(u: Unit) -> list[list[tuple[int, int]]]:
        """What the unit could shoot, best first, in groups: units, towers, walls, the Core."""
        r2 = u.kind.range_mt**2
        foes = sorted((apart(u, e), e.id) for e in (guards if u.ours else attackers) if not e.dead and apart(u, e) <= r2)
        out = [[(UNIT, i) for _, i in foes]]
        if u.ours:
            out.append([(TOWER, i) for _, i in sorted((apart(u, p), p.id) for p in posts if p.hp > 0 and apart(u, p) <= r2)])
            out.append([(WALL, i) for _, i in sorted((apart(u, b), i) for i, b in enumerate(barriers) if b.hp > 0 and apart(u, b) <= r2)])
            out.append([(CORE, 0)] if u.left == 0 or (u.x - core_x) ** 2 + (u.y - core_y) ** 2 <= r2 else [])
        return out[1:] + out[:1] if u.kind.siege else out

    def unit_acts(u: Unit) -> None:
        nonlocal core, kills, guards_lost
        kind = u.kind
        if u.ours and kind.disable_ticks and not u.disabled_one:
            near = min((p for p in posts if works(p) and apart(u, p) <= kind.disable_reach_mt**2),
                       key=lambda p: (apart(u, p), p.id), default=None)
            if near:
                near.off_until, u.disabled_one = c + kind.disable_ticks, True
        if u.aim[0] == CORE and c < u.next_pick:
            pass  # it stood still since it chose the Core
        elif c >= u.next_pick or u.aim[0] != NOTHING:
            choices = [aim for group in in_sight(u) for aim in group]
            if c >= u.next_pick or u.aim not in choices:
                u.aim, u.next_pick = choices[0] if choices else (NOTHING, 0), c + rules.retarget_ticks
        if u.aim[0] != NOTHING and u.charge >= pve.SHOT_CHARGE:
            u.charge -= pve.SHOT_CHARGE
            on, which = u.aim
            if on == UNIT:
                foe = next(e for e in (guards if u.ours else attackers) if e.id == which)
                if struck(foe, kind.damage_x100 * rr.versus_bp[kind.class_index][foe.kind.class_index] // 10000, 10000, 0):
                    if u.ours:
                        guards_lost += 1
                    else:
                        kills += 1
            elif on == CORE:
                core = max(0, core - max(kind.damage_x100, rules.min_damage_x100))
            else:
                thing = posts[which - 1] if on == TOWER else barriers[which]
                thing.hp = max(0, thing.hp - max(kind.damage_x100 * kind.structure_bp // 10000, rules.min_damage_x100))
        u.charge = min(u.charge + kind.attacks_per_s_x100, pve.SHOT_CHARGE)

    def state_hash() -> str:
        out = bytearray()

        def add(*values) -> None:
            for v in values:
                out.extend(struct.pack("<q", int(v)))

        def body(u: Unit) -> None:
            add(u.id, u.type_index, u.lane, u.kind.air, u.distance, u.carry, u.hp, u.shield, u.x, u.y, u.regen, u.last_hit,
                0, 10000, 10000, 0, u.marked, -1 if u.seen is None else u.seen + rules.reveal_ticks)
            slows = u.live_slows(c)
            add(len(slows))
            for s in slows:
                add(*s)

        def extras(units: list[Unit]) -> None:
            for u in units:
                add(u.charge, *u.aim, u.next_pick, u.walls_met, max(0, u.wall_until - c + 1), u.lent, u.lent_ever, u.disabled_one)

        add(pve.MODEL_SIM_VERSION)
        text = case.config_hash.encode()
        add(len(text))
        out.extend(text)
        code = {"running": 0, "timed_out": 2, "breached": 4, "repelled": 5}[outcome]
        add(case.seed, c, code, *rng_words, issued + 1, 0, spawned, 0, 0, case.lives, case.credits * 100, kills, refused,
            done_commands, len(posts) + 1, len(posts))
        for p in posts:
            add(p.id, p.type_index, p.level, p.col, p.row, p.charge, p.target, p.next_pick, 0, p.rule)
        add(len(attackers))
        for u in attackers:
            body(u)
        add(0)  # no waves
        add(core, guards_lost, len(raid.garrison) - len(waiting), next_out, *army)
        for p in posts:
            add(p.hp, p.off_until)
        for b in barriers:
            add(b.hp)
        extras(attackers)
        add(len(guards))
        for u in guards:
            body(u)
        extras(guards)
        return hashlib.sha256(bytes(out)).hexdigest()

    while outcome == "running":
        # 1. Deploys
        while done_commands < len(case.commands) and case.commands[done_commands].tick == c:
            cmd = case.commands[done_commands]
            done_commands += 1
            if army[cmd.unit_index] == 0:
                refused += 1
                continue
            army[cmd.unit_index] -= 1
            spawned += 1
            join(cmd.unit_index, cmd.lane_index, True)
        # 2. The garrison
        if waiting and attackers and c >= next_out:
            lane = min((left, lane) for lane, left in fronts().items())[1]
            join(waiting.pop(0), lane, False)
            next_out = c + rr.garrison_interval_ticks
        updates += len(attackers) + len(guards)
        # 3. Moves
        for a in attackers:
            walls = on_lane[a.lane]
            if a.wall_until >= c and walls[a.walls_met - 1].hp <= 0:
                a.wall_until = c - 1
            if a.wall_until >= c or standing(a):
                continue
            total = a.carry + a.pace(c, rules.slow_max_bp)
            goal = a.distance + total // (pve.TICK_RATE * pve.FULL_BP)
            a.carry = total % (pve.TICK_RATE * pve.FULL_BP)
            stop = None
            if not a.kind.air:
                reached = [b for b in walls[a.walls_met:] if b.at <= goal]
                stop = next((b for b in reached if b.hp > 0 and rr.wall_hold_ticks), None)
                a.walls_met += len(reached) if stop is None else reached.index(stop) + 1
            if stop is not None:
                a.distance, a.carry, a.wall_until = stop.at, 0, c + rr.wall_hold_ticks
            elif goal >= a.path.length:
                a.distance, a.carry = a.path.length, 0
            else:
                a.distance = goal
            a.put()
        ahead = fronts()
        for g in guards:
            if g.aim[0] != NOTHING or g.lane not in ahead or ahead[g.lane] == g.left:
                continue
            total = g.carry + g.pace(c, rules.slow_max_bp)
            step, g.carry = divmod(total, pve.TICK_RATE * pve.FULL_BP)
            goal = max(0, g.path.length - ahead[g.lane])  # level with the closest attacker
            g.distance = max(goal, g.distance - step) if goal < g.distance else min(goal, g.distance + step)
            g.put()
        # 4. Auras
        for side in (attackers, guards):
            for u in side:
                u.lent = max((o.kind.aura_shield_x100 for o in side if o is not u and o.kind.aura_shield_x100
                              and apart(o, u) <= o.kind.aura_radius_mt**2), default=0)
                if u.lent and not u.lent_ever:
                    u.lent_ever = True
                    u.shield += u.lent
                u.shield = min(u.shield, u.full_shield)
        # 5. Shield regen
        for u in [*attackers, *guards] if rules.regen_per_second_x100 else []:
            if u.shield < u.full_shield and c - u.last_hit >= rules.regen_delay_ticks:
                gain, u.regen = divmod(u.regen + rules.regen_per_second_x100, pve.TICK_RATE)
                u.shield += gain
                if u.shield >= u.full_shield:
                    u.shield, u.regen = u.full_shield, 0
        # 6. Beacons and towers
        lit = [(p, case.towers[p.type_index]) for p in posts if works(p)]
        for a in attackers:
            over = [t for p, t in lit if (t.marks or t.reveals) and apart(p, a) <= pve.level_range(t, up, p.level) ** 2]
            a.marked = any(t.marks for t in over)
            if a.kind.class_index == pve.CLOAKED and any(t.reveals for t in over):
                a.seen = c
        for p in posts:
            if works(p):
                tower_acts(p)
        # 7. Units
        for u in sorted([*attackers, *guards], key=lambda u: u.id):
            if not u.dead:
                unit_acts(u)
        # 8. The end of the tick
        attackers = [a for a in attackers if not a.dead]
        guards = [g for g in guards if not g.dead]
        c += 1
        if c % pve.CHECKPOINT_TICKS == 0:
            checkpoints.append(state_hash()[:16])
        if core <= 0:
            outcome = "breached"
        elif not attackers and not any(army):
            outcome = "repelled"
        elif c >= case.max_ticks:
            outcome = "timed_out"
        if trace is not None:
            trace(c, {"attackers": attackers, "guards": guards, "posts": posts, "barriers": barriers, "core": core, "army": army})
        if reuse_had_aliens is None and outcome == "running" and c >= 50 and attackers:
            reuse_had_aliens = True
    return pve.Result(
        outcome=outcome, ticks=c, final_hash=state_hash(), checkpoints=checkpoints, lives=case.lives,
        credits_x100=case.credits * 100, kills=kills, spawned=spawned, refused=refused, entity_updates=updates,
        reuse_had_aliens=bool(attackers) if reuse_had_aliens is None else reuse_had_aliens,
        core_hp_x100=core, garrison_lost=guards_lost, towers_down=sum(p.hp <= 0 for p in posts),
        attackers_left=len(attackers) + sum(army),
    )
