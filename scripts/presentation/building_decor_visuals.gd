class_name BuildingDecorVisuals
extends RefCounted
## Streams cosmetic roofs, facades, interiors and yards in cell-local MultiMeshes.
## All roof pieces of the focused building can be hidden independently.

const INTERIOR_RADIUS_CELLS: int = 1
const ASSETS_PER_FRAME: int = 4
const DETAIL_STEPS_PER_FRAME: int = 2
const WORK_BUDGET_USEC: int = 2000
const ROOF_INSIDE_CEILING_M: float = BuildingDecorLayout.ROOF_EAVE_M
const MODEL_PREFIX: String = "buildings/"
const HIDDEN_ROOF_SCALE: Vector3 = Vector3.ZERO


class RoofSlot:
	var batch: MultiMesh
	var index: int
	var pose: Transform3D


class Lot:
	var definition: MapBuildingDefinition
	var procedural: ProceduralBuilding
	var footprint: Rect2
	var parts: Array[Rect2i]
	var roof_slots: Array[RoofSlot] = []
	var floor_pending: bool = false
	var floor_drawn: bool = false
	## Busan map with the photo-textured set: its Korean cladding and roof, else null.
	var look: BusanBuildingLook = null

	func _init(building: MapBuildingDefinition, module_m: float, plan: ProceduralBuilding = null) -> void:
		definition = building
		procedural = plan
		footprint = BuildingDecorLayout.footprint_of(definition, module_m)
		parts = BuildingDecorLayout.footprint_parts(definition)

	func covers(position: Vector2, module_m: float) -> bool:
		if not footprint.has_point(position):
			return false
		return definition.has_tile(Vector2i((position - footprint.position) / module_m))


class Cell:
	var shell_root: Node3D
	var detail_root: Node3D
	var lots: Array[Lot] = []
	var plan: ProceduralCellPlan
	var yard: YardDecorLayout
	var yard_pieces: int = 0
	var yard_batches: int = 0
	var detail_cursor: int = 0
	var poses: Dictionary[String, Array] = {}
	var roofs: int = 0
	var roof_parts: int = 0
	var roof_batches: int = 0
	var exterior: int = 0
	var floors: int = 0
	var props: int = 0
	## Batches of the cladding: drawn with RealPilotEnv.cut_material() while
	## the cut area touches one of their pieces (set_cut_area); cut_boxes:
	## where their pieces lie (boxes_of), one array a batch.
	var cut_batches: Array[MultiMeshInstance3D] = []
	var cut_boxes: Array[PackedVector4Array] = []
	var in_cut: bool = false


var _root: Node3D
var _map: ClientWorldMap
var _terrain: ClientTerrain
var _structures: ClientStructureState
var _starter: MapContentDefinition
var _starter_module_m: float
var _terrain_settings: TerrainPresentationSettings
var _assets: Array[String] = BuildingDecorLayout.asset_names()
var _roof_asset_count: int = BuildingDecorLayout.ROOF_ASSETS.size()
var _bounds: Dictionary[String, AABB] = {}
var _yard_bounds: Dictionary[String, AABB] = {}
var _meshes: Dictionary[String, Mesh] = {}
## What the local player sees (docs/11 §2.22) is on: in the photo-textured
## set the windows of the cladding are drawn without their glass, the
## cladding of the building the player stands in is cut by the cutaway
## (set_cut_area) and none stands behind the glass of a shop front. Off: as
## before it.
var _vision_on: bool = VisionSettings.load_or_default().enabled
## The building the local player stands in and the ring of its outer walls
## (world x, z), empty outside a building: set_cut_area().
var _cut_area: Rect2 = Rect2()
## The assets of the cladding and exterior fixtures (exterior_for) seen so far.
var _exterior_assets: Dictionary[String, bool] = {}
var _model_loader: Callable
var _asset_cursor: int = 0
var _cells: Dictionary[Vector2i, Cell] = {}
var _roof_queue: Array[Vector2i] = []
var _detail_queue: Array[Vector2i] = []
var _hand_by_cell: Dictionary[Vector2i, Array] = {}
var _confirmed_hand: Dictionary[String, bool] = {}
var _center: Vector2i = Vector2i.MAX
var _hidden_lot: Lot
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
	if StyleAModels.environment_is_pilot():
		# Step 2 pilot: variants and corner / door pieces that Style A does not have.
		var pilot_roofs: Array[String] = BuildingDecorLayout.pilot_roof_asset_names()
		for index: int in range(pilot_roofs.size()):
			_assets.insert(_roof_asset_count + index, pilot_roofs[index])
		_roof_asset_count += pilot_roofs.size()
		_assets.append_array(BuildingDecorLayout.pilot_shell_asset_names())
		for name: String in BuildingDecorLayout.busan_shell_asset_names():
			if not _assets.has(name):
				_assets.append(name)
	if _terrain_settings.yard_pieces_per_cell > 0 and _terrain != null:
		for asset: String in YardDecorLayout.ASSETS:
			_assets.append(YardDecorLayout.DIRECTORY + asset)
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
	_hidden_lot = null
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
	var roof_assets_ready: bool = _asset_cursor >= _roof_asset_count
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
			if lot.floor_drawn and lot.covers(Vector2(at.x, at.z), _module_of(lot)):
				return BuildingDecorLayout.FLOOR_TOP_M
	return 0.0


## Number of operations waiting on the current cells, for tests and timing.
func pending_count() -> int:
	return _roof_queue.size() + _detail_queue.size()


## Counts currently allocated meshes and batches, for headless diagnostics.
func counts() -> Dictionary[String, int]:
	var totals: Dictionary[String, int] = {"cells": _cells.size(), "roofs": 0, "roof_parts": 0,
		"roof_batches": 0, "exterior": 0, "floors": 0, "props": 0, "batches": 0,
		"yards": 0, "yard_batches": 0, "max_yards_per_cell": 0, "cut_batches": 0}
	for cell: Cell in _cells.values():
		totals["roofs"] += cell.roofs
		totals["roof_parts"] += cell.roof_parts
		totals["roof_batches"] += cell.roof_batches
		totals["exterior"] += cell.exterior
		totals["batches"] += cell.detail_root.get_child_count() if cell.detail_root != null else 0
		totals["floors"] += cell.floors
		totals["props"] += cell.props
		totals["yards"] += cell.yard_pieces
		totals["yard_batches"] += cell.yard_batches
		totals["max_yards_per_cell"] = maxi(totals["max_yards_per_cell"], cell.yard_pieces)
		for batch: MultiMeshInstance3D in cell.cut_batches:
			totals["cut_batches"] += 1 if batch.material_override != null else 0
	return totals


## The building id whose roof is currently cut away, if any.
func hidden_roof_id() -> String:
	return _hidden_lot.definition.building_id if _hidden_lot != null else ""


func _load_asset(asset: String) -> void:
	var yard_asset: bool = asset.begins_with(YardDecorLayout.DIRECTORY)
	var mesh: Mesh = _model_loader.call(asset if yard_asset else MODEL_PREFIX + asset) as Mesh
	if mesh != null:
		_meshes[asset] = mesh
		if yard_asset:
			_yard_bounds[asset.trim_prefix(YardDecorLayout.DIRECTORY)] = mesh.get_aabb()
		else:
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
		visual.plan = generator.plan_cell(cell)
		for building: ProceduralBuilding in visual.plan.buildings:
			var lot_of_plan: Lot = Lot.new(building.definition, _terrain.grid_module_m(), building)
			if StyleAModels.environment_is_pilot() and not GroundHeight.is_flat():
				lot_of_plan.look = BusanBuildingLook.of(building.definition.building_type, building.definition.building_id, BusanBuildingLook.block_of(building.definition.origin_tile))
			visual.lots.append(lot_of_plan)
	for definition: MapBuildingDefinition in _hand_by_cell.get(cell, []):
		visual.lots.append(Lot.new(definition, _starter_module_m))
	var by_asset: Dictionary[String, Array] = {}
	var owners: Dictionary[String, Array] = {}
	for lot: Lot in visual.lots:
		var profile: String = _profile(lot)
		var roof_profile: String = profile
		if lot.look != null and not lot.look.roof_profile.is_empty():
			roof_profile = lot.look.roof_profile
		if not _meshes.has(BuildingDecorLayout.roof_asset_for(lot.definition, profile, seed_value)):
			roof_profile = BuildingDecorLayout.fallback_profile(profile)
		var module_m: float = _module_of(lot)
		var roof_variant: String = BuildingDecorLayout.roof_variant_for(lot.definition,
			BuildingDecorLayout.roof_asset_for(lot.definition, roof_profile, seed_value))
		if not _meshes.has(BuildingDecorLayout.roof_asset_for(lot.definition, roof_profile, seed_value) + roof_variant):
			roof_variant = ""
		var parapet_variant: String = BuildingDecorLayout.PARAPET_VARIANT if (
			not BuildingDecorLayout.facade_variant_for(lot.definition, roof_profile).is_empty()
			and _meshes.has("villa_parapet" + BuildingDecorLayout.PARAPET_VARIANT)) else ""
		if lot.look != null and not lot.look.facade_profile.is_empty():
			parapet_variant = lot.look.variant if _meshes.has("villa_parapet" + lot.look.variant) else ""
		var roofs: Array[BuildingDecorLayout.Prop] = BuildingDecorLayout.roofs_for(
			lot.definition, roof_profile, module_m, seed_value, lot.parts, _meshes.has("villa_parapet"),
			roof_variant, parapet_variant)
		var has_roof: bool = false
		for prop: BuildingDecorLayout.Prop in roofs:
			if _meshes.has(prop.asset):
				_add_shell(by_asset, owners, prop, lot)
				visual.roof_parts += 1
				has_roof = true
		visual.roofs += int(has_roof)
	if not by_asset.is_empty():
		visual.shell_root = _child_root("Shells_" + WorldCellGrid.id_of(cell))
	for asset: String in by_asset:
		var poses: Array[Transform3D] = []
		var tints: PackedColorArray = []
		for prop: BuildingDecorLayout.Prop in by_asset[asset]:
			poses.append(prop.pose)
			tints.append(prop.tint)
		var batch: MultiMesh = StyleAModels.make_batch(_meshes[asset], poses, tints)
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = asset
		node.multimesh = batch
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.shell_root.add_child(node)
		visual.roof_batches += 1
		for index: int in range(poses.size()):
			var slot: RoofSlot = RoofSlot.new()
			slot.batch = batch
			slot.index = index
			slot.pose = poses[index]
			(owners[asset][index] as Lot).roof_slots.append(slot)
	return visual


func _add_shell(by_asset: Dictionary[String, Array], owners: Dictionary[String, Array],
		prop: BuildingDecorLayout.Prop, lot: Lot) -> void:
	if not by_asset.has(prop.asset):
		by_asset[prop.asset] = []
		owners[prop.asset] = []
	prop.pose.origin.y += GroundHeight.at(prop.pose.origin) + GroundHeight.roof_lift_m(lot.procedural)
	by_asset[prop.asset].append(prop)
	owners[prop.asset].append(lot)


func _detail_step(generator: ProceduralMapGenerator) -> bool:
	var cell: Vector2i = _detail_queue[0]
	var visual: Cell = _cells[cell]
	if visual.detail_cursor < visual.lots.size():
		if (visual.detail_cursor == 0 and generator != null and not _yard_bounds.is_empty()
				and visual.plan.district != ProceduralMapGenerator.District.NONE and not visual.plan.buildings.is_empty()):
			var hand_buildings: Array[MapBuildingDefinition] = []
			if _starter != null:
				hand_buildings = _starter.buildings
			visual.yard = YardDecorLayout.new(visual.plan, generator.terrain_of(cell, visual.plan),
				_terrain.grid_module_m(), _terrain_settings, _yard_bounds, hand_buildings, _starter_module_m)
			visual.yard.korean = StyleAModels.environment_is_pilot() and not GroundHeight.is_flat()
		var lot: Lot = visual.lots[visual.detail_cursor]
		visual.detail_cursor += 1
		_collect_details(lot, visual, generator)
		if visual.yard != null and lot.procedural != null:
			for prop: BuildingDecorLayout.Prop in visual.yard.pieces_for(lot.procedural):
				_add_pose(visual, prop)
			visual.yard_pieces = visual.yard.piece_count
	if visual.detail_cursor < visual.lots.size():
		return false
	_detail_queue.pop_front()
	visual.yard = null
	# Empty cells need no node. Mark their detail stage complete with a
	# cursor past the last lot so re-entering doesn't enqueue them again.
	visual.detail_cursor += 1
	if visual.poses.is_empty():
		return false
	visual.detail_root = _child_root("Interiors_" + WorldCellGrid.id_of(cell))
	for asset: String in visual.poses:
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = asset.get_file()
		if asset.begins_with(YardDecorLayout.DIRECTORY):
			visual.yard_batches += 1
		var poses: Array[Transform3D] = []
		var colors: PackedColorArray = []
		var tinted: bool = false
		for prop: BuildingDecorLayout.Prop in visual.poses[asset]:
			poses.append(prop.pose)
			colors.append(prop.tint)
			tinted = tinted or prop.tint != Color.WHITE
		var mesh: Mesh = _meshes[asset]
		if _vision_on and StyleAModels.environment_is_pilot():
			if BuildingDecorLayout.is_window_asset(asset):
				# The wall piece behind it draws the pane as glass one looks through (StructureVisuals).
				mesh = RealPilotEnv.without_glass(mesh)
			if _exterior_assets.has(asset) and RealPilotEnv.override_for(mesh, RealPilotEnv.cut_material()) != null:
				visual.cut_batches.append(batch)
				visual.cut_boxes.append(boxes_of(mesh, poses))
		batch.multimesh = StyleAModels.make_batch(mesh, poses, colors if tinted else PackedColorArray())
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.detail_root.add_child(batch)
	visual.poses.clear()
	_apply_cut(cell, visual)
	for lot: Lot in visual.lots:
		lot.floor_drawn = lot.floor_pending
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
		var korean: bool = lot.look != null and not lot.look.facade_profile.is_empty()
		# (No cladding behind the glass of a shop front, BusanKitCell.)
		var open_edges: Array[Vector3i] = BusanKitCell.glass_front_edges(generator as BusanMapGenerator, visual.plan.cell, lot.procedural) if korean and visual.plan != null and _vision_on else ([] as Array[Vector3i])
		for prop: BuildingDecorLayout.Prop in BuildingDecorLayout.exterior_for(lot.definition, lot.look.facade_profile if korean else profile, module_m, doors, _bounds, lot.look.variant if korean else BuildingDecorLayout.VARIANT_BY_ID, open_edges):
			_add_pose(visual, prop)
			_exterior_assets[prop.asset] = true
			visual.exterior += 1
		var floor_asset: String = BuildingDecorLayout.floor_asset_for(profile)
		if not _meshes.has(floor_asset):
			floor_asset = BuildingDecorLayout.floor_asset_for(BuildingDecorLayout.fallback_profile(profile))
		if _meshes.has(floor_asset):
			for floor_prop: BuildingDecorLayout.Prop in BuildingDecorLayout.floors_for(lot.definition, floor_asset, module_m, lot.parts):
				_add_pose(visual, floor_prop)
			lot.floor_pending = true
			visual.floors += 1
			height = BuildingDecorLayout.FLOOR_TOP_M
	else:
		var hand_floor: Mesh = StyleAModels.mesh_for(lot.definition.floor_definition_id)
		height = hand_floor.get_aabb().end.y if hand_floor != null else 0.0
	var seed_value: int = generator.world_seed if generator != null else 0
	var layout: BuildingDecorLayout = BuildingDecorLayout.new(lot.definition, interior, doors, module_m, height, seed_value, profile)
	for prop: BuildingDecorLayout.Prop in layout.props_for(profile, _bounds):
		_add_pose(visual, prop)
		visual.props += 1


func _add_pose(visual: Cell, prop: BuildingDecorLayout.Prop) -> void:
	if not visual.poses.has(prop.asset):
		visual.poses[prop.asset] = []
	prop.pose.origin.y += GroundHeight.at(prop.pose.origin)
	visual.poses[prop.asset].append(prop)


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
	if GroundHeight.is_flat() or not _vision_on:
		return
	# So can a building of the Busan map: the player may stand in the part
	# that lies in the next cell, and its roof is taken away all the same
	# (with what the local player sees, docs/11 §2.22).
	for z: int in range(-1, 2):
		for x: int in range(-1, 2):
			var cell: Vector2i = _center + Vector2i(x, z)
			if cell == _center or not _cells.has(cell):
				continue
			var bounds: Rect2 = Rect2(Vector2(cell) * _map.cell_size_m, Vector2.ONE * _map.cell_size_m)
			for lot: Lot in _cells[cell].lots:
				if lot.procedural != null and not bounds.encloses(lot.footprint):
					_focus_lots.append(lot)


func _update_roof(focus: Vector3) -> void:
	var hidden: Lot = null
	if focus.y < ROOF_INSIDE_CEILING_M:
		var position: Vector2 = Vector2(focus.x, focus.z)
		for lot: Lot in _focus_lots:
			if not lot.roof_slots.is_empty() and lot.covers(position, _module_of(lot)):
				hidden = lot
				break
	if hidden == _hidden_lot:
		return
	if _hidden_lot != null:
		_set_roof_visible(_hidden_lot, true)
	if hidden != null:
		_set_roof_visible(hidden, false)
	_hidden_lot = hidden


func _set_roof_visible(lot: Lot, visible: bool) -> void:
	# Collapse only these instances at their centres. The cell AABB stays
	# near its visible geometry and no neighbouring roofs need a rebuild.
	for slot: RoofSlot in lot.roof_slots:
		var pose: Transform3D = slot.pose
		if not visible:
			pose.basis = Basis.from_scale(HIDDEN_ROOF_SCALE)
		slot.batch.set_instance_transform(slot.index, pose)


func _child_root(label: String) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = label
	_root.add_child(node)
	return node


## While the local player stands inside a building (VisionPresenter
## cut_area_changed): the building and the ring of its outer walls in world
## metres (x, z); empty outside a building. The batches of cladding with a
## piece in it are drawn with RealPilotEnv.cut_material(), which the cutaway
## cuts; the others as before (it costs every pixel a pass of the depth
## prepass: 2026-12-06, a batch of the cells it touches had it at first).
func set_cut_area(area: Rect2) -> void:
	if area == _cut_area:
		return
	_cut_area = area
	for cell: Vector2i in _cells:
		_apply_cut(cell, _cells[cell])


## Whether the cut area (set_cut_area) touches a cell of the map.
static func cell_touches(cell: Vector2i, cell_size_m: float, area: Rect2) -> bool:
	return area.has_area() and Rect2(Vector2(cell) * cell_size_m, Vector2.ONE * cell_size_m).intersects(area)


## Where the pieces of a batch lie: the box of `mesh` at each pose, on the
## ground (low x, low z, high x, high z).
static func boxes_of(mesh: Mesh, poses: Array[Transform3D]) -> PackedVector4Array:
	var boxes: PackedVector4Array = PackedVector4Array()
	var local: AABB = mesh.get_aabb()
	for pose: Transform3D in poses:
		var box: AABB = pose * local
		boxes.append(Vector4(box.position.x, box.position.z, box.end.x, box.end.z))
	return boxes


## Whether one of the boxes (boxes_of) reaches into the area.
static func boxes_touch(boxes: PackedVector4Array, area: Rect2) -> bool:
	if not area.has_area():
		return false
	for box: Vector4 in boxes:
		if box.x < area.end.x and box.z > area.position.x and box.y < area.end.y and box.w > area.position.y:
			return true
	return false


func _apply_cut(cell: Vector2i, visual: Cell) -> void:
	visual.in_cut = cell_touches(cell, _map.cell_size_m, _cut_area)
	for index: int in range(visual.cut_batches.size()):
		var cut: bool = visual.in_cut and boxes_touch(visual.cut_boxes[index], _cut_area)
		var material: ShaderMaterial = RealPilotEnv.cut_material() if cut else null
		if visual.cut_batches[index].material_override != material:
			visual.cut_batches[index].material_override = material


func _free_details(cell: Cell) -> void:
	if cell.detail_root != null:
		cell.detail_root.free()
		cell.detail_root = null
	cell.cut_batches.clear()
	cell.cut_boxes.clear()
	cell.in_cut = false
	cell.detail_cursor = 0
	cell.poses.clear()
	cell.exterior = 0
	cell.floors = 0
	cell.props = 0
	cell.yard = null
	cell.yard_pieces = 0
	cell.yard_batches = 0
	for lot: Lot in cell.lots:
		lot.floor_pending = false
		lot.floor_drawn = false


func _free_cell(cell: Cell) -> void:
	if _hidden_lot in cell.lots:
		_hidden_lot = null
	if cell.shell_root != null:
		cell.shell_root.free()
	_free_details(cell)


func _budget_used(started: int) -> bool:
	return Time.get_ticks_usec() - started >= WORK_BUDGET_USEC
