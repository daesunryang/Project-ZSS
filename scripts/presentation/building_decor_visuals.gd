class_name BuildingDecorVisuals
extends RefCounted
## Streams presentation-only buildings near the local player. One roof can
## be switched off independently; floors and furniture batch by asset and cell.

const INTERIOR_RADIUS_CELLS: int = 1
const ASSETS_PER_FRAME: int = 4
const ROOF_ASSET_COUNT: int = 3
const DETAIL_STEPS_PER_FRAME: int = 2
const WORK_BUDGET_USEC: int = 2000
const ROOF_INSIDE_CEILING_M: float = BuildingDecorLayout.ROOF_EAVE_M
const MODEL_PREFIX: String = "buildings/"


class Lot:
	var definition: MapBuildingDefinition
	var procedural: ProceduralBuilding
	var footprint: Rect2
	var roof: MeshInstance3D
	var floor_drawn: bool = false

	func _init(building: MapBuildingDefinition, module_m: float, plan: ProceduralBuilding = null) -> void:
		definition = building
		procedural = plan
		footprint = BuildingDecorLayout.footprint_of(definition, module_m)


class Cell:
	var roof_root: Node3D
	var detail_root: Node3D
	var lots: Array[Lot] = []
	var detail_cursor: int = 0
	var poses: Dictionary[String, Array] = {}
	var floors: int = 0
	var props: int = 0


var _root: Node3D
var _map: ClientWorldMap
var _terrain: ClientTerrain
var _structures: ClientStructureState
var _starter: MapContentDefinition
var _starter_module_m: float
var _terrain_settings: TerrainPresentationSettings
var _assets: Array[String] = BuildingDecorLayout.asset_names()
var _bounds: Dictionary[String, AABB] = {}
var _meshes: Dictionary[String, Mesh] = {}
var _model_loader: Callable
var _asset_cursor: int = 0
var _cells: Dictionary[Vector2i, Cell] = {}
var _roof_queue: Array[Vector2i] = []
var _detail_queue: Array[Vector2i] = []
var _hand_by_cell: Dictionary[Vector2i, Array] = {}
var _confirmed_hand: Dictionary[String, bool] = {}
var _center: Vector2i = Vector2i.MAX
var _hidden_roof: MeshInstance3D
var _focus_lots: Array[Lot] = []
var _wanted_dirty: bool = true


func _init(parent: Node, settings: TerrainPresentationSettings, map: ClientWorldMap,
		terrain: ClientTerrain, structures: ClientStructureState, starter: MapContentDefinition,
		starter_module_m: float, model_loader: Callable = StyleAModels.mesh_for) -> void:
	_root = Node3D.new()
	_root.name = "BuildingDecor"
	parent.add_child(_root)
	_map = map
	_terrain = terrain
	_structures = structures
	_starter = starter
	_starter_module_m = starter_module_m
	_terrain_settings = settings
	_model_loader = model_loader
	_map.changed.connect(clear)
	if _terrain != null:
		_terrain.changed.connect(clear)


## Frees every streamed cell on world/map changes.
func clear() -> void:
	if is_instance_valid(_root):
		for child: Node in _root.get_children():
			child.free()
	_cells.clear()
	_roof_queue.clear()
	_detail_queue.clear()
	_hand_by_cell.clear()
	_confirmed_hand.clear()
	_focus_lots.clear()
	_center = Vector2i.MAX
	_hidden_roof = null
	_wanted_dirty = true


## Run once per display frame. True when the visible slab surface changed.
func update(focus: Vector3, active: bool = true) -> bool:
	if not is_instance_valid(_root):
		return false
	if not active or not _map.is_known():
		if _center != Vector2i.MAX or not _cells.is_empty():
			clear()
		return false
	var started: int = Time.get_ticks_usec()
	var center: Vector2i = TerrainPresentation.cell_of(focus, _map.cell_size_m)
	var generator: ProceduralMapGenerator = _terrain.generator() if _terrain != null else null
	_confirm_starter()
	var floor_changed: bool = false
	if center != _center or _wanted_dirty:
		_center = center
		floor_changed = _rebuild_queues(generator)
		_wanted_dirty = false
	var assets_loaded: int = 0
	while _asset_cursor < _assets.size() and assets_loaded < ASSETS_PER_FRAME and (generator != null or not _hand_by_cell.is_empty()):
		_load_asset(_assets[_asset_cursor])
		_asset_cursor += 1
		assets_loaded += 1
		if _budget_used(started):
			break
	var roof_assets_ready: bool = _asset_cursor >= ROOF_ASSET_COUNT
	var detail_steps: int = 0
	# Prioritize the local cell's interior ahead of more distant roofs.
	if (_asset_cursor == _assets.size() and not _detail_queue.is_empty()
			and _detail_queue[0] == _center and _cells.has(_center) and not _budget_used(started)):
		floor_changed = _detail_step(generator) or floor_changed
		detail_steps += 1
	var built: int = 0
	while roof_assets_ready and not _roof_queue.is_empty() and built < _terrain_settings.cells_built_per_frame and not _budget_used(started):
		var cell: Vector2i = _roof_queue.pop_front()
		_cells[cell] = _build_cell(cell, generator)
		built += 1
	if built > 0:
		_update_focus_lots()
	while detail_steps < DETAIL_STEPS_PER_FRAME and _asset_cursor == _assets.size() and not _detail_queue.is_empty() and not _budget_used(started):
		if not _cells.has(_detail_queue[0]):
			break
		floor_changed = _detail_step(generator) or floor_changed
		detail_steps += 1
	_update_roof(focus)
	return floor_changed


## The visible slab at an item position. Hand-map flooring uses the
## existing structure presentation.
func floor_height_at(at: Vector3) -> float:
	if not _map.is_known():
		return 0.0
	var cell: Cell = _cells.get(TerrainPresentation.cell_of(at, _map.cell_size_m))
	if cell != null:
		for lot: Lot in cell.lots:
			if lot.floor_drawn and lot.footprint.has_point(Vector2(at.x, at.z)):
				return BuildingDecorLayout.FLOOR_TOP_M
	return 0.0


## Number of operations waiting on the current cells, for tests and timing.
func pending_count() -> int:
	return _roof_queue.size() + _detail_queue.size()


## Counts currently allocated meshes and batches, for headless diagnostics.
func counts() -> Dictionary[String, int]:
	var totals: Dictionary[String, int] = {"cells": _cells.size(), "roofs": 0, "floors": 0, "props": 0, "batches": 0}
	for cell: Cell in _cells.values():
		totals["roofs"] += cell.roof_root.get_child_count() if cell.roof_root != null else 0
		totals["batches"] += cell.detail_root.get_child_count() if cell.detail_root != null else 0
		totals["floors"] += cell.floors
		totals["props"] += cell.props
	return totals


## The building id whose roof is currently cut away, if any.
func hidden_roof_id() -> String:
	return String(_hidden_roof.name) if is_instance_valid(_hidden_roof) else ""


func _load_asset(asset: String) -> void:
	var mesh: Mesh = _model_loader.call(MODEL_PREFIX + asset) as Mesh
	if mesh != null:
		_meshes[asset] = mesh
		_bounds[asset] = mesh.get_aabb()


func _confirm_starter() -> void:
	if _starter == null:
		return
	for definition: MapBuildingDefinition in _starter.buildings:
		if _confirmed_hand.has(definition.building_id):
			continue
		if _structures != null and not _has_map_door(definition):
			continue
		_confirmed_hand[definition.building_id] = true
		var position: Vector2 = Vector2(definition.origin_tile) * _starter_module_m
		var cell: Vector2i = TerrainPresentation.cell_of(Vector3(position.x, 0, position.y), _map.cell_size_m)
		if not _hand_by_cell.has(cell):
			_hand_by_cell[cell] = []
		_hand_by_cell[cell].append(definition)
		if _cells.has(cell):
			_free_cell(_cells[cell])
			_cells.erase(cell)
		_wanted_dirty = true


func _has_map_door(definition: MapBuildingDefinition) -> bool:
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE,
		door[MapBuildingPlan.KEY_TILE], door[MapBuildingPlan.KEY_ROTATION])
	var entry: Dictionary = _structures.get_structure(_structures.structure_id_at(slot))
	return (entry.get(ClientStructureState.KEY_DEFINITION_ID) == definition.door_definition_id
		and entry.get(ClientStructureState.KEY_STATE) in ["completed", "damaged"])


func _rebuild_queues(generator: ProceduralMapGenerator) -> bool:
	var floor_changed: bool = false
	var radius: int = _terrain_settings.radius_cells
	var interior_radius: int = mini(INTERIOR_RADIUS_CELLS, radius)
	for cell: Vector2i in _cells.keys():
		var distance: int = TerrainPresentation.cell_distance(_center, cell)
		var visual: Cell = _cells[cell]
		if distance > radius:
			floor_changed = visual.floors > 0 or floor_changed
			_free_cell(visual)
			_cells.erase(cell)
		elif distance > interior_radius:
			floor_changed = visual.floors > 0 or floor_changed
			_free_details(visual)
	_roof_queue.clear()
	_detail_queue.clear()
	var minimum: Vector2i = generator.min_cell() if generator != null else _center - Vector2i.ONE * radius
	var maximum: Vector2i = generator.max_cell() if generator != null else _center + Vector2i.ONE * radius
	for cell: Vector2i in TerrainPresentation.wanted_cells(_center, radius, minimum, maximum):
		if generator == null and not _hand_by_cell.has(cell):
			continue
		if not _cells.has(cell):
			_roof_queue.append(cell)
		if TerrainPresentation.cell_distance(_center, cell) <= interior_radius:
			if not _cells.has(cell) or _cells[cell].detail_cursor <= _cells[cell].lots.size():
				_detail_queue.append(cell)
	_update_focus_lots()
	return floor_changed


func _build_cell(cell: Vector2i, generator: ProceduralMapGenerator) -> Cell:
	var visual: Cell = Cell.new()
	var seed_value: int = 0
	if generator != null:
		seed_value = generator.world_seed
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		for building: ProceduralBuilding in plan.buildings:
			visual.lots.append(Lot.new(building.definition, _terrain.grid_module_m(), building))
	for definition: MapBuildingDefinition in _hand_by_cell.get(cell, []):
		visual.lots.append(Lot.new(definition, _starter_module_m))
	for lot: Lot in visual.lots:
		var prop: BuildingDecorLayout.Prop = BuildingDecorLayout.roof_for(
			lot.definition, _profile(lot), _module_of(lot), seed_value)
		if not _meshes.has(prop.asset):
			continue
		if visual.roof_root == null:
			visual.roof_root = _child_root("Roofs_" + WorldCellGrid.id_of(cell))
		lot.roof = MeshInstance3D.new()
		lot.roof.name = lot.definition.building_id
		lot.roof.mesh = _meshes[prop.asset]
		lot.roof.transform = prop.pose
		lot.roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.roof_root.add_child(lot.roof)
	return visual


func _detail_step(generator: ProceduralMapGenerator) -> bool:
	var cell: Vector2i = _detail_queue[0]
	var visual: Cell = _cells[cell]
	if visual.detail_cursor < visual.lots.size():
		var lot: Lot = visual.lots[visual.detail_cursor]
		visual.detail_cursor += 1
		_collect_details(lot, visual, generator)
	if visual.detail_cursor < visual.lots.size():
		return false
	_detail_queue.pop_front()
	# Empty cells need no node. Mark their detail stage complete with a
	# cursor past the last lot so re-entering doesn't enqueue them again.
	visual.detail_cursor += 1
	if visual.poses.is_empty():
		return false
	visual.detail_root = _child_root("Interiors_" + WorldCellGrid.id_of(cell))
	for asset: String in visual.poses:
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = asset
		var poses: Array[Transform3D] = []
		poses.assign(visual.poses[asset])
		batch.multimesh = StyleAModels.make_batch(_meshes[asset], poses)
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.detail_root.add_child(batch)
	visual.poses.clear()
	for lot: Lot in visual.lots:
		lot.floor_drawn = lot.procedural != null and _meshes.has(
			BuildingDecorLayout.floor_for(lot.definition, _profile(lot), _module_of(lot)).asset)
	return visual.floors > 0


func _collect_details(lot: Lot, visual: Cell, generator: ProceduralMapGenerator) -> void:
	var profile: String = _profile(lot)
	var module_m: float = _module_of(lot)
	var height: float = 0.0
	var interior: Array[Dictionary] = []
	var doors: Array[Dictionary] = []
	if lot.procedural != null:
		interior = lot.procedural.interior_pieces
		doors = lot.procedural.extra_doors
		var floor_prop: BuildingDecorLayout.Prop = BuildingDecorLayout.floor_for(lot.definition, profile, module_m)
		if _meshes.has(floor_prop.asset):
			_add_pose(visual, floor_prop)
			visual.floors += 1
			height = BuildingDecorLayout.FLOOR_TOP_M
	else:
		var hand_floor: Mesh = StyleAModels.mesh_for(lot.definition.floor_definition_id)
		height = hand_floor.get_aabb().end.y if hand_floor != null else 0.0
	var seed_value: int = generator.world_seed if generator != null else 0
	var layout: BuildingDecorLayout = BuildingDecorLayout.new(lot.definition, interior, doors, module_m, height, seed_value)
	for prop: BuildingDecorLayout.Prop in layout.props_for(profile, _bounds):
		_add_pose(visual, prop)
		visual.props += 1


func _add_pose(visual: Cell, prop: BuildingDecorLayout.Prop) -> void:
	if not visual.poses.has(prop.asset):
		visual.poses[prop.asset] = []
	visual.poses[prop.asset].append(prop.pose)


func _module_of(lot: Lot) -> float:
	return _terrain.grid_module_m() if lot.procedural != null else _starter_module_m


func _profile(lot: Lot) -> String:
	return BuildingDecorLayout.profile_of(lot.definition, lot.procedural.archetype_id if lot.procedural != null else "")


func _update_focus_lots() -> void:
	_focus_lots.clear()
	if _cells.has(_center):
		_focus_lots.append_array(_cells[_center].lots)
	# A hand-authored footprint can cross a cell edge, unlike generated lots.
	for cell: Vector2i in _hand_by_cell:
		if cell != _center and _cells.has(cell):
			for lot: Lot in _cells[cell].lots:
				if lot.procedural == null:
					_focus_lots.append(lot)


func _update_roof(focus: Vector3) -> void:
	var hidden: MeshInstance3D = null
	if focus.y < ROOF_INSIDE_CEILING_M:
		var position: Vector2 = Vector2(focus.x, focus.z)
		for lot: Lot in _focus_lots:
			if lot.roof != null and lot.footprint.has_point(position):
				hidden = lot.roof
				break
	if is_instance_valid(_hidden_roof) and _hidden_roof != hidden:
		_hidden_roof.show()
	if hidden != null:
		hidden.hide()
	_hidden_roof = hidden


func _child_root(label: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = label
	_root.add_child(node)
	return node


func _free_details(cell: Cell) -> void:
	if cell.detail_root != null:
		cell.detail_root.free()
		cell.detail_root = null
	cell.detail_cursor = 0
	cell.poses.clear()
	cell.floors = 0
	cell.props = 0
	for lot: Lot in cell.lots:
		lot.floor_drawn = false


func _free_cell(cell: Cell) -> void:
	if cell.roof_root != null:
		cell.roof_root.free()
	_free_details(cell)


func _budget_used(started: int) -> bool:
	return Time.get_ticks_usec() - started >= WORK_BUDGET_USEC
