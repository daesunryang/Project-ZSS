extends TestCase
## Zombies break structures down and players mend them, as the client shows it
## (docs/11 §2.34): the message of a blow, its sound, what the HUD and the
## labels say of a damaged piece, and the pickup key at a door one stands
## close to. The server side: break_and_repair_test.gd.

const SELF: String = "player_000001"
const PIECE: String = "structure_000001"
const OTHER: String = "structure_000002"
## Far enough to be another region of StructureVisuals.
const FAR: Vector2i = Vector2i(40, 4)

var _root: Node3D = null
var _hud: Label = null
var _module: StructureNetModule = null
var _mirror: ClientStructureState = null
var _view: BuildPresentation = null
var _state: ClientWorldState = null
var _camera: Camera3D = null
var _settings: ClientPresentationSettings = null


func before_each() -> void:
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


func after_each() -> void:
	_hud.free()
	_module.free()
	_root.free()
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)


func _put(structure_id: String, definition_id: String, tile: Vector2i, health: float = 1.0, state: String = "", door_open: bool = false, rotation: int = 0) -> void:
	var shown: String = state if not state.is_empty() else ("damaged" if health < 1.0 else "completed")
	assert_eq(_mirror.apply_rows([[structure_id, definition_id, tile.x, tile.y, rotation, shown, door_open, health, 1.0, {}, {}, 0]]), 1, definition_id)


## The player stands at `position` and looks at `aim`.
func _look(position: Vector3, aim: Vector3) -> void:
	_state.players[SELF] = {"position": position, "yaw": 0.0}
	_camera.position = position + Vector3(0.0, 1.6, 0.0)
	_camera.look_at(aim)
	_view.tick(_camera, null)


func _hit(destroyed: Variant = false) -> Dictionary:
	return {"event_type": ZombieService.EVENT_HIT_STRUCTURE, "zombie_id": "zombie_000001", "world_time": 1.0, "structure_id": PIECE, "destroyed": destroyed}


func test_the_message_of_a_blow_is_checked() -> void:
	var wire: Dictionary = ZombieNetProtocol.encode_event(_hit(true))
	assert_eq(wire, _hit(true))
	assert_eq(ZombieNetProtocol.event_error(wire), "")
	assert_eq(ZombieNetProtocol.private_owner(wire), "", "everybody around may know")
	for bad: Dictionary in [_hit(1), _hit(null), _hit().merged({"structure_id": ""}, true), _hit().merged({"health": 0.5})]:
		assert_ne(ZombieNetProtocol.event_error(bad), "", str(bad))


func test_a_blow_is_heard_where_the_zombie_stands_and_leaves_nothing_behind() -> void:
	for breaks: bool in [false, true]:
		var blow: WoodBlow = WoodBlow.new(Vector3(3.0, 1.0, 4.0), breaks)
		_root.add_child(blow)
		assert_eq(blow.position, Vector3(3.0, 1.0 + WoodBlow.HEIGHT_M, 4.0))
		assert_eq(blow.stream in WoodBlow.BREAKS, breaks)
		assert_true(blow.autoplay, "it plays as soon as it is there")
		assert_false((blow.stream as AudioStreamOggVorbis).loop)
		blow.finished.emit()
		assert_true(blow.is_queued_for_deletion())
	for stream: AudioStream in WoodBlow.BLOWS:
		assert_true(stream.get_length() < 1.0, "over before the next one")


func test_the_hud_says_what_is_left_and_what_mending_takes() -> void:
	# A wall has cost 4 wood and 2 nails; half of what is lost of that, whole units.
	var at: Vector3 = Vector3(3.5, 0.0, 4.0)
	# [health, text]
	for row: Array in [[0.62, "대상: 손상 · 내구도 62% | 수리: 못 0/1 · 목재 0/1 | 작업자 0명"], [0.1, "대상: 손상 · 내구도 10% | 수리: 못 0/1 · 목재 0/2 | 작업자 0명"], [0.999, "내구도 99%"], [0.001, "내구도 1%"]]:
		_put(PIECE, "dev_wall", Vector2i(3, 4), row[0])
		_look(at + Vector3(0.0, 0.0, 2.0), at)
		assert_eq(_view.target_id(), PIECE)
		assert_true(_hud.text.contains(row[1]), _hud.text)
		assert_true(_hud.text.contains("수리 [,] | 철거 [Delete]") and not _hud.text.contains("자재 넣기"), _hud.text)
	assert_true(_mirror.apply_work_change(SELF, PIECE, true, ""))
	_view.tick(_camera, null)
	assert_true(_hud.text.contains("작업 중 [,]") and _hud.text.contains("작업자 1명"), _hud.text)
	assert_true(_mirror.apply_work_change(SELF, PIECE, false, "work_finished"))
	_put(PIECE, "dev_wall", Vector2i(3, 4))
	_view.tick(_camera, null)
	assert_false(_hud.text.contains("수리") or _hud.text.contains("손상"), _hud.text)


func test_who_builds_mends_what_it_stands_at_without_aiming() -> void:
	var middle: Vector3 = Vector3(3.5, 0.0, 4.0)
	_put(PIECE, "dev_door", Vector2i(3, 4), 0.5)
	_put(OTHER, "dev_wall", Vector2i(4, 4))
	_look(middle + Vector3(0.6, 0.0, 0.4), middle + Vector3(0.0, 0.0, -30.0))
	assert_eq(_view.target_id(), "", "not while one walks around")
	_view._build_mode = true
	_view.tick(_camera, null)
	assert_eq(_view.target_id(), PIECE, "the wall beside it is whole")
	assert_true(_hud.text.contains("내구도 50%") and _hud.text.contains("수리 [,]"), _hud.text)
	assert_false(_hud.text.contains("철거"), "taking it down needs the aim: " + _hud.text)
	_look(middle + Vector3(0.0, 0.0, _settings.structure_work_target_range_m + 0.1), middle + Vector3(0.0, 0.0, 30.0))
	assert_eq(_view.target_id(), "", "out of reach")


func test_builders_see_the_smaller_cost() -> void:
	var skills: ClientSkillState = ClientSkillState.new(SkillSettings.load_or_default())
	_view.set_skills(skills, SkillSettings.load_or_default())
	var wall: StructureDefinition = StructureCatalog.load_directory().get_definition("dev_wall")
	assert_eq(_view.shown_repair_costs(wall, 0.01), {"dev_wood": 2, "dev_nails": 1} as Dictionary[String, int])
	skills.rows = [{SkillService.KEY_SKILL_ID: SkillService.SKILL_CONSTRUCTION, SkillService.KEY_LEVEL: 10}]
	assert_eq(_view.shown_repair_costs(wall, 0.01), {"dev_wood": 1, "dev_nails": 1} as Dictionary[String, int])


func test_labels_name_the_damage_while_one_builds() -> void:
	_put(PIECE, "dev_wall", Vector2i(3, 4), 0.62)
	_put(OTHER, "fence", Vector2i(5, 4))
	_look(Vector3(3.5, 0.0, 6.0), Vector3(3.5, 0.0, 4.0))
	assert_eq(_view.visuals().label_count(), 0, "not while one walks around")
	_view._build_mode = true
	_view.tick(_camera, null)
	assert_eq(_view.visuals().label_count(), 1)
	assert_eq(_view.visuals().label_of(PIECE).text, "손상 · 내구도 62%")
	_put(PIECE, "dev_wall", Vector2i(3, 4), 0.5)
	_put(OTHER, "fence", Vector2i(5, 4), 0.9)
	assert_eq(_view.visuals().label_count(), 2)
	assert_eq([_view.visuals().label_of(PIECE).text, _view.visuals().label_of(OTHER).text], ["손상 · 내구도 50%", "손상 · 내구도 90%"])
	# Mended, gone, and a blueprint still says how far it is.
	_put(PIECE, "dev_wall", Vector2i(3, 4))
	assert_eq(_mirror.apply_removed([OTHER]), 1)
	assert_eq(_view.visuals().label_count(), 0)
	_put(OTHER, "fence", Vector2i(5, 4), 0.01, "blueprint")
	assert_true(_view.visuals().label_of(OTHER).text.contains("작업자 0명"), _view.visuals().label_of(OTHER).text)
	_put(PIECE, "dev_wall", Vector2i(3, 4), 0.5)
	_view._build_mode = false
	_view.tick(_camera, null)
	assert_eq(_view.visuals().label_count(), 1, "the blueprint's")
	# A mirror that was sent anew (join) knows them too.
	_view._build_mode = true
	_view.tick(_camera, null)
	assert_true(_mirror.apply_join({"schema_version": 4, "structures": [[PIECE, "dev_wall", 3, 4, 0, "damaged", false, 0.3, 1.0, {}, {}, 0]], "workers": []}))
	assert_eq(_view.visuals().label_count(), 1)
	assert_eq(_view.visuals().label_of(PIECE).text if _view.visuals().label_count() == 1 else "", "손상 · 내구도 30%")


func test_a_blow_rebuilds_no_picture() -> void:
	_put(PIECE, "dev_door", Vector2i(3, 4))
	_put(OTHER, "dev_wall", FAR)
	var visuals: StructureVisuals = _view.visuals()
	visuals.flush()
	var full: int = visuals.full_rebuild_total
	var regions: int = visuals.region_rebuild_total
	for health: float in [0.9, 0.5, 0.7, 1.0]:
		_put(PIECE, "dev_door", Vector2i(3, 4), health)
		visuals.flush()
	assert_eq([visuals.full_rebuild_total, visuals.region_rebuild_total], [full, regions])
	var shut: Transform3D = visuals.transform_of(PIECE)
	# What is seen still is: the door opens, turns, and goes.
	_put(PIECE, "dev_door", Vector2i(3, 4), 0.5, "", true)
	assert_ne(visuals.transform_of(PIECE), shut)
	_put(PIECE, "dev_door", Vector2i(3, 4), 0.5)
	assert_eq(visuals.transform_of(PIECE), shut)
	assert_eq([visuals.full_rebuild_total, visuals.region_rebuild_total], [full, regions + 2])
	assert_eq(_mirror.apply_removed([PIECE]), 1)
	assert_eq([visuals.door_count(), visuals.count()], [0, 1])
	# A blueprint that is finished is drawn anew.
	_put(PIECE, "dev_wall", Vector2i(3, 4), 0.01, "blueprint")
	visuals.flush()
	regions = visuals.region_rebuild_total
	_put(PIECE, "dev_wall", Vector2i(3, 4))
	visuals.flush()
	assert_eq(visuals.region_rebuild_total, regions + 1)


func test_the_pickup_key_turns_a_door_one_stands_close_to() -> void:
	var middle: Vector3 = Vector3(3.5, 0.0, 4.0)
	_put(PIECE, "dev_door", Vector2i(3, 4))
	_put(OTHER, "fence_gate", Vector2i(5, 4), 1.0, "", true)
	# Right at the door the view goes past it.
	_look(middle + Vector3(0.0, 0.0, 0.4), middle + Vector3(0.0, 0.0, -30.0))
	assert_eq(_view.target_id(), "")
	assert_eq(_view._near_door(), PIECE)
	assert_true(_hud.text.contains("문 열기 [E] (주울 것이 없을 때)"), _hud.text)
	assert_true(_view.use_near_door())
	# The nearer one counts, and it says what the key will do.
	_look(Vector3(5.4, 0.0, 4.5), Vector3(5.4, 0.0, -30.0))
	assert_eq(_view._near_door(), OTHER)
	assert_true(_hud.text.contains("문 닫기 [E] (주울 것이 없을 때)"), _hud.text)
	# Aimed at, it still comes before the items.
	_look(middle + Vector3(0.0, 0.0, 2.2), middle)
	assert_true(_hud.text.contains("문 열기 [E] (줍기보다 먼저)"), _hud.text)
	# Out of reach, unfinished or no door: nothing.
	_look(middle + Vector3(0.0, 0.0, _settings.structure_door_target_range_m + 0.5), middle + Vector3(0.0, 0.0, 30.0))
	assert_false(_hud.text.contains("[E]") or _view.use_near_door(), _hud.text)
	assert_eq(_mirror.apply_removed([OTHER]), 1)
	_put(PIECE, "dev_door", Vector2i(3, 4), 0.01, "blueprint")
	_put(OTHER, "dev_wall", Vector2i(4, 4))
	_look(middle + Vector3(0.0, 0.0, 0.4), middle + Vector3(0.0, 0.0, -30.0))
	assert_false(_hud.text.contains("[E]") or _view.use_near_door(), _hud.text)
	# A door in a wall that runs the other way.
	_put(OTHER, "dev_door", Vector2i(4, 4), 0.4, "", false, 3)
	_look(Vector3(4.3, 0.0, 4.5), Vector3(-30.0, 0.0, 4.5))
	assert_eq(_view._near_door(), OTHER)
