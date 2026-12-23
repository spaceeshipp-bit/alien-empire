extends RefCounted
## Which guild each colony belongs to. The player and the guildmates are "ours".
## Rivals are split by where they live, going round the middle of the map, into
## guilds of equal size. A colony keeps its guild when it has to move. e is the empire.

const HOME := "home"
const OURS := "ours"


## Gives every rival a guild. Done once, for a new map or a save from before there were guilds.
static func found(e: RefCounted) -> void:
	var ids: Array = e._index.of_kind("rival")
	if ids.is_empty() or e._s["sites"][ids[0]].has("guild"):
		return
	var w: int = int(e._c["map"]["width"]) / 2
	var h: int = int(e._c["map"]["height"]) / 2
	var at: Dictionary = {}
	for id: String in ids:
		at[id] = [int(e._s["sites"][id]["x"]) - w, int(e._s["sites"][id]["y"]) - h]
	ids.sort_custom(func(a: String, b: String) -> bool:
		var half_a: int = _half(at[a])
		var half_b: int = _half(at[b])
		if half_a != half_b:
			return half_a < half_b
		var turn: int = int(at[a][0]) * int(at[b][1]) - int(at[a][1]) * int(at[b][0])
		return turn > 0 or (turn == 0 and a < b))
	var count: int = maxi((ids.size() + int(e._c["guilds"]["size"]) / 2) / int(e._c["guilds"]["size"]), 2)
	for i in ids.size():
		e._s["sites"][ids[i]]["guild"] = "g%d" % (i * count / ids.size() + 1)


static func _half(at: Array) -> int:
	return 0 if int(at[1]) > 0 or (int(at[1]) == 0 and int(at[0]) > 0) else 1


## The guild an owner of marches belongs to, or "" for the Chorus and anything else.
static func of(e: RefCounted, owner: String) -> String:
	if owner == HOME:
		return OURS
	var site: Dictionary = e._s["sites"].get(owner, {})
	match String(site.get("kind", "")):
		"guild":
			return OURS
		"rival":
			return site.get("guild", owner)
	return ""


## {guild: [member site ids]}, in a fixed order. The player isn't in it.
static func members(e: RefCounted) -> Dictionary:
	if e._members.is_empty():
		e._members[OURS] = e._index.of_kind("guild")
		for id: String in e._index.of_kind("rival"):
			var guild: String = of(e, id)
			if not e._members.has(guild):
				e._members[guild] = []
			e._members[guild].append(id)
	return e._members


static func name_of(e: RefCounted, guild: String) -> String:
	if guild == "" or guild == OURS:
		return ""
	var names: Array = e._c["guilds"]["names"]
	var n: int = int(guild.lstrip("g")) - 1
	return names[n % names.size()] + (" %d" % (n / names.size() + 1) if n >= names.size() else "")


static func list(e: RefCounted) -> Array:
	var out: Array = []
	var all: Dictionary = members(e)
	for guild: String in all:
		var supply: int = e._army_supply() if guild == OURS else 0
		var level: int = e.nexus() if guild == OURS else 0
		for id: String in all[guild]:
			var site: Dictionary = e._s["sites"][id]
			supply += e._supply_of(site["units"])
			for march: Dictionary in e._index.marches_by(id):
				supply += e._supply_of(march["army"])
			level += int(site["level"])
		var count: int = all[guild].size() + (1 if guild == OURS else 0)
		out.append({"id": guild, "name": name_of(e, guild), "members": count, "supply": supply, "level": level / maxi(count, 1), "throne": e.Wars.throne_of(e, guild)})
	return out
