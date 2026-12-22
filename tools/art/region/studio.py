"""The eye and the sun that every rendered picture of the region shares: from 45 degrees up without
perspective, with the sun in the upper left, a little behind. Needs `pip install bpy` (Blender 5.3 was used).
"""

import math

import bpy

UNIT = 100.0  # land units in one Blender unit


def node(tree, kind: str, **values):
    n = tree.nodes.new(kind)
    for key, value in values.items():
        if key in n.inputs:
            n.inputs[key].default_value = value
        else:
            setattr(n, key, value)
    return n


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
