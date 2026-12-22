// One deterministic battle: aliens spawn from the waves and walk their lanes,
// field towers bought with credits shoot them, slow them, reveal and mark them,
// and leaks cost lives (D-034, D-036, D-041).
//
// Determinism rules (docs/BUILD_PROMPT.md, Combat simulation):
// - a fixed 20 ticks per second, integer math only, the battle's own SimRng only
// - entities update in ascending id order, and ids are handed out in spawn or
//   placement order; every targeting tie goes to the lower id
// - no engine physics, navigation, timers or random functions
//
// A battle is a PvE stage or, when its spec has a raid, a raid on a saved base
// (D-045): attacking units take the aliens' place, a garrison meets them, and
// both sides' units shoot. The raid's own rules are in raid.cpp.
//
// Inputs arrive already validated by the GDScript loaders (sim_config.gd,
// battle_spec.gd); setup() re-checks what could otherwise crash or overflow.
// tools/reference/sim_model.py and raid_model.py state the same rules a second way.
#pragma once

#include <array>
#include <cstdint>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "core/lane_path.h"
#include "core/state_hasher.h"
#include "core/sim_rng.h"

namespace aetd::sim {

// How a tower picks among the aliens it can hit (D-034, D-036, D-041).
enum Targeting : int64_t { TARGET_FIRST = 0, TARGET_STRONGEST = 1, TARGET_WEAKEST = 2, TARGET_FASTEST = 3 };

// The six classes, in config/schema/common.schema.json's order.
enum EnemyClass : int64_t { SWARM = 0, ARMORED = 1, SHIELDED = 2, AIR = 3, CLOAKED = 4, TITAN = 5 };
inline constexpr size_t CLASS_COUNT = 6;

struct EnemyType {
	int64_t hp_x100 = 0;
	int64_t armor = 0;
	int64_t shield_x100 = 0;
	int64_t speed_mtps = 0;
	bool air = false;
	int64_t leak_lives = 0;
	int64_t class_index = SWARM;
	int64_t kill_credits_x100 = 0;
	// spawn_on_death: killed by a tower, it releases release_count aliens of
	// type release_index where it fell. -1 for none.
	int64_t release_index = -1;
	int64_t release_count = 0;
	// False when it has an ability this sim version doesn't run; setup refuses
	// a battle that would spawn it.
	bool supported = true;
};

// A tower type as the battle needs it: config lookups (counter ratings, the
// shield multiplier for its damage type) already resolved by sim/core/battle.gd.
struct TowerType {
	int64_t cost_credits = 0;
	int64_t damage_x100 = 0;
	int64_t shots_per_s_x100 = 0;
	int64_t range_mt = 0;
	int64_t splash_mt = 0;
	int64_t shield_mult_bp = 10000;
	int64_t pierce_bp = 0;
	// Counter rating against each class; 0 means it can't hit that class.
	std::array<int64_t, CLASS_COUNT> rating_bp{};
	// Damage share against a cloaked alien nothing reveals; 0 means it can't target one.
	int64_t unrevealed_bp = 0;
	// The rule a tower of this type starts with; a retarget command changes it.
	int64_t targeting = TARGET_FIRST;
	// slow: every alien it hits loses this share of its speed for slow_ticks
	// moves. Both 0 for a tower that doesn't slow.
	int64_t slow_bp = 0;
	int64_t slow_ticks = 0;
	// reveal and mark: what it does to the aliens in its range every tick.
	bool reveals = false;
	bool marks = false;
	// False when it has an ability this sim version doesn't run.
	bool supported = true;
};

struct FieldUpgrades {
	int64_t max_level = 1;
	int64_t first_upgrade_cost_bp = 0;
	int64_t cost_growth_bp = 0;
	int64_t damage_growth_bp = 0;
	int64_t range_step_bp = 0;
	int64_t sell_refund_bp = 0;
};

struct DamageRules {
	int64_t armor_constant = 100;
	int64_t max_reduction_bp = 0;
	int64_t min_damage_x100 = 0;
};

struct EffectRules {
	// The slows on one alien add up to at most this.
	int64_t slow_max_bp = 0;
	// How long a cloaked alien stays revealed after its last tick in range.
	int64_t reveal_ticks = 0;
	// Extra damage a marked alien takes.
	int64_t mark_bp = 0;
};

// A raid unit, with its PvP multipliers already applied to the alien it's based on.
struct UnitType {
	int64_t hp_x100 = 0;
	int64_t armor = 0;
	int64_t shield_x100 = 0;
	int64_t speed_mtps = 0;
	bool air = false;
	int64_t class_index = SWARM;
	int64_t supply = 1;
	// At most this many in one army; 0 for no limit but supply.
	int64_t max_count = 0;
	int64_t damage_x100 = 0;
	int64_t attacks_per_s_x100 = 0;
	int64_t range_mt = 0;
	// Its damage to towers and walls, as a share of its damage.
	int64_t structure_bp = 10000;
	// Goes for towers, walls and the Core before units, and stands until they fall.
	bool siege = false;
	// Aegis: the shield it lends every ally within the radius. 0 for none.
	int64_t aura_radius_mt = 0;
	int64_t aura_shield_x100 = 0;
	// Ghost: once, it turns off a tower within reach for this long. 0 for none.
	int64_t disable_reach_mt = 0;
	int64_t disable_ticks = 0;
};

struct RaidRules {
	// Damage of a unit of the row's class to one of the column's.
	std::array<std::array<int64_t, CLASS_COUNT>, CLASS_COUNT> versus_bp{};
	// Each tower type's HP at level 1, and its growth per level above that.
	std::vector<int64_t> tower_hp_x100;
	int64_t tower_hp_growth_bp = 10000;
	int64_t wall_hp_x100 = 1;
	// A wall holds each ground attacker this long, or until it falls.
	int64_t wall_hold_ticks = 0;
	// Time between two garrison units leaving the Core.
	int64_t garrison_interval_ticks = 1;
};

struct BattleConfig {
	std::string config_hash;
	int64_t config_version = 0;
	// In index order: the position of each id in sorted id order.
	std::vector<EnemyType> enemies;
	std::vector<TowerType> towers;
	FieldUpgrades upgrades;
	DamageRules damage;
	EffectRules effects;
	std::vector<UnitType> units;
	RaidRules raid;
	int64_t regen_per_second_x100 = 0;
	int64_t regen_delay_ticks = 0;
	int64_t retarget_ticks = 1;
};

struct LaneSpec {
	LanePath ground;
	std::optional<LanePath> air;
};

struct SpawnGroup {
	int64_t enemy_index = 0;
	int64_t lane_index = 0;
	int64_t count = 0;
	int64_t first_tick = 0;
	int64_t interval_ticks = 0;
	int64_t jitter_ticks = 0;
	// The wave's scaling of HP and kill credits.
	int64_t hp_bp = 10000;
	int64_t credits_bp = 10000;
	// Which wave it belongs to (an index into BattleSpec::wave_starts).
	int64_t wave_index = 0;
};

// CALL_WAVE brings the next wave in now, for a bonus (D-036). RETARGET sets a
// placed tower's targeting rule (D-041). DEPLOY sends one unit of the army down a
// lane; it's the only command of a raid, and only a raid's (D-045).
// USE_ABILITY has the commander use their ability, centered on a tile; only a
// Rift battle with an ability takes it.
enum CommandKind : int64_t { PLACE = 1, UPGRADE = 2, SELL = 3, CALL_WAVE = 4, RETARGET = 5, DEPLOY = 6, USE_ABILITY = 7 };

struct Command {
	int64_t tick = 0;
	int64_t kind = PLACE;
	// The tower type to place, or -1 for the other kinds.
	int64_t tower_index = -1;
	int64_t col = 0;
	int64_t row = 0;
	// The Targeting a retarget sets, or -1 for the other kinds.
	int64_t rule = -1;
	// The unit type and lane of a deploy, or -1 for the other kinds.
	int64_t unit_index = -1;
	int64_t lane_index = -1;
};

struct BuildTile {
	int64_t col = 0;
	int64_t row = 0;
};

struct BaseTower {
	int64_t tower_index = 0;
	int64_t col = 0;
	int64_t row = 0;
	int64_t level = 1;
	int64_t targeting = TARGET_FIRST;
};

struct WallSpec {
	int64_t lane_index = 0;
	// Where it stands on the lane's ground path.
	int64_t at_mt = 0;
};

// A commander's ability in a Rift battle.
// - ORBITAL_STRIKE: every alien within radius_mt of the center takes one hit.
// - EMP_PULSE: every alien within radius_mt loses its shield and stands still for duration_ticks.
// - RALLY: every tower charges rate_bp faster for duration_ticks. It has no center.
enum AbilityKind : int64_t { NO_ABILITY = 0, ORBITAL_STRIKE = 1, EMP_PULSE = 2, RALLY = 3 };

struct AbilitySpec {
	int64_t kind = NO_ABILITY;
	// It's ready when the battle starts, and again this long after each use.
	int64_t cooldown_ticks = 1;
	int64_t radius_mt = 0;
	int64_t damage_x100 = 0;
	int64_t duration_ticks = 0;
	int64_t rate_bp = 0;
};

// A Rift level: how strong its aliens are, and what the commander brings.
struct RiftSpec {
	// Scales every alien's HP and shield, after its wave's scaling.
	int64_t difficulty_bp = 10000;
	// Each tower type's damage at every level, by type index: 10000 leaves it as it is.
	std::vector<int64_t> tower_bp;
	AbilitySpec ability;
};

// A raid: the defender's saved base and the attacker's army.
struct RaidSpec {
	int64_t core_col = 0;
	int64_t core_row = 0;
	int64_t core_hp_x100 = 1;
	std::vector<BaseTower> towers;
	std::vector<WallSpec> walls;
	// Unit type indices, in the order they leave the Core.
	std::vector<int64_t> garrison;
	// How many of each unit type the attacker brings, by type index.
	std::vector<int64_t> army;
	int64_t supply_limit = 0;
};

struct BattleSpec {
	std::string battle_id;
	int64_t seed = 0;
	int64_t max_ticks = 0;
	int64_t lives = 1;
	int64_t credits = 0;
	// Tower type indices the player may build in this battle.
	std::vector<int64_t> tower_set;
	std::vector<BuildTile> build_tiles;
	std::vector<LaneSpec> lanes;
	std::vector<SpawnGroup> groups;
	std::vector<Command> commands;
	// Each wave's start tick; every group belongs to one and starts no earlier.
	std::vector<int64_t> wave_starts;
	// Calling a wave early pays this many credits a second it skips, up to the max.
	int64_t call_credits_per_s = 0;
	int64_t call_credits_max = 0;
	// A wave whose every alien dies without a leak pays this.
	int64_t clean_wave_credits = 0;
	// Set for a raid, which has lanes and commands but no waves, credits or build tiles.
	std::optional<RaidSpec> raid;
	// Set for a Rift level; never together with a raid.
	std::optional<RiftSpec> rift;
};

// What a raid unit is shooting at.
enum TargetKind : int64_t { NO_TARGET = 0, UNIT_TARGET = 1, TOWER_TARGET = 2, WALL_TARGET = 3, CORE_TARGET = 4 };

// What only a raid's units need, on top of Alien (D-045).
struct UnitState {
	int64_t charge = 0;
	int64_t target_kind = NO_TARGET;
	// A unit or tower id, or a wall's index; 0 for the Core and for no target.
	int64_t target_id = 0;
	int64_t next_pick_tick = 0;
	// The next wall on its lane that can hold it (an index into that lane's
	// walls), and how many more moves the last one holds it for.
	int64_t next_wall = 0;
	int64_t hold_ticks = 0;
	// The shield an Aegis lends it now, and whether it ever got one.
	int64_t aura_shield_x100 = 0;
	bool aura_used = false;
	bool disable_used = false;
};

// One tower's slow on an alien.
struct Slow {
	int64_t tower_id = 0;
	int64_t bp = 0;
	// The last tick whose move it slows.
	int64_t last_tick = 0;
};

// An alien, or in a raid a unit of either side. A garrison unit's distance is
// counted from the lane's entrance too, so it starts at the end of its path.
struct Alien {
	int64_t id = 0;
	// An index into the config's enemies, or its units in a raid.
	int64_t type_index = 0;
	int64_t lane_index = 0;
	int64_t class_index = SWARM;
	bool air = false;
	const LanePath *path = nullptr;
	int64_t distance_mt = 0;
	// Movement carried over between ticks, in mt x TICK_RATE x 10000, so any
	// speed under any slow still covers the exact distance over time.
	int64_t move_accum = 0;
	int64_t speed_mtps = 0;
	int64_t hp_x100 = 0;
	int64_t max_hp_x100 = 0;  // from the type and hp_bp, both hashed; Strongest targeting reads it (D-036)
	int64_t shield_x100 = 0;
	int64_t max_shield_x100 = 0;
	int64_t regen_accum = 0;
	int64_t last_hit_tick = 0;
	int64_t leak_lives = 0;
	int64_t kill_credits_x100 = 0;
	// Its wave's scaling, which aliens it releases inherit.
	int64_t hp_bp = 10000;
	int64_t credits_bp = 10000;
	int64_t wave_index = 0;
	// Where distance_mt puts it on its path, refreshed after every move.
	int64_t x = 0;
	int64_t y = 0;
	// The slows on it, one per tower, by tower id: only those that will slow
	// its next move. slow_bp is their capped total.
	std::vector<Slow> slows;
	int64_t slow_bp = 0;
	// A cloaked alien is revealed through this tick; -1 if nothing ever revealed it.
	int64_t revealed_until = -1;
	// In range of a marking tower this tick.
	bool marked = false;
	// An EMP Pulse holds it still on every tick before this one.
	int64_t held_until = 0;
	int64_t armor = 0;
	bool leaked = false;
	bool dead = false;
	UnitState unit;
};

struct Tower {
	int64_t id = 0;
	int64_t type_index = 0;
	int64_t level = 1;
	int64_t col = 0;
	int64_t row = 0;
	int64_t x = 0;
	int64_t y = 0;
	int64_t charge = 0;
	int64_t target_id = 0;
	int64_t next_pick_tick = 0;
	int64_t spent_x100 = 0;
	int64_t targeting = TARGET_FIRST;
	// Derived from the type and level.
	int64_t damage_x100 = 0;
	int64_t range_mt = 0;
	// Raids only: a fallen tower stays in the list, down; a disabled one is off through disabled_until.
	int64_t hp_x100 = 0;
	int64_t max_hp_x100 = 0;
	int64_t disabled_until = -1;
	bool down = false;
};

struct Wall {
	int64_t lane_index = 0;
	int64_t at_mt = 0;
	int64_t x = 0;
	int64_t y = 0;
	int64_t hp_x100 = 0;
	bool down = false;
};

// What happened in the last tick, for drawing it. Not part of the state.
enum EventKind : int64_t {
	SHOT = 1, KILL = 2, LEAK = 3, PLACED = 4, UPGRADED = 5, SOLD = 6, REFUSED = 7,
	WAVE_DONE = 8,  // a = wave index, b = 1 if no alien of it leaked (it paid the clean-wave bonus)
	CALLED = 9,  // a = wave index called early, b = the bonus paid, x100
	RETARGETED = 10,  // a = tower id, b = its new Targeting
	// Raids. KILL is an attacker shot down by a tower.
	UNIT_SHOT = 11,  // a unit shot a unit: a = its id, b = the target's id
	TOWER_HIT = 12,  // a unit shot a tower: a = its id, b = the tower's id
	WALL_HIT = 13,  // a = the unit's id, b = the wall's index
	CORE_HIT = 14,  // a = the unit's id
	DEPLOYED = 15,  // an attacker joined: a = its id, b = its lane
	EMERGED = 16,  // a garrison unit left the Core: a = its id, b = its lane
	FELL = 17,  // a unit of either side was killed by a unit: a = its id, b = the killer's id
	TOWER_DOWN = 18,  // a = tower id
	WALL_DOWN = 19,  // a = the wall's index
	TOWER_DISABLED = 20,  // a = tower id, b = the unit's id
	ABILITY_USED = 21,  // a = its AbilityKind, b = how many aliens it hit; a KILL by it names tower 0
};

struct Event {
	int64_t kind = SHOT;
	int64_t a = 0;  // tower id (SHOT, PLACED, UPGRADED, SOLD), alien id (KILL, LEAK) or command index (REFUSED)
	int64_t b = 0;  // target alien id (SHOT)
	int64_t x = 0;
	int64_t y = 0;
};

// BREACHED: the raid's Core fell, and the attacker won. REPELLED: no attacker is
// left alive or undeployed. A raid that times out is the defender's too.
enum Outcome : int64_t { RUNNING = 0, CLEARED = 1, TIMED_OUT = 2, LOST = 3, BREACHED = 4, REPELLED = 5 };

// The spatial grid that shooters search (D-034): cells over the bounding box of
// every path, holding indices into one list of aliens or units, in id order. It
// only narrows the search; every candidate is checked by exact distance.
class Grid {
public:
	void set_up(const std::vector<LaneSpec> &lanes);
	void clear();
	// Indices in every cell that meets the square around (x, y), in no particular
	// order. The first search of a tick files the list again.
	const std::vector<int32_t> &search(const std::vector<Alien> &list, int64_t now, int64_t x, int64_t y, int64_t radius);

private:
	void fill(const std::vector<Alien> &list);

	int64_t min_x_ = 0;
	int64_t min_y_ = 0;
	int64_t max_x_ = 0;
	int64_t max_y_ = 0;
	int64_t cell_ = 1000;
	int64_t cols_ = 1;
	int64_t rows_ = 1;
	std::vector<std::vector<int32_t>> cells_;
	int64_t filled_at_ = -1;
	std::vector<int32_t> found_;
};

class Battle {
public:
	// A checkpoint hash every 100 ticks (5 seconds) lets a golden-test mismatch
	// be traced to the first stretch of the battle that diverged.
	static constexpr int64_t CHECKPOINT_TICKS = 100;
	// Spawn keys pack the spawn tick above a 20-bit spawn sequence number.
	static constexpr int SEQ_BITS = 20;
	static constexpr int64_t SEQ_MASK = (int64_t(1) << SEQ_BITS) - 1;
	// One shot's worth of charge: 20 ticks x 100.
	static constexpr int64_t SHOT_CHARGE = 2000;
	// Derived stats (level damage and range, wave HP, costs in credits) cap here.
	static constexpr int64_t MAX_STAT = 1000000000;

	Battle() = default;
	// Aliens point into this battle's own lanes, so a battle is never copied.
	Battle(const Battle &) = delete;
	Battle &operator=(const Battle &) = delete;

	// Prepares the battle, forgetting any earlier one. Returns false and fills
	// errors if the inputs are unusable; the battle is then empty.
	bool setup(BattleConfig config, BattleSpec spec);
	// Forgets any earlier battle: no aliens, no inputs, not ready to run.
	void reset();
	// Adds a player command for this tick or a later one, after the ones
	// already queued. Returns "" or what's wrong with it; a refused command
	// isn't queued. The state decides later whether it can apply.
	std::string queue_command(const Command &command);
	// Runs one 50 ms tick.
	void advance();
	// Runs to the end.
	void run();
	// SHA-256 of everything that can affect the rest of the battle.
	std::string state_hash() const;

	const BattleConfig &config() const { return config_; }
	const BattleSpec &spec() const { return spec_; }
	bool ready() const { return ready_; }
	// Raids: garrison units still inside the Core.
	int64_t garrison_waiting() const { return int64_t(spec_.raid->garrison.size() - garrison_cursor_); }
	// What a tower of this type costs to take from `level` to the next level, x100.
	int64_t upgrade_cost_x100(int64_t type_index, int64_t level) const;
	// What selling this tower would return, x100.
	int64_t refund_x100(const Tower &tower) const;
	// Whether an EMP Pulse keeps this alien from moving on a tick.
	bool held(const Alien &alien, int64_t on_tick) const { return on_tick < alien.held_until; }
	// Whether towers see this alien for what it is: it isn't cloaked, or it's revealed.
	bool visible(const Alien &alien) const { return alien.class_index != CLOAKED || tick <= alien.revealed_until; }
	// The tower on this build tile, or nullptr.
	const Tower *tower_at(int64_t col, int64_t row) const;

	int64_t tick = 0;
	Outcome outcome = RUNNING;
	// Live aliens (a raid's attackers) in ascending id order.
	std::vector<Alien> aliens;
	// A raid's garrison units outside the Core, in ascending id order.
	std::vector<Alien> garrison;
	std::vector<Wall> walls;
	int64_t core_hp_x100 = 0;
	// Units of each type the attacker hasn't deployed, by type index.
	std::vector<int64_t> army_left;
	int64_t garrison_lost = 0;
	// Towers in ascending id order.
	std::vector<Tower> towers;
	int64_t spawned_count = 0;
	int64_t leaked_count = 0;
	int64_t leaked_lives = 0;
	int64_t lives = 0;
	int64_t credits_x100 = 0;
	int64_t kills = 0;
	int64_t refused_commands = 0;
	// Rift battles: when the ability is ready again, and until when the towers rally.
	int64_t ability_ready_tick = 0;
	int64_t rally_until = 0;
	// Each wave's start tick now (calling a wave early moves the later ones),
	// its aliens not yet resolved (planned spawns plus live ones), whether one
	// leaked, and whether it's done.
	std::vector<int64_t> wave_starts;
	std::vector<int64_t> wave_pending;
	std::vector<int64_t> wave_leaked;
	std::vector<int64_t> wave_done;
	std::vector<std::string> checkpoints;
	std::vector<std::string> errors;
	std::vector<Event> events;
	// Alien and tower updates so far, for speed measurements. Not part of the state.
	int64_t entity_updates = 0;

private:
	BattleConfig config_;
	BattleSpec spec_;
	SimRng rng_;
	int64_t next_id_ = 1;
	int64_t next_tower_id_ = 1;
	std::vector<int64_t> spawn_keys_;
	std::vector<int64_t> spawn_group_;
	size_t spawn_cursor_ = 0;
	size_t command_cursor_ = 0;
	bool ready_ = false;
	// Which tower id stands on each build tile (0 for none), in spec order.
	std::vector<int64_t> tile_tower_;
	// (row * 1000 + col, build tile index), sorted, to find a tile by position.
	std::vector<std::pair<int64_t, int64_t>> tile_lookup_;
	// Tower types the spec allows, by type index.
	std::vector<bool> allowed_;
	// Tower types that can hit some class at all, by type index; the rest never search for a target.
	std::vector<bool> attacks_;

	std::vector<int32_t> splashed_;
	Grid alien_grid_;
	Grid garrison_grid_;
	// Raids: the indices into walls of each lane's walls, in path order; how many
	// garrison units have left; when the next may; and the least distance left to
	// the Core of any attacker on each lane, or -1 with none.
	std::vector<std::vector<size_t>> lane_walls_;
	size_t garrison_cursor_ = 0;
	int64_t next_garrison_tick_ = 0;
	std::vector<int64_t> fronts_;
	// Ids of aliens killed this tick that release others, in order of death.
	std::vector<int64_t> releases_;

	void reset_after_errors();
	void build_spawn_plan();
	void spawn_due();
	void spawn(const SpawnGroup &group);
	void add_alien(int64_t enemy_index, int64_t lane_index, int64_t hp_bp, int64_t credits_bp, int64_t distance_mt,
			int64_t wave_index);
	void call_wave(int64_t index);
	void use_ability(const Command &command, int64_t index);
	void killed(const Alien &alien, int64_t tower_id);
	void check_rift();
	void finish_waves();
	void release();
	bool move_aliens();
	void regenerate_shields(std::vector<Alien> &side) const;
	void beacons_act();
	void slow(const Tower &tower, const TowerType &type, Alien &alien);
	void total_slows(Alien &alien) const;
	void apply_commands();
	void apply(const Command &command, int64_t index);
	void towers_act();
	const std::vector<int32_t> &search(int64_t x, int64_t y, int64_t radius) { return alien_grid_.search(aliens, tick, x, y, radius); }
	static const Alien *find_in(const std::vector<Alien> &side, int64_t id);
	Alien *find_alien(int64_t id) { return const_cast<Alien *>(find_in(aliens, id)); }
	bool can_hit(const TowerType &type, const Alien &alien) const;
	Alien *pick_target(const Tower &tower, const TowerType &type);
	void fire(const Tower &tower, const TowerType &type, Alien &target);
	void hit(const Tower &tower, const TowerType &type, Alien &alien);
	bool strike(Alien &alien, int64_t damage, int64_t shield_mult_bp, int64_t pierce_bp);
	void drop_slows(Alien &alien) const;
	void hash_alien(StateHasher &h, const Alien &a) const;
	// raid.cpp
	void check_raid();
	void set_up_raid();
	void advance_raid();
	void hash_raid(StateHasher &h) const;
	std::string check_deploy(const Command &command) const;
	void deploy(const Command &command, int64_t index);
	void send_out_garrison();
	void find_fronts();
	Alien &add_unit(std::vector<Alien> &side, int64_t type_index, int64_t lane_index);
	void move_attackers();
	void move_garrison();
	void lend_shields(std::vector<Alien> &side) const;
	void units_act();
	void unit_acts(Alien &unit, bool attacker);
	void disable_a_tower(Alien &unit, const UnitType &type);
	bool target_holds(const Alien &unit, const UnitType &type, bool attacker) const;
	void pick_unit_target(Alien &unit, const UnitType &type, bool attacker);
	void unit_fires(Alien &unit, const UnitType &type, bool attacker);
	bool reaches_core(const Alien &unit, const UnitType &type) const;
	int64_t tile_index(int64_t col, int64_t row) const;
	int64_t level_damage(int64_t type_index, int64_t level) const;
	int64_t level_range(int64_t type_index, int64_t level) const;
};

} // namespace aetd::sim
