class_name NpcVisuals
extends RefCounted
## Animated NPCs and billboard name tags. A MultiMesh draws any fallback capsules.
## The client
## mirror is the only input; this class has no gameplay or network authority.

const BATCH_NODE: String = "NpcBodies"
const LABEL_PREFIX: String = "Npc_"
const LABEL_NODE: String = "NameTag"
## On a name tag that already sinks with its falling body.
const FALL_META: StringName = &"sinks"
const SWING_NODE: String = "MeleeSwing"
const SWING_HALF_ANGLE: float = PI / 3.0
const SWING_DURATION_SEC: float = 0.22
const SWING_COLOR: Color = Color(1.0, 0.71, 0.30)

## Asked for every NPC (its position as the server has it): false hides it
## from the local player (VisionPresenter.shows). Not valid: everybody is drawn.
var shows: Callable = Callable()
## Makes the actor of a dead NPC fall (CombatFeel.show_fall). Not valid: it
## lies at once.
var start_fall: Callable = Callable()

var _root: Node3D
var _settings: ClientPresentationSettings
var _batch: MultiMeshInstance3D
var _mesh: CapsuleMesh = CapsuleMesh.new()
var _material: StandardMaterial3D = StandardMaterial3D.new()
var _entries: Dictionary[String, Dictionary] = {}
var _transforms: Dictionary[String, Transform3D] = {}
var _labels: Dictionary[String, Node3D] = {}
var _swings_shown: Dictionary[String, int] = {}
var _actors: Dictionary[String, StyleAActor] = {}
var _look_keys: Dictionary[String, int] = {}
var _run_threshold_mps: float
var _definitions_by_name: Dictionary[String, Array] = {}


func _init(root: Node3D, settings: ClientPresentationSettings) -> void:
	_root = root
	_settings = settings
	var definitions: NpcCatalog = NpcCatalog.load_directory()
	for definition_id: String in definitions.definition_ids():
		var definition: NpcDefinition = definitions.get_definition(definition_id)
		if not _definitions_by_name.has(definition.display_name):
			_definitions_by_name[definition.display_name] = []
		_definitions_by_name[definition.display_name].append(definition)
	var tuning: NpcExecutorSettings = NpcExecutorSettings.load_or_default()
	_run_threshold_mps = (tuning.walk_speed_mps + tuning.run_speed_mps) * 0.5
	_mesh.radius = settings.npc_capsule_radius_m
	_mesh.height = settings.npc_capsule_height_m
	_material.albedo_color = settings.npc_capsule_color
	_batch = MultiMeshInstance3D.new()
	_batch.name = BATCH_NODE
	_batch.material_override = _material
	_root.add_child(_batch)


## Synchronizes models, fallback bodies and name labels from the mirror.
func sync(npcs: Dictionary, catalog: AppearanceCatalog = null, tick: int = -1) -> void:
	if not is_instance_valid(_root):
		return
	_entries.clear()
	_transforms.clear()
	var ids: PackedStringArray = []
	for npc_id: Variant in npcs:
		if typeof(npc_id) == TYPE_STRING and _is_drawable(npcs[npc_id]) and (not shows.is_valid() or bool(shows.call((npcs[npc_id] as Dictionary)[NpcNetProtocol.KEY_POSITION]))):
			_entries[npc_id] = (npcs[npc_id] as Dictionary).duplicate(true)
			ids.append(npc_id)
	ids.sort()
	var fallback: Array[Transform3D] = []
	for npc_id: String in ids:
		var entry: Dictionary = _entries[npc_id]
		var posture: String = str(entry[NpcNetProtocol.KEY_POSTURE])
		# F-25: a dead NPC is its body, lying where it fell.
		var condition: String = str(entry.get(NpcNetProtocol.KEY_CONDITION, NpcNetProtocol.CONDITION_OK))
		var lying: bool = posture != NpcNetProtocol.POSTURE_STANDING or condition == NpcNetProtocol.CONDITION_DEAD
		var center_height: float = _settings.npc_capsule_radius_m if lying else _settings.npc_capsule_height_m * 0.5
		var tilt: float = _settings.npc_lying_tilt_rad if lying else 0.0
		var basis := Basis.from_euler(Vector3(tilt, float(entry[NpcNetProtocol.KEY_YAW]), 0.0))
		var position: Vector3 = entry[NpcNetProtocol.KEY_POSITION]
		var transform := Transform3D(basis, GroundHeight.lifted(position) + Vector3.UP * center_height)
		_transforms[npc_id] = transform
		var actor: StyleAActor = _actors.get(npc_id, null)
		if not _actors.has(npc_id):
			actor = StyleAActor.create("person", npc_id, _job_outfit(entry))
			_actors[npc_id] = actor
			if actor != null:
				actor.name = "NpcBody_" + npc_id
				_root.add_child(actor)
		if actor == null:
			fallback.append(transform)
			continue
		var yaw: float = float(entry[NpcNetProtocol.KEY_YAW])
		var clip: StringName = StyleAActor.LIE if lying else &""
		if posture == PlayerPosture.NAMES[PlayerPosture.Kind.PRONE] and condition != NpcNetProtocol.CONDITION_DEAD:
			clip = StyleAActor.PRONE
		actor.position = GroundHeight.lifted(position)
		if condition == NpcNetProtocol.CONDITION_DEAD and start_fall.is_valid():
			start_fall.call(actor)
		actor.sync_pose(position, yaw, tick, float(Engine.physics_ticks_per_second), _run_threshold_mps, clip)
		var selection: Dictionary = entry.get(NpcNetProtocol.KEY_APPEARANCE, {})
		var look_key: int = [selection, condition != NpcNetProtocol.CONDITION_DEAD].hash()
		if _look_keys.get(npc_id, -1) != look_key and catalog != null:
			_look_keys[npc_id] = look_key
			actor.apply_appearance(catalog, selection, _settings.npc_capsule_height_m, 1.0, condition == NpcNetProtocol.CONDITION_DEAD)
	for npc_id: String in _actors.keys():
		if not _entries.has(npc_id):
			if _actors[npc_id] != null:
				_actors[npc_id].free()
			_actors.erase(npc_id)
			_look_keys.erase(npc_id)
	if not fallback.is_empty() or (_batch.multimesh != null and _batch.multimesh.instance_count > 0):
		_batch.multimesh = StyleAModels.make_batch(_mesh, fallback)
	_sync_labels()


## Resolve jobs only for an unambiguous match of the public name and appearance.
func _job_outfit(entry: Dictionary) -> String:
	var name_text: String = str(entry[NpcNetProtocol.KEY_NAME])
	var selection: Dictionary = entry.get(NpcNetProtocol.KEY_APPEARANCE, {})
	var matched: NpcDefinition = null
	for candidate: NpcDefinition in _definitions_by_name.get(name_text, []):
		if candidate.appearance != selection:
			continue
		if matched != null:
			return ""
		matched = candidate
	return PersonOutfit.job_for(matched)


func visual_count() -> int:
	return _entries.size()


func body_instance_count() -> int:
	return _entries.size()


func label_count() -> int:
	return _labels.size()


func has_visual(npc_id: String) -> bool:
	return _entries.has(npc_id)


func transform_of(npc_id: String) -> Transform3D:
	return _transforms.get(npc_id, Transform3D())


func label_of(npc_id: String) -> Label3D:
	var anchor: Node3D = _labels.get(npc_id, null)
	return anchor.get_node(LABEL_NODE) as Label3D if anchor != null else null


func body_color() -> Color:
	return _material.albedo_color


func _sync_labels() -> void:
	for npc_id: String in _labels.keys():
		if _entries.has(npc_id):
			continue
		_labels[npc_id].free()
		_labels.erase(npc_id)
		_swings_shown.erase(npc_id)
	for npc_id: String in _entries:
		var entry: Dictionary = _entries[npc_id]
		var anchor: Node3D = _labels.get(npc_id, null)
		if anchor == null:
			anchor = _make_label(npc_id)
			_root.add_child(anchor)
			_labels[npc_id] = anchor
		anchor.position = GroundHeight.lifted(entry[NpcNetProtocol.KEY_POSITION])
		var actor: StyleAActor = _actors.get(npc_id, null)
		var label: Label3D = anchor.get_node(LABEL_NODE) as Label3D
		if actor != null:
			var upright: bool = str(entry[NpcNetProtocol.KEY_POSTURE]) == NpcNetProtocol.POSTURE_STANDING and str(entry.get(NpcNetProtocol.KEY_CONDITION, "")) != NpcNetProtocol.CONDITION_DEAD
			var height: float = (actor.scale.y * StyleAActor.MODEL_HEIGHT_M if upright else _settings.npc_capsule_radius_m * 2.0) + _settings.npc_name_tag_margin_m
			var falls_for: float = actor.die_left_sec()
			if falls_for <= 0.0 or not label.is_inside_tree():
				label.position.y = height
			elif not label.has_meta(FALL_META):
				# At once it would cross the body that still falls.
				label.set_meta(FALL_META, true)
				label.create_tween().tween_property(label, "position:y", height, falls_for)
		label.text = tag_text(str(entry[NpcNetProtocol.KEY_NAME]), str(entry.get(NpcNetProtocol.KEY_CONDITION, NpcNetProtocol.CONDITION_OK)), _settings, str(entry.get(NpcNetProtocol.KEY_REACTION, NpcNetProtocol.REACTION_NONE)), str(entry.get(NpcNetProtocol.KEY_STANCE, NpcBondState.STANCE_NONE)))
		var swing_sequence: int = int(entry.get(ClientNpcState.KEY_SWING_SEQUENCE, 0))
		if swing_sequence == 0:
			_swings_shown.erase(npc_id)
		elif swing_sequence != int(_swings_shown.get(npc_id, 0)):
			_swings_shown[npc_id] = swing_sequence
			var yaw: float = float(entry[ClientNpcState.KEY_SWING_YAW])
			if actor != null:
				actor.play_attack(StyleAActor.SWING, yaw)
			else:
				show_swing(anchor, yaw)


## The name tag of an NPC: its name, what can be seen of its body (F-25:
## hurt or dead) after it, and how it takes the players it sees (F-31: its
## public reaction; nothing for "none" and nothing for a body).
static func tag_text(display_name: String, condition: String, settings: ClientPresentationSettings, reaction: String = NpcNetProtocol.REACTION_NONE, stance: String = NpcBondState.STANCE_NONE) -> String:
	var suffix: String = ""
	match stance:
		NpcBondState.STANCE_COMPANION:
			suffix = " [동료]"
		NpcBondState.STANCE_HOSTILE:
			suffix = " [적대]"
	match condition:
		NpcVitals.CONDITION_HURT:
			return display_name + settings.npc_hurt_tag_suffix + NpcTalkPresentationFormatter.reaction_tag(reaction, settings) + suffix
		NpcVitals.CONDITION_DEAD:
			return display_name + settings.npc_dead_tag_suffix
	return display_name + NpcTalkPresentationFormatter.reaction_tag(reaction, settings) + suffix


## Show a short melee arc using the server's swing orientation.
func show_swing(anchor: Node3D, yaw: float) -> void:
	if not anchor.is_inside_tree():
		return
	var previous: Node = anchor.get_node_or_null(SWING_NODE)
	if previous != null:
		previous.free()
	var pivot: Node3D = Node3D.new()
	pivot.name = SWING_NODE
	pivot.position = Vector3.UP * _settings.npc_capsule_height_m * 0.62
	pivot.rotation.y = yaw - SWING_HALF_ANGLE
	anchor.add_child(pivot)
	var marker: MeshInstance3D = MeshInstance3D.new()
	var bar: BoxMesh = BoxMesh.new()
	var length: float = _settings.npc_capsule_radius_m * 2.0
	bar.size = Vector3(length * 0.13, length * 0.13, length)
	var color: StandardMaterial3D = StandardMaterial3D.new()
	color.albedo_color = SWING_COLOR
	color.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.mesh = bar
	marker.material_override = color
	marker.position.z = -length
	pivot.add_child(marker)
	var tween: Tween = pivot.create_tween()
	tween.tween_property(pivot, "rotation:y", yaw + SWING_HALF_ANGLE, SWING_DURATION_SEC)
	tween.tween_callback(pivot.queue_free)


func _is_drawable(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entry: Dictionary = value
	var position: Variant = entry.get(NpcNetProtocol.KEY_POSITION, null)
	var yaw: Variant = entry.get(NpcNetProtocol.KEY_YAW, null)
	var display_name: Variant = entry.get(NpcNetProtocol.KEY_NAME, null)
	var posture: Variant = entry.get(NpcNetProtocol.KEY_POSTURE, null)
	return (
		typeof(position) == TYPE_VECTOR3
		and (position as Vector3).is_finite()
		and typeof(yaw) == TYPE_FLOAT
		and is_finite(float(yaw))
		and typeof(display_name) == TYPE_STRING
		and not (display_name as String).is_empty()
		and typeof(posture) == TYPE_STRING
		and NpcNetProtocol.POSTURES.has(str(posture))
	)


func _make_label(npc_id: String) -> Node3D:
	var anchor: Node3D = Node3D.new()
	anchor.name = LABEL_PREFIX + npc_id
	var label: Label3D = Label3D.new()
	label.name = LABEL_NODE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = _settings.npc_name_tag_pixel_size
	label.font_size = _settings.npc_name_tag_font_size
	label.modulate = _settings.npc_name_tag_color
	label.position = Vector3.UP * (_settings.npc_capsule_height_m + _settings.npc_name_tag_margin_m)
	anchor.add_child(label)
	return anchor
