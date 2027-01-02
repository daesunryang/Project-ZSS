class_name StructureVisuals
extends RefCounted
## Batched floors, walls, props, and completed door frames and leaves.
##
## The rebuild is put off until somebody looks (F-33: a town comes in as
## dozens of row messages a frame, and each used to rebuild every batch).
## The mirror's signals only mark what is stale; flush() rebuilds once.
## update_focus(), which the client calls every frame, and every reading
## function flush first.
##
## busan-phase0: only the regions (BATCH_TILES x BATCH_TILES tiles, the
## same squares the batches were already split by) whose structures were
## added, changed or removed are rebuilt. On the Busan map a client mirrors
## more than ten thousand structures around itself, they arrive a few dozen
## a message for a long time, and doors open and close all the time: each
## used to rebuild all of them (measured 400 ms a rebuild at 10 000). What
## is drawn is the same as a rebuild of everything gives. Everything is
## rebuilt when the mirror was replaced (join), when what is known of the
## mirror does not add up, and by mark_stale().

const BATCH_PREFIX: String = "StructureBatch_"
const DOOR_PREFIX: String = "StructureDoor_"
const LABEL_PREFIX: String = "StructureLabel_"
const BODY_NAME: String = "Body"
## The leaf model of each door piece and where it hangs in the frame, metres.
const LEAVES: Dictionary[String, Array] = {"dev_door": ["door_leaf", -0.37], "fence_gate": ["fence_gate_leaf", -0.4]}
## Pieces drawn with a model of another name: the bed of the houses.
const MODELS: Dictionary[String, String] = {"bed": "buildings/bed"}
## Where the soil of a garden bed is, over the ground it stands on: the crops
## are modelled from there (crops/<crop id>_<stage>, FarmRules.stage_of).
const SOIL_M: float = 0.24
## Batch bounds allow frustum and shadow culling in dense towns.
const BATCH_TILES: int = 32
const LABEL_NAME: String = "ProgressLabel"
## Batches of the parts StructureDressing draws a structure as.
const DRESSING_KEY: String = "dressing|"
## The wall of the buildings of the map. While what the local player sees
## is on (wall_look set, the photo-textured set: docs/11 §2.22) a wall whose
## cladding has a window is drawn with RealPilotEnv.wall_material(), the
## window opened in it (INSTANCE_CUSTOM.r 1, WINDOW_CUSTOM), in the batch of
## the walls with a window of its region (WINDOW_KIND). The other walls and
## the doors of the regions the cut area touches (set_cut_area: the building
## the local player stands in) are drawn with wall_material() and
## RealPilotEnv.cut_material(), which the cutaway cuts; elsewhere as before
## it (2026-12-06: those materials cost every pixel of them a pass of the
## fragment shader in the depth prepass, so they are used only where needed).
## Then the walls of a region cast their shadows from one batch of all of
## them with the material of the piece (SHADOW_KIND, shadows only): the
## shadows are as before, cost the shadow passes no more than before, and a
## batch of walls with a window adds no draw call there.
const WALL_DEFINITION_ID: String = "dev_wall"
const WINDOW_KIND: String = "window"
const SHADOW_KIND: String = "shadow"
const WINDOW_CUSTOM: Color = Color(1.0, 0.0, 0.0, 0.0)
const NO_WINDOW_CUSTOM: Color = Color(0.0, 0.0, 0.0, 0.0)

## What is drawn of the structures of one region.
class RegionLook:
	extends RefCounted
	## Ids of the mirror's structures of the region, each with what its look
	## was made of when it last came (_look_of).
	var ids: Dictionary[String, int] = {}
	var batches: Dictionary[String, MultiMeshInstance3D] = {}
	## Ids that were given a pose or a door node at the last rebuild.
	var drawn: PackedStringArray = []
	## The completed storage boxes: where their container is -> how they stand.
	var storage: Dictionary[Vector3, Transform3D] = {}
	## The flames, smoke and light of the completed campfires, by id.
	var fires: Dictionary[String, CampfireView] = {}
	var unfinished: PackedStringArray = []
	var door_total: int = 0
	var dressed_total: int = 0
	## Keys of the batches drawn with another material while the region lies
	## in the cut area, and that material (null outside it).
	var cut_looks: Dictionary[String, Material] = {}
	var in_cut: bool = false


var _root: Node3D
var _mirror: ClientStructureState
var _catalog: StructureCatalog
var _items: ItemCatalog
var _grid: StructureGrid
var _settings: ClientPresentationSettings
var _regions: Dictionary[Vector2i, RegionLook] = {}
var _region_of_id: Dictionary[String, Vector2i] = {}
var _dirty: Dictionary[Vector2i, bool] = {}
var _all_dirty: bool = true
## The fires a pot stands on (show_pots).
var _pots: PackedStringArray = []
## A row signal came since the mirror's last `changed`.
var _rows_seen: bool = false
var _storage_stale: bool = true
## Rebuilds since the start: of everything, and of single regions.
var full_rebuild_total: int = 0
var region_rebuild_total: int = 0
var _doors: Dictionary[String, Node3D] = {}
var _labels: Dictionary[String, Node3D] = {}
## The standing pieces that lost health, and whether labels say how much
## (while the local player builds).
var _damaged: Dictionary[String, bool] = {}
## The water in the garden beds and rain barrels, as it was last told.
var _waters: Dictionary[String, int] = {}
var show_damage: bool = false:
	set(value):
		_stale = _stale or value != show_damage
		show_damage = value
var _transforms: Dictionary[String, Transform3D] = {}
var _completed_storage: Dictionary[Vector3, Transform3D] = {}
var _focus: Vector3 = Vector3.ZERO
## The mirror changed since the batches were built.
var _stale: bool = false
## Asked for every standing wall: what stands on its edge slot of the building
## grid (VisionField.GLAZED_NONE, GLAZED_WINDOW, GLAZED_FRONT); unset: plain
## walls and what the local player sees is off (as before it).
var wall_look: Callable = Callable()
## The walls (ids) that have a window opened in them.
var _windows: Dictionary[String, bool] = {}
## The building the local player stands in and the ring of its outer walls
## (world x, z), empty outside a building: set_cut_area().
var _cut_area: Rect2 = Rect2()


func _init(root: Node3D, mirror: ClientStructureState, catalog: StructureCatalog, items: ItemCatalog, grid: StructureGrid, settings: ClientPresentationSettings) -> void:
	_root = root
	_mirror = mirror
	_catalog = catalog
	_items = items
	_grid = grid
	_settings = settings
	# The signals only mark what is stale: all payloads of a frame become
	# one rebuild of the regions they touched.
	_mirror.structure_added.connect(_on_row)
	_mirror.structure_changed.connect(_on_row)
	_mirror.structure_removed.connect(_on_removed)
	_mirror.work_changed.connect(_on_work_changed)
	_mirror.changed.connect(_mark_stale)
	_rebuild()


## Rebuilds what the mirror changed since the batches were built.
func flush() -> void:
	if not _stale:
		return
	_stale = false
	if _all_dirty or _region_of_id.size() != _mirror.structure_count():
		_rebuild()
		return
	for region: Vector2i in _dirty:
		_rebuild_region(region)
	_dirty.clear()
	_storage_stale = true
	_update_labels()


## A structure was added or changed.
func _on_row(structure_id: String) -> void:
	_rows_seen = true
	_stale = true
	var region: Vector2i = _region_of_slot(_mirror.slot_of(structure_id))
	var entry: Dictionary = _mirror.get_structure(structure_id)
	_note_damage(structure_id, entry)
	_hear_water(structure_id, entry)
	if _regions.has(region) and _regions[region].fires.has(structure_id) and _is_complete(entry):
		# Only its wood changed: the fire grows or dies down, nothing is rebuilt.
		_regions[region].fires[structure_id].fuel = int(entry[ClientStructureState.KEY_FUEL])
		return
	if _region_of_id.has(structure_id) and _region_of_id[structure_id] != region:
		_forget(structure_id)
	_region_of_id[structure_id] = region
	if not _regions.has(region):
		_regions[region] = RegionLook.new()
	# A blow or a repair (several a second while zombies are at a door) changes
	# the health alone, which nobody sees: nothing is rebuilt.
	var look: int = _look_of(entry)
	if look != 0 and _regions[region].ids.get(structure_id, 0) == look:
		return
	_regions[region].ids[structure_id] = look
	_dirty[region] = true


## What the picture of a standing piece is made of, 0 for an unfinished one
## (its picture and label follow every change).
static func _look_of(entry: Dictionary) -> int:
	if not _is_complete(entry):
		return 0
	return [entry[ClientStructureState.KEY_DEFINITION_ID], entry[ClientStructureState.KEY_TILE], entry[ClientStructureState.KEY_ROTATION], entry[ClientStructureState.KEY_DOOR_OPEN], _crop_model(entry)].hash()


## The model of what grows in a bed, "" = nothing.
static func _crop_model(entry: Dictionary) -> String:
	var crop_id: String = str(entry.get(ClientStructureState.KEY_CROP, ""))
	return "crops/%s_%d" % [crop_id, FarmRules.stage_of(int(entry[ClientStructureState.KEY_GROWTH]))] if not crop_id.is_empty() else ""


func _note_damage(structure_id: String, entry: Dictionary) -> void:
	if str(entry.get(ClientStructureState.KEY_STATE, "")) == "damaged":
		_damaged[structure_id] = true
	else:
		_damaged.erase(structure_id)


## Soil only gets wetter when somebody waters it, and a barrel only gets emptier
## when somebody draws water.
func _hear_water(structure_id: String, entry: Dictionary) -> void:
	if not entry.has(ClientStructureState.KEY_WATER):
		return
	var water: int = int(entry[ClientStructureState.KEY_WATER])
	var was: int = _waters.get(structure_id, water)
	_waters[structure_id] = water
	var is_bed: bool = _catalog.get_definition(str(entry[ClientStructureState.KEY_DEFINITION_ID])).grows_crops
	if water > was if is_bed else water < was:
		_root.add_child(GardenSound.new(_stand_at(structure_id), GardenSound.POURS if is_bed else GardenSound.DRAWS))


func _on_removed(structure_id: String) -> void:
	_rows_seen = true
	_stale = true
	_damaged.erase(structure_id)
	_waters.erase(structure_id)
	_forget(structure_id)


func _is_cooked_at(structure_id: String) -> bool:
	return not _mirror.workers_of(structure_id).is_empty() or _pots.has(structure_id)


## The fires on which somebody's pot stands (F-8); they are heard like those
## with a cook.
func show_pots(structure_ids: PackedStringArray) -> void:
	if structure_ids == _pots:
		return
	_pots = structure_ids
	for look: RegionLook in _regions.values():
		for structure_id: String in look.fires:
			look.fires[structure_id].cooking = _is_cooked_at(structure_id)


## Only the progress labels name the workers; a fire is heard with its cooks.
func _on_work_changed(_player_id: String, structure_id: String, _working: bool, _reason: String) -> void:
	_rows_seen = true
	_stale = true
	var look: RegionLook = _regions.get(_region_of_id.get(structure_id, Vector2i.ZERO), null)
	if look != null and look.fires.has(structure_id):
		look.fires[structure_id].cooking = _is_cooked_at(structure_id)


## The mirror's `changed`: with no row signal before it the mirror was
## replaced or emptied as a whole.
func _mark_stale() -> void:
	if not _rows_seen:
		_all_dirty = true
		_waters.clear()
	_rows_seen = false
	_stale = true


## busan-phase0: the ground the structures stand on changed its heights.
func mark_stale() -> void:
	_all_dirty = true
	_stale = true


func _forget(structure_id: String) -> void:
	if not _region_of_id.has(structure_id):
		return
	var region: Vector2i = _region_of_id[structure_id]
	_region_of_id.erase(structure_id)
	if _regions.has(region):
		_regions[region].ids.erase(structure_id)
	_dirty[region] = true


static func _region_of_slot(slot: Vector3i) -> Vector2i:
	return Vector2i(floori(float(slot.x) / BATCH_TILES), floori(float(slot.y) / BATCH_TILES))


func visual_of(structure_id: String) -> Node3D:
	flush()
	return _doors.get(structure_id, _labels.get(structure_id, null))


func label_of(structure_id: String) -> Label3D:
	flush()
	var anchor: Node3D = _labels.get(structure_id, null)
	return anchor.get_node(LABEL_NAME) as Label3D if anchor != null else null


func transform_of(structure_id: String) -> Transform3D:
	flush()
	return _transforms.get(structure_id, Transform3D())


func has_visual(structure_id: String) -> bool:
	flush()
	return _transforms.has(structure_id)


func count() -> int:
	flush()
	return _transforms.size()


func batch_instance_count() -> int:
	flush()
	var total: int = 0
	for region: Vector2i in _regions:
		var look: RegionLook = _regions[region]
		total += look.dressed_total
		for key: String in look.batches:
			if not key.ends_with("|leaf") and not key.begins_with(DRESSING_KEY) and key.get_slice("|", 1) != SHADOW_KIND:
				total += look.batches[key].multimesh.instance_count
	return total


## Completed structures drawn by StructureDressing (they are part of
## batch_instance_count(): one logical structure each).
func dressed_count() -> int:
	flush()
	var total: int = 0
	for region: Vector2i in _regions:
		total += _regions[region].dressed_total
	return total


func door_count() -> int:
	flush()
	var total: int = 0
	for region: Vector2i in _regions:
		total += _regions[region].door_total
	return total


## The completed storage boxes: where their container is -> how the model stands.
func completed_storage() -> Dictionary[Vector3, Transform3D]:
	flush()
	if _storage_stale:
		_storage_stale = false
		_completed_storage.clear()
		for region: Vector2i in _regions:
			_completed_storage.merge(_regions[region].storage)
	return _completed_storage


## Visible upper surface of a completed floor at a world position.
func floor_height_at(at: Vector3) -> float:
	var tile: Vector2i = _grid.tile_of(at)
	var structure_id: String = _mirror.structure_id_at(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE))
	var entry: Dictionary = _mirror.get_structure(structure_id)
	if str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")) != "dev_floor" or not _is_complete(entry):
		return 0.0
	var mesh: Mesh = StyleAModels.mesh_for("dev_floor")
	return mesh.get_aabb().end.y if mesh != null else _settings.structure_floor_height_m


## The finished floor under a piece: the higher one of a piece of two tiles.
func floor_height_under(slots: Array[Vector3i]) -> float:
	return maxf(floor_height_at(_grid.slot_anchor(slots[0])), floor_height_at(_grid.slot_anchor(slots[-1])))


## The model of a piece, null when it has none.
static func model_of(definition_id: String) -> Mesh:
	return StyleAModels.mesh_for(MODELS.get(definition_id, definition_id))


static func _leaf_of(definition_id: String) -> Mesh:
	return StyleAModels.mesh_for(LEAVES[definition_id][0]) if LEAVES.has(definition_id) else null


func label_count() -> int:
	flush()
	return _labels.size()


func update_focus(focus: Vector3) -> void:
	flush()
	if focus.distance_squared_to(_focus) < 0.0625:
		return
	_focus = focus
	_update_labels()


## Rebuilds everything from the whole mirror.
func _rebuild() -> void:
	full_rebuild_total += 1
	for region: Vector2i in _regions:
		_free_region(_regions[region])
	_regions.clear()
	_region_of_id.clear()
	_dirty.clear()
	_all_dirty = false
	_transforms.clear()
	_doors.clear()
	_damaged.clear()
	for structure_id: String in _mirror.structure_ids():
		_note_damage(structure_id, _mirror.get_structure(structure_id))
		var region: Vector2i = _region_of_slot(_mirror.slot_of(structure_id))
		_region_of_id[structure_id] = region
		if not _regions.has(region):
			_regions[region] = RegionLook.new()
		_regions[region].ids[structure_id] = _look_of(_mirror.get_structure(structure_id))
	for region: Vector2i in _regions.keys():
		_rebuild_region(region, false)
	_storage_stale = true
	_update_labels()


## Frees the nodes of a region and forgets the poses of its structures.
func _free_region(look: RegionLook) -> void:
	for batch: MultiMeshInstance3D in look.batches.values():
		batch.free()
	look.batches.clear()
	look.cut_looks.clear()
	for fire: CampfireView in look.fires.values():
		fire.free()
	look.fires.clear()
	for structure_id: String in look.drawn:
		if _doors.has(structure_id):
			_doors[structure_id].free()
			_doors.erase(structure_id)
		_transforms.erase(structure_id)
		_windows.erase(structure_id)
	look.drawn.clear()
	look.storage.clear()
	look.unfinished.clear()
	look.door_total = 0
	look.dressed_total = 0


## Whether a wall is drawn with a window opened in it (WINDOW_CUSTOM).
func has_window(structure_id: String) -> bool:
	flush()
	return _windows.has(structure_id)


## Whether what the local player sees is on for the structures (docs/11 §2.22).
func _vision_on() -> bool:
	return wall_look.is_valid() and StyleAModels.environment_is_pilot()


## While the local player stands inside a building (VisionPresenter
## cut_area_changed): the building and the ring of its outer walls in world
## metres (x, z); empty outside a building. The walls and doors of the
## regions it touches are drawn with the materials the cutaway cuts, those
## of the others as before it. Only materials change: nothing is rebuilt.
func set_cut_area(area: Rect2) -> void:
	if area == _cut_area:
		return
	_cut_area = area
	for region: Vector2i in _regions:
		var look: RegionLook = _regions[region]
		var inside: bool = in_cut_area(region)
		if inside == look.in_cut:
			continue
		look.in_cut = inside
		for key: String in look.cut_looks:
			look.batches[key].material_override = look.cut_looks[key] if inside else null


## Whether the cut area (set_cut_area) touches a region of the batches.
func in_cut_area(region: Vector2i) -> bool:
	if not _cut_area.has_area():
		return false
	var side: float = float(BATCH_TILES) * _grid.module_m
	return Rect2(Vector2(region) * side, Vector2(side, side)).intersects(_cut_area)


## Rebuilds the batches and door nodes of one region from the mirror.
func _rebuild_region(region: Vector2i, counted: bool = true) -> void:
	var look: RegionLook = _regions.get(region, null)
	if look == null:
		return
	if counted:
		region_rebuild_total += 1
	_free_region(look)
	if look.ids.is_empty():
		_regions.erase(region)
		return
	look.in_cut = in_cut_area(region)
	var region_id: String = "" if region == Vector2i.ZERO else "|" + WorldCellGrid.id_of(region)
	var ids_by_batch: Dictionary[String, PackedStringArray] = {}
	var dressing: Dictionary[String, Array] = {}
	var crops: Dictionary[String, Array] = {}
	for structure_id: String in look.ids:
		var entry: Dictionary = _mirror.get_structure(structure_id)
		var definition: StructureDefinition = _catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
		if definition == null:
			continue
		var complete: bool = _is_complete(entry)
		if not complete:
			look.unfinished.append(structure_id)
		var slot: Vector3i = _mirror.slot_of(structure_id)
		if complete and not definition.container_definition_id.is_empty():
			look.storage[_grid.slot_home(slot)] = Transform3D(Basis(Vector3.UP, furniture_yaw(int(entry[ClientStructureState.KEY_ROTATION]))), _stand_at(structure_id))
		if complete and definition.definition_id == CampfireView.DEFINITION_ID:
			var fire: CampfireView = CampfireView.new(Vector2i(slot.x, slot.y), int(entry[ClientStructureState.KEY_FUEL]))
			fire.position = GroundHeight.lifted(_grid.slot_anchor(slot))
			fire.cooking = _is_cooked_at(structure_id)
			_root.add_child(fire)
			look.fires[structure_id] = fire
		look.drawn.append(structure_id)
		var crop: String = _crop_model(entry) if complete else ""
		if not crop.is_empty() and StyleAModels.mesh_for(crop) != null:
			if not crops.has(crop):
				crops[crop] = []
			crops[crop].append(Transform3D(Basis(Vector3.UP, furniture_yaw(int(entry[ClientStructureState.KEY_ROTATION]))), _stand_at(structure_id) + Vector3.UP * SOIL_M))
		if definition.is_door:
			look.door_total += 1
			if not complete or model_of(definition.definition_id) == null or _leaf_of(definition.definition_id) == null:
				_make_door(structure_id, entry, definition)
				continue
		if complete and StructureDressing.is_available(definition.definition_id):
			# busan-phase0: a blocked door, a pile of furniture.
			look.dressed_total += 1
			_dress(structure_id, definition.definition_id, slot, region_id, dressing)
			continue
		if complete and definition.definition_id == WALL_DEFINITION_ID and _vision_on() and StyleAModels.mesh_for(WALL_DEFINITION_ID) != null:
			var glazed: int = wall_look.call(slot)
			if glazed == VisionField.GLAZED_FRONT:
				# The glass of a shop front stands there (BusanKitCell): the wall is not drawn.
				_transforms[structure_id] = _body_transform(structure_id, definition, false)
				continue
			if glazed == VisionField.GLAZED_WINDOW:
				_windows[structure_id] = true
		var kind: String = WINDOW_KIND if _windows.has(structure_id) else ("solid" if complete else "blueprint")
		var key: String = "%s|%s%s" % [definition.definition_id, kind, region_id]
		if not ids_by_batch.has(key):
			ids_by_batch[key] = PackedStringArray()
		ids_by_batch[key].append(structure_id)
	var shadows: Array[Transform3D] = []
	for key: String in ids_by_batch:
		var ids: PackedStringArray = ids_by_batch[key]
		ids.sort()
		_make_batch(look, key, ids, shadows)
	if not shadows.is_empty():
		var key: String = "%s|%s%s" % [WALL_DEFINITION_ID, SHADOW_KIND, region_id]
		_add_batch(look, key, StyleAModels.mesh_for(WALL_DEFINITION_ID), shadows, null)
		look.batches[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for key: String in dressing:
		var poses: Array[Transform3D] = []
		poses.assign(dressing[key])
		_add_batch(look, key, StructureDressing.mesh_for(key.get_slice("|", 1)), poses, null)
	for crop: String in crops:
		var poses: Array[Transform3D] = []
		poses.assign(crops[crop])
		# (A part of its bed, like the leaf of a door: batch_instance_count.)
		_add_batch(look, crop.replace("/", "|") + region_id + "|leaf", StyleAModels.mesh_for(crop), poses, null)


## Adds the parts of one dressed structure to the batches of their models.
func _dress(structure_id: String, definition_id: String, slot: Vector3i, region_id: String, dressing: Dictionary[String, Array]) -> void:
	var yaw: float = PI * 0.5 if slot.z == StructureGrid.Layer.EDGE_LOW_X else 0.0
	var frame: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(_grid.module_m, 1.0, _grid.module_m)), GroundHeight.lifted(_grid.slot_anchor(slot)))
	_transforms[structure_id] = frame
	for part: Dictionary in StructureDressing.parts_of(definition_id, StructureDressing.variant_of(slot)):
		var key: String = "%s%s%s" % [DRESSING_KEY, part[StructureDressing.KEY_ASSET], region_id]
		if not dressing.has(key):
			dressing[key] = []
		dressing[key].append(frame * (part[StructureDressing.KEY_POSE] as Transform3D))


## `shadows`: where the walls drawn with the materials of what the local
## player sees stand (they cast their shadows from the batch of SHADOW_KIND).
func _make_batch(look: RegionLook, key: String, ids: PackedStringArray, shadows: Array[Transform3D]) -> void:
	var first: Dictionary = _mirror.get_structure(ids[0])
	var definition: StructureDefinition = _catalog.get_definition(str(first[ClientStructureState.KEY_DEFINITION_ID]))
	var complete: bool = _is_complete(first)
	var mesh: Mesh = model_of(definition.definition_id) if complete else null
	var imported: bool = mesh != null
	if not imported:
		var box: BoxMesh = BoxMesh.new()
		box.size = _mesh_size(definition)
		mesh = box
	var target_size: Vector3 = _mesh_size(definition)
	var model_scale: Vector3 = Vector3.ONE
	if imported:
		if definition.visual_size_m == Vector3.ZERO:
			model_scale = Vector3(_grid.module_m, 1.0, _grid.module_m)
		else:
			model_scale = target_size / mesh.get_aabb().size
	var transforms: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	# What the local player sees (docs/11 §2.22): walls with a window opened
	# in them, and in the cut area walls and doors the cutaway cuts.
	var vision: bool = imported and _vision_on() and definition.is_edge()
	var wall: bool = vision and definition.definition_id == WALL_DEFINITION_ID
	var window: bool = wall and _windows.has(ids[0])
	var customs: PackedColorArray = PackedColorArray()
	if wall:
		customs.resize(ids.size())
		customs.fill(WINDOW_CUSTOM if window else NO_WINDOW_CUSTOM)
	for structure_id: String in ids:
		var transform: Transform3D = _body_transform(structure_id, definition, false)
		if imported:
			transform.origin = _stand_at(structure_id)
			transform.basis = transform.basis.scaled_local(model_scale)
		transforms.append(transform)
		if definition.is_door:
			var open: bool = bool(_mirror.get_structure(structure_id)[ClientStructureState.KEY_DOOR_OPEN])
			var hinge: Transform3D = Transform3D(Basis(Vector3.UP, -PI * 0.5 if open else 0.0), Vector3(LEAVES[definition.definition_id][1], 0.0, 0.0))
			_transforms[structure_id] = transform * hinge
			leaves.append(_transforms[structure_id])
		else:
			_transforms[structure_id] = transform
	var material: Material = null if imported else _material(complete)
	var cut: Material = null
	if vision:
		cut = RealPilotEnv.override_for(mesh, RealPilotEnv.wall_material() if wall else RealPilotEnv.cut_material())
		if window:
			# Wherever it stands: the window is looked through from outside too.
			material = cut
			cut = null
	_add_batch(look, key, mesh, transforms, material, customs, cut)
	if wall:
		look.batches[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadows.append_array(transforms)
	if not leaves.is_empty():
		var leaf: Mesh = _leaf_of(definition.definition_id)
		_add_batch(look, key + "|leaf", leaf, leaves, null, PackedColorArray(), RealPilotEnv.override_for(leaf, RealPilotEnv.cut_material()) if vision else null)


## `cut`: the material of the batch while its region lies in the cut area
## (null: always `material`); `material` is then null, the mesh's own.
func _add_batch(look: RegionLook, key: String, mesh: Mesh, transforms: Array[Transform3D], material: Material,
		customs: PackedColorArray = PackedColorArray(), cut: Material = null) -> void:
	var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
	batch.name = BATCH_PREFIX + key.replace("|", "_")
	batch.multimesh = StyleAModels.make_batch(mesh, transforms, PackedColorArray(), customs)
	batch.material_override = cut if cut != null and look.in_cut else material
	_root.add_child(batch)
	look.batches[key] = batch
	if cut != null:
		look.cut_looks[key] = cut


func _make_door(structure_id: String, entry: Dictionary, definition: StructureDefinition) -> void:
	var node: Node3D = Node3D.new()
	node.name = DOOR_PREFIX + structure_id
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = BODY_NAME
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = _mesh_size(definition)
	body.mesh = mesh
	body.material_override = _material(_is_complete(entry))
	var transform: Transform3D = _body_transform(structure_id, definition, bool(entry[ClientStructureState.KEY_DOOR_OPEN]))
	body.transform = transform
	node.add_child(body)
	_root.add_child(node)
	_doors[structure_id] = node
	_transforms[structure_id] = transform


func _body_transform(structure_id: String, definition: StructureDefinition, door_open: bool) -> Transform3D:
	var slot: Vector3i = _mirror.slot_of(structure_id)
	var size: Vector3 = _mesh_size(definition)
	var yaw: float = PI * 0.5 if slot.z == StructureGrid.Layer.EDGE_LOW_X else 0.0
	if definition.is_door and door_open:
		yaw += PI * 0.5
	if slot.z == StructureGrid.Layer.FURNITURE:
		yaw = furniture_yaw(int(_mirror.get_structure(structure_id)[ClientStructureState.KEY_ROTATION]))
	return Transform3D(Basis(Vector3.UP, yaw), _stand_at(structure_id) + Vector3.UP * (size.y * 0.5))


## Furniture faces +Z; each rotation step turns it a quarter clockwise.
static func furniture_yaw(rotation: int) -> float:
	return -PI * 0.5 * rotation


## Where a piece stands: on the ground, furniture also on the finished floor of
## its tile.
func _stand_at(structure_id: String) -> Vector3:
	var slots: Array[Vector3i] = _mirror.slots_of(structure_id)
	return GroundHeight.lifted(_mirror.anchor_of(structure_id, _grid)) + Vector3.UP * (floor_height_under(slots) if slots[0].z == StructureGrid.Layer.FURNITURE else 0.0)


func _mesh_size(definition: StructureDefinition) -> Vector3:
	if definition.visual_size_m != Vector3.ZERO:
		return definition.visual_size_m
	if definition.placement == StructureDefinition.Placement.TILE:
		return Vector3(_grid.module_m * _settings.structure_floor_scale, _settings.structure_floor_height_m, _grid.module_m * _settings.structure_floor_scale)
	return Vector3(_grid.module_m * _settings.structure_edge_scale, _settings.structure_wall_height_m, _settings.structure_door_thickness_m if definition.is_door else _settings.structure_wall_thickness_m)


func _material(complete: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = _settings.structure_completed_color if complete else _settings.structure_blueprint_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if material.albedo_color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	return material


static func _is_complete(entry: Dictionary) -> bool:
	var state: String = str(entry.get(ClientStructureState.KEY_STATE, ""))
	return state == "completed" or state == "damaged"


## Unfinished pieces say how far they are, damaged ones what is left of them.
func _is_labelled(structure_id: String, entry: Dictionary) -> bool:
	return not entry.is_empty() and (show_damage if _damaged.has(structure_id) else not _is_complete(entry))


func _update_labels() -> void:
	var max_distance_sq: float = _settings.structure_label_distance_m * _settings.structure_label_distance_m
	for structure_id: String in _labels.keys():
		var entry: Dictionary = _mirror.get_structure(structure_id)
		var position: Vector3 = _mirror.anchor_of(structure_id, _grid) if not entry.is_empty() else Vector3.INF
		if not _is_labelled(structure_id, entry) or position.distance_squared_to(_focus) > max_distance_sq:
			_labels[structure_id].free()
			_labels.erase(structure_id)
	var labelled: PackedStringArray = PackedStringArray(_damaged.keys())
	for region: Vector2i in _regions:
		labelled.append_array(_regions[region].unfinished)
	for structure_id: String in labelled:
		var entry: Dictionary = _mirror.get_structure(structure_id)
		if not _is_labelled(structure_id, entry):
			continue
		var definition: StructureDefinition = _catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
		if definition == null:
			continue
		var position: Vector3 = _mirror.anchor_of(structure_id, _grid)
		if position.distance_squared_to(_focus) > max_distance_sq:
			continue
		var anchor: Node3D = _labels.get(structure_id, null)
		if anchor == null:
			anchor = Node3D.new()
			anchor.name = LABEL_PREFIX + structure_id
			var label: Label3D = Label3D.new()
			label.name = LABEL_NAME
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.pixel_size = _settings.structure_label_pixel_size
			label.font_size = _settings.structure_label_font_size
			label.modulate = _settings.structure_label_color
			anchor.add_child(label)
			_root.add_child(anchor)
			_labels[structure_id] = anchor
		anchor.position = GroundHeight.lifted(position)
		(anchor.get_node(LABEL_NAME) as Label3D).position.y = _mesh_size(definition).y + _settings.structure_label_margin_m
		(anchor.get_node(LABEL_NAME) as Label3D).text = StructurePresentationFormatter.damage_label(entry[ClientStructureState.KEY_HEALTH_FRACTION]) if _damaged.has(structure_id) else "%s · %d%% · 작업자 %d명" % [StructurePresentationFormatter.material_text(entry[ClientStructureState.KEY_REQUIRED], entry[ClientStructureState.KEY_DELIVERED], _items), roundi(float(entry[ClientStructureState.KEY_PROGRESS]) * 100.0), _mirror.workers_of(structure_id).size()]
