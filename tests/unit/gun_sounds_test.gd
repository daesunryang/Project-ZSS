extends TestCase
## What is heard of the guns (GunSounds, ReloadMotion.sounds; docs/11 §2.31): which
## sound, how loud, when and where. How it sounds is for people to judge.

const NOW: float = 100.0
const STEP_SEC: float = 1.0 / 60.0
const LOCAL: String = "player_000001"
const OTHER: String = "player_000002"
const PISTOL: String = "gun_k17_service"
const PUMP_GUN: String = "gun_sg6_pump"

static var _firearms: FirearmCatalog = null

var _sounds: GunSounds = null
var _nodes: Array[Node] = []


func before_each() -> void:
	if _firearms == null:
		_firearms = FirearmCatalog.load_directory()
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	_sounds = _in_tree(GunSounds.new()) as GunSounds


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _in_tree(node: Node) -> Node:
	tree.root.add_child(node)
	_nodes.append(node)
	return node


func _names(firearm_id: String, emptied: bool, rounds: int) -> PackedStringArray:
	var names: PackedStringArray = []
	for row: Array in ReloadMotion.new(firearm_id, true, emptied, rounds).sounds:
		names.append(row[1])
	return names


func test_every_gun_has_a_sound_of_its_own_kind() -> void:
	for id: String in _firearms.firearm_ids():
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		var heard: AudioStreamRandomizer = GunSounds.stream(GunSounds.shot_name(firearm, false)) as AudioStreamRandomizer
		assert_true(heard.streams_count >= 2, "%s: not the same recording every time" % id)
		assert_true(heard.get_stream(0).get_length() > 1.0, "%s rings out" % id)
		if firearm.slots.has("muzzle"):
			var hushed: AudioStreamRandomizer = GunSounds.stream(GunSounds.shot_name(firearm, true)) as AudioStreamRandomizer
			assert_true(hushed.streams_count >= 2 and hushed.get_stream(0).get_length() < 0.6, "%s with a suppressor" % id)
	var names: Dictionary[String, bool] = {}
	for id: String in ["gun_k17_service", "gun_v9_compact", "gun_k45_military", "gun_c45_smg", "gun_r6_service", "gun_ars_short", "gun_kr62_rifle", "gun_h7_bolt", "gun_s24_marksman", "gun_l9_lever", "gun_sg6_pump", "gun_db_coach"]:
		names[GunSounds.shot_name(_firearms.get_definition(id), false)] = true
	assert_eq(names.size(), 12, "twelve kinds are told apart by ear")


func test_long_guns_that_share_a_sound_differ_in_height() -> void:
	var kept: PackedStringArray = ["pistol_9mm", "smg_9mm", "pistol_45", "revolver_357"]
	var heard: Dictionary[String, bool] = {}
	for id: String in _firearms.firearm_ids():
		var sound: String = GunSounds.shot_name(_firearms.get_definition(id), false)
		if kept.has(sound):
			assert_eq(GunSounds.pitch_of(id), 1.0, "%s: left as it was" % id)
			continue
		var row: String = "%s %.2f" % [sound, GunSounds.pitch_of(id)]
		assert_false(heard.has(row), "%s: no other gun sounds just so" % id)
		heard[row] = true
	_sounds.shot(_firearms.get_definition("gun_tl_longshot"), false, Vector3.ZERO, NOW)
	var voice: AudioStreamPlayer3D = _sounds.get_child(0) as AudioStreamPlayer3D
	assert_true(is_equal_approx(voice.pitch_scale, GunSounds.pitch_of("gun_tl_longshot")), "and it is played so")


func test_what_the_zombies_hear_farther_is_louder() -> void:
	var pistol: FirearmDefinition = _firearms.get_definition(PISTOL)
	var rifle: FirearmDefinition = _firearms.get_definition("gun_tl_longshot")
	var hushed: FirearmDefinition = _firearms.fitted(PISTOL, ["att_suppressor_pistol"])
	assert_true(GunSounds.level_db(rifle.noise_loudness) > GunSounds.level_db(pistol.noise_loudness) + 3.0)
	assert_true(GunSounds.level_db(hushed.noise_loudness) < GunSounds.level_db(pistol.noise_loudness) - 6.0)
	assert_true(GunSounds.level_db(rifle.noise_loudness) <= 0.0, "nothing is torn")


func test_a_shot_far_away_is_seen_before_it_is_heard() -> void:
	var firearm: FirearmDefinition = _firearms.get_definition(PISTOL)
	var camera: Camera3D = _in_tree(Camera3D.new()) as Camera3D
	camera.make_current()
	_sounds.shot(firearm, false, Vector3(0.0, 0.0, -4.0), NOW)
	assert_eq(_sounds.playing_count(), 1, "at once beside it")
	_sounds.shot(firearm, false, Vector3(0.0, 0.0, -103.0), NOW)
	_sounds.update(NOW + 0.28)
	assert_eq(_sounds.playing_count(), 1, "still on its way")
	_sounds.update(NOW + 0.31)
	assert_eq(_sounds.playing_count(), 2, "343 m in a second")


func test_a_long_burst_needs_no_more_players() -> void:
	var firearm: FirearmDefinition = _firearms.get_definition("gun_v9_compact")
	for index: int in range(GunSounds.VOICES * 3):
		_sounds.shot(firearm, false, Vector3.ZERO, NOW)
	assert_eq(_sounds.playing_count(), GunSounds.VOICES)
	assert_eq(_sounds.get_child_count(), GunSounds.VOICES)


func test_the_hands_are_heard_doing_what_they_do() -> void:
	assert_eq(_names(PISTOL, false, 12), PackedStringArray(["click", "seat"]), "a round is left: nobody touches the slide")
	assert_eq(_names(PISTOL, true, 17), PackedStringArray(["click", "seat", "slam"]))
	assert_eq(_names("gun_ars_short", true, 30), PackedStringArray(["click", "seat", "slam"]), "the catch")
	assert_eq(_names("gun_kr62_rifle", true, 30), PackedStringArray(["click", "seat", "back", "slam"]), "the handle")
	assert_eq(_names(PUMP_GUN, true, 2), PackedStringArray(["round", "round", "back", "forward"]))
	assert_eq(_names(PUMP_GUN, false, 0), PackedStringArray(["back", "forward"]), "between two shots")
	assert_eq(_names("gun_h7_bolt", false, 0), PackedStringArray(["click", "back", "forward", "click"]), "turned, drawn, pushed, turned")
	assert_eq(_names("gun_r6_service", true, 6), PackedStringArray(["click", "round", "seat"]), "out, all six at once, in")
	assert_eq(_names("gun_db_coach", true, 2), PackedStringArray(["click", "round", "seat"]))
	for id: String in _firearms.firearm_ids():
		for emptied: bool in [false, true]:
			var before: float = 0.0
			for row: Array in ReloadMotion.new(id, true, emptied, 1).sounds:
				assert_true(float(row[0]) >= before and float(row[0]) < 1.0, "%s: one after the other" % id)
				assert_not_null(GunSounds.stream(row[1]))
				before = row[0]


func test_a_survivor_who_reloads_is_heard_at_the_gun() -> void:
	var parts: SurvivorParts = SurvivorParts.create("male")
	_in_tree(parts.actor)
	parts.follow_clips()
	parts.actor.position = Vector3(3.0, 0.0, 0.0)
	var heard: Array[Array] = []
	parts.actor.gun_handled.connect(func(sound: String, at: Vector3) -> void: heard.append([sound, at]))
	parts.actor.show_firearm(PISTOL)
	parts.actor.start_reload(2.0, true, 17)
	for step: int in range(150):
		parts.actor.get_node("AimPose")._process(STEP_SEC)
		parts.actor._animation.advance(STEP_SEC)
	assert_eq(heard.map(func(row: Array) -> String: return row[0]), ["click", "seat", "slam"])
	for row: Array in heard:
		assert_true((row[1] as Vector3).distance_to(Vector3(3.0, 1.2, 0.0)) < 1.0, "at the gun: %s" % row[1])


func test_a_pulled_trigger_on_an_empty_gun_clicks_once() -> void:
	var actor: StyleAActor = SurvivorParts.create("male").actor
	_in_tree(actor)
	var view: FirearmView = _in_tree(FirearmView.new(_firearms, FirearmSettings.new(), func(id: String) -> StyleAActor: return actor if id == LOCAL else null)) as FirearmView
	view.follow(LOCAL)
	var gun: FirearmDefinition = _firearms.get_definition("gun_ars_short")
	assert_true(view.wants_shot(true, true, gun, NOW))
	view.refused(FirearmService.REASON_MAGAZINE_EMPTY, NOW)
	assert_eq(view.sounds.playing_count(), 1)
	assert_true(view.wants_shot(false, true, gun, NOW + 1.0), "the trigger is still held")
	view.refused(FirearmService.REASON_MAGAZINE_EMPTY, NOW + 1.0)
	assert_eq(view.sounds.playing_count(), 1, "the hammer has fallen already")
	assert_true(view.wants_shot(true, true, gun, NOW + 2.0))
	view.refused(FirearmService.REASON_RELOADING, NOW + 2.0)
	assert_eq(view.sounds.playing_count(), 1)


func test_somebody_else_is_heard_reloading() -> void:
	var actor: StyleAActor = SurvivorParts.create("male").actor
	_in_tree(actor)
	var view: FirearmView = _in_tree(FirearmView.new(_firearms, FirearmSettings.new(), func(_id: String) -> StyleAActor: return actor)) as FirearmView
	view.on_event({
		ClientFirearmState.KEY_EVENT_TYPE: ClientFirearmState.EVENT_RELOAD_STARTED, ClientFirearmState.KEY_ATTACKER_ID: OTHER, ClientFirearmState.KEY_FIREARM_ID: PISTOL,
		ClientFirearmState.KEY_POSITION: Vector3.ZERO, ClientFirearmState.KEY_DURATION: 2.0, ClientFirearmState.KEY_ROUNDS: 5,
	}, NOW)
	for step: int in range(60):
		actor.get_node("AimPose")._process(STEP_SEC)
	assert_eq(view.sounds.playing_count(), 1, "the magazine is out")


func test_everybody_hears_a_shot_that_was_told() -> void:
	var view: FirearmView = _in_tree(FirearmView.new(_firearms, FirearmSettings.new(), func(_id: String) -> StyleAActor: return null)) as FirearmView
	view.on_event({
		ClientFirearmState.KEY_EVENT_TYPE: ClientFirearmState.EVENT_SHOT, ClientFirearmState.KEY_ATTACKER_ID: OTHER, ClientFirearmState.KEY_FIREARM_ID: PISTOL,
		ClientFirearmState.KEY_POSITION: Vector3(2.0, 0.0, 0.0), ClientFirearmState.KEY_AIM_YAW: 0.0, ClientFirearmState.KEY_PELLETS: [],
	}, NOW)
	assert_eq(view.sounds.playing_count(), 1)
