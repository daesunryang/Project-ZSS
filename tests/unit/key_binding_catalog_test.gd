extends TestCase
## The keys the settings screen may change (docs/11 §22.2): the catalog
## covers every key of CameraSettings and ClientPresentationSettings, each
## row drives the input action ClientInputActions binds to that key, and the
## rebinding rules (no shared key, Esc, the answer digits, the Windows key)
## keep the two resources' own key checks satisfied.


func after_each() -> void:
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)


func _defaults() -> Dictionary[String, Key]:
	return KeyBindingCatalog.read_keys(CameraSettings.new(), ClientPresentationSettings.new())


func test_the_catalog_covers_every_key_of_both_settings_resources_once() -> void:
	var camera: CameraSettings = CameraSettings.new()
	var presentation: ClientPresentationSettings = ClientPresentationSettings.new()
	var names: PackedStringArray = KeyBindingCatalog.setting_names()
	var camera_keys: PackedStringArray = []
	for property: Dictionary in camera.get_property_list():
		var name: String = str(property["name"])
		if name.ends_with("_key") and typeof(camera.get(name)) == TYPE_INT:
			camera_keys.append(name)
	assert_eq(camera_keys.size(), 8, "CameraSettings has eight keys: %s" % ", ".join(camera_keys))
	var presentation_keys: Dictionary[String, Key] = presentation.assigned_keys()
	assert_eq(names.size(), camera_keys.size() + presentation_keys.size(), "one row per key")
	for name: String in camera_keys:
		assert_true(names.has(name), "camera key in the catalog: " + name)
	for name: String in presentation_keys:
		assert_true(names.has(name), "presentation key in the catalog: " + name)
	for name: String in names:
		assert_eq(names.count(name), 1, "listed once: " + name)
		assert_false(KeyBindingCatalog.label_of(name).is_empty(), "has a Korean name: " + name)
		assert_true(KeyBindingCatalog.groups().has(KeyBindingCatalog.group_of(name)), "has a group: " + name)
	var defaults: Dictionary[String, Key] = _defaults()
	for name: String in presentation_keys:
		assert_eq(defaults[name], presentation_keys[name], "read from the presentation settings: " + name)
	assert_eq(defaults["move_forward_key"], camera.move_forward_key)
	assert_eq(defaults["camera_height_down_key"], camera.camera_height_down_key)


func test_each_row_drives_the_action_the_game_binds_to_that_key() -> void:
	var camera: CameraSettings = CameraSettings.new()
	var presentation: ClientPresentationSettings = ClientPresentationSettings.new()
	ClientInputActions.register(camera, presentation)
	var defaults: Dictionary[String, Key] = _defaults()
	for name: String in KeyBindingCatalog.setting_names():
		var action: StringName = KeyBindingCatalog.action_of(name)
		assert_true(InputMap.has_action(action), "%s drives %s" % [name, action])
		assert_eq(ClientInputActions.bound_key(action), defaults[name], "%s is bound to its key" % action)


func test_the_shipped_keys_follow_the_rules() -> void:
	assert_eq(KeyBindingCatalog.validate_keys(_defaults()), PackedStringArray())
	var shipped: Dictionary[String, Key] = KeyBindingCatalog.read_keys(CameraSettings.load_or_default(), ClientPresentationSettings.load_or_default())
	assert_eq(KeyBindingCatalog.validate_keys(shipped), PackedStringArray(), "the shipped .tres keys")
	assert_eq(shipped["npc_talk_end_key"], KEY_ESCAPE, "the conversation end key is the settings key by default")


func test_a_key_used_by_another_action_is_refused_with_its_name() -> void:
	var keys: Dictionary[String, Key] = _defaults()
	var result: Dictionary = KeyBindingCatalog.check_binding(keys, "drop_key", KEY_W)
	assert_false(bool(result["ok"]))
	assert_eq(str(result["conflict"]), "move_forward_key")
	assert_contains(str(result["message"]), "W 키는 이미 '앞으로'에 쓰고 있습니다")
	var same: Dictionary = KeyBindingCatalog.check_binding(keys, "move_forward_key", KEY_W)
	assert_true(bool(same["ok"]), "a key's own key is allowed")
	var free: Dictionary = KeyBindingCatalog.check_binding(keys, "drop_key", KEY_BACKSPACE)
	assert_true(bool(free["ok"]))
	assert_eq(str(free["message"]), "")


func test_esc_digits_and_the_windows_key_follow_their_rules() -> void:
	var keys: Dictionary[String, Key] = _defaults()
	var esc: Dictionary = KeyBindingCatalog.check_binding(keys, "drop_key", KEY_ESCAPE)
	assert_false(bool(esc["ok"]), "Esc opens the settings screen")
	assert_contains(str(esc["message"]), "Esc는 설정 화면을 여닫는 키")
	assert_true(bool(KeyBindingCatalog.check_binding(keys, "npc_talk_end_key", KEY_ESCAPE)["ok"]), "the conversation end key may stay Esc")
	var digit: Dictionary = KeyBindingCatalog.check_binding(keys, "consume_key", KEY_5)
	assert_false(bool(digit["ok"]), "digits choose answers")
	assert_contains(str(digit["message"]), "숫자 1~9")
	# The ten pieces use the ten digits (F-12): one is freed first.
	assert_contains(str(KeyBindingCatalog.check_binding(keys, "build_wall_key", KEY_9)["message"]), "울타리 문 고르기")
	keys["build_gate_key"] = KEY_KP_9
	keys["build_bed_key"] = KEY_KP_0
	assert_true(bool(KeyBindingCatalog.check_binding(keys, "build_wall_key", KEY_9)["ok"]), "build select keys may use a free digit")
	assert_true(bool(KeyBindingCatalog.check_binding(keys, "consume_key", KEY_0)["ok"]), "0 chooses no answer")
	assert_false(bool(KeyBindingCatalog.check_binding(keys, "drop_key", KEY_META)["ok"]), "the Windows key")
	assert_false(bool(KeyBindingCatalog.check_binding(keys, "drop_key", KEY_NONE)["ok"]))
	assert_false(bool(KeyBindingCatalog.check_binding(keys, "no_such_key", KEY_H)["ok"]))
	# Another settings key: Esc becomes an ordinary key, the new one is reserved.
	assert_false(bool(KeyBindingCatalog.check_binding(keys, "drop_key", KEY_F10, KEY_F10)["ok"]))


func test_validate_keys_names_each_problem() -> void:
	var keys: Dictionary[String, Key] = _defaults()
	keys["drop_key"] = keys["consume_key"]
	keys.erase("rest_key")
	keys["made_up_key"] = KEY_J
	var problems: String = "; ".join(KeyBindingCatalog.validate_keys(keys))
	assert_contains(problems, "drop_key")
	assert_contains(problems, "consume_key")
	assert_contains(problems, "rest_key is missing")
	assert_contains(problems, "made_up_key is not a key setting")


func test_any_set_the_rules_allow_satisfies_both_resources_checks() -> void:
	var camera: CameraSettings = CameraSettings.new()
	var presentation: ClientPresentationSettings = ClientPresentationSettings.new()
	var keys: Dictionary[String, Key] = _defaults()
	# Swap a camera key with a presentation key in two allowed steps.
	keys["move_forward_key"] = KEY_UP
	keys["drop_key"] = KEY_W
	keys["build_gate_key"] = KEY_KP_9
	keys["build_rotate_key"] = KEY_9
	keys["npc_talk_end_key"] = KEY_BACKSPACE
	assert_eq(KeyBindingCatalog.validate_keys(keys), PackedStringArray())
	KeyBindingCatalog.write_keys(keys, camera, presentation)
	assert_eq(camera.move_forward_key, KEY_UP)
	assert_eq(presentation.drop_key, KEY_W)
	assert_eq(presentation.npc_talk_end_key, KEY_BACKSPACE)
	assert_eq(camera.validate(), PackedStringArray())
	assert_eq(presentation.validate(), PackedStringArray())
	assert_eq(presentation.keys_shared_with(camera), PackedStringArray())
	assert_eq(KeyBindingCatalog.read_keys(camera, presentation), keys, "read back")
	# The shared loaded resources are untouched.
	assert_eq(CameraSettings.load_or_default().move_forward_key, KEY_W)


func test_key_names_round_trip_and_read_well() -> void:
	for key: Key in _defaults().values():
		assert_eq(KeyBindingCatalog.key_from_text(KeyBindingCatalog.key_to_text(key)), key, "round trip: " + KeyBindingCatalog.key_to_text(key))
	for key: Key in [KEY_KP_1, KEY_F12, KEY_SPACE, KEY_TAB, KEY_SEMICOLON, KEY_BRACKETLEFT, KEY_CTRL, KEY_ALT]:
		assert_eq(KeyBindingCatalog.key_from_text(KeyBindingCatalog.key_to_text(key)), key, "round trip: " + KeyBindingCatalog.key_to_text(key))
	assert_eq(KeyBindingCatalog.key_from_text(""), KEY_NONE)
	assert_eq(KeyBindingCatalog.key_from_text("not a key"), KEY_NONE)
	assert_eq(KeyBindingCatalog.key_label(KEY_ESCAPE), "Esc")
	assert_eq(KeyBindingCatalog.key_label(KEY_PERIOD), ".")
	assert_eq(KeyBindingCatalog.key_label(KEY_W), "W")
	assert_eq(KeyBindingCatalog.key_label(KEY_PAGEUP), "PageUp")
	assert_eq(KeyBindingCatalog.key_label(KEY_KP_1), "숫자패드 1")


func test_rebinding_an_action_replaces_its_key() -> void:
	ClientInputActions.register(CameraSettings.new(), ClientPresentationSettings.new())
	ClientInputActions.rebind_key(ClientInputActions.DROP, KEY_H, 0.2)
	var events: Array[InputEvent] = InputMap.action_get_events(ClientInputActions.DROP)
	assert_eq(events.size(), 1, "the old key is gone")
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_H)
	assert_eq(ClientInputActions.bound_key(ClientInputActions.DROP), KEY_H)
	ClientInputActions.rebind_key(&"settings_test_new_action", KEY_J, 0.2)
	assert_eq(ClientInputActions.bound_key(&"settings_test_new_action"), KEY_J, "a missing action is made")
	assert_eq(ClientInputActions.bound_key(&"settings_test_missing", KEY_K), KEY_K, "fallback for no action")
