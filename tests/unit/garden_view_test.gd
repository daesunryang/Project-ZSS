extends TestCase
## F-7 as the client shows it (docs/11 §2.36): what the HUD says of a bed and a
## barrel, what the pickup key asks for, the models of the crops, and which rows
## of the server are believed. Rules: farming_rules_test.gd.

const SELF: String = "player_000001"
const BED: String = "structure_000001"
const BARREL: String = "structure_000002"
const MIDDLE: Vector3 = Vector3(3.5, 0.0, 4.5)
const TILE: Vector2i = Vector2i(3, 4)

var _root: Node3D = null
var _hud: Label = null
var _mirror: ClientStructureState = null
var _view: BuildPresentation = null
var _module: StructureNetModule = null
var _state: ClientWorldState = null
var _camera: Camera3D = null
var _settings: ClientPresentationSettings = null
var _bag: Array[Dictionary] = []
var _pointed_at: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = Node3D.new()
	tree.root.add_child(_root)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	_hud = Label.new()
	_settings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), _settings)
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	_module = StructureNetModule.new(StructureNetSettings.new(), catalog)
	_mirror = _module.client_state
	_state = ClientWorldState.new()
	_state.local_player_id = SELF
	_view = BuildPresentation.new(_root, _hud, _settings, BuildingSettings.load_or_default(), catalog, ItemCatalog.load_directory(), _module, _state)
	_view.set_garden(CropCatalog.load_directory(), func() -> Array[Dictionary]: return _bag, func() -> String: return _pointed_at)
	_bag = []
	_pointed_at = ""


func after_each() -> void:
	_hud.free()
	_module.free()
	_root.free()
	# Its two callables hold this test: a circle of references.
	_view = null
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)
	GameLogger.set_capture(false)


func _row(structure_id: String, definition_id: String, tile: Vector2i, garden: Array, state: String = "completed") -> Array:
	return [structure_id, definition_id, tile.x, tile.y, 0, state, false, 1.0, 1.0, {}, {}, 0] + garden


func _put(crop: String, growth: int, water: int) -> void:
	assert_eq(_mirror.apply_rows([_row(BED, "garden_bed", TILE, [crop, growth, water])]), 1)


func _carry(definition_ids: Array) -> void:
	_bag = []
	for index: int in definition_ids.size():
		var item: ItemInstance = ItemInstance.new()
		item.item_instance_id = "item_%06d" % (index + 1)
		item.definition_id = definition_ids[index]
		item.quantity = 1
		item.location_type = ItemInstance.LOCATION_INVENTORY
		item.location_id = "inventory_000001"
		item.slot_id = "slot_%d" % index
		_bag.append(item.to_dict())


## The player stands at `position` and looks at `aim`.
func _look(position: Vector3, aim: Vector3) -> void:
	_state.players[SELF] = {"position": position, "yaw": 0.0}
	_camera.position = position + Vector3(0.0, 1.6, 0.0)
	_camera.look_at(aim)
	_view.tick(_camera, null)


func test_the_hud_says_how_it_stands_and_what_the_key_does() -> void:
	_carry([])
	# [crop, growth, water, carried, pointed at, the line of the bed, the line of the key]
	for row: Array in [
			["", 0, 0, [], "", "텃밭 상자: 비어 있음", "심을 씨앗이 없습니다"],
			["", 0, 0, ["raw_potato", "tomato_seeds"], "", "텃밭 상자: 비어 있음", "감자 심기 [E] (줍기보다 먼저)"],
			["", 0, 0, ["raw_potato", "tomato_seeds"], "item_000002", "텃밭 상자: 비어 있음", "토마토 심기 [E] (줍기보다 먼저)"],
			["radish", 0, 0, [], "", "텃밭 상자: 무 0% · 흙이 말라 멈춤 · 물 0/2", "줄 물이 없습니다"],
			["radish", 25, 1, ["dirty_water"], "", "텃밭 상자: 무 25% · 1.5일 남음 · 물 1/2", "물 주기 [E] (줍기보다 먼저)"],
			["radish", 25, 2, ["dirty_water"], "", "텃밭 상자: 무 25% · 1.5일 남음 · 물 2/2", ""],
			["radish", 100, 0, [], "", "텃밭 상자: 무 다 자람", "거두기 [E] (줍기보다 먼저)"]]:
		_put(row[0], row[1], row[2])
		_carry(row[3])
		_pointed_at = row[4]
		_look(MIDDLE + Vector3(0.0, 0.0, 2.0), MIDDLE)
		assert_eq(_view.target_id(), BED)
		var lines: PackedStringArray = _hud.text.split("\n")
		assert_true(lines.has(row[5]), "%s in %s" % [row[5], _hud.text])
		assert_true(lines.has(row[6]) if not row[6].is_empty() else not _hud.text.contains("[E]"), "%s in %s" % [row[6], _hud.text])


func test_the_nearest_counts_when_nothing_is_aimed_at() -> void:
	_put("radish", 100, 0)
	assert_eq(_mirror.apply_rows([_row(BARREL, "rain_barrel", TILE + Vector2i(2, 0), ["", 0, 7])]), 1)
	_look(MIDDLE + Vector3(0.3, 0.0, 0.8), MIDDLE + Vector3(0.0, 0.0, 30.0))
	assert_eq(_view.target_id(), "")
	assert_true(_hud.text.contains("거두기 [E] (주울 것이 없을 때)"), _hud.text)
	assert_true(_view.use_near())
	_look(MIDDLE + Vector3(1.7, 0.0, 0.8), MIDDLE + Vector3(1.7, 0.0, 30.0))
	assert_true(_hud.text.contains("빗물통: 물 7/20\n물 뜨기 [E] (주울 것이 없을 때)"), _hud.text)
	assert_eq(_mirror.apply_rows([_row(BARREL, "rain_barrel", TILE + Vector2i(2, 0), ["", 0, 0])]), 1)
	_view.tick(_camera, null)
	assert_true(_hud.text.contains("빗물통: 물 0/20") and not _hud.text.contains("[E]"), _hud.text)
	# Away from both, or while it is only planned: nothing.
	_look(MIDDLE + Vector3(0.0, 0.0, 9.0), MIDDLE + Vector3(0.0, 0.0, 30.0))
	assert_false(_view.use_near() or _hud.text.contains("텃밭"), _hud.text)
	assert_eq(_mirror.apply_rows([_row(BED, "garden_bed", TILE, ["", 0, 0], "blueprint"), _row(BARREL, "rain_barrel", TILE + Vector2i(2, 0), ["", 0, 0], "blueprint")]), 2)
	_look(MIDDLE + Vector3(0.3, 0.0, 0.8), MIDDLE + Vector3(0.0, 0.0, 30.0))
	assert_false(_view.use_near() or _hud.text.contains("[E]"), _hud.text)


func test_every_refusal_is_a_sentence() -> void:
	assert_eq(StructurePresentationFormatter.tend_result_text(true, ""), "")
	for reason: String in [FarmingService.REASON_SEEDS_MISSING, FarmingService.REASON_WATER_MISSING, FarmingService.REASON_SOIL_WET, FarmingService.REASON_BARREL_EMPTY, InventoryService.REASON_INVENTORY_FULL, BuildingService.REASON_TOO_FAR, BuildingService.REASON_NOT_USABLE, BuildingService.REASON_UNKNOWN_STRUCTURE, CraftingService.REASON_ALREADY_CRAFTING, CraftingService.REASON_BUSY, PostureService.REASON_PLAYER_PRONE, "player_dead", "player_resting", NetworkService.RATE_LIMITED]:
		assert_true(StructurePresentationFormatter.tend_result_text(false, reason).contains(" "), reason)
	assert_eq(ClientPresentationFormatter.format_crafting_end("", CraftingService.STOP_FINISHED, "심기"), "심기 완료")
	assert_eq(ClientPresentationFormatter.format_crafting_end("", CraftingService.STOP_MOVED, "거두기"), "움직여서 거두기가 멈췄습니다")
	assert_eq(ClientPresentationFormatter.format_crafting_end("", FarmingService.REASON_GARDEN_CHANGED, "심기"), "그사이 텃밭이 바뀌어 심기가 멈췄습니다")


func test_every_crop_has_three_looks_that_stand_in_the_soil() -> void:
	for crop: CropDefinition in CropCatalog.load_directory().all():
		var tall: Array[float] = []
		for stage: int in range(1, FarmRules.STAGES + 1):
			var mesh: Mesh = StyleAModels.mesh_for("crops/%s_%d" % [crop.crop_id, stage])
			assert_not_null(mesh, "%s %d" % [crop.crop_id, stage])
			if mesh == null:
				continue
			var box: AABB = mesh.get_aabb()
			tall.append(box.end.y)
			assert_true(box.position.y <= 0.0 and box.position.y > -StructureVisuals.SOIL_M, "%s %d grows out of the soil: %s" % [crop.crop_id, stage, str(box)])
			assert_true(box.size.x < 1.3 and box.size.z < 1.3, "%s %d stays over its bed: %s" % [crop.crop_id, stage, str(box)])
		assert_true(tall.size() == 3 and tall[0] < tall[1] and tall[1] <= tall[2] * 1.05, "%s: %s" % [crop.crop_id, str(tall)])


func test_the_picture_changes_with_the_look_only() -> void:
	_put("tomato", 0, 1)
	var visuals: StructureVisuals = _view.visuals()
	visuals.flush()
	assert_eq(visuals.batch_instance_count(), 1, "a crop is a part of its bed")
	var regions: int = visuals.region_rebuild_total
	var looks: Array[int] = []
	for growth: int in range(5, 101, 5):
		_put("tomato", growth, 1)
		visuals.flush()
		looks.append(visuals.region_rebuild_total - regions)
	assert_eq(looks[-1], 2, "a sprout, a plant, a ripe one: " + str(looks))
	assert_eq(_crop_batches(), PackedStringArray(["crops_tomato_3"]))
	_put("", 0, 1)
	visuals.flush()
	assert_eq(_crop_batches(), PackedStringArray())


func _heard() -> Array:
	var streams: Array = []
	for child: Node in _root.get_children():
		if child is GardenSound:
			streams.append((child as GardenSound).stream)
			child.free()
	return streams


func test_water_is_heard_when_somebody_pours_or_draws_it() -> void:
	_put("radish", 10, 1)
	assert_eq(_mirror.apply_rows([_row(BARREL, "rain_barrel", TILE + Vector2i(2, 0), ["", 0, 7])]), 1)
	assert_eq(_heard(), [], "nobody did anything when a piece comes into view")
	# [growth, water of the bed, water of the barrel, what is heard]
	for row: Array in [
			[10, 2, 7, GardenSound.POURS], [15, 2, 7, []], [50, 1, 7, []], [50, 1, 8, []], [50, 1, 3, GardenSound.DRAWS], [100, 0, 3, []], [100, 1, 3, GardenSound.POURS]]:
		assert_eq(_mirror.apply_rows([_row(BED, "garden_bed", TILE, ["radish", row[0], row[1]]), _row(BARREL, "rain_barrel", TILE + Vector2i(2, 0), ["", 0, row[2]])]), 2)
		var heard: Array = _heard()
		assert_eq(heard.size(), mini((row[3] as Array).size(), 1), str(row))
		assert_true(heard.is_empty() or heard[0] in row[3], str(row))
	# A mirror that is told anew (after a lost connection) is silent, and then hears again.
	var fragment: Dictionary = {"schema_version": ClientStructureState.SCHEMA_VERSION, "structures": [_row(BED, "garden_bed", TILE, ["radish", 100, 2])], "workers": []}
	assert_true(_mirror.apply_join(fragment))
	assert_eq(_heard(), [])
	_put("", 0, 1)
	_put("", 0, 2)
	assert_eq(_heard().size(), 1)
	_put("", 0, 1)
	assert_eq(_mirror.apply_removed([BED]), 1)
	_put("radish", 0, 2)
	assert_eq(_heard(), [], "another bed in its place")


func test_the_sounds_play_once_near_the_soil() -> void:
	UserSettingsApplier.ensure_bus(PlayedOnce.SOUND_BUS)
	for streams: Array[AudioStream] in [GardenSound.DIGS, GardenSound.PICKS, GardenSound.POURS, GardenSound.DRAWS]:
		for stream: AudioStream in streams:
			assert_true(stream.get_length() > 0.4 and stream.get_length() < 3.0 and not (stream as AudioStreamOggVorbis).loop, stream.resource_path)
		var sound: GardenSound = GardenSound.new(Vector3(3.0, 1.0, 4.0), streams)
		_root.add_child(sound)
		assert_eq([sound.position, sound.stream in streams, sound.autoplay, sound.bus], [Vector3(3.0, 1.0 + StructureVisuals.SOIL_M, 4.0), true, true, PlayedOnce.SOUND_BUS])
		sound.finished.emit()
		assert_true(sound.is_queued_for_deletion())


func _crop_batches() -> PackedStringArray:
	var names: PackedStringArray = []
	for child: Node in _root.get_children():
		if child is MultiMeshInstance3D and not child.is_queued_for_deletion() and str(child.name).contains("crops_"):
			names.append(str(child.name).trim_prefix(StructureVisuals.BATCH_PREFIX).trim_suffix("_leaf"))
			# Headless keeps no instance transforms: only a real renderer can read them back.
			if DisplayServer.get_name() != "headless":
				assert_true(absf((child as MultiMeshInstance3D).multimesh.get_instance_transform(0).origin.y - StructureVisuals.SOIL_M) < 0.001, "on the soil")
	return names


func test_which_rows_are_believed() -> void:
	# [definition, what follows the twelve values, believed]
	for row: Array in [
			["garden_bed", ["radish", 40, 2], true], ["garden_bed", ["", 0, 1], true], ["rain_barrel", ["", 0, 20], true], ["dev_wall", [], true],
			["garden_bed", [], false], ["garden_bed", ["radish", 40], false], ["garden_bed", ["radish", 40, 2, 0], false], ["dev_wall", ["", 0, 0], false],
			["garden_bed", ["Bad Id", 40, 2], false], ["garden_bed", [5, 40, 2], false], ["garden_bed", ["radish", 40.0, 2], false], ["garden_bed", ["radish", 101, 2], false],
			["garden_bed", ["radish", -1, 2], false], ["garden_bed", ["radish", 40, 3], false], ["garden_bed", ["radish", 40, -1], false], ["garden_bed", ["", 40, 1], false],
			["rain_barrel", ["radish", 0, 1], false], ["rain_barrel", ["", 0, 21], false]]:
		assert_eq(_mirror.is_valid_row(_row(BED, row[0], TILE, row[1])), row[2], str(row))
