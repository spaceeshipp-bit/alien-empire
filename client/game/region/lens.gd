extends RefCounted
## How the region is seen: from 45 degrees up, with the far land shrinking toward a
## horizon. Land units: 128 to a tile, y toward the player. The ground's shader does the same
## sum (land.gd, PROJECT), so whatever is placed with to_screen() stands exactly on it.

const TILE := 128.0
const SQUASH := 0.70710678  # what the slanted view leaves of depth
## Land farther than this (as a share of the size at the middle) is lost in the haze.
const FARTHEST := 0.21
## [zoom, how far the horizon is above the middle, in pixels]. In the region view it shows;
## closer in it would only take room from the battle, and from far up you look down.
const HORIZONS: Array = [[0.2, 1600.0], [0.33, 1120.0], [0.42, 700.0], [0.6, 700.0], [0.85, 1150.0], [1.2, 1300.0]]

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
