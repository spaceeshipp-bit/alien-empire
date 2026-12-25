"""Makes the places of the map as light 3D models that stand in the land itself (sites.py and ship.py have their shapes).
Needs `pip install bpy numpy pillow scipy`.

python tools/art/region/forts.py look [kind ...]    renders each from the game's own eye, to be painted over (home:mountain: on the other seat)
python tools/art/region/forts.py take <kind> <file>  takes a painted picture, lined up with that render
python tools/art/region/forts.py [kind ...]         bakes the light, lays the paint on, writes everything
python tools/art/region/forts.py shapes [kind ...]  the models only, with the surfaces they had

The map's camera never turns, so one painted picture of a model, taken from where the player looks, covers all
that is ever clearly seen of it. paint/<kind>.webp is that picture; what it can't see keeps the baked light,
brought to the paint's color. Writes to client/art/region/: forts/<kind>.obj, forts.webp and ships.webp (color;
what glows has more alpha) and forts_ground.webp (shadow, lamplight and cracks on the land around each).
"""

import math
import sys
from pathlib import Path

import bpy  # before bmesh, which it brings
import bmesh  # noqa: I001
import numpy as np
from kit import OUT, STAGE, block, luck, materials, solid
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from ship import HALVES, REACTOR, SHIPS, WIDE, hulls, opening
from sites import PLACES, six_sided, torn
from studio import light, node, picture

PAINT = Path(__file__).resolve().parent / "paint"
## The pictures the models take their surfaces from. The ships have their own, which is only loaded when one is about.
SHEETS = {"forts.webp": (2048, 2432), "ships.webp": (2048, 1024)}
## kind: [x, y, size on the sheet, how far the land around it is lit, how much the paint shows], the last two in Blender units
SPOTS = {"home": (0, 0, 1536, 7.6, 6.2), "rival": (0, 1536, 896, 6.4, 5.4), "guild": (896, 1536, 896, 6.4, 5.2), "deposit": (1536, 0, 512, 5.0, 3.7),
         "nest": (1536, 512, 512, 4.6, 3.6), "gate": (1536, 1024, 512, 5.2, 3.6), "camp": (1792, 1536, 256, 3.6, 2.7), "rift": (1792, 1792, 256, 4.2, 3.5), "wreck": (1792, 2048, 256, 5.0, 4.0),
         "ship": (0, 0, 1024, 12.5, 9.4), "broadside": (1024, 0, 1024, 12.5, 9.8)}
PLACES = PLACES | SHIPS
SUNK = {"home": 1.92, "rival": 1.58, "guild": 1.52, "deposit": 1.0, "rift": 0.85, "ship": 2.15, "broadside": 2.15}  # these lie in the ground: how wide its hole is
CELL = 400  # of a place on the ground sheet, 3 to a row
## The light in the middle of a sunken base, which climbs its walls: how strong, and its color.
CLIMBS = {"home": (0.62, (0.10, 0.75, 1.0)), "rival": (0.60, (1.0, 0.34, 0.06)), "guild": (0.34, (0.12, 0.9, 0.35)), "rift": (0.5, (0.5, 0.14, 1.0)), "ship": (0.62, (0.10, 0.75, 1.0)), "broadside": (0.62, (0.10, 0.75, 1.0))}
## Triangles for each of forts.gd's SIZES: near, middle, far, tiny.
DETAIL = {"home": (None, 4600, 1300, 300), "rival": (None, 3600, 1000, 260), "guild": (None, 3600, 1000, 260), "ship": (11500, 5600, 2000, 460), "broadside": (11500, 5600, 2000, 460), "": (None, 1700, 800, 130)}
SIZES = ("", "_mid", "_far", "_tiny")
EYE = Vector((0, -math.sqrt(0.5), math.sqrt(0.5)))
MIDDLE = 0.10  # what the paint's picture is centered on, above the ground


def sheet_of(kind: str) -> str:
    return "ships.webp" if kind in SHIPS else "forts.webp"


def model(kind: str, seat: str = ""):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    luck.seed(kind)
    STAGE[0] = 0
    materials()
    PLACES[kind](*([seat] if seat else []))
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.scene.collection.objects[0]
    bpy.ops.object.join()
    return bpy.context.object


def look(kind: str, seat: str, to: Path) -> None:
    """The model from the game's eye, on the land's ground, for a painter to work over."""
    model(kind, seat)
    scene = bpy.context.scene
    n = 72
    if kind in SUNK and not seat:
        shape = {"rival": torn, "guild": six_sided}.get(kind, lambda t: 1.0)
        if kind in SHIPS:
            n, own = 360, opening(kind)
            shape = lambda t: own(t) / (SUNK[kind] * 1.24)  # noqa: E731
        hole = [(SUNK[kind] * 1.24 * shape(math.tau * i / n) * math.cos(math.tau * i / n), SUNK[kind] * 1.24 * shape(math.tau * i / n) * math.sin(math.tau * i / n), 0) for i in range(n)]
        solid(hole + [(x * 9, y * 9, 0) for x, y, _ in hole], [(n + i, n + (i + 1) % n, (i + 1) % n, i) for i in range(n)], "ground")
    else:
        block(0, 0, -0.1, 30, 30, 0.1, "ground")
    light(scene)
    cam = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", SPOTS[kind][4] * (1.35 if seat else 1.0)
    cam.rotation_euler = (math.radians(45), 0, 0)
    cam.location = EYE * 60 + Vector((0, 0, MIDDLE + (0.9 if seat else 0.0)))
    scene.collection.objects.link(cam)
    scene.camera = cam
    size = 2048 if SPOTS[kind][2] > 600 else 1024
    picture(scene, size, size, 28)
    scene.view_settings.exposure = 0.75
    scene.render.filepath = str(to / f"{kind}{seat and '_' + seat}.png")
    bpy.ops.render.render(write_still=True)


# --- Baking ---------------------------------------------------------------------------------

def bake(obj, size: int, kind: str, samples: int, margin: int) -> np.ndarray:
    image = bpy.data.images.new("bake", size, size, alpha=False, float_buffer=True)
    for slot in obj.material_slots:
        tree = slot.material.node_tree
        spot = tree.nodes.get("bake") or tree.nodes.new("ShaderNodeTexImage")
        spot.name, spot.image = "bake", image
        tree.nodes.active = spot
    bpy.context.scene.cycles.samples = samples
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type=kind, margin=margin)
    out = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(out)
    return out.reshape(size, size, 4)[::-1, :, :3].copy()


def drop_unseen(obj) -> None:
    """Takes away every face that the eye can't see from anywhere on the screen. Only what stands from the start hides others."""
    skin = bmesh.new()
    skin.from_mesh(obj.data)
    bmesh.ops.triangulate(skin, faces=skin.faces)
    stage = skin.faces.layers.int["stage"]
    skin.verts.ensure_lookup_table()
    first = [f for f in skin.faces if f[stage] == 0]
    tree = BVHTree.FromPolygons([v.co for v in skin.verts], [[v.index for v in f.verts] for f in first], epsilon=0.0)
    eyes = [Vector((math.sin(math.radians(yaw)) * math.cos(math.radians(up)), -math.cos(math.radians(yaw)) * math.cos(math.radians(up)), math.sin(math.radians(up)))) for up in (24, 45, 64) for yaw in (-36, -12, 12, 36)]
    gone = []
    for f in skin.faces:
        if f.calc_area() < 1e-7:
            gone.append(f)
            continue
        middle = f.calc_center_median()
        spots = [middle] + [v.co.lerp(middle, 0.12) for v in f.verts] + [(a.co + b.co).lerp(middle * 2, 0.1) / 2 for a, b in zip(f.verts, [*f.verts[1:], f.verts[0]])]
        if not any(f.normal.dot(eye) > 0.02 and any(tree.ray_cast(p + f.normal * 0.003 + eye * 0.002, eye)[0] is None for p in spots) for eye in eyes):
            gone.append(f)
    bmesh.ops.delete(skin, geom=gone, context="FACES")
    skin.to_mesh(obj.data)
    skin.free()


def seen_by_painter(obj, at: np.ndarray, normal: np.ndarray, known: np.ndarray) -> np.ndarray:
    """How well the painted picture covers each texel: 0 where something stands before it or it turns away."""
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    facing = normal @ np.array(EYE)
    out = np.zeros(facing.shape, np.float32)
    for y, x in np.argwhere(known & (facing > 0.10)):
        p = Vector(at[y, x])
        if tree.ray_cast(p + Vector(normal[y, x]) * 0.004 + EYE * 0.012, EYE)[0] is None:
            out[y, x] = min(1.0, (facing[y, x] - 0.10) / 0.18)
    return out


def sample(paint: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """The picture between its pixels."""
    tall, wide = paint.shape[:2]
    x, y = np.clip(x, 0, wide - 1.001), np.clip(y, 0, tall - 1.001)
    i, j = x.astype(int), y.astype(int)
    a, b = (x - i)[..., None], (y - j)[..., None]
    return (paint[j, i] * (1 - a) + paint[j, i + 1] * a) * (1 - b) + (paint[j + 1, i] * (1 - a) + paint[j + 1, i + 1] * a) * b


def edges(image: np.ndarray) -> np.ndarray:
    return np.hypot(*np.gradient(image.mean(axis=2)))


def settle(kind: str, paint: np.ndarray) -> np.ndarray:
    """Painters drift by a few pixels. Measures by how much, all over the picture, against the render they worked
    from (paint/looks, made by `look`), and moves the paint back."""
    file = PAINT / "looks" / f"{kind}.png"
    if not file.exists():
        sys.exit(f"run `forts.py look {kind}` first: the paint is checked against it")
    size = paint.shape[0]
    first = np.asarray(Image.open(file).convert("RGB").resize((size, size), Image.LANCZOS), np.float32) / 255
    for step, part in ((size // 8, size // 5), (size // 16, size // 10)):  # roughly, then finely
        a, b = edges(first), edges(paint)
        spots = np.arange(step // 2, size, step)
        moves = np.zeros((len(spots), len(spots), 3))
        for j, y in enumerate(spots):
            for i, x in enumerate(spots):
                y0, x0 = (int(np.clip(v - part // 2, 0, size - part)) for v in (y, x))
                p, q = a[y0:y0 + part, x0:x0 + part], b[y0:y0 + part, x0:x0 + part]
                f = np.fft.ifft2(np.fft.fft2(q - q.mean()) * np.conj(np.fft.fft2(p - p.mean()))).real
                dy, dx = (v if v < part / 2 else v - part for v in np.unravel_index(f.argmax(), f.shape))
                sure = f.max() / (p.std() * q.std() * part * part + 1e-9)
                if max(abs(dy), abs(dx)) < size * 0.02:
                    moves[j, i] = dy * sure, dx * sure, sure
        moves = gaussian_filter(moves, (0.9, 0.9, 0))
        drift = moves[..., :2] / np.maximum(moves[..., 2:], 1e-3)
        print("DRIFT", kind, np.abs(drift).max(axis=(0, 1)).round(1), "sure", round(float(moves[..., 2].mean()), 2), flush=True)
        field = np.dstack([np.asarray(Image.fromarray(drift[..., k].astype(np.float32)).resize((size, size), Image.BICUBIC)) for k in (0, 1)])
        y, x = np.mgrid[0:size, 0:size]
        paint = sample(paint, x + field[..., 1], y + field[..., 0]).astype(np.float32)
    return paint


def match_land(kind: str, paint: np.ndarray) -> np.ndarray:
    """Brings the paint to the light of the land: its open ground, at the picture's edges, gets the color of the land's own picture."""
    side = paint.shape[0] // 12
    edge = np.concatenate([paint[:side].reshape(-1, 3), paint[-side:].reshape(-1, 3)]) ** 2.2
    land = (np.asarray(Image.open(OUT / "ground.webp").convert("RGB").resize((256, 256)), np.float32).reshape(-1, 3) / 255) ** 2.2
    share = np.median(land, axis=0) / np.median(edge, axis=0)
    share = (share / share.mean()) ** 0.5 * 1.55  # only the hue is the land's; the map's shader takes off some of the light
    print("LIGHT", kind, share.round(2), flush=True)
    return np.clip(paint ** 2.2 * share, 0, 1) ** (1 / 2.2)


def on_paint(kind: str, paint: np.ndarray, at: np.ndarray) -> np.ndarray:
    share = paint.shape[0] / SPOTS[kind][4]
    return sample(paint, paint.shape[1] / 2 + at[..., 0] * share, paint.shape[0] / 2 - (at[..., 1] + at[..., 2] - MIDDLE) * math.sqrt(0.5) * share)


def lay_paint(kind: str, obj, color: np.ndarray, at: np.ndarray, normal: np.ndarray, paint: np.ndarray) -> np.ndarray:
    known = (np.abs(normal).sum(axis=2) > 0.5) & (np.abs(at).sum(axis=2) > 1e-6)
    sees = seen_by_painter(obj, at, normal, known)
    painted = on_paint(kind, paint, at)
    # What the paint can't reach takes the difference that paint made near it to what is of the same color: rock from rock
    kin = color / np.maximum(color.sum(axis=2, keepdims=True), 0.15) * 1.6
    good = np.argwhere(sees > 0.9)
    good = good[np.random.default_rng(3).permutation(len(good))[:60000]]
    gy, gx = good.T
    ratio = np.clip((painted[gy, gx] + 0.03) / (color[gy, gx] + 0.03), 0.3, 3.5)
    tree = cKDTree(np.hstack([at[gy, gx], normal[gy, gx] * 0.25, kin[gy, gx]]))
    left = np.argwhere(known & (sees < 1.0))
    ly, lx = left.T
    _, who = tree.query(np.hstack([at[ly, lx], normal[ly, lx] * 0.25, kin[ly, lx]]), k=24, workers=-1)
    filled = color.copy()
    filled[ly, lx] = np.clip(color[ly, lx] * np.median(ratio[who], axis=1), 0, 1)
    # Ground that lies black under a building of a later stage looks like the ground beside it
    bare = (normal[ly, lx, 2] > 0.7) & (color[ly, lx].max(axis=1) < 0.24)
    by, bx = ly[bare], lx[bare]
    beside = cKDTree(np.hstack([at[gy, gx], normal[gy, gx]]))
    _, who = beside.query(np.hstack([at[by, bx], normal[by, bx]]), k=60, workers=-1)
    filled[by, bx] = np.median(painted[gy, gx][who], axis=1)
    out = filled * (1 - sees[..., None]) + painted * sees[..., None]
    # Bleed over the edges of the islands, for smaller versions of the sheet
    empty = ~known
    if empty.any():
        from scipy.ndimage import distance_transform_edt

        near = distance_transform_edt(empty, return_distances=False, return_indices=True)
        out = out[near[0], near[1]]
    return out


def build(kind: str, sheet: Image.Image, ground: Image.Image, lit: bool) -> None:
    obj = model(kind)
    x, y, size, _span, _wide = SPOTS[kind]
    drop_unseen(obj)
    obj.data.uv_layers.new(name="sheet")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0010 if size > 600 else 0.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    if lit:
        cover(kind, obj, sheet, ground)
    full = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    for name, most in zip(SIZES, DETAIL.get(kind, DETAIL[""])):
        if most:
            small = obj.modifiers.get("small") or obj.modifiers.new("small", "DECIMATE")
            small.ratio = min(1.0, most / full)
        write(obj, kind, name, (x, y, size))


def cover(kind: str, obj, sheet: Image.Image, ground: Image.Image) -> None:
    """Bakes the light on a model and on the land around it, and lays the paint over it."""
    scene = bpy.context.scene
    x, y, size, span, _wide = SPOTS[kind]
    scene.render.engine = "CYCLES"
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    light(scene)
    bpy.ops.mesh.primitive_plane_add(size=span)
    plane = bpy.context.object
    white = bpy.data.materials.new("white")
    white.use_nodes = True
    tree = white.node_tree
    tree.nodes.clear()
    tree.links.new(node(tree, "ShaderNodeBsdfDiffuse", Color=(0.5, 0.5, 0.5, 1)).outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    plane.data.materials.append(white)
    plane.hide_render = kind in SUNK
    look = bake(obj, size, "COMBINED", 24, 0)
    glow = bake(obj, size, "EMIT", 4, 0)
    at = bake(obj, size, "POSITION", 1, 0)
    normal = bake(obj, size, "NORMAL", 1, 0) * 2 - 1
    normal[np.abs(normal + 1).sum(axis=2) < 1e-3] = 0
    plane.hide_render = False
    floor = bake(plane, CELL, "COMBINED", 64, 0)

    # Open ground in the sun is 1, as on the land
    open_light = np.median(np.concatenate([floor[:4].reshape(-1, 3), floor[-4:].reshape(-1, 3), floor[:, :4].reshape(-1, 3)]), axis=0)
    color = np.clip(look / (open_light / 0.5) * 1.35, 0, 1) ** (1 / 2.2)
    most = glow.max(axis=2, keepdims=True)
    shine = np.clip(most[..., 0] / 5.0, 0, 1)
    pure = (glow / np.maximum(most, 1e-4)) ** (1 / 2.2) * (0.62 + 0.38 * np.clip(most / 16.0, 0, 1))
    color = np.where(most > 1.5, np.clip(pure + 0.10 * np.clip(most / 13.0, 0, 1), 0, 1), color)
    share = floor / open_light
    dark = np.clip(1.0 - share.min(axis=2), 0, 1)
    spill = np.clip((share - share.min(axis=2, keepdims=True)) * 0.6, 0, 0.5)
    file = PAINT / f"{kind}.webp"
    if file.exists():
        plane.hide_viewport = True
        paint = np.asarray(Image.open(file).convert("RGB"), np.float32) / 255
        paint = match_land(kind, paint)
        color = lay_paint(kind, obj, color, at, normal, paint)
        # Painted lamps and windows shine as well
        top, low = color.max(axis=2), color.min(axis=2)
        shine = np.maximum(shine * 0.6, np.clip((top - 0.72) / 0.2, 0, 1) * np.clip(((top - low) / np.maximum(top, 0.01) - 0.38) / 0.2, 0, 1))
        if kind in CLIMBS:
            color = climb(kind, color, at, normal)
        if kind in SHIPS:
            color = armor(kind, color, at)
        cracks, light_in_them = land_paint(kind, obj, paint, span)
        dark = np.maximum(dark, cracks)
        spill = np.maximum(spill, light_in_them)
    if kind in SHIPS:
        color, shine = reactor(kind, color, shine, at)
        dark = 1 - (1 - dark) * (1 - scar(kind, span))
    alpha = np.where(shine > 0.02, 0.55 + 0.45 * shine, 0.5)
    sheet.paste(Image.fromarray((np.dstack([color, alpha]) * 255).clip(0, 255).astype(np.uint8), "RGBA"), (x, y))
    away = np.hypot(*np.meshgrid(np.linspace(-1, 1, CELL), np.linspace(-1, 1, CELL)))
    fade = np.clip((1.0 - away) / 0.25, 0, 1)
    slot = list(SPOTS).index(kind)
    ground.paste(Image.fromarray((np.dstack([spill * fade[..., None], dark * fade]) * 255).astype(np.uint8), "RGBA"), (slot % 3 * CELL, slot // 3 * CELL))
    bpy.data.objects.remove(plane)


def climb(kind: str, color: np.ndarray, at: np.ndarray, normal: np.ndarray) -> np.ndarray:
    """Adds the light from the middle to all that faces it, less the farther and the higher it is."""
    strong, tone = CLIMBS[kind]
    way = np.dstack([-at[..., 0], -at[..., 1], -0.45 - at[..., 2]])
    far = np.linalg.norm(way, axis=2)
    faces = np.clip((way * normal).sum(axis=2) / np.maximum(far, 1e-3) * 0.8 + 0.2, 0, 1)
    light = strong * faces * np.clip(1.25 - far / (SUNK[kind] * 1.35), 0, 1) * np.clip(1.0 - at[..., 2] / 0.75, 0, 1)
    flat = color ** 2.2
    return np.clip(flat + (flat * 2.2 + 0.035) * light[..., None] * np.array(tone), 0, 1) ** (1 / 2.2)


def reactor(kind: str, color: np.ndarray, shine: np.ndarray, at: np.ndarray) -> tuple:
    """Draws the rings of light on a ship's reactor. Blue enough all over to take the color of its owner."""
    u, v, w = hulls(kind)[0].within(at[..., 0], at[..., 1], at[..., 2])
    out, turn = np.hypot(v, w - 0.345) / REACTOR, np.arctan2(w - 0.345, v)
    face = (np.abs(u - 0.02) < 0.012) & (out < 1.01) & (np.abs(at).sum(axis=2) > 0)
    ridge = lambda a, b: np.clip((out - a) / 0.025, 0, 1) * np.clip((b - out) / 0.025, 0, 1)
    spokes = 1 - 0.75 * (np.abs(((turn * 12 / math.tau) % 1) - 0.5) > 0.44)
    light = np.maximum.reduce([np.clip((0.42 - out) / 0.05, 0, 1) * (1.15 - 0.6 * out), ridge(0.50, 0.66) * 0.80, ridge(0.76, 0.93) * spokes * 0.72])[..., None]
    hot = np.clip(1 - out / 0.36, 0, 1)[..., None] ** 0.7
    lit = np.array([0.10, 0.80, 0.98]) * (1 - hot) + np.array([0.60, 1.0, 1.0]) * hot
    drawn = np.array([0.02, 0.13, 0.18]) * (1 - light.clip(0, 1)) + lit * light.clip(0, 1)
    return np.where(face[..., None], drawn, color), np.where(face, light[..., 0].clip(0, 1) * 0.9, shine)


def armor(kind: str, color: np.ndarray, at: np.ndarray) -> np.ndarray:
    """A hull is paler and colder than the rock it lies in, or the two run together at the size of a phone."""
    mask = np.zeros(color.shape[:2])
    for hull, (back, front) in zip(hulls(kind), ((-2.1, 0.15), (-0.2, 1.4))):
        u, v, w = hull.within(at[..., 0], at[..., 1], at[..., 2])
        wide = 0.75 if back > -1 else np.where((u > -0.84) & (u < -0.02), 1.18, 0.75)
        mask = np.maximum(mask, np.clip((w - 0.10) / 0.12, 0, 1) * np.clip((wide - np.abs(v)) / 0.05, 0, 1) * ((u > back) & (u < front)))
    warm = np.clip((color[..., 0] - color[..., 2]) / np.maximum(color.max(axis=2), 0.02) * 3 - 0.6, 0, 1)
    mask *= (1 - warm * 0.7) * np.clip((0.85 - color.max(axis=2)) / 0.3, 0, 1)
    return np.clip(color ** 2.2 * (1 + mask[..., None] * 0.55) + mask[..., None] * np.array([0.022, 0.030, 0.038]), 0, 1) ** (1 / 2.2)


def scar(kind: str, span: float) -> np.ndarray:
    """How dark the ground is where the ship slid over it before it dug in, and where it burned it: streaks along its way."""
    chance = np.random.default_rng(len(kind))
    line = (np.arange(CELL) + 0.5) / CELL * span - span / 2
    x, y = np.meshgrid(line, -line)
    way = math.radians(HALVES[kind][0])
    far, side = x * math.cos(way) + y * math.sin(way), -x * math.sin(way) + y * math.cos(way)

    def rough(size: float) -> np.ndarray:
        out = gaussian_filter(chance.standard_normal((CELL, CELL)), size)
        return out / out.std()
    along = np.interp(side + rough(9) * 0.03, np.linspace(-2, 2, 240), gaussian_filter(chance.standard_normal(240), 1.6) * 2.2)
    t = np.clip((far - 1.6) / (span * 0.47 - 1.6), 0, 1)
    half = WIDE * (1.25 - 0.75 * t) * (1 + 0.10 * rough(5))
    track = np.clip((half - np.abs(side)) / 0.16, 0, 1) * (far > 1.6) * np.clip((1 - t) / 0.45, 0, 1)
    track *= np.clip(0.62 + 0.24 * along + 0.10 * rough(2.5), 0, 0.85)
    burned = np.clip((3.6 + 0.35 * rough(14) - np.hypot(x, y)) / 1.4, 0, 1) * np.clip(0.30 + 0.12 * rough(4), 0, 0.6)
    return np.maximum(track, burned)


def land_paint(kind: str, obj, paint: np.ndarray, span: float) -> tuple:
    """The cracks the painter ran over the open ground, and the light in them."""
    line = (np.arange(CELL) + 0.5) / CELL * span - span / 2
    at = np.dstack([*np.meshgrid(line, -line), np.zeros((CELL, CELL))])
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    free = np.array([[tree.ray_cast(Vector(p) + EYE * 0.02, EYE)[0] is None for p in row] for row in at], np.float32)
    inside = np.clip((SPOTS[kind][4] / 2 * 0.94 - np.maximum(np.abs(at[..., 0]), np.abs(at[..., 1]) * 0.75)) / 0.3, 0, 1)
    free *= inside
    look = on_paint(kind, paint, at)
    gray = look.mean(axis=2)
    around = gaussian_filter(gray * free, 7) / np.maximum(gaussian_filter(free, 7), 0.05)
    cracks = np.clip((around - gray) / np.maximum(around, 0.05) * 1.5 - 0.25, 0, 0.85) * free
    if kind in SHIPS:  # painters like to add walls and pits out there; what's far off counts only behind the ship
        cracks *= np.clip((2.75 - np.hypot(at[..., 0], at[..., 1])) / 0.4, 0, 1)
    if kind not in ("nest", "rift"):
        return cracks, np.zeros_like(look)
    # Their cracks burn violet, brightest near the middle, and light the ground beside them
    red, green, blue = (look[..., k] for k in range(3))
    lit = np.clip((np.minimum(red * 1.25, blue) / np.maximum(green, 0.02) - 1.25) / 0.5, 0, 1) * np.clip((blue - 0.16) / 0.14, 0, 1) * free
    near = np.clip(1.5 - np.hypot(at[..., 0], at[..., 1]) / (SPOTS[kind][4] * 0.42), 0, 1)
    heat = gaussian_filter(lit, 0.7) * 1.5 * near
    halo = gaussian_filter(lit * near, 5) * 1.6
    wide = np.clip(gaussian_filter(np.maximum(cracks, lit), 0.8) * 1.7, 0, 0.95)
    return wide, np.clip(heat[..., None] * np.array([0.85, 0.42, 1.0]) + halo[..., None] * np.array([0.42, 0.12, 0.75]), 0, 1)


def on_reactor(kind: str, x: float, y: float, z: float) -> bool:
    if kind not in SHIPS:
        return False
    u, v, w = hulls(kind)[0].within(x, y, z)
    return abs(u - 0.03) < 0.025 and math.hypot(v, w - 0.345) < REACTOR + 0.05


def write(obj, kind: str, name: str, place: tuple) -> None:
    """A plain .obj in land units: x right, y up, z toward the player. UVs are on the shared sheet; a point's red is
    the stage of growth it belongs to, in quarters; its green says it's on a ship's reactor (forts.gd draws that in front
    of the floor of the hole it reaches down into)."""
    mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    mesh.calc_loop_triangles()
    uvs = mesh.uv_layers.active.data
    stages = mesh.attributes["stage"].data
    x, y, size = place
    wide, tall = SHEETS[sheet_of(kind)]
    known: dict = {}
    lines, looks, faces = [], [], []
    for tri in mesh.loop_triangles:
        face = []
        for loop, vertex in zip(tri.loops, tri.vertices):
            p = mesh.vertices[vertex].co
            u, v = uvs[loop].uv
            key = (round(p.x * 100, 1), round(p.z * 100, 1), round(-p.y * 100, 1), stages[tri.polygon_index].value / 4, round((x + u * size) / wide, 5), round(1 - (y + (1 - v) * size) / tall, 5))
            if key not in known:
                known[key] = len(known) + 1
                lines.append("v %g %g %g %g %d 0" % (*key[:4], on_reactor(kind, p.x, p.y, p.z)))
                looks.append("vt %g %g" % key[4:])
            face.append("%d/%d" % (known[key], known[key]))
        faces.append("f " + " ".join(face))
    (OUT / "forts").mkdir(exist_ok=True)
    (OUT / "forts" / f"{kind}{name}.obj").write_text("\n".join(lines + looks + faces) + "\n")
    print("MADE", kind + name, len(faces), "triangles", len(lines), "points", flush=True)


def main(words: list) -> None:
    if words[:1] == ["take"]:
        kind, file = words[1:3]
        paint = np.asarray(Image.open(file).convert("RGB"), np.float32) / 255
        Image.fromarray((settle(kind, paint) * 255).clip(0, 255).astype(np.uint8)).save(PAINT / f"{kind}.webp", quality=90, method=6)
        return
    kinds = [w for w in words if w.partition(":")[0] in SPOTS] or list(SPOTS)
    if "look" in words:
        to = PAINT / "looks"
        to.mkdir(parents=True, exist_ok=True)
        for kind in kinds:
            look(kind.partition(":")[0], kind.partition(":")[2], to)  # home:mountain tries the other seat
        return

    def old(name: str, size: tuple) -> Image.Image:
        file = OUT / name
        before = Image.open(file).convert("RGBA") if file.exists() else None
        return before if before and before.size == size else Image.new("RGBA", size)

    sheets = {name: old(name, size) for name, size in SHEETS.items() if any(sheet_of(kind) == name for kind in kinds)}
    ground = old("forts_ground.webp", (CELL * 3, CELL * 4))
    lit = "shapes" not in words
    for kind in kinds:
        build(kind, sheets[sheet_of(kind)], ground, lit)
    if lit:
        for name, sheet in sheets.items():
            sheet.save(OUT / name, quality=92, method=6, exact=True)
        ground.save(OUT / "forts_ground.webp", quality=90, method=6, exact=True)


if __name__ == "__main__":
    main(sys.argv[1:])
