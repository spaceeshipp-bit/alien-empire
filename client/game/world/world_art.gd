extends RefCounted
## The sector map's sprites, colors and small rules of who is who (docs/ART.md, "The
## sector map"). Whose something is always shows twice: by color, and by the shape of its badge.

const EmpireRun := preload("res://game/empire_run.gd")
const Art := preload("res://game/art.gd")
const Palette := preload("res://art/palette.gd")

const DIR := "res://art/world/"
const YOURS := "yours"
const GUILD := "guild"
const RIVAL := "rival"
const CHORUS := "chorus"
const NOBODY := ""

## A colony's look changes at these levels.
const TIER_LEVELS := [1, 4, 8, 12]
## How many tiles wide each colony sprite is drawn, and the other sites' share of their own size.
const COLONY_SCALE := 1.12
const COLONY_REACH := [62.0, 84.0, 100.0, 118.0]  # half their width as drawn, in pixels at zoom 1
const SITE_SCALE := {"camp": 0.95, "nest": 1.0, "deposit": 0.95, "rift": 1.05, "monster": 1.0}
const BIG_NEST := 6
## The lights of units and armies: stronger than the signs' colors, and the guild's greener, as steel around them mutes all three.
const LIGHTS := {"yours": Color(0.36, 0.92, 1.0), "guild": Color(0.26, 0.98, 0.42), "rival": Color(1.0, 0.56, 0.08), "chorus": Color(0.75, 0.4, 1.0)}

## Turns the cyan of what's yours into the guild's teal green, and its pale plating with it.
const GUILD_SHADER := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lit = max(0.0, min(c.g, c.b) - c.r - 0.03);
	vec3 teal = c.rgb + lit * vec3(-0.35, -0.02, -0.72);
	float top = max(c.r, max(c.g, c.b));
	float gray = 1.0 - smoothstep(0.12, 0.42, (top - min(c.r, min(c.g, c.b))) / max(top, 0.001));
	teal = mix(teal, vec3(top) * vec3(0.5, 0.92, 0.78), gray * smoothstep(0.3, 0.62, top) * 0.7);
	COLOR = vec4(max(teal, vec3(0.0)), c.a) * tint;
}"

static var _guild: ShaderMaterial = null


static func material(whose: String) -> ShaderMaterial:
	if whose != GUILD:
		return Art.livery(Art.RIVAL if whose == RIVAL else Art.YOURS)
	if _guild == null:
		_guild = ShaderMaterial.new()
		_guild.shader = Shader.new()
		_guild.shader.code = GUILD_SHADER
	return _guild


static func color(whose: String) -> Color:
	match whose:
		YOURS:
			return Palette.YOU
		GUILD:
			return Palette.CLAN
		RIVAL:
			return Palette.RIVAL
		CHORUS:
			return Palette.HIVE
	return Palette.TEXT


static func icon(id: String) -> Texture2D:
	return Art.texture(DIR + "icons/%s.svg" % {"hold": "camp", "siege": "attack"}.get(id, id))  # troops holding a gate camp there


## Whose a site is. owners: site id of a base -> "yours", "guild" or "rival", for camps
## and for deposits someone is gathering at.
static func whose_site(site: Dictionary, owners: Dictionary) -> String:
	match String(site["kind"]):
		"home":
			return YOURS
		"guild":
			return GUILD
		"rival":
			return RIVAL
		"nest", "monster", "rift":
			return CHORUS
		"camp":
			return owners.get(String(site.get("owner", "")), YOURS)
		"deposit":
			return owners.get(String(site.get("owner", "")), NOBODY)
		"gate", "wreck":  # the Chorus holds it until someone takes it
			return owners.get(String(site.get("owner", "")), CHORUS)
		"citadel":
			return NOBODY
	return NOBODY


static func colony_tier(level: int) -> int:
	var tier: int = 1
	for i in TIER_LEVELS.size():
		if level >= TIER_LEVELS[i]:
			tier = i + 1
	return tier


static func site_texture(site: Dictionary) -> Texture2D:
	match String(site["kind"]):
		"home", "rival", "guild":
			return Art.texture(DIR + "colony_%d.svg" % colony_tier(int(site["level"])))
		"nest":
			return Art.texture(DIR + ("nest_2.svg" if int(site["level"]) >= BIG_NEST else "nest_1.svg"))
		"deposit":
			return Art.texture(DIR + "deposit_%s.svg" % site.get("resource", "alloy"))
		"monster":
			return Art.alien(monster(site))
		"rift":
			return Art.texture(DIR + "rift.svg")
	return Art.texture(DIR + "camp.svg")


static func monster(site: Dictionary) -> String:
	var id: String = site.get("alien", "")
	return id if Palette.ALIEN_SCALE[Art.FACTION].has(id) else "carapace_brute"


## The Sprite2D scale for a site, with a tile tile_px wide.
static func site_scale(site: Dictionary, tile_px: float) -> float:
	var share: float = COLONY_SCALE if site["kind"] in ["home", "rival", "guild"] else float(SITE_SCALE.get(site["kind"], 1.0))
	if site["kind"] == "monster":
		share *= Art.alien_scale(monster(site))
	return Art.sprite_scale(tile_px) * share


## The unit that stands for an army: the one that takes most of its supply. "" when it's not known.
static func leader(config: RefCounted, army: Dictionary) -> String:
	var best: String = ""
	var most: int = 0
	for id: String in army:
		if config != null and not config.unit_ids().has(id):
			continue
		var weighs: int = int(army[id]) * EmpireRun.supply(id)
		if weighs > most:
			most = weighs
			best = id
	return best
