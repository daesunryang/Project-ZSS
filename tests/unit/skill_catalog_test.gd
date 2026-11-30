extends TestCase
## One skill list for players and NPCs (notes/skills-traits.md, 2026-11-30):
## SkillCatalog (25 skills, groups, kinds, legacy ids), the move of a
## player's saved skills from fragment schema 1 to 2, the NPC definitions on
## the new ids, fitness and strength (up with running and work, down while
## starving, bounds, tick size), and the experience each existing server
## action gives. No nodes. F-9 rules: tests/unit/skill_test.gd; network:
## tests/integration/skill_net_test.gd.

const WORLD: String = "skill_catalog_test_world"
const NEVER: float = 1.0e9
const FROZEN_NEED_HOURS: float = 100000.0
const TICK: float = 0.05
const AIM_PLUS_X: float = -PI / 2.0
const BANDAGE: String = "sk_bandage"
const LACERATION_DAMAGE: float = 20.0
const LETHAL_DAMAGE: float = 100000.0
const HOUR: float = 3600.0
const STARVING: float = 80.0
const STARVING_HOURS: float = 10.5
const NPC_DIR: String = "res://resources/definitions/npcs/"
const CONSTRUCTION: String = SkillCatalog.CONSTRUCTION
const REPAIR: String = SkillCatalog.REPAIR
const FITNESS: String = SkillCatalog.FITNESS
const STRENGTH: String = SkillCatalog.STRENGTH

var _settings: SkillSettings = null
var _survival_settings: SurvivalSettings = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = SkillSettings.new()
	_survival_settings = SurvivalSettings.new()
	_survival_settings.hunger_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.thirst_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.fatigue_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.respawn_delay_sec = NEVER


func after_each() -> void:
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	# from_defaults() hands out shared cached resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.clock = WorldClockSettings.new()
	config.clock.time_scale = 1.0
	config.survival = _survival_settings
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.skills = _settings
	var catalog: ItemCatalog = ItemCatalog.new()
	var bandage: ItemDefinition = ItemDefinition.new()
	bandage.definition_id = BANDAGE
	bandage.max_stack = 5
	bandage.treat_bleeding_wound_count = 1
	catalog.add(bandage)
	config.catalog = catalog
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	world.seed_new_world(DevWorldSeed.new())
	return world


func _skills(world: ServerWorld) -> SkillService:
	return world.get_system(SkillService.SYSTEM_ID) as SkillService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value)) as Dictionary


func _parse(fragment: Dictionary) -> PlayerSkills:
	var parsed: Array = PlayerSkills.from_dict(fragment, _settings)
	assert_eq((parsed[1] as PackedStringArray).size(), 0, "; ".join(parsed[1] as PackedStringArray))
	return parsed[0] as PlayerSkills


func _wound(world: ServerWorld, player_id: String, amount: float) -> void:
	var hit: ActionResult = _survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.LACERATION, amount))
	assert_true(hit.ok, "test setup: damage " + hit.reason)


# ------------------------------------------------------------ the list

func test_the_catalog_lists_twenty_five_skills_once_each_in_five_groups() -> void:
	var ids: PackedStringArray = SkillCatalog.ids()
	assert_eq(ids.size(), 25)
	var seen: Dictionary[String, bool] = {}
	var pattern: RegEx = RegEx.create_from_string(SkillSettings.SKILL_ID_PATTERN)
	for skill_id: String in ids:
		assert_false(seen.has(skill_id), "%s is listed once" % skill_id)
		seen[skill_id] = true
		assert_not_null(pattern.search(skill_id), "%s is snake_case" % skill_id)
		assert_true(SkillCatalog.has_skill(skill_id))
		assert_true(SkillCatalog.GROUPS.has(SkillCatalog.group_of(skill_id)), "%s has a group" % skill_id)
		assert_true(SkillCatalog.kind_of(skill_id) in [SkillCatalog.KIND_TRAINED, SkillCatalog.KIND_CONDITIONED])
	assert_eq(SkillCatalog.ids_of_group(SkillCatalog.GROUP_BODY), PackedStringArray(["fitness", "strength", "running", "stealth"]))
	assert_eq(SkillCatalog.ids_of_group(SkillCatalog.GROUP_COMBAT), PackedStringArray(["melee", "shooting"]))
	assert_eq(SkillCatalog.ids_of_group(SkillCatalog.GROUP_SURVIVAL), PackedStringArray(["foraging", "fishing", "trapping", "tracking", "butchery", "husbandry", "farming"]))
	assert_eq(SkillCatalog.ids_of_group(SkillCatalog.GROUP_HANDCRAFT), PackedStringArray(["carpentry", "construction", "welding", "jewelcraft", "tailoring", "electrical", "vehicle_mechanics", "repair", "crafting", "cooking", "medical"]))
	assert_eq(SkillCatalog.ids_of_group(SkillCatalog.GROUP_PEOPLE), PackedStringArray(["social"]))
	var total: int = 0
	for group: String in SkillCatalog.GROUPS:
		total += SkillCatalog.ids_of_group(group).size()
	assert_eq(total, 25, "every skill is in exactly one group")
	for skill_id: String in ids:
		assert_eq(SkillCatalog.is_conditioned(skill_id), skill_id in [FITNESS, STRENGTH], "only fitness and strength drift (%s)" % skill_id)
	assert_false(SkillCatalog.has_skill("building"), "the old player id is not a skill")
	assert_false(SkillCatalog.has_skill("combat") or SkillCatalog.has_skill("maintenance"), "nor the old NPC names")
	assert_eq(SkillCatalog.group_of("juggling"), "")
	assert_eq(SkillCatalog.kind_of("juggling"), "")


func test_the_old_ids_point_at_skills_of_the_list() -> void:
	assert_eq(SkillCatalog.current_player_id("building"), CONSTRUCTION)
	assert_eq(SkillCatalog.current_player_id("repair"), REPAIR, "an id that did not change stays")
	assert_eq(SkillCatalog.current_npc_id("combat"), SkillCatalog.MELEE)
	assert_eq(SkillCatalog.current_npc_id("maintenance"), REPAIR)
	assert_eq(SkillCatalog.current_npc_id("cooking"), SkillCatalog.COOKING)
	for legacy: Dictionary in [SkillCatalog.LEGACY_PLAYER_IDS, SkillCatalog.LEGACY_NPC_IDS]:
		for old_id: String in legacy:
			assert_false(SkillCatalog.has_skill(old_id), "%s is only an old name" % old_id)
			assert_true(SkillCatalog.has_skill(legacy[old_id]), "%s is a skill" % legacy[old_id])
	assert_eq(SkillService.SKILL_CONSTRUCTION, CONSTRUCTION)
	assert_eq(SkillService.SKILL_REPAIR, REPAIR)


# ------------------------------------------------------------ old saves

func test_a_schema_one_fragment_moves_building_to_construction() -> void:
	assert_eq(PlayerSkills.SCHEMA_VERSION, 2)
	var only_building: PlayerSkills = _parse({"schema_version": 1, "xp": {"building": 777.0, "repair": 42}})
	assert_eq(only_building.xp_of(CONSTRUCTION), 777)
	assert_eq(only_building.xp_of(REPAIR), 42)
	assert_false(only_building.xp.has("building"), "the old id is not kept")
	assert_eq(only_building.to_dict(), {"schema_version": 2, "xp": {CONSTRUCTION: 777, REPAIR: 42}}, "saved again in the format of today")
	var both: PlayerSkills = _parse({"schema_version": 1, "xp": {"building": 300, "construction": 150}})
	assert_eq(both.xp_of(CONSTRUCTION), 450, "both ids of one skill are added")
	var reversed: PlayerSkills = _parse({"schema_version": 1, "xp": {"construction": 150, "building": 300}})
	assert_eq(reversed.xp_of(CONSTRUCTION), 450, "whatever the order")
	var capped: PlayerSkills = _parse({"schema_version": 1, "xp": {"building": 3000, "construction": 3000}})
	assert_eq(capped.xp_of(CONSTRUCTION), _settings.max_xp(), "the sum stops at the cap")
	var huge: PlayerSkills = _parse({"schema_version": 1, "xp": {"building": 9007199254740000, "construction": 9007199254740000}})
	assert_eq(huge.xp_of(CONSTRUCTION), _settings.max_xp(), "huge values do not overflow")
	var unknown: PlayerSkills = _parse({"schema_version": 1, "xp": {"building": 10, "gone_skill": 9}})
	assert_eq(unknown.xp.keys(), [CONSTRUCTION], "a skill nobody lists is dropped")
	# Schema 2 never renames: "building" there is an unknown skill.
	var current: PlayerSkills = _parse({"schema_version": 2, "xp": {"building": 10, "construction": 20, "fishing": 5}})
	assert_eq(current.xp_of(CONSTRUCTION), 20)
	assert_eq(current.xp_of(SkillCatalog.FISHING), 5)
	assert_false(current.xp.has("building"))
	var broken: Array = PlayerSkills.from_dict({"schema_version": 1, "xp": {"building": 1.5}}, _settings)
	assert_null(broken[0], "a broken old fragment is still refused")


func test_an_old_player_file_loads_and_is_saved_in_the_new_format() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	assert_true(_skills(world).add_xp(alice.player_id, CONSTRUCTION, 5).ok)
	var documents: Dictionary = world.to_documents()
	# Make the fragment what an F-9 server wrote.
	var players: Dictionary = _json(documents["players"])
	((players[alice.player_id] as Dictionary)["systems"] as Dictionary)[SkillService.SYSTEM_ID] = {"schema_version": 1, "xp": {"building": 777, "repair": 42}}
	var restored: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var errors: PackedStringArray = restored.restore_documents(_json(documents["world_state"]), players, _json(documents["cells"]))
	assert_eq(errors.size(), 0, "; ".join(errors))
	var skills: SkillService = _skills(restored)
	assert_eq(skills.xp_of(alice.player_id, CONSTRUCTION), 777)
	assert_eq(skills.level_of(alice.player_id, CONSTRUCTION), 5, "the level that lowers building costs came along")
	assert_eq(skills.xp_of(alice.player_id, REPAIR), 42)
	var again: Dictionary = restored.to_documents()
	var fragment: Dictionary = ((again["players"] as Dictionary)[alice.player_id]["systems"] as Dictionary)[SkillService.SYSTEM_ID]
	assert_eq(fragment, {"schema_version": 2, "xp": {CONSTRUCTION: 777, REPAIR: 42}})


func test_every_skill_of_the_list_is_saved_and_comes_back() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = world.join("alice")
	var amount: int = 1
	for skill_id: String in SkillCatalog.ids():
		if SkillCatalog.is_conditioned(skill_id):
			assert_true(skills.change_condition(alice.player_id, skill_id, amount * 7).ok, skill_id)
		else:
			assert_true(skills.add_xp(alice.player_id, skill_id, amount * 7).ok, skill_id)
		amount += 1
	assert_eq(skills.rows_of(alice.player_id).size(), 25)
	var documents: Dictionary = world.to_documents()
	assert_true(SaveService.is_json_safe(documents["players"]))
	var restored: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var errors: PackedStringArray = restored.restore_documents(_json(documents["world_state"]), _json(documents["players"]), _json(documents["cells"]))
	assert_eq(errors.size(), 0, "; ".join(errors))
	assert_eq(_skills(restored).rows_of(alice.player_id), skills.rows_of(alice.player_id))
	assert_eq(_skills(restored).xp_of(alice.player_id, SkillCatalog.SOCIAL), 25 * 7)


# ------------------------------------------------------------ NPC definitions

func test_the_thirteen_npc_definitions_use_the_one_list() -> void:
	var catalog: NpcCatalog = CompositionConfig.from_defaults().npc_definitions
	var files: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(NPC_DIR):
		if file_name.ends_with(".tres"):
			files.append(file_name)
	assert_eq(files.size(), 13, "ten dev NPCs and the three friends")
	for file_name: String in files:
		var definition: NpcDefinition = load(NPC_DIR + file_name) as NpcDefinition
		assert_not_null(definition, file_name)
		if definition == null:
			continue
		assert_eq(definition.validate().size(), 0, "; ".join(definition.validate()))
		assert_not_null(catalog.get_definition(definition.definition_id), "%s is in the catalog" % definition.definition_id)
		assert_eq(definition.skills().size(), 25, "%s answers for every skill" % file_name)
		assert_eq(definition.skills().keys(), Array(SkillCatalog.ids()), "in the order of the list")
		assert_false(definition.skill_values.is_empty(), "%s kept its skills" % file_name)
		for skill_id: Variant in definition.skill_values:
			assert_true(SkillCatalog.has_skill(str(skill_id)), "%s: %s" % [file_name, str(skill_id)])
	assert_eq(NpcDefinition.skill_ids(), SkillCatalog.ids())
	# The values moved with the ids: combat -> melee, maintenance -> repair.
	var dohun: NpcDefinition = load(NPC_DIR + "npc_jang_dohun.tres") as NpcDefinition
	assert_eq(dohun.skill(SkillCatalog.MELEE), 0.75)
	assert_eq(dohun.skill(REPAIR), 0.9)
	assert_eq(dohun.skill(SkillCatalog.VEHICLE_MECHANICS), 0.9, "the garage owner: his old maintenance value")
	assert_eq(dohun.skill(SkillCatalog.COOKING), 0.75)
	assert_eq(dohun.skill(SkillCatalog.SHOOTING), 0.0, "a skill he has nothing of")
	var seojun: NpcDefinition = load(NPC_DIR + "npc_park_seojun.tres") as NpcDefinition
	assert_eq([seojun.skill(SkillCatalog.MELEE), seojun.skill(REPAIR), seojun.skill(SkillCatalog.SOCIAL)], [0.75, 0.3, 0.9])
	var yeongrak: NpcDefinition = load(NPC_DIR + "npc_choi_yeongrak.tres") as NpcDefinition
	assert_eq([yeongrak.skill(SkillCatalog.MELEE), yeongrak.skill(REPAIR), yeongrak.skill(SkillCatalog.FARMING)], [0.5, 0.5, 0.75])
	var woojin: NpcDefinition = load(NPC_DIR + "dev_npc_woojin.tres") as NpcDefinition
	assert_eq([woojin.skill(SkillCatalog.MELEE), woojin.skill(REPAIR)], [0.75, 0.25])
	var dohyun: NpcDefinition = load(NPC_DIR + "dev_npc_dohyun.tres") as NpcDefinition
	assert_eq([dohyun.skill(SkillCatalog.MELEE), dohyun.skill(REPAIR), dohyun.skill(SkillCatalog.VEHICLE_MECHANICS)], [0.4, 0.85, 0.0])


func test_an_npc_definition_refuses_unknown_skills_and_values_outside_the_range() -> void:
	var definition: NpcDefinition = NpcDefinition.new()
	definition.definition_id = "sk_npc"
	definition.display_name = "시험"
	assert_eq(definition.validate().size(), 0, "no skills at all is valid")
	assert_eq(definition.skill(SkillCatalog.MELEE), 0.0)
	definition.skill_values = {SkillCatalog.MELEE: 1, SkillCatalog.TAILORING: 0.5}
	assert_eq(definition.validate().size(), 0, "; ".join(definition.validate()))
	assert_eq(definition.skill(SkillCatalog.MELEE), 1.0)
	for bad: Dictionary in [{"combat": 0.5}, {"maintenance": 0.5}, {SkillCatalog.MELEE: 1.5}, {SkillCatalog.MELEE: -0.1}, {SkillCatalog.MELEE: "0.5"}, {7: 0.5}, {SkillCatalog.MELEE: NAN}]:
		definition.skill_values = bad
		assert_true(definition.validate().size() > 0, str(bad))
	definition.skill_values = {SkillCatalog.MELEE: "0.5"}
	assert_eq(definition.skill(SkillCatalog.MELEE), 0.0, "a value that is not a number reads as 0")


# ------------------------------------------------------------ fitness and strength

func test_fitness_and_strength_go_up_and_down_within_their_bounds() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = world.join("alice")
	var id: String = alice.player_id
	assert_eq(skills.add_xp(id, FITNESS, 10).reason, SkillService.REASON_CONDITIONED_SKILL, "no action trains fitness")
	assert_eq(skills.add_xp(id, STRENGTH, 10).reason, SkillService.REASON_CONDITIONED_SKILL)
	assert_eq(skills.change_condition(id, SkillCatalog.MELEE, 10).reason, SkillService.REASON_NOT_CONDITIONED)
	assert_eq(skills.change_condition(id, "juggling", 10).reason, SkillService.REASON_UNKNOWN_SKILL)
	assert_eq(skills.change_condition(id, FITNESS, 0).reason, SkillService.REASON_BAD_AMOUNT)
	assert_eq(skills.change_condition("not a player", FITNESS, 5).reason, SkillService.REASON_INVALID_PLAYER)
	assert_eq(skills.drain_changed_players().size(), 0, "refusals change nothing")
	var up: ActionResult = skills.change_condition(id, FITNESS, 120)
	assert_true(up.ok)
	assert_eq([up.event["level_before"], up.event["level"], up.event["xp"]], [1, 2, 120])
	var down: ActionResult = skills.change_condition(id, FITNESS, -30)
	assert_eq([down.event["level_before"], down.event["level"], down.event["xp"]], [2, 1, 90], "the level can fall")
	assert_eq(skills.drain_changed_players(), PackedStringArray([id]))
	assert_true(skills.change_condition(id, FITNESS, -1000).ok)
	assert_eq(skills.xp_of(id, FITNESS), 0, "never below 0")
	assert_eq(skills.rows_of(id).size(), 0, "and a skill at 0 has no row")
	assert_eq(skills.drain_changed_players(), PackedStringArray([id]))
	assert_true(skills.change_condition(id, FITNESS, -5).ok)
	assert_eq(skills.drain_changed_players().size(), 0, "nothing changes below 0")
	assert_true(skills.change_condition(id, STRENGTH, 1000000).ok)
	assert_eq(skills.xp_of(id, STRENGTH), _settings.max_xp(), "never above the cap")
	assert_eq(skills.level_of(id, STRENGTH), _settings.max_level)
	var fragment: Dictionary = ((world.to_documents()["players"] as Dictionary)[id]["systems"] as Dictionary)[SkillService.SYSTEM_ID]
	assert_eq(fragment["xp"], {STRENGTH: _settings.max_xp()}, "saved like any skill; a skill at 0 is not saved")


func test_running_raises_running_and_fitness_whatever_the_tick_size() -> void:
	var totals: Array = []
	for tick: float in [0.01, 0.05, 0.25]:
		var world: ServerWorld = _world()
		var skills: SkillService = _skills(world)
		var alice: PlayerState = world.join("alice")
		# 65 s of running in ticks of `tick`; stamina is refilled so every
		# step is accepted (the cost of running is not what is tested here).
		for step: int in range(roundi(65.0 / tick)):
			_survival(world).get_vitals(alice.player_id).stamina = _survival_settings.max_stamina
			if not _survival(world).try_sprint(alice.player_id, tick):
				fail("test setup: a running step was refused")
				return
		totals.append([skills.xp_of(alice.player_id, SkillCatalog.RUNNING), skills.xp_of(alice.player_id, FITNESS)])
	assert_eq(totals[0], [6, 2], "65 s: one running point per 10 s, one fitness point per 30 s")
	assert_eq(totals[1], totals[0], "the same in bigger ticks")
	assert_eq(totals[2], totals[0])
	# A refused run gives nothing; the settings can switch both off.
	var world: ServerWorld = _world()
	var bob: PlayerState = world.join("bob")
	_survival(world).get_vitals(bob.player_id).stamina = 0.0
	assert_false(_survival(world).try_sprint(bob.player_id, 100.0))
	assert_eq(_skills(world).rows_of(bob.player_id).size(), 0)
	_settings.sprint_sec_per_running_xp = 0.0
	_settings.sprint_sec_per_fitness_xp = 0.0
	var off: ServerWorld = _world()
	var carol: PlayerState = off.join("carol")
	assert_true(_survival(off).try_sprint(carol.player_id, 1.0))
	_skills(off).record_sprint(carol.player_id, 1000.0)
	assert_eq(_skills(off).rows_of(carol.player_id).size(), 0, "switched off")


func test_starving_wears_fitness_and_strength_down_whatever_the_tick_size() -> void:
	var results: Array = []
	for step_sec: float in [60.0, 600.0, 4500.0]:
		var world: ServerWorld = _world()
		var skills: SkillService = _skills(world)
		var alice: PlayerState = world.join("alice")
		var bob: PlayerState = world.join("bob")
		for id: String in [alice.player_id, bob.player_id]:
			assert_true(skills.change_condition(id, FITNESS, 50).ok)
			assert_true(skills.change_condition(id, STRENGTH, 8).ok)
		_survival(world).get_vitals(alice.player_id).hunger = STARVING
		assert_eq(_survival(world).need_category(alice.player_id, NeedKind.Kind.HUNGER), NeedKind.Category.DANGER, "test setup: alice starves")
		# 10.5 calendar hours at time scale 1: ten hourly checks.
		var total: float = STARVING_HOURS * HOUR
		var elapsed: float = 0.0
		while elapsed < total - 0.5:
			var delta: float = minf(step_sec, total - elapsed)
			world.step_systems(delta)
			elapsed += delta
		results.append([skills.xp_of(alice.player_id, FITNESS), skills.xp_of(alice.player_id, STRENGTH), skills.xp_of(bob.player_id, FITNESS), skills.xp_of(bob.player_id, STRENGTH)])
	assert_eq(results[0], [40, 0, 50, 8], "one point an hour while starving, never below 0; the fed player keeps everything")
	assert_eq(results[1], results[0], "the same in ten-minute ticks")
	assert_eq(results[2], results[0], "and in ticks longer than the period")


func test_the_starving_check_can_be_switched_off_and_skips_the_dead() -> void:
	_settings.condition_check_period_world_hours = 0.0
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	assert_true(_skills(world).change_condition(alice.player_id, FITNESS, 50).ok)
	_survival(world).get_vitals(alice.player_id).hunger = STARVING
	world.step_systems(5.0 * HOUR)
	assert_eq(_skills(world).xp_of(alice.player_id, FITNESS), 50, "period 0: never")
	_settings.condition_check_period_world_hours = 1.0
	var second: ServerWorld = _world()
	var bob: PlayerState = second.join("bob")
	assert_true(_skills(second).change_condition(bob.player_id, FITNESS, 50).ok)
	_survival(second).get_vitals(bob.player_id).hunger = STARVING
	_wound(second, bob.player_id, LETHAL_DAMAGE)
	assert_false(_survival(second).is_alive(bob.player_id), "test setup: bob is dead")
	second.step_systems(5.0 * HOUR)
	assert_eq(_skills(second).xp_of(bob.player_id, FITNESS), 50, "a dead character loses nothing more")


# ------------------------------------------------------------ experience from actions

func test_a_melee_swing_gives_strength_and_a_hit_gives_melee_experience() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var combat: CombatService = world.get_system(CombatService.SYSTEM_ID) as CombatService
	var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var alice: PlayerState = world.join("alice")
	alice.position = Vector3(20, 0, 20)
	var miss: ActionResult = combat.request_melee_attack(world, alice.player_id, AIM_PLUS_X)
	assert_true(miss.ok, miss.reason)
	assert_eq(miss.event["hit"], false)
	assert_eq(skills.xp_of(alice.player_id, STRENGTH), _settings.strength_xp_per_swing, "the effort counts")
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.MELEE), 0, "a miss teaches nothing")
	assert_false(combat.request_melee_attack(world, alice.player_id, AIM_PLUS_X).ok, "test setup: on cooldown")
	assert_eq(skills.xp_of(alice.player_id, STRENGTH), _settings.strength_xp_per_swing, "a refused attack gives nothing")
	assert_true(zombies.spawn_zombie(world, alice.position + Vector3(1.0, 0, 0)).ok)
	var hit: ActionResult = ActionResult.failure("not tried")
	for tick: int in range(400):
		world.step_systems(TICK)
		# The zombie may push or bite; keep the player where the test put it.
		alice.position = Vector3(20, 0, 20)
		hit = combat.request_melee_attack(world, alice.player_id, AIM_PLUS_X)
		if hit.ok:
			break
	assert_true(hit.ok, hit.reason)
	assert_eq(hit.event["hit"], true, "test setup: the zombie is in reach")
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.MELEE), _settings.melee_xp_per_hit)
	assert_eq(skills.xp_of(alice.player_id, STRENGTH), 2 * _settings.strength_xp_per_swing)


func test_a_treatment_that_works_gives_medical_experience() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = world.join("alice")
	var item_id: String = world.inventory.spawn_world_item(BANDAGE, 2, DevWorldSeed.DEV_CELL_ID, alice.position)
	assert_true(world.try_pickup(alice.player_id, item_id).ok, "test setup: bandages")
	assert_false(ItemConsumption.try_consume(world, alice.player_id, item_id).ok, "nothing bleeds")
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.MEDICAL), 0, "a refused treatment gives nothing")
	_wound(world, alice.player_id, LACERATION_DAMAGE)
	var used: ActionResult = ItemConsumption.try_consume(world, alice.player_id, item_id)
	assert_true(used.ok, used.reason)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.MEDICAL), _settings.medical_xp_per_treatment)
	# Treating somebody else teaches the one who treats.
	var bob: PlayerState = world.join("bob")
	bob.position = alice.position
	_wound(world, bob.player_id, LACERATION_DAMAGE)
	var on_bob: ActionResult = ItemConsumption.try_use_on(world, alice.player_id, item_id, bob.player_id)
	assert_true(on_bob.ok, on_bob.reason)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.MEDICAL), 2 * _settings.medical_xp_per_treatment)
	assert_eq(skills.xp_of(bob.player_id, SkillCatalog.MEDICAL), 0)


func test_crawling_gives_stealth_experience_and_lying_still_gives_none() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var posture: PostureService = world.get_system(PostureService.SYSTEM_ID) as PostureService
	var alice: PlayerState = world.join("alice")
	world.step_systems(TICK)
	# Walking upright: no stealth experience.
	for tick: int in range(roundi(12.0 / TICK)):
		alice.position += Vector3(TICK, 0, 0)
		world.step_systems(TICK)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.STEALTH), 0)
	assert_true(posture.request_posture(world, alice.player_id, PlayerPosture.Kind.PRONE).ok)
	for tick: int in range(roundi(12.0 / TICK)):
		world.step_systems(TICK)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.STEALTH), 0, "lying still")
	# 25 s of crawling at 1 m/s: one point per 10 s.
	for tick: int in range(roundi(25.0 / TICK)):
		alice.position += Vector3(TICK, 0, 0)
		world.step_systems(TICK)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.STEALTH), 2)


func test_a_finished_structure_gives_strength_too_and_a_new_character_starts_over() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = world.join("alice")
	assert_true(skills.record_structure_built(alice.player_id).ok)
	assert_eq(skills.xp_of(alice.player_id, CONSTRUCTION), _settings.building_xp_per_structure)
	assert_eq(skills.xp_of(alice.player_id, STRENGTH), _settings.strength_xp_per_structure)
	skills.record_sprint(alice.player_id, 9.0)
	assert_true(world.start_new_character(alice.player_id).ok)
	assert_eq(skills.rows_of(alice.player_id).size(), 0, "permanent death: every skill went with the character")
	skills.record_sprint(alice.player_id, 9.0)
	assert_eq(skills.xp_of(alice.player_id, SkillCatalog.RUNNING), 0, "the 9 s of the old character do not count for the new one")


func test_the_skills_with_no_action_yet_only_hold_what_a_rule_gives_them() -> void:
	# docs/15 SK-005: defined and saved, nothing in the game trains them yet.
	var world: ServerWorld = _world()
	var skills: SkillService = _skills(world)
	var alice: PlayerState = world.join("alice")
	for skill_id: String in [SkillCatalog.SHOOTING, SkillCatalog.FORAGING, SkillCatalog.FISHING, SkillCatalog.TRAPPING, SkillCatalog.TRACKING, SkillCatalog.BUTCHERY, SkillCatalog.HUSBANDRY, SkillCatalog.FARMING, SkillCatalog.CARPENTRY, SkillCatalog.WELDING, SkillCatalog.JEWELCRAFT, SkillCatalog.TAILORING, SkillCatalog.ELECTRICAL, SkillCatalog.VEHICLE_MECHANICS, SkillCatalog.CRAFTING, SkillCatalog.COOKING, SkillCatalog.SOCIAL]:
		assert_true(_settings.has_skill(skill_id), skill_id)
		assert_true(skills.add_xp(alice.player_id, skill_id, 100).ok, skill_id)
		assert_eq(skills.level_of(alice.player_id, skill_id), 2, skill_id)
	# A level of such a skill lowers no cost: only the skill asked for counts.
	var costs: Dictionary[String, int] = {"plank": 10}
	assert_eq(skills.reduced_costs(alice.player_id, CONSTRUCTION, costs)["plank"], 10)
