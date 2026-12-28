extends TestCase
## Grenades (docs/09 §14.32): what the server decides about a throw and a
## blast. User (2026-12-28): zombies, NPCs and the thrower are hurt, other
## players are not; behind a wall is safe; louder than a gun; very rare.

const WORLD: String = "grenade_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
## Yaw 0 faces -Z.
const AIM_MINUS_Z: float = 0.0
const TOLERANCE: float = 0.001
const ZOMBIE_HEALTH: float = 1000.0
const THROW_M: float = 12.0
const JUNK: String = "test_junk"
const BYSTANDER_ID: String = "npc_000001"
## Loot draws of one table; "very rare" is at most this share of them.
const LOOT_TABLES: PackedStringArray = ["gen_police", "gen_armory"]
const RAREST_SHARE: float = 0.02


## A wall across every path that crosses z = `z` (a line-blocking system).
class Wall extends ServerSystem:
	var z: float = 0.0

	func get_system_id() -> String:
		return "test_wall"

	func blocks_lines() -> bool:
		return true

	func is_line_blocked(from: Vector3, to: Vector3) -> bool:
		return (from.z - z) * (to.z - z) < 0.0


## One bystander that is no zombie (the NPCs' place).
class Bystander extends MeleeTargetSource:
	var position: Vector3 = Vector3.ZERO
	var hits: Array = []

	func melee_target_ids() -> PackedStringArray:
		return PackedStringArray([BYSTANDER_ID])

	func melee_target_position(_target_id: String) -> Vector3:
		return position

	func apply_ranged_damage(target_id: String, amount: float, attacker_id: String) -> ActionResult:
		hits.append([target_id, amount, attacker_id])
		return ActionResult.success({"health_after": 1.0, "died": false})


var _settings: GrenadeSettings = null
var _alice: PlayerState = null
var _bob: PlayerState = null
var _wall: Wall = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = GrenadeSettings.new()


func after_each() -> void:
	GameLogger.set_capture(false)


## A quiet world with alice and bob; the wall is far away.
func _world() -> ServerWorld:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.catalog = ItemCatalog.load_directory()
	var junk: ItemDefinition = ItemDefinition.new()
	junk.definition_id = JUNK
	junk.display_name = JUNK
	config.catalog.add(junk)
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.wound_recovery_per_world_sec = 0.0
	config.survival.bleeding_health_loss_per_severity_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.noise = NoiseSettings.new()
	# Zombies are placed by the tests; they never see, move or attack.
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.zombie.max_health = ZOMBIE_HEALTH
	config.zombie.wander_pause_min_sec = NEVER
	config.zombie.wander_pause_max_sec = NEVER
	config.zombie.sight_range_m = 0.0
	config.zombie.wander_speed_mps = 0.0
	config.zombie.investigate_speed_mps = 0.0
	config.zombie.chase_speed_mps = 0.0
	config.zombie.search_speed_mps = 0.0
	config.grenade = _settings
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	world.seed_new_world(DevWorldSeed.new())
	_wall = Wall.new()
	assert_eq(world.register_system(_wall), OK)
	_wall.z = -NEVER
	_alice = world.join("alice")
	_bob = world.join("bob")
	return world


func _service(world: ServerWorld) -> GrenadeService:
	return world.get_system(GrenadeService.SYSTEM_ID) as GrenadeService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _noise(world: ServerWorld) -> NoiseService:
	return world.get_system(NoiseService.SYSTEM_ID) as NoiseService


func _spawn(world: ServerWorld, position: Vector3) -> String:
	return str(_zombies(world).spawn_zombie(world, position).event.get("zombie_id", ""))


## The health a zombie lost.
func _lost(world: ServerWorld, zombie_id: String) -> float:
	return ZOMBIE_HEALTH - _zombies(world).get_zombie(zombie_id).health


func _health(world: ServerWorld, player: PlayerState) -> float:
	return _survival(world).get_vitals(player.player_id).health


func _give(world: ServerWorld, player: PlayerState, definition_id: String = "", quantity: int = 1) -> String:
	var item_id: String = world.inventory.spawn_world_item(definition_id if not definition_id.is_empty() else _settings.item_id, quantity, DevWorldSeed.DEV_CELL_ID, player.position)
	assert_true(world.try_pickup(player.player_id, item_id).ok, "test setup: pick up")
	return item_id


func _throw(world: ServerWorld, item_id: String, distance_m: float = THROW_M, player: PlayerState = _alice, aim_yaw: float = AIM_MINUS_Z) -> ActionResult:
	return _service(world).request_throw(world, player.player_id, aim_yaw, distance_m, item_id)


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


func _point(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


# ------------------------------------------------------------ the throw

func test_a_throw_takes_one_and_blows_up_after_the_fuse_where_it_landed() -> void:
	var world: ServerWorld = _world()
	var item_id: String = _give(world, _alice, "", 2)
	var result: ActionResult = _throw(world, item_id)
	assert_true(result.ok, result.reason)
	assert_eq(world.inventory.get_item(item_id).quantity, 1, "one grenade is gone")
	var at: Vector3 = _alice.position + Vector3(0, 0, -THROW_M)
	var thrown: Array[Dictionary] = _service(world).drain_events()
	assert_eq(thrown.size(), 1)
	assert_eq(thrown[0]["event_type"], GrenadeService.EVENT_THROWN)
	assert_eq(thrown[0]["attacker_id"], _alice.player_id)
	assert_true(_point(thrown[0]["position"]).is_equal_approx(_alice.position))
	assert_true(_point(thrown[0]["landing"]).is_equal_approx(at))
	assert_eq(thrown[0]["fuse_sec"], _settings.fuse_sec)
	_run(world, _settings.fuse_sec - 2.0 * TICK)
	assert_eq(_service(world).drain_events().size(), 0, "the fuse still burns")
	_run(world, 4.0 * TICK)
	var blown: Array[Dictionary] = _service(world).drain_events()
	assert_eq(blown.size(), 1, "it blows up once")
	assert_eq(blown[0]["event_type"], GrenadeService.EVENT_EXPLODED)
	assert_true(_point(blown[0]["landing"]).is_equal_approx(at))
	_run(world, _settings.fuse_sec + 1.0)
	assert_eq(_service(world).drain_events().size(), 0)


func test_the_distance_asked_for_is_kept_between_the_nearest_and_the_farthest() -> void:
	var world: ServerWorld = _world()
	var item_id: String = _give(world, _alice, "", 3)
	for row: Array in [[0.0, _settings.min_range_m], [1000.0, _settings.max_range_m], [7.5, 7.5]]:
		var result: ActionResult = _throw(world, item_id, row[0])
		assert_true(result.ok, result.reason)
		assert_true(absf(_alice.position.distance_to(_point(result.event["landing"])) - float(row[1])) < TOLERANCE, "asked %s" % str(row))
		_run(world, _settings.throw_interval_sec + TICK)


func test_a_wall_stops_the_grenade() -> void:
	var world: ServerWorld = _world()
	_wall.z = _alice.position.z - 5.0
	var landing: Vector3 = _point(_throw(world, _give(world, _alice)).event["landing"])
	assert_true(landing.z >= _wall.z and landing.z - _wall.z < 0.1, "it lies just before the wall: %s" % str(landing))


# ------------------------------------------------------------ the blast

func test_the_blast_hurts_less_farther_away_and_nobody_beyond_its_reach() -> void:
	var world: ServerWorld = _world()
	var at: Vector3 = _alice.position + Vector3(0, 0, -THROW_M)
	var middle: String = _spawn(world, at)
	var half: String = _spawn(world, at + Vector3(_settings.blast_radius_m * 0.5, 0, 0))
	var outside: String = _spawn(world, at + Vector3(_settings.blast_radius_m + 0.1, 0, 0))
	_throw(world, _give(world, _alice))
	_run(world, _settings.fuse_sec + TICK)
	assert_true(absf(_lost(world, middle) - _settings.centre_damage) < TOLERANCE, "the middle: %f" % _lost(world, middle))
	assert_true(absf(_lost(world, half) - (_settings.centre_damage + _settings.edge_damage) * 0.5) < TOLERANCE, "half way: %f" % _lost(world, half))
	assert_eq(_lost(world, outside), 0.0)


func test_behind_a_wall_is_safe() -> void:
	var world: ServerWorld = _world()
	var at: Vector3 = _alice.position + Vector3(0, 0, -THROW_M)
	var hidden: String = _spawn(world, at + Vector3(0, 0, -2))
	var open: String = _spawn(world, at + Vector3(0, 0, 2))
	_wall.z = at.z - 1.0
	_throw(world, _give(world, _alice))
	_run(world, _settings.fuse_sec + TICK)
	assert_eq(_lost(world, hidden), 0.0, "behind the wall")
	assert_true(_lost(world, open) > 0.0, "before it")


## The same with walls players build: they hide who is behind them, stop the
## grenade and are not damaged.
func test_built_walls_protect_and_stay() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var tile: Vector2i = Vector2i(floori(_alice.position.x), floori(_alice.position.z) - 12)
	for x: int in range(-7, 8):
		var placed: ActionResult = building.place_completed_structure(world, "dev_wall", tile + Vector2i(x, 0), 0)
		assert_true(placed.ok, placed.reason)
	var rows: Callable = func() -> Array: return Array(building.structure_ids()).map(func(id: String) -> Dictionary: return building.get_structure(id).to_dict())
	var before: Array = rows.call()
	var hidden: String = _spawn(world, Vector3(_alice.position.x, 0, tile.y - 1.5))
	var open: String = _spawn(world, Vector3(_alice.position.x, 0, tile.y + 1.5))
	var landing: Vector3 = _point(_throw(world, _give(world, _alice), 18.0).event["landing"])
	assert_true(landing.z >= tile.y and landing.z - tile.y < 0.5, "stopped by the wall at z %d: %s" % [tile.y, str(landing)])
	_run(world, _settings.fuse_sec + TICK)
	assert_eq(_lost(world, hidden), 0.0, "behind the wall")
	assert_true(_lost(world, open) > 0.0, "before it")
	assert_eq(before.size(), 15, "test setup: the walls")
	assert_eq(rows.call(), before, "no wall is damaged")


func test_the_thrower_is_hurt_and_other_players_are_not() -> void:
	var world: ServerWorld = _world()
	_throw(world, _give(world, _alice))
	var at: Vector3 = _alice.position + Vector3(0, 0, -THROW_M)
	_alice.position = at + Vector3(_settings.blast_radius_m * 0.75, 0, 0)
	_bob.position = at
	var before: Array = [_health(world, _alice), _health(world, _bob)]
	_run(world, _settings.fuse_sec + TICK)
	var wanted: float = lerpf(_settings.centre_damage, _settings.edge_damage, 0.75)
	assert_true(absf(before[0] - _health(world, _alice) - wanted) < TOLERANCE, "alice lost %f" % (before[0] - _health(world, _alice)))
	assert_eq(_health(world, _bob), before[1], "bob stands in the middle and is not hurt")


func test_the_thrower_can_die_of_it() -> void:
	var world: ServerWorld = _world()
	_throw(world, _give(world, _alice))
	_alice.position += Vector3(0, 0, -THROW_M)
	_run(world, _settings.fuse_sec + TICK)
	assert_false(_survival(world).is_alive(_alice.player_id))


func test_an_npc_is_hurt_by_the_thrower() -> void:
	var world: ServerWorld = _world()
	var bystander: Bystander = Bystander.new()
	assert_eq(_service(world).add_target_source(bystander), OK)
	assert_eq(_service(world).add_target_source(bystander), ERR_INVALID_PARAMETER, "a source only once")
	assert_eq(_service(world).add_target_source(null), ERR_INVALID_PARAMETER)
	bystander.position = _alice.position + Vector3(0, 0, -THROW_M)
	_throw(world, _give(world, _alice))
	_run(world, _settings.fuse_sec + TICK)
	assert_eq(bystander.hits.size(), 1)
	if bystander.hits.size() == 1:
		assert_eq(bystander.hits[0][0], BYSTANDER_ID)
		assert_true(absf(float(bystander.hits[0][1]) - _settings.centre_damage) < TOLERANCE)
		assert_eq(bystander.hits[0][2], _alice.player_id)


## The real NPCs are a target source of the assembled world.
func test_the_composition_lets_the_blast_reach_the_npcs() -> void:
	var world: ServerWorld = _world()
	assert_true(_service(world).target_source_count() > 0)


func test_it_blows_up_without_its_thrower() -> void:
	var world: ServerWorld = _world()
	var zombie_id: String = _spawn(world, _alice.position + Vector3(0, 0, -THROW_M))
	_throw(world, _give(world, _alice))
	world.leave(_alice.player_id)
	_run(world, _settings.fuse_sec + TICK)
	assert_true(_lost(world, zombie_id) > 0.0)


func test_the_blast_is_heard_where_it_was_and_louder_than_any_gun() -> void:
	var world: ServerWorld = _world()
	_throw(world, _give(world, _alice))
	assert_eq(_noise(world).active_count(), 0, "a throw is silent")
	_run(world, _settings.fuse_sec + TICK)
	var at: Vector3 = _alice.position + Vector3(0, 0, -THROW_M)
	var heard: Array[NoisePerception] = _noise(world).query_audible(at, 1.0, NoiseService.SINCE_ALWAYS)
	assert_eq(heard.size(), 1)
	if heard.size() == 1:
		assert_true(heard[0].event.position.is_equal_approx(at), "zombies go to the blast, not to the thrower")
		assert_eq(heard[0].event.source_id, _alice.player_id)
	var firearms: FirearmCatalog = FirearmCatalog.load_directory()
	for firearm_id: String in firearms.firearm_ids():
		assert_true(firearms.get_definition(firearm_id).noise_loudness < _settings.noise_loudness, firearm_id)


# ------------------------------------------------------------ refusals

func test_every_refusal_has_its_reason_and_changes_nothing() -> void:
	var world: ServerWorld = _world()
	var service: GrenadeService = _service(world)
	var item_id: String = _give(world, _alice, "", 2)
	var bobs: String = _give(world, _bob)
	assert_eq(service.request_throw(null, _alice.player_id, 0.0, THROW_M, item_id).reason, GrenadeService.REASON_UNAVAILABLE)
	for yaw: float in [NAN, INF, 100.0]:
		assert_eq(_throw(world, item_id, THROW_M, _alice, yaw).reason, GrenadeService.REASON_BAD_AIM_YAW)
	for distance_m: float in [NAN, INF, -1.0]:
		assert_eq(_throw(world, item_id, distance_m).reason, GrenadeService.REASON_BAD_DISTANCE)
	assert_eq(service.request_throw(world, "player_999999", 0.0, THROW_M, item_id).reason, FirearmService.REASON_UNKNOWN_PLAYER)
	for wrong: String in ["", "item_999999", bobs, _give(world, _alice, JUNK), world.inventory.spawn_world_item(_settings.item_id, 1, DevWorldSeed.DEV_CELL_ID, _alice.position)]:
		assert_eq(_throw(world, wrong).reason, GrenadeService.REASON_NO_GRENADE, "item '%s'" % wrong)
	assert_eq(service.drain_events().size(), 0)
	assert_true(_throw(world, item_id).ok)
	assert_eq(_throw(world, item_id).reason, GrenadeService.REASON_ON_COOLDOWN)
	assert_eq(world.inventory.get_item(item_id).quantity, 1, "the refused throw took none")
	_run(world, _settings.throw_interval_sec + TICK)
	assert_true(_throw(world, item_id).ok, "and again after the interval")
	assert_true(_survival(world).start_rest(_bob.player_id).ok, "test setup: bob lies down")
	assert_eq(_throw(world, bobs, THROW_M, _bob).reason, world.player_attack_block_reason(_bob.player_id))
	world.leave(_bob.player_id)
	assert_eq(_throw(world, bobs, THROW_M, _bob).reason, FirearmService.REASON_NOT_ONLINE)


func test_undrained_events_are_bounded() -> void:
	_settings.throw_interval_sec = 0.0
	var world: ServerWorld = _world()
	var service: GrenadeService = _service(world)
	for index: int in range(GrenadeService.MAX_PENDING_EVENTS + 5):
		service._push_event({"index": index})
	var events: Array[Dictionary] = service.drain_events()
	assert_eq(events.size(), GrenadeService.MAX_PENDING_EVENTS)
	assert_eq(events[0]["index"], 5, "the oldest are dropped")


# ------------------------------------------------------------ what ships

func test_the_shipped_numbers_fit_the_shipped_game() -> void:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	assert_eq(Array(config.validate()), [])
	assert_not_null(config.catalog.get_definition(config.grenade.item_id), "the grenade is an item")
	var broken: GrenadeSettings = GrenadeSettings.new()
	broken.min_range_m = 30.0
	broken.fuse_sec = 0.0
	broken.blast_radius_m = NAN
	broken.edge_damage = 500.0
	broken.throw_intent_burst = 0
	assert_eq(broken.validate().size(), 5, "; ".join(broken.validate()))
	broken = GrenadeSettings.new()
	broken.item_id = "nothing"
	broken.noise_loudness = 1000.0
	broken.noise_frequency_profile = "nothing"
	assert_eq(broken.validate_against(config.catalog, config.noise).size(), 3)


func test_it_is_found_in_police_stations_and_armouries_only_and_very_rarely() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	var item_id: String = GrenadeSettings.load_or_default().item_id
	for table_id: String in tables.table_ids():
		var table: LootTable = tables.get_table(table_id)
		var index: int = table.item_definition_ids.find(item_id)
		assert_eq(index >= 0, LOOT_TABLES.has(table_id), table_id)
		if index < 0:
			continue
		var total: float = table.nothing_weight
		for weight: float in table.weights:
			total += weight
		for weight: float in table.subtable_weights:
			total += weight
		assert_true(table.weights[index] / total <= RAREST_SHARE, "%s: %f of a draw" % [table_id, table.weights[index] / total])
		assert_eq([table.quantities_min[index], table.quantities_max[index]], [1, 1], table_id)
