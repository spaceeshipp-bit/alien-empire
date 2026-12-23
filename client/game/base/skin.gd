extends RefCounted
## Collects triangles that carry a picture, tinted at every corner, into one mesh: painted
## ground, cliffs and walls of any shape from a few pictures that repeat.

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
