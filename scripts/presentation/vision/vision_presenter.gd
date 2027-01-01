class_name VisionPresenter
extends RefCounted
## Joins VisionField to the client (docs/11 §2.22): feeds it the walls and
## doors of the structure mirror and the buildings of the map around the
## local player, hands its two pictures to the shaders (global shader
## uniforms, see assets/shaders/vision.gdshaderinc) and answers the view:
## who is drawn, where the camera may stand. Client-only; the server keeps
## sending everything (a changed client could show what is hidden here).

const PARAM_SIGHT_TEXTURE: StringName = &"vision_sight_tex"
const PARAM_MAP_TEXTURE: StringName = &"vision_map_tex"
const PARAM_SIGHT: StringName = &"vision_sight"
const PARAM_MAP: StringName = &"vision_map"
const PARAM_EYE: StringName = &"vision_eye"
const PARAM_VIEW: StringName = &"vision_view"
const PARAM_CUT: StringName = &"vision_cut"
const PARAM_OWN: StringName = &"vision_own"
## Height that cuts nothing (vision.gdshaderinc: VISION_NO_CUT and more).
const NO_CUT_Y: float = 1.0e9
const NO_CUT: Vector4 = Vector4(NO_CUT_Y, 0.0, 0.0, 0.0)
## Buildings are made known this many cells around the local player's cell.
const KNOWN_RADIUS_CELLS: int = 1
## Above the eave of a building without storeys of its own: the roof.
const ROOF_ALLOWANCE_M: float = 3.0

var _settings: VisionSettings
var _field: VisionField = null
var _structures: ClientStructureState = null
var _catalog: StructureCatalog = null
var _terrain: ClientTerrain = null
var _starter: MapContentDefinition = null
var _slots: Dictionary[String, Vector3i] = {}
var _known_cells: Dictionary[Vector2i, bool] = {}
var _known_cell_centre: Vector2i = Vector2i.MAX
var _starter_known: Dictionary[String, bool] = {}
var _starter_checked_count: int = -1
var _sight_texture: ImageTexture = null
var _map_texture: ImageTexture = null
var _camera_length: float = -1.0
## Called when what wall_look answers may have changed for walls drawn already (another map).
var looks_changed: Callable = Callable()
## Called with the cut area (cut_area_of) when the local player goes into a
## building, and with an empty one when it comes out: only that building is
## drawn with the materials the cutaway cuts (StructureVisuals.set_cut_area).
var cut_area_changed: Callable = Callable()
var _cut_area: Rect2 = Rect2()
var _on: bool = false
## Development tools switch everything off for a while to compare (tools/capture_walk.gd).
var paused: bool = false
var _changed: bool = false
var _changed_yaw: float = 0.0


func _init(settings: VisionSettings = null) -> void:
	_settings = settings if settings != null else VisionSettings.load_or_default()
	_publish_off()


func settings() -> VisionSettings:
	return _settings


## The field, or null before bind().
func field() -> VisionField:
	return _field


func is_on() -> bool:
	return _on


## Starts reading the structure mirror and the map.
func bind(structures: ClientStructureState, catalog: StructureCatalog, terrain: ClientTerrain, module_m: float, starter: MapContentDefinition = null) -> void:
	if _structures != null:
		shutdown()
	if not _settings.enabled or structures == null or catalog == null:
		return
	_field = VisionField.new(_settings, module_m)
	_structures = structures
	_catalog = catalog
	_terrain = terrain
	_starter = starter
	for structure_id: String in _structures.structure_ids():
		_on_structure(structure_id)
	_structures.structure_added.connect(_on_structure)
	_structures.structure_changed.connect(_on_structure)
	_structures.structure_removed.connect(_on_structure_removed)
	if _terrain != null:
		_terrain.changed.connect(_on_terrain_changed)


## Stops and switches the darkening off (the global shader uniforms outlive the view).
func shutdown() -> void:
	if _structures != null:
		_structures.structure_added.disconnect(_on_structure)
		_structures.structure_changed.disconnect(_on_structure)
		_structures.structure_removed.disconnect(_on_structure_removed)
	if _terrain != null and _terrain.changed.is_connected(_on_terrain_changed):
		_terrain.changed.disconnect(_on_terrain_changed)
	_structures = null
	_terrain = null
	_field = null
	_on = false
	# (The view goes away with it: nothing more to draw differently.)
	cut_area_changed = Callable()
	_publish_off()


## What the wall on an edge slot of the building grid is drawn as:
## VisionField.GLAZED_WINDOW (a wall with a window), GLAZED_FRONT (nothing,
## the glass of a shop front stands there) or GLAZED_NONE (a plain wall).
func wall_look(slot: Vector3i) -> int:
	if _field == null:
		return VisionField.GLAZED_NONE
	var generator: ProceduralMapGenerator = _terrain.generator() if _terrain != null else null
	if generator != null and generator.cell_size_m() > 0.0:
		# The edge lies between two tiles; the building may stand on either.
		var tiles_per_cell: float = generator.cell_size_m() / _field.module_m()
		var other: Vector2i = Vector2i(slot.x - 1, slot.y) if slot.z == StructureGrid.Layer.EDGE_LOW_X else Vector2i(slot.x, slot.y - 1)
		for tile: Vector2i in [Vector2i(slot.x, slot.y), other]:
			_know_cell(generator, Vector2i(floori(float(tile.x) / tiles_per_cell), floori(float(tile.y) / tiles_per_cell)))
	return _field.glazed_kind(slot)


## Once a frame. `eye`: the local player's position as the server has it;
## `eye_drawn`: where its feet are drawn; `yaw`: the orbit camera's;
## `camera`: where the camera stands. `active`: the local player is in the world.
func update(eye: Vector3, eye_drawn: Vector3, yaw: float, camera: Vector3, active: bool) -> void:
	if _field == null or not active or paused:
		if _on:
			_on = false
			_publish_off()
		return
	_know_buildings(eye)
	var changes: int = _field.update(eye, yaw)
	if not _on or changes & VisionField.SIGHT_CHANGED != 0 or absf(angle_difference(yaw, _changed_yaw)) >= deg_to_rad(_settings.yaw_step_deg):
		_changed = true
		_changed_yaw = yaw
	if changes & VisionField.SIGHT_CHANGED != 0:
		_publish_sight()
	if changes & VisionField.MAP_CHANGED != 0:
		_publish_map()
	_on = true
	var module: float = _field.module_m()
	var forward: Vector2 = VisionLos.forward_of_yaw(yaw)
	RenderingServer.global_shader_parameter_set(PARAM_EYE, Vector4(eye_drawn.x, eye_drawn.z, forward.x, forward.y))
	RenderingServer.global_shader_parameter_set(PARAM_VIEW, Vector4(cos(deg_to_rad(_settings.view_half_angle_deg)), _settings.behind_radius_m,
		_settings.outdoor_unseen_brightness if _field.is_inside() else 1.0, 0.0))
	var sight_origin: Vector2i = _field.sight_origin_tile()
	RenderingServer.global_shader_parameter_set(PARAM_SIGHT, Vector4(float(sight_origin.x) * module, float(sight_origin.y) * module,
		1.0 / (float(_field.sight_side()) * module), 1.0 if _field.is_inside() else 0.0))
	var map_origin: Vector2i = _field.map_origin_tile()
	RenderingServer.global_shader_parameter_set(PARAM_MAP, Vector4(float(map_origin.x) * module, float(map_origin.y) * module,
		1.0 / (float(_field.map_side()) * module), 1.0))
	var cut: Vector4 = NO_CUT
	var area: Rect2 = Rect2()
	if _field.is_inside():
		area = cut_area_of(_field.building_rect(_field.own_building()), module)
		cut = cut_of(_field.building_floor_y(_field.own_building()), eye_drawn, camera, _settings)
		if cut != NO_CUT:
			RenderingServer.global_shader_parameter_set(PARAM_OWN, own_of(_field.building_rect(_field.own_building()), module))
	RenderingServer.global_shader_parameter_set(PARAM_CUT, cut)
	_set_cut_area(area)


## The cutaway while the player stands inside a building whose ground floor
## lies at `floor_y` (vision_cut, vision.gdshaderinc): what is higher than
## the floor and settings.cut_height_m, on the camera's side of the player
## (along the ground, from settings.cut_start_m on), is cut away. NO_CUT when
## the camera stands straight above the player.
static func cut_of(floor_y: float, eye_drawn: Vector3, camera: Vector3, settings: VisionSettings) -> Vector4:
	var toward: Vector2 = Vector2(camera.x - eye_drawn.x, camera.z - eye_drawn.z)
	if toward.length_squared() <= 0.0:
		return NO_CUT
	toward = toward.normalized()
	return Vector4(floor_y + settings.cut_height_m, toward.x, toward.y, settings.cut_start_m)


## vision_own (vision.gdshaderinc): the building's tiles and the ring of
## tiles of its outer walls, in world metres (low x, low z, high x, high z).
static func own_of(building_rect: Rect2i, module_m: float) -> Vector4:
	var own: Rect2i = building_rect.grow(VisionField.RING_TILES)
	return Vector4(float(own.position.x), float(own.position.y), float(own.end.x), float(own.end.y)) * module_m


## own_of as a rectangle (world x, z): what cut_area_changed is called with.
static func cut_area_of(building_rect: Rect2i, module_m: float) -> Rect2:
	var own: Vector4 = own_of(building_rect, module_m)
	return Rect2(own.x, own.y, own.z - own.x, own.w - own.y)


func _set_cut_area(area: Rect2) -> void:
	if area == _cut_area:
		return
	_cut_area = area
	if cut_area_changed.is_valid():
		cut_area_changed.call(area)


## The same rule as vision_cuts in vision.gdshaderinc: whether the cutaway
## `cut` (cut_of) around the player at `eye` (world x, z) takes away a
## point of a surface that can be cut (walls, doors, cladding: never furniture).
static func cuts(point: Vector3, cut: Vector4, own: Vector4, eye: Vector2) -> bool:
	return cut.x < NO_CUT_Y and point.y > cut.x and point.x > own.x and point.z > own.y and point.x < own.z and point.z < own.w \
		and (Vector2(point.x, point.z) - eye).dot(Vector2(cut.y, cut.z)) > cut.w


## True once after what is in view may have changed (another tile, a door, a turn of the camera).
func take_changed() -> bool:
	var changed: bool = _changed
	_changed = false
	return changed


## Whether somebody or something at `position` (as the server has it) is drawn for the local player.
func shows(position: Vector3) -> bool:
	return _field == null or not _on or _field.shows(position)


## Where the orbit camera stands: `wanted` unless a building the player is not
## in lies between it and `target`; then in front of that building. Coming
## back out it eases over `delta` seconds, going in it jumps (no frame inside a wall).
func camera_position(target: Vector3, wanted: Vector3, delta: float) -> Vector3:
	if _field == null or not _on:
		_camera_length = -1.0
		return wanted
	var length: float = (wanted - target).length()
	if length <= 0.0:
		return wanted
	var free: float = (VisionCamera.pulled_position(target, wanted, _field.module_m(), _camera_blocked, _settings.camera_wall_margin_m, _settings.camera_min_distance_m) - target).length()
	if _camera_length < 0.0 or free <= _camera_length:
		_camera_length = free
	else:
		_camera_length = minf(_camera_length + _settings.camera_release_mps * maxf(delta, 0.0), free)
	return target + (wanted - target) / length * minf(_camera_length, length)


func _camera_blocked(tile: Vector2i, y: float) -> bool:
	var number: int = _field.building_at(tile)
	return number != VisionField.NO_BUILDING and number != _field.own_building() and y < _field.building_top_y(number)


func _publish_off() -> void:
	RenderingServer.global_shader_parameter_set(PARAM_MAP, Vector4(0.0, 0.0, 1.0, 0.0))
	RenderingServer.global_shader_parameter_set(PARAM_CUT, NO_CUT)
	_set_cut_area(Rect2())


func _publish_sight() -> void:
	var side: int = _field.sight_side()
	var image: Image = Image.create_from_data(side, side, false, Image.FORMAT_R8, _field.sight_bytes())
	if _sight_texture == null or _sight_texture.get_width() != side:
		_sight_texture = ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set(PARAM_SIGHT_TEXTURE, _sight_texture.get_rid())
	else:
		_sight_texture.update(image)


func _publish_map() -> void:
	var side: int = _field.map_side()
	var image: Image = Image.create_from_data(side, side, false, Image.FORMAT_RGBAF, _field.map_floats().to_byte_array())
	# Half floats on the graphics card (2026-12-06): every surface reads it,
	# at half the bytes; a ceiling height is kept to 1/4000 of it.
	image.convert(Image.FORMAT_RGBAH)
	if _map_texture == null or _map_texture.get_width() != side:
		_map_texture = ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set(PARAM_MAP_TEXTURE, _map_texture.get_rid())
	else:
		_map_texture.update(image)


func _on_structure(structure_id: String) -> void:
	if _field == null:
		return
	var entry: Dictionary = _structures.get_structure(structure_id)
	if entry.is_empty():
		return
	var slot: Vector3i = _structures.slot_of(structure_id)
	if slot.z == StructureGrid.Layer.TILE or slot.z == StructureGrid.Layer.FURNITURE:
		return
	var definition: StructureDefinition = _catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
	_slots[structure_id] = slot
	_field.set_edge(slot, definition != null and VisionGrid.structure_stops_sight(definition.blocks_movement, definition.is_door,
		str(entry.get(ClientStructureState.KEY_STATE, "")), entry.get(ClientStructureState.KEY_DOOR_OPEN, false) == true, definition.see_through))


func _on_structure_removed(structure_id: String) -> void:
	if _field == null or not _slots.has(structure_id):
		return
	var slot: Vector3i = _slots[structure_id]
	_slots.erase(structure_id)
	# Another structure may stand in the slot already (a blueprint turned into a wall).
	var other: String = _structures.structure_id_at(slot)
	if other.is_empty() or other == structure_id:
		_field.set_edge(slot, false)
	else:
		_on_structure(other)


func _on_terrain_changed() -> void:
	# Another map (or its first arrival): the cells are read again; what is known stays known.
	_known_cells.clear()
	_known_cell_centre = Vector2i.MAX
	if looks_changed.is_valid():
		looks_changed.call()


## Makes the buildings of the cells around the eye known to the field, each cell once.
func _know_buildings(eye: Vector3) -> void:
	_know_starter()
	var generator: ProceduralMapGenerator = _terrain.generator() if _terrain != null else null
	if generator == null:
		return
	var cell_m: float = generator.cell_size_m()
	if cell_m <= 0.0:
		return
	var centre: Vector2i = Vector2i(floori(eye.x / cell_m), floori(eye.z / cell_m))
	if centre == _known_cell_centre:
		return
	_known_cell_centre = centre
	for cell_z: int in range(centre.y - KNOWN_RADIUS_CELLS, centre.y + KNOWN_RADIUS_CELLS + 1):
		for cell_x: int in range(centre.x - KNOWN_RADIUS_CELLS, centre.x + KNOWN_RADIUS_CELLS + 1):
			_know_cell(generator, Vector2i(cell_x, cell_z))


## Makes the buildings of one cell of the map known to the field, once: where
## they stand, how high, and where one can look through their walls.
func _know_cell(generator: ProceduralMapGenerator, cell: Vector2i) -> void:
	if _known_cells.has(cell):
		return
	_known_cells[cell] = true
	var plan: ProceduralCellPlan = generator.plan_cell(cell)
	if plan == null:
		return
	var busan: BusanMapGenerator = generator as BusanMapGenerator
	var korean: bool = StyleAModels.environment_is_pilot() and not GroundHeight.is_flat()
	var busan_tuning: BusanPresentationSettings = BusanPresentationSettings.load_or_default() if busan != null else null
	var module: float = _field.module_m()
	for building: ProceduralBuilding in plan.buildings:
		var definition: MapBuildingDefinition = building.definition
		if definition == null or _field.has_building(definition.building_id):
			continue
		var floor_y: float = GroundHeight.at(Vector3((float(definition.origin_tile.x) + 0.5) * module, 0.0, (float(definition.origin_tile.y) + 0.5) * module))
		var top_y: float = floor_y + BuildingDecorLayout.ROOF_EAVE_M + ROOF_ALLOWANCE_M
		if busan != null:
			floor_y = busan.tile_height_m(definition.origin_tile)
			top_y = floor_y + BuildingDecorLayout.ROOF_EAVE_M + ROOF_ALLOWANCE_M + float(BusanTerrainGeometry.shell_storeys(busan.levels_of(building), busan_tuning)) * busan_tuning.storey_height_m
		var profile: String = BuildingDecorLayout.profile_of(definition, building.archetype_id)
		if korean:
			var look: BusanBuildingLook = BusanBuildingLook.of(definition.building_type, definition.building_id, BusanBuildingLook.block_of(definition.origin_tile))
			if look != null and not look.facade_profile.is_empty():
				profile = look.facade_profile
		# The glass of a shop front first: no wall is drawn behind it.
		var front: Array[Vector3i] = BusanKitCell.glass_front_edges(busan, cell, building) if korean else ([] as Array[Vector3i])
		_field.add_glazed(BuildingDecorLayout.slots_of_edges(front), VisionField.GLAZED_FRONT)
		_field.add_building(definition, floor_y, top_y, BuildingDecorLayout.window_slots(definition, profile, building.extra_doors, front))


## The hand-made buildings of the starter map, once their door stands (the map may not have them).
func _know_starter() -> void:
	if _starter == null or _starter_known.size() == _starter.buildings.size() or _structures.structure_count() == _starter_checked_count:
		return
	_starter_checked_count = _structures.structure_count()
	for definition: MapBuildingDefinition in _starter.buildings:
		if _starter_known.has(definition.building_id):
			continue
		var door: Dictionary = MapBuildingPlan.door_piece(definition)
		var slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, door[MapBuildingPlan.KEY_TILE], door[MapBuildingPlan.KEY_ROTATION])
		var entry: Dictionary = _structures.get_structure(_structures.structure_id_at(slot))
		if entry.get(ClientStructureState.KEY_DEFINITION_ID) != definition.door_definition_id:
			continue
		_starter_known[definition.building_id] = true
		var module: float = _field.module_m()
		var floor_y: float = GroundHeight.at(Vector3((float(definition.origin_tile.x) + 0.5) * module, 0.0, (float(definition.origin_tile.y) + 0.5) * module))
		_field.add_building(definition, floor_y, floor_y + BuildingDecorLayout.ROOF_EAVE_M + ROOF_ALLOWANCE_M)
