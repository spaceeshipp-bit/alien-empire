extends Node2D
## What both looks of the map share: whose is what, who's on the way to attack you, and the signals
## scenes/world.gd listens to. The new look is game/region/region_view.gd, the old one
## world_view.gd, kept until a phone has proved the new one.

signal tapped(at: Vector2)
signal site_tapped(site_id: String)
signal march_tapped(march_id: Variant)
signal battle_tapped(report_id: String)
signal ground_tapped(tile: Vector2i)

const WorldArt := preload("res://game/world/world_art.gd")
const WorldText := preload("res://game/world/world_text.gd")

var config: RefCounted
var sites: Dictionary = {}  # id -> site
var owners: Dictionary = {}  # site id of a base -> "yours", "guild" or "rival"
var home_id: String = ""
## Ids of armies on their way to attack you.
var incoming: Array = []
## Parts of the screen that buttons cover: no sign goes there.
var covered: Array = []
var _marches: Array = []


func _take_sites(map: Dictionary) -> void:
	sites.clear()
	owners.clear()
	for site: Dictionary in map["sites"]:
		sites[String(site["id"])] = site
		if site["kind"] in ["home", "guild", "rival"]:
			owners[String(site["id"])] = WorldArt.whose_site(site, owners)
			if site["kind"] == "home":
				home_id = site["id"]


func _take_marches(marches: Array) -> void:
	_marches = marches
	incoming.clear()
	var mine: Dictionary = {}  # tiles where your armies stand
	for march: Dictionary in marches:
		if whose_march(march) == WorldArt.YOURS and march["phase"] == "busy":
			mine[Vector2i(int(march["to"][0]), int(march["to"][1]))] = true
	for march: Dictionary in marches:
		var to: String = march.get("to_site", "")
		if march["phase"] != "out" or march.get("turns", false) or whose_march(march) not in [WorldArt.RIVAL, WorldArt.CHORUS]:
			continue
		if march["order"] == "ambush":
			if whose_march(find_march(march.get("to_march"))) == WorldArt.YOURS:
				incoming.append(march["id"])
		elif march["order"] == "attack":
			if to == home_id or sites.has(to) and site_owner(to) == WorldArt.YOURS or mine.has(Vector2i(int(march["to"][0]), int(march["to"][1]))):
				incoming.append(march["id"])


func whose_march(march: Dictionary) -> String:
	if march.is_empty():
		return ""
	var owner_id: String = str(march["owner"])
	if owner_id == WorldArt.CHORUS:
		return WorldArt.CHORUS
	return owners.get(owner_id, WorldArt.YOURS if owner_id in ["", "you", "player"] else WorldArt.RIVAL)


func site_owner(id: String) -> String:
	return WorldArt.whose_site(sites[id], owners) if sites.has(id) else ""


## The wars for the thrones, where the map draws them.
func show_thrones(_rows: Array, _now: int) -> void:
	pass


func find_march(id: Variant) -> Dictionary:
	for one: Dictionary in _marches:
		if one["id"] == id:
			return one
	return {}
