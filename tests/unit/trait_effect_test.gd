extends TestCase
## What character traits DO (notes/skills-traits.md §6), no network: the two
## generic per-player hooks of ServerWorld, and for every wired effect a
## character with the trait against one without it, same inputs. The
## expected factor is read from the shipped trait data, so tuning a value
## does not break a test; the direction (more / less) is asserted too.

const WORLD: String = "trait_effect_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const EPSILON: float = 0.0005
const LETHAL_DAMAGE: float = 100000.0
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const SPAWN_TILE: Vector2i = Vector2i(5, 5)
const EAST: int = 1
const WEST: int = 3
const PLAIN_ITEM: String = "trait_effect_plain"
const LOCKER: String = "trait_effect_locker"
const LOOT: String = "trait_effect_loot"
const SEARCH_SEC: float = 2.0
const SIGHT_RANGE: float = 20.0
const INPUT_TIMEOUT_MSEC: int = 1000
const TEST_KEY: String = "test_modifier"

var _root: String = ""
var _zombie_settings: ZombieSettings = null
var _now_msec: int = 0


## A modifier system with fixed answers for TEST_KEY.
class FixedModifiers extends ServerSystem:
	var id: String = ""
	var factor: float = 1.0
	var bonus: float = 0.0
	var provides: bool = true
	var asked: int = 0

	func get_system_id() -> String:
		return id

	func provides_player_modifiers() -> bool:
		return provides

	func player_modifier(_player_id: String, key: String) -> float:
		asked += 1
		return factor if key == TEST_KEY else 1.0

	func player_bonus(_player_id: String, key: String) -> float:
		asked += 1
		return bonus if key == TEST_KEY else 0.0


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = ""
	_now_msec = 0
	_zombie_settings = ZombieSettings.new()
	_zombie_settings.dev_spawn_count = 0
	_zombie_settings.wander_pause_min_sec = NEVER
	_zombie_settings.wander_pause_max_sec = NEVER
	# Zombies that neither notice nor move unless a test says so.
	_zombie_settings.sight_range_m = 0.0
	_zombie_settings.hearing_multiplier = 0.0
	_zombie_settings.wander_speed_mps = 0.0


func after_each() -> void:
	if not _root.is_empty():
		SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config() -> CompositionConfig:
	# from_defaults() hands out shared cached resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = SPAWN
	# Scale 1: a second of step_systems() is a calendar second too.
	config.clock = WorldClockSettings.new()
	config.clock.time_scale = 1.0
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = 1.0
	config.zombie = _zombie_settings
	config.dev_seed = DevWorldSeed.new()
	config.require_character_creation = true
	# Enough points for any combination: these tests are about effects.
	config.trait_settings = TraitSettings.new()
	config.trait_settings.start_points = 100
	config.catalog = ConstructionTestKit.items()
	var plain: ItemDefinition = ItemDefinition.new()
	plain.definition_id = PLAIN_ITEM
	plain.max_stack = 1
	config.catalog.add(plain)
	config.structures = ConstructionTestKit.structures()
	config.containers = ContainerSettings.new()
	config.containers.search_duration_sec = SEARCH_SEC
	var table: LootTable = LootTable.new()
	table.table_id = LOOT
	table.rolls_min = 1
	table.rolls_max = 1
	table.item_definition_ids = PackedStringArray([PLAIN_ITEM])
	table.weights = PackedFloat32Array([1.0])
	table.quantities_min = PackedInt32Array([1])
	table.quantities_max = PackedInt32Array([1])
	config.loot_tables = LootTableCatalog.new()
	config.loot_tables.add(table)
	config.container_definitions = ContainerCatalog.new()
	var locker: ContainerDefinition = ContainerDefinition.new()
	locker.definition_id = LOCKER
	locker.slot_count = 4
	locker.loot_table_id = LOOT
	config.container_definitions.add(locker)
	config.world_cells = WorldCellSettings.new()
	config.world_cells.cell_size_m = 10.0
	config.world_cells.bounds_min_m = Vector2(-50.0, -50.0)
	config.world_cells.bounds_max_m = Vector2(50.0, 50.0)
	config.world_cells.active_radius_cells = 3
	config.world_cells.preload_radius_cells = 4
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.refresh_period_sec = 0.0
	return config


func _world() -> ServerWorld:
	var config: CompositionConfig = _config()
	var errors: PackedStringArray = config.validate()
	if not errors.is_empty():
		fail("test setup: invalid config: " + "; ".join(errors))
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	world.seed_new_world(DevWorldSeed.new())
	return world


## Joins `key` and creates its character with `traits`.
func _make(world: ServerWorld, key: String, traits: Array = []) -> PlayerState:
	var state: PlayerState = world.join(key)
	var created: ActionResult = world.create_character(state.player_id, key.capitalize(), {}, traits)
	if not created.ok:
		fail("test setup: character %s refused: %s" % [key, created.reason])
	return state


func _data() -> TraitCatalog:
	return TraitCatalog.load_directory()


## The shipped value of one effect of one trait.
func _value(trait_id: String, key: String) -> float:
	return _data().get_definition(trait_id).effect(key)


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _skills(world: ServerWorld) -> SkillService:
	return world.get_system(SkillService.SYSTEM_ID) as SkillService


func _status(world: ServerWorld) -> StatusService:
	return world.get_system(StatusService.SYSTEM_ID) as StatusService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _run(world: ServerWorld, seconds: float, tick: float = TICK) -> void:
	for index: int in range(roundi(seconds / tick)):
		world.step_systems(tick)


func _near(actual: float, expected: float, tolerance: float = EPSILON) -> bool:
	return absf(actual - expected) <= tolerance


func _hit(world: ServerWorld, player_id: String, type: Wound.Type, damage: float) -> Wound:
	var result: ActionResult = _survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, type, damage))
	if not result.ok:
		fail("test setup: damage refused: " + result.reason)
		return null
	var vitals: PlayerVitals = _survival(world).get_vitals(player_id)
	return vitals.injuries[vitals.injuries.size() - 1]


func _give(world: ServerWorld, player: PlayerState, definition_id: String) -> ActionResult:
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(player.position), player.position)
	return world.try_pickup(player.player_id, item_id)


# ------------------------------------------------------------ 1. the two hooks

func test_the_world_multiplies_modifiers_and_adds_bonuses_of_the_systems_that_provide_them() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = _make(world, "alice")
	# Nobody changes an unknown key: exactly neutral.
	assert_eq(world.player_modifier(alice.player_id, TEST_KEY), 1.0)
	assert_eq(world.player_bonus(alice.player_id, TEST_KEY), 0.0)
	var first: FixedModifiers = FixedModifiers.new()
	first.id = "test_modifiers_a"
	first.factor = 1.5
	first.bonus = 2.0
	var second: FixedModifiers = FixedModifiers.new()
	second.id = "test_modifiers_b"
	second.factor = 0.5
	second.bonus = 0.25
	var silent: FixedModifiers = FixedModifiers.new()
	silent.id = "test_modifiers_c"
	silent.factor = 100.0
	silent.bonus = 100.0
	silent.provides = false
	for system: FixedModifiers in [first, second, silent]:
		assert_eq(world.register_system(system), OK)
	assert_eq(world.player_modifier(alice.player_id, TEST_KEY), 0.75, "1.5 x 0.5; not clamped to 1 on the way")
	assert_eq(world.player_bonus(alice.player_id, TEST_KEY), 2.25)
	assert_eq(silent.asked, 0, "a system that does not provide modifiers is never asked")
	# A modifier may raise a value.
	second.factor = 2.0
	assert_eq(world.player_modifier(alice.player_id, TEST_KEY), 3.0)
	# Broken answers are ignored (and logged), never applied.
	second.factor = -1.0
	second.bonus = NAN
	assert_eq(world.player_modifier(alice.player_id, TEST_KEY), 1.5)
	assert_eq(world.player_bonus(alice.player_id, TEST_KEY), 2.0)
	second.factor = INF
	assert_eq(world.player_modifier(alice.player_id, TEST_KEY), 1.5)


func test_a_world_without_a_trait_system_is_neutral() -> void:
	var world: ServerWorld = ServerWorld.new(WORLD, GameplaySettings.new(), ItemCatalog.new())
	var survival: SurvivalService = SurvivalService.new(SurvivalSettings.new(), world.ids, world.clock)
	assert_eq(world.register_system(survival), OK)
	var alice: PlayerState = world.join("alice")
	for key: String in [PlayerModifier.HUNGER_RATE, PlayerModifier.WOUND_SEVERITY, PlayerModifier.skill_xp(SkillCatalog.MELEE), PlayerModifier.status_gain(StatusKind.FEAR), PlayerModifier.ZOMBIE_SIGHT_REACH]:
		assert_eq(world.player_modifier(alice.player_id, key), 1.0, key)
	for key: String in [PlayerModifier.ATTACK_STRESS, PlayerModifier.BLOOD_FEAR, PlayerModifier.BLOOD_NAUSEA]:
		assert_eq(world.player_bonus(alice.player_id, key), 0.0, key)
	# The survival rules run as they always did: the configured rate.
	var settings: SurvivalSettings = SurvivalSettings.new()
	world.clock.time_scale = 1.0
	for index: int in range(100):
		world.step_systems(1.0)
	assert_true(_near(survival.get_vitals(alice.player_id).hunger, settings.need_rate_per_world_sec(NeedKind.Kind.HUNGER) * 100.0, 0.000001))


func test_every_modifier_key_is_a_trait_effect_and_pending_effects_answer_nothing() -> void:
	for key: String in TraitService.DIRECT_MODIFIERS:
		assert_true(TraitEffect.is_multiplier(key), "%s is a multiplier effect" % key)
	for key: String in TraitService.DIRECT_BONUSES:
		assert_true(TraitEffect.ADDITIVE_KEYS.has(key), "%s is an additive effect" % key)
	assert_eq(PlayerModifier.status_gain(StatusKind.FEAR), TraitEffect.FEAR_GAIN)
	# Effects that have nowhere to go yet (docs/15 §34.3): the trait system
	# answers the neutral value whatever traits the character has.
	var world: ServerWorld = _world()
	var alice: PlayerState = _make(world, "alice", ["cornered_sprint", "clumsy", "claustrophobic", "night_vision", "keen_ears", "wide_view"])
	var traits: TraitService = world.get_system(TraitService.SYSTEM_ID) as TraitService
	assert_eq(traits.effect(alice.player_id, TraitEffect.PANIC_SPEED), _value("cornered_sprint", TraitEffect.PANIC_SPEED), "the data is there")
	for key: String in [TraitEffect.VIEW_ANGLE, TraitEffect.FAR_VISION, TraitEffect.HEARING_RANGE]:
		assert_eq(world.player_modifier(alice.player_id, key), 1.0, key)
	for key: String in [TraitEffect.PANIC_SPEED, TraitEffect.TRIP_CHANCE, TraitEffect.ENCLOSED_FEAR, TraitEffect.NIGHT_VISION, TraitEffect.INVENTORY_CAPACITY]:
		assert_eq(world.player_bonus(alice.player_id, key), 0.0, key)
	assert_eq(world.player_movement_multiplier(alice.player_id), 1.0, "nothing speeds up or slows down")


# ------------------------------------------------------------ 2. survival

func test_hunger_and_fatigue_rates_follow_the_traits_whatever_the_tick() -> void:
	var results: Array[Array] = []
	for tick: float in [1.0, 60.0]:
		var world: ServerWorld = _world()
		var plain: PlayerState = _make(world, "plain")
		var light: PlayerState = _make(world, "light", ["light_eater"])
		var hungry: PlayerState = _make(world, "hungry", ["bottomless_stomach", "heavy_sleeper"])
		_run(world, 600.0, tick)
		var survival: SurvivalService = _survival(world)
		var base: PlayerVitals = survival.get_vitals(plain.player_id)
		assert_true(base.hunger > 0.0 and base.fatigue > 0.0, "test setup: needs rise")
		assert_true(_near(survival.get_vitals(light.player_id).hunger, base.hunger * _value("light_eater", TraitEffect.HUNGER_RATE)), "a light eater gets hungry slower")
		assert_true(survival.get_vitals(light.player_id).hunger < base.hunger)
		assert_true(_near(survival.get_vitals(light.player_id).fatigue, base.fatigue), "and tires like anybody")
		assert_true(_near(survival.get_vitals(hungry.player_id).hunger, base.hunger * _value("bottomless_stomach", TraitEffect.HUNGER_RATE)))
		assert_true(survival.get_vitals(hungry.player_id).hunger > base.hunger)
		assert_true(_near(survival.get_vitals(hungry.player_id).fatigue, base.fatigue * _value("heavy_sleeper", TraitEffect.FATIGUE_RATE)), "a long sleeper tires sooner")
		assert_true(_near(survival.get_vitals(hungry.player_id).thirst, base.thirst), "thirst has no trait")
		results.append([survival.get_vitals(light.player_id).hunger, survival.get_vitals(hungry.player_id).fatigue])
	assert_true(_near(results[0][0], results[1][0]) and _near(results[0][1], results[1][1]), "the tick size does not matter")


func test_fatigue_recovery_follows_the_traits_while_resting() -> void:
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var players: Dictionary[String, PlayerState] = {
		"plain": _make(world, "plain"),
		"short": _make(world, "short", ["short_sleeper"]),
		"restless": _make(world, "restless", ["restless_sleeper"]),
	}
	const START: float = 60.0
	for key: String in players:
		survival.get_vitals(players[key].player_id).fatigue = START
		assert_true(survival.start_rest(players[key].player_id).ok)
	_run(world, 300.0, 1.0)
	var base_drop: float = START - survival.get_vitals(players["plain"].player_id).fatigue
	assert_true(base_drop > 0.0, "test setup: resting lowers fatigue")
	var short_drop: float = START - survival.get_vitals(players["short"].player_id).fatigue
	var restless_drop: float = START - survival.get_vitals(players["restless"].player_id).fatigue
	assert_true(_near(short_drop, base_drop * _value("short_sleeper", TraitEffect.FATIGUE_RECOVERY)), "%f against %f" % [short_drop, base_drop])
	assert_true(short_drop > base_drop)
	assert_true(_near(restless_drop, base_drop * _value("restless_sleeper", TraitEffect.FATIGUE_RECOVERY)))
	assert_true(restless_drop < base_drop)
	# Hunger keeps rising at the resting rate for all three alike.
	assert_true(_near(survival.get_vitals(players["short"].player_id).hunger, survival.get_vitals(players["plain"].player_id).hunger))


func test_food_sickness_chance_follows_the_traits_and_safe_food_stays_safe() -> void:
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var plain: PlayerState = _make(world, "plain")
	var iron: PlayerState = _make(world, "iron", ["iron_gut"])
	var weak: PlayerState = _make(world, "weak", ["sensitive_gut", "frail"])
	const CHANCE: float = 0.5
	var weak_factor: float = _value("sensitive_gut", TraitEffect.FOOD_SICKNESS_CHANCE) * _value("frail", TraitEffect.FOOD_SICKNESS_CHANCE)
	assert_eq(float(survival.consume_food(plain.player_id, 1.0, 0.0, 0.0, 0.0, CHANCE, "food").event["sickness_chance"]), CHANCE)
	var iron_chance: float = float(survival.consume_food(iron.player_id, 1.0, 0.0, 0.0, 0.0, CHANCE, "food").event["sickness_chance"])
	assert_true(_near(iron_chance, CHANCE * _value("iron_gut", TraitEffect.FOOD_SICKNESS_CHANCE)) and iron_chance < CHANCE)
	var weak_chance: float = float(survival.consume_food(weak.player_id, 1.0, 0.0, 0.0, 0.0, CHANCE, "food").event["sickness_chance"])
	assert_true(_near(weak_chance, minf(CHANCE * weak_factor, 1.0)) and weak_chance > CHANCE, "two traits multiply: %f" % weak_chance)
	assert_eq(float(survival.consume_food(weak.player_id, 1.0, 0.0, 0.0, 0.0, 0.95, "food").event["sickness_chance"]), 1.0, "never above certain")
	# Food that cannot make sick: no chance, no roll, for anybody.
	var rng_before: int = survival.get_vitals(weak.player_id).rng.state
	var safe: ActionResult = survival.consume_food(weak.player_id, 1.0, 0.0, 0.0, 0.0, 0.0, "food")
	assert_eq(float(safe.event["sickness_chance"]), 0.0)
	assert_false(bool(safe.event["sick"]))
	assert_eq(survival.get_vitals(weak.player_id).rng.state, rng_before)


func test_wounds_are_shallower_or_deeper_and_heal_faster_or_slower() -> void:
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var plain: PlayerState = _make(world, "plain")
	var tough: PlayerState = _make(world, "tough", ["tough_skin", "quick_healer"])
	var thin: PlayerState = _make(world, "thin", ["thin_skin", "slow_healer"])
	const DAMAGE: float = 20.0
	var base: Wound = _hit(world, plain.player_id, Wound.Type.BRUISE, DAMAGE)
	var shallow: Wound = _hit(world, tough.player_id, Wound.Type.BRUISE, DAMAGE)
	var deep: Wound = _hit(world, thin.player_id, Wound.Type.BRUISE, DAMAGE)
	assert_true(_near(shallow.severity, base.severity * _value("tough_skin", TraitEffect.WOUND_SEVERITY)) and shallow.severity < base.severity)
	assert_true(_near(deep.severity, base.severity * _value("thin_skin", TraitEffect.WOUND_SEVERITY)) and deep.severity > base.severity)
	var health: float = survival.get_vitals(plain.player_id).health
	assert_eq(survival.get_vitals(tough.player_id).health, health, "the health lost is the same")
	assert_eq(survival.get_vitals(thin.player_id).health, health)
	# Healing: the same time, a different share healed.
	var before: Array[float] = [base.severity, shallow.severity, deep.severity]
	_run(world, 3600.0, 60.0)
	var base_healed: float = before[0] - base.severity
	assert_true(base_healed > 0.0, "test setup: wounds heal")
	assert_true(_near(before[1] - shallow.severity, base_healed * _value("quick_healer", TraitEffect.WOUND_HEALING), 0.00001), "a quick healer")
	assert_true(before[1] - shallow.severity > base_healed)
	assert_true(_near(before[2] - deep.severity, base_healed * _value("slow_healer", TraitEffect.WOUND_HEALING), 0.00001), "a slow healer")
	assert_true(before[2] - deep.severity < base_healed)


func test_infection_chance_and_sprint_cost_follow_the_traits() -> void:
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var plain: PlayerState = _make(world, "plain")
	var weak: PlayerState = _make(world, "weak", ["frail", "asthmatic"])
	var base_chance: float = float(survival.apply_infection_exposure(plain.player_id, InfectionState.Exposure.SCRATCH, "zombie_000001").event["chance"])
	var weak_chance: float = float(survival.apply_infection_exposure(weak.player_id, InfectionState.Exposure.SCRATCH, "zombie_000001").event["chance"])
	assert_true(base_chance > 0.0 and base_chance < 0.7, "test setup: a scratch may infect (%f)" % base_chance)
	assert_true(_near(weak_chance, base_chance * _value("frail", TraitEffect.INFECTION_CHANCE)) and weak_chance > base_chance)
	# One second of running.
	var full: float = survival.get_vitals(plain.player_id).stamina
	assert_true(survival.try_sprint(plain.player_id, 1.0))
	assert_true(survival.try_sprint(weak.player_id, 1.0))
	var base_cost: float = full - survival.get_vitals(plain.player_id).stamina
	var weak_cost: float = full - survival.get_vitals(weak.player_id).stamina
	assert_true(base_cost > 0.0)
	assert_true(_near(weak_cost, base_cost * _value("asthmatic", TraitEffect.SPRINT_STAMINA_COST)) and weak_cost > base_cost, "asthma: %f against %f" % [weak_cost, base_cost])


# ------------------------------------------------------------ 3. status

func test_fear_rises_slower_or_faster_with_the_traits() -> void:
	var world: ServerWorld = _world()
	var status: StatusService = _status(world)
	var plain: PlayerState = _make(world, "plain")
	var steady: PlayerState = _make(world, "steady", ["steady_nerves"])
	var faint: PlayerState = _make(world, "faint", ["faint_hearted"])
	for offset: Vector3 in [Vector3(4.0, 0.0, 0.0), Vector3(-4.0, 0.0, 0.0), Vector3(0.0, 0.0, 4.0), Vector3(0.0, 0.0, -4.0)]:
		assert_true(_zombies(world).spawn_zombie(world, SPAWN + offset).ok)
	_run(world, 1.0)
	var base: float = status.value_of(plain.player_id, StatusKind.FEAR)
	assert_true(base > 5.0 and base < 60.0, "test setup: fear is still rising (%f)" % base)
	assert_true(_near(status.value_of(steady.player_id, StatusKind.FEAR), base * _value("steady_nerves", TraitEffect.FEAR_GAIN), 0.01))
	assert_true(status.value_of(steady.player_id, StatusKind.FEAR) < base)
	assert_true(_near(status.value_of(faint.player_id, StatusKind.FEAR), base * _value("faint_hearted", TraitEffect.FEAR_GAIN), 0.01))
	assert_true(status.value_of(faint.player_id, StatusKind.FEAR) > base)
	# Where fear ends up is the same for all: only the way there differs.
	_run(world, 10.0)
	assert_true(_near(status.value_of(steady.player_id, StatusKind.FEAR), status.value_of(plain.player_id, StatusKind.FEAR), 0.01))


func test_its_own_blood_frightens_and_sickens_the_squeamish_whatever_the_tick() -> void:
	var results: Array[Array] = []
	for tick: float in [0.05, 0.5]:
		var world: ServerWorld = _world()
		var status: StatusService = _status(world)
		var plain: PlayerState = _make(world, "plain")
		var squeamish: PlayerState = _make(world, "squeamish", ["blood_squeamish"])
		var calm: PlayerState = _make(world, "calm", ["blood_squeamish"])
		for player: PlayerState in [plain, squeamish]:
			assert_true(_hit(world, player.player_id, Wound.Type.BITE, 30.0).is_bleeding, "test setup: the bite bleeds")
		# The first tick only notices the bleeding (levels of the tick before).
		world.step_systems(tick)
		var fear_start: float = status.value_of(squeamish.player_id, StatusKind.FEAR)
		var nausea_start: float = status.value_of(squeamish.player_id, StatusKind.NAUSEA)
		const SECONDS: float = 5.0
		_run(world, SECONDS, tick)
		assert_eq(status.value_of(plain.player_id, StatusKind.FEAR), 0.0, "bleeding alone frightens nobody")
		assert_eq(status.value_of(plain.player_id, StatusKind.NAUSEA), 0.0)
		assert_eq(status.value_of(calm.player_id, StatusKind.FEAR), 0.0, "no blood, no reaction")
		var fear: float = status.value_of(squeamish.player_id, StatusKind.FEAR) - fear_start
		var nausea: float = status.value_of(squeamish.player_id, StatusKind.NAUSEA) - nausea_start
		assert_true(_near(fear, _value("blood_squeamish", TraitEffect.BLOOD_FEAR) * SECONDS, 0.01), "fear per second: %f" % fear)
		# Nausea also wears off a little meanwhile (calendar time).
		assert_true(nausea > 0.0 and nausea <= _value("blood_squeamish", TraitEffect.BLOOD_NAUSEA) * SECONDS + EPSILON and nausea > _value("blood_squeamish", TraitEffect.BLOOD_NAUSEA) * SECONDS * 0.95, "nausea per second: %f" % nausea)
		results.append([fear, nausea])
		# Bandaged: the reaction stops and fear falls again.
		for wound_id: String in _survival(world).bleeding_wound_ids(squeamish.player_id):
			assert_true(_survival(world).stop_bleeding(squeamish.player_id, wound_id).ok)
		world.step_systems(tick)
		var after_stop: float = status.value_of(squeamish.player_id, StatusKind.FEAR)
		_run(world, 1.0, tick)
		assert_true(status.value_of(squeamish.player_id, StatusKind.FEAR) < after_stop)
	assert_true(_near(results[0][0], results[1][0], 0.01) and _near(results[0][1], results[1][1], 0.01), "the tick size does not matter")


func test_an_attack_stresses_a_pacifist_and_teaches_it_less() -> void:
	var world: ServerWorld = _world()
	var status: StatusService = _status(world)
	var skills: SkillService = _skills(world)
	var combat: CombatService = world.get_system(CombatService.SYSTEM_ID) as CombatService
	var plain: PlayerState = _make(world, "plain")
	var pacifist: PlayerState = _make(world, "pacifist", ["pacifist"])
	for player: PlayerState in [plain, pacifist]:
		var swung: ActionResult = combat.request_melee_attack(world, player.player_id, 0.0)
		assert_true(swung.ok, swung.reason)
	assert_eq(status.value_of(plain.player_id, StatusKind.STRESS), 0.0)
	assert_true(_near(status.value_of(pacifist.player_id, StatusKind.STRESS), _value("pacifist", TraitEffect.ATTACK_STRESS)), "one swing: %f" % status.value_of(pacifist.player_id, StatusKind.STRESS))
	# Melee experience: ten hits.
	for index: int in range(10):
		skills.record_melee_swing(plain.player_id, true)
		skills.record_melee_swing(pacifist.player_id, true)
	var base_xp: int = skills.xp_of(plain.player_id, SkillCatalog.MELEE)
	assert_eq(base_xp, 10 * skills.settings().melee_xp_per_hit)
	assert_eq(skills.xp_of(pacifist.player_id, SkillCatalog.MELEE), roundi(float(base_xp) * _value("pacifist", TraitEffect.COMBAT_XP_GAIN)))
	assert_true(skills.xp_of(pacifist.player_id, SkillCatalog.MELEE) < base_xp)
	# Other skills are not touched by it.
	skills.record_treatment(plain.player_id)
	skills.record_treatment(pacifist.player_id)
	assert_eq(skills.xp_of(pacifist.player_id, SkillCatalog.MEDICAL), skills.xp_of(plain.player_id, SkillCatalog.MEDICAL))


# ------------------------------------------------------------ 4. skills

func test_experience_follows_the_learning_traits_and_fractions_are_kept() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var plain: PlayerState = _make(world, "plain")
	var fast: PlayerState = _make(world, "fast", ["fast_learner"])
	var slow: PlayerState = _make(world, "slow", ["late_bloomer"])
	var medic: PlayerState = _make(world, "medic", ["first_aid_course"])
	var medic_start: int = skills.xp_of(medic.player_id, SkillCatalog.MEDICAL)
	const TIMES: int = 20
	for index: int in range(TIMES):
		for player: PlayerState in [plain, fast, slow, medic]:
			skills.record_treatment(player.player_id)
			skills.record_melee_swing(player.player_id, true)
	var medical: int = TIMES * skills.settings().medical_xp_per_treatment
	var melee: int = TIMES * skills.settings().melee_xp_per_hit
	assert_eq(skills.xp_of(plain.player_id, SkillCatalog.MEDICAL), medical)
	assert_eq(skills.xp_of(fast.player_id, SkillCatalog.MEDICAL), roundi(float(medical) * _value("fast_learner", TraitEffect.XP_GAIN)))
	assert_eq(skills.xp_of(fast.player_id, SkillCatalog.MELEE), roundi(float(melee) * _value("fast_learner", TraitEffect.XP_GAIN)), "small amounts add up: no fraction is lost")
	assert_true(skills.xp_of(fast.player_id, SkillCatalog.MELEE) > melee)
	assert_eq(skills.xp_of(slow.player_id, SkillCatalog.MELEE), roundi(float(melee) * _value("late_bloomer", TraitEffect.XP_GAIN)))
	assert_true(skills.xp_of(slow.player_id, SkillCatalog.MELEE) < melee)
	# A skill trait teaches its own skill faster and no other.
	var medic_factor: float = float(_data().get_definition("first_aid_course").skill_xp_multipliers[SkillCatalog.MEDICAL])
	assert_eq(skills.xp_of(medic.player_id, SkillCatalog.MEDICAL) - medic_start, roundi(float(medical) * medic_factor))
	assert_eq(skills.xp_of(medic.player_id, SkillCatalog.MELEE), melee)
	# Construction goes through the same factor (record_structure_built).
	var builder: PlayerState = _make(world, "builder", ["handy"])
	var builder_start: int = skills.xp_of(builder.player_id, SkillCatalog.CONSTRUCTION)
	assert_true(skills.record_structure_built(builder.player_id).ok)
	assert_true(skills.record_structure_built(plain.player_id).ok)
	var handy_factor: float = float(_data().get_definition("handy").skill_xp_multipliers[SkillCatalog.CONSTRUCTION])
	assert_eq(skills.xp_of(builder.player_id, SkillCatalog.CONSTRUCTION) - builder_start, int(floor(float(skills.settings().building_xp_per_structure) * handy_factor + 0.0001)))
	assert_eq(skills.xp_of(plain.player_id, SkillCatalog.CONSTRUCTION), skills.settings().building_xp_per_structure)
	# The direct API (add_xp) stays exact: rules, not callers, are modified.
	assert_true(skills.add_xp(fast.player_id, SkillCatalog.COOKING, 10).ok)
	assert_eq(skills.xp_of(fast.player_id, SkillCatalog.COOKING), 10)


func test_a_created_character_starts_at_the_levels_of_its_traits_once() -> void:
	_root = "user://test_saves/trait_effect_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var skills: SkillService = _skills(world)
	var alice: PlayerState = _make(world, "alice", ["handy", "regular_exercise", "strong_build"])
	var alice_id: String = alice.player_id
	var data: TraitCatalog = _data()
	var levels: Dictionary[String, int] = data.skill_start_levels(PackedStringArray(["handy", "regular_exercise", "strong_build"]))
	assert_eq(levels.size(), 4, "test setup: carpentry, construction, fitness, strength")
	for skill_id: String in levels:
		assert_eq(skills.level_of(alice_id, skill_id), levels[skill_id], skill_id)
		assert_eq(skills.xp_of(alice_id, skill_id), SkillRules.xp_to_reach(levels[skill_id], skills.settings()), "exactly the start of that level")
	assert_eq(skills.level_of(alice_id, SkillCatalog.MELEE), SkillSettings.MIN_LEVEL, "nothing else is raised")
	var bob: PlayerState = _make(world, "bob")
	assert_eq(skills.rows_of(bob.player_id).size(), 0, "a character without traits starts with nothing")
	# The character lives on: some experience, and hunger took fitness away.
	assert_true(skills.add_xp(alice_id, SkillCatalog.CONSTRUCTION, 30).ok)
	assert_true(skills.change_condition(alice_id, SkillCatalog.FITNESS, -120).ok)
	var construction_xp: int = skills.xp_of(alice_id, SkillCatalog.CONSTRUCTION)
	var fitness_xp: int = skills.xp_of(alice_id, SkillCatalog.FITNESS)
	assert_true(fitness_xp < SkillRules.xp_to_reach(levels[SkillCatalog.FITNESS], skills.settings()))
	# Leaving and coming back gives nothing again.
	world.leave(alice_id)
	assert_not_null(world.join("alice"))
	assert_eq(skills.xp_of(alice_id, SkillCatalog.FITNESS), fitness_xp, "a reconnect is not a creation")
	# Nor does a restart.
	assert_eq(persistence.save(world), OK)
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	assert_not_null(restored.join("alice"))
	var restored_skills: SkillService = _skills(restored)
	assert_eq(restored_skills.xp_of(alice_id, SkillCatalog.FITNESS), fitness_xp, "a loaded character keeps what it had")
	assert_eq(restored_skills.xp_of(alice_id, SkillCatalog.CONSTRUCTION), construction_xp)
	assert_eq(restored_skills.level_of(alice_id, SkillCatalog.STRENGTH), levels[SkillCatalog.STRENGTH])
	# Death: the next character has the start levels of ITS traits only.
	assert_true(_survival(restored).apply_damage(alice_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok)
	_run(restored, 2.0)
	var next: ActionResult = restored.create_character(alice_id, "Alice Two", {}, ["angler"])
	assert_true(next.ok, next.reason)
	assert_eq(restored_skills.level_of(alice_id, SkillCatalog.FISHING), int(data.get_definition("angler").skill_start_levels[SkillCatalog.FISHING]))
	assert_eq(restored_skills.rows_of(alice_id).size(), 1, "construction, fitness and strength went with the dead character")
	# A character the server starts by itself has no traits and no levels.
	var lenient_config: CompositionConfig = _config()
	lenient_config.require_character_creation = false
	var lenient: ServerWorld = ServerComposition.create_world(WORLD + "_lenient", lenient_config)
	var carol: PlayerState = lenient.join("carol")
	assert_eq(_skills(lenient).rows_of(carol.player_id).size(), 0)


func test_set_start_level_only_raises_and_checks_its_arguments() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = _make(world, "alice")
	assert_eq(skills.set_start_level(alice.player_id, "no_such_skill", 2).reason, SkillService.REASON_UNKNOWN_SKILL)
	assert_eq(skills.set_start_level(alice.player_id, SkillCatalog.COOKING, 0).reason, SkillService.REASON_BAD_AMOUNT)
	assert_eq(skills.set_start_level(alice.player_id, SkillCatalog.COOKING, skills.settings().max_level + 1).reason, SkillService.REASON_BAD_AMOUNT)
	assert_eq(skills.set_start_level("", SkillCatalog.COOKING, 2).reason, SkillService.REASON_INVALID_PLAYER)
	assert_true(skills.set_start_level(alice.player_id, SkillCatalog.COOKING, 3).ok)
	assert_eq(skills.level_of(alice.player_id, SkillCatalog.COOKING), 3)
	var xp: int = skills.xp_of(alice.player_id, SkillCatalog.COOKING)
	assert_true(skills.set_start_level(alice.player_id, SkillCatalog.COOKING, 2).ok, "a lower level changes nothing")
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.COOKING), xp)
	assert_true(skills.set_start_level(alice.player_id, SkillCatalog.FITNESS, 2).ok, "fitness and strength too")
	assert_eq(skills.level_of(alice.player_id, SkillCatalog.FITNESS), 2)


# ------------------------------------------------------------ 5. zombies and noise

func test_visibility_and_footsteps_follow_the_traits() -> void:
	var world: ServerWorld = _world()
	var plain: PlayerState = _make(world, "plain")
	var grey: PlayerState = _make(world, "grey", ["grey_presence", "cat_step"])
	var loud: PlayerState = _make(world, "loud", ["loud_presence", "clumsy"])
	_run(world, 1.0)
	var base_visibility: float = world.player_visibility_multiplier(plain.player_id)
	assert_true(base_visibility > 0.0)
	assert_true(_near(world.player_visibility_multiplier(grey.player_id), base_visibility * _value("grey_presence", TraitEffect.ZOMBIE_VISIBILITY)), "harder to see")
	assert_eq(world.player_visibility_multiplier(loud.player_id), base_visibility, "the visibility hook can only hide")
	assert_eq(world.player_modifier(loud.player_id, PlayerModifier.ZOMBIE_SIGHT_REACH), _value("loud_presence", TraitEffect.ZOMBIE_VISIBILITY), "standing out is a longer reach")
	assert_eq(world.player_modifier(grey.player_id, PlayerModifier.ZOMBIE_SIGHT_REACH), 1.0)
	assert_eq(world.player_modifier(plain.player_id, PlayerModifier.ZOMBIE_SIGHT_REACH), 1.0)
	var base_loudness: float = world.player_footstep_loudness_multiplier(plain.player_id)
	assert_true(_near(world.player_footstep_loudness_multiplier(grey.player_id), base_loudness * _value("cat_step", TraitEffect.FOOTSTEP_LOUDNESS)))
	assert_true(world.player_footstep_loudness_multiplier(grey.player_id) < base_loudness)
	assert_true(_near(world.player_footstep_loudness_multiplier(loud.player_id), base_loudness * _value("clumsy", TraitEffect.FOOTSTEP_LOUDNESS)))
	assert_true(world.player_footstep_loudness_multiplier(loud.player_id) > base_loudness)


## A fresh world: one zombie at the origin looking along -Z and a character
## with `traits` standing still `distance` metres in front of it. True when
## the zombie notices it within a few decisions.
func _zombie_sees(traits: Array, distance: float) -> bool:
	_zombie_settings.sight_range_m = SIGHT_RANGE
	var world: ServerWorld = _world()
	var alice: PlayerState = _make(world, "alice", traits)
	alice.position = Vector3(0.0, 0.0, -distance)
	# Let the placement (a jump) age out of the movement memory.
	for tick: int in range(roundi((PostureSettings.load_or_default().moving_memory_sec + 0.3) / TICK)):
		_tick(world)
	var spawned: ActionResult = _zombies(world).spawn_zombie(world, Vector3.ZERO, 0.0)
	var zombie_id: String = str(spawned.event.get("zombie_id", ""))
	for tick: int in range(roundi(1.5 / TICK)):
		_tick(world)
		if _zombies(world).get_zombie(zombie_id).target_player_id == alice.player_id:
			return true
	return false


func _tick(world: ServerWorld) -> void:
	_now_msec += roundi(TICK * 1000.0)
	world.step_movement(TICK, _now_msec, INPUT_TIMEOUT_MSEC)
	world.step_systems(TICK)


func test_a_zombie_sees_a_grey_character_later_and_a_loud_one_sooner() -> void:
	_zombie_settings.sight_range_m = SIGHT_RANGE
	var still_range: float = _zombie_settings.effective_sight_range_m() * PostureSettings.load_or_default().standing_still_visibility
	var grey_factor: float = _value("grey_presence", TraitEffect.ZOMBIE_VISIBILITY)
	var loud_factor: float = _value("loud_presence", TraitEffect.ZOMBIE_VISIBILITY)
	assert_true(grey_factor < 0.97 and loud_factor > 1.03, "test setup: the factors leave room for a distance between")
	# Just inside the usual range: seen, unless grey.
	var inside: float = still_range * (1.0 + grey_factor) / 2.0
	assert_true(_zombie_sees([], inside), "a usual character at %f m" % inside)
	assert_false(_zombie_sees(["grey_presence"], inside), "a grey one is not")
	# Just outside it: not seen, unless loud.
	var outside: float = still_range * (1.0 + loud_factor) / 2.0
	assert_false(_zombie_sees([], outside), "a usual character at %f m" % outside)
	assert_true(_zombie_sees(["loud_presence"], outside), "a loud one is")
	assert_false(_zombie_sees(["loud_presence"], still_range * loud_factor * 1.05), "but not beyond its longer reach")


# ------------------------------------------------------------ 6. hands

func test_inventory_capacity_follows_the_character_and_survives_a_restart() -> void:
	_root = "user://test_saves/trait_effect_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var base: int = config.gameplay.inventory_slot_capacity
	var extra: int = roundi(_value("packing_expert", TraitEffect.INVENTORY_CAPACITY))
	assert_true(extra > 0)
	var plain: PlayerState = _make(world, "plain")
	var packer: PlayerState = _make(world, "packer", ["packing_expert"])
	var packer_id: String = packer.player_id
	assert_eq(world.inventory.capacity_of(plain.inventory_id), base)
	assert_eq(world.inventory.capacity_of(packer.inventory_id), base + extra)
	for index: int in range(base):
		assert_true(_give(world, plain, PLAIN_ITEM).ok)
	assert_eq(_give(world, plain, PLAIN_ITEM).reason, InventoryService.REASON_INVENTORY_FULL)
	for index: int in range(base + extra):
		assert_true(_give(world, packer, PLAIN_ITEM).ok, "slot %d" % index)
	assert_eq(_give(world, packer, PLAIN_ITEM).reason, InventoryService.REASON_INVENTORY_FULL)
	# A capacity that would lose something is refused.
	assert_eq(world.inventory.set_capacity(packer.inventory_id, base).reason, InventoryService.REASON_SLOT_IN_USE)
	assert_eq(world.inventory.set_capacity(packer.inventory_id, 0).reason, InventoryService.REASON_BAD_CAPACITY)
	assert_eq(world.inventory.set_capacity("inventory_999999", base).reason, InventoryService.REASON_UNKNOWN_INVENTORY)
	# Save, restart, come back: the same capacity, everything still carried.
	assert_eq(persistence.save(world), OK)
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	var packer_again: PlayerState = restored.join("packer")
	assert_eq(restored.inventory.capacity_of(packer_again.inventory_id), base + extra)
	assert_eq(restored.inventory.items_in_inventory(packer_again.inventory_id).size(), base + extra)
	# The next character without the trait has the usual capacity again.
	assert_true(_survival(restored).apply_damage(packer_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok)
	_run(restored, 2.0)
	assert_eq(restored.inventory.items_in_inventory(packer_again.inventory_id).size(), 0, "the dead character put everything down")
	assert_true(restored.create_character(packer_id, "Packer Two", {}, []).ok)
	assert_eq(restored.inventory.capacity_of(packer_again.inventory_id), base)


func test_searching_and_building_follow_the_hands() -> void:
	var world: ServerWorld = _world()
	var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var plain: PlayerState = _make(world, "plain")
	var quick: PlayerState = _make(world, "quick", ["quick_hands"])
	var clumsy: PlayerState = _make(world, "clumsy", ["clumsy_hands"])
	# Searching: the configured time divided by the speed.
	var offsets: Array[Vector3] = [Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0)]
	var search_secs: Array[float] = []
	var players: Array[PlayerState] = [plain, quick, clumsy]
	for index: int in range(players.size()):
		var created: ActionResult = containers.create_container(world, LOCKER, SPAWN + offsets[index])
		assert_true(created.ok, created.reason)
		containers.drain_events()
		assert_true(containers.try_open(world, players[index].player_id, str(created.event.get("container_id", ""))).ok)
		for event: Dictionary in containers.drain_events():
			if str(event.get("event_type", "")) == ContainerService.EVENT_SESSION:
				search_secs.append(float(event.get("search_sec", 0.0)))
	assert_eq(search_secs.size(), 3)
	assert_eq(search_secs[0], SEARCH_SEC)
	assert_true(_near(search_secs[1], SEARCH_SEC / _value("quick_hands", TraitEffect.SEARCH_SPEED)) and search_secs[1] < SEARCH_SEC)
	assert_true(_near(search_secs[2], SEARCH_SEC / _value("clumsy_hands", TraitEffect.SEARCH_SPEED)) and search_secs[2] > SEARCH_SEC)
	# The quick one is done while the others still search.
	_run(world, search_secs[1] + 2.0 * TICK)
	assert_eq(containers.session_phase(quick.player_id), ContainerService.PHASE_OPEN)
	assert_eq(containers.session_phase(plain.player_id), ContainerService.PHASE_SEARCHING)
	_run(world, SEARCH_SEC - search_secs[1])
	assert_eq(containers.session_phase(plain.player_id), ContainerService.PHASE_OPEN)
	assert_eq(containers.session_phase(clumsy.player_id), ContainerService.PHASE_SEARCHING)
	_run(world, search_secs[2] - SEARCH_SEC)
	assert_eq(containers.session_phase(clumsy.player_id), ContainerService.PHASE_OPEN)
	for player: PlayerState in players:
		containers.try_close(world, player.player_id, "")
	# Building work: clumsy hands do less work per second.
	var plain_wall: ActionResult = building.try_place(world, plain.player_id, ConstructionTestKit.ENDLESS_WALL, SPAWN_TILE, EAST)
	var clumsy_wall: ActionResult = building.try_place(world, clumsy.player_id, ConstructionTestKit.ENDLESS_WALL, SPAWN_TILE, WEST)
	assert_true(plain_wall.ok, plain_wall.reason)
	assert_true(clumsy_wall.ok, clumsy_wall.reason)
	var plain_id: String = str(plain_wall.event.get(BuildingService.KEY_STRUCTURE_ID, ""))
	var clumsy_id: String = str(clumsy_wall.event.get(BuildingService.KEY_STRUCTURE_ID, ""))
	var set_plain: ActionResult = building.try_set_work(world, plain.player_id, plain_id, true)
	var set_clumsy: ActionResult = building.try_set_work(world, clumsy.player_id, clumsy_id, true)
	assert_true(set_plain.ok, set_plain.reason)
	assert_true(set_clumsy.ok, set_clumsy.reason)
	_run(world, 10.0)
	var plain_progress: float = building.get_structure(plain_id).construction_progress
	var clumsy_progress: float = building.get_structure(clumsy_id).construction_progress
	assert_true(plain_progress > 0.0)
	assert_true(_near(clumsy_progress / plain_progress, _value("clumsy_hands", TraitEffect.WORK_SPEED), 0.001), "work x speed: %f / %f" % [clumsy_progress, plain_progress])
	assert_true(clumsy_progress < plain_progress)


# ------------------------------------------------------------ 7. the HUD line

func test_the_hud_names_the_traits_of_the_own_character() -> void:
	var data: TraitCatalog = _data()
	assert_eq(TraitPresentationFormatter.build_trait_lines(PackedStringArray(), data).size(), 0, "no traits, no line")
	var one: PackedStringArray = TraitPresentationFormatter.build_trait_lines(PackedStringArray(["cooks_touch", "steady_nerves"]), data)
	assert_eq(one, PackedStringArray(["특성: 손맛, 담력"]))
	var many: PackedStringArray = TraitPresentationFormatter.build_trait_lines(PackedStringArray(["cooks_touch", "steady_nerves", "faint_hearted", "angler", "retired_trait"]), null)
	assert_eq(many.size(), 2, "four names to a line")
	assert_true(many[0].begins_with(TraitPresentationFormatter.HUD_PREFIX) and many[1].ends_with("retired_trait"), "an unknown trait shows its id")
