extends RefCounted
## What things on the sector map are called.

const S := preload("res://game/strings.gd")
const WorldArt := preload("res://game/world/world_art.gd")


static func site_name(site: Dictionary) -> String:
	var given: String = site.get("name", "")
	match String(site["kind"]):
		"home":
			return S.t("world.home")
		"deposit":
			return S.t("world.deposit." + site.get("resource", "alloy"))
		"monster":
			return S.t("enemy." + WorldArt.monster(site))
		"nest", "rift", "camp":
			return S.t("world.kind." + site["kind"])
		"wreck":
			return S.t("world.wreck." + String(site["piece"]))
		"citadel":
			return S.t("world." + String(site["id"]))
	return given if not given.is_empty() else S.t("world.kind." + site["kind"])


## Whose it is, in words: every color on the map can be read as text too.
static func whose(site: Dictionary, side: String) -> String:
	if site["kind"] == "rival":
		return S.t("world.rival_ai")  # rivals run by the game are never passed off as people
	if site["kind"] == "citadel":
		return S.t("world.sealed")
	if side == WorldArt.NOBODY:
		return S.t("world.whose.nobody")
	return S.t("world.whose." + side)


## When an army is next due: at its goal, done with what it's doing there, or home.
static func due(march: Dictionary) -> int:
	return int(march.get("ends", march["arrives"])) if march["phase"] == "busy" else int(march["arrives"])
