extends RefCounted
## How the region is seen: a camera that looks down at 45 degrees. Land units: 128 to a tile, x to
## the right, y toward the player. The 3D camera is set from the same numbers (aim), so whatever is
## drawn flat at to_screen() stands exactly on the ground.

const TILE := 128.0
const SQUASH := 0.70710678  # what the slanted view leaves of depth
## Land that looks smaller than this (as a share of the size at the middle) is lost in the haze.
const FARTHEST := 0.2
## [zoom, how far the horizon is above the middle, in pixels]. In the region view it shows;
## closer in it would only take room from the battle, and from far up you look down.
const HORIZONS: Array = [[0.2, 1600.0], [0.33, 1000.0], [0.42, 590.0], [0.55, 590.0], [0.85, 1150.0], [1.2, 1300.0]]

var eye: Vector2 = Vector2.ZERO  # the land at the middle
var middle: Vector2 = Vector2(360, 800)
var zoom: float = 0.5
var horizon: float = 560.0


func set_zoom(value: float) -> void:
	zoom = value
	horizon = HORIZONS[0][1] if value <= HORIZONS[0][0] else HORIZONS[-1][1]
	for i in HORIZONS.size() - 1:
		if value > HORIZONS[i][0] and value <= HORIZONS[i + 1][0]:
			horizon = lerpf(HORIZONS[i][1], HORIZONS[i + 1][1], smoothstep(HORIZONS[i][0], HORIZONS[i + 1][0], value))


## How big things there look, 1 at the middle. More toward the player, less toward the horizon.
func nearness(land: Vector2) -> float:
	return horizon / maxf(horizon - (land.y - eye.y) * SQUASH * zoom, horizon * 0.3)


func to_screen(land: Vector2) -> Vector2:
	return middle + Vector2(land.x - eye.x, (land.y - eye.y) * SQUASH) * zoom * nearness(land)


func to_land(at: Vector2) -> Vector2:
	var from: Vector2 = at - middle
	var down: float = from.y * horizon / maxf(horizon + from.y, horizon * FARTHEST)
	return eye + Vector2(from.x * (horizon - down) / horizon, down / SQUASH) / zoom


## The land that can be seen in a window of this size, haze and all.
func seen(window: Vector2) -> Rect2:
	var out := Rect2(to_land(window), Vector2.ZERO)
	var top: float = maxf(0.0, middle.y - horizon * (1.0 - FARTHEST))
	for corner: Vector2 in [Vector2(0, window.y), Vector2(0, top), Vector2(window.x, top)]:
		out = out.expand(to_land(corner))
	return out


## Sets a 3D camera to see the land (x, height, y) just as to_screen() does.
func aim(camera: Camera3D, window: Vector2) -> void:
	const CLOSE := 60.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var px: float = CLOSE / horizon  # one pixel, at the near plane
	camera.set_frustum(window.y * px, Vector2(window.x / 2.0 - middle.x, middle.y - window.y / 2.0) * px, CLOSE, 90000.0)
	camera.rotation = Vector3(-PI / 4.0, 0, 0)
	camera.position = Vector3(eye.x, 0, eye.y) + Vector3(0, SQUASH, SQUASH) * horizon / zoom
