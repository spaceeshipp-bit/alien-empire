extends RefCounted
## What beats what, read from the loaded config (the counter chart, the damage
## types and the status effects), for the info panel and the hints. Nothing
## about a tower or an alien is written down here.

const SimConfig := preload("res://sim/core/sim_config.gd")
const S := preload("res://game/strings.gd")

const FULL_BP := 10000


## "strong", "neutral", "weak" or "cant_hit", from a counter rating.
static func grade(rating_bp: int) -> String:
	if rating_bp <= 0:
		return "cant_hit"
	return "strong" if rating_bp > FULL_BP else ("weak" if rating_bp < FULL_BP else "neutral")


## A tower's classes by grade: {"strong": [class, ...], ...}.
static func by_class(config: SimConfig, tower_id: String) -> Dictionary:
	var out: Dictionary = {"strong": [], "neutral": [], "weak": [], "cant_hit": []}
	var rating: PackedInt64Array = config.tower(tower_id).rating_bp
	for i in rating.size():
		out[grade(rating[i])].append(SimConfig.CLASSES[i])
	return out


## The towers that fight, by how they do against an alien's class.
static func by_tower(config: SimConfig, enemy_id: String, tower_ids: Array) -> Dictionary:
	var out: Dictionary = {"strong": [], "neutral": [], "weak": [], "cant_hit": []}
	for id: String in tower_ids:
		if config.tower(id).damage_x100 > 0:
			out[grade(config.tower(id).rating_bp[config.enemy(enemy_id).class_index])].append(id)
	return out


## Raids: the other unit types by how a unit does against them (PvP has ratings of
## its own, D-045), or with facing_it by how they do against it.
static func by_unit(config: SimConfig, unit_id: String, facing_it: bool = false) -> Dictionary:
	var out: Dictionary = {"strong": [], "neutral": [], "weak": [], "cant_hit": []}
	var versus: PackedInt64Array = config.raid_rules["versus_bp"]
	var mine: int = config.unit(unit_id).class_index
	for id: String in config.unit_ids():
		var theirs: int = config.unit(id).class_index
		var at: int = theirs * SimConfig.CLASSES.size() + mine if facing_it else mine * SimConfig.CLASSES.size() + theirs
		out[grade(versus[at])].append(id)
	return out


## A mixed army against each class, by what every unit in it deals and takes, weighed
## by supply: {"strong": [classes it beats], "weak": [classes that beat it]}.
static func by_army(config: SimConfig, army: Dictionary) -> Dictionary:
	var out: Dictionary = {"strong": [], "weak": []}
	var versus: PackedInt64Array = config.raid_rules["versus_bp"]
	var classes: int = SimConfig.CLASSES.size()
	for theirs in classes:
		var deals: int = 0
		var takes: int = 0
		for id: String in army:
			var weight: int = int(army[id]) * config.unit(id).supply
			var mine: int = config.unit(id).class_index
			deals += weight * versus[mine * classes + theirs]
			takes += weight * versus[theirs * classes + mine]
		if deals * 5 >= takes * 6 and deals > 0:
			out["strong"].append(SimConfig.CLASSES[theirs])
		elif takes * 5 >= deals * 6 and takes > 0:
			out["weak"].append(SimConfig.CLASSES[theirs])
	return out


## Raids: the towers by how they do against a unit's class.
static func towers_against_unit(config: SimConfig, unit_id: String, tower_ids: Array) -> Dictionary:
	return by_tower(config, config.unit(unit_id).alien_id, tower_ids)


static func revealers(config: SimConfig, tower_ids: Array) -> Array:
	return tower_ids.filter(func(id: String) -> bool: return config.tower(id).reveals)


## Whether any of the built towers can hurt a class; one that reveals makes a
## cloaked alien fair game for the others (D-041).
static func covered(config: SimConfig, built_ids: Array, klass: String) -> bool:
	var c: int = SimConfig.CLASSES.find(klass)
	var seen: bool = klass != "cloaked" or not revealers(config, built_ids).is_empty()
	return built_ids.any(func(id: String) -> bool:
		var t: SimConfig.TowerType = config.tower(id)
		return t.damage_x100 > 0 and t.rating_bp[c] > 0 and (seen or t.unrevealed_bp > 0))


## What a tower does beyond its counter ratings, a sentence each.
static func tower_traits(config: SimConfig, id: String) -> PackedStringArray:
	var t: SimConfig.TowerType = config.tower(id)
	var out := PackedStringArray()
	if t.damage_x100 > 0:
		out.append(S.t("info.damage", [_number(t.damage_x100, 100), _number(10000 / maxi(1, t.shots_per_s_x100), 100), _number(t.range_mt, 1000)]))
	else:
		out.append(S.t("info.range", [_number(t.range_mt, 1000)]))
	if t.splash_mt > 0:
		out.append(S.t("info.splash", [_number(t.splash_mt, 1000)]))
	if t.armor_pierce_bp > 0:
		out.append(S.t("info.pierce", [_number(t.armor_pierce_bp, 100)]))
	if t.damage_x100 > 0 and t.shield_mult_bp != FULL_BP:
		out.append(S.t("info.shield_mult", [_number(t.shield_mult_bp, FULL_BP)]))
	if t.slow_bp > 0:
		out.append(S.t("info.slow", [_number(t.slow_bp, 100), _number(t.slow_ticks, 20)]))
	if t.reveals:
		out.append(S.t("info.reveal", [_number(config.reveal_ticks, 20)]))
	if t.marks:
		out.append(S.t("info.mark", [_number(config.mark_bp, 100)]))
	if t.rating_bp[SimConfig.CLASSES.find("cloaked")] > 0:
		if t.unrevealed_bp <= 0:
			out.append(S.t("info.needs_reveal"))
		elif t.unrevealed_bp < FULL_BP:
			out.append(S.t("info.unrevealed", [_number(t.unrevealed_bp, 100)]))
	return out


static func unit_traits(config: SimConfig, id: String) -> PackedStringArray:
	var u: SimConfig.UnitType = config.unit(id)
	var out := PackedStringArray([S.t("info.health", [_number(u.hp_x100, 100), _number(u.speed_mtps, 1000)]),
			S.t("info.damage", [_number(u.damage_x100, 100), _number(10000 / maxi(1, u.attacks_per_s_x100), 100), _number(u.range_mt, 1000)])])
	if u.shield_x100 > 0:
		out.append(S.t("info.shield", [_number(u.shield_x100, 100), _number(config.regen_delay_ticks, 20)]))
	if u.armor > 0:
		out.append(S.t("info.armor", [roundi(mini(u.armor * FULL_BP / (u.armor + config.armor_constant), config.max_reduction_bp) / 100.0)]))
	if u.siege:
		out.append(S.t("info.siege", [_number(u.structure_bp, FULL_BP)]))
	if u.air:
		out.append(S.t("info.unit_flies"))
	if u.unit_class == "cloaked":
		out.append(S.t("info.unit_cloaked"))
	if u.aura_shield_x100 > 0:
		out.append(S.t("info.aura", [_number(u.aura_shield_x100, 100), _number(u.aura_radius_mt, 1000)]))
	if u.disable_ticks > 0:
		out.append(S.t("info.disable", [_number(u.disable_reach_mt, 1000), _number(u.disable_ticks, 20)]))
	if u.max_per_army > 0:
		out.append(S.t("info.max_per_army", [u.max_per_army]))
	return out


static func enemy_traits(config: SimConfig, id: String) -> PackedStringArray:
	var e: SimConfig.EnemyType = config.enemy(id)
	var out := PackedStringArray([S.t("info.health", [_number(e.hp_x100, 100), _number(e.speed_mtps, 1000)])])
	if e.shield_x100 > 0:
		out.append(S.t("info.shield", [_number(e.shield_x100, 100), _number(config.regen_delay_ticks, 20)]))
	if e.armor > 0:
		out.append(S.t("info.armor", [roundi(mini(e.armor * FULL_BP / (e.armor + config.armor_constant), config.max_reduction_bp) / 100.0)]))
	if e.air:
		out.append(S.t("info.flies"))
	if e.enemy_class == "cloaked":
		out.append(S.t("info.cloaked"))
	if e.leak_lives > 1:
		out.append(S.t("info.leak", [e.leak_lives]))
	if not e.release_id.is_empty():
		out.append(S.t("info.release", [e.release_count, S.t("enemy." + e.release_id)]))
	return out


## value / unit, with at most two decimals and no trailing zeros.
static func _number(value: int, unit: int) -> String:
	var text: String = "%.2f" % (float(value) / unit)
	return text.rstrip("0").rstrip(".")
