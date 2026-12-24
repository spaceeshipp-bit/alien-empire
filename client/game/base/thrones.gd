extends RefCounted
## The two thrones as a player sees them (docs/milestones/EMPIRE.md, "The war for the two
## thrones"): their names, their pictures, the clock of their war, and the one thing worth doing next.

const EmpireRun := preload("res://game/empire_run.gd")
const Look := preload("res://game/base/look.gd")
const Plan := preload("res://game/base/plan.gd")
const Clock := preload("res://game/base/clock.gd")
const Threats := preload("res://game/base/threats.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")

const OURS := "ours"
const COLORS := {"war_voice": Color(1.0, 0.36, 0.30), "ward_voice": Color(0.55, 0.88, 1.0)}
const PICTURES := {"war_voice": "res://art/region/places/war.webp", "ward_voice": "res://art/region/places/ward.webp"}
const VOICES := ["attack_bp", "defense_bp", "march_speed_bp", "heal_time_bp", "gather_bp"]

## Rows shaped like thrones(), for a test that needs a war at a moment that is hard to play to.
static var staged: Array = []
## Wars waved off the base, by war and stage.
static var dismissed: Dictionary = {}


static func all() -> Array:
	if not staged.is_empty():
		return staged
	var e: RefCounted = EmpireRun.current()
	return e.thrones() if e != null and e.has_method("thrones") else []


static func of(id: String) -> Dictionary:
	for t: Dictionary in all():
		if str(t["id"]) == id:
			return t
	return {}


static func rules() -> Dictionary:
	return EmpireRun.rules().get("wars", {})


static func title(id: String) -> String:
	return S.t("throne." + id)


## Troops of the player's are in a war's open window: nobody sets out for the base meanwhile.
static func truce() -> bool:
	return bool(EmpireRun.current().status().get("war_truce", false))


## A war is announced or going on.
static func at_war(t: Dictionary) -> bool:
	return str(t["state"]) in ["announced", "open", "between"]


static func ruler(t: Dictionary) -> String:
	match str(t["ruler"]):
		"":
			return S.t("throne.chorus")
		OURS:
			return S.t("throne.ours")
	return S.t("throne.rules", [str(t["ruler_name"])])


static func side_name(guild: String, given: String) -> String:
	return S.t("throne.our_guild") if guild == OURS else given


## "Window 2 of 3 closes in 1h 20m", "First window in 21h 04m".
static func clock(t: Dictionary) -> String:
	var now: int = EmpireRun.now()
	var windows: int = int(rules().get("windows", 3))
	if str(t["state"]) == "open":
		return S.t("throne.closes", [int(t["window"]), windows, Clock.short(int(t["closes_at"]) - now)])
	var left: String = Clock.short(int(t["opens_at"]) - now)
	if str(t["state"]) == "between":
		return S.t("throne.opens", [int(t["window"]) + 1, windows, left])
	return S.t("throne.first" if str(t["state"]) != "quiet" else "throne.next_war", [left])


## What the voice gives every member now, a line each: "+10% attack".
static func voice_lines(t: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in VOICES:
		var bp: int = int((t["bonus"] as Dictionary).get(id, 0)) * int(t.get("voice_bp", 10000)) / 10000
		if bp > 0:
			out.append(S.t("throne.gives." + id, [Look.percent(bp)]))
	return out


## The citadel's four gates: [{"id", "whose" ("ours", "theirs", "chorus"), "name" of who holds it, "level", "yours"}].
static func gates(t: Dictionary) -> Array:
	var e: RefCounted = EmpireRun.current()
	var out: Array = []
	var names: Dictionary = guild_names()
	var ours: Array = [EmpireRun.HOME] + e.guild().map(func(g: Dictionary) -> String: return str(g["id"]))
	var sites: Dictionary = {}
	for site: Dictionary in e.world()["sites"]:
		sites[str(site["id"])] = site
	for id: String in t["gates"]:
		var site: Dictionary = sites.get(id, {})
		var owner: String = str(site.get("owner", ""))
		var guild: String = str((sites.get(owner, {}) as Dictionary).get("guild", ""))
		out.append({"id": id, "whose": "chorus" if owner.is_empty() else OURS if ours.has(owner) else "theirs", "yours": owner == EmpireRun.HOME, "level": int(site.get("level", 0)), "leaves_at": int(site.get("leaves_at", 0)),
			"name": "" if owner.is_empty() else str(names.get(guild, Threats.owner_name(owner)))})
	return out


static func guild_names() -> Dictionary:
	var e: RefCounted = EmpireRun.current()
	var out: Dictionary = {}
	for g: Dictionary in e.guilds() if e.has_method("guilds") else []:
		out[str(g["id"])] = side_name(str(g["id"]), str(g["name"]))
	return out


## Your march at the citadel or on its way there, or {}.
static func yours(t: Dictionary) -> Dictionary:
	for m: Dictionary in EmpireRun.current().marches():
		if str(m["owner"]) == EmpireRun.HOME and str(m["to_site"]) == str(t["id"]) and str(m["order"]) in ["siege", "reinforce"] and str(m["phase"]) != "back":
			return m
	return {}


## The one clear thing to do now, or why there's nothing: {"key", "text", "do" ("gate", "siege", "garrison", "work", "show", ""), "button", "to", "army", "seconds"}.
static func step(t: Dictionary) -> Dictionary:
	var now: int = EmpireRun.now()
	var state: String = str(t["state"])
	var mine: Dictionary = yours(t)
	var ours: bool = str(t["ruler"]) == OURS
	var work: Dictionary = t["work"]
	var can_work: bool = str(work.get("blocked", "unknown")).is_empty()
	var pay: Array = ["work", S.t("throne.mend" if ours else "throne.rams")]
	if not mine.is_empty():
		if str(mine["phase"]) == "out":
			return _step("on_way", [Clock.short(int(mine["arrives"]) - now)], "work" if can_work else "", pay[1] if can_work else "")
		if str(mine["order"]) == "siege" and state == "open":
			return _step("in_lines", [Clock.short(maxi(0, int(t["next_round"]) - now))], "work" if can_work else "", pay[1] if can_work else "")
		return _step(("garrisoned.open" if state == "open" else "garrisoned") if ours else "waiting", [Clock.short(int(t["opens_at"]) - now)] if state != "open" else [Clock.short(int(t["closes_at"]) - now)], "work" if can_work else "", pay[1] if can_work else "")
	if ours:
		if not at_war(t):
			return _step("ruling", [Clock.at(int(t["opens_at"]), now)])
		var guard: Dictionary = Threats.relief("reinforce", str(t["id"]))
		if not guard.is_empty() and str(guard["blocked"]).is_empty():
			return _step("garrison", [], "garrison", S.t("throne.send_garrison"), "", guard)
		if str(guard.get("blocked", "")) == "no_troops" and int(t["garrison"]) == 0:
			return _nobody()
		if can_work:
			return _step("mend", [], pay[0], pay[1])
		return _step("cant", [S.t("reason." + str(guard.get("blocked", "unknown")))])
	if str(t["blocked"]) == "rules_one":
		return _step("rules_one")
	var held: Array = gates(t)
	var has_gate: bool = held.any(func(g: Dictionary) -> bool: return g["whose"] == OURS)
	if state == "sealed" or state == "quiet":
		return _step(state + ("_ready" if has_gate else ""), [Clock.at(int(t["opens_at"]), now)], "" if has_gate else "gate", "" if has_gate else S.t("throne.show_gate"), "" if has_gate else _open_gate(held))
	if not has_gate:
		return _step("gate", [], "gate", S.t("throne.show_gate"), _open_gate(held))
	var line: Dictionary = Threats.relief("siege", str(t["id"]))
	if str(t["blocked"]).is_empty():
		var why: String = str(line.get("blocked", "unknown"))
		if why.is_empty() and now + int(line["seconds"]) > int(t["closes_at"]) - int(rules().get("round_s", 900)):
			return _step("too_far", [Clock.short(int(line["seconds"]))], "work" if can_work else "", pay[1] if can_work else "")
		if why == "no_troops":
			return _nobody()
		if why.is_empty():
			return _step("siege", [], "siege", S.t("throne.join"), "", line)
		return _step("cant", [S.t("reason." + why)], "work" if can_work else "", pay[1] if can_work else "")
	var forms: String = Clock.short(int(t["opens_at"]) - int(rules().get("muster_s", 1800)) - now)
	if can_work:
		return _step("pay_rams", [forms], pay[0], pay[1])
	return _step("forms", [forms, Clock.short(int(line.get("seconds", 0)))])


## No army without troops: heal the wounded, or train.
static func _nobody() -> Dictionary:
	var hurt: int = int(EmpireRun.current().hospital()["wounded"])
	if hurt > 0:
		return _step("heal", [hurt], "heal", S.t("throne.heal"), "hospital")
	return _step("train", [], "train", S.t("throne.train"), "barracks")


static func _step(key: String, args: Array = [], what: String = "", button: String = "", to: String = "", sent: Dictionary = {}) -> Dictionary:
	return {"key": key, "text": S.t("throne.step." + key, args), "do": what, "button": button, "to": to, "army": sent.get("army", {}), "seconds": int(sent.get("seconds", 0))}


## The gate to go for: one the Chorus holds before one that is a rival's.
static func _open_gate(held: Array) -> String:
	for g: Dictionary in held:
		if g["whose"] == "chorus":
			return g["id"]
	return str(held[0]["id"]) if not held.is_empty() else ""


## The spoils tiers with what they pay you: [{"points", "reached", "words"}].
static func spoils(t: Dictionary) -> Array:
	var out: Array = []
	var share: int = int(rules().get("ruler_spoils_bp", 10000)) if str(t["ruler"]) == OURS else 10000
	for tier: Dictionary in rules().get("spoils", []):
		out.append({"points": int(tier["points"]), "reached": int(t["points"]) >= int(tier["points"]),
			"words": spoils_words({"glass": int(tier["glass"]) * share / 10000}, int(tier["speedup_per_level_s"]) * EmpireRun.current().nexus() * share / 10000)})
	return out


static func spoils_words(reward: Dictionary, speedup: int) -> String:
	var parts := PackedStringArray()
	if not Look.words(reward).is_empty():
		parts.append(Look.words(reward))
	if speedup > 0:
		parts.append(S.t("swarm.speedups", [Clock.short(speedup)]))
	return ", ".join(parts)


## What tells one state of the war from another, for a sheet that is built from it.
static func key(t: Dictionary) -> Array:
	if t.is_empty():
		return []
	var mine: Dictionary = yours(t)
	return [t["id"], t["state"], t["window"], t["ruler"], t["wall"], t["garrison"], t["points"], t["blocked"], t["next_round"], t["sides"].hash(), t["work"].hash(), mine.get("id", ""), mine.get("phase", ""), t.get("picked", false), truce()]


## The citadel itself, wide and lit, for the top of a screen. Its bottom fades into what comes below.
static func scene(id: String, height: float, below: Color = Palette.PANEL) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(0, height)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.clip_contents = true
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var color: Color = COLORS[id]
	out.add_child(_layer(_fade(Color(0.02, 0.03, 0.09), color.darkened(0.72), false)))
	var glow: TextureRect = _layer(_fade(Color(color, 0.55), Color(color, 0.0), true))
	out.add_child(glow)
	var tower: TextureRect = _layer(load(PICTURES[id]))
	tower.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tower.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tower.offset_bottom = height * 0.12
	out.add_child(tower)
	var foot: TextureRect = _layer(_fade(Color(below, 0.0), below, false))
	foot.anchor_top = 0.62
	out.add_child(foot)
	glow.ready.connect(func() -> void:  # it breathes, slowly
		var breath: Tween = glow.create_tween().set_loops()
		breath.tween_property(glow, "modulate:a", 0.55, 2.6).set_trans(Tween.TRANS_SINE)
		breath.tween_property(glow, "modulate:a", 1.0, 2.6).set_trans(Tween.TRANS_SINE))
	return out


static func _layer(texture: Texture2D) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_SCALE
	out.set_anchors_preset(Control.PRESET_FULL_RECT)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func _fade(from: Color, to: Color, round: bool) -> GradientTexture2D:
	var colors := Gradient.new()
	colors.set_color(0, from)
	colors.set_color(1, to)
	var out := GradientTexture2D.new()
	out.gradient = colors
	out.width = 64
	out.height = 64
	if round:
		out.fill = GradientTexture2D.FILL_RADIAL
		out.fill_from = Vector2(0.5, 0.45)
		out.fill_to = Vector2(0.5, 1.0)
	else:
		out.fill_to = Vector2(0, 1)
	return out


## A line for the base while a war is announced or on: which throne, who has it, the clock.
static func strip(t: Dictionary, on_press: Callable) -> Button:
	var color: Color = COLORS[t["id"]]
	var out: Button = Look.button("", on_press, color)
	out.name = "War_" + str(t["id"])
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_stylebox_override("normal", Look.box(Color(color.darkened(0.82), 0.96), 14, Color(color, 0.8), 2))
	var row: HBoxContainer = Look.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(row)
	row.add_child(Look.picture(load(PICTURES[t["id"]]), 70))
	var words: VBoxContainer = Look.column(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(Look.label(S.t("throne.war", [title(t["id"])]), 23))
	var when: Label = Look.label("", 20, color)
	words.add_child(when)
	out.set_meta("tick", func() -> void:
		var fresh: Dictionary = of(str(t["id"]))
		if not fresh.is_empty():
			when.text = clock(fresh))
	(out.get_meta("tick") as Callable).call()
	return out


static func strip_key(t: Dictionary) -> String:
	return "%s %s %d" % [t["id"], t["state"], int(t["window"])]
