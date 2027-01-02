extends TestCase
## The crafting window inside a real (headless) client session (F-8, docs/11
## §2.32): GameBootstrap with its ClientView against a real server. Keys go
## through the engine's input. The window alone:
## tests/unit/crafting_window_test.gd. What a real window shows:
## art/samples/crafting/.

const WORLD: String = "crafting_view_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const FIRE_TILE: Vector2i = Vector2i(6, 5)
const BENCH_TILE: Vector2i = Vector2i(4, 5)
const QUICK: String = "salad"
const QUICK_SEC: float = 1.0
const SLOW: String = "melee_spear"

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null
var _view: ClientView = null
var _window: CraftingWindow = null
var _network: NetworkService = null
var _player_id: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = SPAWN
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.building = BuildingSettings.new()
	var shipped: RecipeCatalog = _config.recipes
	_config.recipes = RecipeCatalog.new()
	for recipe: RecipeDefinition in shipped.all():
		var own: RecipeDefinition = recipe.duplicate() as RecipeDefinition
		if own.recipe_id == QUICK:
			own.work_sec = QUICK_SEC
		_config.recipes.add(own)
	for recipe_id: String in ["repair_metal", "dismantle_gun"]:
		var own: RecipeDefinition = shipped.get_recipe(recipe_id).duplicate() as RecipeDefinition
		own.work_sec = QUICK_SEC
		_config.recipes.add(own)
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	_world.seed_new_world(_config.dev_seed)
	assert_eq(_cluster.start_server(_world, null), OK)
	_session_root = null


func after_each() -> void:
	if InputMap.has_action(ClientInputActions.MOVE_FORWARD):
		Input.action_release(ClientInputActions.MOVE_FORWARD)
	for key: Key in [KEY_TAB, KEY_ESCAPE]:
		_send_key(key, false)
	Input.flush_buffered_events()
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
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


func _ticks(count: int) -> void:
	for tick: int in range(count):
		await tree.physics_frame


func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(key: Key) -> void:
	await tree.physics_frame
	_send_key(key, true)
	await _ticks(2)
	_send_key(key, false)
	await _ticks(2)


## A session whose player is in the world.
func _start() -> bool:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "CraftingViewSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=crafter"])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return false
	_view = bootstrap.get_client_view() as ClientView
	_window = _view.crafting_window()
	_network = bootstrap.get_network()
	assert_true(await _wait(func() -> bool: return _network.client_state.players.has(_network.client_state.local_player_id)), "the session joined")
	_player_id = _network.client_state.local_player_id
	return not _player_id.is_empty()


func _crafting() -> CraftingService:
	return _world.get_system(CraftingService.SYSTEM_ID) as CraftingService


func _bag() -> String:
	return _world.get_player(_player_id).inventory_id


func _mirrored() -> Dictionary[String, int]:
	var carried: Dictionary[String, int] = {}
	for row: Dictionary in _network.client_state.inventory:
		carried[row["definition_id"]] = int(carried.get(row["definition_id"], 0)) + int(row["quantity"])
	return carried


## The player carries exactly `units`, and its client knows.
func _carry(units: Dictionary[String, int]) -> void:
	var offer: Array = []
	for item: ItemInstance in _world.inventory.items_in_inventory(_bag()):
		offer.append({InventoryService.OFFER_ITEM_ID: item.item_instance_id, InventoryService.OFFER_QUANTITY: item.quantity})
	if not offer.is_empty():
		assert_true(_world.inventory.take_items(_bag(), offer).ok, "setup: empty the bag")
	if not units.is_empty():
		assert_true(_world.inventory.add_items(_bag(), units).ok, "setup: " + str(units))
	assert_true(await _wait(func() -> bool: return _mirrored() == units), "setup: the client carries " + str(units))
	await _ticks(2)


func _all_for(recipe: RecipeDefinition) -> Dictionary[String, int]:
	var units: Dictionary[String, int] = recipe.ingredients.duplicate()
	if not recipe.any_tool_of.is_empty():
		units[recipe.any_tool_of[0]] = 1
	return units


func _button(node_name: String) -> Button:
	return _window.find_child(node_name, true, false) as Button


func _hurt(amount: float) -> void:
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	assert_true(survival.apply_damage(_player_id, DamageInput.create("zombie_000001", BodyPart.Part.LEFT_ARM, Wound.Type.BRUISE, amount)).ok, "setup: hurt")


func _notice() -> String:
	var label: Label = _view.get_node("%ConsumeResultLabel") as Label
	return label.text if label.visible else ""


# ------------------------------------------------------------ tests

func test_the_window_opens_over_the_game_and_a_salad_is_made_with_it() -> void:
	if not await _start():
		return
	await _carry(_all_for(_config.recipes.get_recipe(QUICK)))
	# The walk key is still held when the window opens: the character stops.
	Input.action_press(ClientInputActions.MOVE_FORWARD)
	assert_true(await _wait(func() -> bool: return _world.get_player(_player_id).position.distance_to(SPAWN) > 0.3), "the character walks")
	await _tap(KEY_TAB)
	assert_true(_window.is_open(), "Tab opened the window")
	assert_false(_view.is_game_input_enabled(), "no game input while it is open")
	await _ticks(SETTLE_TICKS)
	var stopped: Vector3 = _world.get_player(_player_id).position
	await _ticks(SETTLE_TICKS)
	assert_eq(_world.get_player(_player_id).position, stopped, "the character stopped although the key is held")
	Input.action_release(ClientInputActions.MOVE_FORWARD)

	_window.choose(QUICK)
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled, "it can be made")
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return _button(CraftingWindow.NODE_STOP).is_visible_in_tree()), "a bar and a stop button")
	# The work goes on behind a closed window.
	await _tap(KEY_TAB)
	assert_false(_window.is_open(), "Tab closed it, it did not open again")
	assert_true(_view.is_game_input_enabled(), "the game has the keys again")
	assert_true((_window.find_child(CraftingWindow.NODE_HUD, true, false) as Control).visible, "the small bar stays")
	assert_true(await _wait(func() -> bool: return _mirrored() == ({QUICK: 1} as Dictionary[String, int])), "the salad is in the bag")
	assert_true(await _wait(func() -> bool: return _notice() == "샐러드 완성"), "and it is told: " + _notice())
	await _ticks(2)
	assert_false((_window.find_child(CraftingWindow.NODE_HUD, true, false) as Control).visible, "nothing is made any more")


## F-10: the player is told that a weapon broke, finds it in the second list
## and repairs it there.
func test_a_weapon_that_broke_is_told_and_repaired_in_the_window() -> void:
	if not await _start():
		return
	await _carry({"melee_hatchet": 1, "melee_hammer": 1, "scrap_metal": 4})
	var hatchet: String = ConstructionTestKit.stacks(_world, _world.get_player(_player_id), "melee_hatchet")[0]
	assert_true(_world.inventory.set_item_condition(_bag(), hatchet, 0.01).ok)
	await _ticks(SETTLE_TICKS)
	assert_eq(_notice(), "", "a worn one is not told")
	assert_true(_world.inventory.set_item_condition(_bag(), hatchet, 0.0).ok)
	assert_true(await _wait(func() -> bool: return _notice() == "손도끼가 부서졌습니다"), "told: " + _notice())
	assert_true((_view.get_node("%InventoryLabel") as Label).text.contains("손도끼 부서짐"), "and seen in the bag")
	await _tap(KEY_TAB)
	_button(CraftingWindow.NODE_REPAIR_TAB).pressed.emit()
	await _ticks(2)
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled, "it can be repaired")
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return _notice() == "손도끼 수리 완료"), "told: " + _notice())
	assert_eq(_world.inventory.get_item(hatchet).condition, 0.5)
	assert_true(await _wait(func() -> bool: return _mirrored() == ({"melee_hatchet": 1, "melee_hammer": 1} as Dictionary[String, int])), "the scrap metal is gone")
	# One that comes broken into the bag did not break now.
	(_view.get_node("%ConsumeResultLabel") as Label).visible = false
	assert_true(_world.inventory.set_item_condition(_bag(), hatchet, 0.0).ok)
	assert_true(await _wait(func() -> bool: return not _notice().is_empty()), "setup: broken again")
	assert_true(_world.inventory.drop_item(_bag(), hatchet, _world.cell_id_at(SPAWN), SPAWN).ok)
	assert_true(await _wait(func() -> bool: return not _mirrored().has("melee_hatchet")), "setup: put down")
	await _ticks(2)
	(_view.get_node("%ConsumeResultLabel") as Label).visible = false
	_network.request_pickup(hatchet)
	assert_true(await _wait(func() -> bool: return _mirrored().has("melee_hatchet")), "setup: picked up")
	await _ticks(2)
	assert_false(_notice().contains("부서졌습니다"), _notice())


## F-18: a gun of the bag becomes parts, in the last list.
func test_a_gun_is_taken_apart_in_the_window() -> void:
	if not await _start():
		return
	await _carry({"gun_k17_service": 1, "melee_wrench": 1})
	await _tap(KEY_TAB)
	_button(CraftingWindow.NODE_DISMANTLE_TAB).pressed.emit()
	await _ticks(2)
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled, "it can be taken apart")
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return _notice() == "K17 제식 권총 분해 완료"), "told: " + _notice())
	assert_true(await _wait(func() -> bool: return _mirrored() == ({"melee_wrench": 1, "firearm_parts": 2} as Dictionary[String, int])), "parts are in the bag")
	assert_false(_button(CraftingWindow.NODE_MAKE).is_visible_in_tree(), "no gun is left")


func test_a_refusal_is_told_and_the_stop_button_stops() -> void:
	if not await _start():
		return
	await _carry(_all_for(_config.recipes.get_recipe(SLOW)))
	_window.open()
	_window.choose(SLOW)
	await _ticks(2)
	_window.start_requested.emit("stew", "")
	var message: Label = _window.find_child(CraftingWindow.NODE_MESSAGE, true, false) as Label
	assert_true(await _wait(func() -> bool: return message.text == "가까이에 타는 모닥불이 없습니다"), "the server's reason: " + message.text)
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return _button(CraftingWindow.NODE_STOP).is_visible_in_tree()), "at work")
	assert_eq(message.text, "", "an accepted request clears it")
	_button(CraftingWindow.NODE_STOP).pressed.emit()
	assert_true(await _wait(func() -> bool: return _button(CraftingWindow.NODE_MAKE).is_visible_in_tree()), "stopped")
	assert_true(_crafting().rows().is_empty())
	assert_eq(message.text, "제작을 그만뒀습니다")


## The stop button and the last tick of the work cross on the way.
func test_a_stop_that_comes_too_late_says_nothing() -> void:
	if not await _start():
		return
	_window.open()
	_window.show_message("샐러드 완성")
	var answers: Array[String] = []
	var module: CraftingNetModule = _network.get_module(CraftingNetModule.MODULE_NAME) as CraftingNetModule
	module.craft_result.connect(func(_id: int, _ok: bool, reason: String) -> void: answers.append(reason))
	module.request_stop()
	assert_true(await _wait(func() -> bool: return not answers.is_empty()))
	assert_eq(answers, [CraftingService.REASON_NOT_CRAFTING] as Array[String])
	assert_eq((_window.find_child(CraftingWindow.NODE_MESSAGE, true, false) as Label).text, "샐러드 완성")


func test_the_window_closes_when_the_player_is_hit_and_when_it_dies() -> void:
	if not await _start():
		return
	await _carry(_all_for(_config.recipes.get_recipe(SLOW)))
	# Hit while only looking.
	_window.open()
	_hurt(1.0)
	assert_true(await _wait(func() -> bool: return not _window.is_open()), "a hit closes it")
	# Hit at work: that stops, too.
	_window.open()
	_window.choose(SLOW)
	await _ticks(2)
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return not _crafting().rows().is_empty()), "at work")
	_hurt(1.0)
	assert_true(await _wait(func() -> bool: return not _window.is_open() and _notice() == "공격을 받아 제작이 멈췄습니다"), "closed and told: " + _notice())
	assert_true(_view.is_game_input_enabled(), "the player can run")
	# Dead: it cannot be opened at all.
	_hurt(10000.0)
	var survival: ClientSurvivalState = (_network.get_module(SurvivalNetModule.MODULE_NAME) as SurvivalNetModule).client_state
	assert_true(await _wait(func() -> bool: return not survival.is_alive(_player_id)), "dead")
	await _ticks(2)
	await _tap(KEY_TAB)
	assert_false(_window.is_open(), "the dead make nothing")


func test_escape_closes_the_window_and_nothing_else() -> void:
	if not await _start():
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ESCAPE)
	assert_false(_window.is_open())
	assert_false(_view.settings_menu().is_open(), "the settings screen stays closed")
	await _tap(KEY_ESCAPE)
	assert_true(_view.settings_menu().is_open(), "the next Esc opens it")
	await _tap(KEY_TAB)
	assert_false(_window.is_open(), "not over the settings screen")


## Every recipe with everything, with one unit less of each ingredient, with
## no tool and with nothing, away from a fire and a workbench and at both: the
## window says what the server answers.
func test_the_window_says_what_the_server_answers() -> void:
	if not await _start():
		return
	_window.open()
	var checked: int = 0
	for at_fire: bool in [false, true]:
		if at_fire:
			var placed: ActionResult = (_world.get_system(BuildingService.SYSTEM_ID) as BuildingService).place_completed_structure(_world, "campfire", FIRE_TILE, 0)
			assert_true(placed.ok, "setup: " + placed.reason)
			var bench: ActionResult = (_world.get_system(BuildingService.SYSTEM_ID) as BuildingService).place_completed_structure(_world, "workbench", BENCH_TILE, 0)
			assert_true(bench.ok, "setup: " + bench.reason)
			assert_true(await _wait(func() -> bool: return _view._build_presentation.is_burning_fire_near() and _view._build_presentation.is_workbench_near()), "the client sees the fire burn and the bench stand")
		for recipe: RecipeDefinition in _config.recipes.all():
			if at_fire and not recipe.group.is_empty() and not recipe.needs_bench:
				# Rounds are the same with and without a fire: looked at once.
				continue
			var everything: Dictionary[String, int] = _all_for(recipe)
			var cases: Array[Dictionary] = [everything, {} as Dictionary[String, int]]
			for item_id: String in everything:
				if recipe.needs_bench and not at_fire:
					# Away from the bench whatever else is missing says nothing.
					break
				var less: Dictionary[String, int] = everything.duplicate()
				less[item_id] -= 1
				if less[item_id] == 0:
					less.erase(item_id)
				cases.append(less)
			for units: Dictionary[String, int] in cases:
				await _carry(units)
				var said: String = _window.missing_for(recipe)
				var answer: ActionResult = _crafting().try_start(_world, _player_id, recipe.recipe_id)
				assert_eq(said, answer.reason, "%s with %s, fire %s" % [recipe.recipe_id, units, at_fire])
				if answer.ok:
					_crafting().try_stop(_world, _player_id)
				checked += 1
	assert_eq(checked, 2 * (12 * 2 + 5 + 4 + 4 + 3 + 2 + 2 + 2 + 2 + 3 + 3 + 3 + 1) + 7 * 6 + 26 * 5 + 9 * 6 + 35 * 2, "every case was looked at")
	# The wood burns up: the campfire is still there, but nothing cooks on it.
	var definition: StructureDefinition = _config.structures.get_definition("campfire")
	_world.clock.world_time_sec += float(definition.fuel_unit_sec) * float(definition.fuel_capacity)
	assert_true(await _wait(func() -> bool: return not _view._build_presentation.is_burning_fire_near()), "the client sees that the fire is out")
	await _carry(_all_for(_config.recipes.get_recipe("jam")))
	assert_eq(_window.missing_for(_config.recipes.get_recipe("jam")), CraftingRules.REASON_FIRE_OUT)
	assert_eq(_crafting().try_start(_world, _player_id, "jam").reason, CraftingRules.REASON_FIRE_OUT)


## Somebody else cooks at the fire: the pot stands on it and it sizzles, but
## neither the bar nor the notices of this player say anything.
func test_what_somebody_else_makes_is_seen_and_not_told() -> void:
	if not await _start():
		return
	var fire_id: String = str((_world.get_system(BuildingService.SYSTEM_ID) as BuildingService).place_completed_structure(_world, "campfire", FIRE_TILE, 0).event[BuildingService.KEY_STRUCTURE_ID])
	assert_true(await _wait(func() -> bool: return _view._build_presentation.fire_place(fire_id) != null), "setup: the fire")
	var other: NetworkService = await _cluster.join_client("other_cook")
	var other_id: String = other.client_state.local_player_id
	for recipe_id: String in ["jam", SLOW]:
		assert_true(_world.inventory.add_items(_world.get_player(other_id).inventory_id, _all_for(_config.recipes.get_recipe(recipe_id))).ok, "setup")
	assert_true(await _wait(func() -> bool: return _view._player_actors.has(other_id)), "setup: the other is seen")
	var actor: StyleAActor = _view._player_actors[other_id]
	assert_true(_crafting().try_start(_world, other_id, "jam").ok)
	assert_true(await _wait(func() -> bool: return actor._cook != null and actor._cook.fire != null), "the other tends the pot")
	assert_eq(actor._cook._food_id, "cooking_pot")
	var fires: Array[Node] = _view.find_children("Campfire_*", "", true, false)
	assert_eq(fires.size(), 1)
	assert_true((fires[0] as CampfireView).cooking, "it sizzles")
	assert_false((_window.find_child(CraftingWindow.NODE_HUD, true, false) as Control).visible, "no bar for somebody else's work")
	assert_true(_crafting().try_stop(_world, other_id).ok)
	assert_true(await _wait(func() -> bool: return not (fires[0] as CampfireView).cooking), "the pot is gone")
	assert_true(_crafting().try_start(_world, other_id, SLOW).ok)
	assert_true(await _wait(func() -> bool: return is_instance_valid(actor._cook) and actor._cook.by_hand), "works by hand")
	_crafting().try_stop(_world, other_id)
	assert_true(await _wait(func() -> bool: return not is_instance_valid(actor._cook) or not actor._cook.by_hand), "and gets up")
	assert_eq(_notice(), "", "nothing is told")


## F-12: whoever makes a gun stands at the workbench; taken down, it is told.
func test_a_gun_is_made_standing_at_the_workbench() -> void:
	if not await _start():
		return
	var building: BuildingService = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var bench_id: String = str(building.place_completed_structure(_world, "workbench", BENCH_TILE, 0).event[BuildingService.KEY_STRUCTURE_ID])
	assert_true(await _wait(func() -> bool: return _view._build_presentation.is_workbench_near()), "setup: the bench")
	await _carry(_all_for(_config.recipes.get_recipe("gun_k17_service")))
	await _tap(KEY_TAB)
	_window.choose("gun_k17_service")
	await _ticks(2)
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled, "it can be made here")
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_true(await _wait(func() -> bool: return not _crafting().rows().is_empty()), "at work")
	var actor: StyleAActor = _view._player_actors[_player_id]
	assert_true(await _wait(func() -> bool: return actor._cook != null and actor._cook.bench != null), "stands at the bench")
	assert_eq([actor._cook.bench, actor._cook.by_hand, actor._cook.fire], [_view._build_presentation.bench_place(bench_id), true, null])
	assert_true(building.remove_structure(_world, bench_id).ok)
	assert_true(await _wait(func() -> bool: return _crafting().rows().is_empty()), "it stops")
	assert_true(await _wait(func() -> bool: return (_window.find_child(CraftingWindow.NODE_MESSAGE, true, false) as Label).text == "작업대가 없어져 제작이 멈췄습니다"), "and is told")


## Two who cook at one fire: each sees the right things, apart from each other.
func test_two_at_one_fire_have_their_own_pans_beside_each_other() -> void:
	if not await _start():
		return
	var fire_id: String = str((_world.get_system(BuildingService.SYSTEM_ID) as BuildingService).place_completed_structure(_world, "campfire", FIRE_TILE, 0).event[BuildingService.KEY_STRUCTURE_ID])
	assert_true(await _wait(func() -> bool: return _view._build_presentation.fire_place(fire_id) != null), "setup: the fire")
	var middle: Vector3 = _view._build_presentation.fire_place(fire_id)
	var other: NetworkService = await _cluster.join_client("other_cook")
	var other_id: String = other.client_state.local_player_id
	assert_true(await _wait(func() -> bool: return _view._player_actors.has(other_id)), "setup: the other is seen")
	_world.get_player(other_id).position = middle + Vector3(1.2, 0.0, 0.0)
	_world.get_player(_player_id).position = middle + Vector3(-1.2, 0.0, 0.0)
	assert_true(await _wait(func() -> bool: return _view._player_actors[other_id].global_position.x > middle.x + 1.0 and _view._player_actors[_player_id].global_position.x < middle.x - 1.0), "setup: on two sides")
	assert_true(_world.inventory.add_items(_world.get_player(other_id).inventory_id, _all_for(_config.recipes.get_recipe("fried_rice"))).ok, "setup")
	assert_true(_crafting().try_start(_world, other_id, "fried_rice").ok)
	var theirs: StyleAActor = _view._player_actors[other_id]
	assert_true(await _wait(func() -> bool: return theirs._cook != null and theirs._cook.fire != null), "one cooks")
	assert_eq(theirs._cook._food_id, "frying_pan")
	assert_true((theirs._cook.fire as Vector3).is_equal_approx(middle), "alone in the middle")
	await _carry(_all_for(_config.recipes.get_recipe("cooked_ramen")))
	assert_true(_crafting().try_start(_world, _player_id, "cooked_ramen").ok)
	var own: StyleAActor = _view._player_actors[_player_id]
	assert_true(await _wait(func() -> bool: return own._cook != null and own._cook.fire != null and not (theirs._cook.fire as Vector3).is_equal_approx(middle)), "both cook")
	assert_eq(own._cook._food_id, "ramen_pot")
	assert_true(absf((theirs._cook.fire as Vector3).x - (own._cook.fire as Vector3).x - 2.0 * ClientView.SHARED_FIRE_M) < 0.02, "each on its own side: %s %s" % [theirs._cook.fire, own._cook.fire])
