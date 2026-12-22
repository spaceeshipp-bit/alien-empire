#include "core/battle.h"

#include <algorithm>

#include "core/battle_math.h"
#include "core/fx.h"
#include "core/state_hasher.h"

namespace aetd::sim {
namespace {

// The grid has at most this many cells a side, and cells at least a tile wide.
constexpr int64_t GRID_SIDE = 64;
constexpr int64_t MIN_CELL_MT = 1000;

int64_t tile_key(int64_t col, int64_t row) { return row * (MAX_TILE + 1) + col; }

} // namespace

void Battle::reset() {
	tick = 0;
	outcome = RUNNING;
	aliens.clear();
	towers.clear();
	spawned_count = 0;
	leaked_count = 0;
	leaked_lives = 0;
	lives = 0;
	credits_x100 = 0;
	kills = 0;
	refused_commands = 0;
	ability_ready_tick = 0;
	rally_until = 0;
	wave_starts.clear();
	wave_pending.clear();
	wave_leaked.clear();
	wave_done.clear();
	releases_.clear();
	checkpoints.clear();
	errors.clear();
	events.clear();
	entity_updates = 0;
	config_ = BattleConfig();
	spec_ = BattleSpec();
	rng_ = SimRng();
	next_id_ = 1;
	next_tower_id_ = 1;
	spawn_keys_.clear();
	spawn_group_.clear();
	spawn_cursor_ = 0;
	command_cursor_ = 0;
	ready_ = false;
	tile_tower_.clear();
	tile_lookup_.clear();
	allowed_.clear();
	attacks_.clear();
	alien_grid_.clear();
	garrison_grid_.clear();
	garrison.clear();
	walls.clear();
	core_hp_x100 = 0;
	army_left.clear();
	garrison_lost = 0;
	lane_walls_.clear();
	garrison_cursor_ = 0;
	next_garrison_tick_ = 0;
	fronts_.clear();
}

bool Battle::setup(BattleConfig config, BattleSpec spec) {
	// Aliens point into spec_'s lanes, so they go before the lanes are replaced.
	reset();
	config_ = std::move(config);
	spec_ = std::move(spec);
	// Commands go through queue_command below, with the same checks as live ones.
	std::vector<Command> commands = std::move(spec_.commands);
	spec_.commands.clear();
	if (!in_range(spec_.seed, 0, SimRng::MAX_SEED)) {
		errors.push_back("seed out of range");
	}
	if (!in_range(spec_.max_ticks, 1, MAX_TICKS)) {
		errors.push_back("max_ticks out of range");
	}
	if (!in_range(spec_.lives, 1, MAX_STAT) || !in_range(spec_.credits, 0, MAX_STAT) ||
			!in_range(spec_.call_credits_per_s, 0, MAX_STAT) || !in_range(spec_.call_credits_max, 0, MAX_STAT) ||
			!in_range(spec_.clean_wave_credits, 0, MAX_STAT)) {
		errors.push_back("lives or credits out of range");
	}
	if (int64_t(spec_.wave_starts.size()) > SEQ_MASK) {
		errors.push_back("too many waves");
	}
	for (size_t w = 0; w < spec_.wave_starts.size(); w++) {
		if (!in_range(spec_.wave_starts[w], 0, MAX_TICKS * 2)) {
			errors.push_back("wave " + std::to_string(w) + ": start out of range");
		}
	}
	for (size_t e = 0; e < config_.enemies.size(); e++) {
		const EnemyType &t = config_.enemies[e];
		if (!in_range(t.hp_x100, 1, MAX_STAT) || !in_range(t.armor, 0, MAX_STAT) || !in_range(t.shield_x100, 0, MAX_STAT) ||
				!in_range(t.speed_mtps, 1, MAX_STAT) || !in_range(t.leak_lives, 1, MAX_STAT) ||
				!in_range(t.class_index, 0, int64_t(CLASS_COUNT) - 1) || !in_range(t.kill_credits_x100, 0, MAX_STAT)) {
			errors.push_back("enemy " + std::to_string(e) + ": a stat is out of range");
		}
		if (t.release_index != -1) {
			if (!in_range(t.release_index, 0, int64_t(config_.enemies.size()) - 1) || !in_range(t.release_count, 1, MAX_RELEASE)) {
				errors.push_back("enemy " + std::to_string(e) + ": releases an unknown enemy or too many");
			} else if (config_.enemies[size_t(t.release_index)].air != t.air) {
				errors.push_back("enemy " + std::to_string(e) + ": releases an enemy that moves differently");
			} else if (config_.enemies[size_t(t.release_index)].release_index != -1) {
				// One level only: chains could multiply aliens without limit.
				errors.push_back("enemy " + std::to_string(e) + ": releases an enemy that releases others");
			}
		}
	}
	if (int64_t(config_.towers.size()) > MAX_TOWER_TYPES) {
		errors.push_back("too many tower types");
	}
	for (size_t t = 0; t < config_.towers.size(); t++) {
		const TowerType &type = config_.towers[t];
		bool ok = in_range(type.targeting, TARGET_FIRST, TARGET_FASTEST) &&
				in_range(type.cost_credits, 1, MAX_STAT) && in_range(type.damage_x100, 0, MAX_STAT) &&
				in_range(type.shots_per_s_x100, 0, MAX_STAT) && in_range(type.range_mt, 0, MAX_STAT) &&
				in_range(type.splash_mt, 0, MAX_STAT) && in_range(type.shield_mult_bp, 1, MAX_MULT_BP) &&
				in_range(type.pierce_bp, 0, 10000) && in_range(type.unrevealed_bp, 0, MAX_MULT_BP) &&
				in_range(type.slow_bp, 0, 10000) && in_range(type.slow_ticks, type.slow_bp > 0 ? 1 : 0, type.slow_bp > 0 ? MAX_TICKS : 0);
		for (int64_t rating : type.rating_bp) {
			ok = ok && in_range(rating, 0, MAX_MULT_BP);
		}
		if (!ok) {
			errors.push_back("tower " + std::to_string(t) + ": a stat is out of range");
		}
	}
	const FieldUpgrades &u = config_.upgrades;
	if (!in_range(u.max_level, 1, MAX_LEVEL) || !in_range(u.first_upgrade_cost_bp, 0, MAX_SCALE_BP) ||
			!in_range(u.cost_growth_bp, 0, MAX_SCALE_BP) || !in_range(u.damage_growth_bp, 0, MAX_SCALE_BP) ||
			!in_range(u.range_step_bp, 0, MAX_SCALE_BP) || !in_range(u.sell_refund_bp, 0, 10000)) {
		errors.push_back("field upgrades: a value is out of range");
	}
	const DamageRules &d = config_.damage;
	if (!in_range(d.armor_constant, 1, MAX_STAT) || !in_range(d.max_reduction_bp, 0, 10000) ||
			!in_range(d.min_damage_x100, 0, MAX_STAT)) {
		errors.push_back("damage rules: a value is out of range");
	}
	const EffectRules &fx = config_.effects;
	if (!in_range(fx.slow_max_bp, 0, 10000) || !in_range(fx.reveal_ticks, 0, MAX_TICKS) || !in_range(fx.mark_bp, 0, MAX_MULT_BP)) {
		errors.push_back("status effects: a value is out of range");
	}
	if (!in_range(config_.regen_per_second_x100, 0, MAX_STAT) || !in_range(config_.regen_delay_ticks, 0, MAX_TICKS) ||
			!in_range(config_.retarget_ticks, 1, MAX_TICKS)) {
		errors.push_back("shield regen or retarget time out of range");
	}
	allowed_.assign(config_.towers.size(), false);
	for (int64_t index : spec_.tower_set) {
		if (!in_range(index, 0, int64_t(config_.towers.size()) - 1)) {
			errors.push_back("tower set: unknown tower");
		} else if (allowed_[size_t(index)]) {
			errors.push_back("tower set: tower " + std::to_string(index) + " is listed twice");
		} else if (!config_.towers[size_t(index)].supported) {
			errors.push_back("tower set: tower " + std::to_string(index) + " has an ability this sim version doesn't run");
		} else {
			allowed_[size_t(index)] = true;
		}
	}
	if (int64_t(spec_.build_tiles.size()) > MAX_BUILD_TILES) {
		errors.push_back("too many build tiles");
	}
	for (size_t i = 0; i < spec_.build_tiles.size(); i++) {
		const BuildTile &tile = spec_.build_tiles[i];
		if (!in_range(tile.col, 0, MAX_TILE) || !in_range(tile.row, 0, MAX_TILE)) {
			errors.push_back("build tile " + std::to_string(i) + ": out of range");
			continue;
		}
		tile_lookup_.emplace_back(tile_key(tile.col, tile.row), int64_t(i));
	}
	std::sort(tile_lookup_.begin(), tile_lookup_.end());
	for (size_t i = 1; i < tile_lookup_.size(); i++) {
		if (tile_lookup_[i].first == tile_lookup_[i - 1].first) {
			errors.push_back("build tile " + std::to_string(tile_lookup_[i].second) + ": listed twice");
		}
	}
	for (size_t l = 0; l < spec_.lanes.size(); l++) {
		const LaneSpec &lane = spec_.lanes[l];
		if (!coords_ok(lane.ground) || (lane.air && !coords_ok(*lane.air))) {
			errors.push_back("lane " + std::to_string(l) + ": a path is missing points or out of bounds");
		}
	}
	int64_t total_spawns = 0;
	std::vector<int64_t> wave_groups(spec_.wave_starts.size(), 0);
	for (size_t g = 0; g < spec_.groups.size(); g++) {
		const SpawnGroup &group = spec_.groups[g];
		const std::string where = "group " + std::to_string(g);
		if (!in_range(group.enemy_index, 0, int64_t(config_.enemies.size()) - 1)) {
			errors.push_back(where + ": unknown enemy");
			continue;
		}
		if (!in_range(group.lane_index, 0, int64_t(spec_.lanes.size()) - 1)) {
			errors.push_back(where + ": unknown lane");
			continue;
		}
		if (!in_range(group.wave_index, 0, int64_t(spec_.wave_starts.size()) - 1)) {
			errors.push_back(where + ": unknown wave");
			continue;
		}
		if (group.first_tick < spec_.wave_starts[size_t(group.wave_index)]) {
			errors.push_back(where + ": starts before its wave");
		}
		wave_groups[size_t(group.wave_index)] += 1;
		if (!in_range(group.count, 1, SEQ_MASK) || !in_range(group.first_tick, 0, MAX_TICKS * 2) ||
				!in_range(group.interval_ticks, 0, MAX_TICKS) || !in_range(group.jitter_ticks, 0, MAX_TICKS) ||
				!in_range(group.hp_bp, 1, MAX_SCALE_BP) || !in_range(group.credits_bp, 0, MAX_SCALE_BP)) {
			errors.push_back(where + ": a value is out of range");
			continue;
		}
		if (config_.enemies[group.enemy_index].air && !spec_.lanes[group.lane_index].air) {
			errors.push_back(where + ": air enemy needs an air route");
		}
		const EnemyType &type = config_.enemies[group.enemy_index];
		const bool releases = in_range(type.release_index, 0, int64_t(config_.enemies.size()) - 1);
		if (!type.supported || (releases && !config_.enemies[size_t(type.release_index)].supported)) {
			errors.push_back(where + ": enemy has an ability this sim version doesn't run");
		}
		// Every alien it could ever release counts against the limit too.
		total_spawns += group.count * (1 + (releases ? std::min(type.release_count, MAX_RELEASE) : 0));
	}
	if (total_spawns > SEQ_MASK) {
		errors.push_back("too many spawns: " + std::to_string(total_spawns));
	}
	for (size_t w = 0; w < wave_groups.size(); w++) {
		if (wave_groups[w] == 0) {
			errors.push_back("wave " + std::to_string(w) + ": has no group");
		}
	}
	if (spec_.raid) {
		check_raid();
	}
	if (spec_.rift) {
		check_rift();
	}
	if (int64_t(commands.size()) > MAX_COMMANDS) {
		errors.push_back("too many commands");
	}
	if (!errors.empty()) {
		reset_after_errors();
		return false;
	}
	for (const TowerType &type : config_.towers) {
		attacks_.push_back(std::any_of(type.rating_bp.begin(), type.rating_bp.end(), [](int64_t bp) { return bp > 0; }));
	}
	rng_.set_seed(spec_.seed);
	lives = spec_.lives;
	credits_x100 = spec_.credits * 100;
	tile_tower_.assign(spec_.build_tiles.size(), 0);
	wave_starts = spec_.wave_starts;
	wave_pending.assign(wave_starts.size(), 0);
	wave_leaked.assign(wave_starts.size(), 0);
	wave_done.assign(wave_starts.size(), 0);
	for (const SpawnGroup &group : spec_.groups) {
		wave_pending[size_t(group.wave_index)] += group.count;
	}
	alien_grid_.set_up(spec_.lanes);
	build_spawn_plan();
	if (spec_.raid) {
		set_up_raid();
	}
	ready_ = true;
	for (size_t i = 0; i < commands.size(); i++) {
		const std::string problem = queue_command(commands[i]);
		if (!problem.empty()) {
			errors.push_back("command " + std::to_string(i) + ": " + problem);
		}
	}
	if (!errors.empty()) {
		reset_after_errors();
		return false;
	}
	return true;
}

void Battle::reset_after_errors() {
	std::vector<std::string> kept = std::move(errors);
	reset();
	errors = std::move(kept);
}

std::string Battle::queue_command(const Command &command) {
	if (!ready_) {
		return "the battle isn't set up";
	}
	if (outcome != RUNNING) {
		return "the battle is over";
	}
	const int64_t earliest = spec_.commands.empty() ? tick : std::max(tick, spec_.commands.back().tick);
	if (!in_range(command.tick, earliest, spec_.max_ticks - 1)) {
		return "tick " + std::to_string(command.tick) + " is before tick " + std::to_string(earliest) +
				" or at or after the last tick";
	}
	if (int64_t(spec_.commands.size()) >= MAX_COMMANDS) {
		return "too many commands";
	}
	if (spec_.raid || command.kind == DEPLOY) {
		const std::string problem = check_deploy(command);
		if (problem.empty()) {
			spec_.commands.push_back(command);
		}
		return problem;
	}
	if (command.unit_index != -1 || command.lane_index != -1) {
		return "only deploy names a unit or a lane";
	}
	if (command.kind == CALL_WAVE) {
		if (command.tower_index != -1 || command.col != 0 || command.row != 0 || command.rule != -1) {
			return "call_wave takes no tower, tile or rule";
		}
		spec_.commands.push_back(command);
		return "";
	}
	if (command.kind == USE_ABILITY) {
		if (!spec_.rift || spec_.rift->ability.kind == NO_ABILITY) {
			return "this battle has no ability";
		}
		if (command.tower_index != -1 || command.rule != -1) {
			return "an ability takes no tower or rule";
		}
		if (spec_.rift->ability.kind == RALLY ? command.col != 0 || command.row != 0
											  : !in_range(command.col, 0, MAX_TILE) || !in_range(command.row, 0, MAX_TILE)) {
			return spec_.rift->ability.kind == RALLY ? "a rally takes no tile" : "that tile is out of range";
		}
		spec_.commands.push_back(command);
		return "";
	}
	if (tile_index(command.col, command.row) < 0) {
		return "not a build tile";
	}
	if (command.kind == PLACE) {
		if (!in_range(command.tower_index, 0, int64_t(config_.towers.size()) - 1) || !allowed_[size_t(command.tower_index)]) {
			return "that tower can't be built in this battle";
		}
	} else if (command.kind == UPGRADE || command.kind == SELL || command.kind == RETARGET) {
		if (command.tower_index != -1) {
			return "only place names a tower type";
		}
	} else {
		return "unknown command";
	}
	if (command.kind == RETARGET ? !in_range(command.rule, TARGET_FIRST, TARGET_FASTEST) : command.rule != -1) {
		return command.kind == RETARGET ? "unknown targeting rule" : "only retarget names a targeting rule";
	}
	spec_.commands.push_back(command);
	return "";
}

void Battle::advance() {
	if (!ready_ || outcome != RUNNING) {
		return;
	}
	events.clear();
	apply_commands();
	if (spec_.raid) {
		advance_raid();
		return;
	}
	spawn_due();
	entity_updates += int64_t(aliens.size());
	if (move_aliens()) {
		aliens.erase(std::remove_if(aliens.begin(), aliens.end(), [](const Alien &a) { return a.leaked; }), aliens.end());
	}
	regenerate_shields(aliens);
	beacons_act();
	const int64_t kills_before = kills;
	towers_act();
	if (kills != kills_before) {
		release();
		aliens.erase(std::remove_if(aliens.begin(), aliens.end(), [](const Alien &a) { return a.dead; }), aliens.end());
	}
	finish_waves();
	tick += 1;
	if (tick % CHECKPOINT_TICKS == 0) {
		checkpoints.push_back(state_hash().substr(0, 16));
	}
	if (lives <= 0) {
		outcome = LOST;
	} else if (spawn_cursor_ >= spawn_keys_.size() && aliens.empty()) {
		outcome = CLEARED;
	} else if (tick >= spec_.max_ticks) {
		outcome = TIMED_OUT;
	}
}

void Battle::run() {
	while (ready_ && outcome == RUNNING) {
		advance();
	}
}

std::string Battle::state_hash() const {
	StateHasher h;
	h.add_int(SIM_VERSION);
	h.add_string(config_.config_hash);
	h.add_int(spec_.seed);
	h.add_int(tick);
	h.add_int(outcome);
	for (uint32_t word : rng_.state()) {
		h.add_int(word);
	}
	h.add_int(next_id_);
	h.add_int(int64_t(spawn_cursor_));
	h.add_int(spawned_count);
	h.add_int(leaked_count);
	h.add_int(leaked_lives);
	h.add_int(lives);
	h.add_int(credits_x100);
	h.add_int(kills);
	h.add_int(refused_commands);
	h.add_int(int64_t(command_cursor_));
	h.add_int(next_tower_id_);
	h.add_int(int64_t(towers.size()));
	for (const Tower &t : towers) {
		h.add_int(t.id);
		h.add_int(t.type_index);
		h.add_int(t.level);
		h.add_int(t.col);
		h.add_int(t.row);
		h.add_int(t.charge);
		h.add_int(t.target_id);
		h.add_int(t.next_pick_tick);
		h.add_int(t.spent_x100);
		h.add_int(t.targeting);
	}
	h.add_int(int64_t(aliens.size()));
	for (const Alien &a : aliens) {
		hash_alien(h, a);
	}
	h.add_int(int64_t(wave_starts.size()));
	for (size_t w = 0; w < wave_starts.size(); w++) {
		h.add_int(wave_starts[w]);
		h.add_int(wave_pending[w]);
		h.add_int(wave_leaked[w]);
		h.add_int(wave_done[w]);
	}
	if (spec_.raid) {
		hash_raid(h);
	}
	if (spec_.rift) {
		h.add_int(ability_ready_tick);
		h.add_int(rally_until);
		for (const Alien &a : aliens) {
			h.add_int(a.held_until);
		}
	}
	return h.finish_hex();
}

void Battle::hash_alien(StateHasher &h, const Alien &a) const {
	h.add_int(a.id);
	h.add_int(a.type_index);
	h.add_int(a.lane_index);
	h.add_int(a.air ? 1 : 0);
	h.add_int(a.distance_mt);
	h.add_int(a.move_accum);
	h.add_int(a.hp_x100);
	h.add_int(a.shield_x100);
	h.add_int(a.x);
	h.add_int(a.y);
	h.add_int(a.regen_accum);
	h.add_int(a.last_hit_tick);
	h.add_int(a.kill_credits_x100);
	h.add_int(a.hp_bp);
	h.add_int(a.credits_bp);
	h.add_int(a.wave_index);
	h.add_int(a.marked ? 1 : 0);
	h.add_int(a.revealed_until);
	h.add_int(int64_t(a.slows.size()));
	for (const Slow &s : a.slows) {
		h.add_int(s.tower_id);
		h.add_int(s.bp);
		h.add_int(s.last_tick);
	}
}

int64_t Battle::upgrade_cost_x100(int64_t type_index, int64_t level) const {
	const FieldUpgrades &u = config_.upgrades;
	int64_t cost = std::min(config_.towers[size_t(type_index)].cost_credits * 100 * u.first_upgrade_cost_bp / 10000, MAX_STAT * 100);
	for (int64_t l = 1; l < level; l++) {
		cost = std::min(cost * u.cost_growth_bp / 10000, MAX_STAT * 100);
	}
	return cost;
}

int64_t Battle::refund_x100(const Tower &tower) const {
	return tower.spent_x100 * config_.upgrades.sell_refund_bp / 10000;
}

const Tower *Battle::tower_at(int64_t col, int64_t row) const {
	const int64_t index = tile_index(col, row);
	if (index < 0 || tile_tower_.empty() || tile_tower_[size_t(index)] == 0) {
		return nullptr;
	}
	const int64_t id = tile_tower_[size_t(index)];
	const auto it = std::lower_bound(towers.begin(), towers.end(), id, [](const Tower &t, int64_t v) { return t.id < v; });
	return it != towers.end() && it->id == id ? &*it : nullptr;
}

int64_t Battle::tile_index(int64_t col, int64_t row) const {
	if (!in_range(col, 0, MAX_TILE) || !in_range(row, 0, MAX_TILE)) {
		return -1;
	}
	const std::pair<int64_t, int64_t> key(tile_key(col, row), -1);
	const auto it = std::lower_bound(tile_lookup_.begin(), tile_lookup_.end(), key);
	return it != tile_lookup_.end() && it->first == key.first ? it->second : -1;
}

int64_t Battle::level_damage(int64_t type_index, int64_t level) const {
	int64_t damage = config_.towers[size_t(type_index)].damage_x100;
	for (int64_t l = 1; l < level; l++) {
		damage = cap(damage * config_.upgrades.damage_growth_bp / 10000);
	}
	return spec_.rift ? cap(damage * spec_.rift->tower_bp[size_t(type_index)] / 10000) : damage;
}

int64_t Battle::level_range(int64_t type_index, int64_t level) const {
	const int64_t base = config_.towers[size_t(type_index)].range_mt;
	return cap(base * (10000 + config_.upgrades.range_step_bp * (level - 1)) / 10000);
}

// Spawn times are fixed at setup: groups in spec order, units in group order,
// each with its seeded jitter. Keys sort by tick, then by that order; every key
// is unique, so the sort has a single possible result.
void Battle::build_spawn_plan() {
	spawn_keys_.clear();
	spawn_group_.clear();
	int64_t seq = 0;
	for (size_t gi = 0; gi < spec_.groups.size(); gi++) {
		const SpawnGroup &g = spec_.groups[gi];
		for (int64_t n = 0; n < g.count; n++) {
			int64_t spawn_tick = g.first_tick + n * g.interval_ticks;
			if (g.jitter_ticks > 0) {
				spawn_tick += rng_.range_int(0, g.jitter_ticks);
			}
			spawn_keys_.push_back((spawn_tick << SEQ_BITS) | seq);
			spawn_group_.push_back(int64_t(gi));
			seq += 1;
		}
	}
	std::sort(spawn_keys_.begin(), spawn_keys_.end());
	spawn_cursor_ = 0;
}

void Battle::spawn_due() {
	while (spawn_cursor_ < spawn_keys_.size() && (spawn_keys_[spawn_cursor_] >> SEQ_BITS) <= tick) {
		const int64_t seq = spawn_keys_[spawn_cursor_] & SEQ_MASK;
		spawn(spec_.groups[size_t(spawn_group_[size_t(seq)])]);
		spawn_cursor_ += 1;
	}
}

void Battle::spawn(const SpawnGroup &group) {
	add_alien(group.enemy_index, group.lane_index, group.hp_bp, group.credits_bp, 0, group.wave_index);
}

void Battle::add_alien(int64_t enemy_index, int64_t lane_index, int64_t hp_bp, int64_t credits_bp, int64_t distance_mt,
		int64_t wave_index) {
	const EnemyType &type = config_.enemies[size_t(enemy_index)];
	const LaneSpec &lane = spec_.lanes[size_t(lane_index)];
	Alien a;
	a.id = next_id_++;
	a.type_index = enemy_index;
	a.lane_index = lane_index;
	a.class_index = type.class_index;
	a.air = type.air;
	a.path = type.air ? &*lane.air : &lane.ground;
	a.distance_mt = distance_mt;
	a.speed_mtps = type.speed_mtps;
	a.armor = type.armor;
	a.hp_x100 = std::max<int64_t>(1, cap(type.hp_x100 * hp_bp / 10000));
	a.shield_x100 = type.shield_x100;
	if (spec_.rift) {
		a.hp_x100 = std::max<int64_t>(1, cap(a.hp_x100 * spec_.rift->difficulty_bp / 10000));
		a.shield_x100 = cap(a.shield_x100 * spec_.rift->difficulty_bp / 10000);
	}
	a.max_hp_x100 = a.hp_x100;
	a.max_shield_x100 = a.shield_x100;
	a.last_hit_tick = tick;
	a.leak_lives = type.leak_lives;
	a.kill_credits_x100 = cap(type.kill_credits_x100 * credits_bp / 10000);
	a.hp_bp = hp_bp;
	a.credits_bp = credits_bp;
	a.wave_index = wave_index;
	const Point p = a.path->position_at(a.distance_mt);
	a.x = p.x;
	a.y = p.y;
	aliens.push_back(a);
	spawned_count += 1;
}

// Aliens released by the ones killed join after every tower has acted, in order
// of death, where each fell, and move from the next tick. Those an ability's
// kills release join at once, before this tick's spawns and moves.
void Battle::release() {
	for (int64_t id : releases_) {
		const Alien *dead = find_alien(id);
		const EnemyType &type = config_.enemies[size_t(dead->type_index)];
		const Alien copy = *dead;  // add_alien may move the aliens vector
		for (int64_t n = 0; n < type.release_count; n++) {
			add_alien(type.release_index, copy.lane_index, copy.hp_bp, copy.credits_bp, copy.distance_mt, copy.wave_index);
		}
		wave_pending[size_t(copy.wave_index)] += type.release_count;
	}
	releases_.clear();
}

// Moves every alien in id order, at its speed under its slows, then drops the
// slows that end with this move. Returns true if any reached the Core.
bool Battle::move_aliens() {
	bool any_leaked = false;
	for (Alien &a : aliens) {
		a.move_accum += held(a, tick) ? 0 : speed_now(a);
		const int64_t step_mt = a.move_accum / MOVE_UNITS;
		a.move_accum -= step_mt * MOVE_UNITS;
		a.distance_mt += step_mt;
		if (a.distance_mt >= a.path->length) {
			a.distance_mt = a.path->length;
			a.leaked = true;
			leaked_count += 1;
			leaked_lives += a.leak_lives;
			lives = std::max<int64_t>(0, lives - a.leak_lives);
			wave_pending[size_t(a.wave_index)] -= 1;
			wave_leaked[size_t(a.wave_index)] = 1;
			any_leaked = true;
		}
		const Point p = a.path->position_at(a.distance_mt);
		a.x = p.x;
		a.y = p.y;
		drop_slows(a);
		if (a.leaked) {
			events.push_back({ LEAK, a.id, 0, a.x, a.y });
		}
	}
	return any_leaked;
}

// Drops the slows that ended with this tick's move.
void Battle::drop_slows(Alien &alien) const {
	const size_t before = alien.slows.size();
	alien.slows.erase(std::remove_if(alien.slows.begin(), alien.slows.end(), [this](const Slow &s) { return s.last_tick <= tick; }),
			alien.slows.end());
	if (alien.slows.size() != before) {
		total_slows(alien);
	}
}

void Battle::regenerate_shields(std::vector<Alien> &side) const {
	if (config_.regen_per_second_x100 == 0) {
		return;
	}
	for (Alien &a : side) {
		if (a.shield_x100 >= a.max_shield_x100 || tick - a.last_hit_tick < config_.regen_delay_ticks) {
			continue;
		}
		a.regen_accum += config_.regen_per_second_x100;
		const int64_t gain = a.regen_accum / TICK_RATE;
		a.regen_accum -= gain * TICK_RATE;
		a.shield_x100 += gain;
		if (a.shield_x100 >= a.max_shield_x100) {
			a.shield_x100 = a.max_shield_x100;
			a.regen_accum = 0;
		}
	}
}

// Every revealing or marking tower covers the aliens in its range, where this
// tick's moves put them, before any tower shoots. The effects don't add up, so
// the order of the towers makes no difference.
void Battle::beacons_act() {
	for (Alien &a : aliens) {
		a.marked = false;
	}
	for (const Tower &t : towers) {
		const TowerType &type = config_.towers[size_t(t.type_index)];
		if ((!type.reveals && !type.marks) || t.down || tick <= t.disabled_until) {
			continue;
		}
		for (int32_t index : search(t.x, t.y, t.range_mt)) {
			Alien &a = aliens[size_t(index)];
			if (!within(t.x, t.y, a.x, a.y, t.range_mt)) {
				continue;
			}
			a.marked = a.marked || type.marks;
			if (type.reveals && a.class_index == CLOAKED) {
				a.revealed_until = tick + config_.effects.reveal_ticks;
			}
		}
	}
}

// A hit slows the next slow_ticks moves. A second hit by the same tower starts
// its slow again; it never adds to itself.
void Battle::slow(const Tower &tower, const TowerType &type, Alien &alien) {
	const Slow fresh{ tower.id, type.slow_bp, tick + type.slow_ticks };
	const auto it = std::lower_bound(alien.slows.begin(), alien.slows.end(), tower.id, [](const Slow &s, int64_t id) { return s.tower_id < id; });
	if (it != alien.slows.end() && it->tower_id == tower.id) {
		*it = fresh;  // the same share, so the total stands
		return;
	}
	alien.slows.insert(it, fresh);
	total_slows(alien);
}

void Battle::total_slows(Alien &alien) const {
	int64_t total = 0;
	for (const Slow &s : alien.slows) {
		total += s.bp;
	}
	alien.slow_bp = std::min(total, config_.effects.slow_max_bp);
}

void Battle::apply_commands() {
	while (command_cursor_ < spec_.commands.size() && spec_.commands[command_cursor_].tick == tick) {
		apply(spec_.commands[command_cursor_], int64_t(command_cursor_));
		command_cursor_ += 1;
	}
}

void Battle::apply(const Command &command, int64_t index) {
	if (command.kind == CALL_WAVE) {
		call_wave(index);
		return;
	}
	if (command.kind == DEPLOY) {
		deploy(command, index);
		return;
	}
	if (command.kind == USE_ABILITY) {
		use_ability(command, index);
		return;
	}
	const int64_t tile = tile_index(command.col, command.row);
	int64_t &occupant = tile_tower_[size_t(tile)];
	const auto refuse = [&]() {
		refused_commands += 1;
		events.push_back({ REFUSED, index, 0, command.col * 1000 + 500, command.row * 1000 + 500 });
	};
	if (command.kind == PLACE) {
		const int64_t cost = config_.towers[size_t(command.tower_index)].cost_credits * 100;
		if (occupant != 0 || credits_x100 < cost) {
			refuse();
			return;
		}
		Tower t;
		t.id = next_tower_id_++;
		t.type_index = command.tower_index;
		t.col = command.col;
		t.row = command.row;
		t.x = command.col * 1000 + 500;
		t.y = command.row * 1000 + 500;
		t.charge = SHOT_CHARGE;
		t.spent_x100 = cost;
		t.targeting = config_.towers[size_t(t.type_index)].targeting;
		t.damage_x100 = level_damage(t.type_index, 1);
		t.range_mt = level_range(t.type_index, 1);
		credits_x100 -= cost;
		occupant = t.id;
		towers.push_back(t);
		events.push_back({ PLACED, t.id, 0, t.x, t.y });
		return;
	}
	auto it = std::lower_bound(towers.begin(), towers.end(), occupant, [](const Tower &t, int64_t v) { return t.id < v; });
	if (occupant == 0 || it == towers.end() || it->id != occupant) {
		refuse();
		return;
	}
	if (command.kind == UPGRADE) {
		if (it->level >= config_.upgrades.max_level) {
			refuse();
			return;
		}
		const int64_t cost = upgrade_cost_x100(it->type_index, it->level);
		if (credits_x100 < cost) {
			refuse();
			return;
		}
		credits_x100 -= cost;
		it->spent_x100 += cost;
		it->level += 1;
		it->damage_x100 = level_damage(it->type_index, it->level);
		it->range_mt = level_range(it->type_index, it->level);
		events.push_back({ UPGRADED, it->id, 0, it->x, it->y });
		return;
	}
	if (command.kind == RETARGET) {
		// Its re-pick time is now, so it keeps no target chosen by the old rule.
		it->targeting = command.rule;
		it->next_pick_tick = tick;
		events.push_back({ RETARGETED, it->id, it->targeting, it->x, it->y });
		return;
	}
	credits_x100 += refund_x100(*it);
	events.push_back({ SOLD, it->id, 0, it->x, it->y });
	towers.erase(it);
	occupant = 0;
}

// Brings the next wave (the earliest that hasn't started; ties to the lower
// index) in now. Every wave that hasn't started moves earlier by the same
// amount, with its spawns, so the later waves keep their spacing; waves that
// shared its start come in with it, and the CALLED event names the lowest
// index. The player is paid call_credits_per_s for each second skipped, up to
// call_credits_max.
void Battle::call_wave(int64_t index) {
	int64_t next = -1;
	for (size_t w = 0; w < wave_starts.size(); w++) {
		if (wave_starts[w] > tick && (next < 0 || wave_starts[w] < wave_starts[size_t(next)])) {
			next = int64_t(w);
		}
	}
	if (next < 0) {
		refused_commands += 1;
		events.push_back({ REFUSED, index, 0, 0, 0 });
		return;
	}
	const int64_t skip = wave_starts[size_t(next)] - tick;
	std::vector<bool> moves(wave_starts.size(), false);
	for (size_t w = 0; w < wave_starts.size(); w++) {
		if (wave_starts[w] > tick) {
			moves[w] = true;
			wave_starts[w] -= skip;
		}
	}
	for (size_t i = spawn_cursor_; i < spawn_keys_.size(); i++) {
		const int64_t seq = spawn_keys_[i] & SEQ_MASK;
		const SpawnGroup &group = spec_.groups[size_t(spawn_group_[size_t(seq)])];
		if (moves[size_t(group.wave_index)]) {
			spawn_keys_[i] -= skip << SEQ_BITS;
		}
	}
	// Keys stay unique (each carries its plan position), so the order is unique.
	std::sort(spawn_keys_.begin() + int64_t(spawn_cursor_), spawn_keys_.end());
	const int64_t bonus = std::min(skip * spec_.call_credits_per_s * 100 / TICK_RATE, spec_.call_credits_max * 100);
	credits_x100 += bonus;
	events.push_back({ CALLED, next, bonus, 0, 0 });
}

void Battle::check_rift() {
	const RiftSpec &rift = *spec_.rift;
	if (spec_.raid) {
		errors.push_back("rift: a raid has none");
	}
	if (!in_range(rift.difficulty_bp, 1, MAX_SCALE_BP)) {
		errors.push_back("rift: difficulty out of range");
	}
	if (rift.tower_bp.size() != config_.towers.size() ||
			!std::all_of(rift.tower_bp.begin(), rift.tower_bp.end(), [](int64_t bp) { return in_range(bp, 0, MAX_MULT_BP); })) {
		errors.push_back("rift: needs one damage share in range for each tower type");
	}
	const AbilitySpec &a = rift.ability;
	if (!in_range(a.kind, NO_ABILITY, RALLY) || !in_range(a.cooldown_ticks, 1, MAX_TICKS) || !in_range(a.radius_mt, 0, MAX_STAT) ||
			!in_range(a.damage_x100, 0, MAX_STAT) || !in_range(a.duration_ticks, 0, MAX_TICKS) || !in_range(a.rate_bp, 0, MAX_MULT_BP)) {
		errors.push_back("rift: an ability value is out of range");
	}
}

// The commander's ability, before this tick's spawns and moves. It reaches every
// alien in its radius, cloaked or not, where the last tick left it. A strike is a
// plain hit: no counter, no pierce, and the shield takes it as it is.
void Battle::use_ability(const Command &command, int64_t index) {
	const AbilitySpec &ability = spec_.rift->ability;
	const bool rally = ability.kind == RALLY;
	const int64_t x = rally ? 0 : command.col * 1000 + 500;
	const int64_t y = rally ? 0 : command.row * 1000 + 500;
	if (tick < ability_ready_tick) {
		refused_commands += 1;
		events.push_back({ REFUSED, index, 0, x, y });
		return;
	}
	ability_ready_tick = tick + ability.cooldown_ticks;
	const size_t at = events.size();
	events.push_back({ ABILITY_USED, ability.kind, 0, x, y });
	if (rally) {
		rally_until = tick + ability.duration_ticks;
		return;
	}
	const int64_t kills_before = kills;
	for (Alien &a : aliens) {
		if (!within(x, y, a.x, a.y, ability.radius_mt)) {
			continue;
		}
		events[at].b += 1;
		if (ability.kind == EMP_PULSE) {
			a.shield_x100 = 0;
			a.last_hit_tick = tick;
			a.regen_accum = 0;
			a.held_until = std::max(a.held_until, tick + ability.duration_ticks);
		} else if (strike(a, ability.damage_x100, 10000, 0)) {
			killed(a, 0);
		}
	}
	if (kills != kills_before) {
		release();
		aliens.erase(std::remove_if(aliens.begin(), aliens.end(), [](const Alien &a) { return a.dead; }), aliens.end());
	}
}

// A wave is done when every alien it planned has spawned and every one of
// them (and any they released) has died or leaked. If none leaked, it pays the
// clean-wave bonus. A wave can finish before an earlier one; waves that finish
// on the same tick do so in index order.
void Battle::finish_waves() {
	for (size_t w = 0; w < wave_pending.size(); w++) {
		if (wave_done[w] != 0 || wave_pending[w] != 0) {
			continue;
		}
		wave_done[w] = 1;
		const bool clean = wave_leaked[w] == 0;
		if (clean) {
			credits_x100 += spec_.clean_wave_credits * 100;
		}
		events.push_back({ WAVE_DONE, int64_t(w), clean ? 1 : 0, 0, 0 });
	}
}

void Grid::clear() {
	*this = Grid();
}

void Grid::set_up(const std::vector<LaneSpec> &lanes) {
	bool first = true;
	for (const LaneSpec &lane : lanes) {
		for (const LanePath *path : { &lane.ground, lane.air ? &*lane.air : nullptr }) {
			if (path == nullptr) {
				continue;
			}
			for (size_t i = 0; i < path->xs.size(); i++) {
				if (first) {
					min_x_ = max_x_ = path->xs[i];
					min_y_ = max_y_ = path->ys[i];
					first = false;
				}
				min_x_ = std::min(min_x_, path->xs[i]);
				max_x_ = std::max(max_x_, path->xs[i]);
				min_y_ = std::min(min_y_, path->ys[i]);
				max_y_ = std::max(max_y_, path->ys[i]);
			}
		}
	}
	const int64_t span = std::max(max_x_ - min_x_, max_y_ - min_y_) + 1;
	cell_ = std::max(MIN_CELL_MT, (span + GRID_SIDE - 1) / GRID_SIDE);
	cols_ = (max_x_ - min_x_) / cell_ + 1;
	rows_ = (max_y_ - min_y_) / cell_ + 1;
	cells_.assign(size_t(cols_ * rows_), {});
	filled_at_ = -1;
}

void Grid::fill(const std::vector<Alien> &list) {
	for (auto &cell : cells_) {
		cell.clear();
	}
	for (size_t i = 0; i < list.size(); i++) {
		const Alien &a = list[i];
		if (a.dead) {
			continue;
		}
		const int64_t cx = std::clamp((a.x - min_x_) / cell_, int64_t(0), cols_ - 1);
		const int64_t cy = std::clamp((a.y - min_y_) / cell_, int64_t(0), rows_ - 1);
		cells_[size_t(cy * cols_ + cx)].push_back(int32_t(i));
	}
}

const std::vector<int32_t> &Grid::search(const std::vector<Alien> &list, int64_t now, int64_t x, int64_t y, int64_t radius) {
	found_.clear();
	if (filled_at_ != now) {
		fill(list);
		filled_at_ = now;
	}
	const int64_t x0 = std::max(x - radius, min_x_);
	const int64_t x1 = std::min(x + radius, max_x_);
	const int64_t y0 = std::max(y - radius, min_y_);
	const int64_t y1 = std::min(y + radius, max_y_);
	if (x0 > x1 || y0 > y1) {
		return found_;
	}
	const int64_t cx0 = (x0 - min_x_) / cell_;
	const int64_t cx1 = (x1 - min_x_) / cell_;
	const int64_t cy0 = (y0 - min_y_) / cell_;
	const int64_t cy1 = (y1 - min_y_) / cell_;
	for (int64_t cy = cy0; cy <= cy1; cy++) {
		for (int64_t cx = cx0; cx <= cx1; cx++) {
			const auto &cell = cells_[size_t(cy * cols_ + cx)];
			found_.insert(found_.end(), cell.begin(), cell.end());
		}
	}
	return found_;
}

const Alien *Battle::find_in(const std::vector<Alien> &side, int64_t id) {
	const auto it = std::lower_bound(side.begin(), side.end(), id, [](const Alien &a, int64_t v) { return a.id < v; });
	return it != side.end() && it->id == id ? &*it : nullptr;
}

// A cloaked alien nothing reveals can be hit only by a tower with an unrevealed share (D-034, D-041).
bool Battle::can_hit(const TowerType &type, const Alien &alien) const {
	return type.rating_bp[size_t(alien.class_index)] > 0 && (visible(alien) || type.unrevealed_bp > 0);
}

// The best hittable alien in range by the tower's rule; every rule breaks ties
// by the least distance left to the Core, then the lower id.
// - First: nothing else counts.
// - Strongest and Weakest: the most or the least full HP plus full shield (the
//   wave's HP growth counts). Full values, not what's left, so a tower finishes
//   the alien it started on instead of spreading its shots across a pack.
// - Fastest: the highest speed under the slows on it now, this tick's hits included.
Alien *Battle::pick_target(const Tower &tower, const TowerType &type) {
	if (!attacks_[size_t(tower.type_index)]) {
		return nullptr;
	}
	Alien *best = nullptr;
	int64_t best_left = 0;
	int64_t best_score = 0;
	for (int32_t index : search(tower.x, tower.y, tower.range_mt)) {
		Alien &a = aliens[size_t(index)];
		if (a.dead || !can_hit(type, a) || !within(tower.x, tower.y, a.x, a.y, tower.range_mt)) {
			continue;
		}
		const int64_t left = a.path->length - a.distance_mt;
		int64_t score = 0;  // the higher the better
		if (tower.targeting == TARGET_STRONGEST) {
			score = a.max_hp_x100 + a.max_shield_x100;
		} else if (tower.targeting == TARGET_WEAKEST) {
			score = -(a.max_hp_x100 + a.max_shield_x100);
		} else if (tower.targeting == TARGET_FASTEST) {
			score = held(a, tick + 1) ? 0 : speed_now(a);
		}
		if (best == nullptr || score > best_score ||
				(score == best_score && (left < best_left || (left == best_left && a.id < best->id)))) {
			best = &a;
			best_left = left;
			best_score = score;
		}
	}
	return best;
}

void Battle::towers_act() {
	for (Tower &t : towers) {
		if (t.down || tick <= t.disabled_until) {
			continue;  // off: it neither shoots nor charges
		}
		const TowerType &type = config_.towers[size_t(t.type_index)];
		if (t.charge >= SHOT_CHARGE) {
			Alien *target = nullptr;
			if (t.target_id != 0 && tick < t.next_pick_tick) {
				Alien *a = find_alien(t.target_id);
				if (a != nullptr && !a->dead && can_hit(type, *a) && within(t.x, t.y, a->x, a->y, t.range_mt)) {
					target = a;
				}
			}
			if (target == nullptr) {
				target = pick_target(t, type);
				t.next_pick_tick = tick + config_.retarget_ticks;
				t.target_id = target != nullptr ? target->id : 0;
			}
			if (target != nullptr) {
				t.charge -= SHOT_CHARGE;
				fire(t, type, *target);
			}
		}
		int64_t gain = type.shots_per_s_x100;
		if (tick < rally_until) {
			gain = gain * (10000 + spec_.rift->ability.rate_bp) / 10000;
		}
		t.charge = std::min(t.charge + gain, SHOT_CHARGE);
	}
}

void Battle::fire(const Tower &tower, const TowerType &type, Alien &target) {
	events.push_back({ SHOT, tower.id, target.id, target.x, target.y });
	if (type.splash_mt == 0) {
		hit(tower, type, target);
		return;
	}
	const int64_t x = target.x;
	const int64_t y = target.y;
	splashed_ = search(x, y, type.splash_mt);
	// Alien indices follow id order, so sorting them puts the hits in id order.
	std::sort(splashed_.begin(), splashed_.end());
	for (int32_t index : splashed_) {
		Alien &a = aliens[size_t(index)];
		if (!a.dead && can_hit(type, a) && within(x, y, a.x, a.y, type.splash_mt)) {
			hit(tower, type, a);
		}
	}
}

// The damage pipeline (build prompt steps 1, 3, 5, 6 and 7; D-034). The mark
// comes after the counter and the cloak share and before the shield, so it
// raises what the shield and the hull take alike; the floor doesn't grow (D-041).
void Battle::hit(const Tower &tower, const TowerType &type, Alien &alien) {
	int64_t damage = tower.damage_x100 * type.rating_bp[size_t(alien.class_index)] / 10000;
	if (!visible(alien)) {
		damage = damage * type.unrevealed_bp / 10000;
	}
	if (type.slow_bp > 0) {
		slow(tower, type, alien);
	}
	if (!strike(alien, damage, type.shield_mult_bp, type.pierce_bp)) {
		return;
	}
	killed(alien, tower.id);
}

void Battle::killed(const Alien &alien, int64_t tower_id) {
	kills += 1;
	events.push_back({ KILL, alien.id, tower_id, alien.x, alien.y });
	if (spec_.raid) {
		return;
	}
	credits_x100 += alien.kill_credits_x100;
	wave_pending[size_t(alien.wave_index)] -= 1;
	if (config_.enemies[size_t(alien.type_index)].release_index >= 0) {
		releases_.push_back(alien.id);
	}
}

// The pipeline from the mark on: what the target does to a hit, whoever shot
// it. Returns true if it died.
bool Battle::strike(Alien &alien, int64_t damage, int64_t shield_mult_bp, int64_t pierce_bp) {
	if (alien.marked) {
		damage = damage * (10000 + config_.effects.mark_bp) / 10000;
	}
	alien.last_hit_tick = tick;
	alien.regen_accum = 0;
	const DamageRules &rules = config_.damage;
	if (alien.shield_x100 > 0) {
		const int64_t on_shield = damage * shield_mult_bp / 10000;
		if (on_shield < alien.shield_x100) {
			alien.shield_x100 = std::max<int64_t>(0, alien.shield_x100 - std::max(on_shield, rules.min_damage_x100));
			return false;
		}
		const int64_t excess = on_shield - alien.shield_x100;
		alien.shield_x100 = 0;
		damage = excess * 10000 / shield_mult_bp;
		if (damage <= 0) {
			return false;
		}
	}
	const int64_t armor = alien.armor * (10000 - pierce_bp) / 10000;
	const int64_t reduction = std::min(armor * 10000 / (armor + rules.armor_constant), rules.max_reduction_bp);
	alien.hp_x100 -= std::max(damage * (10000 - reduction) / 10000, rules.min_damage_x100);
	alien.dead = alien.hp_x100 <= 0;
	return alien.dead;
}

} // namespace aetd::sim
