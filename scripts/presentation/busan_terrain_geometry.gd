class_name BusanTerrainGeometry
extends RefCounted
## Pure geometry of the real Busan map's looks (busan-phase0,
## notes/busan-phase0.md "2026-12-03 화면"): from the land of a cell
## (BusanCellTerrain) and its buildings to mesh arrays, texture bytes and
## box transforms. No nodes, no rendering: BusanTerrainVisuals turns these
## into what is drawn. Everything is counted from the cell's low corner
## (x, z in metres, y the height above the flat ground of the rules) unless
## said otherwise, and is the same on every client.

const CM_PER_M: float = 100.0
const BYTES_PER_PIXEL: int = 3
const COLOR_MAX: float = 255.0
const HASH_PIXEL_X: int = 374761393
const HASH_PIXEL_Z: int = 668265263
const HASH_MIX: int = 1274126177
const HASH_MASK: int = 0x7fffffff
const HASH_LEVELS: int = 1024
const TRIANGLES_PER_QUAD: int = 2
const INDICES_PER_QUAD: int = 6
## Sides of a sign (StructureGrid rotations): the way its face looks.
const SIDE_NORMALS: Array[Vector2] = [Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0)]


## Where a shop sign hangs and what it says (world metres).
class SignPlace:
	extends RefCounted
	var building_id: String = ""
	var text: String = ""
	## The middle of the board's back, on the wall above the door.
	var anchor: Vector3 = Vector3.ZERO
	## The way the sign looks, on the ground plane (unit length).
	var normal: Vector2 = Vector2(0.0, 1.0)
	var width_m: float = 1.0
	var board_color: Color = Color.WHITE


# ------------------------------------------------------------ ground mesh

## Vertices along one side of a cell's ground mesh.
static func ground_row(tiles_per_cell: int, step_tiles: int) -> int:
	@warning_ignore("integer_division")
	return tiles_per_cell / step_of(tiles_per_cell, step_tiles) + 1


## The step that is used: `step_tiles` when it divides the cell evenly,
## otherwise 1 (every tile corner).
static func step_of(tiles_per_cell: int, step_tiles: int) -> int:
	return step_tiles if step_tiles >= 1 and tiles_per_cell % step_tiles == 0 else 1


static func ground_vertex_count(tiles_per_cell: int, step_tiles: int) -> int:
	var row: int = ground_row(tiles_per_cell, step_tiles)
	return row * row


static func ground_triangle_count(tiles_per_cell: int, step_tiles: int) -> int:
	var quads: int = ground_row(tiles_per_cell, step_tiles) - 1
	return quads * quads * TRIANGLES_PER_QUAD


## Mesh arrays (Mesh.ARRAY_*) of the ground of a cell: one vertex per
## `step_tiles` tile corners, at the height of that corner, one texture
## across the cell, smooth normals. Empty for a cell without heights.
static func ground_arrays(terrain: BusanCellTerrain, module_m: float, step_tiles: int) -> Array:
	var size: int = terrain.tiles_per_cell
	if terrain.corner_height_cm.is_empty() or size <= 0:
		return []
	var step: int = step_of(size, step_tiles)
	var row: int = ground_row(size, step)
	var corner_row: int = size + 1
	var spacing: float = float(step) * module_m
	var heights: PackedFloat32Array = []
	heights.resize(row * row)
	for z: int in range(row):
		for x: int in range(row):
			heights[x + z * row] = float(terrain.corner_height_cm[x * step + z * step * corner_row]) / CM_PER_M
	var vertices: PackedVector3Array = []
	vertices.resize(row * row)
	var normals: PackedVector3Array = []
	normals.resize(row * row)
	var uvs: PackedVector2Array = []
	uvs.resize(row * row)
	var last: int = row - 1
	for z: int in range(row):
		for x: int in range(row):
			var at: int = x + z * row
			vertices[at] = Vector3(float(x) * spacing, heights[at], float(z) * spacing)
			uvs[at] = Vector2(float(x) / float(last), float(z) / float(last))
			var low_x: int = maxi(x - 1, 0)
			var high_x: int = mini(x + 1, last)
			var low_z: int = maxi(z - 1, 0)
			var high_z: int = mini(z + 1, last)
			var slope_x: float = (heights[high_x + z * row] - heights[low_x + z * row]) / (float(high_x - low_x) * spacing)
			var slope_z: float = (heights[x + high_z * row] - heights[x + low_z * row]) / (float(high_z - low_z) * spacing)
			normals[at] = Vector3(-slope_x, 1.0, -slope_z).normalized()
	var indices: PackedInt32Array = []
	indices.resize(last * last * INDICES_PER_QUAD)
	var next: int = 0
	for z: int in range(last):
		for x: int in range(last):
			var at: int = x + z * row
			# Clockwise seen from above: the front of the ground is its top.
			indices[next] = at
			indices[next + 1] = at + 1
			indices[next + 2] = at + row
			indices[next + 3] = at + 1
			indices[next + 4] = at + row + 1
			indices[next + 5] = at + row
			next += INDICES_PER_QUAD
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


# ------------------------------------------------------------ ground colours

## The colour of a tile of a cell: water bed, then the way it is part of,
## then the levelled ground of a building, forest, grass, plain ground.
static func tile_color(terrain: BusanCellTerrain, index: int, settings: BusanPresentationSettings) -> Color:
	var water: int = terrain.river[index] if index < terrain.river.size() else ProceduralCellTerrain.LAND
	if water == ProceduralCellTerrain.WATER:
		return settings.water_bed_color
	match terrain.surface[index] if index < terrain.surface.size() else BusanCellTerrain.SURFACE_GROUND:
		BusanCellTerrain.SURFACE_ROAD_MAJOR:
			return settings.road_major_color
		BusanCellTerrain.SURFACE_ROAD_MINOR:
			return settings.road_minor_color
		BusanCellTerrain.SURFACE_ALLEY:
			return settings.alley_color
		BusanCellTerrain.SURFACE_FOOTPATH:
			return settings.footpath_color
		BusanCellTerrain.SURFACE_STEPS:
			return settings.steps_color
		BusanCellTerrain.SURFACE_SAND:
			return settings.sand_color
		BusanCellTerrain.SURFACE_PAVED:
			return settings.paved_color
	if water == ProceduralCellTerrain.BRIDGE:
		return settings.road_minor_color
	if index < terrain.pad.size() and terrain.pad[index] != 0:
		return settings.pad_color
	var flags: int = terrain.flags[index] if index < terrain.flags.size() else 0
	if flags & BusanCellTerrain.FLAG_FOREST != 0:
		return settings.forest_color
	if flags & BusanCellTerrain.FLAG_GREEN != 0:
		return settings.green_color
	return settings.ground_color


## Pixels along one side of a cell's colour texture.
static func texture_side(terrain: BusanCellTerrain, settings: BusanPresentationSettings) -> int:
	return terrain.tiles_per_cell * (settings.backdrop_pixels_per_tile if terrain.backdrop else settings.ground_pixels_per_tile)


## The colour texture of a cell as RGB8 bytes, row first, texture_side()
## pixels a side: every tile in its colour, every pixel a little brighter
## or darker by a hash of where it is in the world.
static func ground_image_bytes(terrain: BusanCellTerrain, settings: BusanPresentationSettings) -> PackedByteArray:
	var size: int = terrain.tiles_per_cell
	var per_tile: int = settings.backdrop_pixels_per_tile if terrain.backdrop else settings.ground_pixels_per_tile
	var side: int = size * per_tile
	var bytes: PackedByteArray = []
	bytes.resize(side * side * BYTES_PER_PIXEL)
	if terrain.surface.is_empty():
		return bytes
	var tint: Color = settings.backdrop_tint if terrain.backdrop else Color.WHITE
	var first_x: int = terrain.cell.x * side
	var first_z: int = terrain.cell.y * side
	var spread: float = settings.color_variation * 2.0 / float(HASH_LEVELS - 1)
	for tile_z: int in range(size):
		for tile_x: int in range(size):
			var color: Color = tile_color(terrain, tile_x + tile_z * size, settings) * tint
			for sub_z: int in range(per_tile):
				var z: int = tile_z * per_tile + sub_z
				for sub_x: int in range(per_tile):
					var x: int = tile_x * per_tile + sub_x
					var factor: float = 1.0 - settings.color_variation + spread * float(pixel_hash(first_x + x, first_z + z) % HASH_LEVELS)
					var at: int = (x + z * side) * BYTES_PER_PIXEL
					bytes[at] = clampi(roundi(color.r * factor * COLOR_MAX), 0, 255)
					bytes[at + 1] = clampi(roundi(color.g * factor * COLOR_MAX), 0, 255)
					bytes[at + 2] = clampi(roundi(color.b * factor * COLOR_MAX), 0, 255)
	return bytes


## A whole number that depends on a pixel's place in the world only.
static func pixel_hash(x: int, z: int) -> int:
	var mixed: int = ((x * HASH_PIXEL_X) ^ (z * HASH_PIXEL_Z)) & HASH_MASK
	return ((mixed ^ (mixed >> 13)) * HASH_MIX) & HASH_MASK


# ------------------------------------------------------------ trees

## Where the tree of a tile stands, from its cell's low corner: as on the
## procedural map (TerrainPresentation.tree_transform), on the ground.
static func tree_transform(terrain: BusanCellTerrain, tile_index: int, module_m: float, scale_min: float, scale_max: float) -> Transform3D:
	var size: int = terrain.tiles_per_cell
	var pose: Transform3D = TerrainPresentation.tree_transform(terrain.cell, tile_index, size, module_m, scale_min, scale_max)
	@warning_ignore("integer_division")
	pose.origin.y += terrain.tile_height_m(Vector2i(tile_index % size, tile_index / size))
	return pose


# ------------------------------------------------------------ steps

## The slabs of every tile of steps of a cell that rises: unit boxes
## (centred, 1 m a side) scaled and placed. A tile gets
## `step_treads_per_tile` level slabs along the way it rises most, each
## with its top where the ground is at its upper end.
static func step_boxes(terrain: BusanCellTerrain, module_m: float, settings: BusanPresentationSettings) -> Array[Transform3D]:
	var boxes: Array[Transform3D] = []
	var size: int = terrain.tiles_per_cell
	if terrain.surface.is_empty() or terrain.corner_height_cm.is_empty():
		return boxes
	var row: int = size + 1
	var treads: int = settings.step_treads_per_tile
	for index: int in range(size * size):
		if terrain.surface[index] != BusanCellTerrain.SURFACE_STEPS:
			continue
		@warning_ignore("integer_division")
		var tile: Vector2i = Vector2i(index % size, index / size)
		var at: int = tile.x + tile.y * row
		var low_low: float = float(terrain.corner_height_cm[at]) / CM_PER_M
		var high_low: float = float(terrain.corner_height_cm[at + 1]) / CM_PER_M
		var low_high: float = float(terrain.corner_height_cm[at + row]) / CM_PER_M
		var high_high: float = float(terrain.corner_height_cm[at + row + 1]) / CM_PER_M
		var rise_x: float = (high_low + high_high - low_low - low_high) * 0.5
		var rise_z: float = (low_high + high_high - low_low - high_low) * 0.5
		var along_x: bool = absf(rise_x) >= absf(rise_z)
		var rise: float = rise_x if along_x else rise_z
		if absf(rise) < settings.step_min_rise_m:
			continue
		var start: float = (low_low + low_high) * 0.5 if along_x else (low_low + high_low) * 0.5
		var tread_rise: float = absf(rise) / float(treads)
		var thickness: float = tread_rise + settings.step_sink_m
		for tread: int in range(treads):
			var along: float = (float(tread) + 0.5) / float(treads)
			var top: float = start + rise * along + tread_rise * 0.5
			var depth: float = module_m / float(treads)
			var center: Vector3 = Vector3((float(tile.x) + (along if along_x else 0.5)) * module_m, top - thickness * 0.5, (float(tile.y) + (0.5 if along_x else along)) * module_m)
			var scale: Vector3 = Vector3(depth if along_x else module_m, thickness, module_m if along_x else depth)
			boxes.append(Transform3D(Basis.from_scale(scale), center))
	return boxes


# ------------------------------------------------------------ retaining walls

## The boxes beside the edges of a cell that a step in the ground blocks
## (BusanCellTerrain.wall_edge_keys): unit boxes scaled and placed. The
## edge itself lies on levelled ground (the building's own wall stands on
## it); the box stands on the side that is not levelled, between the lower
## and the higher of the two grounds.
static func wall_boxes(terrain: BusanCellTerrain, module_m: float, settings: BusanPresentationSettings) -> Array[Transform3D]:
	var boxes: Array[Transform3D] = []
	var size: int = terrain.tiles_per_cell
	if terrain.wall_edge_keys.is_empty() or terrain.corner_height_cm.is_empty():
		return boxes
	var walls: Dictionary[int, bool] = {}
	for key: int in terrain.wall_edge_keys:
		walls[key] = true
	var first: Vector2i = terrain.cell * size
	for z: int in range(size + 1):
		for x: int in range(size + 1):
			if z < size and walls.has(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_X))):
				_add_wall(boxes, terrain, Vector2i(x, z), true, module_m, settings)
			if x < size and walls.has(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_Z))):
				_add_wall(boxes, terrain, Vector2i(x, z), false, module_m, settings)
	return boxes


## The boxes of one edge: it starts at tile corner `corner` and runs one
## tile along z (`runs_z`) or along x. A box for each of the two tiles
## beside it that lies in the cell and is higher or lower than the edge.
static func _add_wall(boxes: Array[Transform3D], terrain: BusanCellTerrain, corner: Vector2i, runs_z: bool, module_m: float, settings: BusanPresentationSettings) -> void:
	var size: int = terrain.tiles_per_cell
	var along: Vector2i = Vector2i(0, 1) if runs_z else Vector2i(1, 0)
	var across: Vector2i = Vector2i(1, 0) if runs_z else Vector2i(0, 1)
	var edge_m: float = float(terrain.corner_cm(corner) + terrain.corner_cm(corner + along)) * 0.5 / CM_PER_M
	for direction: int in [-1, 1]:
		var far: Vector2i = corner + across * direction
		if far.x < 0 or far.y < 0 or far.x > size or far.y > size:
			continue
		var far_low: float = float(mini(terrain.corner_cm(far), terrain.corner_cm(far + along))) / CM_PER_M
		var far_high: float = float(maxi(terrain.corner_cm(far), terrain.corner_cm(far + along))) / CM_PER_M
		var far_m: float = (far_low + far_high) * 0.5
		if absf(far_m - edge_m) < settings.wall_min_rise_m:
			continue
		var top: float = edge_m - settings.wall_top_inset_m if far_m < edge_m else far_high
		var bottom: float = minf(edge_m, far_low) - settings.wall_sink_m
		var offset: float = (settings.wall_gap_m + settings.wall_thickness_m * 0.5) * float(direction)
		var middle: Vector2 = (Vector2(corner) + Vector2(along) * 0.5) * module_m + Vector2(across) * offset
		var scale: Vector3 = Vector3(settings.wall_thickness_m if runs_z else module_m, top - bottom, module_m if runs_z else settings.wall_thickness_m)
		boxes.append(Transform3D(Basis.from_scale(scale), Vector3(middle.x, (top + bottom) * 0.5, middle.y)))


# ------------------------------------------------------------ storey shells

## The storeys of a building that are drawn as a shell: all above the first
## (which is built of real structures), at most `shell_max_levels` in all.
static func shell_storeys(levels: int, settings: BusanPresentationSettings) -> int:
	return maxi(mini(levels, settings.shell_max_levels) - 1, 0)


## The shell of a building's upper storeys: a unit box per rectangle of its
## footprint (BuildingDecorLayout.footprint_parts), from the eaves of the
## first storey up. `pad_height_m`: the height of its levelled ground.
## `cell_origin_m`: the low corner of the cell the boxes are counted from
## (x, z). Nothing for a building of one storey.
static func shell_boxes(definition: MapBuildingDefinition, levels: int, pad_height_m: float, module_m: float, cell_origin_m: Vector2, settings: BusanPresentationSettings) -> Array[Transform3D]:
	var boxes: Array[Transform3D] = []
	var storeys: int = shell_storeys(levels, settings)
	if storeys <= 0:
		return boxes
	var height: float = float(storeys) * settings.storey_height_m
	var base: float = pad_height_m + BuildingDecorLayout.ROOF_EAVE_M
	for part: Rect2i in BuildingDecorLayout.footprint_parts(definition):
		var low: Vector2 = Vector2(definition.origin_tile + part.position) * module_m - cell_origin_m
		var extent: Vector2 = Vector2(part.size) * module_m
		var scale: Vector3 = Vector3(extent.x + settings.shell_outset_m * 2.0, height, extent.y + settings.shell_outset_m * 2.0)
		boxes.append(Transform3D(Basis.from_scale(scale), Vector3(low.x + extent.x * 0.5, base + height * 0.5, low.y + extent.y * 0.5)))
	return boxes


## A building seen from far away, where the structures of its first storey
## are not known: a unit box per rectangle of its footprint from a little
## under its levelled ground up to its top (the eaves of a building of one
## storey). The same order and footprints as shell_boxes.
static func far_boxes(definition: MapBuildingDefinition, levels: int, pad_height_m: float, module_m: float, cell_origin_m: Vector2, settings: BusanPresentationSettings) -> Array[Transform3D]:
	var boxes: Array[Transform3D] = []
	var bottom: float = pad_height_m - settings.shell_far_sink_m
	var top: float = pad_height_m + BuildingDecorLayout.ROOF_EAVE_M + float(shell_storeys(levels, settings)) * settings.storey_height_m
	for part: Rect2i in BuildingDecorLayout.footprint_parts(definition):
		var low: Vector2 = Vector2(definition.origin_tile + part.position) * module_m - cell_origin_m
		var extent: Vector2 = Vector2(part.size) * module_m
		var scale: Vector3 = Vector3(extent.x + settings.shell_outset_m * 2.0, top - bottom, extent.y + settings.shell_outset_m * 2.0)
		boxes.append(Transform3D(Basis.from_scale(scale), Vector3(low.x + extent.x * 0.5, (top + bottom) * 0.5, low.y + extent.y * 0.5)))
	return boxes


# ------------------------------------------------------------ signs

## Where the sign of a building hangs: above its first outer door, on the
## outside. `pad_height_m`: the height of its levelled ground. World metres.
static func sign_place(definition: MapBuildingDefinition, text: String, pad_height_m: float, module_m: float, settings: BusanPresentationSettings) -> SignPlace:
	var place: SignPlace = SignPlace.new()
	place.building_id = definition.building_id
	place.text = text
	var side: int = posmod(definition.door_side, StructureGrid.ROTATION_COUNT)
	var normal: Vector2 = SIDE_NORMALS[side]
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var tile: Vector2i = door.get(MapBuildingPlan.KEY_TILE, definition.origin_tile)
	var middle: Vector2 = (Vector2(tile) + Vector2(0.5, 0.5) + normal * 0.5) * module_m
	var room: float = float(definition.door_side_length()) * module_m
	place.normal = normal
	place.width_m = minf(clampf(settings.sign_margin_m + settings.sign_letter_width_m * float(text.length()), settings.sign_min_width_m, settings.sign_max_width_m), maxf(room, settings.sign_min_width_m))
	# A wide board never reaches past the corners of its wall.
	var tangent: Vector2 = Vector2(-normal.y, normal.x)
	var wall_middle: Vector2 = (Vector2(definition.origin_tile) + Vector2(definition.size_tiles) * 0.5) * module_m
	var slack: float = maxf((room - place.width_m) * 0.5, 0.0)
	var shift: float = clampf((middle - wall_middle).dot(tangent), -slack, slack) - (middle - wall_middle).dot(tangent)
	middle += tangent * shift
	middle += normal * settings.sign_wall_offset_m
	place.anchor = Vector3(middle.x, pad_height_m + settings.sign_height_m, middle.y)
	place.board_color = settings.sign_board_colors[posmod(definition.building_id.hash(), settings.sign_board_colors.size())]
	return place


## The board of a sign as a unit box scaled and placed (world metres).
static func sign_board(place: SignPlace, settings: BusanPresentationSettings) -> Transform3D:
	var basis: Basis = Basis(Vector3.UP, atan2(place.normal.x, place.normal.y)).scaled_local(Vector3(place.width_m, settings.sign_board_height_m, settings.sign_board_thickness_m))
	return Transform3D(basis, place.anchor + Vector3(place.normal.x, 0.0, place.normal.y) * (settings.sign_board_thickness_m * 0.5))


## Where the text of a sign stands (world metres): just in front of its
## board, looking the way the sign looks.
static func sign_text_transform(place: SignPlace, settings: BusanPresentationSettings, clearance_m: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(place.normal.x, place.normal.y)), place.anchor + Vector3(place.normal.x, 0.0, place.normal.y) * (settings.sign_board_thickness_m + clearance_m))
