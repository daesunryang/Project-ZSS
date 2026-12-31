extends TestCase
## What is heard of the guns (GunSounds, ReloadMotion.sounds; docs/11 §2.31): which
## sound, how loud, when and where. How it sounds is for people to judge.

const NOW: float = 100.0
const STEP_SEC: float = 1.0 / 60.0
const LOCAL: String = "player_000001"
const OTHER: String = "player_000002"
const PISTOL: String = "gun_k17_service"
const PUMP_GUN: String = "gun_sg6_pump"
## The user, 2026-12-31: the reload sounds more real, but not those of pistols and revolvers.
const AS_THEY_WERE: Array[FirearmDefinition.Kind] = [FirearmDefinition.Kind.PISTOL, FirearmDefinition.Kind.REVOLVER]
const PLAIN: PackedStringArray = ["click", "seat", "slam", "round"]
## Cloth, a pouch, loose rounds (the user, 2026-12-31: "소리 좀 더 리얼하게").
const HANDS: String = "hands_"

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


## `moving`: also what the hands do between the metal.
func _names(firearm_id: String, emptied: bool, rounds: int, moving: bool = false) -> PackedStringArray:
	var names: PackedStringArray = []
	for row: Array in ReloadMotion.new(firearm_id, true, emptied, rounds).sounds:
		if moving or not (row[1] as String).begins_with(HANDS):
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
	assert_eq(_names("gun_s24_marksman", true, 10), PackedStringArray(["rifle_out", "rifle_seat", "rifle_slam"]), "the catch")
	assert_eq(_names("gun_dr_semi_sniper", true, 10), PackedStringArray(["rifle_out", "rifle_seat", "ak_back", "ak_slam"]), "the handle")
	assert_eq(_names("gun_v9_compact", true, 25), PackedStringArray(["smg_out", "smg_seat", "smg_back"]), "stays open")
	assert_eq(_names("gun_t9_tactical", true, 36), PackedStringArray(["smg_out", "smg_seat", "smg_back", "smg_forward"]), "pushed home by the hand")
	assert_eq(_names("gun_q9_machine_pistol", true, 33), PackedStringArray(["smg_out", "smg_seat", "smg_slam"]), "a slide, but no pistol")
	assert_eq(_names(PUMP_GUN, true, 2), PackedStringArray(["pump_round", "pump_round", "pump_back", "pump_forward"]))
	assert_eq(_names(PUMP_GUN, false, 0), PackedStringArray(["pump_back", "pump_forward"]), "between two shots")
	assert_eq(_names("gun_l9_lever", true, 1), PackedStringArray(["bolt_round", "lever_back", "lever_forward"]))
	assert_eq(_names("gun_h7_bolt", false, 0), PackedStringArray(["bolt_click", "bolt_back", "bolt_forward", "bolt_shut"]), "turned, drawn, pushed, turned")
	assert_eq(_names("gun_s308_precision", true, 5), PackedStringArray(["rifle_out", "rifle_seat", "bolt_click", "bolt_back", "bolt_forward", "bolt_shut"]), "a bolt and a magazine")
	assert_eq(_names("gun_r6_service", true, 6), PackedStringArray(["click", "round", "seat"]), "out, all six at once, in")
	assert_eq(_names("gun_db_coach", true, 2), PackedStringArray(["double_click", "double_round", "double_seat"]))


## The user, 2026-12-31: "돌격 소총들만 좀 더 고쳐보자".
func test_the_assault_rifles_and_no_others_have_sounds_of_their_own() -> void:
	for id: String in _firearms.firearm_ids():
		var kind: String = _names(id, true, 1)[0].get_slice("_", 0)
		assert_eq(kind in ["ar", "kr"], _firearms.get_definition(id).kind == FirearmDefinition.Kind.ASSAULT_RIFLE, "%s: %s" % [id, kind])
	assert_eq(_names("gun_ars_short", true, 30), PackedStringArray(["ar_out", "ar_seat", "ar_slam"]), "the catch")
	assert_eq(_names("gun_kr62_rifle", true, 30), PackedStringArray(["kr_out", "kr_seat", "kr_back", "kr_slam"]), "the handle")


func test_between_the_metal_the_hands_are_heard_moving() -> void:
	assert_eq(_names("gun_ars_short", false, 12, true), PackedStringArray(["hands_down", "ar_out", "hands_pouch", "ar_seat", "hands_up"]))
	assert_eq(_names("gun_ars_short", true, 30, true), PackedStringArray(["hands_down", "ar_out", "hands_pouch", "ar_seat", "hands_up", "ar_slam"]), "one move with the catch")
	assert_eq(_names(PUMP_GUN, false, 5, true), PackedStringArray(["hands_down", "hands_shells", "pump_round", "pump_round", "pump_round", "pump_round", "hands_shells", "pump_round", "hands_up"]), "by the handful")
	assert_eq(_names("gun_l9_lever", false, 1, true), PackedStringArray(["hands_down", "hands_shells", "bolt_round", "hands_up"]), "the right hand too")
	assert_eq(_names("gun_s308_precision", true, 5, true)[2], "hands_pouch", "a bolt and a magazine")
	assert_eq(_names(PUMP_GUN, false, 0, true), _names(PUMP_GUN, false, 0), "nothing between two shots")
	for id: String in [PISTOL, "gun_r6_service"]:
		assert_eq(_names(id, true, 6, true), _names(id, true, 6), "%s: as it was" % id)
	assert_eq(ReloadMotion.new("gun_ars_short", true, false, 0, Vector3(0.0, 0.05, 0.0)).sounds.size(), 1, "something is put on: one click")


func test_every_sound_of_the_hands_is_there_and_loudest_when_it_should_be() -> void:
	var known: Dictionary[String, bool] = {}
	for id: String in _firearms.firearm_ids():
		var as_it_was: bool = AS_THEY_WERE.has(_firearms.get_definition(id).kind)
		for rounds: int in [1, 0] if GunParts.BY_HAND.has(GunParts.action_of(id)) else [1]:
			for emptied: bool in [false, true]:
				var before: float = 0.0
				for row: Array in ReloadMotion.new(id, true, emptied, rounds).sounds:
					assert_true(float(row[0]) >= before and float(row[0]) < 1.0, "%s: one after the other" % id)
					assert_eq(PLAIN.has(row[1]), as_it_was, "%s: %s" % [id, row[1]])
					before = row[0]
					known[row[1]] = true
	for sound: String in known:
		var heard: AudioStreamRandomizer = GunSounds.stream(sound) as AudioStreamRandomizer
		for take: int in heard.streams_count:
			var row: Vector2 = _loudest(heard.get_stream(take))
			if sound.begins_with(HANDS):
				assert_true(heard.get_stream(take).get_length() < 0.6 and row.y > 0.02 and row.y < 0.15, "%s %d: under the metal (%.2f)" % [sound, take, row.y])
				continue
			assert_true(heard.get_stream(take).get_length() < 0.6 and row.y > 0.05, "%s %d: short, and to be heard (%.2f)" % [sound, take, row.y])
			# A magazine lets go with one click and comes out with another.
			assert_true(absf(row.x - GunSounds.lead_sec(sound)) < (0.08 if sound.ends_with(GunSounds.OUT) else 0.03), "%s %d: loudest after %.3f s" % [sound, take, row.x])


## [seconds into it, how loud] of the loudest 10 ms.
func _loudest(stream: AudioStream) -> Vector2:
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start()
	var rate: float = AudioServer.get_mix_rate()
	var frames: PackedVector2Array = playback.mix_audio(1.0, int(rate * 0.45))
	var step: int = int(rate * 0.01)
	var most: Vector2 = Vector2.ZERO
	for from: int in range(0, frames.size() - step, step / 2):
		var sum: float = 0.0
		for index: int in range(from, from + step):
			sum += frames[index].x * frames[index].x
		if sqrt(sum / step) > most.y:
			most = Vector2((from + step * 0.5) / rate, sqrt(sum / step))
	return most


func test_it_is_heard_the_moment_the_hand_does_it() -> void:
	for id: String in [PISTOL, "gun_s24_marksman", "gun_cr7_carbine", "gun_kr62_rifle", "gun_h7_bolt", PUMP_GUN]:
		var gun: FirearmDefinition = _firearms.get_definition(id)
		var plan: ReloadMotion = ReloadMotion.new(id, id != PISTOL, true, gun.magazine_size)
		if plan.out_to < INF:
			assert_true(plan.sounds.any(func(row: Array) -> bool: return is_equal_approx(row[0], plan.out_to) and (row[1] as String).ends_with("seat")), "%s: the magazine is in" % id)
		var parts: SurvivorParts = SurvivorParts.create("male")
		_in_tree(parts.actor)
		parts.follow_clips()
		var clock: Array[float] = [0.0]
		var heard: Array[Array] = []
		parts.actor.gun_handled.connect(func(sound: String, _at: Vector3) -> void: heard.append([clock[0] + GunSounds.lead_sec(sound), sound]))
		parts.actor.show_firearm(id)
		parts.actor.start_reload(gun.reload_sec, true, gun.magazine_size)
		while clock[0] < gun.reload_sec:
			parts.actor.get_node("AimPose")._process(STEP_SEC)
			clock[0] += STEP_SEC
		assert_eq(heard.size(), plan.sounds.size(), id)
		# One that is loudest later begins earlier: by name, not in the order they begin.
		var by_name: Callable = func(one: Array, other: Array) -> bool: return one[1] < other[1] or one[1] == other[1] and one[0] < other[0]
		var planned: Array[Array] = plan.sounds.duplicate()
		planned.sort_custom(by_name)
		heard.sort_custom(by_name)
		for index: int in mini(heard.size(), planned.size()):
			var at_sec: float = float(planned[index][0]) * gun.reload_sec
			assert_eq(heard[index][1], planned[index][1], id)
			assert_true(absf(float(heard[index][0]) - at_sec) < STEP_SEC * 1.5, "%s: %s at %.2f s, heard at %.2f s" % [id, planned[index][1], at_sec, heard[index][0]])


func test_the_metal_is_heard_whole_and_a_pistol_as_it_was() -> void:
	_sounds.handling("rifle_seat", Vector3.ZERO)
	_sounds.handling("seat", Vector3.ZERO)
	_sounds.shot(_firearms.get_definition("gun_ars_short"), false, Vector3.ZERO, NOW)
	var dulled: Array = _sounds.get_children().slice(0, 3).map(func(voice: AudioStreamPlayer3D) -> float: return voice.attenuation_filter_db)
	var engine: AudioStreamPlayer3D = _in_tree(AudioStreamPlayer3D.new()) as AudioStreamPlayer3D
	assert_eq(dulled, [0.0, engine.attenuation_filter_db, engine.attenuation_filter_db])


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
