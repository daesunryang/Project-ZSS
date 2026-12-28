extends TestCase
## F-17: the shipped firearm data. The 35 models and 7 kinds of ammunition
## match the id table of notes/f17-firearms.md (the contract with the art),
## every model is valid and inside its kind's band, and the loot tables hold
## them by rarity.

## id -> [kind, ammunition item, slots]. Copied from notes/f17-firearms.md.
const CONTRACT: Dictionary = {
	"gun_p9_compact": ["pistol", "ammo_9mm", "MTUG"],
	"gun_k17_service": ["pistol", "ammo_9mm", "MTUG"],
	"gun_k45_military": ["pistol", "ammo_45", "MTUG"],
	"gun_ds9_target": ["pistol", "ammo_9mm", "MTUG"],
	"gun_hx45_heavy": ["pistol", "ammo_45", "TUG"],
	"gun_r6_snub": ["revolver", "ammo_357", "U"],
	"gun_r6_service": ["revolver", "ammo_357", "TU"],
	"gun_r8_longbarrel": ["revolver", "ammo_357", "MTU"],
	"gun_rx_hunter": ["revolver", "ammo_357", "TU"],
	"gun_v9_compact": ["smg", "ammo_9mm", "MTUGS"],
	"gun_t9_tactical": ["smg", "ammo_9mm", "MTUGS"],
	"gun_c45_smg": ["smg", "ammo_45", "MTUGS"],
	"gun_q9_machine_pistol": ["smg", "ammo_9mm", "MUG"],
	"gun_h7_bolt": ["hunting_rifle", "ammo_762", "MTU"],
	"gun_l9_lever": ["hunting_rifle", "ammo_762", "TU"],
	"gun_h30_semi": ["hunting_rifle", "ammo_762", "MTUG"],
	"gun_hm_mountain": ["hunting_rifle", "ammo_762", "MT"],
	"gun_c10_classic": ["hunting_rifle", "ammo_762", "TU"],
	"gun_s308_precision": ["sniper_rifle", "ammo_762", "MTUG"],
	"gun_s24_marksman": ["sniper_rifle", "ammo_762", "MTUG"],
	"gun_dr_semi_sniper": ["sniper_rifle", "ammo_762", "MTG"],
	"gun_tl_longshot": ["sniper_rifle", "ammo_762", "MTU"],
	"gun_cr7_carbine": ["assault_rifle", "ammo_556", "MTUG"],
	"gun_kr5_rifle": ["assault_rifle", "ammo_556", "MTUG"],
	"gun_bp3_bullpup": ["assault_rifle", "ammo_556", "MTUG"],
	"gun_ars_short": ["assault_rifle", "ammo_556", "MTUGS"],
	"gun_kr62_rifle": ["assault_rifle", "ammo_762x39", "MTUG"],
	"gun_sg6_pump": ["pump_shotgun", "ammo_12ga", "MTU"],
	"gun_sg5_field": ["pump_shotgun", "ammo_12ga", "MTU"],
	"gun_sgs_short": ["pump_shotgun", "ammo_12ga", "US"],
	"gun_sgt_tactical": ["pump_shotgun", "ammo_12ga", "TU"],
	"gun_db_side_by_side": ["double_shotgun", "ammo_12ga", ""],
	"gun_db_over_under": ["double_shotgun", "ammo_12ga", "T"],
	"gun_db_sawn_off": ["double_shotgun", "ammo_12ga", ""],
	"gun_db_coach": ["double_shotgun", "ammo_12ga", "U"],
}
const SLOT_LETTERS: Dictionary = {"M": "muzzle", "T": "top", "U": "under", "G": "magazine", "S": "stock"}
## ammunition item -> max_stack.
const AMMO_STACKS: Dictionary = {"ammo_9mm": 50, "ammo_45": 50, "ammo_357": 50, "ammo_556": 40, "ammo_762": 40, "ammo_762x39": 40, "ammo_12ga": 25}
## How many bodies a round goes through (docs/15 F17-024).
const AMMO_PIERCE: Dictionary = {"ammo_9mm": 0, "ammo_45": 0, "ammo_357": 1, "ammo_556": 1, "ammo_762x39": 2, "ammo_762": 3, "ammo_12ga": 0}
## kind -> [damage, interval, range, spread, magazine, reload, durability,
## rarity, metres of full damage, share of it left at the range] as [min, max]
## each (docs/15 §39.1; rarity by index). Intervals and magazines are those of
## the real guns the models are made after (user, 2026-12-28).
const BANDS: Dictionary = {
	"pistol": [[30, 50], [0.16, 0.30], [25, 35], [1.8, 3.5], [7, 17], [1.5, 2.0], [600, 800], [0, 2], [10, 14], [0.55, 0.65]],
	"revolver": [[50, 70], [0.30, 0.45], [22, 45], [1.6, 3.5], [5, 8], [3.0, 3.6], [800, 900], [1, 2], [12, 22], [0.6, 0.7]],
	"smg": [[20, 30], [0.05, 0.134], [18, 26], [5, 8], [25, 36], [2.0, 2.6], [400, 600], [2, 2], [10, 14], [0.6, 0.65]],
	"hunting_rifle": [[85, 110], [0.20, 1.2], [50, 65], [0.9, 1.6], [4, 10], [3.0, 4.0], [650, 900], [0, 2], [35, 45], [0.85, 0.9]],
	"sniper_rifle": [[120, 175], [0.20, 2.0], [75, 95], [0.35, 0.8], [5, 10], [3.6, 4.5], [500, 700], [3, 3], [50, 70], [0.9, 0.95]],
	"assault_rifle": [[34, 48], [0.07, 0.10], [38, 50], [3, 4.2], [30, 30], [2.4, 3.0], [900, 1000], [3, 3], [22, 30], [0.7, 0.8]],
	"pump_shotgun": [[14, 16], [0.75, 0.9], [11, 16], [9, 13], [5, 8], [3.4, 4.4], [450, 600], [0, 2], [5, 7], [0.35, 0.4]],
	"double_shotgun": [[15, 18], [0.25, 0.35], [8, 14], [10, 18], [2, 2], [2.2, 2.6], [300, 400], [0, 1], [3, 6], [0.3, 0.4]],
}
const GUN_POOLS: PackedStringArray = ["firearms_civilian", "firearms_military", "firearms_police"]
const CIVILIAN_KINDS: PackedStringArray = ["pistol", "revolver", "hunting_rifle", "pump_shotgun", "double_shotgun"]
const AUTOMATIC_KINDS: PackedStringArray = ["smg", "assault_rifle"]
const SHOTGUN_PELLETS: int = 8
const EPSILON: float = 0.0001
const LOOT_SAMPLES: int = 400


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _gun() -> FirearmDefinition:
	var gun: FirearmDefinition = FirearmDefinition.new()
	gun.firearm_id = "gun_test"
	gun.ammo_item_id = "ammo_test"
	return gun


func test_the_shipped_models_match_the_id_table() -> void:
	var firearms: FirearmCatalog = FirearmCatalog.load_directory()
	var items: ItemCatalog = ItemCatalog.load_directory()
	var expected_ids: Array = CONTRACT.keys()
	expected_ids.sort()
	assert_eq(Array(firearms.firearm_ids()), expected_ids, "exactly the 35 models of the table")
	for firearm_id: String in CONTRACT:
		var gun: FirearmDefinition = firearms.get_definition(firearm_id)
		if gun == null:
			continue
		assert_eq(gun.kind_name(), CONTRACT[firearm_id][0], firearm_id + ": kind")
		assert_eq(gun.ammo_item_id, CONTRACT[firearm_id][1], firearm_id + ": ammunition")
		var slots: Array = []
		for letter: String in str(CONTRACT[firearm_id][2]):
			slots.append(SLOT_LETTERS[letter])
		slots.sort()
		var shipped: Array = Array(gun.slots)
		shipped.sort()
		assert_eq(shipped, slots, firearm_id + ": slots")
		assert_false(gun.display_name.is_empty(), firearm_id + ": name")
		var item: ItemDefinition = items.get_definition(firearm_id)
		assert_not_null(item, firearm_id + ": the gun is an item")
		if item != null:
			assert_eq(item.max_stack, 1, firearm_id + ": one gun per slot")
			assert_eq(item.display_name, gun.display_name, firearm_id + ": one name")
	var ammo_ids: Array = []
	for file_name: String in DirAccess.get_files_at(ItemCatalog.DEFAULT_DIRECTORY):
		if file_name.begins_with(FirearmDefinition.AMMO_ID_PREFIX):
			ammo_ids.append(file_name.get_slice(".", 0))
	for ammo_id: String in AMMO_STACKS:
		assert_not_null(items.get_definition(ammo_id), "ammunition item: " + ammo_id)
		if items.has(ammo_id):
			assert_eq(items.get_definition(ammo_id).max_stack, AMMO_STACKS[ammo_id], ammo_id + ": stack")
	ammo_ids.sort()
	var expected_ammo: Array = AMMO_STACKS.keys()
	expected_ammo.sort()
	assert_eq(ammo_ids, expected_ammo, "seven kinds of ammunition, no more")


func test_every_model_is_inside_the_band_of_its_kind_and_models_differ() -> void:
	var firearms: FirearmCatalog = FirearmCatalog.load_directory()
	var rules: FirearmSettings = FirearmSettings.load_or_default()
	var seen: Dictionary[String, String] = {}
	for firearm_id: String in firearms.firearm_ids():
		var gun: FirearmDefinition = firearms.get_definition(firearm_id)
		assert_eq(gun.validate().size(), 0, "; ".join(gun.validate()))
		var band: Array = BANDS[gun.kind_name()]
		var values: Array = [gun.base_damage, gun.fire_interval_sec, gun.range_m, gun.spread_deg, gun.magazine_size, gun.reload_sec, gun.max_durability, gun.rarity, gun.full_damage_m, gun.far_damage_share]
		for index: int in range(values.size()):
			assert_true(float(values[index]) >= float(band[index][0]) - EPSILON and float(values[index]) <= float(band[index][1]) + EPSILON, "%s: value %d (%s) is inside %s" % [firearm_id, index, str(values[index]), str(band[index])])
		var shotgun: bool = gun.kind == FirearmDefinition.Kind.PUMP_SHOTGUN or gun.kind == FirearmDefinition.Kind.DOUBLE_SHOTGUN
		assert_eq(gun.pellets, SHOTGUN_PELLETS if shotgun else 1, firearm_id + ": pellets")
		assert_eq(gun.automatic, AUTOMATIC_KINDS.has(gun.kind_name()), firearm_id + ": automatic")
		assert_eq(gun.pierce, AMMO_PIERCE[gun.ammo_item_id], firearm_id + ": the round decides what it goes through")
		if gun.automatic:
			assert_true(gun.recoil > gun.fire_interval_sec * rules.bloom_recovery_per_sec, firearm_id + ": holding the trigger widens the spread")
		assert_true(gun.noise_loudness >= 55.0 and gun.noise_loudness <= 80.0, firearm_id + ": FD-9 loudness")
		var numbers: String = str([gun.kind, gun.base_damage, gun.fire_interval_sec, gun.range_m, gun.spread_deg, gun.magazine_size, gun.reload_sec])
		assert_false(seen.has(numbers), "%s has the numbers of %s" % [firearm_id, seen.get(numbers, "")])
		seen[numbers] = firearm_id


func test_definition_rules() -> void:
	assert_eq(_gun().validate().size(), 0, "; ".join(_gun().validate()))
	var cases: Dictionary = {
		"firearm_id": "pistol", "ammo_item_id": "rounds", "base_damage": 0.0, "pellets": FirearmDefinition.MAX_PELLETS + 1,
		"fire_interval_sec": 0.0, "range_m": 0.0, "spread_deg": 181.0, "recoil": -0.1, "magazine_size": 0, "reload_sec": -1.0,
		"reload_fixed_share": 1.1, "noise_loudness": -1.0, "rarity": 99, "pierce": -1, "full_damage_m": -1.0, "far_damage_share": 0.0, "kind": 99, "slots": PackedStringArray(["barrel"]),
	}
	for property: String in cases:
		var gun: FirearmDefinition = _gun()
		gun.set(property, cases[property])
		assert_true(gun.validate().size() > 0, "rejected: %s = %s" % [property, str(cases[property])])
	var repeated: FirearmDefinition = _gun()
	repeated.slots = PackedStringArray(["top", "top"])
	assert_true(repeated.validate().size() > 0, "a slot only once")
	var through: FirearmDefinition = _gun()
	through.pellets = 8
	through.pierce = 1
	assert_eq(through.validate().size(), 0, "16 rows fit in one shot event")
	through.pierce = 2
	assert_true(through.validate().size() > 0, "every body a pellet hits is a row of the shot event")
	# User: "닳음, 발사 300~1000발".
	for shots: int in [299, 1001]:
		var worn: FirearmDefinition = _gun()
		worn.max_durability = shots
		assert_true(worn.validate().size() > 0, "durability %d is outside 300..1000" % shots)
	var gun: FirearmDefinition = _gun()
	gun.max_durability = 300
	assert_eq(gun.uses_left(1.0), 300)
	assert_eq(gun.uses_left(gun.condition_for_uses(299)), 299)
	assert_eq(gun.uses_left(JSON.parse_string(JSON.stringify(gun.condition_for_uses(7)))), 7, "survives a JSON save")
	assert_eq(gun.uses_left(NAN), 0)
	gun.rarity = MeleeWeaponDefinition.Rarity.RARE
	assert_eq(gun.loot_weight(), MeleeWeaponDefinition.RARITY_LOOT_WEIGHTS[MeleeWeaponDefinition.Rarity.RARE], "the melee rarity weights")


func test_damage_falls_with_the_distance() -> void:
	var gun: FirearmDefinition = _gun()
	gun.range_m = 30.0
	assert_eq(gun.damage_share_at(30.0), 1.0, "a gun that says nothing about it loses nothing")
	gun.full_damage_m = 10.0
	gun.far_damage_share = 0.6
	assert_eq(gun.damage_share_at(0.0), 1.0)
	assert_eq(gun.damage_share_at(10.0), 1.0)
	assert_true(absf(gun.damage_share_at(20.0) - 0.8) < EPSILON)
	assert_true(absf(gun.damage_share_at(30.0) - 0.6) < EPSILON)
	assert_true(absf(gun.damage_share_at(31.0) - 0.6) < EPSILON, "a target standing just beyond the range")
	gun.full_damage_m = 40.0
	assert_eq(gun.damage_share_at(30.0), 1.0, "full damage beyond the range: never less")


func test_catalog_rules_and_composition() -> void:
	var catalog: FirearmCatalog = FirearmCatalog.new()
	assert_eq(catalog.add(_gun()), OK)
	assert_eq(catalog.add(_gun()), ERR_ALREADY_EXISTS)
	var broken: FirearmDefinition = _gun()
	broken.firearm_id = "gun_other"
	broken.base_damage = -1.0
	assert_eq(catalog.add(broken), ERR_INVALID_DATA)
	var items: ItemCatalog = ItemCatalog.new()
	var problems: String = "; ".join(catalog.validate_against(items, NoiseSettings.new(), null, "broadband"))
	assert_contains(problems, "has no item definition")
	assert_contains(problems, "unknown ammunition")
	var gun_item: ItemDefinition = ItemDefinition.new()
	gun_item.definition_id = "gun_test"
	gun_item.max_stack = 2
	items.add(gun_item)
	var ammo_item: ItemDefinition = ItemDefinition.new()
	ammo_item.definition_id = "ammo_test"
	items.add(ammo_item)
	assert_contains("; ".join(catalog.validate_against(items, NoiseSettings.new(), null, "broadband")), "must not stack")
	gun_item.max_stack = 1
	assert_eq(catalog.validate_against(items, NoiseSettings.new(), null, "broadband").size(), 0)
	assert_contains("; ".join(catalog.validate_against(items, NoiseSettings.new(), null, "no_such_profile")), "noise_frequency_profile")
	var config: CompositionConfig = CompositionConfig.from_defaults()
	assert_eq(config.validate().size(), 0, "; ".join(config.validate()))
	assert_eq(config.firearm.validate().size(), 0)
	assert_eq(config.firearm_net.validate().size(), 0)
	var world: ServerWorld = ServerComposition.create_world("firearm_definition_test_world", config)
	var ids: PackedStringArray = world.system_ids()
	assert_eq(ids.find(FirearmService.SYSTEM_ID), ids.find(CombatService.SYSTEM_ID) + 1, "firearms are registered right after combat")
	config.firearm = FirearmSettings.new()
	config.firearm.target_radius_m = 0.0
	assert_true(config.validate().size() > 0, "composition validation checks the firearm settings")


func test_guns_and_ammunition_are_in_the_loot_by_rarity() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	var firearms: FirearmCatalog = FirearmCatalog.load_directory()
	var items: ItemCatalog = ItemCatalog.load_directory()
	assert_eq(tables.validate_against(items).size(), 0, "; ".join(tables.validate_against(items)))
	var found: Dictionary[String, bool] = {}
	for table_id: String in tables.table_ids():
		var table: LootTable = tables.get_table(table_id)
		for index: int in range(table.entry_count()):
			var definition_id: String = table.item_definition_ids[index]
			var gun: FirearmDefinition = firearms.get_definition(definition_id)
			var is_ammo: bool = definition_id.begins_with(FirearmDefinition.AMMO_ID_PREFIX)
			if gun != null or is_ammo:
				found[definition_id] = true
				assert_true(GUN_POOLS.has(table_id) if gun != null else table_id.begins_with("ammo_"), "%s is only in its own pools, not in %s" % [definition_id, table_id])
			if not GUN_POOLS.has(table_id):
				continue
			assert_not_null(gun, "%s holds guns only: %s" % [table_id, definition_id])
			if gun == null:
				continue
			assert_eq(table.weights[index], gun.loot_weight(), "%s: %s weighs by its rarity" % [table_id, definition_id])
			if table_id != "firearms_police":
				assert_eq(CIVILIAN_KINDS.has(gun.kind_name()), table_id == "firearms_civilian", "%s: %s" % [table_id, definition_id])
	for definition_id: String in CONTRACT.keys() + AMMO_STACKS.keys():
		assert_true(found.has(definition_id), "can be found: " + definition_id)
	# What each building rolls (the sub-table lines; FD-9: ammunition is scarce).
	var expected_pools: Dictionary = {
		"gen_gun_store": ["firearms_civilian", "ammo_civilian", "attachments_civilian"],
		"gen_police": ["firearms_police", "ammo_police", "attachments_police"],
		"gen_armory": ["firearms_military", "ammo_military", "attachments_military"],
	}
	for table_id: String in expected_pools:
		assert_eq(Array(tables.get_table(table_id).subtable_ids), expected_pools[table_id], table_id)
	var counts: Dictionary[String, int] = {}
	var store: LootTable = tables.get_table("gen_gun_store")
	for index: int in range(LOOT_SAMPLES):
		for stack: Dictionary in LootRoller.roll(store, LootRoller.seed_for(17, "container_%06d" % index), tables):
			var definition_id: String = str(stack[LootRoller.KEY_DEFINITION_ID])
			var kind: String = "gun" if firearms.has(definition_id) else ("ammo" if definition_id.begins_with("ammo_") else "other")
			counts[kind] = counts.get(kind, 0) + 1
			if kind == "gun":
				assert_true(CIVILIAN_KINDS.has(firearms.get_definition(definition_id).kind_name()), "a gun store sells no " + definition_id)
	assert_true(counts.get("gun", 0) > 0 and counts.get("ammo", 0) > 0, "gun stores hold guns and ammunition: %s" % str(counts))
