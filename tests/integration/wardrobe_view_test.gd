extends TestCase
## C plan 3E-2 in a real (headless) client session: GameBootstrap with its
## ClientView against a real server. The wardrobe keys are driven through
## the real input actions: the wear key puts on / takes off the stack under
## the inventory cursor, the restore key takes everything off. The HUD marks
## worn items in Korean, results and local notices are shown, the own model
## and another client follow, nothing is sent for a stack that is not
## clothing, and no key reaches the game while the settings screen is open.
## What a real window shows is checked by tests/capture_wardrobe_ingame.gd.

const WORLD: String = "wardrobe_view_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const HERE: Vector3 = Vector3(1.0, 0.0, 2.0)
const OUTFIT: Dictionary = {"outer": "none", "top": "hoodie", "hat": "trail"}
const EPSILON: float = 0.0001

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null
var _held_actions: Array[StringName] = []
## True while the wear key is rebound: after_each puts the shared InputMap back.
var _rebound: bool = false


func before_each() -> void:
	GameLogger.set_capture(true)
	_cluster = null
	_session_root = null
	_world = null
	_held_actions = []


func after_each() -> void:
	if _rebound:
		ClientInputActions.rebind_key(ClientInputActions.WEAR_TOGGLE, ClientPresentationSettings.new().wear_toggle_key, CameraSettings.new().input_deadzone)
		_rebound = false
	for action: StringName in _held_actions:
		if InputMap.has_action(action):
			Input.action_release(action)
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


func _start_server() -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = HERE
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.character = CharacterSettings.new()
	_config.character.wardrobe_intent_rate_per_sec = 60.0
	_config.character.wardrobe_intent_burst = 60
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


## A player with a detailed look that carries `definitions`, made before its
## client joins (the inventory arrives with the join). Returns the item ids.
func _prepare(player_key: String, definitions: Array) -> Array[String]:
	var player: PlayerState = _world.join(player_key)
	var created: ActionResult = _world.create_character(player.player_id, "Mina", {"sex": "female"}, [], {"sex": "female", "base": {"height": 30}, "outfit": OUTFIT.duplicate()})
	assert_true(created.ok, "create: " + created.reason)
	var ids: Array[String] = []
	for definition_id: String in definitions:
		var item_id: String = _world.inventory.spawn_world_item(definition_id, 1, _world.cell_id_at(player.position), player.position)
		assert_true(_world.try_pickup(player.player_id, item_id).ok, "carry " + definition_id)
		ids.append(item_id)
	_world.leave(player.player_id)
	return ids


func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "WardrobeViewSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


## A real key event (pressed, then released) through the InputMap.
func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await tree.physics_frame
		await tree.physics_frame


func _press(action: StringName) -> void:
	await tree.physics_frame
	Input.action_press(action)
	_held_actions.append(action)
	await tree.physics_frame
	await tree.physics_frame
	Input.action_release(action)
	_held_actions.erase(action)
	await tree.physics_frame


func _pause(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


func _hud(view: ClientView) -> String:
	return (view.get_node("%InventoryLabel") as Label).text


func _notice(view: ClientView) -> String:
	var label: Label = view.get_node("%ConsumeResultLabel") as Label
	return label.text if label.visible else ""


func _select(view: ClientView, item_id: String) -> void:
	for step: int in range(8):
		if view.selected_item_id() == item_id:
			return
		await _press(ClientInputActions.SELECT_NEXT)
	assert_eq(view.selected_item_id(), item_id, "the cursor reached " + item_id)


## One wear/restore key press after the local flood guard has passed.
func _press_wardrobe(action: StringName) -> void:
	await _pause(ClientPresentationSettings.load_or_default().wear_min_interval_sec + 0.05)
	await _press(action)


func _wardrobe() -> WardrobeService:
	return _world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService


func _shown(actor: StyleAActor) -> Dictionary:
	var result: Dictionary = {"scale": actor.scale}
	for part: MeshInstance3D in actor._parts:
		if not part.visible:
			continue
		var weights: Array = []
		var mesh: ArrayMesh = part.mesh as ArrayMesh
		for index: int in mesh.get_blend_shape_count():
			if not str(mesh.get_blend_shape_name(index)) in SurvivorParts.SWAY.CHANNELS:
				weights.append(snappedf(part.get_blend_shape_value(index), EPSILON))
		var material: ShaderMaterial = part.material_override as ShaderMaterial
		result[str(part.name)] = [weights, material.get_shader_parameter("tint") if material != null else null]
	return result


func _fresh(look: Dictionary) -> Dictionary:
	var parts: SurvivorParts = SurvivorParts.create(str(look[SurvivorLook.KEY_SEX]))
	parts.apply(SurvivorLook.to_values(look))
	var shown: Dictionary = _shown(parts.actor)
	parts.actor.free()
	return shown


func _own_shown(view: ClientView, player_id: String) -> Dictionary:
	var parts: SurvivorParts = view._player_parts.get(player_id, null)
	return _shown(parts.actor) if parts != null else {}


# ------------------------------------------------------------ the view

func test_the_wardrobe_keys_dress_the_character_and_the_hud_follows() -> void:
	assert_true(_start_server(), "server started")
	var ids: Array[String] = _prepare("mina", ["wear_cap", "wear_beanie", "dev_water_bottle"])
	var cap: String = ids[0]
	var beanie: String = ids[1]
	var water: String = ids[2]
	var bootstrap: GameBootstrap = _start_session("mina")
	if bootstrap == null:
		return
	var network: NetworkService = bootstrap.get_network()
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "joined")
	var mina: String = network.client_state.local_player_id
	var observer: NetworkService = await _cluster.join_client("bob")
	if observer == null:
		fail("bob did not join")
		return
	var bob_mirror: ClientCharacterState = (observer.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule).client_state
	var start_look: Dictionary = CharacterNetModule.sendable_look(_world.get_player(mina).character)
	assert_true(await _wait(func() -> bool: return view._player_parts.get(mina, null) != null and _hud(view).contains("옷: 입기·벗기 [ 키 / 기본 복장 ] 키")), "own model and the wardrobe key line: " + _hud(view))
	assert_eq(_own_shown(view, mina), _fresh(start_look), "the starting outfit")
	var carried: int = network.client_state.inventory.size()

	# Wear the cap.
	await _select(view, cap)
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina) == {"hat": cap}), "the server put the cap on")
	assert_true(await _wait(func() -> bool: return _notice(view) == "옷을 입었습니다"), "result: " + _notice(view))
	assert_true(await _wait(func() -> bool: return _hud(view).contains("모자") and _hud(view).contains(ClientPresentationFormatter.WORN_MARK)), "the HUD marks it: " + _hud(view))
	assert_true(await _wait(func() -> bool: return _own_shown(view, mina) == _fresh(_wardrobe().display_look(mina))), "the own model wears the cap")
	assert_true(await _wait(func() -> bool: return bob_mirror.look(mina).get("outfit", {}).get("hat", "") == "cap"), "bob sees it")
	# Swap to the beanie, then take it off with the same key.
	await _select(view, beanie)
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina) == {"hat": beanie}), "swapped to the beanie")
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina).is_empty()), "the same key took it off")
	assert_true(await _wait(func() -> bool: return _notice(view) == "옷을 벗었습니다"), "result: " + _notice(view))
	assert_true(await _wait(func() -> bool: return _own_shown(view, mina) == _fresh(start_look)), "the starting hat again")
	assert_false(_hud(view).contains(ClientPresentationFormatter.WORN_MARK), "nothing marked")
	# Not clothing: a notice, nothing sent.
	var rejected: int = _cluster.server.rejected_intent_count()
	await _select(view, water)
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	assert_true(await _wait(func() -> bool: return _notice(view) == ClientPresentationFormatter.not_wearable_text()), "notice: " + _notice(view))
	await _press_wardrobe(ClientInputActions.WEAR_RESTORE)
	assert_true(await _wait(func() -> bool: return _notice(view) == ClientPresentationFormatter.nothing_worn_text()), "notice: " + _notice(view))
	await _settle()
	assert_eq(_cluster.server.rejected_intent_count(), rejected, "nothing was sent")
	# Restore: everything comes off at once.
	await _select(view, cap)
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina) == {"hat": cap}))
	await _press_wardrobe(ClientInputActions.WEAR_RESTORE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina).is_empty()), "restored")
	assert_true(await _wait(func() -> bool: return _notice(view) == "기본 복장으로 되돌렸습니다"), "result: " + _notice(view))
	assert_true(await _wait(func() -> bool: return bob_mirror.look(mina) == start_look), "bob sees the start again")
	# No game input while the settings screen is open.
	view.settings_menu().open()
	await _press_wardrobe(ClientInputActions.WEAR_TOGGLE)
	await _settle()
	assert_true(_wardrobe().worn_items(mina).is_empty(), "the key did not reach the game")
	# Rebinding through the settings: the hint names the new key at once and
	# the new key wears (a real key event through the InputMap).
	var bound: Dictionary = view.user_settings().try_bind_key("wear_toggle_key", KEY_F6)
	assert_true(bool(bound["ok"]), str(bound))
	_rebound = true
	assert_true(await _wait(func() -> bool: return _hud(view).contains("옷: 입기·벗기 F6 키 / 기본 복장 ] 키")), "the hint follows the rebind: " + _hud(view))
	view.settings_menu().close()
	await _select(view, cap)
	await _pause(ClientPresentationSettings.load_or_default().wear_min_interval_sec + 0.05)
	await _press_key(KEY_F6)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina) == {"hat": cap}), "F6 put the cap on")
	await _press_wardrobe(ClientInputActions.WEAR_RESTORE)
	assert_true(await _wait(func() -> bool: return _wardrobe().worn_items(mina).is_empty()), "restored again")
	assert_true(bool(view.user_settings().try_bind_key("wear_toggle_key", KEY_BRACKETLEFT)["ok"]), "the default key back")
	_rebound = false
	assert_true(await _wait(func() -> bool: return _hud(view).contains("옷: 입기·벗기 [ 키 / 기본 복장 ] 키")), "default hint again: " + _hud(view))
	# The start never changed and every item is still carried.
	assert_eq(network.client_state.inventory.size(), carried)
	assert_eq(_world.inventory.items_in_inventory(_world.get_player(mina).inventory_id).size(), 3)
	assert_eq(CharacterNetModule.sendable_look(_world.get_player(mina).character), start_look)
