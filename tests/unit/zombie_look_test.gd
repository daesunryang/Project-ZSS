extends TestCase
## Cosmetics across deterministic draws, saves, initial replication and removal.

const ID: String = "zombie_000001"
const OTHER: String = "zombie_000002"
const FORBIDDEN: Array[String] = ["player_id", "npc_id", "name", "P_18477", "npc_71481", "한서윤"]

var _catalog: AppearanceCatalog
var _look: Dictionary


func before_each() -> void:
	GameLogger.set_capture(true)
	_catalog = AppearanceCatalog.load_directory()
	_look = ZombieLook.inherited(_catalog.default_selection(), "P_18477", "")


func after_each() -> void:
	GameLogger.set_capture(false)


func test_person_outfit_matches_the_original_style_a_draw_byte_for_byte() -> void:
	var casual: Dictionary = {
		"top": ["jacket", "tee", "hoodie", "vest"], "bottom": ["pants", "shorts", "skirt"],
		"shoes": ["boots", "sneakers", "work_shoes"], "hat": ["", "", "", "cap", "beanie"],
	}
	var jobs: Dictionary = {
		"scrubs": ["scrubs", "pants", "work_shoes", ""], "coveralls": ["coveralls", "pants", "boots", ""],
		"security": ["security", "pants", "boots", "cap"], "apron": ["apron", "pants", "boots", ""],
	}
	for id: String in ["", "player_preview", "P_18477", "npc_71481", "플레이어", ID]:
		for job: String in ["", "unknown", "scrubs", "coveralls", "security", "apron"]:
			var expected: Dictionary[String, String] = {}
			for slot: String in casual:
				var index: int = CharacterCapsuleLook.cosmetic_index(id, slot, casual[slot].size())
				expected[slot] = jobs[job][expected.size()] if jobs.has(job) else casual[slot][index]
			assert_eq(var_to_bytes(PersonOutfit.pick(id, job)), var_to_bytes(expected))


func test_generic_zombies_agree_across_independent_catalogs() -> void:
	var other_catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var women: int = 0
	for i: int in range(128):
		var id: String = "zombie_%06d" % i
		var look: Dictionary = ZombieLook.generic_for(id, _catalog)
		assert_eq(look, ZombieLook.generic_for(id, other_catalog))
		assert_true(_catalog.is_complete_selection(look["appearance"]))
		assert_eq(look["outfit"], PersonOutfit.pick(id, ""))
		if look["appearance"]["sex"] == "female":
			women += 1
			assert_eq(look["appearance"]["beard"], "none")
	assert_true(women > 0 and women < 128)


func _invalid_looks() -> Array:
	var invalid: Array = [null, 3, [], {"appearance": {}}, {"appearance": [], "outfit": {}}, {"outfit": [], "appearance": {}}]
	for key: String in ["player_id", "npc_id", "name"]:
		var extra: Dictionary = _look.duplicate(true)
		extra[key] = "한서윤"
		invalid.append(extra)
	for origin: Variant in ["boss", 2, ""]:
		var bad_origin: Dictionary = _look.duplicate(true)
		bad_origin["origin"] = origin
		invalid.append(bad_origin)
	for change: Array in [
		["appearance", 2, "long"], ["appearance", "age", 2],
		["appearance", "age", "x".repeat(17)], ["appearance", "x".repeat(17), "male"],
		["outfit", "hat", "x".repeat(17)], ["outfit", "top", 2], ["outfit", "name", "한서윤"],
	]:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(_look))
		bad[change[0]][change[1]] = change[2]
		invalid.append(bad)
	var large: Dictionary = _look.duplicate(true)
	for i: int in range(17):
		large["appearance"][str(i)] = "x"
	invalid.append(large)
	return invalid


func test_saved_look_is_optional_repaired_and_isolated_from_corruption() -> void:
	var zombie: ZombieState = ZombieState.new()
	zombie.zombie_id = ID
	zombie.health = 100.0
	zombie.look = _look
	var saved: Dictionary = JSON.parse_string(JSON.stringify(zombie.to_dict()))
	assert_eq(ZombieState.from_dict(saved, 100.0, _catalog).look, _look)
	saved.erase("look")
	assert_eq(ZombieState.from_dict(saved, 100.0, _catalog).look, {})
	for bad: Variant in _invalid_looks():
		saved["look"] = bad
		assert_eq(ZombieState.from_dict(saved, 100.0, _catalog).look, {})
	var logs: String = "\n".join(GameLogger.captured_lines())
	assert_contains(logs, "restore_look")
	assert_contains(logs, ID)
	saved["look"] = _look.duplicate(true)
	var selection: Dictionary = saved["look"]["appearance"]
	selection.erase("age")
	selection["retired"] = "retired"
	selection["sex"] = "female"
	selection["beard"] = "full"
	selection["hair_style"] = "obsolete"
	var restored: Dictionary = ZombieState.from_dict(saved, 100.0, _catalog).look
	assert_eq(restored["outfit"], _look["outfit"])
	assert_true(_catalog.is_complete_selection(restored["appearance"]))
	assert_eq(restored["appearance"]["age"], _catalog.default_selection()["age"])
	assert_eq(restored["appearance"]["beard"], "none")
	assert_eq(restored["appearance"]["hair_style"], _catalog.default_selection()["hair_style"])


func test_zombie_look_cell_round_trip_and_damaged_sibling() -> void:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	var world: ServerWorld = ServerComposition.create_world("look_world", config)
	var service: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var cell: String = world.cell_id_at(Vector3.ZERO)
	var ids: Array[String] = []
	for look: Dictionary in [_look, _look, {}]:
		ids.append(service.spawn_zombie(world, Vector3.ZERO, 0.0, look).event["zombie_id"])
	var whole: Dictionary = JSON.parse_string(JSON.stringify(service.to_world_document()))
	var restarted: ServerWorld = ServerComposition.create_world("look_world", config)
	var loaded: ZombieService = restarted.get_system(ZombieService.SYSTEM_ID) as ZombieService
	assert_true(loaded.restore_world_document(whole).is_empty())
	assert_eq(loaded.get_zombie(ids[0]).look, _look)
	assert_eq(loaded.get_zombie(ids[2]).look, {})
	var document: Dictionary = JSON.parse_string(JSON.stringify(service.to_cell_document(cell)))
	assert_eq(int(document["schema_version"]), ZombieService.CELL_SCHEMA_VERSION, "corpse-loot: 2 (carried items)")
	document["zombies"][1]["look"] = "broken"
	document["zombies"][2].erase("look")
	var fresh: ServerWorld = ServerComposition.create_world("look_world", config)
	var restored: ZombieService = fresh.get_system(ZombieService.SYSTEM_ID) as ZombieService
	assert_true(restored.restore_cell_document(fresh, cell, document).is_empty())
	assert_eq(restored.get_zombie(ids[0]).look, _look)
	assert_eq(restored.get_zombie(ids[1]).look, {})
	assert_eq(restored.get_zombie(ids[2]).look, {})


func _row(id: String) -> Dictionary:
	return {"id": id, "position": Vector3(3, 0, 4), "yaw": 1.0, "state": "chase", "health_fraction": 0.75, "type": "normal"}


func test_zombie_protocol_bytes_and_no_identity_in_initial_data() -> void:
	var row: Dictionary = _row(ID)
	var entered: Dictionary = ZombieNetProtocol.entered_event(row, 12.5, _look)
	assert_eq(entered["look"], _look)
	assert_eq(ZombieNetProtocol.event_error(entered), "")
	row["look"] = _look
	var encoded: Array = ZombieNetProtocol.encode_row(row)
	var original: Array = [ID, Vector3(3, 0, 4), 1.0, 2, 0.75, "normal"]
	assert_eq(var_to_bytes(encoded), var_to_bytes(original))
	for field: String in FORBIDDEN:
		assert_not_contains(JSON.stringify([encoded, entered, _look]), field)
	print("[look bytes] look=%d entered=%d snapshot=%d" % [var_to_bytes(_look).size(), var_to_bytes(entered).size(), var_to_bytes(encoded).size()])


func test_zombie_protocol_bad_look_drops_only_its_event_and_removal_clears_cache() -> void:
	var module: ZombieNetModule = ZombieNetModule.new()
	var state: ClientZombieState = module.client_state
	module.apply_join_fragment({"tick": 0, "event_sequence": 0, "rows": [ZombieNetProtocol.encode_row(_row(ID))], "looks": {ID: _look, OTHER: _look}})
	assert_eq(module.client_look(ID), _look)
	assert_eq(module.client_look(OTHER), {})
	assert_eq(state.rejected_payload_count, 1)
	module.apply_join_fragment({
		"tick": 0, "event_sequence": 0,
		"rows": [ZombieNetProtocol.encode_row(_row(ID)), ZombieNetProtocol.encode_row(_row(OTHER))],
		"looks": {ID: {"name": "한서윤"}, OTHER: _look},
	})
	assert_eq(module.client_look(ID), {})
	assert_eq(module.client_look(OTHER), _look)
	assert_eq(state.rejected_payload_count, 2)
	module.apply_join_fragment({})
	var good: Dictionary = ZombieNetProtocol.entered_event(_row(OTHER), 1.0, _look)
	var events: Array = []
	var invalid: Array = _invalid_looks()
	var identity: Dictionary = _look.duplicate(true)
	identity["appearance"]["npc_id"] = "npc_71481"
	invalid.append(identity)
	for bad: Variant in invalid:
		var event: Dictionary = good.duplicate()
		event["look"] = bad
		assert_true(ZombieNetProtocol.encode_event(event).is_empty())
		assert_eq(ZombieNetProtocol.event_error(event), ZombieNetProtocol.REASON_BAD_EVENT_FIELD)
		events.append(event)
	events.append(good)
	assert_eq(state.apply_events(1, 1, events), "")
	assert_eq(state.rejected_payload_count, 2 + invalid.size())
	assert_eq(state.last_event_sequence, events.size())
	assert_eq(state.recent_events().size(), 1)
	assert_eq(module.client_look(OTHER), _look)
	var removed: Dictionary = {"event_type": ZombieService.EVENT_REMOVED, "zombie_id": OTHER, "world_time": 2.0}
	var forged: Dictionary = removed.duplicate()
	forged["look"] = _look
	assert_eq(ZombieNetProtocol.event_error(forged), ZombieNetProtocol.REASON_UNKNOWN_EVENT_FIELD)
	assert_eq(state.apply_events(2, events.size() + 1, [removed]), "")
	assert_eq(module.client_look(OTHER), {})
	module.apply_join_fragment({})
	assert_eq(module.client_look(ID), {})
	module.free()
