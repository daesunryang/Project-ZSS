extends TestCase
## F-17: FirearmService — server-decided shots and reloads: validation,
## rounds, intervals, bloom, pellets and what they hit, wear, noise, events,
## determinism and persistence.

const WORLD: String = "firearm_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
## Yaw 0 faces -Z; -PI/2 faces +X.
const AIM_MINUS_Z: float = 0.0
const AIM_PLUS_X: float = -PI / 2.0
const TOLERANCE: float = 0.0001

const RIFLE: String = "gun_test_rifle"
const SHOTGUN: String = "gun_test_shotgun"
const AMMO: String = "ammo_test"
const SHELLS: String = "ammo_test_shells"
const JUNK: String = "test_junk"
const AMMO_STACK: int = 5
const RIFLE_DAMAGE: float = 40.0
const RIFLE_INTERVAL: float = 0.5
const RIFLE_RANGE: float = 30.0
const RIFLE_MAGAZINE: int = 4
const RIFLE_RELOAD: float = 2.0
const RIFLE_SHOTS: int = 300
const RIFLE_NOISE: float = 60.0
const RIFLE_RECOIL: float = 0.5
const BIG_MAGAZINE: int = 100
const SHOTGUN_PELLETS: int = 8
const SHOTGUN_SPREAD: float = 20.0
const ZOMBIE_HEALTH: float = 100.0
const FATAL: float = 100000.0
const AHEAD_10: Vector3 = Vector3(0, 0, -10)
const BYSTANDER_ID: String = "npc_000001"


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
		return ActionResult.success({"died": false})


var _settings: FirearmSettings = null
var _firearms: FirearmCatalog = null
var _items: ItemCatalog = null
var _rifle: FirearmDefinition = null
var _shotgun: FirearmDefinition = null
var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = FirearmSettings.new()
	# Exact damage unless a test wants the random spread.
	_settings.damage_roll_min = 1.0
	_settings.damage_roll_max = 1.0
	_rifle = _gun(RIFLE, AMMO, 1, 0.0)
	_shotgun = _gun(SHOTGUN, SHELLS, SHOTGUN_PELLETS, SHOTGUN_SPREAD)
	_firearms = FirearmCatalog.new()
	_firearms.add(_rifle)
	_firearms.add(_shotgun)
	_items = ItemCatalog.new()
	for definition_id: String in [RIFLE, SHOTGUN, AMMO, SHELLS, JUNK]:
		var definition: ItemDefinition = ItemDefinition.new()
		definition.definition_id = definition_id
		definition.display_name = definition_id
		definition.max_stack = AMMO_STACK if definition_id.begins_with("ammo_") else 1
		_items.add(definition)
	_root = "user://test_saves/firearm_%d" % Time.get_ticks_usec()


func after_each() -> void:
	SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


func _gun(firearm_id: String, ammo_id: String, pellets: int, spread_deg: float) -> FirearmDefinition:
	var gun: FirearmDefinition = FirearmDefinition.new()
	gun.firearm_id = firearm_id
	gun.display_name = firearm_id
	gun.ammo_item_id = ammo_id
	gun.base_damage = RIFLE_DAMAGE
	gun.pellets = pellets
	gun.fire_interval_sec = RIFLE_INTERVAL
	gun.range_m = RIFLE_RANGE
	gun.spread_deg = spread_deg
	gun.recoil = RIFLE_RECOIL
	gun.magazine_size = RIFLE_MAGAZINE
	gun.reload_sec = RIFLE_RELOAD
	gun.max_durability = RIFLE_SHOTS
	gun.noise_loudness = RIFLE_NOISE
	return gun


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.catalog = _items
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.wound_recovery_per_world_sec = 0.0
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
	config.firearm = _settings
	config.firearms = _firearms
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	world.seed_new_world(DevWorldSeed.new())
	return world


func _service(world: ServerWorld) -> FirearmService:
	return world.get_system(FirearmService.SYSTEM_ID) as FirearmService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _noise(world: ServerWorld) -> NoiseService:
	return world.get_system(NoiseService.SYSTEM_ID) as NoiseService


func _spawn(world: ServerWorld, position: Vector3) -> String:
	var zombie_id: String = str(_zombies(world).spawn_zombie(world, position).event.get("zombie_id", ""))
	assert_false(zombie_id.is_empty(), "test setup: a zombie at %s" % str(position))
	return zombie_id


func _health(world: ServerWorld, zombie_id: String) -> float:
	return _zombies(world).get_zombie(zombie_id).health


## Lets the player pick up `quantity` units of `definition_id`; returns the
## id of the item that lay in the world.
func _give(world: ServerWorld, player: PlayerState, definition_id: String, quantity: int = 1) -> String:
	var item_id: String = world.inventory.spawn_world_item(definition_id, quantity, DevWorldSeed.DEV_CELL_ID, player.position)
	assert_true(world.try_pickup(player.player_id, item_id).ok, "test setup: pick up " + definition_id)
	return item_id


## A gun with `rounds` loaded in the player's inventory.
func _give_gun(world: ServerWorld, player: PlayerState, definition_id: String = RIFLE, rounds: int = RIFLE_MAGAZINE) -> String:
	var item_id: String = _give(world, player, definition_id)
	if rounds > 0:
		assert_true(world.inventory.set_item_firearm_state(player.inventory_id, item_id, rounds, 1.0).ok, "test setup: load the gun")
	return item_id


func _carried(world: ServerWorld, player: PlayerState, definition_id: String) -> int:
	var total: int = 0
	for item: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		if item.definition_id == definition_id:
			total += item.quantity
	return total


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


func _fire(world: ServerWorld, player: PlayerState, item_id: String = "", aim_yaw: float = AIM_MINUS_Z) -> ActionResult:
	return _service(world).request_fire(world, player.player_id, aim_yaw, item_id)


func _reload(world: ServerWorld, player: PlayerState, item_id: String = "") -> ActionResult:
	return _service(world).request_reload(world, player.player_id, item_id)


## The yaw a pellet flew, from where it ended.
func _yaw_of(player: PlayerState, end: Array) -> float:
	return atan2(-(float(end[0]) - player.position.x), -(float(end[1]) - player.position.z))


func _kill(world: ServerWorld, player: PlayerState) -> void:
	_survival(world).apply_damage(player.player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BITE, FATAL))
	assert_false(_survival(world).is_alive(player.player_id), "test setup: the player is dead")


# ------------------------------------------------------------ a shot

func test_a_shot_hits_the_zombie_on_its_path_and_spends_a_round_and_a_use() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice)
	var zombie_id: String = _spawn(world, alice.position + AHEAD_10)
	var changes: Array[Dictionary] = []
	world.inventory.transaction_committed.connect(func(event: Dictionary) -> void: changes.append(event))
	var result: ActionResult = _fire(world, alice, gun_id)
	assert_true(result.ok, result.reason)
	var event: Dictionary = result.event
	assert_eq(event["event_type"], FirearmService.EVENT_SHOT)
	assert_eq(event["attacker_id"], alice.player_id)
	assert_eq(event["firearm_id"], RIFLE)
	assert_eq(event["aim_yaw"], AIM_MINUS_Z)
	assert_eq(event["position"], [alice.position.x, alice.position.y, alice.position.z])
	assert_eq(event["world_time"], world.clock.world_time_sec)
	assert_eq(event["item_instance_id"], gun_id)
	assert_eq(event["rounds_left"], RIFLE_MAGAZINE - 1)
	assert_eq(event["durability_left"], RIFLE_SHOTS - 1)
	assert_eq(event["firearm_broke"], false)
	var pellets: Array = event["pellets"]
	assert_eq(pellets.size(), 1)
	assert_eq(pellets[0]["target_id"], zombie_id)
	assert_eq(pellets[0]["damage"], RIFLE_DAMAGE)
	assert_eq(pellets[0]["target_died"], false)
	var entry_z: float = alice.position.z - 10.0 + _settings.target_radius_m
	assert_true(absf(float(pellets[0]["end"][1]) - entry_z) < TOLERANCE, "the pellet ends where it enters the zombie: %s" % str(pellets[0]["end"]))
	assert_true(SaveService.is_json_safe(event), "events are JSON-safe")
	assert_eq(_health(world, zombie_id), ZOMBIE_HEALTH - RIFLE_DAMAGE)
	var item: ItemInstance = world.inventory.get_item(gun_id)
	assert_eq(item.loaded_rounds, RIFLE_MAGAZINE - 1, "one round left the magazine")
	assert_eq(_rifle.uses_left(item.condition), RIFLE_SHOTS - 1, "one use left the gun")
	assert_eq(changes.size(), 1, "one inventory change, announced to the owner")
	assert_eq(changes[0]["event_type"], InventoryService.EVENT_ITEM_STATE_CHANGED)
	assert_eq(_service(world).drain_events(), [event], "the queued event is the returned event")
	assert_eq(_service(world).drain_events().size(), 0, "drain clears the queue")
	# FD-9: a shot is heard, as loud as the model says.
	assert_eq(_noise(world).active_count(), 1)
	var heard: Array[NoisePerception] = _noise(world).query_audible(alice.position, 1.0, NoiseService.SINCE_ALWAYS)
	assert_eq(heard.size(), 1)
	if heard.size() == 1:
		assert_eq(heard[0].event.source_id, alice.player_id)
		assert_eq(heard[0].event.loudness, RIFLE_NOISE)
		assert_eq(heard[0].event.frequency_profile, _settings.noise_frequency_profile)
	# The zombie learns who shot it.
	var zombie_events: Array[Dictionary] = _zombies(world).drain_events()
	assert_eq(zombie_events[zombie_events.size() - 1]["source_id"], alice.player_id)


func test_a_miss_flies_its_range_and_costs_the_same() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice)
	var beside: String = _spawn(world, alice.position + Vector3(2, 0, -10))
	var beyond: String = _spawn(world, alice.position + Vector3(0, 0, -(RIFLE_RANGE + 2.0)))
	var result: ActionResult = _fire(world, alice)
	assert_true(result.ok, "a shot at nothing is still an approved action")
	var pellet: Dictionary = result.event["pellets"][0]
	assert_eq(pellet["target_id"], "")
	assert_eq(pellet["damage"], 0.0)
	assert_eq(pellet["target_died"], false)
	assert_true(Vector2(pellet["end"][0], pellet["end"][1]).is_equal_approx(Vector2(alice.position.x, alice.position.z - RIFLE_RANGE)), "it ends at its range: %s" % str(pellet["end"]))
	assert_eq(_health(world, beside), ZOMBIE_HEALTH)
	assert_eq(_health(world, beyond), ZOMBIE_HEALTH)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, RIFLE_MAGAZINE - 1)
	assert_eq(_rifle.uses_left(world.inventory.get_item(gun_id).condition), RIFLE_SHOTS - 1, "a shot wears the gun, hit or miss")
	assert_eq(_noise(world).active_count(), 1, "a miss is as loud as a hit")


func test_the_nearest_target_is_hit_and_a_kill_is_reported() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_give_gun(world, alice)
	_rifle.base_damage = ZOMBIE_HEALTH
	var far: String = _spawn(world, alice.position + Vector3(0, 0, -20))
	var near: String = _spawn(world, alice.position + Vector3(0, 0, -6))
	var behind: String = _spawn(world, alice.position + Vector3(0, 0, 3))
	var first: Dictionary = _fire(world, alice).event["pellets"][0]
	assert_eq(first["target_id"], near)
	assert_eq(first["target_died"], true)
	_run(world, RIFLE_INTERVAL + TICK)
	assert_eq(_fire(world, alice).event["pellets"][0]["target_id"], far, "a corpse stops nothing")
	assert_eq(_health(world, behind), ZOMBIE_HEALTH, "nothing behind the shooter is hit")
	_run(world, RIFLE_INTERVAL + TICK)
	assert_eq(_fire(world, alice, "", AIM_PLUS_X).event["pellets"][0]["target_id"], "", "the aim decides")


func test_a_round_goes_through_bodies_and_loses_force() -> void:
	var world: ServerWorld = _world()
	var wall: Wall = Wall.new()
	assert_eq(world.register_system(wall), OK)
	var alice: PlayerState = world.join("alice")
	wall.z = alice.position.z - 100.0
	_give_gun(world, alice)
	_rifle.pierce = 2
	_settings.pierced_damage_share = 0.5
	var ids: PackedStringArray = []
	for distance: float in [4.0, 6.0, 8.0, 10.0]:
		ids.append(_spawn(world, alice.position + Vector3(0, 0, -distance)))
	var rows: Array = _fire(world, alice).event["pellets"]
	assert_eq(rows.map(func(row: Dictionary) -> String: return row["target_id"]), [ids[0], ids[1], ids[2]], "two bodies passed, the third stops it")
	assert_eq(rows.map(func(row: Dictionary) -> float: return row["damage"]), [RIFLE_DAMAGE, RIFLE_DAMAGE * 0.5, RIFLE_DAMAGE * 0.25])
	assert_eq(_health(world, ids[3]), ZOMBIE_HEALTH)
	# Through everybody in the way: one more row says where it ends.
	_rifle.pierce = 5
	_run(world, RIFLE_INTERVAL + TICK)
	rows = _fire(world, alice).event["pellets"]
	assert_eq(rows.size(), 5)
	assert_eq(rows[4]["target_id"], "")
	assert_true(absf(float(rows[4]["end"][1]) - (alice.position.z - RIFLE_RANGE)) < TOLERANCE, "it flies on: %s" % str(rows[4]["end"]))
	# A wall behind the first one stops it.
	wall.z = alice.position.z - 5.0
	_run(world, RIFLE_INTERVAL + TICK)
	rows = _fire(world, alice).event["pellets"]
	assert_eq(rows.map(func(row: Dictionary) -> String: return row["target_id"]), [ids[0], ""])
	assert_true(float(rows[1]["end"][1]) >= wall.z, "not through the wall")


func test_a_far_hit_is_weaker() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_give_gun(world, alice)
	_rifle.full_damage_m = 10.0
	_rifle.far_damage_share = 0.5
	var zombie_id: String = _spawn(world, alice.position + Vector3(0, 0, -20.0))
	var row: Dictionary = _fire(world, alice).event["pellets"][0]
	assert_eq(row["target_id"], zombie_id)
	assert_true(absf(float(row["damage"]) - RIFLE_DAMAGE * 0.75) < TOLERANCE, "half way between: %s" % str(row["damage"]))


func test_walls_stop_pellets_and_players_do_not() -> void:
	var world: ServerWorld = _world()
	var wall: Wall = Wall.new()
	assert_eq(world.register_system(wall), OK)
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	_give_gun(world, alice)
	bob.position = alice.position + Vector3(0, 0, -3)
	var zombie_id: String = _spawn(world, alice.position + AHEAD_10)
	# A wall between the shooter and the zombie: nothing is hit, and the
	# pellet ends at the wall.
	wall.z = alice.position.z - 6.0
	var blocked: Dictionary = _fire(world, alice).event["pellets"][0]
	assert_eq(blocked["target_id"], "", "the zombie is behind the wall")
	assert_eq(_health(world, zombie_id), ZOMBIE_HEALTH)
	var precision: float = RIFLE_RANGE / pow(2.0, _settings.wall_search_steps)
	var end_z: float = float(blocked["end"][1])
	assert_true(end_z >= wall.z and end_z - wall.z <= precision + TOLERANCE, "it ends just before the wall: %s" % str(blocked["end"]))
	# The wall behind the zombie: bob stands in the path and is passed
	# (PvP is off), the zombie is hit.
	wall.z = alice.position.z - 15.0
	_run(world, RIFLE_INTERVAL + TICK)
	var bob_health: float = _survival(world).get_vitals(bob.player_id).health
	assert_eq(_fire(world, alice).event["pellets"][0]["target_id"], zombie_id)
	assert_eq(_survival(world).get_vitals(bob.player_id).health, bob_health, "a player is never a target")


func test_a_bystander_nearer_than_the_zombie_is_hit() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_give_gun(world, alice)
	var bystander: Bystander = Bystander.new()
	assert_eq(_service(world).add_target_source(bystander), OK)
	assert_eq(_service(world).add_target_source(bystander), ERR_INVALID_PARAMETER, "a source only once")
	assert_eq(_service(world).add_target_source(null), ERR_INVALID_PARAMETER)
	var zombie_id: String = _spawn(world, alice.position + AHEAD_10)
	# User: "맞힘". Unlike a melee swing, a pellet takes whoever is first.
	bystander.position = alice.position + Vector3(0, 0, -5)
	var first: Dictionary = _fire(world, alice).event["pellets"][0]
	assert_eq(first["target_id"], BYSTANDER_ID)
	assert_eq(bystander.hits, [[BYSTANDER_ID, RIFLE_DAMAGE, alice.player_id]])
	assert_eq(_health(world, zombie_id), ZOMBIE_HEALTH)
	bystander.position = alice.position + Vector3(0, 0, -15)
	_run(world, RIFLE_INTERVAL + TICK)
	assert_eq(_fire(world, alice).event["pellets"][0]["target_id"], zombie_id, "the zombie is first now")
	assert_eq(bystander.hits.size(), 1)


func test_a_shotgun_flies_eight_pellets_for_one_shell() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice, SHOTGUN)
	_settings.damage_roll_min = 0.5
	_settings.damage_roll_max = 1.5
	var zombie_id: String = _spawn(world, alice.position + Vector3(0, 0, -2))
	var pellets: Array = _fire(world, alice).event["pellets"]
	assert_eq(pellets.size(), SHOTGUN_PELLETS)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, RIFLE_MAGAZINE - 1, "one shell")
	assert_eq(_shotgun.uses_left(world.inventory.get_item(gun_id).condition), RIFLE_SHOTS - 1, "one use")
	var ends: Dictionary = {}
	var dealt: float = 0.0
	var killed: bool = false
	for pellet: Dictionary in pellets:
		ends[str(pellet["end"])] = true
		var yaw_off: float = absf(_yaw_of(alice, pellet["end"]))
		assert_true(yaw_off <= deg_to_rad(SHOTGUN_SPREAD) * 0.5 + TOLERANCE, "inside the spread: %s" % str(rad_to_deg(yaw_off)))
		if killed:
			assert_eq(pellet["target_id"], "", "a pellet flies on past what an earlier pellet killed")
		if pellet["target_id"] == zombie_id:
			dealt += float(pellet["damage"])
			assert_true(float(pellet["damage"]) >= RIFLE_DAMAGE * 0.5 and float(pellet["damage"]) <= RIFLE_DAMAGE * 1.5, "each pellet rolls its damage")
			killed = bool(pellet["target_died"])
	assert_true(ends.size() > 1, "the pellets spread")
	assert_true(dealt > 0.0, "at 2 m some pellets hit: %s" % str(pellets))
	assert_true(absf(_health(world, zombie_id) - maxf(ZOMBIE_HEALTH - dealt, 0.0)) < TOLERANCE, "the damage is the sum of the pellets that hit")


# ------------------------------------------------------------ validation

func test_every_refusal_has_its_reason_and_changes_nothing() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var service: FirearmService = _service(world)
	var document: Dictionary = service.to_world_document()
	assert_eq(service.request_fire(null, alice.player_id, 0.0, "").reason, FirearmService.REASON_UNAVAILABLE)
	assert_eq(service.request_reload(null, alice.player_id, "").reason, FirearmService.REASON_UNAVAILABLE)
	for yaw: float in [NAN, INF, -INF, 100.0]:
		assert_eq(_fire(world, alice, "", yaw).reason, FirearmService.REASON_BAD_AIM_YAW)
	assert_eq(service.request_fire(world, "player_999999", 0.0, "").reason, FirearmService.REASON_UNKNOWN_PLAYER)
	assert_eq(service.request_reload(world, "player_999999", "").reason, FirearmService.REASON_UNKNOWN_PLAYER)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_NO_FIREARM, "nothing carried")
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_NO_FIREARM)
	var junk_id: String = _give(world, alice, JUNK)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_NO_FIREARM, "junk is no gun")
	assert_eq(_fire(world, alice, junk_id).reason, FirearmService.REASON_NOT_A_FIREARM)
	assert_eq(_reload(world, alice, junk_id).reason, FirearmService.REASON_NOT_A_FIREARM)
	var gun_id: String = _give_gun(world, alice, RIFLE, 0)
	var bobs_gun: String = _give_gun(world, bob, RIFLE, RIFLE_MAGAZINE + 1)
	assert_eq(_fire(world, alice, bobs_gun).reason, FirearmService.REASON_NO_FIREARM, "another player's gun")
	assert_eq(_reload(world, alice, bobs_gun).reason, FirearmService.REASON_NO_FIREARM)
	assert_eq(_fire(world, alice, "item_999999").reason, FirearmService.REASON_NO_FIREARM, "no such item")
	var lying: String = world.inventory.spawn_world_item(RIFLE, 1, DevWorldSeed.DEV_CELL_ID, alice.position)
	assert_eq(_fire(world, alice, lying).reason, FirearmService.REASON_NO_FIREARM, "a gun on the ground")
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_MAGAZINE_EMPTY)
	assert_eq(_fire(world, alice, gun_id).reason, FirearmService.REASON_MAGAZINE_EMPTY)
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_NO_AMMO)
	_give(world, alice, SHELLS, 3)
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_NO_AMMO, "shells do not fit a rifle")
	assert_eq(_reload(world, bob).reason, FirearmService.REASON_MAGAZINE_FULL)
	world.leave(bob.player_id)
	assert_eq(_fire(world, bob).reason, FirearmService.REASON_NOT_ONLINE)
	assert_eq(_reload(world, bob).reason, FirearmService.REASON_NOT_ONLINE)
	assert_eq(service.drain_events().size(), 0, "no refusal made an event")
	assert_eq(service.to_world_document(), document, "no refusal rolled the RNG")
	assert_eq(service.cooldown_remaining(alice.player_id), 0.0)
	assert_eq(service.bloom_of(alice.player_id), 0.0)
	assert_false(service.is_reloading(alice.player_id))
	assert_eq(world.inventory.get_item(gun_id).condition, 1.0)
	assert_eq(world.inventory.get_item(bobs_gun).loaded_rounds, RIFLE_MAGAZINE + 1)
	assert_eq(_noise(world).active_count(), 0)


func test_dead_and_lying_players_cannot_fire_or_reload() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	for player: PlayerState in [alice, bob]:
		_give_gun(world, player, RIFLE, 1)
		_give(world, player, AMMO, 2)
	assert_true(_survival(world).start_rest(alice.player_id).ok, "test setup: alice lies down")
	var resting: String = world.player_attack_block_reason(alice.player_id)
	assert_false(resting.is_empty())
	assert_eq(_fire(world, alice).reason, resting)
	assert_eq(_reload(world, alice).reason, resting)
	_kill(world, bob)
	assert_eq(_fire(world, bob).reason, FirearmService.REASON_PLAYER_DEAD)
	assert_eq(_reload(world, bob).reason, FirearmService.REASON_PLAYER_DEAD)
	assert_eq(_service(world).drain_events().size(), 0)


# ------------------------------------------------------------ interval, bloom

func test_the_interval_runs_on_action_time_and_holding_the_trigger_keeps_firing() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_rifle.automatic = true
	_rifle.magazine_size = BIG_MAGAZINE
	var gun_id: String = _give_gun(world, alice, RIFLE, BIG_MAGAZINE)
	assert_true(_fire(world, alice).ok)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_ON_COOLDOWN)
	assert_true(absf(_service(world).cooldown_remaining(alice.player_id) - RIFLE_INTERVAL) < TOLERANCE)
	# Ticks add up with float error: one tick of margin on each side.
	_run(world, RIFLE_INTERVAL - TICK * 2.0)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_ON_COOLDOWN, "too early")
	_run(world, TICK * 3.0)
	assert_true(_fire(world, alice).ok, "ready again")
	# A client that asks every tick fires once per interval.
	var shots: int = 0
	var intervals: int = 10
	for tick: int in range(roundi(RIFLE_INTERVAL * intervals / TICK)):
		world.step_systems(TICK)
		if _fire(world, alice).ok:
			shots += 1
	assert_true(shots == intervals or shots == intervals - 1, "one shot per interval: %d" % shots)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, BIG_MAGAZINE - 2 - shots, "one round per shot")
	# The calendar time scale does not change how fast a gun fires.
	_run(world, RIFLE_INTERVAL + TICK)
	world.clock.time_scale = 1000.0
	assert_true(_fire(world, alice).ok)
	_run(world, RIFLE_INTERVAL - TICK * 2.0)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_ON_COOLDOWN)
	_run(world, TICK * 3.0)
	assert_true(_fire(world, alice).ok)


func test_a_fast_gun_keeps_its_rate_between_the_ticks() -> void:
	const PHYSICS: float = 1.0 / 60.0
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_rifle.automatic = true
	_rifle.fire_interval_sec = 0.075
	_rifle.magazine_size = BIG_MAGAZINE * 2
	_give_gun(world, alice, RIFLE, BIG_MAGAZINE * 2)
	# Asked for every tick: 0.075 s is no whole number of ticks.
	var shots: int = 0
	for _tick: int in range(600):
		shots += 1 if _fire(world, alice).ok else 0
		world.step_systems(PHYSICS)
	assert_true(absi(shots - 133) <= 1, "10 s at 800 a minute are 133 shots: %d" % shots)
	# A client that asks once per interval, its messages up to two ticks late:
	# none of them is refused.
	_run(world, 1.0)
	var late: Array[float] = [0.03, 0.0, 0.02, 0.0, 0.033, 0.01]
	var refused: int = 0
	var clock: float = 0.0
	for index: int in range(60):
		var arrives: float = index * 0.075 + late[index % late.size()]
		while clock < arrives:
			world.step_systems(PHYSICS)
			clock += PHYSICS
		refused += 0 if _fire(world, alice).ok else 1
	assert_eq(refused, 0)


func test_recoil_builds_bloom_that_widens_the_spread_and_recovers() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_rifle.spread_deg = 2.0
	_rifle.magazine_size = BIG_MAGAZINE
	_rifle.fire_interval_sec = TICK * 0.5
	_give_gun(world, alice, RIFLE, BIG_MAGAZINE)
	var service: FirearmService = _service(world)
	var steady_half: float = deg_to_rad(_rifle.spread_deg) * 0.5
	assert_eq(service.bloom_of(alice.player_id), 0.0)
	var first: ActionResult = _fire(world, alice)
	assert_true(absf(_yaw_of(alice, first.event["pellets"][0]["end"])) <= steady_half + TOLERANCE, "the first shot is steady")
	assert_true(absf(service.bloom_of(alice.player_id) - RIFLE_RECOIL) < TOLERANCE, "one shot, one recoil")
	_run(world, TICK)
	var expected: float = RIFLE_RECOIL - TICK * _settings.bloom_recovery_per_sec
	assert_true(absf(service.bloom_of(alice.player_id) - expected) < TOLERANCE, "it falls with action time")
	var widest: float = 0.0
	for shot: int in range(60):
		var result: ActionResult = _fire(world, alice)
		assert_true(result.ok, result.reason)
		widest = maxf(widest, absf(_yaw_of(alice, result.event["pellets"][0]["end"])))
		assert_true(service.bloom_of(alice.player_id) <= _settings.max_bloom, "capped")
		_run(world, TICK)
	assert_true(service.bloom_of(alice.player_id) > _settings.max_bloom - RIFLE_RECOIL, "near the cap while firing")
	assert_true(widest > steady_half, "wider than the steady spread: %s" % str(rad_to_deg(widest)))
	assert_true(widest <= steady_half * (1.0 + _settings.max_bloom) + TOLERANCE, "never wider than the cap allows")
	_run(world, _settings.max_bloom / _settings.bloom_recovery_per_sec + TICK * 2.0)
	assert_eq(service.bloom_of(alice.player_id), 0.0, "steady again")


# ------------------------------------------------------------ reload

func test_a_reload_takes_its_time_and_fills_from_several_stacks() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice, RIFLE, 1)
	_rifle.magazine_size = 8
	_give(world, alice, AMMO, AMMO_STACK)
	_give(world, alice, AMMO, 4)
	_give(world, alice, SHELLS, 2)
	assert_eq(_carried(world, alice, AMMO), 9)
	var started: ActionResult = _reload(world, alice, gun_id)
	assert_true(started.ok, started.reason)
	assert_eq(started.event["event_type"], FirearmService.EVENT_RELOAD_STARTED)
	assert_eq(started.event["attacker_id"], alice.player_id)
	assert_true(absf(float(started.event["duration_sec"]) - (RIFLE_RELOAD * _settings.kept_round_reload_share)) < TOLERANCE, "a round is left: nobody works the bolt")
	assert_eq(started.event["rounds"], 8, "how many go in: a full magazine beside the one in the chamber")
	assert_eq(started.event["firearm_id"], RIFLE)
	assert_eq(started.event["item_instance_id"], gun_id)
	assert_true(SaveService.is_json_safe(started.event))
	assert_true(_service(world).is_reloading(alice.player_id))
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_RELOADING)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_RELOADING, "no shot while reloading")
	_run(world, RIFLE_RELOAD * _settings.kept_round_reload_share - TICK * 2.0)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 1, "not yet")
	assert_eq(_carried(world, alice, AMMO), 9)
	_run(world, TICK * 3.0)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 9, "full, and one in the chamber")
	assert_eq(_carried(world, alice, AMMO), 1, "eight rounds left the stacks")
	assert_eq(_carried(world, alice, SHELLS), 2, "other ammunition is not touched")
	assert_false(_service(world).is_reloading(alice.player_id))
	var events: Array[Dictionary] = _service(world).drain_events()
	assert_eq(events.size(), 2)
	assert_eq(events[1]["event_type"], FirearmService.EVENT_RELOADED)
	assert_eq(events[1]["loaded_rounds"], 9)
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_MAGAZINE_FULL)
	assert_true(_fire(world, alice).ok, "and it fires again")
	# Fewer rounds than the magazine holds: what is there is loaded.
	_run(world, RIFLE_INTERVAL + TICK)
	assert_true(world.inventory.set_item_firearm_state(alice.inventory_id, gun_id, 0, 1.0).ok)
	_give(world, alice, AMMO, 1)
	var empty: Dictionary = _reload(world, alice).event
	assert_eq(empty["rounds"], 2, "no more than there are")
	assert_eq(empty["duration_sec"], RIFLE_RELOAD, "the bolt has to be closed too")
	_run(world, RIFLE_RELOAD + TICK)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 2)
	assert_eq(_carried(world, alice, AMMO), 0)
	assert_eq(_reload(world, alice).reason, FirearmService.REASON_NO_AMMO)


func test_only_a_closed_bolt_keeps_a_round_in_the_chamber() -> void:
	# [kind, open bolt, slots, loaded, how many it may hold then]
	var kinds := FirearmDefinition.Kind
	var magazine: PackedStringArray = ["magazine"]
	for case: Array in [
		[kinds.PISTOL, false, magazine, 0, 4], [kinds.PISTOL, false, magazine, 1, 5], [kinds.SMG, true, magazine, 1, 4],
		[kinds.SNIPER_RIFLE, false, magazine, 1, 5], [kinds.SNIPER_RIFLE, false, PackedStringArray(), 1, 4],
		[kinds.PUMP_SHOTGUN, false, PackedStringArray(), 1, 4], [kinds.REVOLVER, false, PackedStringArray(), 1, 4],
		[kinds.DOUBLE_SHOTGUN, false, PackedStringArray(), 1, 4],
	]:
		_rifle.kind = case[0]
		_rifle.open_bolt = case[1]
		_rifle.slots = case[2]
		assert_eq(_rifle.capacity(case[3]), case[4], str(case))


func test_a_gun_loaded_round_by_round_takes_as_long_as_there_are_rounds() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_shotgun.kind = FirearmDefinition.Kind.PUMP_SHOTGUN
	var fixed: float = RIFLE_RELOAD * _shotgun.reload_fixed_share
	var each: float = (RIFLE_RELOAD - fixed) / RIFLE_MAGAZINE
	var gun_id: String = _give_gun(world, alice, SHOTGUN, 1)
	_give(world, alice, SHELLS, AMMO_STACK)
	var started: Dictionary = _reload(world, alice).event
	assert_eq(started["rounds"], 3)
	assert_true(absf(float(started["duration_sec"]) - (fixed + each * 3.0)) < TOLERANCE)
	_run(world, fixed * 0.5 + each + TICK)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 2, "the first one is in")
	assert_eq(_carried(world, alice, SHELLS), AMMO_STACK - 1)
	assert_true(_service(world).is_reloading(alice.player_id))
	_run(world, each * 2.0)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 4, "all are in")
	assert_true(_service(world).is_reloading(alice.player_id), "but it is not closed yet")
	_run(world, fixed * 0.5 + TICK)
	assert_false(_service(world).is_reloading(alice.player_id))
	var events: Array[Dictionary] = _service(world).drain_events()
	assert_eq(events.size(), 2)
	assert_eq(events[1]["event_type"], FirearmService.EVENT_RELOADED)
	assert_eq(events[1]["loaded_rounds"], 4)
	# An empty one takes the whole time.
	assert_true(world.inventory.set_item_firearm_state(alice.inventory_id, gun_id, 0, 1.0).ok)
	_give(world, alice, SHELLS, 2)
	assert_true(absf(float(_reload(world, alice).event["duration_sec"]) - (RIFLE_RELOAD)) < TOLERANCE)


func test_the_trigger_ends_a_reload_round_by_round() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_shotgun.kind = FirearmDefinition.Kind.PUMP_SHOTGUN
	var fixed: float = RIFLE_RELOAD * _shotgun.reload_fixed_share
	var each: float = (RIFLE_RELOAD - fixed) / RIFLE_MAGAZINE
	var gun_id: String = _give_gun(world, alice, SHOTGUN, 0)
	_give(world, alice, SHELLS, AMMO_STACK)
	assert_true(_reload(world, alice).ok)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_RELOADING, "no round is in it yet")
	assert_true(_service(world).is_reloading(alice.player_id), "so it goes on")
	_run(world, fixed * 0.5 + each * 2.0 + TICK)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 2)
	_service(world).drain_events()
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_RELOADING, "the first pull closes the gun")
	assert_false(_service(world).is_reloading(alice.player_id))
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 2, "what is in stays in")
	assert_eq(_carried(world, alice, SHELLS), AMMO_STACK - 2)
	var events: Array[Dictionary] = _service(world).drain_events()
	assert_eq(events.size(), 1)
	assert_eq(events[0]["event_type"], FirearmService.EVENT_RELOAD_CANCELLED)
	assert_eq(events[0]["reason"], FirearmService.REASON_RELOAD_STOPPED)
	assert_eq(_fire(world, alice).reason, FirearmService.REASON_ON_COOLDOWN, "that takes a moment")
	_run(world, _settings.reload_stop_sec + TICK)
	assert_true(_fire(world, alice).ok, "then it fires")
	# A magazine is not left halfway.
	_give_gun(world, alice, RIFLE, 1)
	_give(world, alice, AMMO, 3)
	var rifle_id: String = world.inventory.items_in_inventory(alice.inventory_id).filter(func(item: ItemInstance) -> bool: return item.definition_id == RIFLE)[0].item_instance_id
	assert_true(_reload(world, alice, rifle_id).ok)
	assert_eq(_fire(world, alice, rifle_id).reason, FirearmService.REASON_RELOADING)
	assert_true(_service(world).is_reloading(alice.player_id))


func test_a_reload_is_cancelled_when_its_conditions_are_gone() -> void:
	var world: ServerWorld = _world()
	# [what happens during the reload, the reason of the cancellation]
	var cases: Array[Array] = [
		["drop", FirearmService.REASON_FIREARM_GONE],
		["no_ammo", FirearmService.REASON_NO_AMMO],
		["leave", FirearmService.REASON_NOT_ONLINE],
		["die", FirearmService.REASON_PLAYER_DEAD],
	]
	for case: Array in cases:
		var what: String = case[0]
		var player: PlayerState = world.join("player_" + what)
		var gun_id: String = _give_gun(world, player, RIFLE, 1)
		var ammo_id: String = _give(world, player, AMMO, 3)
		_service(world).drain_events()
		assert_true(_reload(world, player).ok, what)
		_run(world, RIFLE_RELOAD * 0.5)
		if what == "drop":
			assert_true(world.try_drop_item(player.player_id, gun_id).ok)
		elif what == "no_ammo":
			assert_true(world.remove_player_item(player.player_id, ammo_id, 3).ok)
		elif what == "leave":
			world.leave(player.player_id)
		else:
			_kill(world, player)
		_run(world, RIFLE_RELOAD)
		assert_false(_service(world).is_reloading(player.player_id), what)
		var events: Array[Dictionary] = _service(world).drain_events()
		assert_eq(events.size(), 2, "%s: started, cancelled" % what)
		if events.size() == 2:
			assert_eq(events[1]["event_type"], FirearmService.EVENT_RELOAD_CANCELLED, what)
			assert_eq(events[1]["reason"], case[1], what)
			assert_eq(events[1]["firearm_id"], RIFLE)
			assert_true(SaveService.is_json_safe(events[1]))
		assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 1, "%s: nothing was loaded" % what)
		if what != "no_ammo":
			assert_eq(world.inventory.get_item(ammo_id).quantity, 3, "%s: no round was taken" % what)


# ------------------------------------------------------------ wear

func test_the_last_use_breaks_the_gun() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice)
	var spare_id: String = _give_gun(world, alice)
	assert_true(world.inventory.set_item_firearm_state(alice.inventory_id, gun_id, 3, _rifle.condition_for_uses(2)).ok)
	assert_true(_service(world).request_aim(world, alice.player_id, true, gun_id).ok)
	var first: ActionResult = _fire(world, alice, gun_id)
	assert_eq(first.event["durability_left"], 1)
	assert_eq(first.event["firearm_broke"], false)
	_run(world, RIFLE_INTERVAL + TICK)
	var last: ActionResult = _fire(world, alice, gun_id)
	assert_true(last.ok, last.reason)
	assert_eq(last.event["durability_left"], 0)
	assert_eq(last.event["firearm_broke"], true)
	assert_eq((last.event["pellets"] as Array).size(), 1, "the last shot still flies")
	assert_true(world.inventory.get_item(gun_id).is_broken(), "the broken gun stays in the bag")
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 1, "with the round it still has")
	_service(world).drain_events()
	_run(world, RIFLE_INTERVAL + TICK)
	assert_eq(_service(world).drain_events().map(func(event: Dictionary) -> String: return event["event_type"]), [FirearmService.EVENT_LOWERED])
	_give(world, alice, AMMO, 5)
	for refused: ActionResult in [_fire(world, alice, gun_id), _reload(world, alice, gun_id), _service(world).request_aim(world, alice.player_id, true, gun_id)]:
		assert_eq(refused.reason, FirearmService.REASON_NO_FIREARM)
	var next: ActionResult = _fire(world, alice)
	assert_true(next.ok, "the next carried gun is used")
	assert_eq(next.event["item_instance_id"], spare_id)
	_run(world, RIFLE_INTERVAL + TICK)
	assert_true(world.inventory.set_item_condition(alice.inventory_id, gun_id, 0.5).ok)
	assert_eq(_fire(world, alice).event["durability_left"], RIFLE_SHOTS / 2 - 1, "repaired, it is the first gun again and fires that round")


func test_without_an_item_id_the_gun_in_the_lowest_slot_fires() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_give(world, alice, JUNK)
	var first_gun: String = _give_gun(world, alice)
	var second_gun: String = _give_gun(world, alice, SHOTGUN)
	assert_eq(_fire(world, alice).event["item_instance_id"], first_gun)
	_run(world, RIFLE_INTERVAL + TICK)
	var named: Dictionary = _fire(world, alice, second_gun).event
	assert_eq(named["item_instance_id"], second_gun, "the named gun when one is named")
	assert_eq(named["firearm_id"], SHOTGUN)


# ------------------------------------------------------------ determinism, save

## Fires `count` shots and returns their pellet rows.
func _shots(world: ServerWorld, player: PlayerState, count: int) -> Array:
	var rows: Array = []
	for shot: int in range(count):
		var result: ActionResult = _fire(world, player)
		assert_true(result.ok, result.reason)
		rows.append(result.event.get("pellets", []))
		_run(world, RIFLE_INTERVAL + TICK)
	return rows


func _random_shotgun() -> void:
	_settings.damage_roll_min = 0.5
	_settings.damage_roll_max = 1.5
	_settings.rng_seed = 4242
	# No bloom: a loaded world starts steady, and only the RNG is compared.
	_shotgun.recoil = 0.0
	_shotgun.base_damage = 0.01
	_shotgun.magazine_size = BIG_MAGAZINE


func test_the_same_seed_gives_the_same_shots() -> void:
	_random_shotgun()
	var runs: Array = []
	for run: int in range(2):
		var world: ServerWorld = _world()
		var alice: PlayerState = world.join("alice")
		_give_gun(world, alice, SHOTGUN, BIG_MAGAZINE)
		_spawn(world, alice.position + Vector3(0, 0, -3))
		runs.append(_shots(world, alice, 4))
	assert_eq(runs[0], runs[1], "same seed, same world: same pellets and damage")
	assert_ne(runs[0][0], runs[0][1], "but not the same shot twice")
	_settings.rng_seed = 4243
	var other: ServerWorld = _world()
	var bob: PlayerState = other.join("alice")
	_give_gun(other, bob, SHOTGUN, BIG_MAGAZINE)
	_spawn(other, bob.position + Vector3(0, 0, -3))
	assert_ne(_shots(other, bob, 4), runs[0], "another seed, other shots")


func test_save_load_continues_the_rng_and_keeps_the_gun() -> void:
	_random_shotgun()
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give_gun(world, alice, SHOTGUN, BIG_MAGAZINE)
	_spawn(world, alice.position + Vector3(0, 0, -3))
	_shots(world, alice, 3)
	var documents: Dictionary = world.to_documents()
	var saved: Dictionary = (documents["world_state"] as Dictionary)[ServerWorld.KEY_SYSTEMS][FirearmService.SYSTEM_ID]
	assert_eq(saved["schema_version"], FirearmService.SCHEMA_VERSION)
	assert_true(SaveService.is_json_safe(saved), "the firearm document is JSON-safe")
	assert_eq(saved.size(), 3, "only schema_version, rng_seed and rng_state are saved")
	assert_eq(SaveService.new(_root).save_world(WORLD, documents["world_state"], documents["players"]), OK)

	var loaded: Dictionary = SaveService.new(_root).load_world(WORLD)
	assert_eq(loaded["error"], OK)
	var restored_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(restored_world.restore_documents(loaded["world_state"], loaded["players"]).size(), 0)
	assert_eq(_service(restored_world).to_world_document(), _service(world).to_world_document(), "RNG seed and state survive save -> recreate -> load")
	var restored_alice: PlayerState = restored_world.join("alice")
	assert_eq(restored_alice.player_id, alice.player_id)
	var item: ItemInstance = restored_world.inventory.get_item(gun_id)
	assert_not_null(item, "the gun came back")
	if item != null:
		assert_eq(item.loaded_rounds, BIG_MAGAZINE - 3, "with its rounds")
		assert_eq(_shotgun.uses_left(item.condition), RIFLE_SHOTS - 3, "and its wear")
	assert_eq(_service(restored_world).cooldown_remaining(alice.player_id), 0.0, "intervals are not saved")
	# The rolls continue exactly where the saved world stopped.
	assert_eq(_shots(restored_world, restored_alice, 3), _shots(world, alice, 3), "the next pellets are the same")


func test_damaged_documents_are_refused() -> void:
	var service: FirearmService = _service(_world())
	var before: Dictionary = service.to_world_document()
	var broken_documents: Array[Dictionary] = [
		{},
		{"schema_version": 2, "rng_seed": "1", "rng_state": "1"},
		{"schema_version": "1", "rng_seed": "1", "rng_state": "1"},
		{"schema_version": 1, "rng_seed": "x", "rng_state": "1"},
		{"schema_version": 1, "rng_seed": "1"},
		{"schema_version": 1, "rng_seed": "1", "rng_state": "1.5"},
	]
	for broken: Dictionary in broken_documents:
		assert_true(service.restore_world_document(broken).size() > 0, "refused: %s" % str(broken))
		assert_eq(service.to_world_document(), before, "and nothing changed")
	assert_eq(service.restore_world_document(JSON.parse_string(JSON.stringify(before))).size(), 0, "its own document through JSON is accepted")
	assert_eq(service.to_world_document(), before)


func test_undrained_events_are_bounded() -> void:
	_settings.max_pending_events = 3
	_rifle.fire_interval_sec = TICK * 0.5
	_rifle.magazine_size = BIG_MAGAZINE
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	_give_gun(world, alice, RIFLE, BIG_MAGAZINE)
	for shot: int in range(5):
		assert_true(_fire(world, alice).ok)
		_run(world, TICK)
	assert_eq(_service(world).drain_events().size(), 3)
	assert_eq(_service(world).dropped_event_count, 2)
