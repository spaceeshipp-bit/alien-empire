extends Node2D
## A fight, played where it happened: the two armies fire for a few seconds, units
## fall and the counts run down, then a mark says who won. It's a replay. The rules
## settled the fight before this starts, and everything that counts here is read from the
## report: who was there, who fell and who won. Only the shots in between are for show.
## It keeps its size on the screen, and lives only as long as it plays.
## The machines are those that march on the map (columns.gd).

signal finished

const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")
const Detail := preload("res://game/detail.gd")
const S := preload("res://game/strings.gd")
const WorldArt := preload("res://game/world/world_art.gd")
const Columns := preload("res://game/region/columns.gd")
const Land := preload("res://game/region/land.gd")
const Rank := preload("res://game/base/rank.gd")

const FIGHT_S := 4.2
const MARK_S := 3.0  # how long the result stays
const FADE_S := 0.4
const MOST := 7  # pictures a side, however big the army
const PICTURE := 50.0  # with the room around a machine
const BEAST := -1  # an alien
const APART := 100.0  # between the two armies, in pixels
const SHOT_S := 0.16
const FLASH_S := 0.22
const SMOKE_S := 2.2
const SOOT := Color(0.05, 0.045, 0.045)
const ASH := Color(0.44, 0.41, 0.39)
const EMBER := Color(1.0, 0.36, 0.10)
const MUZZLE := Color(1.0, 0.86, 0.66)
## Where the losses fall in the fight: none at first, the last just before the end.
const LOSSES := Vector2(0.14, 0.94)

var report: Dictionary = {}
var _time: float = 0.0
var _sides: Array = []  # [yours, theirs]: {"color", "whose", "sent", "lost", "at", "pictures"}
var _layers: Array = []  # a layer for each side's pictures, as each has its own livery
var _sheet: Texture2D = load(Land.DIR + "vehicles.webp")
var _over := Node2D.new()
var _shots: Array = []  # [from, to, color, born]
var _bursts: Array = []  # [at, color, born, how large]
var _smoke: Array = []  # [at, born, how large]
var _rng := RandomNumberGenerator.new()
var _next_shot: float = 0.25
var _done: bool = false


## heading: the way the attacker came. them: whose the other side is. unit_ids: what counts as a unit
## of yours or a rival's; anything else in the report is a tower or an alien.
func play(new_report: Dictionary, heading: Vector2, them: String, unit_ids: PackedStringArray) -> void:
	report = new_report
	_rng.seed = hash(String(report["id"]))
	var way: Vector2 = heading.normalized() if heading.length() > 0.01 else Vector2.RIGHT
	for key: String in ["you", "them"]:
		var attacks: bool = (key == "you") == bool(report["attacking"])
		var whose: String = WorldArt.YOURS if key == "you" else them
		var side: Dictionary = _side(report["sides"][key], whose, -way * (APART if attacks else 4.0), way.orthogonal(), unit_ids)
		_sides.append(side)
		var layer := Node2D.new()
		layer.material = Columns.lamps()  # each side's lamps are tinted as they're drawn
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		side["ahead"] = way * (1.0 if attacks else -1.0)
		layer.draw.connect(_draw_army.bind(layer, side))
		if key == "them":
			layer.draw.connect(_draw_shots.bind(layer))
		add_child(layer)
		_layers.append(layer)
	_over.draw.connect(_draw_over)
	add_child(_over)


func fighting() -> bool:
	return _time < FIGHT_S


## How many a side ("you" or "them") still has at this point. It ends on the report's numbers.
func left(key: String) -> int:
	var side: Dictionary = _sides[0 if key == "you" else 1]
	return int(side["sent"]) - int(floor(float(side["lost"]) * _toll() + 0.0001))


## How much of the losses has happened yet, 0 to 1.
func _toll() -> float:
	return clampf((_time / FIGHT_S - LOSSES.x) / (LOSSES.y - LOSSES.x), 0.0, 1.0)


func _side(rows: Dictionary, whose: String, middle: Vector2, across: Vector2, unit_ids: PackedStringArray) -> Dictionary:
	var out: Dictionary = {"whose": whose, "color": WorldArt.color(whose), "sent": 0, "lost": 0, "at": middle, "pictures": []}
	var shares: Dictionary = pictures_of(rows)
	for id: String in rows:
		out["sent"] += int(rows[id]["sent"])
		out["lost"] += int(rows[id]["lost"])
	var total: int = 0
	for id: String in shares:
		total += shares[id]
	var ahead: Vector2 = across.orthogonal()
	var n: int = 0
	for id: String in shares:
		var kind: int = Columns.ROWS.get(id, 0) if unit_ids.has(id) else Columns.ROWS["turret"] if ResourceLoader.exists("res://art/towers/%s.svg" % id) else BEAST
		# As many pictures fall as the share that fell, but the last stands while anyone does.
		var lost: int = int(rows[id]["lost"])
		var sent: int = int(rows[id]["sent"])
		var fall: int = shares[id] if lost >= sent else mini(shares[id] - 1, roundi(float(shares[id]) * lost / sent))
		for i: int in shares[id]:
			var row: int = n % 2
			out["pictures"].append({"kind": kind, "size": Art.alien_scale(id) if kind == BEAST else 1.0, "fell": false, "falls_at": (i + _rng.randf_range(0.4, 1.0)) / fall if i < fall else INF,
				"at": middle + across * ((n / 2) - (total - 1) / 4.0) * 35.0 + across * (row - 0.5) * 17.0 + ahead * (row - 0.5) * 38.0})
			n += 1
	out["pictures"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)  # the near ones in front
	return out


## How many pictures stand for each kind: one each, and the rest by numbers, MOST in all.
static func pictures_of(rows: Dictionary) -> Dictionary:
	var ids: Array = rows.keys().filter(func(id: String) -> bool: return int(rows[id]["sent"]) > 0)
	ids.sort_custom(func(a: String, b: String) -> bool: return int(rows[a]["sent"]) > int(rows[b]["sent"]))
	var out: Dictionary = {}
	for id: String in ids.slice(0, MOST):
		out[id] = 1
	for i in MOST - out.size():
		var most: String = ""
		for id: String in out:  # whoever has the most units behind each picture gets the next
			if out[id] < int(rows[id]["sent"]) and (most.is_empty() or int(rows[id]["sent"]) * out[most] > int(rows[most]["sent"]) * out[id]):
				most = id
		if most.is_empty():
			break
		out[most] += 1
	return out


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time += delta
	_fight()
	if not fighting() and not _done:
		_done = true
		finished.emit()
	if _time > FIGHT_S + MARK_S:
		queue_free()
		return
	modulate.a = clampf((FIGHT_S + MARK_S - _time) / FADE_S, 0.0, 1.0)
	for layer: Node2D in _layers:
		layer.queue_redraw()
	_over.queue_redraw()


func _fight() -> void:
	_shots = _shots.filter(func(shot: Array) -> bool: return _time - shot[3] < SHOT_S)
	_bursts = _bursts.filter(func(burst: Array) -> bool: return _time - burst[2] < FLASH_S)
	_smoke = _smoke.filter(func(puff: Array) -> bool: return _time - puff[1] < SMOKE_S)
	for side: Dictionary in _sides:
		for one: Dictionary in side["pictures"]:
			if not one["fell"] and _toll() >= one["falls_at"]:
				one["fell"] = true
				_bursts.append([one["at"], MUZZLE, _time, 2.2])
				for i in 3 if Detail.low else 9:
					_smoke.append([one["at"] + Vector2(_rng.randf_range(-7, 7), _rng.randf_range(-4, 4)), _time + i * 0.2, _rng.randf_range(0.8, 1.3)])
	while fighting() and _next_shot < _time:
		_next_shot += _rng.randf_range(0.05, 0.13) * (2.0 if Detail.low else 1.0)
		var from: int = _rng.randi() % 2
		var shooters: Array = _standing(_sides[from])
		if shooters.is_empty():
			continue
		var targets: Array = _standing(_sides[1 - from])
		var a: Vector2 = shooters[_rng.randi() % shooters.size()]["at"]
		var b: Vector2 = targets[_rng.randi() % targets.size()]["at"] if not targets.is_empty() else _sides[1 - from]["at"]
		b += Vector2(_rng.randf_range(-9, 9), _rng.randf_range(-9, 9))
		_shots.append([a, b, WorldArt.LIGHTS[_sides[from]["whose"]], _time])
		_bursts.append([a + (b - a).normalized() * 13.0, MUZZLE, _time, 0.6])
		_bursts.append([b, MUZZLE, _time + SHOT_S * 0.9, 1.0])
		if _rng.randf() < 0.5:
			_smoke.append([b, _time + SHOT_S, 0.6])


static func _standing(side: Dictionary) -> Array:
	return side["pictures"].filter(func(one: Dictionary) -> bool: return not one["fell"])


func _draw_army(layer: Node2D, side: Dictionary) -> void:
	var come: float = 1.0 - pow(1.0 - clampf(_time / 0.35, 0.0, 1.0), 3.0)
	for one: Dictionary in _standing(side):
		var at: Vector2 = side["at"].lerp(one["at"], come)
		if one["kind"] == BEAST:
			Columns.draw_glow(layer, _sheet, at, PICTURE * 0.9, WorldArt.LIGHTS[WorldArt.CHORUS], 0.18 * come)
			Columns.draw_beast(layer, _sheet, at, PICTURE * clampf(one["size"], 0.8, 1.5), side["ahead"].x >= 0.0, Color(1.2, 1.1, 1.35, come))
		else:
			Columns.draw_glow(layer, _sheet, at, PICTURE * 0.9, WorldArt.LIGHTS[side["whose"]], 0.16 * come)
			Columns.draw_contact(layer, _sheet, at, PICTURE * Columns.SIZES[one["kind"]], come)
			Columns.draw_machine(layer, _sheet, at, PICTURE, one["kind"], Columns.turn_of(side["ahead"]), WorldArt.LIGHTS[side["whose"]], come)


## Smoke, then flashes and shots over both armies. All of it is the soft puff of the machines' own picture.
func _draw_shots(layer: Node2D) -> void:
	for puff: Array in _smoke:
		var age: float = (_time - puff[1]) / SMOKE_S
		if age < 0.0:
			continue
		var wide: float = (20.0 + 44.0 * age) * puff[2]
		_puff(layer, puff[0] + Vector2(9.0 * age, -34.0 * age) * puff[2], Vector2(wide, wide * 0.85), 0.0, Color(SOOT.lerp(ASH, smoothstep(0.05, 0.35, age)), 0.9 * minf(1.0, age * 8.0) * (1.0 - age * age)))
		if puff[2] > 0.7 and age < 0.4:  # what's under it still burns
			_puff(layer, puff[0], Vector2(15.0, 11.0), 0.0, _light(EMBER, 0.2 * (1.0 - age / 0.4)))
	for burst: Array in _bursts:
		var age: float = (_time - burst[2]) / FLASH_S
		if age < 0.0:
			continue
		var wide: float = (15.0 + 9.0 * age) * burst[3]
		_puff(layer, burst[0], Vector2(wide, wide * 0.8), 0.0, _light(burst[1], 0.9 * (1.0 - age)))
	for shot: Array in _shots:
		var way: Vector2 = shot[1] - shot[0]
		var at: Vector2 = shot[0] + way * clampf((_time - shot[3]) / SHOT_S, 0.0, 1.0)
		_puff(layer, at, Vector2(26.0, 9.0), way.angle(), _light(shot[2], 0.8))
		_puff(layer, at, Vector2(15.0, 3.6), way.angle(), _light(Color.WHITE, 1.0))
	layer.draw_set_transform(Vector2.ZERO)


static func _light(color: Color, strong: float) -> Color:
	return Color(color.r + Columns.LIGHT, color.g + Columns.LIGHT, color.b + Columns.LIGHT, strong)


func _puff(layer: Node2D, at: Vector2, size: Vector2, turn: float, color: Color) -> void:
	layer.draw_set_transform(at, turn)
	layer.draw_texture_rect_region(_sheet, Rect2(-size / 2.0, size), Rect2(0, Columns.CELL * Columns.EXTRAS, Columns.CELL, Columns.CELL), color)


func _draw_over() -> void:
	if fighting():
		_draw_counts()
	else:
		_draw_result()


## What its plate covers, for others to stay clear of.
func plate() -> Rect2:
	var top: float = _top()
	var tall: float = 74.0 if int(report.get("honors", 0)) == 0 else 100.0
	return Rect2(position + Vector2(-125, top - tall) * scale, Vector2(250, tall) * scale)


## Above whoever stands highest.
func _top() -> float:
	var top: float = -40.0
	for side: Dictionary in _sides:
		for one: Dictionary in side["pictures"]:
			top = minf(top, one["at"].y)
	return top - 34.0


## The ground the armies stand on.
func field() -> Rect2:
	var out := Rect2(_sides[0]["at"], Vector2.ZERO)
	for side: Dictionary in _sides:
		for one: Dictionary in side["pictures"]:
			out = out.expand(one["at"])
	out = out.grow(PICTURE * 0.4)
	return Rect2(position + out.position * scale, out.size * scale)


## A dark plate over both armies.
func _plate(wide: float, tall: float, edge: Color) -> Rect2:
	var top: float = _top()
	var frame := Rect2(-wide / 2.0, top - tall, wide, tall)
	_over.draw_rect(frame, Color(0.03, 0.05, 0.1, 0.94))
	_over.draw_rect(frame, edge, false, 2.0)
	return frame


func _draw_counts() -> void:
	var font: Font = ThemeDB.fallback_font
	var frame: Rect2 = _plate(210.0, 40.0, Palette.DANGER)
	var middle: float = frame.get_center().y
	_over.draw_texture_rect(WorldArt.icon("attack"), Rect2(-13, middle - 13, 26, 26), false, Palette.DANGER)
	for i in 2:
		var side: Dictionary = _sides[i]
		var way: float = -1.0 if i == 0 else 1.0
		_over.draw_texture_rect(WorldArt.icon(side["whose"]), Rect2(way * 86.0 - 11.0, middle - 11, 22, 22), false, side["color"])
		_over.draw_string(font, Vector2(way * 45.0 - 30.0, middle + 9.0), str(left("you" if i == 0 else "them")), HORIZONTAL_ALIGNMENT_CENTER, 60, 25, side["color"].lightened(0.3))


func _draw_result() -> void:
	var font: Font = ThemeDB.fallback_font
	var won: bool = report["won"]
	var color: Color = Palette.YOU if won else Palette.DANGER
	var honors: int = int(report.get("honors", 0))
	var frame: Rect2 = _plate(250.0, 74.0 if honors == 0 else 100.0, color)
	_over.draw_string(font, frame.position + Vector2(0, 36), S.t("world.won" if won else "world.lost"), HORIZONTAL_ALIGNMENT_CENTER, frame.size.x, 30, color.lightened(0.35))
	_over.draw_string(font, frame.position + Vector2(0, 62), S.t("world.fight_lost", [int(_sides[0]["lost"]), int(_sides[1]["lost"])]), HORIZONTAL_ALIGNMENT_CENTER, frame.size.x, 18, Palette.TEXT)
	if honors != 0:
		_over.draw_string(font, frame.position + Vector2(0, 89), Rank.earned(honors), HORIZONTAL_ALIGNMENT_CENTER, frame.size.x, 22, Palette.EYE if honors > 0 else Palette.RIVAL)
