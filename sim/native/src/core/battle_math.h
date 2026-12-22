// Limits and small integer helpers shared by battle.cpp and raid.cpp.
#pragma once

#include <algorithm>
#include <cstdint>

#include "core/battle.h"
#include "core/fx.h"

namespace aetd::sim {

// 1,000 tiles, as battle_spec.gd allows: far beyond any map, and small enough
// that squared distances can't overflow.
inline constexpr int64_t MAX_COORD_MT = 1000000;
inline constexpr int64_t MAX_STAT = Battle::MAX_STAT;
inline constexpr int64_t MAX_TICKS = 72000;
// Multipliers in the damage pipeline stay at or below 10x, scaling factors for
// levels and waves at or below 100x, so no product can overflow (D-034).
inline constexpr int64_t MAX_MULT_BP = 100000;
inline constexpr int64_t MAX_SCALE_BP = 1000000;
inline constexpr int64_t MAX_TILE = 999;
inline constexpr int64_t MAX_BUILD_TILES = 4096;
inline constexpr int64_t MAX_LEVEL = 10;
inline constexpr int64_t MAX_TOWER_TYPES = 64;
inline constexpr int64_t MAX_COMMANDS = 100000;
inline constexpr int64_t MAX_RELEASE = 100;
// Movement is counted in mt x TICK_RATE x 10000: a second is TICK_RATE ticks,
// and a speed under a slow is a share in basis points.
inline constexpr int64_t MOVE_UNITS = TICK_RATE * 10000;

inline bool in_range(int64_t v, int64_t lo, int64_t hi) { return v >= lo && v <= hi; }

inline int64_t cap(int64_t v) { return std::min(v, MAX_STAT); }

inline bool coords_ok(const LanePath &path) {
	for (size_t i = 0; i < path.xs.size(); i++) {
		if (!in_range(path.xs[i], 0, MAX_COORD_MT) || !in_range(path.ys[i], 0, MAX_COORD_MT)) {
			return false;
		}
	}
	return path.xs.size() >= 2;
}

inline bool within(int64_t x0, int64_t y0, int64_t x1, int64_t y1, int64_t radius) {
	const int64_t dx = x1 - x0;
	const int64_t dy = y1 - y0;
	return dx * dx + dy * dy <= radius * radius;
}

// Speed under its slows, in mt per second x 10000: exact, never rounded.
inline int64_t speed_now(const Alien &a) { return a.speed_mtps * (10000 - a.slow_bp); }

} // namespace aetd::sim
