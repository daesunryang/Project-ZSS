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
const DOOR_HINGE_M: float = -0.37
## Batch bounds allow frustum and shadow culling in dense towns.
const BATCH_TILES: int = 32
const LABEL_NAME: String = "ProgressLabel"
## Batches of the parts StructureDressing draws a structure as.
const DRESSING_KEY: String = "dressing|"
## The wall of the buildings of the map. Where the cladding outside it has a
## window the same piece is drawn with a material that opens a window in it
## (docs/11 §2.22, RealPilotEnv.opening_material). Those walls are batched
## over WINDOW_BATCH_REGIONS x WINDOW_BATCH_REGIONS regions (1: a batch a
## region; more regions a batch are fewer draw calls and more triangles drawn
## out of view, which measured slower: notes/vision-los.md).
const WALL_DEFINITION_ID: String = "dev_wall"
const WINDOW_BATCH_NAME: String = "dev_wall_window"
const WINDOW_BATCH_REGIONS: int = 1

## What is drawn of the structures of one region.
class RegionLook:
	extends RefCounted
	## Ids of the mirror's structures of the region.
	var ids: Dictionary[String, bool] = {}
	var batches: Dictionary[String, MultiMeshInstance3D] = {}
	## Ids that were given a pose or a door node at the last rebuild.
	var drawn: PackedStringArray = []
	var storage: Array[Vector3] = []
	var unfinished: PackedStringArray = []
	var door_total: int = 0
	var dressed_total: int = 0
	## Where its walls with a window stand (drawn in the batch of several regions).
	var window_poses: Array[Transform3D] = []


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
## A row signal came since the mirror's last `changed`.
var _rows_seen: bool = false
var _storage_stale: bool = true
## Rebuilds since the start: of everything, and of single regions.
var full_rebuild_total: int = 0
var region_rebuild_total: int = 0
var _doors: Dictionary[String, Node3D] = {}
var _labels: Dictionary[String, Node3D] = {}
var _transforms: Dictionary[String, Transform3D] = {}
var _completed_storage: Dictionary[Vector3, bool] = {}
var _focus: Vector3 = Vector3.ZERO
## The mirror changed since the batches were built.
var _stale: bool = false
## Asked for every standing wall: what stands on its edge slot of the building
## grid (VisionField.GLAZED_NONE, GLAZED_WINDOW, GLAZED_FRONT); unset: plain walls.
var wall_look: Callable = Callable()
## The batches of the walls with a window, and those to make again.
var _window_batches: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var _window_dirty: Dictionary[Vector2i, bool] = {}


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
	_rebuild_window_batches()
	_storage_stale = true
	_update_labels()


## A structure was added or changed.
func _on_row(structure_id: String) -> void:
	_rows_seen = true
	_stale = true
	var region: Vector2i = _region_of_slot(_mirror.slot_of(structure_id))
	if _region_of_id.has(structure_id) and _region_of_id[structure_id] != region:
		_forget(structure_id)
	_region_of_id[structure_id] = region
	if not _regions.has(region):
		_regions[region] = RegionLook.new()
	_regions[region].ids[structure_id] = true
	_dirty[region] = true


func _on_removed(structure_id: String) -> void:
	_rows_seen = true
	_stale = true
	_forget(structure_id)


## Only the progress labels name the workers.
func _on_work_changed(_player_id: String, _structure_id: String, _working: bool, _reason: String) -> void:
	_rows_seen = true
	_stale = true


## The mirror's `changed`: with no row signal before it the mirror was
## replaced or emptied as a whole.
func _mark_stale() -> void:
	if not _rows_seen:
		_all_dirty = true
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
		total += look.window_poses.size()
		for key: String in look.batches:
			if not key.ends_with("|leaf") and not key.begins_with(DRESSING_KEY):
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


func completed_storage() -> Dictionary[Vector3, bool]:
	flush()
	if _storage_stale:
		_storage_stale = false
		_completed_storage.clear()
		for region: Vector2i in _regions:
			for home: Vector3 in _regions[region].storage:
				_completed_storage[home] = true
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
	for key: Vector2i in _window_batches:
		_window_dirty[key] = true
	_transforms.clear()
	_doors.clear()
	for structure_id: String in _mirror.structure_ids():
		var region: Vector2i = _region_of_slot(_mirror.slot_of(structure_id))
		_region_of_id[structure_id] = region
		if not _regions.has(region):
			_regions[region] = RegionLook.new()
		_regions[region].ids[structure_id] = true
	for region: Vector2i in _regions.keys():
		_rebuild_region(region, false)
	_rebuild_window_batches()
	_storage_stale = true
	_update_labels()


## Frees the nodes of a region and forgets the poses of its structures.
func _free_region(look: RegionLook) -> void:
	for batch: MultiMeshInstance3D in look.batches.values():
		batch.free()
	look.batches.clear()
	for structure_id: String in look.drawn:
		if _doors.has(structure_id):
			_doors[structure_id].free()
			_doors.erase(structure_id)
		_transforms.erase(structure_id)
	look.drawn.clear()
	look.storage.clear()
	look.unfinished.clear()
	look.door_total = 0
	look.dressed_total = 0


## The batch of walls with a window a region belongs to.
static func _window_batch_of(region: Vector2i) -> Vector2i:
	return Vector2i(floori(float(region.x) / float(WINDOW_BATCH_REGIONS)), floori(float(region.y) / float(WINDOW_BATCH_REGIONS)))


## Makes the batches of walls with a window again whose regions were rebuilt.
func _rebuild_window_batches() -> void:
	for key: Vector2i in _window_dirty:
		if _window_batches.has(key):
			_window_batches[key].free()
			_window_batches.erase(key)
		var poses: Array[Transform3D] = []
		for z: int in range(key.y * WINDOW_BATCH_REGIONS, (key.y + 1) * WINDOW_BATCH_REGIONS):
			for x: int in range(key.x * WINDOW_BATCH_REGIONS, (key.x + 1) * WINDOW_BATCH_REGIONS):
				var look: RegionLook = _regions.get(Vector2i(x, z), null)
				if look != null:
					poses.append_array(look.window_poses)
		if poses.is_empty():
			continue
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = BATCH_PREFIX + WINDOW_BATCH_NAME + ("" if key == Vector2i.ZERO else "_" + WorldCellGrid.id_of(key))
		batch.multimesh = StyleAModels.make_batch(StyleAModels.mesh_for(WALL_DEFINITION_ID), poses)
		batch.material_override = RealPilotEnv.opening_material()
		_root.add_child(batch)
		_window_batches[key] = batch
	_window_dirty.clear()


## Rebuilds the batches and door nodes of one region from the mirror.
func _rebuild_region(region: Vector2i, counted: bool = true) -> void:
	var look: RegionLook = _regions.get(region, null)
	if look == null:
		return
	if counted:
		region_rebuild_total += 1
	_free_region(look)
	if not look.window_poses.is_empty():
		look.window_poses.clear()
		_window_dirty[_window_batch_of(region)] = true
	if look.ids.is_empty():
		_regions.erase(region)
		return
	var region_id: String = "" if region == Vector2i.ZERO else "|" + WorldCellGrid.id_of(region)
	var ids_by_batch: Dictionary[String, PackedStringArray] = {}
	var dressing: Dictionary[String, Array] = {}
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
			look.storage.append(_grid.slot_home(slot))
		look.drawn.append(structure_id)
		if definition.is_door:
			look.door_total += 1
			if not complete or StyleAModels.mesh_for(definition.definition_id) == null or StyleAModels.mesh_for("door_leaf") == null:
				_make_door(structure_id, entry, definition)
				continue
		if complete and StructureDressing.is_available(definition.definition_id):
			# busan-phase0: a blocked door, a pile of furniture.
			look.dressed_total += 1
			_dress(structure_id, definition.definition_id, slot, region_id, dressing)
			continue
		if complete and wall_look.is_valid() and definition.definition_id == WALL_DEFINITION_ID and StyleAModels.environment_is_pilot() and StyleAModels.mesh_for(WALL_DEFINITION_ID) != null:
			var glazed: int = wall_look.call(slot)
			if glazed == VisionField.GLAZED_FRONT:
				# The glass of a shop front stands there (BusanKitCell): the wall is not drawn.
				_transforms[structure_id] = _body_transform(structure_id, definition, false)
				continue
			if glazed == VisionField.GLAZED_WINDOW:
				# (The pose a wall piece has in its batch, _make_batch.)
				var pose: Transform3D = _body_transform(structure_id, definition, false)
				pose.origin = GroundHeight.lifted(_grid.slot_anchor(slot))
				pose.basis = pose.basis.scaled_local(Vector3(_grid.module_m, 1.0, _grid.module_m) if definition.visual_size_m == Vector3.ZERO else _mesh_size(definition) / StyleAModels.mesh_for(WALL_DEFINITION_ID).get_aabb().size)
				_transforms[structure_id] = pose
				look.window_poses.append(pose)
				_window_dirty[_window_batch_of(region)] = true
				continue
		var key: String = "%s|%s%s" % [definition.definition_id, "solid" if complete else "blueprint", region_id]
		if not ids_by_batch.has(key):
			ids_by_batch[key] = PackedStringArray()
		ids_by_batch[key].append(structure_id)
	for key: String in ids_by_batch:
		var ids: PackedStringArray = ids_by_batch[key]
		ids.sort()
		_make_batch(look, key, ids)
	for key: String in dressing:
		var poses: Array[Transform3D] = []
		poses.assign(dressing[key])
		_add_batch(look, key, StructureDressing.mesh_for(key.get_slice("|", 1)), poses, null)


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


func _make_batch(look: RegionLook, key: String, ids: PackedStringArray) -> void:
	var first: Dictionary = _mirror.get_structure(ids[0])
	var definition: StructureDefinition = _catalog.get_definition(str(first[ClientStructureState.KEY_DEFINITION_ID]))
	var complete: bool = _is_complete(first)
	var mesh: Mesh = StyleAModels.mesh_for(definition.definition_id) if complete else null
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
	for structure_id: String in ids:
		var transform: Transform3D = _body_transform(structure_id, definition, false)
		if imported:
			transform.origin = GroundHeight.lifted(_grid.slot_anchor(_mirror.slot_of(structure_id)))
			transform.basis = transform.basis.scaled_local(model_scale)
		transforms.append(transform)
		if definition.is_door:
			var open: bool = bool(_mirror.get_structure(structure_id)[ClientStructureState.KEY_DOOR_OPEN])
			var hinge: Transform3D = Transform3D(Basis(Vector3.UP, -PI * 0.5 if open else 0.0), Vector3(DOOR_HINGE_M, 0.0, 0.0))
			_transforms[structure_id] = transform * hinge
			leaves.append(_transforms[structure_id])
		else:
			_transforms[structure_id] = transform
	_add_batch(look, key, mesh, transforms, null if imported else _material(complete))
	if not leaves.is_empty():
		_add_batch(look, key + "|leaf", StyleAModels.mesh_for("door_leaf"), leaves, null)


func _add_batch(look: RegionLook, key: String, mesh: Mesh, transforms: Array[Transform3D], material: Material) -> void:
	var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
	batch.name = BATCH_PREFIX + key.replace("|", "_")
	batch.multimesh = StyleAModels.make_batch(mesh, transforms)
	batch.material_override = material
	_root.add_child(batch)
	look.batches[key] = batch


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
	return Transform3D(Basis(Vector3.UP, yaw), GroundHeight.lifted(_grid.slot_anchor(slot)) + Vector3.UP * (size.y * 0.5))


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


func _is_complete(entry: Dictionary) -> bool:
	var state: String = str(entry.get(ClientStructureState.KEY_STATE, ""))
	return state == "completed" or state == "damaged"


func _update_labels() -> void:
	var max_distance_sq: float = _settings.structure_label_distance_m * _settings.structure_label_distance_m
	for structure_id: String in _labels.keys():
		var entry: Dictionary = _mirror.get_structure(structure_id)
		var position: Vector3 = _grid.slot_anchor(_mirror.slot_of(structure_id)) if not entry.is_empty() else Vector3.INF
		if entry.is_empty() or _is_complete(entry) or position.distance_squared_to(_focus) > max_distance_sq:
			_labels[structure_id].free()
			_labels.erase(structure_id)
	var unfinished: PackedStringArray = []
	for region: Vector2i in _regions:
		unfinished.append_array(_regions[region].unfinished)
	for structure_id: String in unfinished:
		var entry: Dictionary = _mirror.get_structure(structure_id)
		if entry.is_empty() or _is_complete(entry):
			continue
		var definition: StructureDefinition = _catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
		if definition == null:
			continue
		var position: Vector3 = _grid.slot_anchor(_mirror.slot_of(structure_id))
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
		(anchor.get_node(LABEL_NAME) as Label3D).text = "%s · %d%% · 작업자 %d명" % [StructurePresentationFormatter.material_text(entry[ClientStructureState.KEY_REQUIRED], entry[ClientStructureState.KEY_DELIVERED], _items), roundi(float(entry[ClientStructureState.KEY_PROGRESS]) * 100.0), _mirror.workers_of(structure_id).size()]
