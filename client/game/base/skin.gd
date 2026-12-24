extends RefCounted
## Collects triangles that carry a picture, tinted at every corner, into one mesh: painted
## ground, cliffs and walls of any shape from a few pictures that repeat.

const Kit := preload("res://art/base/kit.gd")
const KIT_SIDE := 1024.0

var _points := PackedVector2Array()
var _spots := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


## A polygon lying on the ground. tile: how many units the picture covers. colors: one a corner.
func fill(polygon: PackedVector2Array, tile: Vector2, colors: PackedColorArray) -> void:
	var at: int = _points.size()
	for i in polygon.size():
		_points.append(polygon[i])
		_spots.append(polygon[i] / tile)
		_colors.append(colors[i])
	for i: int in Geometry2D.triangulate_polygon(polygon):
		_indices.append(at + i)


func quad(points: Array, spots: Array, colors: Array) -> void:
	var at: int = _points.size()
	for i in 4:
		_points.append(points[i])
		_spots.append(spots[i])
		_colors.append(colors[i])
	_indices.append_array(PackedInt32Array([at, at + 1, at + 2, at, at + 2, at + 3]))


## A part of a picture as seen on the ground or upright: cell is in shares of the picture.
func patch(at: Rect2, cell: Rect2, color: Color = Color.WHITE, lean: Vector2 = Vector2.ZERO) -> void:
	# lean: how far the far edge is moved sideways, and the right edge down
	quad([at.position + Vector2(lean.x, 0), at.position + Vector2(at.size.x + lean.x, lean.y), at.end + Vector2(0, lean.y), at.position + Vector2(0, at.size.y)],
			[cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)], [color, color, color, color])


## Something from the kit, standing on foot, this many units wide.
func thing(name: String, foot: Vector2, wide: float, color: Color = Color.WHITE, turned: bool = false) -> void:
	var cell: Rect2 = Kit.CELLS[name]
	var tall: float = wide * cell.size.y / cell.size.x
	var u: Array = [cell.position.x / KIT_SIDE, cell.end.x / KIT_SIDE]
	if turned:
		u.reverse()
	var v: Array = [cell.position.y / KIT_SIDE, cell.end.y / KIT_SIDE]
	quad([foot + Vector2(-wide / 2, -tall), foot + Vector2(wide / 2, -tall), foot + Vector2(wide / 2, 0), foot + Vector2(-wide / 2, 0)],
			[Vector2(u[0], v[0]), Vector2(u[1], v[0]), Vector2(u[1], v[1]), Vector2(u[0], v[1])], [color, color, color, color])


## The dark something throws where it stands.
func shade(at: Vector2, size: Vector2, strength: float = 0.8) -> void:
	thing("shade", at + Vector2(0, size.y / 2.0), size.x, Color(1, 1, 1, strength))
	for i in 2:  # as flat as it's meant to be
		_points[_points.size() - 4 + i].y = at.y - size.y / 2.0


## The whole picture, standing on foot.
func stand(foot: Vector2, wide: float, tall: float, color: Color = Color.WHITE, turned: bool = false) -> void:
	var left: float = 1.0 if turned else 0.0
	quad([foot + Vector2(-wide / 2, -tall), foot + Vector2(wide / 2, -tall), foot + Vector2(wide / 2, 0), foot + Vector2(-wide / 2, 0)],
			[Vector2(left, 0), Vector2(1.0 - left, 0), Vector2(1.0 - left, 1), Vector2(left, 1)], [color, color, color, color])


func node(picture: Texture2D) -> MeshInstance2D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _spots
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var out := MeshInstance2D.new()
	var mesh := ArrayMesh.new()
	if not _indices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	out.mesh = mesh
	out.texture = picture
	out.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return out
