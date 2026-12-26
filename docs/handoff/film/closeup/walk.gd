extends SceneTree
# file, out prefix, frames, mode: grid | film, yaw, pitch of the camera, stride (0.23; more for long legs)
var stride := 0.23
const L := ["thigh_", "link_", "shin_", "foot_"]
var rest := {}
func _init(): go()
func rx(v: Vector3, a: float) -> Vector3: return v.rotated(Vector3.RIGHT, a)
func phi(v: Vector3) -> float: return atan2(v.z, v.y)
func pose(sk: Skeleton3D, t: float) -> void:
	var g := {}
	for i in sk.get_bone_count(): g[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	var side := sin(TAU * (t + 0.05)); var bob := 0.022 * cos(2 * TAU * (t - 0.05))
	var move := Vector3(0.05 * side, -0.055 + bob, 0.0)
	var B := func(r: Transform3D, about: Vector3, b: Basis, by: Vector3) -> Transform3D: return Transform3D(b * r.basis, about + by + b * (r.origin - about))
	var hip: Vector3 = g["pelvis"].origin
	var pb: Basis = Basis.from_euler(Vector3(0.05, 0.10 * cos(TAU * t), -0.05 * side))
	var out := {"pelvis": B.call(g["pelvis"], hip, pb, move)}
	var bb: Basis = Basis.from_euler(Vector3(0.07 + 0.03 * cos(2 * TAU * (t - 0.12)), -0.05 * cos(TAU * t), -0.035 * side))
	out["body"] = B.call(g["body"], hip, bb, move)
	for s in ["L", "R"]:
		var lag := 0.045 * cos(2 * TAU * (t - 0.2)); var r: Transform3D = B.call(g["gun_" + s], hip, bb, move)
		out["gun_" + s] = Transform3D(Basis(Vector3.RIGHT, lag) * r.basis, r.origin)
		var p := fposmod(t + (0.0 if s == "L" else 0.5), 1.0)
		var J: Array = L.map(func(n): return g[n + s].origin)
		var H: Vector3 = move + hip + pb * (J[0] - hip); var S := stride; var a: Vector3 = J[3]; var pitch := 0.0; var fold := 0.0
		if p < 0.6: a.z += lerpf(S, -S, p / 0.6); pitch = 0.32 * smoothstep(0.48, 0.6, p); a.y += 0.05 * smoothstep(0.48, 0.6, p)
		else:
			var q := (p - 0.6) / 0.4; a.z += lerpf(-S, S, smoothstep(0.0, 1.0, q)); a.y += 0.17 * sin(PI * q) + 0.05 * (1 - q); pitch = 0.32 * (1 - smoothstep(0, 0.45, q)) - 0.16 * sin(PI * clampf((q - 0.5) * 2, 0, 1)); fold = 0.5 * sin(PI * q)
		fold += 0.22 * (a.z - J[3].z) / S * -1.0
		var tv: Vector3 = J[1] - J[0]; var lv: Vector3 = J[2] - J[1]; var sv: Vector3 = J[3] - J[2]
		var K2: Vector3 = a - rx(sv, fold); var d := Vector2(K2.y - H.y, K2.z - H.z)
		var la := Vector2(tv.y, tv.z).length(); var lb := Vector2(lv.y, lv.z).length(); var D := clampf(d.length(), absf(la - lb) + 0.01, la + lb - 0.004)
		var at := atan2(d.y, d.x); var c := acos(clampf((la * la + D * D - lb * lb) / (2 * la * D), -1, 1))
		var best := at - c if sin(at - c) > sin(at + c) else at + c   # the front knee points forward
		var k := Vector2(H.y, H.z) + Vector2(cos(best), sin(best)) * la; var K := Vector3(H.x + tv.x, k.x, k.y)
		var e := K2 - K; var dt := best - phi(tv); var dl := phi(e) - phi(lv)
		K2.x = K.x + lv.x; a.x = K2.x + sv.x
		var ds := phi(a - K2) - phi(sv)
		for q in [["thigh_", dt, H], ["link_", dl, K], ["shin_", ds, K2], ["foot_", pitch, a]]: out[q[0] + s] = Transform3D(Basis(Vector3.RIGHT, q[1]) * g[q[0] + s].basis, q[2])
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i); var par := sk.get_bone_parent(i); var gt: Transform3D = out[n]
		if par >= 0: gt = (out[sk.get_bone_name(par)] as Transform3D).affine_inverse() * gt
		sk.set_bone_pose(i, gt)
func go():
	await process_frame
	var a := OS.get_cmdline_user_args(); var N := int(a[2]); var grid := a[3] == "grid"
	if a.size() > 6: stride = float(a[6])
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("3a3f4c"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("8fa0c0"); env.environment = e; root.add_child(env)
	var doc := GLTFDocument.new(); var st := GLTFState.new(); doc.append_from_file(a[0], st); var h := 2.2; var ms := []
	for i in (N if grid else 1):
		var m: Node3D = doc.generate_scene(st) if i == 0 else ms[0].duplicate(); root.add_child(m); m.rotation_degrees.y = float(a[4]); m.position = Vector3((i % 4) * h, -(i / 4) * h, 0); ms.append(m)
	var c := Camera3D.new(); c.projection = Camera3D.PROJECTION_ORTHOGONAL; root.add_child(c); c.rotation_degrees.x = -float(a[5])
	var mid := Vector3(1.5 * h, -0.5 * h, 0) if grid else Vector3.ZERO; c.size = 2 * h if grid else h; c.position = mid + c.basis.z * 20
	for i in (1 if grid else N):
		if grid:
			for j in N: pose(ms[j].find_children("*", "Skeleton3D", true, false)[0], float(j) / N)

		else: pose(ms[0].find_children("*", "Skeleton3D", true, false)[0], float(i) / N)
		for k in 3: await process_frame
		root.get_texture().get_image().save_png("%s%s.png" % [a[1], "" if grid else "_%02d" % i])
	quit()
