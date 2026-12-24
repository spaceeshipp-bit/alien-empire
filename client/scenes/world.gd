extends Node2D
## The sector map (D-048): send armies out, watch them travel, call them back. This
## scene joins the map (game/region/region_view.gd) and its panels
## (game/world/world_hud.gd) to the running empire (game/empire_run.gd). The shared
## frame (game/base/shell.gd) moves time on and shows resources, alerts and the way back.

const EmpireRun := preload("res://game/empire_run.gd")
const BattleRun := preload("res://game/battle_run.gd")
const SaveFile := preload("res://game/save_file.gd")
const S := preload("res://game/strings.gd")
const Palette := preload("res://art/palette.gd")
const MapBase := preload("res://game/world/map_base.gd")
const RegionView := preload("res://game/region/region_view.gd")
const OldView := preload("res://game/world/world_view.gd")
const WorldHud := preload("res://game/world/world_hud.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const WorldText := preload("res://game/world/world_text.gd")
const Swarm := preload("res://game/base/swarm.gd")
const Raids := preload("res://game/base/raids.gd")
const Clock := preload("res://game/world/clock.gd")
const Detour := preload("res://game/world/detour.gd")
const Rank := preload("res://game/base/rank.gd")
const Enemies := preload("res://game/base/enemies.gd")

const SHELL := "res://game/base/shell.gd"
const FRESH_S := 20  # a fight older than this isn't played any more
const ALARM := 84.0  # the frame's alarm bar, under its resources
## What you can do at each kind of site, best first.
const ORDERS := {
	"rival": ["attack", "scout"], "nest": ["attack", "scout"], "monster": ["attack", "scout"],
	"gate": ["attack", "scout"], "guild": ["reinforce"], "deposit": ["gather", "scout"], "wreck": ["attack", "scout"], "home": ["base"], "rift": ["rift"],
}

## The Developer menu's way back to the old look, until the app restarts.
static var old_look: bool = false

## The army sent last, kept on this phone.
var last_army_path: String = "user://last_army.json"
var _empire: RefCounted
var _config: RefCounted
var _shell: Control
var _view: MapBase = OldView.new() if old_look else RegionView.new()
var _hud := WorldHud.new()
var _clock: float = 0.0
var _site: String = ""  # the site the card is about
var _site_state: Array = []  # and what it was like when the card opened
var _tile := Vector2i(-1, -1)  # or the bare tile
var _march: Variant = null  # or the army
var _order: String = ""  # while choosing who goes
var _last_army: Dictionary = {}
var _detour := Detour.new()


func _ready() -> void:
	_empire = EmpireRun.current()
	var loaded: Dictionary = BattleRun.load_config(false)
	_config = loaded["config"]
	var problem: String = loaded["problem"] if _empire != null else EmpireRun.problem
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_hud)
	if not problem.is_empty():
		_hud._show_overlay(S.t("world.title"), problem, [[S.t("end.stages"), func() -> void: get_tree().change_scene_to_file("res://scenes/boot.tscn")]], Palette.DANGER)
		return
	add_child(_view)
	move_child(_view, 0)
	_last_army = _read_last_army()
	_hud.config = _config
	_view.setup(_config, _empire.world().merged({"regions": EmpireRun.rules()["map"]["regions"]}))
	_view.tapped.connect(func(at: Vector2) -> void:
		if not _hud.tap_pointer(at):
			_view.pick_at(at)
	)
	_view.site_tapped.connect(open_site)
	_view.march_tapped.connect(open_march)
	_view.ground_tapped.connect(open_ground)
	_view.battle_tapped.connect(func(report_id: String) -> void:
		if _shell != null:
			_shell.call("open", "reports", report_id)
	)
	_hud.order_chosen.connect(choose_army)
	_hud.army_changed.connect(func(_army: Dictionary) -> void: _preview())
	_hud.send_chosen.connect(func(_which: String, army: Dictionary) -> void: _send(army))
	_hud.recall_chosen.connect(_recall)
	_hud.march_chosen.connect(open_march)
	_hud.camp_chosen.connect(func(id: String) -> void:
		if _view.sites.has(id):
			open_site(id)
	)
	_hud.spot_chosen.connect(func(spot: Vector2) -> void: _view.go_to(spot))
	_hud.home_chosen.connect(func() -> void: _view.go_to(_view.spot_of(_view.home_id)))
	_hud.base_chosen.connect(func() -> void: get_tree().change_scene_to_file(EmpireRun.BASE_SCENE))
	_hud.rift_chosen.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/stage_select.tscn"))
	_hud.card_closed.connect(close)
	_hud.unit_info_pressed.connect(func(id: String) -> void: _hud.show_unit_info(_config, id, Array(_config.tower_ids())))
	_add_shell()
	_refresh()
	if _view.sites.has(EmpireRun.focus_site):
		open_site(EmpireRun.focus_site)
	EmpireRun.focus_site = ""


func _add_shell() -> void:
	if ResourceLoader.exists(SHELL):
		var above := CanvasLayer.new()
		above.layer = 2
		add_child(above)
		_shell = (load(SHELL) as GDScript).new()
		_shell.set("current", "map")
		above.add_child(_shell)
		_shell.set("shows_battles", true)
		_shell.connect("news", _on_news)
	var second := Timer.new()
	second.timeout.connect(func() -> void:
		if _shell == null:
			_on_news(EmpireRun.tick())
		_refresh()
	)
	add_child(second)
	second.start(1.0)


func _process(_delta: float) -> void:
	if _empire == null:
		return
	# Whole seconds drive the rules; armies glide between them.
	_clock = maxf(_clock, Time.get_unix_time_from_system() + EmpireRun.skew)
	_view.move(_clock)
	if _shell != null:
		_shell.set("quiet", _hud.card_open())
		_hud.low = _shell.call("low") if _shell.has_method("low") else WorldHud.BOTTOM
		_hud.top = WorldHud.TOP + (0.0 if _view.incoming.is_empty() else ALARM)
	_view.covered = _hud.covers()
	_point()


## A fight that was just settled plays where it happened. One out of sight, or long over, is only told.
func _on_news(events: Array) -> void:
	for event: Dictionary in events:
		if event["kind"] != "battle":
			continue
		for report: Dictionary in _empire.reports():
			if report["id"] == event.get("report", ""):
				if EmpireRun.now() - int(report["at"]) > FRESH_S or not _view.show_battle(report):
					_say(S.t("news.battle.won" if report["won"] else "news.battle.lost"))
				break
	_refresh()


## Everything that may have changed since the last second.
func _refresh() -> void:
	var now: int = EmpireRun.now()
	_view.show_sites(_empire.world())
	_view.show_thrones(_empire.thrones(), now)
	_view.show_marches(_on_the_way(), now)
	var entries: Array = []
	for march: Dictionary in _empire.marches():
		if _view.whose_march(march) == WorldArt.YOURS:
			entries.append([march["id"], "return" if march["phase"] == "back" else march["order"],
				Clock.ticking(WorldText.due(march) - now) if WorldText.due(march) > now else S.t("world.there")])
	var slots: Dictionary = _empire.march_slots()
	_hud.show_armies(entries, S.t("world.armies", [slots["used"], slots["max"]]))
	_hud.tick(now)
	if _march != null and _view.find_march(_march).is_empty() or not _site.is_empty() and not _view.sites.has(_site):
		close()  # it got home, or it's gone
	elif not _order.is_empty():
		_preview()
	elif not _site.is_empty() and _state(_site) != _site_state:
		open_site(_site)  # it opened, or someone took it


## What a card about a place depends on.
func _state(id: String) -> Array:
	var site: Dictionary = _view.sites[id]
	return [site.get("owner", ""), EmpireRun.now() >= int(site.get("opens_at", 0)), int(site.get("respawns", 0)) > 0, Enemies.grade(site)]


## Every army, and the Chorus's swarm if one is coming for the base.
func _on_the_way() -> Array:
	var out: Array = _empire.marches()
	var rest: int = Raids.rest_until()
	for march: Dictionary in out:  # no alarm for an army that gets to a base just broken into: it turns back there
		march["turns"] = bool(march.get("hostile", false)) and Raids.turns_back(march, rest)
	var swarm: Dictionary = Swarm.coming()
	if not swarm.is_empty() and _view.sites.has(_view.home_id):
		var home: Dictionary = _view.sites[_view.home_id]
		out.append({"id": "swarm", "owner": WorldArt.CHORUS, "order": "attack", "phase": "out", "from": [swarm["x"], swarm["y"]], "to": [home["x"], home["y"]],
			"path": [[int(swarm["x"]) * 1000, int(swarm["y"]) * 1000], [int(home["x"]) * 1000, int(home["y"]) * 1000]], "from_site": _nest_at(swarm), "to_site": _view.home_id,
			"departs": swarm["departs"], "arrives": swarm["arrives"], "ends": swarm["arrives"], "army": swarm["army"], "wounded": {}, "load": {}})
	return out


func _nest_at(swarm: Dictionary) -> String:
	for id: String in _view.sites:
		if int(_view.sites[id]["x"]) == int(swarm["x"]) and int(_view.sites[id]["y"]) == int(swarm["y"]):
			return id
	return ""


## Arrows at the edges: whoever is coming for you first, then your base.
func _point() -> void:
	var spots: Array = []
	var now: int = EmpireRun.now()
	for id: Variant in _view.incoming:
		var march: Dictionary = _view.find_march(id)
		var at: Vector2 = _view.where(march, _clock)
		spots.append([at, _view.sign_at(at), Palette.DANGER, "danger", Clock.ticking(maxi(0, int(march["arrives"]) - now)), int(march["arrives"]) - now, march["owner"] != WorldArt.CHORUS])
	if _view.sites.has(_view.home_id):
		var home: Vector2 = _view.spot_of(_view.home_id)
		spots.append([home, _view.sign_at(home), Palette.YOU, "home", ""])
	_hud.point_to(spots)
	# The screen reddens for an attack that can take something; for a swarm the alarm bar is enough
	var raids: Array = spots.filter(func(one: Array) -> bool: return one[3] == "danger" and one[6])
	_hud.set_alarm(not raids.is_empty(), raids[0][5] if not raids.is_empty() else 0)


# --- Cards ---------------------------------------------------------------------------------

func close() -> void:
	_forget()
	_view.pick_nothing()
	_hud.close_card()


func _forget() -> void:
	_site = ""
	_tile = Vector2i(-1, -1)
	_march = null
	_order = ""


func open_site(id: String) -> void:
	_forget()
	if _view.sites[id]["kind"] == "citadel" and _shell != null and _shell.PANELS.has("thrones"):
		_shell.call("open", "thrones", id)
		return
	_site_state = _state(id)
	var site: Dictionary = _view.sites[id]
	var whose: String = _view.site_owner(id)
	var holder: Dictionary = _holder(site)
	if not holder.is_empty() and _view.whose_march(holder) == WorldArt.YOURS:
		open_march(holder["id"], id)  # your camp or your gatherers: what matters there is your army
		return
	_site = id
	var orders: Array = ORDERS.get(site["kind"], ["attack", "scout"] if whose == WorldArt.RIVAL else [])
	if site["kind"] == "deposit" and not holder.is_empty():
		orders = ["attack", "scout"] if _view.whose_march(holder) == WorldArt.RIVAL else []
	elif site["kind"] in ["gate", "wreck", "camp"] and not holder.is_empty() and _view.whose_march(holder) == WorldArt.GUILD:
		orders = ["reinforce"]
	var refused: Dictionary = {}
	for order: String in orders:
		if order not in ["base", "rift"]:
			var why: String = _empire.preview(order, id, {}).get("blocked", "")
			if not why.is_empty() and why != "empty_army":
				refused[order] = S.t("reason." + why)
	_hud.show_site(site, whose, _tiles_away(Vector2i(int(site["x"]), int(site["y"]))), orders, refused,
			WorldText.site_name(_view.sites[holder["owner"]]) if _view.sites.has(holder.get("owner", "")) else "", EmpireRun.now(), _rank_against(_foe(id)),
			Enemies.standing(site, _empire.preview("attack", id, {}).get("makes_enemy", {})) if site["kind"] == "rival" else [])
	_view.pick_site(id)
	_uncover(_view.spot_of(id))


## The army resting at a camp or a gate or working a deposit or a wreck, or {}.
func _holder(site: Dictionary) -> Dictionary:
	if site["kind"] in ["camp", "deposit", "gate", "wreck"]:
		for march: Dictionary in _empire.marches():
			if march["phase"] == "busy" and march["order"] in ["camp", "gather", "hold"] and int(march["to"][0]) == int(site["x"]) and int(march["to"][1]) == int(site["y"]):
				return march
	return {}


func open_ground(tile: Vector2i) -> void:
	if _hud.card_open():  # the first tap beside a card puts it away
		close()
		return
	_forget()
	_tile = tile
	_hud.show_ground(tile, _tiles_away(tile))
	_view.pick_tile(tile)
	_uncover(_view.spot_at(tile))


## at: the place of yours it holds, if it was opened from there.
func open_march(id: Variant, at: String = "") -> void:
	var march: Dictionary = _view.find_march(id)
	if march.is_empty():
		return
	_forget()
	_march = id
	var orders: Array = []
	var refused: Dictionary = {}
	if not at.is_empty() and _empire.preview("reinforce", at, {})["blocked"] != "bad_target":
		var why: String = _empire.preview("reinforce", at, {})["blocked"]
		_site = at
		orders = ["reinforce"]
		if why not in ["", "empty_army"]:
			refused["reinforce"] = S.t("reason." + why)
	elif _view.whose_march(march) == WorldArt.RIVAL and _empire.ORDERS.has("ambush"):
		var why: String = _empire.preview("ambush", str(id), {})["blocked"]
		if why != "bad_target":
			orders = ["ambush"]
			if why not in ["", "empty_army"]:
				refused["ambush"] = S.t("reason." + why)
	_hud.show_march(march, _view.whose_march(march), _view.incoming.has(id), _place(march, "from"), _place(march, "to"),
			WorldArt.leader(_config, march.get("army", {})), EmpireRun.now(), _view.sites.get(march.get("to_site", ""), {}), orders, refused)
	_view.pick_march(id)
	_view.show_marches(_on_the_way(), EmpireRun.now())
	_uncover(_view.where(march, _clock))


## An order from the card. A scout needs no army and leaves at once.
func choose_army(order: String) -> void:
	_order = order
	if order == "scout":
		_send({})
		return
	var home: Dictionary = {}
	var troops: Dictionary = _empire.troops()
	for id: String in _config.unit_ids():
		if int(troops.get(id, {}).get("home", 0)) > 0:
			home[id] = int(troops[id]["home"])
	var prey: Dictionary = _view.find_march(_march) if order == "ambush" else {}
	var target: String = S.t("world.march.way", [_place(prey, "from"), _place(prey, "to")]) if not prey.is_empty() else S.t("world.ground_at", [_tile.x, _tile.y, _tiles_away(_tile)]) if _site.is_empty() else WorldText.site_name(_view.sites[_site])
	_hud.show_army(order, target, home, _last_army, _empire.commanders().filter(func(one: Dictionary) -> bool: return String(one["busy"]).is_empty()))
	_preview()
	_uncover(_view.where(prey, _clock) if not prey.is_empty() else _view.spot_of(_site) if not _site.is_empty() else _view.spot_at(_tile))


func _preview() -> void:
	var said: Dictionary = _empire.preview(_order, _target(), _hud.army, _hud.commander)
	var why: String = String(said.get("blocked", ""))
	_hud.show_preview(said, EmpireRun.now(), S.t("reason." + why) if not why.is_empty() else "")
	_hud.show_risks(_risks(said) if not _hud.army.is_empty() else [])
	var around: Dictionary = _detour.find(_empire, _order, _target(), _hud.army, int(said["seconds"]))
	_hud.show_detour(_detour_words(around), around.get("camp", ""))


## "Cinder Hold's camp blocks the short way: 16 min longer", or "" if the way is open.
func _detour_words(around: Dictionary) -> String:
	if around.is_empty():
		return ""
	var who: String = WorldText.site_name(_view.sites[around["owner"]]) if _view.sites.has(around["owner"]) else S.t("site.rival")
	if int(around["seconds"]) < 0:
		return S.t("world.detour.shut", [who])
	return S.t("world.detour.more" if int(around["more"]) > 0 else "world.detour", [who, maxi(1, roundi(int(around["seconds"]) / 60.0))])


## The honest warnings about sending this army: what waits for it, and what home is left with.
func _risks(said: Dictionary) -> Array:
	var out: Array = []
	var now: int = EmpireRun.now()
	if _order == "attack":
		var known: Dictionary = _view.sites[_site].get("known", {}) if _view.sites.has(_site) else {}
		var odds: int = int(said.get("odds_bp", -1))
		if known.is_empty() and odds < 0:
			out.append([S.t("world.risk.unscouted"), Palette.RIVAL])
		elif WorldHud._is_stale(known, now):
			out.append([S.t("world.stale", [(now - int(known["at"])) / 60]), Palette.RIVAL])
		if odds >= 0:
			out.append(_odds(odds))
	elif _order == "ambush":
		var odds: int = int(said.get("odds_bp", -1))
		out.append(_odds(odds) if odds >= 0 else [S.t("world.risk.unseen"), Palette.RIVAL])
	var foe: Dictionary = {}
	if _order == "attack":
		foe = _foe(_site)
	elif _order == "ambush":
		foe = _view.sites.get(str(_view.find_march(_march).get("owner", "")), {})
	if str(foe.get("kind", "")) == "rival":
		var ranks: Array = _rank_against(foe)
		if not ranks.is_empty():
			out.append(ranks)
		var stake: Array = Rank.stake(said, int(foe["level"]))
		if not stake.is_empty() and not (_order == "ambush" and (said.get("honors", {}) as Dictionary).is_empty()):
			out.append(stake + [0])
	var anger: Array = Enemies.warning(said.get("makes_enemy", {}))
	if not anger.is_empty():
		out.append(anger)
	var left: int = 0
	var troops: Dictionary = _empire.troops()
	for id: String in _config.unit_ids():
		left += (int(troops.get(id, {}).get("home", 0)) - int(_hud.army.get(id, 0))) * _config.unit(id).supply
	var soonest: int = 0
	for id: Variant in _view.incoming:
		var one: Dictionary = _view.find_march(id)
		var lands: int = int(one["arrives"])
		if one["order"] != "attack":  # after an army of yours, not your base
			continue
		soonest = lands if soonest == 0 else mini(soonest, lands)
	if soonest > 0:
		out.append([S.t("world.risk.attacked", [Clock.ticking(maxi(0, soonest - now)), left]), Palette.DANGER])
	elif left <= 0:
		out.append([S.t("world.risk.empty_home"), Palette.DANGER])
	else:
		out.append([S.t("world.risk.home", [left]), Palette.MUTED])
	return out


## The rival an attack on a site is up against, or {}.
func _foe(id: String) -> Dictionary:
	var site: Dictionary = _view.sites.get(id, {})
	if site.is_empty() or site["kind"] == "rival":
		return site
	var there: Dictionary = _view.sites.get(str(_holder(site).get("owner", "")), {})
	return there if str(there.get("kind", "")) == "rival" else {}


## Your veteran rank against theirs: [text, color, their rank], or [].
func _rank_against(foe: Dictionary) -> Array:
	if int(foe.get("rank", 0)) <= 0:
		return []
	return Rank.against(int(_empire.veteran()["rank"]), int(foe["rank"])) + [int(foe["rank"])]


## What an army's strength against theirs (10000 is even) comes to, in words.
static func _odds(odds: int) -> Array:
	var grade: int = 0 if odds >= 13000 else 1 if odds >= 10000 else 2 if odds >= 5000 else 3
	return [S.t("world.odds." + ["strong", "even", "against", "crushed"][grade]), [Palette.YOU, Palette.TEXT, Palette.RIVAL, Palette.DANGER][grade]]


func _send(army: Dictionary) -> void:
	var refused: String = EmpireRun.command("send", [_order, _target(), army.duplicate(), "" if army.is_empty() else _hud.commander])
	if not refused.is_empty():
		_refuse(refused)
		return
	if not army.is_empty():
		_last_army = army.duplicate()
		SaveFile.write(last_army_path, {"army": _last_army})
	_say(S.t("world.sent." + _order))
	close()
	_refresh()


func _recall(id: Variant) -> void:
	var refused: String = EmpireRun.command("recall", [id])
	if not refused.is_empty():
		_refuse(refused)
		return
	_say(S.t("world.recalled"))
	close()
	_refresh()


## What an order aims at: a site's id, an army's id, or a tile as [x, y].
func _target() -> Variant:
	if _order == "ambush":
		return str(_march)
	return _site if not _site.is_empty() else [_tile.x, _tile.y]


func _tiles_away(tile: Vector2i) -> int:
	if not _view.sites.has(_view.home_id):
		return 0
	var home: Dictionary = _view.sites[_view.home_id]
	return roundi(Vector2(tile).distance_to(Vector2(float(home["x"]), float(home["y"]))))


func _place(march: Dictionary, end: String) -> String:
	var id: String = march.get(end + "_site", "")
	return WorldText.site_name(_view.sites[id]) if _view.sites.has(id) else S.t("world.tile", [int(march[end][0]), int(march[end][1])])


## Slides the map so a spot sits in the middle of what the card leaves open.
func _uncover(spot: Vector2) -> void:
	await get_tree().process_frame  # the card knows its height once it's laid out
	if not _hud.card_open():
		return
	var tall: float = get_viewport_rect().size.y
	_view.go_to(spot, tall / 2.0 - (WorldHud.TOP + tall - _hud.card_height()) / 2.0)


func _refuse(reason: String) -> void:
	if _shell != null:
		_shell.call("refuse", reason)
	else:
		push_warning("empire: " + reason)


func _say(text: String) -> void:
	if _shell != null:
		_shell.call("toast", text)


func _read_last_army() -> Dictionary:
	var army: Dictionary = {}
	var saved: Variant = SaveFile.read(last_army_path).get("army")
	if typeof(saved) == TYPE_DICTIONARY:
		for id: String in saved:
			if _config.unit_ids().has(id) and typeof(saved[id]) in [TYPE_INT, TYPE_FLOAT]:
				army[id] = maxi(0, int(saved[id]))
	return army
