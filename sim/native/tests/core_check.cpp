// Drives the sim core without Godot, for tools/check_sim_native.py: it reads
// simple text commands on stdin and prints one result line per query. Built
// with sanitizers, so undefined behaviour in the core fails the check.
#include <array>
#include <cstdint>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

#include "core/battle.h"
#include "core/fx.h"
#include "core/sim_rng.h"
#include "core/state_hasher.h"

using namespace aetd::sim;

namespace {

std::string from_hex(const std::string &hex) {
	std::string out;
	for (size_t i = 0; i + 1 < hex.size(); i += 2) {
		out.push_back(char(std::stoi(hex.substr(i, 2), nullptr, 16)));
	}
	return out;
}

std::vector<int64_t> read_ints(std::istringstream &in, int64_t count) {
	std::vector<int64_t> out(static_cast<size_t>(count));
	for (auto &v : out) {
		in >> v;
	}
	return out;
}

void print_result(const Battle &battle) {
	static const char *names[] = { "running", "cleared", "timed_out", "lost", "breached", "repelled" };
	std::cout << "result " << names[battle.outcome] << " " << battle.tick << " lives=" << battle.lives
			  << " credits=" << battle.credits_x100 << " kills=" << battle.kills << " leaked=" << battle.leaked_count
			  << " refused=" << battle.refused_commands << " spawned=" << battle.spawned_count << " " << battle.state_hash();
	for (const auto &c : battle.checkpoints) {
		std::cout << " " << c;
	}
	std::cout << "\n";
}

} // namespace

int main() {
	SimRng rng;
	StateHasher hasher;
	BattleConfig config;
	BattleSpec spec;
	std::string line;
	while (std::getline(std::cin, line)) {
		std::istringstream in(line);
		std::string cmd;
		in >> cmd;
		if (cmd == "rng") {
			int64_t seed;
			in >> seed;
			rng.set_seed(seed);
		} else if (cmd == "u32") {
			std::cout << rng.next_u32() << "\n";
		} else if (cmd == "range") {
			int64_t lo, hi;
			in >> lo >> hi;
			std::cout << rng.range_int(lo, hi) << "\n";
		} else if (cmd == "chance") {
			int64_t bp;
			in >> bp;
			std::cout << (rng.chance_bp(bp) ? "true" : "false") << "\n";
		} else if (cmd == "state") {
			const auto s = rng.state();
			std::cout << s[0] << " " << s[1] << " " << s[2] << " " << s[3] << "\n";
		} else if (cmd == "mul32") {
			int64_t a, b;
			in >> a >> b;
			std::cout << mul32(uint32_t(a), uint32_t(b)) << "\n";
		} else if (cmd == "isqrt") {
			int64_t n;
			in >> n;
			std::cout << isqrt(n) << "\n";
		} else if (cmd == "hash_begin") {
			hasher = StateHasher();
		} else if (cmd == "int") {
			int64_t v;
			in >> v;
			hasher.add_int(v);
		} else if (cmd == "str") {
			std::string hex;
			in >> hex;
			hasher.add_string(from_hex(hex));
		} else if (cmd == "hash_end") {
			std::cout << hasher.finish_hex() << "\n";
		} else if (cmd == "battle_begin") {
			config = BattleConfig();
			spec = BattleSpec();
		} else if (cmd == "config") {
			in >> config.config_hash >> config.config_version;
		} else if (cmd == "enemy") {
			EnemyType e;
			int64_t air, supported;
			in >> e.hp_x100 >> e.armor >> e.shield_x100 >> e.speed_mtps >> air >> e.leak_lives >> e.class_index >>
					e.kill_credits_x100 >> e.release_index >> e.release_count >> supported;
			e.air = air != 0;
			e.supported = supported != 0;
			config.enemies.push_back(e);
		} else if (cmd == "tower") {
			TowerType t;
			int64_t reveals, marks, supported;
			in >> t.cost_credits >> t.damage_x100 >> t.shots_per_s_x100 >> t.range_mt >> t.splash_mt >> t.shield_mult_bp >>
					t.pierce_bp;
			for (auto &rating : t.rating_bp) {
				in >> rating;
			}
			in >> t.unrevealed_bp >> t.targeting >> t.slow_bp >> t.slow_ticks >> reveals >> marks >> supported;
			t.reveals = reveals != 0;
			t.marks = marks != 0;
			t.supported = supported != 0;
			config.towers.push_back(t);
		} else if (cmd == "upgrades") {
			FieldUpgrades &u = config.upgrades;
			in >> u.max_level >> u.first_upgrade_cost_bp >> u.cost_growth_bp >> u.damage_growth_bp >> u.range_step_bp >>
					u.sell_refund_bp;
		} else if (cmd == "damage") {
			in >> config.damage.armor_constant >> config.damage.max_reduction_bp >> config.damage.min_damage_x100;
		} else if (cmd == "effects") {
			in >> config.effects.slow_max_bp >> config.effects.reveal_ticks >> config.effects.mark_bp;
		} else if (cmd == "timing") {
			in >> config.regen_per_second_x100 >> config.regen_delay_ticks >> config.retarget_ticks;
		} else if (cmd == "spec") {
			in >> spec.battle_id >> spec.seed >> spec.max_ticks >> spec.lives >> spec.credits >> spec.call_credits_per_s >>
					spec.call_credits_max >> spec.clean_wave_credits;
		} else if (cmd == "wave") {
			int64_t start;
			in >> start;
			spec.wave_starts.push_back(start);
		} else if (cmd == "towerset") {
			int64_t n;
			in >> n;
			spec.tower_set = read_ints(in, n);
		} else if (cmd == "tile") {
			BuildTile tile;
			in >> tile.col >> tile.row;
			spec.build_tiles.push_back(tile);
		} else if (cmd == "command") {
			Command c;
			in >> c.tick >> c.kind >> c.tower_index >> c.col >> c.row >> c.rule;
			spec.commands.push_back(c);
		} else if (cmd == "unit") {
			UnitType u;
			int64_t air, siege;
			in >> u.hp_x100 >> u.armor >> u.shield_x100 >> u.speed_mtps >> air >> u.class_index >> u.supply >> u.max_count >>
					u.damage_x100 >> u.attacks_per_s_x100 >> u.range_mt >> u.structure_bp >> siege >> u.aura_radius_mt >>
					u.aura_shield_x100 >> u.disable_reach_mt >> u.disable_ticks;
			u.air = air != 0;
			u.siege = siege != 0;
			config.units.push_back(u);
		} else if (cmd == "raidrules") {
			RaidRules &r = config.raid;
			in >> r.tower_hp_growth_bp >> r.wall_hp_x100 >> r.wall_hold_ticks >> r.garrison_interval_ticks;
			for (auto &row : r.versus_bp) {
				for (auto &bp : row) {
					in >> bp;
				}
			}
			int64_t n;
			in >> n;
			r.tower_hp_x100 = read_ints(in, n);
		} else if (cmd == "raid") {
			RaidSpec r;
			in >> r.core_col >> r.core_row >> r.core_hp_x100 >> r.supply_limit;
			spec.raid = r;
		} else if (cmd == "rift") {
			RiftSpec r;
			AbilitySpec &a = r.ability;
			int64_t n;
			in >> r.difficulty_bp >> a.kind >> a.cooldown_ticks >> a.radius_mt >> a.damage_x100 >> a.duration_ticks >> a.rate_bp >> n;
			r.tower_bp = read_ints(in, n);
			spec.rift = r;
		} else if (cmd == "basetower") {
			BaseTower t;
			in >> t.tower_index >> t.col >> t.row >> t.level >> t.targeting;
			spec.raid->towers.push_back(t);
		} else if (cmd == "wall") {
			WallSpec w;
			in >> w.lane_index >> w.at_mt;
			spec.raid->walls.push_back(w);
		} else if (cmd == "garrison") {
			int64_t n;
			in >> n;
			spec.raid->garrison = read_ints(in, n);
		} else if (cmd == "army") {
			int64_t n;
			in >> n;
			spec.raid->army = read_ints(in, n);
		} else if (cmd == "deploy") {
			Command c;
			c.kind = DEPLOY;
			in >> c.tick >> c.unit_index >> c.lane_index >> c.tower_index;
			spec.commands.push_back(c);
		} else if (cmd == "lane") {
			LaneSpec lane;
			int64_t n;
			in >> n;
			const auto gx = read_ints(in, n);
			const auto gy = read_ints(in, n);
			lane.ground.build(gx, gy);
			in >> n;
			if (n > 0) {
				const auto ax = read_ints(in, n);
				const auto ay = read_ints(in, n);
				LanePath air;
				air.build(ax, ay);
				lane.air = air;
			}
			spec.lanes.push_back(lane);
		} else if (cmd == "group") {
			SpawnGroup g;
			in >> g.enemy_index >> g.lane_index >> g.count >> g.first_tick >> g.interval_ticks >> g.jitter_ticks >> g.hp_bp >>
					g.credits_bp >> g.wave_index;
			spec.groups.push_back(g);
		} else if (cmd == "battle_run") {
			Battle battle;
			if (!battle.setup(config, spec)) {
				std::cout << "error";
				for (const auto &e : battle.errors) {
					std::cout << " [" << e << "]";
				}
				std::cout << "\n";
				continue;
			}
			battle.run();
			print_result(battle);
		} else if (cmd == "raid_stats") {
			// How a raid went, for tools/raid_balance.py: the outcome, ticks, and in
			// order the Core's HP, towers down, walls down, units a wall held, towers
			// disabled, garrison units lost and still standing or inside, the tick the
			// garrison was last on the field, the tick its last unit had left the Core
			// (0 if none did), attackers lost, and units left.
			Battle battle;
			if (!spec.raid || !battle.setup(config, spec)) {
				std::cout << "error\n";
				continue;
			}
			int64_t walls_down = 0, held = 0, disabled = 0, garrison_seen = 0, garrison_out = 0;
			while (battle.outcome == RUNNING) {
				battle.advance();
				for (const Event &e : battle.events) {
					walls_down += e.kind == WALL_DOWN ? 1 : 0;
					disabled += e.kind == TOWER_DISABLED ? 1 : 0;
				}
				for (const Alien &a : battle.aliens) {
					// Only on the tick a wall stops it is the whole hold still ahead.
					held += a.unit.hold_ticks > 0 && a.unit.hold_ticks == config.raid.wall_hold_ticks ? 1 : 0;
				}
				if (garrison_out == 0 && battle.garrison_waiting() == 0) {
					garrison_out = battle.tick;
				}
				garrison_seen = battle.garrison.empty() ? garrison_seen : battle.tick;
			}
			int64_t towers_down = 0, left = int64_t(battle.aliens.size());
			for (const Tower &t : battle.towers) {
				towers_down += t.down ? 1 : 0;
			}
			for (int64_t n : battle.army_left) {
				left += n;
			}
			std::cout << (battle.outcome == BREACHED ? "breached" : battle.outcome == REPELLED ? "repelled" : "timed_out");
			for (int64_t v : { battle.tick, battle.core_hp_x100, towers_down, walls_down, held, disabled, battle.garrison_lost,
						 int64_t(battle.garrison.size()) + battle.garrison_waiting(), garrison_seen, garrison_out, battle.kills, left }) {
				std::cout << " " << v;
			}
			std::cout << "\n";
		} else if (cmd == "battle_live") {
			// The same battle with its commands queued live, each on the tick it
			// applies, the way the phone sends them: it must match battle_run.
			BattleSpec opening = spec;
			opening.commands.clear();
			Battle battle;
			if (!battle.setup(config, opening)) {
				std::cout << "error\n";
				continue;
			}
			size_t next = 0;
			bool refused = false;
			while (battle.outcome == RUNNING) {
				while (next < spec.commands.size() && spec.commands[next].tick == battle.tick) {
					refused = refused || !battle.queue_command(spec.commands[next]).empty();
					next += 1;
				}
				battle.advance();
			}
			if (refused) {
				std::cout << "error queue_command refused a command setup accepted\n";
				continue;
			}
			print_result(battle);
		} else if (cmd == "battle_reuse") {
			// One Battle set up three times: the valid battle run partway, a spec
			// the core rejects, then the valid battle again. The rejected setup
			// must leave nothing behind (aliens point into the replaced lanes),
			// and the rerun must match a fresh battle.
			Battle battle;
			if (!battle.setup(config, spec)) {
				std::cout << "error\n" << "error\n";
				continue;
			}
			while (battle.outcome == RUNNING && (battle.tick < 50 || battle.aliens.empty())) {
				battle.advance();
			}
			const bool had_aliens = !battle.aliens.empty();
			BattleSpec rejected = spec;
			rejected.max_ticks = 0;
			const bool accepted = battle.setup(config, rejected);
			std::cout << (had_aliens ? "" : "no aliens to test with ") << "rejected " << (accepted ? "no" : "yes")
					  << " aliens " << battle.aliens.size() << " tick " << battle.tick << "\n";
			battle.setup(config, spec);
			battle.run();
			print_result(battle);
		} else if (!cmd.empty()) {
			std::cerr << "unknown command: " << cmd << "\n";
			return 2;
		}
	}
	return 0;
}
