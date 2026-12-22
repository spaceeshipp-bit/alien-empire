extends RefCounted
## A simple builder for recordings and the replay check: the stage's reference
## layout in order, then upgrades in the same order, one command a tick, only
## when the credits allow, so no command is ever refused. tools/wave_pressure.py
## plays the same way.


static func turn(battle: RefCounted, config: RefCounted, map: Node2D, layout: Array) -> void:
	var credits: int = battle.credits_x100
	for place: Dictionary in layout:
		var tile := Vector2i(int(place["tile"][0]), int(place["tile"][1]))
		if map.tower_at(tile).is_empty() and not _queued_this_tick(battle, tile):
			if credits >= config.tower(String(place["tower"])).cost_credits * 100:
				battle.queue_command("place", tile, String(place["tower"]))
			return
	for place: Dictionary in layout:
		var tile := Vector2i(int(place["tile"][0]), int(place["tile"][1]))
		var cost: int = int(map.tower_at(tile).get("upgrade_cost_x100", -1))
		if cost >= 0:
			if credits >= cost and not _queued_this_tick(battle, tile):
				battle.queue_command("upgrade", tile)
			return


static func _queued_this_tick(battle: RefCounted, tile: Vector2i) -> bool:
	for c: Dictionary in battle.command_log():
		var at: Array = c["args"].get("tile", [])
		if int(c["tick"]) >= battle.tick and not at.is_empty() and int(at[0]) == tile.x and int(at[1]) == tile.y:
			return true
	return false
