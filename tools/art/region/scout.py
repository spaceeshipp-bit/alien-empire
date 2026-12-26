"""Renders the scout for the map, and the drone that was the other idea: python scout.py <drone|runner> <model.glb> <folder for the cells> <turns, as 0,1,15> [first frame] [every nth frame]

Then: python scout.py sheet <folder with the runner's cells>, which puts them into the game.

Same eye, sun, dust and size as walker.py. The models are Hyper3D's, front +Z in the file. The runner's joints were
measured on the model; each point follows one of them, so its metal stays stiff.
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from studio import eye, light, node, picture
from vehicles import CELL, SPAN, TURNS
from walker import FILE, about, dress, phi, smooth, turn_x

FRAMES = 32
SIZE = {"runner": 0.32, "drone": 0.29}
HIGH = 0.20  # how far over the ground the drone flies, in Blender units
REACH, PLANTED = 0.25, 0.36
LEGS = {"F": [(0.05, 0.43), (-0.31, 0.33), (-0.73, 0.56)], "B": [(0.155, -0.59), (-0.21, -0.60), (-0.395, -0.845), (-0.735, -0.775)]}
WHEN = {"BL": 0.0, "BR": 0.13, "FR": 0.50, "FL": 0.63}  # a gallop: the back feet land, then the front ones


def bend(h, a, tv, lv, forward):
    """The angles of two rods from h to a; the knee points forward or back."""
    la, lb = math.hypot(tv.y, tv.z), math.hypot(lv.y, lv.z)
    dy, dz = a.y - h.y, a.z - h.z
    d = min(max(math.hypot(dy, dz), abs(la - lb) + 0.01), la + lb - 0.004)
    at, c = math.atan2(dz, dy), math.acos(min(max((la * la + d * d - lb * lb) / (2 * la * d), -1), 1))
    k = [Vector((h.x, h.y + math.cos(x) * la, h.z + math.sin(x) * la)) for x in (at - c, at + c)]
    return max(k, key=lambda v: v.z) if forward else min(k, key=lambda v: v.z)


def gallop(t):
    tau = math.tau
    hip = Vector((0, 0.05, 0))
    move = Vector((0, -0.075 + 0.035 * math.cos(2 * tau * (t - 0.42)), 0))
    trunk = turn_x(-0.085 * math.cos(tau * (t - 0.17)))
    out = {"body": about(trunk, hip, hip + move)}
    for leg, start in WHEN.items():
        back = leg[0] == "B"
        j = [Vector((0, y, z)) for y, z in LEGS[leg[0]]]
        h = hip + move + trunk @ (j[0] - hip)
        p = (t - start) % 1.0
        a = j[-1].copy()
        middle = 0.10 if back else -0.03
        if p < PLANTED:
            a.z += middle + REACH - 2 * REACH * p / PLANTED
            pitch, fold = 0.5 * smooth(0.6, 1.0, p / PLANTED), 0.0
            a.y += 0.05 * smooth(0.7, 1.0, p / PLANTED)
        else:
            q = (p - PLANTED) / (1 - PLANTED)
            a.z += middle - REACH * 1.0 + 2 * REACH * smooth(0, 1, q) + 0.10 * math.sin(tau * q) * (-1 if q < 0.5 else -1) * 0.6
            a.y += 0.30 * math.sin(math.pi * q) ** 0.8 + 0.05 * (1 - q)
            pitch = 0.5 + 0.5 * math.sin(math.pi * q) - 0.5 * smooth(0.3, 1.0, q)
            fold = 0.8 * math.sin(math.pi * q)
        if back:
            tv, lv, sv = j[1] - j[0], j[2] - j[1], j[3] - j[2]
            k2 = a - turn_x(fold * 0.7 + 0.25 * (j[3].z + middle - a.z) / REACH) @ sv
            k = bend(h, k2, tv, lv, True)
            e = k2 - k
            k2 = k + e.normalized() * math.hypot(lv.y, lv.z)
            end = k2 + (a - k2).normalized() * math.hypot(sv.y, sv.z)
            parts = (("upper", phi(k - h) - phi(tv), j[0], h), ("link", phi(e) - phi(lv), j[1], k), ("lower", phi(end - k2) - phi(sv), j[2], k2), ("foot", pitch, j[3], end))
        else:
            tv, lv = j[1] - j[0], j[2] - j[1]
            k = bend(h, a, tv, lv, False)
            end = k + (a - k).normalized() * math.hypot(lv.y, lv.z)
            parts = (("upper", phi(k - h) - phi(tv), j[0], h), ("lower", phi(end - k) - phi(lv), j[1], k), ("foot", pitch, j[2], end))
        for name, angle, joint, to in parts:
            out[f"{name}_{leg}"] = about(turn_x(angle), joint, to)
    return out


def bind(P, faces):
    """Which part each point belongs to: whole loose pieces where they are small, otherwise by the nearest rod."""
    out = np.array(["body"] * len(P), dtype=object)
    for side, sign in (("L", 1), ("R", -1)):
        for end in "FB":
            j = [np.array(p) for p in LEGS[end]]
            foot = j[-1] + np.array([-0.12, 0.06])
            names = ["upper", "link", "lower", "foot"] if end == "B" else ["upper", "lower", "foot"]
            rods = list(zip(j, j[1:] + [foot]))
            yz = P[:, 1:]
            far = []
            for a, b in rods:
                u = np.clip(((yz - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
                far.append(np.linalg.norm(yz - (a + u[:, None] * (b - a)), axis=1))
            far = np.array(far)
            which = far.argmin(axis=0)
            near = far.min(axis=0) < 0.17
            out_of_hull = P[:, 0] * sign > np.where(yz[:, 0] > -0.16, 0.215 if end == "F" else 0.185, 0.10)
            mine = near & out_of_hull & ((yz[:, 1] > 0) == (end == "F")) & (yz[:, 0] < j[0][0] + 0.15)
            for i, n in enumerate(names):
                out[mine & (which == i)] = f"{n}_{end}{side}"
    # a small loose piece moves as one
    parent = np.arange(len(P))
    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for f in faces:
        a = find(f[0])
        for c in f[1:]:
            parent[find(c)] = a
    piece = np.array([find(i) for i in range(len(P))])
    for c in np.unique(piece):
        m = piece == c
        if m.sum() < 1200:
            n, k = np.unique(out[m].astype(str), return_counts=True)
            out[m] = n[k.argmax()]
    print("PIECES", len(np.unique(piece)), {n: int((out == n).sum()) for n in sorted(set(out))})
    return out


def flame(size):
    mat = bpy.data.materials.new("flame")
    mat.use_nodes = True
    mat.node_tree.nodes.clear()
    tree = mat.node_tree
    e = node(tree, "ShaderNodeEmission", Color=(0.0, 0.85, 1.0, 1), Strength=1.5)
    along, part, fade = node(tree, "ShaderNodeTexCoord"), node(tree, "ShaderNodeSeparateXYZ"), node(tree, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
    for key, value in (("From Min", 0.0), ("From Max", 0.95), ("To Min", 0.85), ("To Max", 0.0)):
        fade.inputs[key].default_value = value
    both = node(tree, "ShaderNodeMixShader")
    tree.links.new(along.outputs["Generated"], part.inputs[0])
    tree.links.new(part.outputs["Z"], fade.inputs["Value"])
    tree.links.new(fade.outputs[0], both.inputs[0])
    tree.links.new(node(tree, "ShaderNodeBsdfTransparent").outputs[0], both.inputs[1])
    tree.links.new(e.outputs[0], both.inputs[2])
    tree.links.new(both.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    bpy.ops.mesh.primitive_cone_add(radius1=0.055, radius2=0.018, depth=size, vertices=16)
    o = bpy.context.object
    o.data.materials.append(mat)
    o.visible_shadow = False
    return o


def main(kind, model, cells, turns, first=0, nth=1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=model)
    body = max((o for o in scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    back = FILE.inverted()
    P = np.array([back @ (body.matrix_world @ v.co) for v in body.data.vertices])
    # points that lie on each other are one for finding loose pieces
    _, weld = np.unique((P * 2e4).round().astype(int), axis=0, return_inverse=True)
    weld = weld.ravel()
    body.parent = None
    body.matrix_world = Matrix()
    for other in list(scene.objects):
        if other != body:
            bpy.data.objects.remove(other)
    dress(body.data.materials[0])
    if kind == "runner":
        one = np.zeros((weld.max() + 1, 3))
        one[weld] = P
        of = bind(one, [[weld[i] for i in p.vertices] for p in body.data.polygons])[weld]
    fires = [flame(0.5) for _ in range(1 if kind == "drone" else 2)]
    bpy.ops.mesh.primitive_plane_add(size=6)
    bpy.context.object.is_shadow_catcher = True
    light(scene)
    eye(scene, 4, 2, SPAN * 100)
    picture(scene, CELL * 2, CELL * 2, 20, True)
    scene.view_settings.view_transform = "Standard"
    scene.render.use_persistent_data = True
    cells = Path(cells).resolve()
    cells.mkdir(parents=True, exist_ok=True)
    z = SIZE[kind]
    floor = Matrix.Translation((0, 0.86, 0)) if kind == "runner" else Matrix()
    for frame in range(first, FRAMES, nth):
        t = frame / FRAMES
        lift = Matrix()
        if kind == "runner":
            moved = gallop(t)
            at = np.empty_like(P)
            for n, move in moved.items():
                m = np.array(move)
                mine = of == n
                at[mine] = P[mine] @ m[:3, :3].T + m[:3, 3]
            trunk = moved["body"]
        else:
            sway = math.sin(math.tau * t)
            trunk = Matrix.Translation((0, 0.05 * math.sin(2 * math.tau * t), 0)) @ Matrix.Rotation(0.16 * sway, 4, "Z") @ Matrix.Rotation(0.05, 4, "X")
            m = np.array(trunk)
            at = P @ m[:3, :3].T + m[:3, 3]
            lift = Matrix.Translation((0, 0, HIGH))
        stand = lift @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Scale(z, 4) @ FILE @ floor
        m = np.array(stand)
        body.data.vertices.foreach_set("co", (at @ m[:3, :3].T + m[:3, 3]).astype(np.float32).ravel())
        body.data.update()
        flick = 1.0 + 0.22 * math.sin(5 * math.tau * t) + 0.12 * math.sin(9 * math.tau * t + 1)
        for turn in turns:
            spin = Matrix.Rotation(-turn * math.tau / TURNS, 4, "Z")
            body.matrix_world = spin
            for i, fire in enumerate(fires):
                spot = Vector((0, 0.045, -0.83)) if kind == "drone" else Vector((0.135 * (1 if i else -1), 0.24, -0.94))
                long = (0.55 if kind == "drone" else 0.30) * flick
                wide = 1.5 if kind == "drone" else 1.0
                fire.matrix_world = spin @ stand @ trunk @ Matrix.Translation(spot + Vector((0, 0, -long / 2))) @ Matrix.Rotation(math.pi, 4, "X") @ Matrix.Diagonal((wide, wide, long / 0.5, 1))
            out = cells / f"{frame}_{turn:02d}.png"
            if not out.exists():
                scene.render.filepath = str(out)
                bpy.ops.render.render(write_still=True)
    print("STEP", round(2 * REACH / PLANTED * z / SPAN * 67.0, 2))


def sheet(cells: str) -> None:
    """Lays the runner's cells into the right half of the game's picture. Run it again after walker.py, which makes the left half."""
    import numpy as np
    from PIL import Image

    from finish import shine

    game = Path(__file__).resolve().parents[3] / "client/art/region/vehicles_walk.webp"
    left = Image.open(game).convert("RGBA").crop((0, 0, 96 * TURNS, 96 * (8 + FRAMES)))
    y, x = np.mgrid[0:96, 0:96]
    edge = np.clip(np.minimum.reduce([x, y, 95 - x, 95 - y]) / 14, 0, 1)[..., None]
    right = Image.new("RGBA", (96 * TURNS, 96 * FRAMES))
    for frame in range(FRAMES):
        for turn in range(TURNS):
            cell = np.asarray(Image.open(Path(cells) / f"{frame}_{turn:02d}.png").convert("RGBA").resize((96, 96), Image.LANCZOS), float).copy()
            shade = cell[..., :3].max(-1, keepdims=True) < 40  # its shadow fades out where the cell ends
            cell[..., 3:] *= np.where(shade, edge, 1)
            right.paste(Image.fromarray(cell.astype(np.uint8)), (turn * 96, frame * 96))
    both = Image.new("RGBA", (left.width * 2, left.height))
    both.paste(left, (0, 0))
    both.paste(Image.fromarray(shine(np.asarray(right, float)).astype(np.uint8)), (left.width, 96 * 8))
    both.save(game, quality=95, method=6)


if __name__ == "__main__":
    if sys.argv[1] == "sheet":
        sheet(sys.argv[2])
        sys.exit()
    main(sys.argv[1], sys.argv[2], sys.argv[3], [int(x) for x in sys.argv[4].split(",")], *(int(x) for x in sys.argv[5:7]))
