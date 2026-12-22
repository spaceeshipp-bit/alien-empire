"""Renders the land's pieces with Blender's Cycles: python tools/art/region/bake.py <folder> [samples] [names...]

Needs `pip install bpy scipy pillow` (Blender 5.3 was used). The eye looks from 45 degrees up without
perspective, so pieces fit together. The sun stands in the upper left, a little behind.
"""

import math
import sys
from pathlib import Path

import bpy
import numpy as np
from pieces import MARGIN, PIECES, SIZE, SQUASH, TALL, WIDE
from shape import AXIS_X, AXIS_Y, X, Y, shape

UNIT = 100.0  # land units in one Blender unit


def node(tree, kind: str, **values):
    n = tree.nodes.new(kind)
    for key, value in values.items():
        if key in n.inputs:
            n.inputs[key].default_value = value
        else:
            setattr(n, key, value)
    return n


def rock() -> "bpy.types.Material":
    mat = bpy.data.materials.new("rock")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    link = tree.links.new
    look = node(tree, "ShaderNodeAttribute", attribute_name="look")
    place = node(tree, "ShaderNodeNewGeometry").outputs["Position"]
    grain = node(tree, "ShaderNodeTexNoise", Scale=9.0, Detail=9.0, Roughness=0.72)
    fine = node(tree, "ShaderNodeTexNoise", Scale=38.0, Detail=5.0, Roughness=0.7)
    link(place, grain.inputs["Vector"])
    link(place, fine.inputs["Vector"])
    vary = node(tree, "ShaderNodeMapRange", **{"From Min": 0.3, "From Max": 0.7, "To Min": 0.45, "To Max": 1.7})
    link(grain.outputs[0], vary.inputs["Value"])
    tint = node(tree, "ShaderNodeVectorMath", operation="SCALE")
    link(look.outputs["Color"], tint.inputs[0])
    link(vary.outputs[0], tint.inputs["Scale"])
    bump = node(tree, "ShaderNodeBump", Strength=0.75, Distance=0.05)
    link(grain.outputs[0], bump.inputs["Height"])
    bump2 = node(tree, "ShaderNodeBump", Strength=0.5, Distance=0.016)
    link(fine.outputs[0], bump2.inputs["Height"])
    link(bump.outputs[0], bump2.inputs["Normal"])
    stone = node(tree, "ShaderNodeBsdfPrincipled", Roughness=0.8)
    link(tint.outputs[0], stone.inputs["Base Color"])
    link(bump2.outputs[0], stone.inputs["Normal"])
    mist = node(tree, "ShaderNodeTexNoise", Scale=0.8, Detail=5.0, Distortion=0.8)
    link(place, mist.inputs["Vector"])
    strength = node(tree, "ShaderNodeMapRange", **{"From Min": 0.25, "From Max": 0.75, "To Min": 0.45, "To Max": 1.15})
    link(mist.outputs[0], strength.inputs["Value"])
    abyss = node(tree, "ShaderNodeEmission", Color=(0.16, 0.066, 0.33, 1))
    link(strength.outputs[0], abyss.inputs["Strength"])
    mix = node(tree, "ShaderNodeMixShader")
    link(look.outputs["Alpha"], mix.inputs[0])
    link(stone.outputs[0], mix.inputs[1])
    link(abyss.outputs[0], mix.inputs[2])
    link(mix.outputs[0], node(tree, "ShaderNodeOutputMaterial").inputs[0])
    return mat


def light(scene) -> None:
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 5.2, math.radians(2.5), (1.0, 0.85, 0.70)
    sun.rotation_euler = (math.radians(-34), math.radians(-52), 0)
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.40, 0.62, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world


def picture(scene, wide: int, tall: int, samples: int, clear: bool = False) -> None:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 3
    scene.cycles.seed = 5
    scene.render.film_transparent = clear
    scene.render.resolution_x, scene.render.resolution_y = wide, tall
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.05


def eye(scene, x: float, y: float, wide: float) -> None:
    cam = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", wide / UNIT, 500
    cam.rotation_euler = (math.radians(45), 0, 0)
    cam.location = (x / UNIT, -y / UNIT - 100, 100)
    scene.collection.objects.link(cam)
    scene.camera = cam


def bake(name: str, folder: Path, samples: int, scale: float = 1.0) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    height, color = shape(name)
    ny, nx = height.shape
    points = np.stack([X, -Y, height], -1).reshape(-1, 3).astype(np.float32) / UNIT
    i = (np.arange(ny - 1)[:, None] * nx + np.arange(nx - 1)[None, :]).ravel()
    faces = np.stack([i, i + nx, i + nx + 1, i + 1], 1).astype(np.int32)
    mesh = bpy.data.meshes.new("land")
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(len(faces), dtype=np.int32) * 4)
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    mesh.attributes.new("look", "FLOAT_COLOR", "POINT").data.foreach_set("color", color.ravel())
    mesh.update(calc_edges=True)
    mesh.materials.append(rock())
    scene.collection.objects.link(bpy.data.objects.new("land", mesh))
    light(scene)
    eye(scene, SIZE / 2, SIZE / 2, max(WIDE, TALL))
    picture(scene, round(WIDE * scale), round(TALL * scale), samples)
    scene.render.filepath = str((folder / f"{name}.png").resolve())
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 48
    size = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
    for piece in sys.argv[4:] or PIECES:
        bake(piece, out, count, size)
