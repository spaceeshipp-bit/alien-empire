extends Node
## --walks 0|1 --out prefix
const E = preload("res://game/empire_run.gd")
const C = preload("res://game/region/columns.gd")
func a(f: String, d: String) -> String:
	var r := OS.get_cmdline_user_args()
	var i := r.find(f)
	return r[i + 1] if i >= 0 else d
func _ready() -> void:
	C.walks = a("--walks", "0") == "1"
	E.close("user://zz.json"); E.reset()
	E.current().new_game(E.config(), int(a("--seed", "3")), E.now())
	E.mark_done("guide_closed")
	var e = E.current()
	for u: String in e._s["units"]: e._s["units"][u]["home"] = 60
	for b in e._s["buildings"]:
		if b.get("type", "") in ["command_nexus", "watchtower", "relay_hall"]: b["level"] = 8
	E.tick()
	var home: Dictionary = e.world()["sites"].filter(func(x): return x["kind"] == "home")[0]
	var all: Array = e.world()["sites"].filter(func(x): return x["kind"] == "rival" and Vector2(x["x"] - home["x"], x["y"] - home["y"]).length() > 9.0)
	all.sort_custom(func(p, q): return Vector2(p["x"] - home["x"], p["y"] - home["y"]).length() < Vector2(q["x"] - home["x"], q["y"] - home["y"]).length())
	for x in all:
		for n in [12, 8, 6, 5, 4, 3, 2]:
			var said = E.command("send", ["attack", x["id"], {"aegis_walker": n}, ""])
			if said == "" or said != "too_many_troops":
				print("SAY ", n, " ", said)
				break
		if not e.marches().filter(func(m): return m["owner"] == "home").is_empty(): break
	if e.marches().filter(func(q): return q["owner"] == "home").is_empty(): get_tree().quit(); return
	var m: Dictionary = e.marches().filter(func(q): return q["owner"] == "home")[0]
	E.skip((int(m["arrives"]) - int(m["departs"])) * int(a("--part", "45")) / 100); E.tick()
	var s = load("res://scenes/world.tscn").instantiate()
	add_child(s)
	s._hud.visible = false
	var v = s._view
	var row: Dictionary = v._armies[m["id"]]
	print("SAY speed ", row["far"][-1] / (int(m["arrives"]) - int(m["departs"])), " land/s, ", row["far"][-1])
	row["gone"] = 520.0
	for z: float in [0.52, 1.6]:
		v.set_process(true)
		var middle: Array = C.along(row["path"], row["far"], 520.0 - 100.0)
		v.look_at_land(middle[0], z)
		for i in 400:
			await get_tree().process_frame
			if i > 8 and v.land.ready_to_show(): break
		v.set_process(false)
		row["gone"] = 520.0
		row["at"] = C.along(row["path"], row["far"], 520.0)[0]
		for one in [v.columns, v.marks, v.paths]: one.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [a("--out", "x"), str(v.lens.zoom)])
		print("SAY zoom ", v.lens.zoom, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tex MB ", Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, " sheet ", v.columns._sheet.get_size())
	if a("--film", "") != "":
		var gone: float = 520.0
		for i in 330:
			v.set_process(false)
			row["gone"] = gone + i * 8.4835 / 60.0
			row["at"] = C.along(row["path"], row["far"], row["gone"])[0]
			for one in [v.columns, v.marks, v.paths]: one.queue_redraw()
			if i % 110 == 0: print("SAY gone ", row["gone"])
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().get_region(Rect2i(60, 560, 600, 440)).save_png("%s_film_%03d.png" % [a("--out", "x"), i])
	get_tree().quit()
