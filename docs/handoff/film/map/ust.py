"""The other three marching: python tools/art/region/units.py bulwark|breacher|hornet <unit.glb> <out.webp> [turns, such as 4,5]

As walker.py, whose file reading, paint and cells it shares: 32 frames for each of 16 sides, front +Z in the file.
The Bulwark is bound by rigid.py and takes steps. The Breacher's wheels and drill and the Hornet's rotors are found by where
they are in the file, cut loose and turned, so those two need no skeleton. Written for the first of their six evolutions.
"""

import math
import sys
from pathlib import Path

import bpy
import bmesh  # after bpy, which brings it
import numpy as np
import walker
from mathutils import Matrix, Vector
from PIL import Image

from finish import shine
from studio import eye, light, picture
from vehicles import CELL, SPAN, TURNS, paint, ring
from walker import FILE, FRAMES, PLANTED, about, dress, euler, phi, smooth, turn_x

# Blender units for one of the file's, where the ground is in the file, frames blended into one (what spins is blurred),
# and the ring in its owner's color: place, radius, thickness, the part it is on
KINDS = {
    "bulwark": {"size": 0.32, "floor": -0.886, "blend": 1, "ring": ((0.0, 0.86, -0.12), 0.15, 0.026, "body")},
    "breacher": {"size": 0.44, "floor": -0.527, "blend": 1, "ring": ((0.0, 0.50, 0.02), 0.13, 0.022, "hull")},
    "hornet": {"size": 0.43, "floor": -0.62, "blend": 3, "ring": ((0.02, 0.13, -0.10), 0.10, 0.018, "hull")},
}
walker.STRIDE = 0.33
KINDS = {"walker": {"size": 0.33, "floor": -0.949, "blend": 1, "ring": ((0.0, 0.935, -0.10), 0.17, 0.026, "body")},
"bulwark": {"size": 0.305, "floor": -0.948, "blend": 1, "ring": ((0.0, 0.925, -0.04), 0.16, 0.026, "body")},
"breacher": {"size": 0.44, "floor": -0.519, "blend": 1, "ring": ((0.0, 0.505, 0.12), 0.14, 0.022, "hull")},
"hornet": {"size": 0.43, "floor": -0.62, "blend": 3, "ring": ((0.0, 0.165, 0.10), 0.09, 0.018, "hull")}}
STRIDE = 0.25  # the Bulwark's, before and behind its hip
WHEELS = {"wheel_" + a + b: (s * 0.51, -0.305, z) for a, s in (("L", 1), ("R", -1)) for b, z in (("front", 0.46), ("rear", -0.68))}
ROLL = math.tau / 4  # a wheel's turn from the first frame to the first again; its bolts look the same after it
DRILL = (0.0, 0.205, 9.0)
ROTORS = {"rotor_L": (0.51, 0.0, 0.2), "rotor_R": (-0.51, 0.0, 0.2)}


def spin(axis: str, a: float, at: tuple) -> Matrix:
    return about(Matrix.Rotation(a, 3, axis), Vector(at), Vector(at))


def bulwark(rest: dict, t: float) -> dict:
    """A heavy walk: it rolls over the planted leg, drops onto each foot, and swings its shields against the legs."""
    tau = math.tau
    side, beat = math.sin(tau * (t + 0.05)), math.cos(2 * tau * (t - 0.03))
    move, hip = Vector((0.045 * side, -0.045 - 0.022 * beat, 0.0)), rest["pelvis"]
    seat = euler(0.03, 0.12 * math.cos(tau * t), -0.045 * side)
    trunk = euler(0.07 + 0.03 * math.cos(2 * tau * (t - 0.1)), -0.10 * math.cos(tau * t), -0.05 * side)
    out = {"pelvis": about(seat, hip, hip + move), "body": about(trunk, hip, hip + move)}
    for s in ("L", "R"):
        p = (t + (0.0 if s == "L" else 0.5)) % 1.0
        j = [rest[n + s] for n in ("thigh_", "shin_", "foot_")]
        h, a, pitch = move + hip + seat @ (j[0] - hip), j[2].copy(), 0.0
        if p < PLANTED:
            a.z += STRIDE - 2 * STRIDE * p / PLANTED
            pitch = 0.30 * smooth(0.46, 0.6, p)
            a.y += 0.045 * smooth(0.46, 0.6, p)
        else:
            q = (p - PLANTED) / (1 - PLANTED)
            a.z += -STRIDE + 2 * STRIDE * smooth(0, 1, q)
            a.y += 0.15 * math.sin(math.pi * q) + 0.045 * (1 - q)
            pitch = 0.30 * (1 - smooth(0, 0.45, q)) - 0.14 * math.sin(math.pi * min(max((q - 0.5) * 2, 0), 1))
        tv, sv = j[1] - j[0], j[2] - j[1]
        la, lb = math.hypot(tv.y, tv.z), math.hypot(sv.y, sv.z)
        dy, dz = a.y - h.y, a.z - h.z
        d = min(max(math.hypot(dy, dz), abs(la - lb) + 0.01), la + lb - 0.004)
        at, c = math.atan2(dz, dy), math.acos(min(max((la * la + d * d - lb * lb) / (2 * la * d), -1), 1))
        best = max((at - c, at + c), key=math.sin)  # the knee points forward
        k = Vector((h.x + tv.x, h.y + math.cos(best) * la, h.z + math.sin(best) * la))
        a.x = k.x + sv.x
        for name, angle, joint, to in (("thigh_", best - phi(tv), j[0], h), ("shin_", phi(a - k) - phi(sv), j[1], k), ("foot_", pitch, j[2], a)):
            out[name + s] = about(turn_x(angle), joint, to)
    return out


def breacher(_rest: dict, t: float) -> dict:
    """Wheels roll, the drill turns, the frame shakes on its springs."""
    shake = Matrix.Translation((0, 0.006 * math.sin(math.tau * 2 * t) + 0.004 * math.sin(math.tau * 5 * t), 0)) @ euler(0.008 * math.sin(math.tau * (2 * t + 0.2)), 0, 0.007 * math.sin(math.tau * 3 * t)).to_4x4()
    out = {"hull": shake, "drill": shake @ spin("Z", math.pi * t, DRILL)}
    return out | {n: spin("X", ROLL * t, at) for n, at in WHEELS.items()}


def hornet(_rest: dict, t: float) -> dict:
    """Nose down and rocking on the air, its two rotors against each other: four of their five blades pass in a loop."""
    fly = Matrix.Translation((0, 0.022 * math.sin(math.tau * t), 0)) @ euler(0.10 + 0.02 * math.sin(math.tau * (t + 0.3)), 0, 0.045 * math.sin(math.tau * (t + 0.12))).to_4x4()
    turn = math.tau * 4 / 5 * t
    return {"hull": fly} | {n: fly @ spin("Y", turn if n == "rotor_L" else -turn, at) for n, at in ROTORS.items()}


def parts(kind: str, p: np.ndarray) -> np.ndarray:
    of = np.full(len(p), "hull", dtype="U12")
    if kind == "breacher":
        of[(p[:, 2] > DRILL[2]) & (np.hypot(p[:, 0], p[:, 1] - DRILL[1]) < 0.35)] = "drill"
        for n, at in WHEELS.items():
            of[(p[:, 0] * at[0] > 0) & (np.abs(p[:, 0]) > 0.38) & (np.hypot(p[:, 1] - at[1], p[:, 2] - at[2]) < 0.245)] = n
    else:
        for n, at in ROTORS.items():
            of[np.hypot(p[:, 0] - at[0], p[:, 2] - at[2]) < 0.208] = n
    return of


def main(kind: str, model: Path, out: Path, turns: list) -> None:
    how = KINDS[kind]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=str(model.resolve()))
    body = max((o for o in scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    back = FILE.inverted() @ body.matrix_world
    points = np.array([back @ v.co for v in body.data.vertices])
    rest: dict = {}
    if kind in ("bulwark", "walker"):
        bones = next(o for o in scene.objects if o.type == "ARMATURE")
        rest = {b.name: FILE.inverted() @ (bones.matrix_world @ b.head_local) for b in bones.data.bones}
        names = {g.index: g.name for g in body.vertex_groups}
        of = np.array([names[max(v.groups, key=lambda g: g.weight).group] for v in body.data.vertices])
    else:
        of = parts(kind, points)
        cut = bmesh.new()  # what turns comes loose from the rest
        cut.from_mesh(body.data)
        bmesh.ops.delete(cut, geom=[f for f in cut.faces if len({of[v.index] for v in f.verts}) > 1], context="FACES_ONLY")
        cut.to_mesh(body.data)
        cut.free()
        assert len(body.data.vertices) == len(points)
    print("PARTS", {str(n): int((of == n).sum()) for n in np.unique(of)}, flush=True)
    body.modifiers.clear()
    body.parent = None
    body.matrix_world = Matrix()
    body.rotation_mode = "XYZ"
    for other in list(scene.objects):
        if other != body:
            bpy.data.objects.remove(other)
    dress(body.data.materials[0])
    tree = body.data.materials[0].node_tree
    steel = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    old = steel.inputs["Base Color"].links[0].from_socket
    dark = tree.nodes.new("ShaderNodeMix"); dark.data_type = "RGBA"; dark.blend_type = "MULTIPLY"; dark.inputs[0].default_value = 1.0
    dark.inputs[7].default_value = (0.20, 0.205, 0.24, 1)
    tree.links.new(old, dark.inputs[6]); tree.links.new(dark.outputs[2], steel.inputs["Base Color"])
    steel.inputs["Roughness"].default_value = 0.42
    place, wide, thick, on = how["ring"]
    mark = ring(None, paint("lamp", (0.0, 0.85, 1.0), glow=1.3), (0, 0, 0), wide, thick)
    seat = Matrix.Translation(place) @ turn_x(math.pi / 2).to_4x4()
    bpy.ops.mesh.primitive_plane_add(size=6)
    bpy.context.object.is_shadow_catcher = True
    light(scene)
    eye(scene, 4, 2, SPAN * 100)
    picture(scene, CELL * 2, CELL * 2, 10 if how["blend"] == 1 else 5, True)  # shown at half this size and smoothed: more is not seen
    scene.view_settings.view_transform = "Standard"
    stand = Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Scale(how["size"], 4) @ FILE @ Matrix.Translation((0, -how["floor"], 0))
    scene.render.use_persistent_data = True
    cells = out.with_suffix("").resolve()  # each cell is kept, so a stopped run goes on where it was
    cells.mkdir(parents=True, exist_ok=True)
    pose = {"walker": walker.step, "bulwark": bulwark, "breacher": breacher, "hornet": hornet}[kind]
    for frame in range(FRAMES):
        if all((cells / f"{frame}_{turn:02d}.png").exists() for turn in turns):
            continue
        many = how["blend"]
        sums = {turn: 0.0 for turn in turns}
        for sub in range(many):
            moved = pose(rest, (frame + (sub - (many - 1) / 2) / many) / FRAMES)
            at = np.empty_like(points)
            for part, move in moved.items():
                m, mine = np.array(stand @ move), of == part
                at[mine] = points[mine] @ m[:3, :3].T + m[:3, 3]
            body.data.vertices.foreach_set("co", at.astype(np.float32).ravel())
            body.data.update()
            for turn in turns:
                body.rotation_euler = (0, 0, -turn * math.tau / TURNS)
                mark.matrix_world = Matrix.Rotation(-turn * math.tau / TURNS, 4, "Z") @ stand @ moved[on] @ seat
                scene.render.filepath = str(cells / f"part_{turn:02d}.png")
                bpy.ops.render.render(write_still=True)
                one = np.asarray(Image.open(scene.render.filepath).convert("RGBA"), float)
                sums[turn] += np.dstack((one[..., :3] * one[..., 3:] / 255, one[..., 3])) / many
        for turn, mean in sums.items():
            rgb = mean[..., :3] * 255 / np.maximum(mean[..., 3:], 1)
            Image.fromarray(np.dstack((rgb, mean[..., 3])).round().clip(0, 255).astype(np.uint8)).save(cells / f"{frame}_{turn:02d}.png")
        print("FRAME", frame, flush=True)
    sheet = Image.new("RGBA", (CELL * TURNS, CELL * FRAMES))
    near = np.minimum(np.arange(CELL) + 0.5, CELL - 0.5 - np.arange(CELL)) / 9.0  # a long shadow fades out before the cell ends
    fade = np.clip(np.minimum(near[:, None], near[None, :]), 0, 1)
    for turn in turns:
        for frame in range(FRAMES):
            cell = np.array(Image.open(cells / f"{frame}_{turn:02d}.png").convert("RGBA").resize((CELL, CELL), Image.LANCZOS))
            cell[..., 3] = cell[..., 3] * fade
            sheet.paste(Image.fromarray(cell), (turn * CELL, frame * CELL))
    Image.fromarray(shine(np.asarray(sheet, float)).astype(np.uint8)).save(out, quality=94, method=6)
    covers = {"walker": 0.0, "bulwark": 2 * STRIDE / PLANTED, "breacher": ROLL * 0.225, "hornet": 0.0}[kind]
    print("STEP", round(covers * how["size"] / SPAN * 67.0, 2), flush=True)  # land units for the 32 frames; the Hornet's go by the clock


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), [int(n) for n in sys.argv[4].split(",")] if sys.argv[4:] else list(range(TURNS)))
