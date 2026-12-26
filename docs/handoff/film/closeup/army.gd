extends "walk.gd"
# out prefix, first, count : the four troops marching side by side over the ground, the eye beside them
const M := "/tmp/claude-0/s/892799492259/scratchpad/r20/m/"
const V := 0.34 # units a second
var bake: Dictionary
func model(f: String) -> Node3D:
	var d := GLTFDocument.new(); var st := GLTFState.new(); d.append_from_file(f, st); return d.generate_scene(st)
var skin: Shader
func steel(root3: Node) -> void:
	if skin == null:
		skin = Shader.new(); skin.code = "shader_type spatial; uniform sampler2D t: source_color, filter_linear_mipmap_anisotropic; void fragment(){ vec3 c = texture(t, UV).rgb; float lamp = clamp((min(c.g, c.b) - c.r - 0.06) * 6.0, 0.0, 1.0); lamp = max(lamp, smoothstep(0.80, 0.92, min(c.r, min(c.g, c.b)))); ALBEDO = c * 0.55 * (1.0 - lamp); EMISSION = c * lamp * 1.5; METALLIC = 0.35; ROUGHNESS = 0.5; }"
	for m: MeshInstance3D in root3.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var old: StandardMaterial3D = m.mesh.surface_get_material(i); var mat := ShaderMaterial.new(); mat.shader = skin
			var pic0: Texture2D = old.albedo_texture if old.albedo_texture else old.emission_texture; var im: Image = pic0.get_image(); im.generate_mipmaps(); mat.set_shader_parameter("t", ImageTexture.create_from_image(im)); m.set_surface_override_material(i, mat)
func xf(r: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])), Vector3(r[0][3], r[1][3], r[2][3]))
func split(f: String, of: Array, names: Array) -> Dictionary:
	var whole := model(f); var mi: MeshInstance3D = whole.find_children("*", "MeshInstance3D", true, false)[0]
	var arr := mi.mesh.surface_get_arrays(0); var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]; var out := {}
	for k in names.size():
		var own := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if int(of[idx[t]]) == k and int(of[idx[t + 1]]) == k and int(of[idx[t + 2]]) == k: own.append_array([idx[t], idx[t + 1], idx[t + 2]])
		var a := arr.duplicate(); a[Mesh.ARRAY_INDEX] = own
		var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); am.surface_set_material(0, mi.mesh.surface_get_material(0))
		var n := MeshInstance3D.new(); n.mesh = am; out[names[k]] = n
	return out
func at(kind: String, t: float) -> Dictionary: return bake[kind][posmod(int(round(t * 64.0)), 64)]
func go():
	await process_frame
	var a := OS.get_cmdline_user_args(); var first := int(a[1]); var count := int(a[2]); stride = 0.30
	bake = JSON.parse_string(FileAccess.get_file_as_string("/tmp/claude-0/s/892799492259/scratchpad/r20/cu/bake.json"))
	root.msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("453f45"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("8d93b8"); e.ambient_light_energy = 0.7
	e.fog_enabled = true; e.fog_light_color = Color("453f45"); e.fog_density = 0.03; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.light_color = Color(1.0, 0.86, 0.72); sun.light_energy = 1.5; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 14.0; sun.rotation_degrees = Vector3(-40, 48, 0); root.add_child(sun)
	root.positional_shadow_atlas_size = 4096; RenderingServer.directional_shadow_atlas_set_size(4096, false); RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	# ground: noise in the land's colors, sliding back under them
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm; root.add_child(g)
	var pic := func(f: String) -> ImageTexture:
		var im := Image.load_from_file("/tmp/claude-0/s/892799492259/scratchpad/r20/cu/" + f); im.generate_mipmaps(); return ImageTexture.create_from_image(im)
	var gm := ShaderMaterial.new(); var sh := Shader.new()
	sh.code = "shader_type spatial; render_mode specular_disabled; uniform sampler2D a: source_color, repeat_enable, filter_linear_mipmap_anisotropic; uniform float slide; varying vec2 p; void vertex(){ p = VERTEX.xz - vec2(0.0, slide); } void fragment(){ vec3 c = texture(a, p * 0.36).rgb; vec3 far = texture(a, p.yx * 0.07 + 0.4).rgb; float l = dot(c, vec3(0.33)); ALBEDO = mix(c, vec3(l) * vec3(1.35, 1.0, 0.78), 0.45) * (0.75 + 2.4 * dot(far, vec3(0.33))) * 0.42; ROUGHNESS = 1.0; }"
	gm.shader = sh; gm.set_shader_parameter("a", pic.call("ground.png")); g.material_override = gm
	# the game's own sky, on a wall round the far side
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var segs := 48; var R := 19.0
	for i in segs:
		for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var u := float(i + q[0]) / segs; var w := deg_to_rad(-90.0 + 180.0 * u); st.set_uv(Vector2(u, 1.0 - q[1])); st.add_vertex(Vector3(sin(w) * R, -2.6 + q[1] * 16.5, -cos(w) * R))
	var wall := MeshInstance3D.new(); wall.mesh = st.commit(); var wm := StandardMaterial3D.new(); wm.albedo_texture = pic.call("sky.png"); wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; wm.disable_fog = true; wm.albedo_color = Color(0.50, 0.46, 0.50); wm.cull_mode = BaseMaterial3D.CULL_DISABLED; wall.material_override = wm; root.add_child(wall)
	# who marches where: kind, x, z, size, floor in the file
	var rows := [["walker", -0.70, 0.6, 0.3465, -0.95, 0.0], ["walker", 0.70, 0.6, 0.3465, -0.95, 0.43], ["bulwark", -1.12, -0.75, 0.352, -0.886, 0.2], ["bulwark", 1.12, -0.75, 0.352, -0.886, 0.65], ["breacher", 0.0, 0.75, 0.594, -0.527, 0.0], ["hornet", -0.58, -0.5, 0.4945, 0.0, 0.1], ["hornet", 0.48, -0.95, 0.4945, 0.0, 0.6]]
	var all := []
	for r in rows:
		var hold := Node3D.new(); root.add_child(hold); hold.scale = Vector3.ONE * r[3]; hold.position = Vector3(r[1], -r[4] * r[3] + (1.22 if r[0] == "hornet" else 0.0), r[2])
		var one := {"kind": r[0], "hold": hold, "lag": r[5]}
		if r[0] == "walker": hold.add_child(model("/home/user/alien-empire/tools/art/source/walker_a1/walker_a1.glb")); one["sk"] = hold.find_children("*", "Skeleton3D", true, false)[0]
		elif r[0] == "bulwark": hold.add_child(model(M + "k1_b.glb")); one["sk"] = hold.find_children("*", "Skeleton3D", true, false)[0]
		else:
			one["parts"] = split(M + ("b1" if r[0] == "breacher" else "h1") + ".glb", bake[r[0] + "_of"], bake[r[0] + "_parts"])
			for n in one["parts"].values(): hold.add_child(n)
		steel(hold); all.append(one)
	# dust behind wheels and feet
	var soft := GradientTexture2D.new(); var gr := Gradient.new(); gr.set_color(0, Color(1, 1, 1, 1)); gr.set_color(1, Color(1, 1, 1, 0)); soft.gradient = gr; soft.fill = GradientTexture2D.FILL_RADIAL; soft.fill_from = Vector2(0.5, 0.5); soft.fill_to = Vector2(0.95, 0.5)
	var puffs := []
	for r in rows:
		if r[0] == "hornet": continue
		for k in (16 if r[0] == "breacher" else 7):
			var q := MeshInstance3D.new(); var qm := QuadMesh.new(); q.mesh = qm; var m := StandardMaterial3D.new(); m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.billboard_keep_scale = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_texture = soft; m.no_depth_test = false; q.material_override = m; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(q)
			puffs.append([q, m, r, k])
	var c := Camera3D.new(); c.fov = 33; root.add_child(c)
	for i in range(first, first + count):
		if FileAccess.file_exists("%s_%03d.jpg" % [a[0], i]): continue
		var s := i / 30.0
		gm.set_shader_parameter("slide", s * V)
		for one in all:
			var hold: Node3D = one["hold"]; var k: String = one["kind"]
			if k == "walker": pose(one["sk"], fposmod(s * V / (2.0 * stride / 0.6 * 0.3465) + one["lag"], 1.0))
			elif k == "bulwark":
				var sk: Skeleton3D = one["sk"]; var b := at(k, s * V / (0.8333 * 0.352) + one["lag"])
				for j in sk.get_bone_count():
					if b.has(sk.get_bone_name(j)): sk.set_bone_global_pose_override(j, xf(b[sk.get_bone_name(j)]) * sk.get_bone_global_rest(j), 1.0, true)
			else:
				var b := at(k, s * V / (PI / 2 * 0.225 * 0.594) if k == "breacher" else s * 0.9 + one["lag"])
				for n in one["parts"]: one["parts"][n].transform = xf(b[n])
				if k == "hornet":
					var fast: float = s * TAU * 3.1 # rotors
					for n in ["rotor_L", "rotor_R"]:
						var hub: Vector3 = Vector3(0.493, 0, 0.093) if n == "rotor_L" else Vector3(-0.541, 0, 0.093)
						one["parts"][n].transform = xf(b["hull"]) * Transform3D(Basis(Vector3.UP, fast if n == "rotor_L" else -fast), hub) * Transform3D(Basis(), -hub)
		for p in puffs:
			var q: MeshInstance3D = p[0]; var r: Array = p[2]; var life := fposmod(s * 0.55 + p[3] * 0.618 + r[1], 1.0); var big: bool = r[0] == "breacher"
			q.position = Vector3(r[1] + (0.32 if p[3] % 2 == 0 else -0.32) * (1.0 if big else 0.3) + 0.08 * sin(p[3] * 7.0), 0.04 + 0.12 * life, r[2] - (0.45 if big else 0.05) - life * 0.55)
			q.scale = Vector3.ONE * (0.12 + 0.42 * life); p[1].albedo_color = Color(0.40, 0.31, 0.25, 0.30 * (1.0 - life) * minf(life * 6.0, 1.0))
		var w := s / 8.0; var yaw := lerpf(-0.62, 0.55, w * w * (3 - 2 * w)); var far := 5.6
		c.position = Vector3(sin(yaw) * far, 1.15 - 0.15 * sin(w * PI), cos(yaw) * far); c.look_at(Vector3(0, 0.70, 0.1))
		for q in 2: await process_frame
		root.get_texture().get_image().save_jpg("%s_%03d.jpg" % [a[0], i], 0.95)
	quit()
