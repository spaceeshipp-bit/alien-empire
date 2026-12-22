#include "godot/bindings.h"

#include <algorithm>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include "core/fx.h"

using namespace godot;

namespace aetd {
namespace {

// Copy-initialization: godot-cpp's builtin types have several non-explicit
// constructors a Variant converts to, so a direct cast would be ambiguous.
template <typename T>
T as(const Variant &value) {
	T out = value;
	return out;
}

std::string to_std(const String &text) {
	const CharString utf8 = text.utf8();
	return std::string(utf8.get_data(), size_t(utf8.length()));
}

String to_godot(const std::string &text) {
	return String::utf8(text.c_str(), int64_t(text.size()));
}

std::vector<int64_t> to_vector(const PackedInt64Array &values) {
	std::vector<int64_t> out(size_t(values.size()));
	for (int64_t i = 0; i < values.size(); i++) {
		out[size_t(i)] = values[i];
	}
	return out;
}

PackedInt64Array to_packed(const std::vector<int64_t> &values) {
	PackedInt64Array out;
	out.resize(int64_t(values.size()));
	for (size_t i = 0; i < values.size(); i++) {
		out.set(int64_t(i), values[i]);
	}
	return out;
}

// Reads the plain Dictionaries sim/core/battle.gd builds. A wrong type is a bug
// in that script, so the messages name the field rather than explain it.
struct Reader {
	std::vector<std::string> &errors;

	bool has(const Dictionary &d, const char *key, Variant::Type type, const std::string &where) {
		if (!d.has(key) || d[key].get_type() != type) {
			errors.push_back(where + "." + key + ": missing or of the wrong type");
			return false;
		}
		return true;
	}
	int64_t get_int(const Dictionary &d, const char *key, const std::string &where) {
		return has(d, key, Variant::INT, where) ? as<int64_t>(d[key]) : 0;
	}
	bool get_bool(const Dictionary &d, const char *key, const std::string &where) {
		return has(d, key, Variant::BOOL, where) ? as<bool>(d[key]) : false;
	}
	std::string get_string(const Dictionary &d, const char *key, const std::string &where) {
		return has(d, key, Variant::STRING, where) ? to_std(as<String>(d[key])) : std::string();
	}
	Array get_array(const Dictionary &d, const char *key, const std::string &where) {
		return has(d, key, Variant::ARRAY, where) ? as<Array>(d[key]) : Array();
	}
	PackedInt64Array get_ints(const Dictionary &d, const char *key, const std::string &where) {
		return has(d, key, Variant::PACKED_INT64_ARRAY, where) ? as<PackedInt64Array>(d[key]) : PackedInt64Array();
	}
	Dictionary item(const Array &list, int64_t i, const std::string &where) {
		if (list[i].get_type() != Variant::DICTIONARY) {
			errors.push_back(where + "[" + std::to_string(i) + "]: expected a Dictionary");
			return Dictionary();
		}
		return as<Dictionary>(list[i]);
	}
	void path(sim::LanePath &out, const Dictionary &d, const char *x_key, const char *y_key, const std::string &where) {
		const std::string problem = out.build(to_vector(get_ints(d, x_key, where)), to_vector(get_ints(d, y_key, where)));
		if (!problem.empty()) {
			errors.push_back(where + ": " + problem);
		}
	}
};

const char *OUTCOME_NAMES[] = { "running", "cleared", "timed_out", "lost", "breached", "repelled" };
constexpr int64_t ALIEN_VIEW_STRIDE = 10;
constexpr int64_t UNIT_VIEW_STRIDE = 14;
constexpr int64_t STATUS_VIEW_STRIDE = 4;

sim::Command read_command(Reader &r, const Dictionary &d, const std::string &where) {
	sim::Command c;
	c.tick = r.get_int(d, "tick", where);
	c.kind = r.get_int(d, "kind", where);
	c.tower_index = r.get_int(d, "tower_index", where);
	c.col = r.get_int(d, "col", where);
	c.row = r.get_int(d, "row", where);
	c.rule = r.get_int(d, "rule", where);
	c.unit_index = r.get_int(d, "unit_index", where);
	c.lane_index = r.get_int(d, "lane_index", where);
	return c;
}

Dictionary command_dict(const sim::Command &c) {
	Dictionary d;
	d["tick"] = c.tick;
	d["kind"] = c.kind;
	d["tower_index"] = c.tower_index;
	d["col"] = c.col;
	d["row"] = c.row;
	d["rule"] = c.rule;
	d["unit_index"] = c.unit_index;
	d["lane_index"] = c.lane_index;
	return d;
}

// A Rift level's "rift", which a spec may leave out.
void read_rift_spec(Reader &r, const Dictionary &spec, sim::BattleSpec &s) {
	if (!spec.has("rift")) {
		return;
	}
	const Dictionary d = r.has(spec, "rift", Variant::DICTIONARY, "spec") ? as<Dictionary>(spec["rift"]) : Dictionary();
	sim::RiftSpec rift;
	rift.difficulty_bp = r.get_int(d, "difficulty_bp", "spec.rift");
	rift.tower_bp = to_vector(r.get_ints(d, "tower_bp", "spec.rift"));
	rift.ability.kind = r.get_int(d, "ability_kind", "spec.rift");
	rift.ability.cooldown_ticks = r.get_int(d, "cooldown_ticks", "spec.rift");
	rift.ability.radius_mt = r.get_int(d, "radius_mt", "spec.rift");
	rift.ability.damage_x100 = r.get_int(d, "damage_x100", "spec.rift");
	rift.ability.duration_ticks = r.get_int(d, "duration_ticks", "spec.rift");
	rift.ability.rate_bp = r.get_int(d, "rate_bp", "spec.rift");
	s.rift = rift;
}

// The raid parts of a config: "units" and the rules in "raid", which come together or not at all.
void read_raid_config(Reader &r, const Dictionary &config, sim::BattleConfig &c) {
	if (!config.has("raid")) {
		return;
	}
	const Array units = r.get_array(config, "units", "config");
	for (int64_t i = 0; i < units.size(); i++) {
		const std::string where = "config.units[" + std::to_string(i) + "]";
		const Dictionary d = r.item(units, i, "config.units");
		sim::UnitType u;
		u.hp_x100 = r.get_int(d, "hp_x100", where);
		u.armor = r.get_int(d, "armor", where);
		u.shield_x100 = r.get_int(d, "shield_x100", where);
		u.speed_mtps = r.get_int(d, "speed_mtps", where);
		u.air = r.get_bool(d, "air", where);
		u.class_index = r.get_int(d, "class_index", where);
		u.supply = r.get_int(d, "supply", where);
		u.max_count = r.get_int(d, "max_count", where);
		u.damage_x100 = r.get_int(d, "damage_x100", where);
		u.attacks_per_s_x100 = r.get_int(d, "attacks_per_s_x100", where);
		u.range_mt = r.get_int(d, "range_mt", where);
		u.structure_bp = r.get_int(d, "structure_bp", where);
		u.siege = r.get_bool(d, "siege", where);
		u.aura_radius_mt = r.get_int(d, "aura_radius_mt", where);
		u.aura_shield_x100 = r.get_int(d, "aura_shield_x100", where);
		u.disable_reach_mt = r.get_int(d, "disable_reach_mt", where);
		u.disable_ticks = r.get_int(d, "disable_ticks", where);
		c.units.push_back(u);
	}
	const Dictionary d = r.has(config, "raid", Variant::DICTIONARY, "config") ? as<Dictionary>(config["raid"]) : Dictionary();
	const PackedInt64Array versus = r.get_ints(d, "versus_bp", "config.raid");
	if (versus.size() != int64_t(sim::CLASS_COUNT * sim::CLASS_COUNT)) {
		r.errors.push_back("config.raid.versus_bp: needs a rating for each pair of classes");
	} else {
		for (size_t k = 0; k < sim::CLASS_COUNT * sim::CLASS_COUNT; k++) {
			c.raid.versus_bp[k / sim::CLASS_COUNT][k % sim::CLASS_COUNT] = versus[int64_t(k)];
		}
	}
	c.raid.tower_hp_x100 = to_vector(r.get_ints(d, "tower_hp_x100", "config.raid"));
	c.raid.tower_hp_growth_bp = r.get_int(d, "tower_hp_growth_bp", "config.raid");
	c.raid.wall_hp_x100 = r.get_int(d, "wall_hp_x100", "config.raid");
	c.raid.wall_hold_ticks = r.get_int(d, "wall_hold_ticks", "config.raid");
	c.raid.garrison_interval_ticks = r.get_int(d, "garrison_interval_ticks", "config.raid");
}

// A raid spec's "raid": the base and the army.
void read_raid_spec(Reader &r, const Dictionary &spec, sim::BattleSpec &s) {
	if (!spec.has("raid")) {
		return;
	}
	const Dictionary d = r.has(spec, "raid", Variant::DICTIONARY, "spec") ? as<Dictionary>(spec["raid"]) : Dictionary();
	sim::RaidSpec raid;
	raid.core_col = r.get_int(d, "core_col", "spec.raid");
	raid.core_row = r.get_int(d, "core_row", "spec.raid");
	raid.core_hp_x100 = r.get_int(d, "core_hp_x100", "spec.raid");
	const Array towers = r.get_array(d, "towers", "spec.raid");
	for (int64_t i = 0; i < towers.size(); i++) {
		const std::string where = "spec.raid.towers[" + std::to_string(i) + "]";
		const Dictionary t = r.item(towers, i, "spec.raid.towers");
		raid.towers.push_back({ r.get_int(t, "tower_index", where), r.get_int(t, "col", where), r.get_int(t, "row", where),
				r.get_int(t, "level", where), r.get_int(t, "targeting", where) });
	}
	const PackedInt64Array walls = r.get_ints(d, "walls", "spec.raid");
	if (walls.size() % 2 != 0) {
		r.errors.push_back("spec.raid.walls: needs lane, distance pairs");
	}
	for (int64_t i = 0; i + 1 < walls.size(); i += 2) {
		raid.walls.push_back({ walls[i], walls[i + 1] });
	}
	raid.garrison = to_vector(r.get_ints(d, "garrison", "spec.raid"));
	raid.army = to_vector(r.get_ints(d, "army", "spec.raid"));
	raid.supply_limit = r.get_int(d, "supply_limit", "spec.raid");
	s.raid = raid;
}

} // namespace

// SimNative ------------------------------------------------------------------

void SimNative::_bind_methods() {
	ClassDB::bind_static_method("SimNative", D_METHOD("isqrt", "n"), &SimNative::isqrt);
	ClassDB::bind_static_method("SimNative", D_METHOD("mul32", "a", "b"), &SimNative::mul32);
	ClassDB::bind_integer_constant(get_class_static(), "", "SIM_VERSION", sim::SIM_VERSION);
	ClassDB::bind_integer_constant(get_class_static(), "", "TICK_RATE", sim::TICK_RATE);
	ClassDB::bind_integer_constant(get_class_static(), "", "ALIEN_VIEW_STRIDE", ALIEN_VIEW_STRIDE);
	ClassDB::bind_integer_constant(get_class_static(), "", "SHOT_CHARGE", sim::Battle::SHOT_CHARGE);
}

int64_t SimNative::isqrt(int64_t n) {
	return sim::isqrt(n);
}

int64_t SimNative::mul32(int64_t a, int64_t b) {
	return sim::mul32(uint32_t(a), uint32_t(b));
}

// SimNativeRng ---------------------------------------------------------------

void SimNativeRng::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_seed", "seed"), &SimNativeRng::set_seed);
	ClassDB::bind_method(D_METHOD("next_u32"), &SimNativeRng::next_u32);
	ClassDB::bind_method(D_METHOD("range_int", "lo", "hi"), &SimNativeRng::range_int);
	ClassDB::bind_method(D_METHOD("chance_bp", "bp"), &SimNativeRng::chance_bp);
	ClassDB::bind_method(D_METHOD("get_state"), &SimNativeRng::get_state);
	ClassDB::bind_method(D_METHOD("set_state", "state"), &SimNativeRng::set_state);
}

void SimNativeRng::set_seed(int64_t seed) {
	rng.set_seed(seed);
}

int64_t SimNativeRng::next_u32() {
	return rng.next_u32();
}

int64_t SimNativeRng::range_int(int64_t lo, int64_t hi) {
	return rng.range_int(lo, hi);
}

bool SimNativeRng::chance_bp(int64_t bp) {
	return rng.chance_bp(bp);
}

PackedInt64Array SimNativeRng::get_state() const {
	const auto words = rng.state();
	return to_packed({ words[0], words[1], words[2], words[3] });
}

void SimNativeRng::set_state(const PackedInt64Array &state) {
	ERR_FAIL_COND_MSG(state.size() != 4, "SimNativeRng.set_state needs 4 words");
	rng.set_state({ uint32_t(state[0]), uint32_t(state[1]), uint32_t(state[2]), uint32_t(state[3]) });
}

// SimNativeHasher ------------------------------------------------------------

void SimNativeHasher::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_int", "value"), &SimNativeHasher::add_int);
	ClassDB::bind_method(D_METHOD("add_ints", "values"), &SimNativeHasher::add_ints);
	ClassDB::bind_method(D_METHOD("add_string", "text"), &SimNativeHasher::add_string);
	ClassDB::bind_method(D_METHOD("finish_hex"), &SimNativeHasher::finish_hex);
}

void SimNativeHasher::add_int(int64_t value) {
	hasher.add_int(value);
}

void SimNativeHasher::add_ints(const PackedInt64Array &values) {
	for (int64_t i = 0; i < values.size(); i++) {
		hasher.add_int(values[i]);
	}
}

void SimNativeHasher::add_string(const String &text) {
	hasher.add_string(to_std(text));
}

String SimNativeHasher::finish_hex() const {
	return to_godot(hasher.finish_hex());
}

// SimNativeLanePath ----------------------------------------------------------

void SimNativeLanePath::_bind_methods() {
	ClassDB::bind_method(D_METHOD("build", "px", "py"), &SimNativeLanePath::build);
	ClassDB::bind_method(D_METHOD("position_at", "distance"), &SimNativeLanePath::position_at);
	ClassDB::bind_method(D_METHOD("get_length"), &SimNativeLanePath::get_length);
	ClassDB::bind_method(D_METHOD("get_xs"), &SimNativeLanePath::get_xs);
	ClassDB::bind_method(D_METHOD("get_ys"), &SimNativeLanePath::get_ys);
	ClassDB::bind_method(D_METHOD("get_starts"), &SimNativeLanePath::get_starts);
}

String SimNativeLanePath::build(const PackedInt64Array &px, const PackedInt64Array &py) {
	const std::string problem = path.build(to_vector(px), to_vector(py));
	built = problem.empty();
	return to_godot(problem);
}

Vector2i SimNativeLanePath::position_at(int64_t distance) const {
	ERR_FAIL_COND_V_MSG(!built, Vector2i(), "SimNativeLanePath.position_at before a successful build");
	const sim::Point p = path.position_at(distance);
	return Vector2i(int32_t(p.x), int32_t(p.y));
}

int64_t SimNativeLanePath::get_length() const {
	return path.length;
}

PackedInt64Array SimNativeLanePath::get_xs() const {
	return to_packed(path.xs);
}

PackedInt64Array SimNativeLanePath::get_ys() const {
	return to_packed(path.ys);
}

PackedInt64Array SimNativeLanePath::get_starts() const {
	return to_packed(path.starts);
}

// SimNativeBattle ------------------------------------------------------------

void SimNativeBattle::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "config", "spec"), &SimNativeBattle::setup);
	ClassDB::bind_method(D_METHOD("queue_command", "command"), &SimNativeBattle::queue_command);
	ClassDB::bind_method(D_METHOD("advance"), &SimNativeBattle::advance);
	ClassDB::bind_method(D_METHOD("run"), &SimNativeBattle::run);
	ClassDB::bind_method(D_METHOD("result"), &SimNativeBattle::result);
	ClassDB::bind_method(D_METHOD("state_hash"), &SimNativeBattle::state_hash);
	ClassDB::bind_method(D_METHOD("get_tick"), &SimNativeBattle::get_tick);
	ClassDB::bind_method(D_METHOD("get_outcome"), &SimNativeBattle::get_outcome);
	ClassDB::bind_method(D_METHOD("get_spawned_count"), &SimNativeBattle::get_spawned_count);
	ClassDB::bind_method(D_METHOD("get_leaked_count"), &SimNativeBattle::get_leaked_count);
	ClassDB::bind_method(D_METHOD("get_leaked_lives"), &SimNativeBattle::get_leaked_lives);
	ClassDB::bind_method(D_METHOD("get_entity_updates"), &SimNativeBattle::get_entity_updates);
	ClassDB::bind_method(D_METHOD("get_checkpoints"), &SimNativeBattle::get_checkpoints);
	ClassDB::bind_method(D_METHOD("get_errors"), &SimNativeBattle::get_errors);
	ClassDB::bind_method(D_METHOD("get_aliens"), &SimNativeBattle::get_aliens);
	ClassDB::bind_method(D_METHOD("get_lives"), &SimNativeBattle::get_lives);
	ClassDB::bind_method(D_METHOD("get_credits_x100"), &SimNativeBattle::get_credits_x100);
	ClassDB::bind_method(D_METHOD("get_kills"), &SimNativeBattle::get_kills);
	ClassDB::bind_method(D_METHOD("get_refused_commands"), &SimNativeBattle::get_refused_commands);
	ClassDB::bind_method(D_METHOD("get_ability_ready_tick"), &SimNativeBattle::get_ability_ready_tick);
	ClassDB::bind_method(D_METHOD("get_rally_until"), &SimNativeBattle::get_rally_until);
	ClassDB::bind_method(D_METHOD("get_wave_starts"), &SimNativeBattle::get_wave_starts);
	ClassDB::bind_method(D_METHOD("get_towers"), &SimNativeBattle::get_towers);
	ClassDB::bind_method(D_METHOD("get_alien_view"), &SimNativeBattle::get_alien_view);
	ClassDB::bind_method(D_METHOD("get_status_view"), &SimNativeBattle::get_status_view);
	ClassDB::bind_method(D_METHOD("get_unit_view"), &SimNativeBattle::get_unit_view);
	ClassDB::bind_method(D_METHOD("get_walls"), &SimNativeBattle::get_walls);
	ClassDB::bind_method(D_METHOD("get_army_left"), &SimNativeBattle::get_army_left);
	ClassDB::bind_method(D_METHOD("get_core_hp_x100"), &SimNativeBattle::get_core_hp_x100);
	ClassDB::bind_method(D_METHOD("get_garrison_lost"), &SimNativeBattle::get_garrison_lost);
	ClassDB::bind_method(D_METHOD("get_garrison_waiting"), &SimNativeBattle::get_garrison_waiting);
	ClassDB::bind_method(D_METHOD("get_events"), &SimNativeBattle::get_events);
	ClassDB::bind_method(D_METHOD("upgrade_cost_x100", "type_index", "level"), &SimNativeBattle::upgrade_cost_x100);
	ClassDB::bind_method(D_METHOD("get_commands"), &SimNativeBattle::get_commands);
}

bool SimNativeBattle::setup(const Dictionary &config, const Dictionary &spec) {
	std::vector<std::string> errors;
	Reader r{ errors };
	sim::BattleConfig c;
	c.config_hash = r.get_string(config, "config_hash", "config");
	c.config_version = r.get_int(config, "config_version", "config");
	const Array enemies = r.get_array(config, "enemies", "config");
	for (int64_t i = 0; i < enemies.size(); i++) {
		const std::string where = "config.enemies[" + std::to_string(i) + "]";
		const Dictionary d = r.item(enemies, i, "config.enemies");
		sim::EnemyType e;
		e.hp_x100 = r.get_int(d, "hp_x100", where);
		e.armor = r.get_int(d, "armor", where);
		e.shield_x100 = r.get_int(d, "shield_x100", where);
		e.speed_mtps = r.get_int(d, "speed_mtps", where);
		e.air = r.get_bool(d, "air", where);
		e.leak_lives = r.get_int(d, "leak_lives", where);
		e.class_index = r.get_int(d, "class_index", where);
		e.kill_credits_x100 = r.get_int(d, "kill_credits_x100", where);
		e.release_index = r.get_int(d, "release_index", where);
		e.release_count = r.get_int(d, "release_count", where);
		e.supported = r.get_bool(d, "supported", where);
		c.enemies.push_back(e);
	}
	const Array towers = r.get_array(config, "towers", "config");
	for (int64_t i = 0; i < towers.size(); i++) {
		const std::string where = "config.towers[" + std::to_string(i) + "]";
		const Dictionary d = r.item(towers, i, "config.towers");
		sim::TowerType t;
		t.cost_credits = r.get_int(d, "cost_credits", where);
		t.damage_x100 = r.get_int(d, "damage_x100", where);
		t.shots_per_s_x100 = r.get_int(d, "shots_per_s_x100", where);
		t.range_mt = r.get_int(d, "range_mt", where);
		t.splash_mt = r.get_int(d, "splash_mt", where);
		t.shield_mult_bp = r.get_int(d, "shield_mult_bp", where);
		t.pierce_bp = r.get_int(d, "pierce_bp", where);
		const PackedInt64Array ratings = r.get_ints(d, "rating_bp", where);
		if (ratings.size() != int64_t(sim::CLASS_COUNT)) {
			errors.push_back(where + ".rating_bp: needs one rating per class");
		} else {
			for (size_t k = 0; k < sim::CLASS_COUNT; k++) {
				t.rating_bp[k] = ratings[int64_t(k)];
			}
		}
		t.unrevealed_bp = r.get_int(d, "unrevealed_bp", where);
		t.supported = r.get_bool(d, "supported", where);
		t.targeting = r.get_int(d, "targeting", where);
		t.slow_bp = r.get_int(d, "slow_bp", where);
		t.slow_ticks = r.get_int(d, "slow_ticks", where);
		t.reveals = r.get_bool(d, "reveals", where);
		t.marks = r.get_bool(d, "marks", where);
		c.towers.push_back(t);
	}
	const Dictionary up = r.has(config, "upgrades", Variant::DICTIONARY, "config") ? as<Dictionary>(config["upgrades"]) : Dictionary();
	c.upgrades.max_level = r.get_int(up, "max_level", "config.upgrades");
	c.upgrades.first_upgrade_cost_bp = r.get_int(up, "first_upgrade_cost_bp", "config.upgrades");
	c.upgrades.cost_growth_bp = r.get_int(up, "cost_growth_bp", "config.upgrades");
	c.upgrades.damage_growth_bp = r.get_int(up, "damage_growth_bp", "config.upgrades");
	c.upgrades.range_step_bp = r.get_int(up, "range_step_bp", "config.upgrades");
	c.upgrades.sell_refund_bp = r.get_int(up, "sell_refund_bp", "config.upgrades");
	c.damage.armor_constant = r.get_int(config, "armor_constant", "config");
	c.damage.max_reduction_bp = r.get_int(config, "max_reduction_bp", "config");
	c.damage.min_damage_x100 = r.get_int(config, "min_damage_x100", "config");
	c.effects.slow_max_bp = r.get_int(config, "slow_max_bp", "config");
	c.effects.reveal_ticks = r.get_int(config, "reveal_ticks", "config");
	c.effects.mark_bp = r.get_int(config, "mark_bp", "config");
	c.regen_per_second_x100 = r.get_int(config, "regen_per_second_x100", "config");
	c.regen_delay_ticks = r.get_int(config, "regen_delay_ticks", "config");
	c.retarget_ticks = r.get_int(config, "retarget_ticks", "config");
	read_raid_config(r, config, c);
	sim::BattleSpec s;
	read_raid_spec(r, spec, s);
	read_rift_spec(r, spec, s);
	s.battle_id = r.get_string(spec, "battle_id", "spec");
	s.seed = r.get_int(spec, "seed", "spec");
	s.max_ticks = r.get_int(spec, "max_ticks", "spec");
	s.lives = r.get_int(spec, "lives", "spec");
	s.credits = r.get_int(spec, "credits", "spec");
	s.wave_starts = to_vector(r.get_ints(spec, "wave_starts", "spec"));
	s.call_credits_per_s = r.get_int(spec, "call_credits_per_s", "spec");
	s.call_credits_max = r.get_int(spec, "call_credits_max", "spec");
	s.clean_wave_credits = r.get_int(spec, "clean_wave_credits", "spec");
	s.tower_set = to_vector(r.get_ints(spec, "tower_set", "spec"));
	const PackedInt64Array tiles = r.get_ints(spec, "build_tiles", "spec");
	if (tiles.size() % 2 != 0) {
		errors.push_back("spec.build_tiles: needs column, row pairs");
	}
	for (int64_t i = 0; i + 1 < tiles.size(); i += 2) {
		s.build_tiles.push_back({ tiles[i], tiles[i + 1] });
	}
	const Array lanes = r.get_array(spec, "lanes", "spec");
	for (int64_t i = 0; i < lanes.size(); i++) {
		const std::string where = "spec.lanes[" + std::to_string(i) + "]";
		const Dictionary d = r.item(lanes, i, "spec.lanes");
		sim::LaneSpec lane;
		r.path(lane.ground, d, "ground_x", "ground_y", where + ".ground");
		if (r.has(d, "air_x", Variant::PACKED_INT64_ARRAY, where) && as<PackedInt64Array>(d["air_x"]).size() > 0) {
			sim::LanePath air;
			r.path(air, d, "air_x", "air_y", where + ".air");
			lane.air = air;
		}
		s.lanes.push_back(lane);
	}
	const Array groups = r.get_array(spec, "groups", "spec");
	for (int64_t i = 0; i < groups.size(); i++) {
		const std::string where = "spec.groups[" + std::to_string(i) + "]";
		const Dictionary d = r.item(groups, i, "spec.groups");
		sim::SpawnGroup g;
		g.enemy_index = r.get_int(d, "enemy_index", where);
		g.lane_index = r.get_int(d, "lane_index", where);
		g.count = r.get_int(d, "count", where);
		g.first_tick = r.get_int(d, "first_tick", where);
		g.interval_ticks = r.get_int(d, "interval_ticks", where);
		g.jitter_ticks = r.get_int(d, "jitter_ticks", where);
		g.hp_bp = r.get_int(d, "hp_bp", where);
		g.credits_bp = r.get_int(d, "credits_bp", where);
		g.wave_index = r.get_int(d, "wave_index", where);
		s.groups.push_back(g);
	}
	const Array commands = r.get_array(spec, "commands", "spec");
	for (int64_t i = 0; i < commands.size(); i++) {
		s.commands.push_back(read_command(r, r.item(commands, i, "spec.commands"), "spec.commands[" + std::to_string(i) + "]"));
	}
	if (!errors.empty()) {
		battle.reset();
		battle.errors = errors;
		ready = false;
		return false;
	}
	ready = battle.setup(std::move(c), std::move(s));
	return ready;
}

String SimNativeBattle::queue_command(const Dictionary &command) {
	std::vector<std::string> errors;
	Reader r{ errors };
	const sim::Command c = read_command(r, command, "command");
	if (!errors.empty()) {
		return to_godot(errors.front());
	}
	return to_godot(battle.queue_command(c));
}

void SimNativeBattle::advance() {
	battle.advance();
}

Dictionary SimNativeBattle::run() {
	battle.run();
	return result();
}

Dictionary SimNativeBattle::result() const {
	Dictionary d;
	ERR_FAIL_COND_V_MSG(!ready, d, "SimNativeBattle.result before a successful setup");
	d["battle_id"] = to_godot(battle.spec().battle_id);
	d["sim_version"] = sim::SIM_VERSION;
	d["config_version"] = battle.config().config_version;
	d["config_hash"] = to_godot(battle.config().config_hash);
	d["outcome"] = String(OUTCOME_NAMES[battle.outcome]);
	d["ticks"] = battle.tick;
	d["spawned"] = battle.spawned_count;
	d["leaked"] = battle.leaked_count;
	d["leaked_lives"] = battle.leaked_lives;
	d["lives"] = battle.lives;
	d["credits_x100"] = battle.credits_x100;
	d["kills"] = battle.kills;
	d["refused"] = battle.refused_commands;
	d["final_hash"] = state_hash();
	Array checkpoints;
	for (const std::string &c : battle.checkpoints) {
		checkpoints.push_back(to_godot(c));
	}
	d["checkpoints"] = checkpoints;
	d["entity_updates"] = battle.entity_updates;
	if (battle.spec().raid) {
		int64_t towers_down = 0;
		for (const sim::Tower &t : battle.towers) {
			towers_down += t.down ? 1 : 0;
		}
		int64_t attackers_left = int64_t(battle.aliens.size());
		for (int64_t n : battle.army_left) {
			attackers_left += n;
		}
		d["attacker_won"] = battle.outcome == sim::BREACHED;
		d["core_hp_x100"] = battle.core_hp_x100;
		d["garrison_lost"] = battle.garrison_lost;
		d["towers_down"] = towers_down;
		d["attackers_left"] = attackers_left;
	}
	return d;
}

String SimNativeBattle::state_hash() const {
	ERR_FAIL_COND_V_MSG(!ready, String(), "SimNativeBattle.state_hash before a successful setup");
	return to_godot(battle.state_hash());
}

PackedStringArray SimNativeBattle::get_checkpoints() const {
	PackedStringArray out;
	for (const std::string &c : battle.checkpoints) {
		out.push_back(to_godot(c));
	}
	return out;
}

PackedStringArray SimNativeBattle::get_errors() const {
	PackedStringArray out;
	for (const std::string &e : battle.errors) {
		out.push_back(to_godot(e));
	}
	return out;
}

// A cloaked alien revealed in the tick that just ran, as Alien::marked is.
bool SimNativeBattle::was_revealed(const sim::Alien &a) const {
	return a.class_index == sim::CLOAKED && a.revealed_until >= battle.tick - 1;
}

// The share of its speed it loses on its next move: all of it while an EMP Pulse holds it.
int64_t SimNativeBattle::shown_slow(const sim::Alien &a) const {
	return battle.held(a, battle.tick) ? 10000 : a.slow_bp;
}

Array SimNativeBattle::get_aliens() const {
	Array out;
	for (const sim::Alien &a : battle.aliens) {
		const sim::Point pos = a.path->position_at(a.distance_mt);
		Dictionary d;
		d["id"] = a.id;
		d["type_index"] = a.type_index;
		d["lane_index"] = a.lane_index;
		d["air"] = a.air;
		d["distance_mt"] = a.distance_mt;
		d["move_accum"] = a.move_accum;
		d["hp_x100"] = a.hp_x100;
		d["shield_x100"] = a.shield_x100;
		d["x"] = pos.x;
		d["y"] = pos.y;
		d["class_index"] = a.class_index;
		d["max_hp_x100"] = a.max_hp_x100;
		d["max_shield_x100"] = a.max_shield_x100;
		d["kill_credits_x100"] = a.kill_credits_x100;
		d["slow_bp"] = shown_slow(a);
		d["revealed"] = was_revealed(a);
		d["marked"] = a.marked;
		out.push_back(d);
	}
	return out;
}

Array SimNativeBattle::get_towers() const {
	Array out;
	for (const sim::Tower &t : battle.towers) {
		Dictionary d;
		d["id"] = t.id;
		d["type_index"] = t.type_index;
		d["level"] = t.level;
		d["col"] = t.col;
		d["row"] = t.row;
		d["x"] = t.x;
		d["y"] = t.y;
		d["charge"] = t.charge;
		d["target_id"] = t.target_id;
		d["damage_x100"] = t.damage_x100;
		d["range_mt"] = t.range_mt;
		d["spent_x100"] = t.spent_x100;
		d["targeting"] = t.targeting;
		d["hp_x100"] = t.hp_x100;
		d["max_hp_x100"] = t.max_hp_x100;
		d["down"] = t.down;
		d["disabled"] = !t.down && t.disabled_until >= battle.tick;
		d["refund_x100"] = battle.refund_x100(t);
		d["upgrade_cost_x100"] =
				t.level < battle.config().upgrades.max_level ? battle.upgrade_cost_x100(t.type_index, t.level) : int64_t(-1);
		out.push_back(d);
	}
	return out;
}

PackedInt64Array SimNativeBattle::get_alien_view() const {
	PackedInt64Array out;
	out.resize(int64_t(battle.aliens.size()) * ALIEN_VIEW_STRIDE);
	int64_t *w = out.ptrw();
	for (const sim::Alien &a : battle.aliens) {
		*w++ = a.id;
		*w++ = a.type_index;
		*w++ = a.class_index;
		*w++ = a.air ? 1 : 0;
		*w++ = a.x;
		*w++ = a.y;
		*w++ = a.hp_x100;
		*w++ = a.max_hp_x100;
		*w++ = a.shield_x100;
		*w++ = a.max_shield_x100;
	}
	return out;
}

PackedInt64Array SimNativeBattle::get_status_view() const {
	PackedInt64Array out;
	out.resize(int64_t(battle.aliens.size()) * STATUS_VIEW_STRIDE);
	int64_t *w = out.ptrw();
	for (const sim::Alien &a : battle.aliens) {
		*w++ = a.id;
		*w++ = shown_slow(a);
		*w++ = was_revealed(a) ? 1 : 0;
		*w++ = a.marked ? 1 : 0;
	}
	return out;
}

PackedInt64Array SimNativeBattle::get_unit_view() const {
	PackedInt64Array out;
	if (!battle.spec().raid) {
		return out;
	}
	out.resize(int64_t(battle.aliens.size() + battle.garrison.size()) * UNIT_VIEW_STRIDE);
	int64_t *w = out.ptrw();
	for (const std::vector<sim::Alien> *side : { &battle.aliens, &battle.garrison }) {
		for (const sim::Alien &a : *side) {
			*w++ = a.id;
			*w++ = side == &battle.garrison ? 1 : 0;
			*w++ = a.type_index;
			*w++ = a.class_index;
			*w++ = a.air ? 1 : 0;
			*w++ = a.x;
			*w++ = a.y;
			*w++ = a.hp_x100;
			*w++ = a.max_hp_x100;
			*w++ = a.shield_x100;
			*w++ = a.max_shield_x100;
			*w++ = a.slow_bp;
			*w++ = a.unit.hold_ticks > 0 ? 1 : 0;
			*w++ = a.unit.target_kind;
		}
	}
	return out;
}

Array SimNativeBattle::get_walls() const {
	Array out;
	for (const sim::Wall &wall : battle.walls) {
		Dictionary d;
		d["lane_index"] = wall.lane_index;
		d["at_mt"] = wall.at_mt;
		d["x"] = wall.x;
		d["y"] = wall.y;
		d["hp_x100"] = wall.hp_x100;
		d["max_hp_x100"] = battle.config().raid.wall_hp_x100;
		d["down"] = wall.down;
		out.push_back(d);
	}
	return out;
}

int64_t SimNativeBattle::get_garrison_waiting() const {
	return battle.spec().raid ? battle.garrison_waiting() : 0;
}

PackedInt64Array SimNativeBattle::get_army_left() const {
	return to_packed(battle.army_left);
}

PackedInt64Array SimNativeBattle::get_wave_starts() const {
	return to_packed(battle.wave_starts);
}

PackedInt64Array SimNativeBattle::get_events() const {
	PackedInt64Array out;
	out.resize(int64_t(battle.events.size()) * 5);
	int64_t *w = out.ptrw();
	for (const sim::Event &e : battle.events) {
		*w++ = e.kind;
		*w++ = e.a;
		*w++ = e.b;
		*w++ = e.x;
		*w++ = e.y;
	}
	return out;
}

int64_t SimNativeBattle::upgrade_cost_x100(int64_t type_index, int64_t level) const {
	ERR_FAIL_COND_V_MSG(!ready || type_index < 0 || type_index >= int64_t(battle.config().towers.size()), -1,
			"SimNativeBattle.upgrade_cost_x100: no such tower type");
	return battle.upgrade_cost_x100(type_index, std::clamp<int64_t>(level, 1, battle.config().upgrades.max_level));
}

Array SimNativeBattle::get_commands() const {
	Array out;
	for (const sim::Command &c : battle.spec().commands) {
		out.push_back(command_dict(c));
	}
	return out;
}

} // namespace aetd
