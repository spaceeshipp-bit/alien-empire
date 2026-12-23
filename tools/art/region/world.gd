extends SceneTree
## Takes the picture of the whole world from straight above, out of the very land the map shows, so
## that the farthest zoom never lies. Run it again when the map in config/balance/empire.json or the shape
## of the land changes, then finish.py with the picture it wrote:
## godot --path client --script <repo>/tools/art/region/world.gd -- <world.png>

const SIDE := 2048

var _frames: int = 0
var _view := SubViewport.new()


func _initialize() -> void:
	var run: GDScript = load("res://game/empire_run.gd")
	run.call("close", "user://world_picture.json")
	run.call("reset")
	var map: Dictionary = run.call("current").world()
	map["regions"] = run.call("rules")["map"]["regions"]
	var region: Node2D = (load("res://game/region/region_view.gd") as GDScript).new()
	region.setup(null, map)
	var land: Node3D = region.land
	region.remove_child(land)
	_view.size = Vector2i(SIDE, SIDE)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(land)
	var piece: float = land.PIECE
	var across: int = int(ceilf(float(map["width"]) * 128.0 / piece))
	for y in across:
		for x in across:
			var at := Vector2i(x, y)
			var made: Dictionary = land._form.build(at, 16, land.around(at, 16))
			if (made["order"] as PackedInt32Array).is_empty():
				continue
			var body := MeshInstance3D.new()
			body.mesh = land._mesh(made["points"], made["uvs"], made["colors"], made["order"])
			body.material_override = land._paint
			land.add_child(body)
	for y in across / 4 + 1:
		for x in across / 4 + 1:
			land._lay_roads(Vector2i(x, y), 130.0, 420.0)
	var wide: float = float(map["width"]) * 128.0
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = wide
	eye.far = 20000.0
	eye.position = Vector3(wide / 2.0, 9000.0, wide / 2.0)
	eye.rotation = Vector3(-PI / 2.0, 0, 0)
	land.add_child(eye)
	eye.current = true
	land._abyss.position = Vector3(wide / 2.0, -700.0, wide / 2.0)
	land._sky.visible = false
	for one: ShaderMaterial in land._materials:
		one.set_shader_parameter("middle", 9000.0)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false
	_view.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	return true
