extends RefCounted
## Camps on bridges make a march longer: whose camp is in the way, and what going around costs. The
## two ways are looked for once for each target and each set of blocked bridges; after that an army's
## time follows from their lengths alone.

const HOME := "home"

var _key: Array = []
var _open: int = 0  # the short way's length, tiles x100
var _shut: Array = []  # the bridges on it that are closed, the first one met first


## {"camp", "owner", "more": other camps on the short way, "seconds": how much longer it takes, -1 if there's no way
## around}, or {} if nobody is in the way. target: a site's id or a tile. seconds: what the empire says the march takes.
func find(e: RefCounted, order: String, target: Variant, army: Dictionary, seconds: int) -> Dictionary:
	if order in ["scout", "ambush"]:  # scouts pass every bridge; an ambush goes where the prey does
		return {}
	var to: Array = target if target is Array else e._spot(target) if not e._site(target).is_empty() else []
	var closed: Array = e.Roads.closed_to(e, HOME)
	if to.is_empty() or closed.is_empty():
		return {}
	var from: Array = e._spot(HOME)
	if _key != [from, to, closed]:
		_key = [from, to.duplicate(), closed]
		_look(e, from, to, closed)
	if _shut.is_empty():
		return {}
	var bridge: Dictionary = e.Roads.net(e)["bridges"][_shut[0]]
	var camp: String = e._site_at([bridge["x"], bridge["y"]])
	var out: Dictionary = {"camp": camp, "owner": e._site(camp)["owner"], "more": _shut.size() - 1, "seconds": -1}
	if seconds > 0:
		out["seconds"] = seconds - e._travel_s(HOME, order, from, to, army, _open)
	return {} if out["seconds"] == 0 else out


func _look(e: RefCounted, from: Array, to: Array, closed: Array) -> void:
	var way: Dictionary = e.Roads.way(e, from, to, [])
	_open = int(way.get("length", 0))
	var path: Array = way.get("path", [])
	var net: Dictionary = e.Roads.net(e)
	var met: Array = []
	for i: int in closed:
		var end: int = net["bridges"][i]["ends"]
		var a: int = path.find(e.Roads._thousandths(net["points"][end]))
		var b: int = path.find(e.Roads._thousandths(net["points"][end + 1]))
		if a < 0 or b < 0:  # not on the way, or it ends on the bridge: the camp there is the target
			continue
		met.append([mini(a, b), i])
	met.sort()
	_shut = met.map(func(one: Array) -> int: return one[1])
