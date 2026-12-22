// Raids (D-044): an army deploys down a saved base's lanes and fights its
// garrison, towers and walls until the Core falls, the army is gone or time is
// up. tools/reference/raid_model.py states the rules in full.
//
// Attackers are Battle::aliens, so the towers' rules in battle.cpp apply to
// them unchanged. The garrison is a second list of the same kind.
#include <algorithm>

#include "core/battle_math.h"

namespace aetd::sim {
namespace {

constexpr int64_t MAX_UNIT_TYPES = 64;
// Units in one army or garrison.
constexpr int64_t MAX_UNITS = 1000;
constexpr int64_t MAX_WALLS = 1000;

int64_t distance2(int64_t x0, int64_t y0, int64_t x1, int64_t y1) {
	return (x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0);
}

int64_t left(const Alien &a) { return a.path->length - a.distance_mt; }

void place(Alien &a) {
	const Point p = a.path->position_at(a.distance_mt);
	a.x = p.x;
	a.y = p.y;
}

// The nearest of the items that ok() accepts within the radius of (x, y), ties
// to the first; -1 for none. Items have x and y.
template <typename T, typename F>
int64_t nearest(const std::vector<T> &items, int64_t x, int64_t y, int64_t radius, F ok) {
	int64_t best = -1;
	int64_t best_distance = 0;
	for (size_t i = 0; i < items.size(); i++) {
		const int64_t d = distance2(x, y, items[i].x, items[i].y);
		if (d <= radius * radius && (best < 0 || d < best_distance) && ok(items[i])) {
			best = int64_t(i);
			best_distance = d;
		}
	}
	return best;
}

} // namespace

void Battle::check_raid() {
	const RaidSpec &raid = *spec_.raid;
	const RaidRules &rules = config_.raid;
	if (!spec_.wave_starts.empty() || !spec_.groups.empty() || !spec_.build_tiles.empty() || !spec_.tower_set.empty()) {
		errors.push_back("raid: takes no waves, groups, build tiles or tower set");
	}
	if (int64_t(config_.units.size()) > MAX_UNIT_TYPES) {
		errors.push_back("too many unit types");
	}
	for (size_t i = 0; i < config_.units.size(); i++) {
		const UnitType &u = config_.units[i];
		if (!in_range(u.hp_x100, 1, MAX_STAT) || !in_range(u.armor, 0, MAX_STAT) || !in_range(u.shield_x100, 0, MAX_STAT) ||
				!in_range(u.speed_mtps, 1, MAX_STAT) || !in_range(u.class_index, 0, int64_t(CLASS_COUNT) - 1) ||
				!in_range(u.supply, 1, MAX_STAT) || !in_range(u.max_count, 0, MAX_UNITS) || !in_range(u.damage_x100, 0, MAX_STAT) ||
				!in_range(u.attacks_per_s_x100, 0, MAX_STAT) || !in_range(u.range_mt, 0, MAX_STAT) ||
				!in_range(u.structure_bp, 0, MAX_MULT_BP) || !in_range(u.aura_radius_mt, 0, MAX_STAT) ||
				!in_range(u.aura_shield_x100, 0, MAX_STAT) || !in_range(u.disable_reach_mt, 0, MAX_STAT) ||
				!in_range(u.disable_ticks, 0, MAX_TICKS)) {
			errors.push_back("unit " + std::to_string(i) + ": a stat is out of range");
		}
	}
	bool ok = in_range(rules.tower_hp_growth_bp, 0, MAX_SCALE_BP) && in_range(rules.wall_hp_x100, 1, MAX_STAT) &&
			in_range(rules.wall_hold_ticks, 0, MAX_TICKS) && in_range(rules.garrison_interval_ticks, 1, MAX_TICKS) &&
			rules.tower_hp_x100.size() == config_.towers.size();
	for (const auto &row : rules.versus_bp) {
		for (int64_t bp : row) {
			ok = ok && in_range(bp, 0, MAX_MULT_BP);
		}
	}
	for (int64_t hp : rules.tower_hp_x100) {
		ok = ok && in_range(hp, 1, MAX_STAT);
	}
	if (!ok) {
		errors.push_back("raid rules: a value is out of range");
	}
	if (spec_.lanes.empty()) {
		errors.push_back("raid: needs a lane");
	}
	for (size_t l = 0; l < spec_.lanes.size(); l++) {
		if (!spec_.lanes[l].air) {
			errors.push_back("lane " + std::to_string(l) + ": a raid's lane needs an air route");
		}
	}
	if (!in_range(raid.core_col, 0, MAX_TILE) || !in_range(raid.core_row, 0, MAX_TILE) || !in_range(raid.core_hp_x100, 1, MAX_STAT)) {
		errors.push_back("raid: the Core is off the map or its HP out of range");
	}
	if (int64_t(raid.towers.size()) > MAX_BUILD_TILES) {
		errors.push_back("raid: too many towers");
	}
	std::vector<int64_t> tiles;
	for (size_t i = 0; i < raid.towers.size(); i++) {
		const BaseTower &t = raid.towers[i];
		const std::string where = "base tower " + std::to_string(i);
		if (!in_range(t.tower_index, 0, int64_t(config_.towers.size()) - 1) || !config_.towers[size_t(t.tower_index)].supported) {
			errors.push_back(where + ": unknown tower, or one with an ability this sim version doesn't run");
		}
		if (!in_range(t.col, 0, MAX_TILE) || !in_range(t.row, 0, MAX_TILE) || !in_range(t.level, 1, config_.upgrades.max_level) ||
				!in_range(t.targeting, TARGET_FIRST, TARGET_FASTEST)) {
			errors.push_back(where + ": a value is out of range");
			continue;
		}
		tiles.push_back(t.row * (MAX_TILE + 1) + t.col);
	}
	std::sort(tiles.begin(), tiles.end());
	if (std::adjacent_find(tiles.begin(), tiles.end()) != tiles.end()) {
		errors.push_back("raid: two towers on one tile");
	}
	if (int64_t(raid.walls.size()) > MAX_WALLS) {
		errors.push_back("raid: too many walls");
	}
	std::vector<std::pair<int64_t, int64_t>> spots;
	for (size_t i = 0; i < raid.walls.size(); i++) {
		const WallSpec &w = raid.walls[i];
		if (!in_range(w.lane_index, 0, int64_t(spec_.lanes.size()) - 1) ||
				!in_range(w.at_mt, 1, spec_.lanes[size_t(w.lane_index)].ground.length - 1)) {
			errors.push_back("wall " + std::to_string(i) + ": not on a lane");
		}
		spots.emplace_back(w.lane_index, w.at_mt);
	}
	std::sort(spots.begin(), spots.end());
	if (std::adjacent_find(spots.begin(), spots.end()) != spots.end()) {
		errors.push_back("raid: two walls in one place");
	}
	if (int64_t(raid.garrison.size()) > MAX_UNITS) {
		errors.push_back("raid: the garrison is too big");
	}
	for (int64_t index : raid.garrison) {
		if (!in_range(index, 0, int64_t(config_.units.size()) - 1)) {
			errors.push_back("garrison: unknown unit");
		}
	}
	if (raid.army.size() != config_.units.size()) {
		errors.push_back("army: needs a count for each unit type");
		return;
	}
	int64_t supply = 0;
	int64_t count = 0;
	for (size_t i = 0; i < raid.army.size(); i++) {
		const UnitType &u = config_.units[i];
		if (!in_range(raid.army[i], 0, MAX_UNITS)) {
			errors.push_back("army: a count is out of range");
			return;
		}
		if (u.max_count > 0 && raid.army[i] > u.max_count) {
			errors.push_back("army: at most " + std::to_string(u.max_count) + " of unit " + std::to_string(i));
		}
		count += raid.army[i];
		supply += raid.army[i] * std::min(u.supply, MAX_STAT);
	}
	if (!in_range(count, 1, MAX_UNITS) || !in_range(raid.supply_limit, 0, MAX_STAT) || supply > raid.supply_limit) {
		errors.push_back("army: empty, or over its supply limit");
	}
}

void Battle::set_up_raid() {
	const RaidSpec &raid = *spec_.raid;
	garrison_grid_.set_up(spec_.lanes);
	core_hp_x100 = raid.core_hp_x100;
	army_left = raid.army;
	fronts_.assign(spec_.lanes.size(), -1);
	for (const BaseTower &base : raid.towers) {
		Tower t;
		t.id = next_tower_id_++;
		t.type_index = base.tower_index;
		t.level = base.level;
		t.col = base.col;
		t.row = base.row;
		t.x = base.col * 1000 + 500;
		t.y = base.row * 1000 + 500;
		t.charge = SHOT_CHARGE;
		t.targeting = base.targeting;
		t.damage_x100 = level_damage(t.type_index, t.level);
		t.range_mt = level_range(t.type_index, t.level);
		t.max_hp_x100 = config_.raid.tower_hp_x100[size_t(t.type_index)];
		for (int64_t l = 1; l < t.level; l++) {
			t.max_hp_x100 = std::max<int64_t>(1, cap(t.max_hp_x100 * config_.raid.tower_hp_growth_bp / 10000));
		}
		t.hp_x100 = t.max_hp_x100;
		towers.push_back(t);
	}
	lane_walls_.assign(spec_.lanes.size(), {});
	for (const WallSpec &w : raid.walls) {
		const Point p = spec_.lanes[size_t(w.lane_index)].ground.position_at(w.at_mt);
		lane_walls_[size_t(w.lane_index)].push_back(walls.size());
		walls.push_back({ w.lane_index, w.at_mt, p.x, p.y, config_.raid.wall_hp_x100, false });
	}
	for (auto &list : lane_walls_) {
		std::sort(list.begin(), list.end(), [this](size_t a, size_t b) { return walls[a].at_mt < walls[b].at_mt; });
	}
}

std::string Battle::check_deploy(const Command &command) const {
	if (!spec_.raid) {
		return "only a raid deploys units";
	}
	if (command.kind != DEPLOY) {
		return "a raid takes only deploy commands";
	}
	if (command.tower_index != -1 || command.col != 0 || command.row != 0 || command.rule != -1) {
		return "deploy takes no tower, tile or rule";
	}
	if (!in_range(command.unit_index, 0, int64_t(config_.units.size()) - 1) || spec_.raid->army[size_t(command.unit_index)] == 0) {
		return "that unit isn't in the army";
	}
	if (!in_range(command.lane_index, 0, int64_t(spec_.lanes.size()) - 1)) {
		return "unknown lane";
	}
	return "";
}

void Battle::deploy(const Command &command, int64_t index) {
	int64_t &ready = army_left[size_t(command.unit_index)];
	if (ready == 0) {
		refused_commands += 1;
		events.push_back({ REFUSED, index, 0, 0, 0 });
		return;
	}
	ready -= 1;
	spawned_count += 1;
	const Alien &unit = add_unit(aliens, command.unit_index, command.lane_index);
	events.push_back({ DEPLOYED, unit.id, unit.lane_index, unit.x, unit.y });
}

// A unit joins its side: an attacker at the lane's entrance, a garrison unit at the Core.
Alien &Battle::add_unit(std::vector<Alien> &side, int64_t type_index, int64_t lane_index) {
	const UnitType &type = config_.units[size_t(type_index)];
	const LaneSpec &lane = spec_.lanes[size_t(lane_index)];
	Alien a;
	a.id = next_id_++;
	a.type_index = type_index;
	a.lane_index = lane_index;
	a.class_index = type.class_index;
	a.air = type.air;
	a.path = type.air ? &*lane.air : &lane.ground;
	a.distance_mt = &side == &garrison ? a.path->length : 0;
	a.speed_mtps = type.speed_mtps;
	a.armor = type.armor;
	a.hp_x100 = a.max_hp_x100 = type.hp_x100;
	a.shield_x100 = a.max_shield_x100 = type.shield_x100;
	a.last_hit_tick = tick;
	a.unit.charge = SHOT_CHARGE;
	place(a);
	side.push_back(a);
	return side.back();
}

// The rest of a raid's tick, after its commands.
void Battle::advance_raid() {
	send_out_garrison();
	entity_updates += int64_t(aliens.size() + garrison.size());
	move_attackers();
	move_garrison();
	lend_shields(aliens);
	lend_shields(garrison);
	regenerate_shields(aliens);
	regenerate_shields(garrison);
	beacons_act();
	towers_act();
	units_act();
	const auto is_dead = [](const Alien &a) { return a.dead; };
	aliens.erase(std::remove_if(aliens.begin(), aliens.end(), is_dead), aliens.end());
	garrison.erase(std::remove_if(garrison.begin(), garrison.end(), is_dead), garrison.end());
	tick += 1;
	if (tick % CHECKPOINT_TICKS == 0) {
		checkpoints.push_back(state_hash().substr(0, 16));
	}
	if (core_hp_x100 <= 0) {
		outcome = BREACHED;
	} else if (aliens.empty() && std::all_of(army_left.begin(), army_left.end(), [](int64_t n) { return n == 0; })) {
		outcome = REPELLED;
	} else if (tick >= spec_.max_ticks) {
		outcome = TIMED_OUT;
	}
}

// The least distance left to the Core of any attacker, lane by lane.
void Battle::find_fronts() {
	std::fill(fronts_.begin(), fronts_.end(), -1);
	for (const Alien &a : aliens) {
		int64_t &front = fronts_[size_t(a.lane_index)];
		if (front < 0 || left(a) < front) {
			front = left(a);
		}
	}
}

// While attackers are on the field, the garrison leaves the Core one unit at a
// time, each onto the lane where the attackers are closest.
void Battle::send_out_garrison() {
	const std::vector<int64_t> &waiting = spec_.raid->garrison;
	if (garrison_cursor_ >= waiting.size() || aliens.empty() || tick < next_garrison_tick_) {
		return;
	}
	find_fronts();
	int64_t lane = -1;
	for (size_t l = 0; l < fronts_.size(); l++) {
		if (fronts_[l] >= 0 && (lane < 0 || fronts_[l] < fronts_[size_t(lane)])) {
			lane = int64_t(l);
		}
	}
	const Alien &unit = add_unit(garrison, waiting[garrison_cursor_], lane);
	events.push_back({ EMERGED, unit.id, lane, unit.x, unit.y });
	garrison_cursor_ += 1;
	next_garrison_tick_ = tick + config_.raid.garrison_interval_ticks;
}

// An attacker stands while it shoots a unit or the Core; a siege unit stands
// for towers, walls and the Core, but not for units. The rest walk, and a wall
// that still stands holds each ground unit that reaches it once.
void Battle::move_attackers() {
	for (Alien &a : aliens) {
		UnitState &u = a.unit;
		const bool siege = config_.units[size_t(a.type_index)].siege;
		const bool stands = u.target_kind == CORE_TARGET || (u.target_kind == UNIT_TARGET && !siege) ||
				((u.target_kind == TOWER_TARGET || u.target_kind == WALL_TARGET) && siege);
		const std::vector<size_t> &lane_walls = lane_walls_[size_t(a.lane_index)];
		if (u.hold_ticks > 0) {
			u.hold_ticks = walls[lane_walls[size_t(u.next_wall) - 1]].down ? 0 : u.hold_ticks;
		}
		if (u.hold_ticks > 0) {
			u.hold_ticks -= 1;
		} else if (!stands) {
			a.move_accum += speed_now(a);
			const int64_t step_mt = a.move_accum / MOVE_UNITS;
			a.move_accum -= step_mt * MOVE_UNITS;
			a.distance_mt += step_mt;
			while (!a.air && size_t(u.next_wall) < lane_walls.size() && walls[lane_walls[size_t(u.next_wall)]].at_mt <= a.distance_mt) {
				const Wall &wall = walls[lane_walls[size_t(u.next_wall)]];
				u.next_wall += 1;
				if (!wall.down && config_.raid.wall_hold_ticks > 0) {
					a.distance_mt = wall.at_mt;
					a.move_accum = 0;
					u.hold_ticks = config_.raid.wall_hold_ticks;
					break;
				}
			}
			if (a.distance_mt >= a.path->length) {
				a.distance_mt = a.path->length;
				a.move_accum = 0;
			}
			place(a);
		}
		drop_slows(a);
	}
}

// A garrison unit stands while it has a target. Otherwise it walks toward the
// attacker closest to the Core on its lane, out or back, and stops level with it.
void Battle::move_garrison() {
	find_fronts();
	for (Alien &a : garrison) {
		const int64_t front = fronts_[size_t(a.lane_index)];
		const int64_t gap = front - left(a);
		if (a.unit.target_kind != NO_TARGET || front < 0 || gap == 0) {
			continue;
		}
		a.move_accum += speed_now(a);
		const int64_t step_mt = a.move_accum / MOVE_UNITS;
		a.move_accum -= step_mt * MOVE_UNITS;
		a.distance_mt = gap > 0 ? std::max<int64_t>(0, a.distance_mt - std::min(step_mt, gap)) : a.distance_mt + std::min(step_mt, -gap);
		place(a);
	}
}

// A unit within the radius of another unit's aura on its side has that much
// more shield, the strongest aura's if there are several. The first time, the
// shield comes full; out of range, what's over its own shield is lost.
void Battle::lend_shields(std::vector<Alien> &side) const {
	for (Alien &a : side) {
		a.unit.aura_shield_x100 = 0;
	}
	for (const Alien &from : side) {
		const UnitType &type = config_.units[size_t(from.type_index)];
		if (type.aura_shield_x100 == 0) {
			continue;
		}
		for (Alien &a : side) {
			if (a.unit.aura_shield_x100 < type.aura_shield_x100 && a.id != from.id && within(from.x, from.y, a.x, a.y, type.aura_radius_mt)) {
				a.unit.aura_shield_x100 = std::max(a.unit.aura_shield_x100, type.aura_shield_x100);
			}
		}
	}
	for (Alien &a : side) {
		a.max_shield_x100 = config_.units[size_t(a.type_index)].shield_x100 + a.unit.aura_shield_x100;
		if (a.unit.aura_shield_x100 > 0 && !a.unit.aura_used) {
			a.unit.aura_used = true;
			a.shield_x100 += a.unit.aura_shield_x100;
		}
		a.shield_x100 = std::min(a.shield_x100, a.max_shield_x100);
	}
}

// Every living unit of both sides acts, in id order.
void Battle::units_act() {
	size_t i = 0;
	size_t j = 0;
	while (i < aliens.size() || j < garrison.size()) {
		const bool attacker = j >= garrison.size() || (i < aliens.size() && aliens[i].id < garrison[j].id);
		Alien &unit = attacker ? aliens[i++] : garrison[j++];
		if (!unit.dead) {
			unit_acts(unit, attacker);
		}
	}
}

void Battle::unit_acts(Alien &unit, bool attacker) {
	const UnitType &type = config_.units[size_t(unit.type_index)];
	UnitState &u = unit.unit;
	if (attacker && type.disable_ticks > 0 && !u.disable_used) {
		disable_a_tower(unit, type);
	}
	const bool holds = target_holds(unit, type, attacker);
	// With no target it looks again only at its re-pick time, to keep searches few.
	if (tick >= u.next_pick_tick || (u.target_kind != NO_TARGET && !holds)) {
		pick_unit_target(unit, type, attacker);
		u.next_pick_tick = tick + config_.retarget_ticks;
	}
	if (u.target_kind != NO_TARGET && u.charge >= SHOT_CHARGE) {
		u.charge -= SHOT_CHARGE;
		unit_fires(unit, type, attacker);
	}
	u.charge = std::min(u.charge + type.attacks_per_s_x100, SHOT_CHARGE);
}

// The nearest working tower within reach goes off from the next tick on.
void Battle::disable_a_tower(Alien &unit, const UnitType &type) {
	const int64_t i = nearest(towers, unit.x, unit.y, type.disable_reach_mt,
			[this](const Tower &t) { return !t.down && tick > t.disabled_until; });
	if (i < 0) {
		return;
	}
	Tower &tower = towers[size_t(i)];
	tower.disabled_until = tick + type.disable_ticks;
	unit.unit.disable_used = true;
	events.push_back({ TOWER_DISABLED, tower.id, unit.id, tower.x, tower.y });
}

bool Battle::reaches_core(const Alien &unit, const UnitType &type) const {
	return unit.distance_mt >= unit.path->length ||
			within(unit.x, unit.y, spec_.raid->core_col * 1000 + 500, spec_.raid->core_row * 1000 + 500, type.range_mt);
}

// Is what it shoots at still standing and in range?
bool Battle::target_holds(const Alien &unit, const UnitType &type, bool attacker) const {
	const int64_t id = unit.unit.target_id;
	switch (unit.unit.target_kind) {
		case UNIT_TARGET: {
			const Alien *t = find_in(attacker ? garrison : aliens, id);
			return t != nullptr && !t->dead && within(unit.x, unit.y, t->x, t->y, type.range_mt);
		}
		case TOWER_TARGET: {
			const Tower &t = towers[size_t(id) - 1];
			return !t.down && within(unit.x, unit.y, t.x, t.y, type.range_mt);
		}
		case WALL_TARGET: {
			const Wall &w = walls[size_t(id)];
			return !w.down && within(unit.x, unit.y, w.x, w.y, type.range_mt);
		}
		case CORE_TARGET:
			return true;  // it stood still, and the Core can't fall without ending the raid
		default:
			return false;
	}
}

// The nearest enemy unit in range, else the nearest tower, else the nearest
// wall, else the Core; a siege unit takes units last. Ties go to the lower id.
void Battle::pick_unit_target(Alien &unit, const UnitType &type, bool attacker) {
	UnitState &u = unit.unit;
	const auto pick_unit = [&]() {
		const std::vector<Alien> &enemies = attacker ? garrison : aliens;
		const Alien *best = nullptr;
		int64_t best_distance = 0;
		for (int32_t index : (attacker ? garrison_grid_ : alien_grid_).search(enemies, tick, unit.x, unit.y, type.range_mt)) {
			const Alien &e = enemies[size_t(index)];
			const int64_t d = distance2(unit.x, unit.y, e.x, e.y);
			if (e.dead || d > type.range_mt * type.range_mt) {
				continue;
			}
			if (best == nullptr || d < best_distance || (d == best_distance && e.id < best->id)) {
				best = &e;
				best_distance = d;
			}
		}
		if (best == nullptr) {
			return false;
		}
		u.target_kind = UNIT_TARGET;
		u.target_id = best->id;
		return true;
	};
	const auto pick_structure = [&]() {
		const int64_t tower = nearest(towers, unit.x, unit.y, type.range_mt, [](const Tower &t) { return !t.down; });
		if (tower >= 0) {
			u.target_kind = TOWER_TARGET;
			u.target_id = towers[size_t(tower)].id;
			return true;
		}
		const int64_t wall = nearest(walls, unit.x, unit.y, type.range_mt, [](const Wall &w) { return !w.down; });
		if (wall >= 0) {
			u.target_kind = WALL_TARGET;
			u.target_id = wall;
			return true;
		}
		if (reaches_core(unit, type)) {
			u.target_kind = CORE_TARGET;
			u.target_id = 0;
			return true;
		}
		return false;
	};
	u.target_kind = NO_TARGET;
	u.target_id = 0;
	if (!attacker) {
		pick_unit();
	} else if (type.siege) {
		pick_structure() || pick_unit();
	} else {
		pick_unit() || pick_structure();
	}
}

void Battle::unit_fires(Alien &unit, const UnitType &type, bool attacker) {
	const UnitState &u = unit.unit;
	const int64_t floor = config_.damage.min_damage_x100;
	if (u.target_kind == UNIT_TARGET) {
		Alien &target = *const_cast<Alien *>(find_in(attacker ? garrison : aliens, u.target_id));
		events.push_back({ UNIT_SHOT, unit.id, target.id, target.x, target.y });
		const int64_t versus = config_.raid.versus_bp[size_t(type.class_index)][size_t(target.class_index)];
		if (strike(target, type.damage_x100 * versus / 10000, 10000, 0)) {
			(attacker ? garrison_lost : kills) += 1;
			events.push_back({ FELL, target.id, unit.id, target.x, target.y });
		}
		return;
	}
	if (u.target_kind == CORE_TARGET) {
		core_hp_x100 = std::max<int64_t>(0, core_hp_x100 - std::max(type.damage_x100, floor));
		events.push_back({ CORE_HIT, unit.id, 0, spec_.raid->core_col * 1000 + 500, spec_.raid->core_row * 1000 + 500 });
		return;
	}
	const int64_t damage = std::max(type.damage_x100 * type.structure_bp / 10000, floor);
	if (u.target_kind == TOWER_TARGET) {
		Tower &t = towers[size_t(u.target_id) - 1];
		t.hp_x100 = std::max<int64_t>(0, t.hp_x100 - damage);
		t.down = t.hp_x100 == 0;
		events.push_back({ TOWER_HIT, unit.id, t.id, t.x, t.y });
		if (t.down) {
			events.push_back({ TOWER_DOWN, t.id, unit.id, t.x, t.y });
		}
		return;
	}
	Wall &w = walls[size_t(u.target_id)];
	w.hp_x100 = std::max<int64_t>(0, w.hp_x100 - damage);
	w.down = w.hp_x100 == 0;
	events.push_back({ WALL_HIT, unit.id, u.target_id, w.x, w.y });
	if (w.down) {
		events.push_back({ WALL_DOWN, u.target_id, unit.id, w.x, w.y });
	}
}

void Battle::hash_raid(StateHasher &h) const {
	const auto add_units = [&](const std::vector<Alien> &side) {
		for (const Alien &a : side) {
			const UnitState &u = a.unit;
			for (int64_t v : { u.charge, u.target_kind, u.target_id, u.next_pick_tick, u.next_wall, u.hold_ticks, u.aura_shield_x100,
						 int64_t(u.aura_used), int64_t(u.disable_used) }) {
				h.add_int(v);
			}
		}
	};
	h.add_int(core_hp_x100);
	h.add_int(garrison_lost);
	h.add_int(int64_t(garrison_cursor_));
	h.add_int(next_garrison_tick_);
	for (int64_t n : army_left) {
		h.add_int(n);
	}
	for (const Tower &t : towers) {
		h.add_int(t.hp_x100);
		h.add_int(t.disabled_until);
	}
	for (const Wall &w : walls) {
		h.add_int(w.hp_x100);
	}
	add_units(aliens);
	h.add_int(int64_t(garrison.size()));
	for (const Alien &a : garrison) {
		hash_alien(h, a);
	}
	add_units(garrison);
}

} // namespace aetd::sim
