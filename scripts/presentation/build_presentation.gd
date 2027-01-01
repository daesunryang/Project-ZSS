class_name BuildPresentation
extends RefCounted
## Client-only coordinator for structure visuals, build input and HUD.
## It sends intents and displays the mirror; it never decides game state.

const FLOOR_ID: String = "dev_floor"
const WALL_ID: String = "dev_wall"
const DOOR_ID: String = "dev_door"
const STORAGE_BOX_ID: String = "dev_storage_box"
const WORKBENCH_ID: String = "workbench"
const WINDOW_ID: String = "window_wall"
const FENCE_ID: String = "fence"
const GATE_ID: String = "fence_gate"
const BED_ID: String = "bed"
## The pieces with a key of their own, in the order of the keys; every other one is
## picked in the build menu (BuildWindow) only.
const PIECE_ACTIONS: Dictionary[String, StringName] = {
	FLOOR_ID: ClientInputActions.BUILD_FLOOR,
	WALL_ID: ClientInputActions.BUILD_WALL,
	DOOR_ID: ClientInputActions.BUILD_DOOR,
	STORAGE_BOX_ID: ClientInputActions.BUILD_STORAGE_BOX,
	CampfireView.DEFINITION_ID: ClientInputActions.BUILD_CAMPFIRE,
	WORKBENCH_ID: ClientInputActions.BUILD_WORKBENCH,
	WINDOW_ID: ClientInputActions.BUILD_WINDOW,
	FENCE_ID: ClientInputActions.BUILD_FENCE,
	GATE_ID: ClientInputActions.BUILD_GATE,
	BED_ID: ClientInputActions.BUILD_BED,
}
## The top of the mattress, where a sleeper lies.
const MATTRESS_M: float = 0.55
## A sleeper this close to the middle of a bed lies in it: the server puts it
## exactly there (BuildingService.on_rest_changed).
const IN_BED_M: float = 0.1

var _root: Node3D
var _hud: Label
var _settings: ClientPresentationSettings
var _building: BuildingSettings
var _catalog: StructureCatalog
var _items: ItemCatalog
var _grid: StructureGrid
var _module: StructureNetModule
var _mirror: ClientStructureState
var _world: ClientWorldState
var _visuals: StructureVisuals
var _ghost: MeshInstance3D
var _build_mode: bool = false
var _selected_definition_id: String = FLOOR_ID
var _rotation_steps: int = 0
var _candidate: Dictionary = BuildModePolicy.NO_HIT
var _candidate_valid: bool = false
var _target_id: String = ""
## False when the target is only what the player stands at (_nearest_fire,
## _nearest_damaged).
var _aimed: bool = false
var _result_text: String = ""
var _ghost_key: String = ""
## F-9: the local building level, so the shown cost is what the server will
## ask for (null = full costs).
var _skill_state: ClientSkillState = null
var _skill_settings: SkillSettings = null
## F-7: what grows, what the player carries () -> Array[Dictionary] and which
## stack it points at () -> String. Without them nothing is planted or watered.
var _crops: CropCatalog = CropCatalog.new()
var _bag: Callable = func() -> Array[Dictionary]: return []
var _pointed_at: Callable = func() -> String: return ""
var _tend_request_id: int = StructureNetModule.NO_REQUEST
## Shown when the camera height or pickup action has no key in the input map.
var _camera_key_defaults: CameraSettings = CameraSettings.new()


func _init(root: Node3D, hud: Label, settings: ClientPresentationSettings, building: BuildingSettings, catalog: StructureCatalog, items: ItemCatalog, module: StructureNetModule, world: ClientWorldState) -> void:
	_root = root
	_hud = hud
	_settings = settings
	_building = building
	_catalog = catalog
	_items = items
	_module = module
	_mirror = module.client_state
	_world = world
	_grid = StructureGrid.new(building.grid_module_m)
	_visuals = StructureVisuals.new(root, _mirror, catalog, items, _grid, settings)
	_ghost = MeshInstance3D.new()
	_ghost.name = "BuildPreview"
	_ghost.visible = false
	root.add_child(_ghost)
	_module.structure_result.connect(_on_structure_result)
	_mirror.work_changed.connect(_on_work_changed)
	_refresh_hud()


## F-9: shows costs lowered by the local building level from now on.
func set_skills(state: ClientSkillState, settings: SkillSettings) -> void:
	_skill_state = state
	_skill_settings = settings
	if not _skill_state.changed.is_connected(_refresh_hud):
		_skill_state.changed.connect(_refresh_hud)
	_refresh_hud()


func set_garden(crops: CropCatalog, bag: Callable, pointed_at: Callable) -> void:
	_crops = crops
	_bag = bag
	_pointed_at = pointed_at


## The costs of one piece for the local player (F-9: building level).
func shown_costs(definition: StructureDefinition) -> Dictionary[String, int]:
	if definition == null:
		return {}
	if _skill_state == null or _skill_settings == null:
		return definition.build_costs
	return SkillRules.reduced_costs(definition.build_costs, _skill_state.level_of(SkillService.SKILL_CONSTRUCTION), _skill_settings)


## The same for mending a piece with this share of its health left.
func shown_repair_costs(definition: StructureDefinition, health_fraction: float) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = definition.repair_costs(1.0 - health_fraction)
	if _skill_state == null or _skill_settings == null:
		return costs
	return SkillRules.reduced_costs(costs, _skill_state.level_of(SkillService.SKILL_CONSTRUCTION), _skill_settings)


## Returns whether this frame's attack and pickup actions were consumed.
func tick(camera: Camera3D, map: ClientWorldMap) -> Dictionary:
	_visuals.update_focus(_local_position())
	if Input.is_action_just_pressed(ClientInputActions.BUILD_MODE):
		_build_mode = not _build_mode
	if _build_mode:
		for definition_id: String in PIECE_ACTIONS:
			if Input.is_action_just_pressed(PIECE_ACTIONS[definition_id]):
				select(definition_id)
		if Input.is_action_just_pressed(ClientInputActions.BUILD_ROTATE):
			_rotation_steps = posmod(_rotation_steps + 1, StructureGrid.ROTATION_COUNT)
	_update_target(camera)
	_update_preview(camera, map)
	var used_attack: bool = false
	var used_pickup: bool = false
	if _build_mode and Input.is_action_just_pressed(ClientInputActions.ATTACK):
		used_attack = true
		if bool(_candidate.get("hit", false)):
			_module.request_place(_selected_definition_id, _candidate["tile"], int(_candidate["rotation"]))
		else:
			_result_text = "바닥을 조준해야 배치할 수 있습니다"
	if Input.is_action_just_pressed(ClientInputActions.BUILD_DELIVER) and _target_in_range(_settings.structure_deliver_target_range_m):
		_module.request_deliver(_target_id)
	if Input.is_action_just_pressed(ClientInputActions.BUILD_WORK) and _target_in_range(_settings.structure_work_target_range_m):
		var me: String = _world.local_player_id
		_module.request_work(_target_id, _mirror.work_of(me) != _target_id)
	if Input.is_action_just_pressed(ClientInputActions.BUILD_REMOVE) and _aimed and _target_in_range(_settings.structure_remove_target_range_m):
		var entry: Dictionary = _mirror.get_structure(_target_id)
		if str(entry.get(ClientStructureState.KEY_STATE, "")) in ["completed", "damaged"]:
			_module.request_demolish(_target_id)
		else:
			_module.request_cancel(_target_id)
	if Input.is_action_just_pressed(ClientInputActions.PICKUP) and _is_usable(_target_id):
		used_pickup = true
		_use(_target_id)
	_visuals.show_damage = _build_mode
	_refresh_hud()
	return {"attack": used_attack, "pickup": used_pickup}


## Uses the door, garden bed or rain barrel closest to the player, aimed at or
## not; false = none in reach. For the pickup key when nothing lies there to pick
## up: who stands right at a door looks past it.
func use_near() -> bool:
	var near_id: String = _near_usable()
	if near_id.is_empty():
		return false
	_use(near_id)
	return true


func _near_usable() -> String:
	return _nearest(_settings.structure_door_target_range_m, [StructureGrid.Layer.EDGE_LOW_X, StructureGrid.Layer.EDGE_LOW_Z, StructureGrid.Layer.FURNITURE], _is_usable)


func _use(structure_id: String) -> void:
	if _finished_definition(structure_id).is_door:
		_module.request_door(structure_id, not bool(_mirror.get_structure(structure_id)[ClientStructureState.KEY_DOOR_OPEN]))
		return
	var item: ItemInstance = _garden_item(structure_id)
	_tend_request_id = _module.request_tend(structure_id, item.item_instance_id if item != null else "")


## What tending a bed or a barrel does now (FarmRules.ACTION_*).
func _garden_action(structure_id: String) -> String:
	var entry: Dictionary = _mirror.get_structure(structure_id)
	return FarmRules.action_of(_finished_definition(structure_id).grows_crops, str(entry[ClientStructureState.KEY_CROP]), int(entry[ClientStructureState.KEY_GROWTH]))


## The carried seeds or water it is tended with, null = none or not needed.
func _garden_item(structure_id: String) -> ItemInstance:
	var items: Array[ItemInstance] = []
	for row: Dictionary in _bag.call():
		var item: ItemInstance = ItemInstance.from_dict(row)
		if item != null:
			items.append(item)
	return FarmRules.pick(_garden_action(structure_id), items, _pointed_at.call(), _crops)


func visuals() -> StructureVisuals:
	return _visuals


func target_id() -> String:
	return _target_id


func is_build_mode() -> bool:
	return _build_mode


func selected_definition_id() -> String:
	return _selected_definition_id


## Every piece a player can build: those with a key first, in the order of the keys.
func pieces() -> Array[StructureDefinition]:
	var found: Array[StructureDefinition] = []
	for definition_id: String in PackedStringArray(PIECE_ACTIONS.keys()) + _catalog.player_buildable_ids():
		var definition: StructureDefinition = _catalog.get_definition(definition_id)
		if definition != null and definition.player_buildable and not found.has(definition):
			found.append(definition)
	return found


## The key that picks a piece, as it is bound now, "" = it has none.
func key_of(definition_id: String) -> String:
	return _key(ClientInputActions.bound_key(PIECE_ACTIONS[definition_id])) if PIECE_ACTIONS.has(definition_id) else ""


## Takes a piece in the hand.
func select(definition_id: String) -> void:
	# Only a piece of the build list (not one only the map places).
	if _catalog.has(definition_id) and _catalog.get_definition(definition_id).player_buildable:
		_selected_definition_id = definition_id
		_rotation_steps = 0
		_ghost_key = ""


## True when a wall or a closed door stands between two places of the
## world, as far as the mirrored structures say (BuildModePolicy).
func wall_between(from: Vector3, to: Vector3) -> bool:
	return BuildModePolicy.wall_between(from, to, _grid.module_m, _mirror, _catalog)


func _local_position() -> Vector3:
	var player_id: String = _world.local_player_id
	return _world.position_of(player_id) if not player_id.is_empty() and _world.players.has(player_id) else Vector3.ZERO


func _update_target(camera: Camera3D) -> void:
	var maximum_reach: float = maxf(maxf(_settings.structure_deliver_target_range_m, _settings.structure_work_target_range_m), maxf(_settings.structure_remove_target_range_m, _settings.structure_door_target_range_m))
	_target_id = BuildModePolicy.target_structure(GroundHeight.flattened(camera.global_position, _local_position()), -camera.global_basis.z, _local_position(), _mirror, _grid, _settings.build_ray_length_m, maximum_reach, _settings.structure_target_radius_m)
	_aimed = not _target_id.is_empty()
	if not _aimed:
		_target_id = _nearest_damaged(_settings.structure_work_target_range_m) if _build_mode else _nearest_fire(minf(_settings.structure_deliver_target_range_m, _settings.structure_work_target_range_m))


## The damaged piece closest to the player within `reach_m`, "" = none. Who
## holds a door against zombies stands right at it and looks past it.
func _nearest_damaged(reach_m: float) -> String:
	return _nearest(reach_m, [StructureGrid.Layer.EDGE_LOW_X, StructureGrid.Layer.EDGE_LOW_Z], func(structure_id: String) -> bool: return str(_mirror.get_structure(structure_id)[ClientStructureState.KEY_STATE]) == "damaged")


## The finished fire closest to the player within `reach_m`, "" = none.
## Whoever stands at a fire can feed it and cook without aiming at the ground
## under it; taking it down still needs the aim.
func _nearest_fire(reach_m: float, only_burning: bool = false) -> String:
	return _nearest(reach_m, [StructureGrid.Layer.TILE], func(structure_id: String) -> bool: return _fire_definition(structure_id) != null and not (only_burning and int(_mirror.get_structure(structure_id)[ClientStructureState.KEY_FUEL]) == 0))


## The structure of these layers closest to the player within `reach_m` that
## `is_wanted` (id) -> bool accepts, "" = none.
func _nearest(reach_m: float, layers: Array[int], is_wanted: Callable) -> String:
	var here: Vector3 = _local_position()
	var low: Vector2i = _grid.tile_of(here - Vector3(reach_m, 0.0, reach_m)) - Vector2i.ONE
	var high: Vector2i = _grid.tile_of(here + Vector3(reach_m, 0.0, reach_m)) + Vector2i.ONE
	var nearest: String = ""
	var nearest_m: float = reach_m
	for tile_z: int in range(low.y, high.y + 1):
		for tile_x: int in range(low.x, high.x + 1):
			for layer: int in layers:
				var slot: Vector3i = Vector3i(tile_x, tile_z, layer)
				var structure_id: String = _mirror.structure_id_at(slot)
				if structure_id.is_empty():
					continue
				var away_m: float = StructureGrid.flat_distance(here, _grid.slot_anchor(slot))
				if away_m <= nearest_m and is_wanted.call(structure_id):
					nearest = structure_id
					nearest_m = away_m
	return nearest


## Whether a fire burns where the player can cook at it, as the server sees
## it (BuildingService.nearest_burning_fire).
func is_burning_fire_near() -> bool:
	return not _nearest_fire(_building.work_range_m, true).is_empty()


## Whether a workbench stands where the player can work at it, as the server
## sees it (BuildingService.nearest_workbench).
func is_workbench_near() -> bool:
	return not _nearest(_building.work_range_m, [StructureGrid.Layer.FURNITURE], func(structure_id: String) -> bool: return bench_place(structure_id) != null).is_empty()


func _update_preview(camera: Camera3D, map: ClientWorldMap) -> void:
	_ghost.visible = _build_mode
	if not _build_mode:
		return
	var definition: StructureDefinition = _catalog.get_definition(_selected_definition_id)
	_candidate = BuildModePolicy.aimed_placement(GroundHeight.flattened(camera.global_position, _local_position()), -camera.global_basis.z, 0.0, _settings.build_ray_length_m, _local_position(), _settings.build_preview_min_distance_m, _settings.build_preview_range_m, definition, _grid, _rotation_steps)
	_candidate_valid = map != null and map.is_known() and BuildModePolicy.preview_is_valid(_candidate, _mirror, _local_position(), map.bounds_min, map.bounds_max, _settings.build_preview_range_m, _grid.module_m)
	if not bool(_candidate.get("hit", false)):
		_ghost.visible = false
		return
	_candidate_valid = _candidate_valid and (_candidate["slots"] as Array[Vector3i]).all(_leaves_room.bind(definition))
	_build_ghost(definition, _candidate["slot"], _candidate_valid)
	# It stands on the ground, or on the floor somebody laid there.
	_ghost.position = GroundHeight.lifted(_candidate["anchor"]) + Vector3.UP * (-_ghost.mesh.get_aabb().position.y * _ghost.scale.y)
	if definition.placement == StructureDefinition.Placement.FURNITURE:
		_ghost.rotation.y = StructureVisuals.furniture_yaw(int(_candidate["rotation"]))
		_ghost.position.y += _visuals.floor_height_under(_candidate["slots"])


## What stands on the same tile leaves the piece room, as the server sees it
## (BuildingService: slot_occupied).
func _leaves_room(slot: Vector3i, definition: StructureDefinition) -> bool:
	var beside: Dictionary = _mirror.get_structure(_mirror.structure_id_at(StructureGrid.across_tile(slot)))
	return beside.is_empty() or definition.shares_tile_with(_catalog.get_definition(str(beside[ClientStructureState.KEY_DEFINITION_ID])))


func _build_ghost(definition: StructureDefinition, slot: Vector3i, valid: bool) -> void:
	var key: String = "%s:%d:%s" % [definition.definition_id, slot.z, valid]
	if key == _ghost_key:
		return
	_ghost_key = key
	var mesh: BoxMesh = BoxMesh.new()
	_ghost.transform = Transform3D.IDENTITY
	if definition.visual_size_m != Vector3.ZERO:
		mesh.size = definition.visual_size_m
	elif definition.placement == StructureDefinition.Placement.TILE:
		mesh.size = Vector3(_grid.module_m * _settings.structure_floor_scale, _settings.structure_floor_height_m, _grid.module_m * _settings.structure_floor_scale)
	else:
		mesh.size = Vector3(_grid.module_m * _settings.structure_edge_scale, _settings.structure_wall_height_m, _settings.structure_wall_thickness_m)
	if slot.z == StructureGrid.Layer.EDGE_LOW_X:
		_ghost.rotation.y = PI * 0.5
	_ghost.mesh = mesh
	# Furniture is shown as it is: its box does not say which way it faces.
	var model: Mesh = StructureVisuals.model_of(definition.definition_id) if definition.placement == StructureDefinition.Placement.FURNITURE else null
	if model != null:
		_ghost.mesh = model
		_ghost.scale = definition.visual_size_m / model.get_aabb().size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = _settings.build_preview_valid_color if valid else _settings.build_preview_invalid_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost.material_override = material


## Whether the pickup key does something at a piece: a door, a bed, a barrel.
func _is_usable(structure_id: String) -> bool:
	var definition: StructureDefinition = _finished_definition(structure_id)
	return definition != null and (definition.is_door or definition.holds_water()) and StructureGrid.flat_distance(_local_position(), _mirror.anchor_of(structure_id, _grid)) <= _settings.structure_door_target_range_m


## The definition of a piece when it is finished, else null.
func _finished_definition(structure_id: String) -> StructureDefinition:
	var entry: Dictionary = _mirror.get_structure(structure_id) if not structure_id.is_empty() else {}
	var definition: StructureDefinition = _catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
	return definition if definition != null and str(entry[ClientStructureState.KEY_STATE]) in ["completed", "damaged"] else null


## The definition of a piece when it is a finished fire, else null.
func _fire_definition(structure_id: String) -> StructureDefinition:
	var definition: StructureDefinition = _finished_definition(structure_id)
	return definition if definition != null and definition.burns() else null


## Where the fire is (world place) at which this player cooks now, or null.
func cooking_place(player_id: String) -> Variant:
	return fire_place(_mirror.work_of(player_id))


## Where a finished fire stands (world place); null when this client knows
## no such fire.
func fire_place(structure_id: String) -> Variant:
	return GroundHeight.lifted(_grid.slot_anchor(_mirror.slot_of(structure_id))) if _fire_definition(structure_id) != null else null


## The same for a finished workbench.
func bench_place(structure_id: String) -> Variant:
	var definition: StructureDefinition = _finished_definition(structure_id)
	return GroundHeight.lifted(_grid.slot_anchor(_mirror.slot_of(structure_id))) if definition != null and definition.is_workbench else null


## The same for a garden bed.
func garden_place(structure_id: String) -> Variant:
	var definition: StructureDefinition = _finished_definition(structure_id)
	return GroundHeight.lifted(_grid.slot_anchor(_mirror.slot_of(structure_id))) if definition != null and definition.holds_water() else null


## The bed somebody lies in who sleeps at `position`: its middle on top of the
## mattress, turned like the bed; null = it sleeps on the ground.
func bed_under(position: Vector3) -> Variant:
	var tile: Vector2i = _grid.tile_of(position)
	var bed_id: String = _mirror.structure_id_at(Vector3i(tile.x, tile.y, StructureGrid.Layer.FURNITURE))
	var definition: StructureDefinition = _finished_definition(bed_id)
	if definition == null or not definition.is_bed() or StructureGrid.flat_distance(position, _mirror.anchor_of(bed_id, _grid)) > IN_BED_M:
		return null
	return Transform3D(Basis(Vector3.UP, StructureVisuals.furniture_yaw(int(_mirror.get_structure(bed_id)[ClientStructureState.KEY_ROTATION]))), GroundHeight.lifted(_mirror.anchor_of(bed_id, _grid)) + Vector3.UP * (MATTRESS_M + _visuals.floor_height_under(_mirror.slots_of(bed_id))))


## What this player has over that fire (item definition id), as the server says.
func food_over_fire(player_id: String) -> String:
	return _mirror.food_of(player_id)


func _target_in_range(reach_m: float) -> bool:
	if _target_id.is_empty():
		return false
	return StructureGrid.flat_distance(_local_position(), _mirror.anchor_of(_target_id, _grid)) <= reach_m


func _refresh_hud() -> void:
	var definition: StructureDefinition = _catalog.get_definition(_selected_definition_id)
	var mode: String = "켜짐" if _build_mode else "꺼짐"
	var piece: String = definition.display_name if definition != null else _selected_definition_id
	var cost: String = StructurePresentationFormatter.material_text(shown_costs(definition), {}, _items)
	var entry: Dictionary = _mirror.get_structure(_target_id) if not _target_id.is_empty() else {}
	var shown_rotation: int = int(_candidate.get("rotation", _rotation_steps)) if _build_mode else _rotation_steps
	# The keys shown are the ones bound now (the settings screen can change
	# them, docs/11 §22.2); the camera and pickup keys live in CameraSettings,
	# so they are read from the input map.
	var height_up: String = KeyBindingCatalog.key_label(ClientInputActions.bound_key(ClientInputActions.CAMERA_HEIGHT_UP, _camera_key_defaults.camera_height_up_key))
	var height_down: String = KeyBindingCatalog.key_label(ClientInputActions.bound_key(ClientInputActions.CAMERA_HEIGHT_DOWN, _camera_key_defaults.camera_height_down_key))
	var pickup: String = KeyBindingCatalog.key_label(ClientInputActions.bound_key(ClientInputActions.PICKUP, _camera_key_defaults.pickup_key))
	var menu: String = " | 고르기 [%s]" % _key(_settings.crafting_key) if _build_mode else ""
	var fire: StructureDefinition = _fire_definition(_target_id)
	var lines: PackedStringArray = PackedStringArray([
		"카메라: 휠 줌 | 높이 [%s/%s]" % [height_up, height_down],
		"건축 모드 [%s]: %s | %s%s | 회전 %d [%s]" % [_key(_settings.build_mode_key), mode, piece, menu, shown_rotation, _key(_settings.build_rotate_key)],
		"비용: %s" % cost,
		StructurePresentationFormatter.structure_summary(entry, _mirror.workers_of(_target_id).size(), _items) if fire == null else StructurePresentationFormatter.fire_summary(int(entry[ClientStructureState.KEY_FUEL]), fire.fuel_capacity, _mirror.workers_of(_target_id).size()),
	])
	var is_damaged: bool = str(entry.get(ClientStructureState.KEY_STATE, "")) == "damaged" and fire == null
	if is_damaged:
		var health: float = entry[ClientStructureState.KEY_HEALTH_FRACTION]
		lines[-1] = StructurePresentationFormatter.damage_summary(health, shown_repair_costs(_finished_definition(_target_id), health), _mirror.workers_of(_target_id).size(), _items)
	var work_keys: Array = [_key(_settings.build_work_key), _key(_settings.build_deliver_key), _key(_settings.build_remove_key)]
	var working_on: String = _mirror.work_of(_world.local_player_id) if not _world.local_player_id.is_empty() else ""
	if fire != null:
		lines.append(("굽는 중, 멈추기 [%s]" if working_on == _target_id else "굽기 [%s]") % work_keys[0] + " | 장작 넣기 [%s]" % work_keys[1] + (" | 철거 [%s]" % work_keys[2] if _aimed else ""))
	elif not working_on.is_empty():
		lines.append("작업 중 [%s] | 자재 넣기 [%s] | 취소/철거 [%s]" % work_keys)
	elif is_damaged:
		lines.append("수리 [%s]" % work_keys[0] + (" | 철거 [%s]" % work_keys[2] if _aimed else ""))
	else:
		lines.append("작업 시작 [%s] | 자재 넣기 [%s] | 취소/철거 [%s]" % work_keys)
	# The pickup key is shared with the item pickup; an aimed door in reach
	# wins (P3-189), so say so while it does (P3-201). One that is only near
	# comes after the items. So it is with a bed and a barrel (F-7).
	var is_aimed: bool = _is_usable(_target_id)
	var used_id: String = _target_id if is_aimed else _near_usable()
	if not used_id.is_empty():
		var key_text: String = " [%s] (%s)" % [pickup, "줍기보다 먼저" if is_aimed else "주울 것이 없을 때"]
		var used: Dictionary = _mirror.get_structure(used_id)
		if _finished_definition(used_id).is_door:
			lines.append(("문 닫기" if bool(used[ClientStructureState.KEY_DOOR_OPEN]) else "문 열기") + key_text)
		else:
			lines.append(StructurePresentationFormatter.garden_summary(used, _finished_definition(used_id), _crops))
			var item: ItemInstance = _garden_item(used_id)
			var does: String = StructurePresentationFormatter.tend_text(_garden_action(used_id), used, _finished_definition(used_id), item.definition_id if item != null else "", _crops)
			if not does.is_empty():
				lines.append(does + (key_text if item != null or _garden_action(used_id) in [FarmRules.ACTION_HARVEST, FarmRules.ACTION_DRAW] else ""))
	var finished: StructureDefinition = _finished_definition(_target_id)
	if finished != null and finished.is_bed():
		lines.append("침대 옆에서 눕기 [%s]: 피로가 %s배 빨리 풀립니다" % [_key(_settings.rest_key), String.num(finished.rest_recovery, 1)])
	if not _result_text.is_empty():
		lines.append(_result_text)
	_hud.text = "\n".join(lines)
	_hud.visible = true


static func _key(key: Key) -> String:
	return KeyBindingCatalog.key_label(key)


func _on_structure_result(request_id: int, ok: bool, reason: String, _structure_id: String) -> void:
	_result_text = StructurePresentationFormatter.result_text(ok, reason) if request_id != _tend_request_id else StructurePresentationFormatter.tend_result_text(ok, reason)
	_refresh_hud()


func _on_work_changed(player_id: String, _structure_id: String, working: bool, reason: String) -> void:
	if player_id == _world.local_player_id and not working and not reason.is_empty():
		_result_text = StructurePresentationFormatter.work_stop_text(reason)
	_refresh_hud()
