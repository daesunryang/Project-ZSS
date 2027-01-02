class_name ContainerMarkers
extends RefCounted
## Batched container bodies grouped by definition and searched appearance.

const UNSEARCHED_BATCH_NODE: String = "UnsearchedContainerBodies"
const SEARCHED_BATCH_NODE: String = "SearchedContainerBodies"
const MARKER_PREFIX: String = "Container_"
const LABEL_NODE: String = "Label"
## The lock on the front of a locked box (F-4): its model is made in the place it
## has on the box. What is heard when a lock closes and opens: CC0 (CREDITS.md),
## loudness and reach PROVISIONAL (docs/15 §64).
const PADLOCK_ASSET: String = "padlock"
const LOCK_SOUNDS: Array[AudioStream] = [preload("res://assets/audio/padlock/lock_1.ogg"), preload("res://assets/audio/padlock/lock_2.ogg")]
const UNLOCK_SOUNDS: Array[AudioStream] = [preload("res://assets/audio/padlock/unlock_1.ogg"), preload("res://assets/audio/padlock/unlock_2.ogg")]
const LOCK_HEIGHT_M: float = 0.4
const LOCK_SOUND_UNIT_M: float = 2.5
const LOCK_SOUND_REACH_M: float = 15.0

var _root: Node3D
var _catalog: ContainerCatalog
var _settings: ClientPresentationSettings
var _batches: Dictionary[String, MultiMeshInstance3D] = {}
var _heights: Dictionary[String, float] = {}
var _entries: Dictionary[String, Dictionary] = {}
var _transforms: Dictionary[String, Transform3D] = {}
var _labels: Dictionary[String, Node3D] = {}
var _focus: Vector3 = Vector3.ZERO
## (from, to) -> bool: true when a wall stands between two places. Set by
## the client view. On the Busan map (the only map with heights) a
## container behind a wall has no label: a label turns to the camera, so
## its end came through the wall of a house and hung there as one or two
## letters (busan-phase0, docs/11 §18). Not used on the procedural map.
var sight_blocked: Callable = Callable()
var _mesh: BoxMesh = BoxMesh.new()


func _init(root: Node3D, catalog: ContainerCatalog, settings: ClientPresentationSettings) -> void:
	_root = root
	_catalog = catalog
	_settings = settings
	_mesh.size = Vector3.ONE * settings.container_marker_size_m


## `built_storage`: StructureVisuals.completed_storage(). A lock is heard only when
## a container that was here before changed.
func sync(containers: Dictionary, focus: Vector3 = Vector3.ZERO, built_storage: Dictionary[Vector3, Transform3D] = {}) -> void:
	_focus = focus
	var before: Dictionary[String, Dictionary] = _entries
	_entries = {}
	var padlocks: Array[Transform3D] = []
	_transforms.clear()
	_heights.clear()
	for batch: MultiMeshInstance3D in _batches.values():
		batch.free()
	_batches.clear()
	var ids_by_kind: Dictionary[String, PackedStringArray] = {}
	for container_id: Variant in containers:
		if typeof(container_id) != TYPE_STRING or not _is_drawable(containers[container_id]):
			continue
		var entry: Dictionary = (containers[container_id] as Dictionary).duplicate()
		_entries[container_id] = entry
		var position: Vector3 = entry[ClientContainerState.KEY_POSITION]
		var definition_id: String = str(entry[ClientContainerState.KEY_DEFINITION_ID])
		# The logical marker remains at its established anchor for HUD/tests.
		_transforms[container_id] = StyleAModels.body_transform(_mesh, position)
		_heights[container_id] = _settings.container_marker_size_m
		var locked: bool = entry.get(ClientContainerState.KEY_LOCKED, false) == true
		if before.has(container_id) and locked != (before[container_id].get(ClientContainerState.KEY_LOCKED, false) == true):
			_root.add_child(PlayedOnce.new(GroundHeight.lifted(position) + Vector3.UP * LOCK_HEIGHT_M, LOCK_SOUNDS if locked else UNLOCK_SOUNDS, LOCK_SOUND_UNIT_M, LOCK_SOUND_REACH_M))
		if locked and built_storage.has(position):
			padlocks.append(built_storage[position])
		if definition_id == "dev_storage_box_container" and built_storage.has(position):
			continue
		var searched: bool = entry.get(ClientContainerState.KEY_SEARCHED, false) == true
		var key: String = "%s|%s" % [definition_id, str(searched)]
		if not ids_by_kind.has(key):
			ids_by_kind[key] = PackedStringArray()
		ids_by_kind[key].append(container_id)
	for key: String in ids_by_kind:
		var ids: PackedStringArray = ids_by_kind[key]
		ids.sort()
		var definition: String = key.get_slice("|", 0)
		var searched: bool = key.ends_with("|true")
		var imported: Mesh = StyleAModels.mesh_for(definition)
		var mesh: Mesh = imported if imported != null else _mesh
		var poses: Array[Transform3D] = []
		for container_id: String in ids:
			poses.append(StyleAModels.body_transform(mesh, GroundHeight.lifted(_entries[container_id][ClientContainerState.KEY_POSITION])))
			_heights[container_id] = mesh.get_aabb().size.y
		var material: StandardMaterial3D = null
		if imported == null:
			material = StandardMaterial3D.new()
			material.albedo_color = _settings.container_searched_marker_color if searched else _settings.container_marker_color
		elif searched and imported.surface_get_material(0) is StandardMaterial3D:
			material = (imported.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
			material.albedo_color = material.albedo_color.darkened(0.28)
		var tints: PackedColorArray = []
		if searched and imported != null and material == null:
			# Step 2 pilot pieces share one material: darken through the instance colour.
			tints.resize(poses.size())
			tints.fill(Color.WHITE.darkened(0.28))
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = (SEARCHED_BATCH_NODE if searched else UNSEARCHED_BATCH_NODE) + "_" + definition
		batch.multimesh = StyleAModels.make_batch(mesh, poses, tints)
		batch.material_override = material
		_root.add_child(batch)
		_batches[key] = batch
	if not padlocks.is_empty():
		var hung: MultiMeshInstance3D = MultiMeshInstance3D.new()
		hung.name = "Padlocks"
		hung.multimesh = StyleAModels.make_batch(StyleAModels.mesh_for(PADLOCK_ASSET), padlocks)
		_root.add_child(hung)
		_batches[PADLOCK_ASSET] = hung
	_update_labels()


func update_focus(focus: Vector3) -> void:
	if focus.distance_squared_to(_focus) < 0.0625:
		return
	_focus = focus
	_update_labels()


func marker_count() -> int:
	return _entries.size()


func body_instance_count() -> int:
	var total: int = 0
	for batch: MultiMeshInstance3D in _batches.values():
		total += batch.multimesh.instance_count
	return total


func label_count() -> int:
	return _labels.size()


func has_marker(container_id: String) -> bool:
	return _entries.has(container_id)


func transform_of(container_id: String) -> Transform3D:
	return _transforms.get(container_id, Transform3D())


func label_of(container_id: String) -> Label3D:
	var anchor: Node3D = _labels.get(container_id, null)
	return anchor.get_node(LABEL_NODE) as Label3D if anchor != null else null


func _update_labels() -> void:
	var max_distance_sq: float = _settings.container_label_distance_m * _settings.container_label_distance_m
	for container_id: String in _labels.keys():
		var position: Vector3 = _entries.get(container_id, {}).get(ClientContainerState.KEY_POSITION, Vector3.INF)
		if not _entries.has(container_id) or position.distance_squared_to(_focus) > max_distance_sq or _is_behind_wall(position):
			_labels[container_id].free()
			_labels.erase(container_id)
	for container_id: String in _entries:
		var entry: Dictionary = _entries[container_id]
		var position: Vector3 = entry[ClientContainerState.KEY_POSITION]
		if position.distance_squared_to(_focus) > max_distance_sq or _is_behind_wall(position):
			continue
		var anchor: Node3D = _labels.get(container_id, null)
		if anchor == null:
			anchor = _make_label(container_id)
			_root.add_child(anchor)
			_labels[container_id] = anchor
		anchor.position = GroundHeight.lifted(position)
		var label: Label3D = anchor.get_node(LABEL_NODE) as Label3D
		label.text = ClientPresentationFormatter.container_label(entry, _catalog)
		label.position.y = _heights[container_id] + _settings.container_label_margin_m


## True when the label of a container at `position` is not shown because a
## wall stands between it and the local player (Busan map only).
func _is_behind_wall(position: Vector3) -> bool:
	return sight_blocked.is_valid() and not GroundHeight.is_flat() and bool(sight_blocked.call(_focus, position))


## Bodies get no box and no label: they lie in the world as bodies
## (BodyVisuals, the NPC and zombie actors; corpse-loot).
func _is_drawable(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var body: Variant = (entry as Dictionary).get(ClientContainerState.KEY_BODY, {})
	if typeof(body) != TYPE_DICTIONARY or not (body as Dictionary).is_empty():
		return false
	var position: Variant = (entry as Dictionary).get(ClientContainerState.KEY_POSITION, null)
	return typeof(position) == TYPE_VECTOR3 and (position as Vector3).is_finite() and not ClientPresentationFormatter.container_label(entry as Dictionary, _catalog).is_empty()


func _make_label(container_id: String) -> Node3D:
	var anchor: Node3D = Node3D.new()
	anchor.name = MARKER_PREFIX + container_id
	var label: Label3D = Label3D.new()
	label.layers = ScopeView.LABEL_LAYERS
	label.name = LABEL_NODE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = _settings.container_label_pixel_size
	label.font_size = _settings.container_label_font_size
	label.modulate = _settings.container_label_color
	anchor.add_child(label)
	return anchor
