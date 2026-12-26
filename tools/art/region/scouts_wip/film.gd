extends Node
## --kind name --sheet png --out prefix --film frames --speed times --from land --eye land --zoom z
const E = preload("res://game/empire_run.gd")
const C = preload("res://game/region/columns.gd")
func a(f: String, d: String) -> String:
	var r := OS.get_cmdline_user_args()
	var i := r.find(f)
	return r[i + 1] if i >= 0 else d
func _ready() -> void:
	E.close("user://zz.json"); E.reset()
	E.current().new_game(E.config(), int(a("--seed", "3")), E.now())
	E.mark_done("guide_closed")
	var e = E.current()
	E.tick()
	var home: Dictionary = e.world()["sites"].filter(func(x): return x["kind"] == "home")[0]
	var all: Array = e.world()["sites"].filter(func(x): return x["kind"] == "rival" and Vector2(x["x"] - home["x"], x["y"] - home["y"]).length() > float(a("--least", "9")))
	all.sort_custom(func(p, q): return Vector2(p["x"] - home["x"], p["y"] - home["y"]).length() < Vector2(q["x"] - home["x"], q["y"] - home["y"]).length())
	var said := ""
	for x in all:
		said = E.command("send", ["scout", x["id"], {}, ""])
		if said == "": break
	print("SAY sent ", said)
	var m: Dictionary = e.marches().filter(func(q): return q["owner"] == "home")[0]
	E.skip((int(m["arrives"]) - int(m["departs"])) * 5 / 100); E.tick()
	var s = load("res://scenes/world.tscn").instantiate()
	add_child(s)
	var v = s._view
	var row: Dictionary = v._armies[m["id"]]
	var speed: float = row["far"][-1] / (int(m["arrives"]) - int(m["departs"]))
	print("SAY speed ", speed, " land/s, way ", row["far"][-1])
	C.STEP = float(a("--step", "14.4"))
	C.PUFFS = int(a("--puffs", "3"))
	var last := -1
	for g in range(0, int(row["far"][-1]), 10):
		var t: int = C.turn_of(C.along(row["path"], row["far"], float(g))[1])
		if t != last: print("SAY turn ", t, " from ", g, " at ", C.along(row["path"], row["far"], float(g))[0])
		last = t
	var from := float(a("--from", "300"))
	v.look_at_land(C.along(row["path"], row["far"], float(a("--eye", "400")))[0], float(a("--zoom", "1.2")))
	for i in 400:
		await get_tree().process_frame
		if i > 40 and v.land.ready_to_show(): break
	v.set_process(false)
	s.process_mode = Node.PROCESS_MODE_DISABLED
	row = v._armies[m["id"]]
	if a("--sheet", "") != "":
		v.columns._sheet = ImageTexture.create_from_image(Image.load_from_file(a("--sheet", "")))
		row["mix"] = [C.ROWS["aegis_walker"]]
	print("SAY back ", row["back"])
	var n := int(a("--film", "1"))
	var pace: float = speed * float(a("--speed", "1")) / 60.0
	for i in n:
		row["gone"] = from + i * pace
		var here: Array = C.along(row["path"], row["far"], row["gone"])
		row["at"] = here[0]
		row["next"] = here[2]
		for one in [v.columns, v.marks, v.paths]: one.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%03d.jpg" % [a("--out", "x"), i], 0.95)
	get_tree().quit()
