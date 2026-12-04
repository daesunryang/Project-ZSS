class_name BusanKit
extends RefCounted
## The modelled details of the real Busan map in the photo-textured set
## (branch art-real-busan): windows that lie in the wall, pipes, outdoor
## units, shop fronts, signs, water tanks, stair heads, retaining walls and
## steps. The pieces are made in Blender
## (tools/blender/realpilot_env_busan.py, assets/models/realpilot/env/busan/).
##
## Nothing here is instanced: a Builder copies the pieces, moved and scaled,
## into ONE mesh for a map cell, drawn by RealPilotEnv.parts_material(). So
## a street of windows is one draw call, and every vertex knows which
## building of the cell it belongs to (UV2.x), which lets the shader take a
## building away or cut it open. Presentation only.

const DIRECTORY: String = "busan/"
## The windows of the storeys above the first, by BusanBuildingLook.Style:
## how wide a bay is, the opening, how high its sill lies above the floor.
## The same numbers as in assets/shaders/busan_shell_real.gdshader.
const STYLE_BAY_M: PackedFloat32Array = [2.4, 3.0, 3.0]
const STYLE_WINDOW_M: PackedVector2Array = [Vector2(1.5, 1.2), Vector2(2.1, 1.5), Vector2(2.0, 1.6)]
const STYLE_SILL_M: PackedFloat32Array = [0.95, 0.75, 0.7]
const STYLE_PIECES: PackedStringArray = ["win_home", "win_apartment", "win_shop"]
const BARS_PIECE: String = "win_home_bars"
## An opening is never wider than this share of its bay.
const MAX_FILL: float = 0.86
const VERTICES_PER_TRIANGLE: int = 3
const BOX_FACES: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]


## One piece: its triangles one after the other (no index).
class Piece:
	extends RefCounted
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	var _tinted: Dictionary[Color, PackedColorArray] = {}

	## The colours times `tint` (the layers in the alpha stay).
	func colors_tinted(tint: Color) -> PackedColorArray:
		if tint == Color.WHITE:
			return colors
		if not _tinted.has(tint):
			var made: PackedColorArray = colors.duplicate()
			for index: int in range(made.size()):
				var color: Color = made[index]
				made[index] = Color(color.r * tint.r, color.g * tint.g, color.b * tint.b, color.a)
			_tinted[tint] = made
		return _tinted[tint]

	func triangle_count() -> int:
		@warning_ignore("integer_division")
		return vertices.size() / VERTICES_PER_TRIANGLE


static var _pieces: Dictionary[String, Piece] = {}
static var _box: Piece = null


## A piece of the kit ("win_home"), null when its file is missing.
static func piece(name: String) -> Piece:
	if _pieces.has(name):
		return _pieces[name]
	var made: Piece = null
	var path: String = RealPilotEnv.DIRECTORY + DIRECTORY + name + ".glb"
	if ResourceLoader.exists(path, "PackedScene"):
		var scene: PackedScene = load(path) as PackedScene
		var root: Node = scene.instantiate() if scene != null else null
		if root != null:
			var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D:
				parts.push_front(root)
			if parts.size() == 1 and (parts[0] as MeshInstance3D).mesh != null:
				made = _unindexed((parts[0] as MeshInstance3D).mesh)
			root.free()
	if made == null:
		push_warning("[busan_kit] piece missing or not one mesh: " + name)
	_pieces[name] = made
	return made


static func _unindexed(mesh: Mesh) -> Piece:
	var made: Piece = Piece.new()
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			indices = PackedInt32Array(range(vertices.size()))
		for index: int in indices:
			made.vertices.append(vertices[index])
			made.normals.append(normals[index])
			made.colors.append(colors[index] if index < colors.size() else Color.WHITE)
	return made


## A unit box (-0.5 .. 0.5), white, layer 0: for Builder.add_box.
static func unit_box() -> Piece:
	if _box != null:
		return _box
	_box = Piece.new()
	for normal: Vector3 in BOX_FACES:
		var u: Vector3 = Vector3(normal.y, normal.z, normal.x)
		var v: Vector3 = normal.cross(u)
		var corners: Array[Vector3] = [normal - u - v, normal + u - v, normal + u + v, normal - u + v]
		# Clockwise seen from outside, as Godot wants front faces.
		for corner: int in [0, 2, 1, 0, 3, 2]:
			_box.vertices.append(corners[corner] * 0.5)
			_box.normals.append(normal)
			_box.colors.append(Color.WHITE)
	return _box


## Collects the triangles of one cell.
class Builder:
	extends RefCounted
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	var flags: PackedVector2Array = []
	var pieces: int = 0

	## A piece at `pose` (cell metres). `part`: the number of its building in
	## the cell (-1: of no building). `tint` multiplies its colours.
	func add(kit_piece: Piece, pose: Transform3D, part: int = -1, tint: Color = Color.WHITE) -> void:
		if kit_piece == null or kit_piece.vertices.is_empty():
			return
		vertices.append_array(pose * kit_piece.vertices)
		normals.append_array(Transform3D(pose.basis.orthonormalized(), Vector3.ZERO) * kit_piece.normals)
		colors.append_array(kit_piece.colors_tinted(tint))
		_flag(kit_piece.vertices.size(), part)
		pieces += 1

	## A box of one texture layer: the unit box at `pose`, `color` rgb its
	## tint and `layer_alpha` its layer (RealPilotEnv.layer_alpha).
	func add_box(pose: Transform3D, layer_alpha: float, color: Color = Color.WHITE, part: int = -1) -> void:
		var box: Piece = BusanKit.unit_box()
		vertices.append_array(pose * box.vertices)
		normals.append_array(Transform3D(pose.basis.orthonormalized(), Vector3.ZERO) * box.normals)
		var fill: PackedColorArray = []
		fill.resize(box.vertices.size())
		fill.fill(Color(color.r, color.g, color.b, layer_alpha))
		colors.append_array(fill)
		_flag(box.vertices.size(), part)
		pieces += 1

	## A four-cornered face (corners going round) whose front looks toward `toward`.
	func add_face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3, layer_alpha: float, color: Color = Color.WHITE, part: int = -1) -> void:
		var normal: Vector3 = (c - a).cross(b - a).normalized()
		if normal.dot(toward) < 0.0:
			var swap: Vector3 = b
			b = d
			d = swap
			normal = -normal
		vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))
		for index: int in range(6):
			normals.append(normal)
			colors.append(Color(color.r, color.g, color.b, layer_alpha))
		_flag(6, part)

	## A block from its eight corners: the four of its bottom going round, then
	## the four of its top above them (BusanTerrainGeometry.wall_prisms). No bottom face.
	func add_prism(corners: PackedVector3Array, layer_alpha: float, color: Color = Color.WHITE, part: int = -1) -> void:
		var middle: Vector3 = Vector3.ZERO
		for corner: Vector3 in corners:
			middle += corner / float(corners.size())
		add_face(corners[4], corners[5], corners[6], corners[7], Vector3.UP, layer_alpha, color, part)
		for side: int in range(4):
			var next: int = (side + 1) % 4
			var face_middle: Vector3 = (corners[side] + corners[next] + corners[next + 4] + corners[side + 4]) * 0.25
			add_face(corners[side], corners[next], corners[next + 4], corners[side + 4], face_middle - middle, layer_alpha, color, part)
		pieces += 1

	func _flag(count: int, part: int) -> void:
		var fill: PackedVector2Array = []
		fill.resize(count)
		fill.fill(Vector2(float(part), RealPilotEnv.FLAG_PART) if part >= 0 else Vector2.ZERO)
		flags.append_array(fill)

	func triangle_count() -> int:
		@warning_ignore("integer_division")
		return vertices.size() / VERTICES_PER_TRIANGLE

	func is_empty() -> bool:
		return vertices.is_empty()

	## The mesh of what was collected (one surface, RealPilotEnv.parts_material()), null when empty.
	func commit() -> ArrayMesh:
		if vertices.is_empty():
			return null
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV2] = flags
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, RealPilotEnv.parts_material())
		return mesh


## The pose of a wall piece: its origin at `at` on the wall, looking along
## `normal` (x, z), `scale` its own x (along the wall), y and z.
static func wall_pose(at: Vector3, normal: Vector2, scale: Vector3 = Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(normal.x, normal.y)).scaled_local(scale), at)


## How many bays a wall `run_m` long has in a style, at least one.
static func bays_of(run_m: float, style: int) -> int:
	return maxi(roundi(run_m / STYLE_BAY_M[style]), 1)


## How wide the opening of a window is in a bay `pitch_m` wide.
static func opening_width(pitch_m: float, style: int) -> float:
	return minf(STYLE_WINDOW_M[style].x, MAX_FILL * pitch_m)
