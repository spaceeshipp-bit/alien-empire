extends RefCounted
## Rivals the player made an enemy of, in words (docs/milestones/EMPIRE.md, D-064). The rules are in empire/empire.gd and rivals.gd.

const EmpireRun := preload("res://game/empire_run.gd")
const Clock := preload("res://game/base/clock.gd")
const Palette := preload("res://art/palette.gd")
const S := preload("res://game/strings.gd")


## How a rival stands to the player, as world() tells it: 0 for no quarrel, 1 for an enemy, 2 for a sworn one.
static func grade(site: Dictionary) -> int:
	return 0 if int(site.get("enemy_until", 0)) <= EmpireRun.now() else 2 if bool(site.get("sworn", false)) else 1


## What an attack does to the peace: [text, color], or [] when nobody minds. made: preview()["makes_enemy"].
static func warning(made: Dictionary) -> Array:
	if made.is_empty():
		return []
	var lasts: String = Clock.short(int(made["until"]) - EmpireRun.now() + 59)
	var more: int = int(made["sworn_after"]) - 1  # after this one
	if more < 0:
		return [S.t("enemy.sworn_again", [made["name"], lasts]), Palette.DANGER]
	if more == 0:
		return [S.t("enemy.sworn_now", [made["name"], int(made["brings_supply"])]), Palette.DANGER]
	return [S.t("enemy.again" if made["already"] else "enemy.makes", [made["name"], lasts]) + " " + _more(more), Palette.RIVAL]


## For a rival's own card: [text, color], or [] while there's no quarrel.
static func standing(site: Dictionary, made: Dictionary) -> Array:
	var is_now: int = grade(site)
	if is_now == 0:
		return []
	var lasts: String = Clock.short(int(site["enemy_until"]) - EmpireRun.now() + 59)
	if is_now == 2:
		var empire: RefCounted = EmpireRun.current()
		return [S.t("enemy.sworn", [lasts, empire.Rivals.sworn_supply(empire, str(site["id"]))]), Palette.DANGER]
	var more: int = int(made.get("sworn_after", 0))
	return [(S.t("enemy.is", [lasts]) + (" " + _more(more) if more > 0 else "")), Palette.RIVAL]


static func _more(attacks: int) -> String:
	return S.t("enemy.more_one") if attacks == 1 else S.t("enemy.more", [attacks])
