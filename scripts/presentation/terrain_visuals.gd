class_name TerrainVisuals
extends RefCounted
## Client-only terrain (F-34, docs/09 §15.3.2): the rivers,
## bridges, trees, ground kinds and streets of the generated map around the
## local player. Everything comes from ClientTerrain (the land this client
## works out from the server's description) and TerrainPresentationSettings
## (looks only). Presentation only: it decides nothing, the server alone
## knows where anybody can walk. Geometry: TerrainPresentation.
##
## Lazy and bounded: only the cells within the radius of the cell the focus
## is in are drawn, at most `cells_built_per_frame` are worked out per
## update(), and a drawn cell is freed once it is farther than the radius
## plus the margin. The whole map is never built. A cell with nothing to
## draw (plain grass, no street) gets no node.
##
## Per drawn cell at most two nodes under the root, both placed at the
## cell's low corner:
##   - "TerrainFlat_<cell id>": one mesh with a surface per kind that is
##     there (ground tint, streets, water, bridges), each a few flat
##     rectangles a little above the ground;
##   - "TerrainTrees_<cell id>": one MultiMesh, an instance per tree (a
##     Style A tree kind per cell, with the cone and trunk as fallback).
##
## Everything is freed when the terrain changes (ClientTerrain.changed: a
## new description, a new map layout, or the terrain became unknown) and
## nothing is drawn while it is unknown.

const ROOT_NODE: String = "Terrain"
const FLAT_PREFIX: String = "TerrainFlat_"
const TREES_PREFIX: String = "TerrainTrees_"
const TREE_RINGS: int = 0
## The trees of the Busan map, mixed within a cell: black pine and zelkova.
const BUSAN_TREES: PackedStringArray = ["tree_pine", "tree_zelkova"]
const DISTRICT_TINTS: Dictionary = {
	ProceduralMapGenerator.District.CENTER: Color(1.0, 0.98, 0.96),
	ProceduralMapGenerator.District.VILLA: Color(0.98, 1.06, 0.87),
	ProceduralMapGenerator.District.DETACHED: Color(0.94, 1.02, 0.86),
	ProceduralMapGenerator.District.TRAILER: Color(1.06, 1.03, 0.93),
	ProceduralMapGenerator.District.INDUSTRIAL: Color(0.94, 0.97, 1.04),
}
const TRAILER_GRAVEL_COLOR: Color = Color(0.45, 0.42, 0.37)
const PAVEMENT_RISE_M: float = 0.03
## Pilot texture of each tinted ground kind (ProceduralCellTerrain.Ground).
const PILOT_GROUND_KEYS: Dictionary[int, String] = {
	ProceduralCellTerrain.Ground.FOREST: RealPilotEnv.GROUND_FOREST,
	ProceduralCellTerrain.Ground.FIELD: RealPilotEnv.GROUND_FIELD,
	ProceduralCellTerrain.Ground.TOWN: RealPilotEnv.GROUND_TOWN,
}


## What was built for one cell (the nodes are null when it has nothing of
## that kind).
class CellVisual:
	extends RefCounted
	var flat: MeshInstance3D = null
	## On the Busan map one kind of tree, with the other kind under it.
	var trees: MultiMeshInstance3D = null
	var tree_count: int = 0
	var water_tiles: int = 0
	var bridge_tiles: int = 0
	var road_tiles: int = 0
	var tinted: bool = false
	var gravel_lane: bool = false
	## Rectangles of all flat surfaces together.
	var quad_count: int = 0


## Diagnostics: cells worked out since the start (also those with nothing
## to draw), and cells freed because they were too far away.
var built_cell_total: int = 0
var freed_cell_total: int = 0

var _root: Node3D
var _settings: TerrainPresentationSettings
var _terrain: ClientTerrain = null
var _building_decor: BuildingDecorVisuals
## BuildingDecorVisuals.set_cut_area, kept for a streamer made later.
var _cut_area: Rect2 = Rect2()
## Every cell that was worked out and is still within reach.
var _cells: Dictionary[Vector2i, CellVisual] = {}
## Wanted cells that are not worked out yet, the nearest first.
var _pending: Array[Vector2i] = []
var _center: Vector2i = Vector2i.ZERO
var _has_center: bool = false
var _tree_mesh: Mesh = null
var _broadleaf_mesh: Mesh = null
var _conifer_mesh: Mesh = null
## Empty when the chosen model set has none.
var _busan_trees: Array[Mesh] = []
var _water_material: StandardMaterial3D = StandardMaterial3D.new()
var _bridge_material: Material = StandardMaterial3D.new()
var _road_material: Material = StandardMaterial3D.new()
var _ground_materials: Dictionary[int, Material] = {}
var _district_materials: Dictionary[int, Material] = {}
var _trailer_gravel_material: Material = StandardMaterial3D.new()
## Step 2 pilot: one textured ground surface per cell, see _flat().
var _pilot: bool = false
var _pilot_vertices: PackedVector3Array = []
var _pilot_colors: PackedColorArray = []
var _pilot_indices: PackedInt32Array = []
## busan-phase0: draws the cells of a Busan world instead (nothing on the procedural map).
var _busan: BusanTerrainVisuals = BusanTerrainVisuals.new()


## The terrain gets a node of its own under `parent`, which must outlive
## this object or be freed together with its children.
func _init(parent: Node, settings: TerrainPresentationSettings) -> void:
	_settings = settings
	_root = Node3D.new()
	_root.name = ROOT_NODE
	parent.add_child(_root)
	_water_material.albedo_color = settings.water_color
	(_bridge_material as StandardMaterial3D).albedo_color = settings.bridge_color
	(_road_material as StandardMaterial3D).albedo_color = settings.road_color
	var ground_colors: Dictionary[int, Color] = {
		ProceduralCellTerrain.Ground.FOREST: settings.forest_ground_color,
		ProceduralCellTerrain.Ground.FIELD: settings.field_ground_color,
		ProceduralCellTerrain.Ground.TOWN: settings.town_ground_color,
	}
	for ground: int in ground_colors:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = ground_colors[ground]
		_ground_materials[ground] = material
	for district: int in DISTRICT_TINTS:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = settings.town_ground_color * DISTRICT_TINTS[district]
		_district_materials[district] = material
	(_trailer_gravel_material as StandardMaterial3D).albedo_color = TRAILER_GRAVEL_COLOR
	# Seen from above only, but a rectangle must never vanish because of the
	# side it is looked at from.
	for material: StandardMaterial3D in ([_water_material, _bridge_material, _road_material, _trailer_gravel_material]
			+ _ground_materials.values() + _district_materials.values()):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pilot = StyleAModels.environment_is_pilot() and RealPilotEnv.opaque_material() != null
	_broadleaf_mesh = StyleAModels.mesh_for("tree_broadleaf")
	_conifer_mesh = StyleAModels.mesh_for("tree_conifer")
	if _broadleaf_mesh == null or _conifer_mesh == null:
		_tree_mesh = _make_tree_mesh()
	for asset: String in BUSAN_TREES:
		if StyleAModels.mesh_for(asset) != null:
			_busan_trees.append(StyleAModels.mesh_for(asset))


## Step 2 pilot: flat rectangles of the ground kinds go into ONE surface per
## cell, drawn by the pilot's shared material. Each corner carries its texture
## layer and tint in its colour; the texture is laid out in world metres.
func _flat(mesh: ArrayMesh, rects: Array[Rect2i], module_m: float, height_m: float, material: Material,
		key: String, tint: Color = Color.WHITE) -> int:
	if not _pilot:
		return _add_surface(mesh, rects, module_m, height_m, material)
	var color: Color = RealPilotEnv.ground_color(key, tint)
	for rect: Rect2i in rects:
		var base: int = _pilot_vertices.size()
		var low: Vector2 = Vector2(rect.position) * module_m
		var high: Vector2 = Vector2(rect.end) * module_m
		_pilot_vertices.append(Vector3(low.x, height_m, low.y))
		_pilot_vertices.append(Vector3(high.x, height_m, low.y))
		_pilot_vertices.append(Vector3(high.x, height_m, high.y))
		_pilot_vertices.append(Vector3(low.x, height_m, high.y))
		for corner: int in range(TerrainPresentation.QUAD_VERTICES):
			_pilot_colors.append(color)
		for step: int in TerrainPresentation.QUAD_INDICES:
			_pilot_indices.append(base + step)
	return rects.size()


func _commit_pilot(mesh: ArrayMesh) -> void:
	if _pilot_vertices.is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pilot_flat_arrays(_pilot_vertices, _pilot_colors, _pilot_indices))
	mesh.surface_set_material(mesh.get_surface_count() - 1, RealPilotEnv.opaque_material())
	_pilot_vertices = PackedVector3Array()
	_pilot_colors = PackedColorArray()
	_pilot_indices = PackedInt32Array()


## Mesh arrays of upward pilot ground: the UV2 flag asks the shader for world XZ mapping.
static func pilot_flat_arrays(vertices: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> Array:
	var normals: PackedVector3Array = []
	var flags: PackedVector2Array = []
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	flags.resize(vertices.size())
	flags.fill(Vector2(0.0, RealPilotEnv.FLAG_WORLD))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = flags
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The terrain that is drawn from now on (TerrainNetModule.client_terrain);
## whatever was drawn is freed. Binding the same terrain again does nothing.
func bind(terrain: ClientTerrain) -> void:
	if terrain == _terrain:
		return
	if _terrain != null and _terrain.changed.is_connected(clear):
		_terrain.changed.disconnect(clear)
	_terrain = terrain
	if _terrain != null:
		_terrain.changed.connect(clear)
	clear()


## Attaches the decoration streamer to the same map and terrain as the client.
func enable_building_decor(map: ClientWorldMap, structures: ClientStructureState, module_m: float) -> void:
	if map != null:
		_building_decor = BuildingDecorVisuals.new(_root.get_parent(), _settings, map, _terrain,
			structures, MapContentDefinition.load_or_null(), module_m)
		_building_decor.set_cut_area(_cut_area)


## The building the local player stands in (docs/11 §2.22): its cladding
## and the details of the Busan map are cut by the cutaway, with a dark top
## (BuildingDecorVisuals and BusanTerrainVisuals set_cut_area).
func set_cut_area(area: Rect2) -> void:
	_cut_area = area
	_busan.set_cut_area(area)
	if _building_decor != null:
		_building_decor.set_cut_area(area)


## Called from the display update, independently of physics and HUD signals.
func update_building_decor(focus: Vector3, active: bool) -> bool:
	return _building_decor != null and _building_decor.update(focus, active)


## Frees everything that was drawn; update() starts again from nothing.
func clear() -> void:
	for cell: Vector2i in _cells:
		_free_cell(_cells[cell])
	_cells.clear()
	_pending.clear()
	_has_center = false
	_busan.clear()


## Keeps the terrain around `focus` (the local player) current: frees the
## cells that are too far, and works out at most `cells_built_per_frame`
## of the cells that are wanted and not there yet. `active` false (the
## local player is not in the world) builds nothing. Returns the number of
## cells worked out by this call.
func update(focus: Vector3, active: bool = true) -> int:
	if not is_instance_valid(_root) or _terrain == null or not _terrain.is_known():
		if not _cells.is_empty():
			clear()
		return 0
	if not active:
		return 0
	var generator: ProceduralMapGenerator = _terrain.generator()
	_busan.update(_root, focus)
	var center: Vector2i = TerrainPresentation.cell_of(focus, generator.cell_size_m())
	if not _has_center or center != _center:
		_center = center
		_has_center = true
		_free_far()
		_pending.clear()
		for cell: Vector2i in TerrainPresentation.wanted_cells(center, _settings.radius_cells, generator.min_cell(), generator.max_cell()):
			if not _cells.has(cell):
				_pending.append(cell)
	var built: int = 0
	while built < _settings.cells_built_per_frame and not _pending.is_empty():
		var cell: Vector2i = _pending.pop_front()
		_cells[cell] = _build_cell(cell, generator.cell_size_m())
		built += 1
	built_cell_total += built
	return built


## Height of the displayed terrain for small props. The cache belongs to one batch rebuild.
func surface_height_at(position: Vector3, cache: Dictionary[Vector2i, ProceduralCellTerrain]) -> float:
	if _terrain == null or not _terrain.is_known():
		return 0.0
	var cell_m: float = _terrain.generator().cell_size_m()
	var cell: Vector2i = TerrainPresentation.cell_of(position, cell_m)
	if not cache.has(cell):
		cache[cell] = _terrain.terrain_of(cell)
	var land: ProceduralCellTerrain = cache[cell]
	if land == null or land.tiles_per_cell <= 0:
		return 0.0
	var offset: Vector3 = position - TerrainPresentation.cell_origin(cell, cell_m)
	var module_m: float = cell_m / float(land.tiles_per_cell)
	var tile: Vector2i = Vector2i(floori(offset.x / module_m), floori(offset.z / module_m))
	var index: int = tile.x + tile.y * land.tiles_per_cell
	if index >= 0 and index < land.river.size() and land.river[index] == ProceduralCellTerrain.BRIDGE:
		return _settings.bridge_height_m
	for road: Rect2i in TerrainPresentation.road_rects(land.road_sides, land.road_tiles, land.tiles_per_cell):
		if road.has_point(tile):
			return _settings.road_height_m
	var height: float = _settings.ground_tint_height_m if _ground_materials.has(land.ground) else 0.0
	return maxf(height, _building_decor.floor_height_at(position)) if _building_decor != null else height


# ------------------------------------------------------------ reading (HUD, tests)

## The node everything is drawn under.
func root() -> Node3D:
	return _root if is_instance_valid(_root) else null


## Cells worked out and within reach (also those with nothing to draw).
func cell_count() -> int:
	return _cells.size()


## Wanted cells still to be worked out.
func pending_count() -> int:
	return _pending.size()


func has_cell(cell: Vector2i) -> bool:
	return _cells.has(cell)


## What was built for a cell, or null when it is not worked out.
func visual_of(cell: Vector2i) -> CellVisual:
	return _cells.get(cell, null)


## Nodes under the root.
func node_count() -> int:
	return _root.get_child_count() if is_instance_valid(_root) else 0


## Tree instances of all drawn cells (what the MultiMeshes hold).
func tree_instance_count() -> int:
	var total: int = 0
	for cell: Vector2i in _cells:
		var visual: CellVisual = _cells[cell]
		if visual.trees != null:
			total += visual.trees.multimesh.instance_count
			for other: Node in visual.trees.get_children():
				total += (other as MultiMeshInstance3D).multimesh.instance_count
	return total


## Rectangles of all drawn cells.
func quad_count() -> int:
	var total: int = 0
	for cell: Vector2i in _cells:
		total += _cells[cell].quad_count
	return total


# ------------------------------------------------------------ building

func _build_cell(cell: Vector2i, cell_size_m: float) -> CellVisual:
	var visual: CellVisual = CellVisual.new()
	var generator: ProceduralMapGenerator = _terrain.generator()
	if _busan.handles(generator):
		var kinds: Array[Mesh] = [_tree_of(cell)]
		if not _busan_trees.is_empty():
			kinds = _busan_trees
		return _busan.build_cell(_root, cell, generator as BusanMapGenerator, visual, _settings, kinds)
	var plan: ProceduralCellPlan = generator.plan_cell(cell) if generator.district_of(cell) != ProceduralMapGenerator.District.NONE else null
	var terrain: ProceduralCellTerrain = generator.terrain_of(cell, plan)
	if not TerrainPresentation.has_anything(terrain):
		return visual
	var size: int = terrain.tiles_per_cell
	var module_m: float = cell_size_m / float(size)
	var origin: Vector3 = TerrainPresentation.cell_origin(cell, cell_size_m)
	var cell_id: String = WorldCellGrid.id_of(cell)
	var mesh: ArrayMesh = ArrayMesh.new()
	if _ground_materials.has(terrain.ground):
		visual.tinted = true
		var whole: Array[Rect2i] = [Rect2i(0, 0, size, size)]
		var district: int = plan.district if plan != null and terrain.ground == ProceduralCellTerrain.Ground.TOWN else 0
		var ground: Material = _district_materials.get(district, _ground_materials[terrain.ground])
		var ground_tint: Color = RealPilotEnv.GROUND_TINTS.get(terrain.ground, Color.WHITE) * (DISTRICT_TINTS.get(district, Color.WHITE) as Color)
		visual.quad_count += _flat(mesh, whole, module_m, _settings.ground_tint_height_m, ground, PILOT_GROUND_KEYS[terrain.ground], ground_tint)
		if district == ProceduralMapGenerator.District.TRAILER:
			var lane: Rect2i = trailer_gravel_rect(plan, size, terrain.road_tiles)
			if lane.has_area():
				visual.gravel_lane = true
				var strip: Array[Rect2i] = [lane]
				var height: float = lerpf(_settings.ground_tint_height_m, _settings.road_height_m, 0.5)
				visual.quad_count += _flat(mesh, strip, module_m, height, _trailer_gravel_material, RealPilotEnv.GROUND_GRAVEL)
	var roads: Array[Rect2i] = TerrainPresentation.road_rects(terrain.road_sides, terrain.road_tiles, size)
	visual.road_tiles = TerrainPresentation.rects_area(roads)
	visual.quad_count += _flat(mesh, roads, module_m, _settings.road_height_m, _road_material, RealPilotEnv.GROUND_ROAD)
	if _pilot and plan != null:
		var pavement: Array[Rect2i] = TerrainPresentation.pavement_rects(terrain.road_sides, terrain.road_tiles, size)
		_flat(mesh, pavement, module_m, _settings.road_height_m + PAVEMENT_RISE_M, null, RealPilotEnv.GROUND_PAVEMENT)
	if terrain.has_river():
		var water: Array[Rect2i] = TerrainPresentation.kind_rects(terrain.river, size, ProceduralCellTerrain.WATER)
		var bridges: Array[Rect2i] = TerrainPresentation.kind_rects(terrain.river, size, ProceduralCellTerrain.BRIDGE)
		visual.water_tiles = TerrainPresentation.rects_area(water)
		visual.bridge_tiles = TerrainPresentation.rects_area(bridges)
		visual.quad_count += _add_surface(mesh, water, module_m, _settings.water_height_m, _water_material)
		visual.quad_count += _flat(mesh, bridges, module_m, _settings.bridge_height_m, _bridge_material, RealPilotEnv.GROUND_BRIDGE)
	_commit_pilot(mesh)
	if mesh.get_surface_count() > 0:
		visual.flat = MeshInstance3D.new()
		visual.flat.name = FLAT_PREFIX + cell_id
		visual.flat.mesh = mesh
		visual.flat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.flat.position = origin
		_root.add_child(visual.flat)
	visual.tree_count = terrain.trees.size()
	if visual.tree_count > 0:
		var batch: MultiMesh = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _tree_of(cell)
		batch.instance_count = visual.tree_count
		for index: int in range(visual.tree_count):
			batch.set_instance_transform(index, TerrainPresentation.tree_transform(cell, terrain.trees[index], size, module_m, _settings.tree_scale_min, _settings.tree_scale_max))
		visual.trees = MultiMeshInstance3D.new()
		visual.trees.name = TREES_PREFIX + cell_id
		visual.trees.multimesh = batch
		visual.trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _settings.trees_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.trees.position = origin
		_root.add_child(visual.trees)
	return visual


## The one kind of tree of a whole cell.
func _tree_of(cell: Vector2i) -> Mesh:
	var tree: Mesh = _broadleaf_mesh if TerrainPresentation.tile_hash(cell, 0) % 3 != 0 else _conifer_mesh
	return tree if tree != null else _tree_mesh


## The park's terrain and its yard decoration use the same reserved lane.
static func trailer_gravel_rect(plan: ProceduralCellPlan, size: int, road_tiles: int) -> Rect2i:
	return YardDecorLayout.trailer_lane(plan, size, road_tiles)


## Adds the rectangles as one surface; returns how many there were.
func _add_surface(mesh: ArrayMesh, rects: Array[Rect2i], module_m: float, height_m: float, material: Material) -> int:
	if rects.is_empty():
		return 0
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, TerrainPresentation.quad_arrays(rects, module_m, height_m))
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return rects.size()


## Frees the cells farther from the centre than the radius plus the margin.
func _free_far() -> void:
	var reach: int = _settings.radius_cells + _settings.keep_margin_cells
	var far: Array[Vector2i] = []
	for cell: Vector2i in _cells:
		if TerrainPresentation.cell_distance(cell, _center) > reach:
			far.append(cell)
	for cell: Vector2i in far:
		_free_cell(_cells[cell])
		_cells.erase(cell)
	freed_cell_total += far.size()


func _free_cell(visual: CellVisual) -> void:
	if is_instance_valid(visual.flat):
		visual.flat.free()
	if is_instance_valid(visual.trees):
		visual.trees.free()
	visual.flat = null
	visual.trees = null


## One tree standing on the origin: a trunk and a cone crown, a surface
## each. Every tree of every cell is an instance of it.
func _make_tree_mesh() -> ArrayMesh:
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = _settings.tree_trunk_radius_m
	trunk.bottom_radius = _settings.tree_trunk_radius_m
	trunk.height = _settings.tree_trunk_height_m
	var crown: CylinderMesh = CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = _settings.tree_crown_radius_m
	crown.height = _settings.tree_crown_height_m
	var colors: Array[Color] = [_settings.tree_trunk_color, _settings.tree_crown_color]
	var lifts: Array[float] = [_settings.tree_trunk_height_m * 0.5, _settings.tree_crown_base_m + _settings.tree_crown_height_m * 0.5]
	var parts: Array[CylinderMesh] = [trunk, crown]
	var mesh: ArrayMesh = ArrayMesh.new()
	for part: int in range(parts.size()):
		parts[part].radial_segments = _settings.tree_sides
		parts[part].rings = TREE_RINGS
		# A cylinder mesh is centred on its middle: lifted to stand on y = 0.
		var arrays: Array = parts[part].get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for index: int in range(vertices.size()):
			vertices[index] = vertices[index] + Vector3(0.0, lifts[part], 0.0)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = colors[part]
		mesh.surface_set_material(part, material)
	return mesh
