class_name BodyVisuals
extends RefCounted
## Player bodies lying in the world (corpse-loot, docs/09 §15.3.6): one
## lying actor per player body row of the container mirror, built from the
## row's public body (ContainerService.public_body: the starting look with
## what is still worn inside, the visible wear, the 13-slot appearance). No
## name: the name goes with the death (docs/15 L5-02). Rebuilt only when a
## row's body or place changes (a worn item taken out changes the row).
## NPC and zombie bodies are not drawn here: their NPC and zombie bodies
## still lie in the world (NpcVisuals, the zombie actors).
## Presentation only: what a body holds is the server's business.

## A body that was drawn is gone (its row left the mirror), with its place.
signal player_body_gone(position: Vector3)

const NODE_PREFIX: String = "Body_"

## A body and its dead owner are at the same place: rounding only.
const SAME_PLACE_M: float = 0.5

var _root: Node3D
## container_id -> the lying actor / its detailed parts (null = 13 slots) /
## the hash of what it shows / the owner's player id / its place.
var _actors: Dictionary[String, StyleAActor] = {}
var _parts: Dictionary[String, SurvivorParts] = {}
var _keys: Dictionary[String, int] = {}
var _owners: Dictionary[String, String] = {}
var _positions: Dictionary[String, Vector3] = {}
## zombie_id -> the look of its body row (a turned player's zombie body,
## docs/15 CL-07): the zombie's corpse is drawn with it.
var _zombie_looks: Dictionary[String, Dictionary] = {}


func _init(root: Node3D) -> void:
	_root = root


## True when `entry` (a ClientContainerState mirror entry) is a player body.
static func is_player_body(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var body: Variant = (entry as Dictionary).get(ClientContainerState.KEY_BODY, {})
	return typeof(body) == TYPE_DICTIONARY and (body as Dictionary).get(ContainerInstance.BODY_KIND, "") == ContainerInstance.BODY_KIND_PLAYER


## Brings the actors in line with the mirror's rows. True when the look of
## a zombie's body changed (the zombie corpse is drawn again). `start_fall`
## (Callable(player_id: String, actor: StyleAActor, before: StyleAActor))
## gets every body built now while it still stands, with the actor it takes
## the place of (null for a new body), and lets it take over the fall of that
## one or of its owner; without it, or when nobody falls, the body lies at once.
func sync(containers: Dictionary, appearance_catalog: AppearanceCatalog, reference_height_m: float, start_fall: Callable = Callable()) -> bool:
	var zombie_looks: Dictionary[String, Dictionary] = {}
	for entry: Variant in containers.values():
		var row_body: Variant = (entry as Dictionary).get(ClientContainerState.KEY_BODY, {}) if typeof(entry) == TYPE_DICTIONARY else {}
		if typeof(row_body) == TYPE_DICTIONARY and (row_body as Dictionary).get(ContainerInstance.BODY_KIND, "") == ContainerInstance.BODY_KIND_ZOMBIE and (row_body as Dictionary).has(ContainerInstance.BODY_LOOK):
			zombie_looks[str((row_body as Dictionary)[ContainerInstance.BODY_OWNER_ID])] = (row_body as Dictionary)[ContainerInstance.BODY_LOOK]
	var zombie_looks_changed: bool = zombie_looks != _zombie_looks
	_zombie_looks = zombie_looks
	for container_id: String in _actors.keys():
		if not containers.has(container_id) or not is_player_body(containers[container_id]):
			var place: Vector3 = _positions[container_id]
			_remove(container_id)
			player_body_gone.emit(place)
	for container_id: Variant in containers:
		var entry: Variant = containers[container_id]
		if typeof(container_id) != TYPE_STRING or not is_player_body(entry):
			continue
		var body: Dictionary = (entry as Dictionary)[ClientContainerState.KEY_BODY]
		var position: Vector3 = (entry as Dictionary)[ClientContainerState.KEY_POSITION]
		# The lifted place: a ground that changed its heights lays it again.
		var key: int = [body, GroundHeight.lifted(position)].hash()
		if _keys.get(container_id, 0) == key:
			continue
		var before: StyleAActor = _actors.get(container_id, null)
		_remove(container_id)
		var actor: StyleAActor = _build(container_id, body, appearance_catalog, reference_height_m)
		if actor == null:
			continue
		actor.name = NODE_PREFIX + str(container_id)
		_root.add_child(actor)
		actor.position = GroundHeight.lifted(position)
		var yaw: float = float(body.get(ContainerInstance.BODY_YAW, 0.0))
		if start_fall.is_valid():
			actor.sync_pose(actor.position, yaw, 0, 1.0, INF)
			start_fall.call(str(body.get(ContainerInstance.BODY_OWNER_ID, "")), actor, before)
		actor.sync_pose(actor.position, yaw, 0, 1.0, INF, StyleAActor.LIE)
		_actors[container_id] = actor
		_keys[container_id] = key
		_owners[container_id] = str(body.get(ContainerInstance.BODY_OWNER_ID, ""))
		_positions[container_id] = position
	return zombie_looks_changed


## Hides the bodies `shows` (Callable(position: Vector3) -> bool) says
## cannot be seen (the vision cone); shows all with an invalid Callable.
func update_visibility(shows: Callable) -> void:
	for container_id: String in _actors:
		_actors[container_id].visible = not shows.is_valid() or bool(shows.call(_positions[container_id]))


## True when a body of `player_id` lies in the world (the dead player's own
## figure is then not drawn: no double body).
func has_body_of(player_id: String) -> bool:
	return not player_id.is_empty() and _owners.values().has(player_id)


## True when a body of `player_id` lies at `position`.
func has_body_at(player_id: String, position: Vector3) -> bool:
	for container_id: String in _owners:
		if _owners[container_id] == player_id and _positions[container_id].distance_to(position) < SAME_PLACE_M:
			return true
	return false


## The detailed look the body of `zombie_id` shows ({} = none: draw the
## zombie's own look).
func zombie_look_of(zombie_id: String) -> Dictionary:
	return _zombie_looks.get(zombie_id, {})


func body_count() -> int:
	return _actors.size()


func actor_of(container_id: String) -> StyleAActor:
	return _actors.get(container_id, null)


func parts_of(container_id: String) -> SurvivorParts:
	return _parts.get(container_id, null)


## The detailed survivor of the body's look, or the 13-slot person.
func _build(container_id: String, body: Dictionary, appearance_catalog: AppearanceCatalog, reference_height_m: float) -> StyleAActor:
	var look: Dictionary = body.get(ContainerInstance.BODY_LOOK, {})
	var sex: String = str(look.get(SurvivorLook.KEY_SEX, ""))
	if not sex.is_empty():
		var parts: SurvivorParts = SurvivorParts.create(sex)
		if parts != null:
			# As the dead player's own figure: the lying clip sets arms and hem.
			parts.follow_clips()
			parts.set_look(SurvivorLook.to_values(look), body.get(ContainerInstance.BODY_WEAR, {}))
			parts.set_shade(1.0, true)
			_parts[container_id] = parts
			return parts.actor
		GameLogger.error("containers", "detailed body model unavailable, using the 13-slot person", {"entity_id": container_id, "operation": "body_visual", "model": sex})
	var actor: StyleAActor = StyleAActor.create("person", str(body.get(ContainerInstance.BODY_OWNER_ID, "")))
	if actor != null:
		actor.apply_appearance(appearance_catalog, body.get(ContainerInstance.BODY_APPEARANCE, {}), reference_height_m, 1.0, true)
	return actor


func _remove(container_id: String) -> void:
	var actor: StyleAActor = _actors.get(container_id, null)
	if actor != null:
		if actor.get_parent() != null:
			actor.get_parent().remove_child(actor)
		actor.queue_free()
	_actors.erase(container_id)
	_parts.erase(container_id)
	_keys.erase(container_id)
	_owners.erase(container_id)
	_positions.erase(container_id)
