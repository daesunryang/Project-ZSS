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
const BYTES_PER_PIXEL_WITH_KIND: int = 4
## Kinds of ground a tile is drawn as (tile_kind). The texture a cell is
## drawn with keeps the kind of every pixel's tile in its alpha,
## KIND_ALPHA_STEP apart, so that the shader knows where one kind of
## ground ends and the next begins (BusanTerrainVisuals.GROUND_SHADER).
enum GroundKind { NONE, WATER_BED, ROAD_MAJOR, ROAD_MINOR, ALLEY, FOOTPATH, STEPS, SAND, PAVED, PAD, FOREST, GREEN, GROUND }
const KIND_ALPHA_STEP: int = 16
const COLOR_MAX: float = 255.0
const HASH_PIXEL_X: int = 374761393
const HASH_PIXEL_Z: int = 668265263
const HASH_MIX: int = 1274126177
const HASH_MASK: int = 0x7fffffff
## The low digits of pixel_hash() are alike on neighbouring tiles: these are not.
const TREE_KIND_SHIFT: int = 16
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

## The kind of ground (GroundKind) a tile of a cell is drawn as: water
## bed, then the way it is part of (a bridge is a small road), then the
## levelled ground of a building, forest, grass, plain ground.
static func tile_kind(terrain: BusanCellTerrain, index: int) -> int:
	var water: int = terrain.river[index] if index < terrain.river.size() else ProceduralCellTerrain.LAND
	if water == ProceduralCellTerrain.WATER:
		return GroundKind.WATER_BED
	match terrain.surface[index] if index < terrain.surface.size() else BusanCellTerrain.SURFACE_GROUND:
		BusanCellTerrain.SURFACE_ROAD_MAJOR:
			return GroundKind.ROAD_MAJOR
		BusanCellTerrain.SURFACE_ROAD_MINOR:
			return GroundKind.ROAD_MINOR
		BusanCellTerrain.SURFACE_ALLEY:
			return GroundKind.ALLEY
		BusanCellTerrain.SURFACE_FOOTPATH:
			return GroundKind.FOOTPATH
		BusanCellTerrain.SURFACE_STEPS:
			return GroundKind.STEPS
		BusanCellTerrain.SURFACE_SAND:
			return GroundKind.SAND
		BusanCellTerrain.SURFACE_PAVED:
			return GroundKind.PAVED
	if water == ProceduralCellTerrain.BRIDGE:
		return GroundKind.ROAD_MINOR
	if index < terrain.pad.size() and terrain.pad[index] != 0:
		return GroundKind.PAD
	var flags: int = terrain.flags[index] if index < terrain.flags.size() else 0
	if flags & BusanCellTerrain.FLAG_FOREST != 0:
		return GroundKind.FOREST
	if flags & BusanCellTerrain.FLAG_GREEN != 0:
		return GroundKind.GREEN
	return GroundKind.GROUND


## The colour of a kind of ground.
static func kind_color(kind: int, settings: BusanPresentationSettings) -> Color:
	match kind:
		GroundKind.WATER_BED:
			return settings.water_bed_color
		GroundKind.ROAD_MAJOR:
			return settings.road_major_color
		GroundKind.ROAD_MINOR:
			return settings.road_minor_color
		GroundKind.ALLEY:
			return settings.alley_color
		GroundKind.FOOTPATH:
			return settings.footpath_color
		GroundKind.STEPS:
			return settings.steps_color
		GroundKind.SAND:
			return settings.sand_color
		GroundKind.PAVED:
			return settings.paved_color
		GroundKind.PAD:
			return settings.pad_color
		GroundKind.FOREST:
			return settings.forest_color
		GroundKind.GREEN:
			return settings.green_color
	return settings.ground_color


## The colour of a tile of a cell: that of its kind of ground.
static func tile_color(terrain: BusanCellTerrain, index: int, settings: BusanPresentationSettings) -> Color:
	return kind_color(tile_kind(terrain, index), settings)


## Pixels along one side of a cell's colour texture.
static func texture_side(terrain: BusanCellTerrain, settings: BusanPresentationSettings) -> int:
	return terrain.tiles_per_cell * (settings.backdrop_pixels_per_tile if terrain.backdrop else settings.ground_pixels_per_tile)


## The colour texture of a cell as RGB8 bytes, row first, texture_side()
## pixels a side: every tile in its colour, every pixel a little brighter
## or darker by a hash of where it is in the world. `with_kind`: RGBA8,
## the alpha of a pixel is the kind of ground of its tile (GroundKind)
## times KIND_ALPHA_STEP.
## `palette`: the colour of every kind of ground (by GroundKind) in place of
## the colours of the settings (the photo-textured set: the mean colour of
## the photo of that kind).
## `detail` (the photo-textured set, with `with_kind` and two pixels a
## tile or more): the kind of every tile is that of the detail, and the
## alpha of the next pixel of a tile along x and along z are its two marks
## (BusanGroundDetail.Detail.first, .second): the shader reads the kind at
## the first pixel of a tile only.
static func ground_image_bytes(terrain: BusanCellTerrain, settings: BusanPresentationSettings, with_kind: bool = false, palette: PackedColorArray = PackedColorArray(), detail: BusanGroundDetail.Detail = null) -> PackedByteArray:
	var size: int = terrain.tiles_per_cell
	var per_tile: int = settings.backdrop_pixels_per_tile if terrain.backdrop else settings.ground_pixels_per_tile
	var side: int = size * per_tile
	var pixel_bytes: int = BYTES_PER_PIXEL_WITH_KIND if with_kind else BYTES_PER_PIXEL
	var bytes: PackedByteArray = []
	bytes.resize(side * side * pixel_bytes)
	if terrain.surface.is_empty():
		return bytes
	var tint: Color = settings.backdrop_tint if terrain.backdrop else Color.WHITE
	var first_x: int = terrain.cell.x * side
	var first_z: int = terrain.cell.y * side
	var spread: float = settings.color_variation * 2.0 / float(HASH_LEVELS - 1)
	var marked: bool = detail != null and with_kind and per_tile >= 2 and detail.kinds.size() == size * size
	for tile_z: int in range(size):
		for tile_x: int in range(size):
			var tile: int = tile_x + tile_z * size
			var kind: int = detail.kinds[tile] if marked else tile_kind(terrain, tile)
			var color: Color = (palette[kind] if kind < palette.size() else kind_color(kind, settings)) * tint
			for sub_z: int in range(per_tile):
				var z: int = tile_z * per_tile + sub_z
				for sub_x: int in range(per_tile):
					var x: int = tile_x * per_tile + sub_x
					var factor: float = 1.0 - settings.color_variation + spread * float(pixel_hash(first_x + x, first_z + z) % HASH_LEVELS)
					var at: int = (x + z * side) * pixel_bytes
					if with_kind:
						bytes[at + 3] = kind * KIND_ALPHA_STEP
						if marked:
							if sub_x == 1 and sub_z == 0:
								bytes[at + 3] = detail.first[tile]
							elif sub_x == 0 and sub_z == 1:
								bytes[at + 3] = detail.second[tile]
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


## Which of `kinds` kinds of tree stands on a tile: the same on every client and run.
static func tree_kind(terrain: BusanCellTerrain, tile_index: int, kinds: int) -> int:
	var size: int = terrain.tiles_per_cell
	@warning_ignore("integer_division")
	return (pixel_hash(terrain.cell.x * size + tile_index % size, terrain.cell.y * size + tile_index / size) >> TREE_KIND_SHIFT) % kinds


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


## The same walls as wall_boxes (one for one, in the same order), each as the
## eight corners of a block whose top follows the ground along the wall
## instead of standing level over each tile (no saw teeth on a slope): the
## four of its bottom, then the four of its top above them, going round.
## For the photo-textured set (BusanKit).
static func wall_prisms(terrain: BusanCellTerrain, module_m: float, settings: BusanPresentationSettings) -> Array[PackedVector3Array]:
	var prisms: Array[PackedVector3Array] = []
	var size: int = terrain.tiles_per_cell
	if terrain.wall_edge_keys.is_empty() or terrain.corner_height_cm.is_empty():
		return prisms
	var walls: Dictionary[int, bool] = {}
	for key: int in terrain.wall_edge_keys:
		walls[key] = true
	var first: Vector2i = terrain.cell * size
	for z: int in range(size + 1):
		for x: int in range(size + 1):
			if z < size and walls.has(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_X))):
				_add_prism(prisms, terrain, Vector2i(x, z), true, module_m, settings)
			if x < size and walls.has(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_Z))):
				_add_prism(prisms, terrain, Vector2i(x, z), false, module_m, settings)
	return prisms


static func _add_prism(prisms: Array[PackedVector3Array], terrain: BusanCellTerrain, corner: Vector2i, runs_z: bool, module_m: float, settings: BusanPresentationSettings) -> void:
	var size: int = terrain.tiles_per_cell
	var along: Vector2i = Vector2i(0, 1) if runs_z else Vector2i(1, 0)
	var across: Vector2i = Vector2i(1, 0) if runs_z else Vector2i(0, 1)
	var edge_a: float = float(terrain.corner_cm(corner)) / CM_PER_M
	var edge_b: float = float(terrain.corner_cm(corner + along)) / CM_PER_M
	var edge_m: float = (edge_a + edge_b) * 0.5
	for direction: int in [-1, 1]:
		var far: Vector2i = corner + across * direction
		if far.x < 0 or far.y < 0 or far.x > size or far.y > size:
			continue
		var far_a: float = float(terrain.corner_cm(far)) / CM_PER_M
		var far_b: float = float(terrain.corner_cm(far + along)) / CM_PER_M
		var far_m: float = (far_a + far_b) * 0.5
		if absf(far_m - edge_m) < settings.wall_min_rise_m:
			continue
		var holds_edge: bool = far_m < edge_m
		var top_a: float = edge_a - settings.wall_top_inset_m if holds_edge else maxf(far_a, edge_a) + settings.wall_top_inset_m
		var top_b: float = edge_b - settings.wall_top_inset_m if holds_edge else maxf(far_b, edge_b) + settings.wall_top_inset_m
		var bottom: float = minf(minf(edge_a, edge_b), minf(far_a, far_b)) - settings.wall_sink_m
		var near_m: float = settings.wall_gap_m * float(direction)
		var out_m: float = (settings.wall_gap_m + settings.wall_thickness_m) * float(direction)
		var a: Vector2 = Vector2(corner) * module_m
		var b: Vector2 = Vector2(corner + along) * module_m
		var side: Vector2 = Vector2(across)
		var a_in: Vector2 = a + side * near_m
		var a_out: Vector2 = a + side * out_m
		var b_in: Vector2 = b + side * near_m
		var b_out: Vector2 = b + side * out_m
		prisms.append(PackedVector3Array([
			Vector3(a_in.x, bottom, a_in.y), Vector3(a_out.x, bottom, a_out.y), Vector3(b_out.x, bottom, b_out.y), Vector3(b_in.x, bottom, b_in.y),
			Vector3(a_in.x, top_a, a_in.y), Vector3(a_out.x, top_a, a_out.y), Vector3(b_out.x, top_b, b_out.y), Vector3(b_in.x, top_b, b_in.y)]))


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


# ------------------------------------------------------------ shop windows

## The shop windows of a building with a sign (BSN-29), as unit boxes
## scaled and placed (world metres): on each side of its outer door one
## window on the wall the door is in, as wide as the wall goes on straight
## there (at most `shop_window_max_tiles` tiles). A window is one box of
## frame (added to `frames`) and one pane a tile in front of it (added to
## `panes`). `pad_height_m`: the height of the building's levelled ground.
## `is_open`: (world tile) -> bool, false for a tile outside the wall that
## another building stands on. Returns the number of windows.
static func add_shop_windows(frames: Array[Transform3D], panes: Array[Transform3D], definition: MapBuildingDefinition, pad_height_m: float, module_m: float, settings: BusanPresentationSettings, is_open: Callable = Callable()) -> int:
	if settings.shop_window_max_tiles <= 0:
		return 0
	var side: int = posmod(definition.door_side, StructureGrid.ROTATION_COUNT)
	var out: Vector2i = StructureGrid.SIDE_DIRECTIONS[side]
	var along: Vector2i = Vector2i(-out.y, out.x)
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var door_tile: Vector2i = door.get(MapBuildingPlan.KEY_TILE, definition.origin_tile)
	var normal: Vector2 = SIDE_NORMALS[side]
	var turn: Basis = Basis(Vector3.UP, atan2(normal.x, normal.y))
	var height: float = settings.shop_window_height_m
	var middle_y: float = pad_height_m + settings.shop_window_sill_m + height * 0.5
	var windows: int = 0
	for direction: int in [-1, 1]:
		var run: int = 0
		while run < settings.shop_window_max_tiles:
			var tile: Vector2i = door_tile + along * direction * (run + 1)
			var local: Vector2i = tile - definition.origin_tile
			if not definition.has_tile(local) or definition.has_tile(local + out):
				break
			if is_open.is_valid() and not bool(is_open.call(tile + out)):
				break
			run += 1
		var width: float = float(run) * module_m - settings.shop_window_margin_m * 2.0
		var pane_width: float = (width - settings.shop_window_frame_m * float(run + 1)) / float(maxi(run, 1))
		if run <= 0 or pane_width <= 0.0 or height <= settings.shop_window_frame_m * 2.0:
			continue
		# The middle of the stretch of wall, on the edge the wall stands on.
		var first: Vector2 = Vector2(door_tile + along * direction) + Vector2(0.5, 0.5)
		var last: Vector2 = Vector2(door_tile + along * direction * run) + Vector2(0.5, 0.5)
		var on_edge: Vector2 = ((first + last) * 0.5 + normal * 0.5) * module_m
		var frame_out: float = settings.shop_window_wall_offset_m + settings.shop_window_depth_m * 0.5
		var frame_at: Vector2 = on_edge + normal * frame_out
		frames.append(Transform3D(turn.scaled_local(Vector3(width, height, settings.shop_window_depth_m)), Vector3(frame_at.x, middle_y, frame_at.y)))
		var pane_depth: float = settings.shop_window_depth_m + settings.shop_window_pane_out_m
		var pane_at: Vector2 = on_edge + normal * (settings.shop_window_wall_offset_m + pane_depth * 0.5)
		# Along the wall as the window is seen from outside (the box's own x).
		var across: Vector2 = Vector2(turn.x.x, turn.x.z)
		for pane: int in range(run):
			var offset: float = -width * 0.5 + settings.shop_window_frame_m + pane_width * 0.5 + float(pane) * (pane_width + settings.shop_window_frame_m)
			var at: Vector2 = pane_at + across * offset
			panes.append(Transform3D(turn.scaled_local(Vector3(pane_width, height - settings.shop_window_frame_m * 2.0, pane_depth)), Vector3(at.x, middle_y, at.y)))
		windows += 1
	return windows


## The stretch of wall the front of a shop covers (photo-textured set,
## BusanKitCell.ShopFront): whole tiles beside its outer door on the wall the
## door is in, as far as the wall goes on straight and no other building
## stands before it (as add_shop_windows counts them), at most `max_tiles`
## a side. x: the tiles toward BusanKit.wall_pose's own -x of that wall,
## y: toward its +x. `is_open`: as for add_shop_windows.
static func shop_front_runs(definition: MapBuildingDefinition, max_tiles: int, is_open: Callable = Callable()) -> Vector2i:
	var side: int = posmod(definition.door_side, StructureGrid.ROTATION_COUNT)
	var out: Vector2i = StructureGrid.SIDE_DIRECTIONS[side]
	var along: Vector2i = Vector2i(-out.y, out.x)
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var door_tile: Vector2i = door.get(MapBuildingPlan.KEY_TILE, definition.origin_tile)
	var runs: Vector2i = Vector2i.ZERO
	for direction: int in [-1, 1]:
		var run: int = 0
		while run < max_tiles:
			var tile: Vector2i = door_tile + along * direction * (run + 1)
			var local: Vector2i = tile - definition.origin_tile
			if not definition.has_tile(local) or definition.has_tile(local + out):
				break
			if is_open.is_valid() and not bool(is_open.call(tile + out)):
				break
			run += 1
		# (The wall's own x runs against `along`.)
		if direction > 0:
			runs.x = run
		else:
			runs.y = run
	return runs


## The middle of the foot of a building's outer door, on the edge its wall
## stands on (world metres, x and z).
static func door_foot(definition: MapBuildingDefinition, module_m: float) -> Vector2:
	var side: int = posmod(definition.door_side, StructureGrid.ROTATION_COUNT)
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var door_tile: Vector2i = door.get(MapBuildingPlan.KEY_TILE, definition.origin_tile)
	return (Vector2(door_tile) + Vector2(0.5, 0.5) + SIDE_NORMALS[side] * 0.5) * module_m


# ------------------------------------------------------------ far ground

## Mesh arrays (Mesh.ARRAY_*) of the ground beyond the cells that are drawn
## (BSN-30): the square of `radius` cells around the cell `center`, a
## vertex per cell corner, without the cells of `drawn`. World metres.
## `height_of`: (cell corner, in cells) -> Vector2(height in metres, 1.0
## when a pack has a height there else 0.0). Empty when nothing is left.
static func far_ground_arrays(center: Vector2i, radius: int, cell_m: float, height_of: Callable, drawn: Dictionary[Vector2i, bool], settings: BusanPresentationSettings) -> Array:
	if radius <= 0 or cell_m <= 0.0 or not height_of.is_valid():
		return []
	var row: int = radius * 2 + 2
	var low: Vector2i = center - Vector2i(radius, radius)
	var heights: PackedFloat32Array = []
	heights.resize(row * row)
	var vertices: PackedVector3Array = []
	vertices.resize(row * row)
	var colors: PackedColorArray = []
	colors.resize(row * row)
	for z: int in range(row):
		for x: int in range(row):
			var corner: Vector2i = low + Vector2i(x, z)
			var found: Vector2 = height_of.call(corner)
			var at: int = x + z * row
			heights[at] = found.x - settings.far_ground_sink_m
			vertices[at] = Vector3(float(corner.x) * cell_m, heights[at], float(corner.y) * cell_m)
			colors[at] = settings.far_ground_color if found.y > 0.5 else settings.far_unknown_color
	var normals: PackedVector3Array = []
	normals.resize(row * row)
	var last: int = row - 1
	for z: int in range(row):
		for x: int in range(row):
			var low_x: int = maxi(x - 1, 0)
			var high_x: int = mini(x + 1, last)
			var low_z: int = maxi(z - 1, 0)
			var high_z: int = mini(z + 1, last)
			var slope_x: float = (heights[high_x + z * row] - heights[low_x + z * row]) / (float(high_x - low_x) * cell_m)
			var slope_z: float = (heights[x + high_z * row] - heights[x + low_z * row]) / (float(high_z - low_z) * cell_m)
			normals[x + z * row] = Vector3(-slope_x, 1.0, -slope_z).normalized()
	var indices: PackedInt32Array = []
	for z: int in range(last):
		for x: int in range(last):
			if drawn.has(low + Vector2i(x, z)):
				continue
			var at: int = x + z * row
			# Clockwise seen from above, like the ground of a cell.
			indices.append_array(PackedInt32Array([at, at + 1, at + row, at + 1, at + row + 1, at + row]))
	if indices.is_empty():
		return []
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
