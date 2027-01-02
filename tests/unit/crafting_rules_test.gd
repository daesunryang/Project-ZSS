extends TestCase
## The shipped recipes and items of F-8 and CraftingRules: what a recipe
## takes, what is missing for it and which stacks it uses (docs/09 §14.33).
## What the server does with them: crafting_service_test.gd.

const BATS: String = "melee_wooden_bat"
const KNIVES: Array = ["melee_kitchen_knife", "melee_hunting_knife", "melee_machete"]
## The approved tables (notes/f8-crafting-design-2026-12-31.md §4 and
## notes/f8-cookware.md, notes/f7-farming-2.md), in the order of the window: [recipe and result, how many, ingredients, tools (one
## of them), at a fire, seconds, skill, experience, wears like].
const APPROVED: Array[Array] = [
	["stew", 2, {"raw_meat": 1, "raw_potato": 1, "vegetable": 1, "dev_water_bottle": 1}, ["cooking_pot"], true, 40.0, "cooking", 10, ""],
	["fried_rice", 2, {"rice": 1, "raw_egg": 1, "vegetable": 1}, ["frying_pan"], true, 25.0, "cooking", 10, ""],
	["cooked_ramen", 1, {"instant_ramen": 1, "raw_egg": 1, "dev_water_bottle": 1}, ["ramen_pot"], true, 20.0, "cooking", 10, ""],
	["mixed_grill", 2, {"raw_meat": 1, "vegetable": 1}, ["grill_grate"], true, 30.0, "cooking", 10, ""],
	["jam", 2, {"fruit": 3}, ["cooking_pot"], true, 30.0, "cooking", 10, ""],
	["boiled_water", 3, {"dirty_water": 3}, ["kettle"], true, 15.0, "cooking", 6, ""],
	["salad", 1, {"vegetable": 2, "fruit": 1}, [], false, 10.0, "cooking", 5, ""],
	["bread", 2, {"flour": 2, "boiled_water": 1}, ["cooking_pot"], true, 40.0, "cooking", 10, ""],
	["flour", 1, {"wheat": 2}, [], false, 10.0, "cooking", 5, ""],
	["melee_spear", 1, {"dev_wood": 2}, KNIVES, false, 20.0, "crafting", 10, ""],
	["melee_nail_bat", 1, {BATS: 1, "dev_nails": 10}, ["melee_hammer"], false, 25.0, "crafting", 10, BATS],
	["melee_barbed_wire_bat", 1, {BATS: 1, "wire": 2}, ["melee_hammer"], false, 30.0, "crafting", 10, BATS],
]
## What repairs what (notes/f10-repair-design-2026-12-31.md §4, notes/gun-repair.md):
## [recipe, the things it repairs, ingredients, tools (one of them), seconds].
## `[]`: every gun, and at last every weapon that is in no other row, of metal.
const APPROVED_REPAIRS: Array[Array] = [
	["repair_wood", [BATS, "melee_nail_bat", "melee_barbed_wire_bat", "melee_spear"], {"dev_wood": 2, "dev_nails": 6}, ["melee_hammer"], 20.0],
	["repair_machine", ["melee_chainsaw", "melee_stun_baton"], {"scrap_metal": 4, "wire": 2}, ["melee_wrench"], 30.0],
	["repair_gun", [], {"scrap_metal": 6}, ["melee_wrench"], 30.0],
	["repair_metal", [], {"scrap_metal": 4}, ["melee_hammer", "melee_wrench"], 20.0],
]
## What takes a gun apart and what is made of it (notes/f18-gun-crafting.md): rounds ->
## [how many, gunpowder, seconds]; as many casings, one scrap metal, a hammer.
const APPROVED_ROUNDS: Dictionary[String, Array] = {
	"ammo_9mm": [10, 1, 20.0], "ammo_45": [8, 1, 20.0], "ammo_357": [6, 1, 20.0], "ammo_556": [10, 2, 25.0],
	"ammo_762x39": [10, 2, 25.0], "ammo_762": [5, 2, 25.0], "ammo_12ga": [5, 2, 25.0],
}
## Kind of gun -> [heading, parts of a common one, scrap metal, wood, seconds]; a rarer one
## takes MORE_PARTS more. With a wrench.
const APPROVED_GUNS: Dictionary[FirearmDefinition.Kind, Array] = {
	FirearmDefinition.Kind.PISTOL: ["권총", 4, 4, 0, 60.0],
	FirearmDefinition.Kind.REVOLVER: ["리볼버", 4, 4, 0, 60.0],
	FirearmDefinition.Kind.SMG: ["기관단총", 4, 6, 0, 90.0],
	FirearmDefinition.Kind.HUNTING_RIFLE: ["사냥 소총", 6, 6, 2, 90.0],
	FirearmDefinition.Kind.SNIPER_RIFLE: ["저격소총", 6, 8, 0, 120.0],
	FirearmDefinition.Kind.ASSAULT_RIFLE: ["돌격소총", 6, 8, 0, 120.0],
	FirearmDefinition.Kind.PUMP_SHOTGUN: ["펌프 산탄총", 6, 6, 0, 90.0],
	FirearmDefinition.Kind.DOUBLE_SHOTGUN: ["쌍열 산탄총", 4, 6, 2, 60.0],
}
const MORE_PARTS: Array[int] = [0, 2, 6, 10]
## Loot table -> {what is found there: share of a roll}: as many guns, rounds, attachments and
## grenades as before F-18.
const SHARES_AS_BEFORE: Dictionary = {
	"gen_gun_store": {"firearms_civilian": 4.0 / 30.5, "ammo_civilian": 6.0 / 30.5, "attachments_civilian": 2.5 / 30.5},
	"gen_police": {"firearms_police": 1.5 / 26.6, "ammo_police": 3.0 / 26.6, "attachments_police": 1.0 / 26.6, "grenade": 0.1 / 26.6},
	"gen_armory": {"firearms_military": 2.0 / 22.8, "ammo_military": 4.0 / 22.8, "attachments_military": 1.5 / 22.8, "grenade": 0.3 / 22.8},
	"gen_factory": {"dev_wood": 3.0 / 31.0, "scrap_metal": 4.0 / 31.0},
}
## New item -> [stack, hunger, thirst, health].
const ITEMS: Dictionary = {
	"stew": [5, 45.0, 25.0, 6.0],
	"fried_rice": [5, 30.0, 0.0, 4.0],
	"jam": [10, 20.0, 0.0, 3.0],
	"salad": [5, 40.0, 20.0, 6.0],
	"cooked_ramen": [5, 50.0, 30.0, 4.0],
	"mixed_grill": [5, 35.0, 0.0, 6.0],
	"cooking_pot": [1, 0.0, 0.0, 0.0],
	"frying_pan": [1, 0.0, 0.0, 0.0],
	"ramen_pot": [1, 0.0, 0.0, 0.0],
	"kettle": [1, 0.0, 0.0, 0.0],
	"grill_grate": [1, 0.0, 0.0, 0.0],
	"wire": [10, 0.0, 0.0, 0.0],
	"scrap_metal": [10, 0.0, 0.0, 0.0],
	"gunpowder": [10, 0.0, 0.0, 0.0],
	"bullet_casings": [50, 0.0, 0.0, 0.0],
	"firearm_parts": [10, 0.0, 0.0, 0.0],
}
## Loot table -> {item: [weight, fewest, most]}.
const LOOT: Dictionary = {
	"dev_house": {"cooking_pot": [1.0, 1, 1], "raw_meat": [1.0, 1, 1], "raw_egg": [1.0, 1, 4],
			"frying_pan": [1.0, 1, 1], "ramen_pot": [0.75, 1, 1], "kettle": [0.75, 1, 1], "grill_grate": [0.5, 1, 1], "dirty_water": [1.0, 1, 2]},
	"dev_store": {"cooking_pot": [0.5, 1, 1], "frying_pan": [0.5, 1, 1], "ramen_pot": [0.5, 1, 1], "kettle": [0.5, 1, 1], "grill_grate": [0.5, 1, 1]},
	"gen_supermarket": {"cooking_pot": [0.75, 1, 1], "frying_pan": [0.75, 1, 1], "ramen_pot": [0.75, 1, 1], "kettle": [0.75, 1, 1], "grill_grate": [0.75, 1, 1], "raw_meat": [1.0, 1, 2], "raw_egg": [1.0, 1, 6]},
	"gen_materials": {"wire": [4.0, 2, 6], "scrap_metal": [5.0, 1, 4]},
	"gen_factory": {"wire": [3.0, 1, 4], "scrap_metal": [4.0, 1, 4], "gunpowder": [0.5, 1, 2], "firearm_parts": [1.0, 1, 2]},
	"gen_gun_store": {"gunpowder": [2.0, 1, 3], "bullet_casings": [2.5, 10, 25], "firearm_parts": [2.0, 1, 3]},
	"gen_armory": {"gunpowder": [1.5, 1, 3], "bullet_casings": [2.25, 10, 30], "firearm_parts": [2.0, 1, 3]},
	"gen_police": {"gunpowder": [0.75, 1, 2], "bullet_casings": [1.25, 10, 20], "firearm_parts": [1.0, 1, 2]},
	"dev_warehouse": {"wire": [1.0, 1, 3], "scrap_metal": [2.0, 1, 3]},
}


func after_each() -> void:
	GameLogger.set_capture(false)


func test_the_recipes_are_the_approved_ones() -> void:
	var all: Array[RecipeDefinition] = RecipeCatalog.load_directory().all()
	assert_eq(all.size(), APPROVED.size() + APPROVED_ROUNDS.size() + 35)
	var recipes: Array[RecipeDefinition] = all.slice(0, APPROVED.size())
	assert_true(recipes.all(func(recipe: RecipeDefinition) -> bool: return recipe.group.is_empty()), "none of them is a gun or its rounds")
	for index: int in mini(recipes.size(), APPROVED.size()):
		var recipe: RecipeDefinition = recipes[index]
		var row: Array = APPROVED[index]
		assert_eq(recipe.recipe_id, row[0], "the order of the window")
		assert_eq([recipe.result_id, recipe.result_quantity], [row[0], row[1]], recipe.recipe_id)
		assert_eq(Dictionary(recipe.ingredients), row[2] as Dictionary, recipe.recipe_id)
		assert_eq(Array(recipe.any_tool_of), row[3] as Array, recipe.recipe_id)
		assert_eq([recipe.needs_fire, recipe.work_sec, recipe.skill_id, recipe.xp, recipe.wear_from], [row[4], row[5], row[6], row[7], row[8]], recipe.recipe_id)
		assert_false(recipe.needs_bench, recipe.recipe_id)


## The user, 2026-12-31, asked which guns can be made: "모두".
func test_all_rounds_and_all_guns_can_be_made_as_approved() -> void:
	var firearms: FirearmCatalog = FirearmCatalog.load_directory()
	var recipes: Array[RecipeDefinition] = RecipeCatalog.load_directory().all().slice(APPROVED.size())
	var headings: PackedStringArray = []
	var made: Dictionary[String, bool] = {}
	for recipe: RecipeDefinition in recipes:
		if headings.is_empty() or headings[-1] != recipe.group:
			headings.append(recipe.group)
		made[recipe.result_id] = true
		# The user, 2026-12-31, asked what needs the workbench: guns only.
		assert_eq(recipe.needs_bench, not APPROVED_ROUNDS.has(recipe.recipe_id), recipe.recipe_id)
		assert_eq([recipe.recipe_id, recipe.needs_fire, recipe.skill_id, recipe.wear_from], [recipe.result_id, false, SkillCatalog.CRAFTING, ""], recipe.recipe_id)
		if APPROVED_ROUNDS.has(recipe.recipe_id):
			var row: Array = APPROVED_ROUNDS[recipe.recipe_id]
			assert_eq(Dictionary(recipe.ingredients), {"gunpowder": row[1], "bullet_casings": row[0], "scrap_metal": 1}, recipe.recipe_id)
			assert_eq([recipe.result_quantity, recipe.work_sec, recipe.xp, Array(recipe.any_tool_of), recipe.group], [row[0], row[2], 5, ["melee_hammer"], "탄약"], recipe.recipe_id)
			continue
		var gun: FirearmDefinition = firearms.get_definition(recipe.recipe_id)
		assert_not_null(gun, recipe.recipe_id)
		if gun == null:
			continue
		var row: Array = APPROVED_GUNS[gun.kind]
		var needs: Dictionary = {"firearm_parts": int(row[1]) + MORE_PARTS[gun.rarity], "scrap_metal": row[2]}
		if int(row[3]) > 0:
			needs["dev_wood"] = row[3]
		assert_eq(Dictionary(recipe.ingredients), needs, recipe.recipe_id)
		assert_eq([recipe.result_quantity, recipe.work_sec, recipe.xp, Array(recipe.any_tool_of), recipe.group], [1, row[4], 20, ["melee_wrench"], row[0]], recipe.recipe_id)
	for firearm_id: String in firearms.firearm_ids():
		assert_true(made.has(firearm_id) and made.has(firearms.get_definition(firearm_id).ammo_item_id), "%s and its rounds" % firearm_id)
	assert_eq(headings, PackedStringArray(["탄약", "권총", "리볼버", "기관단총", "사냥 소총", "저격소총", "돌격소총", "펌프 산탄총", "쌍열 산탄총"]), "each heading once")


func test_every_gun_comes_apart_into_fewer_parts_than_it_takes() -> void:
	var recipes: RecipeCatalog = RecipeCatalog.load_directory()
	var apart: RecipeDefinition = recipes.get_recipe("dismantle_gun")
	assert_eq([apart.result_id, apart.result_quantity, Array(apart.any_tool_of), apart.work_sec, apart.skill_id, apart.xp], ["firearm_parts", 2, ["melee_wrench"], 20.0, SkillCatalog.CRAFTING, 5])
	assert_false(recipes.all().has(apart), "it is not in the list of what can be made")
	for firearm_id: String in FirearmCatalog.load_directory().firearm_ids():
		assert_eq(recipes.dismantle_of(firearm_id), apart, firearm_id)
		assert_true(recipes.get_recipe(firearm_id).ingredients["firearm_parts"] > apart.result_quantity, "%s: nothing is won by making it and taking it apart" % firearm_id)
	assert_eq(apart.dismantles.size(), 35)
	assert_null(recipes.dismantle_of("melee_hatchet"))


func test_every_weapon_can_be_repaired_as_approved() -> void:
	var recipes: RecipeCatalog = RecipeCatalog.load_directory()
	var weapons: MeleeWeaponCatalog = MeleeWeaponCatalog.load_directory()
	var guns: PackedStringArray = FirearmCatalog.load_directory().firearm_ids()
	assert_eq(guns.size(), 35)
	var left: PackedStringArray = guns.duplicate()
	for weapon_id: String in weapons.weapon_ids():
		if weapons.get_definition(weapon_id).wears():
			left.append(weapons.get_definition(weapon_id).item_definition_id)
	for row: Array in APPROVED_REPAIRS:
		var recipe: RecipeDefinition = recipes.get_recipe(row[0])
		assert_not_null(recipe, row[0])
		if recipe == null:
			continue
		var things: Array = row[1] if not (row[1] as Array).is_empty() else Array(guns if row[0] == "repair_gun" else left)
		for item_id: String in things:
			assert_eq(recipes.repair_of(item_id), recipe, item_id)
			left.remove_at(left.find(item_id))
		assert_eq(recipe.repairs.size(), things.size(), row[0])
		assert_eq(Dictionary(recipe.ingredients), row[2] as Dictionary, row[0])
		assert_eq(Array(recipe.any_tool_of), row[3] as Array, row[0])
		assert_eq([recipe.work_sec, recipe.skill_id, recipe.xp, recipe.needs_fire, recipe.result_id], [row[4], SkillCatalog.REPAIR, 10, false, ""], row[0])
		assert_false(recipes.all().has(recipe), "it makes nothing")
	assert_eq(left.size(), 0)
	for other: String in ["dev_wood", "att_red_dot", ""]:
		assert_null(recipes.repair_of(other), other)


func test_a_repair_gives_half_back_and_the_thing_itself_is_no_tool() -> void:
	assert_eq([CraftingRules.repaired(0.0), CraftingRules.repaired(0.25), CraftingRules.repaired(0.75)], [0.5, 0.75, 1.0])
	var metal: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("repair_metal")
	var hammer: ItemInstance = _item("a", "melee_hammer", 1, 0, 0.5)
	var scrap: ItemInstance = _item("b", "scrap_metal", 4, 1)
	var items: Array[ItemInstance] = [hammer, scrap]
	assert_eq(CraftingRules.missing_for_item(metal, items, "a", false), CraftingRules.REASON_TOOL_MISSING, "a hammer does not hit itself")
	items.append(_item("c", "melee_hammer", 1, 2))
	assert_eq(CraftingRules.missing_for_item(metal, items, "a", false), "")
	assert_eq(CraftingRules.missing_for_item(metal, items, "c", false), CraftingRules.REASON_NOT_WORN)
	assert_eq(CraftingRules.missing_for_item(metal, items, "b", false), CraftingRules.REASON_ITEM_MISSING, "scrap is not repaired")
	assert_eq(CraftingRules.missing_for_item(metal, items, "x", false), CraftingRules.REASON_ITEM_MISSING)
	scrap.quantity = 3
	assert_eq(CraftingRules.missing_for_item(metal, items, "a", false), CraftingRules.REASON_MATERIALS_MISSING)


func test_new_and_broken_guns_come_apart_with_a_wrench() -> void:
	var apart: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("dismantle_gun")
	var items: Array[ItemInstance] = [_item("a", "gun_k17_service", 1, 0), _item("b", "gun_h7_bolt", 1, 1, 0.0)]
	assert_eq(CraftingRules.missing_for_item(apart, items, "a", false), CraftingRules.REASON_TOOL_MISSING)
	items.append(_item("c", "melee_wrench", 1, 2))
	for item_id: String in ["a", "b"]:
		assert_eq(CraftingRules.missing_for_item(apart, items, item_id, false), "", item_id)
	assert_eq(CraftingRules.missing_for_item(apart, items, "c", false), CraftingRules.REASON_ITEM_MISSING, "a wrench is no gun")


func test_the_new_items_do_what_was_approved() -> void:
	var items: ItemCatalog = ItemCatalog.load_directory()
	for item_id: String in ITEMS:
		var item: ItemDefinition = items.get_definition(item_id)
		assert_not_null(item, item_id)
		if item == null:
			continue
		assert_eq([item.max_stack, item.consume_hunger_reduction, item.consume_thirst_reduction, item.consume_health_restore], ITEMS[item_id], item_id)
		assert_false(item.may_sicken() or item.can_be_cooked(), item_id)


func test_the_loot_tables_hold_what_the_recipes_need() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	for table_id: String in LOOT:
		var table: LootTable = tables.get_table(table_id)
		for item_id: String in LOOT[table_id]:
			var at: int = table.item_definition_ids.find(item_id)
			assert_true(at >= 0, "%s in %s" % [item_id, table_id])
			if at >= 0:
				assert_eq([table.weights[at], table.quantities_min[at], table.quantities_max[at]], LOOT[table_id][item_id], "%s in %s" % [item_id, table_id])
	for table_id: String in SHARES_AS_BEFORE:
		var table: LootTable = tables.get_table(table_id)
		var total: float = table.nothing_weight
		for weight: float in Array(table.weights) + Array(table.subtable_weights):
			total += weight
		for what: String in SHARES_AS_BEFORE[table_id]:
			var weight: float = table.subtable_weights[table.subtable_ids.find(what)] if table.subtable_ids.has(what) else table.weights[table.item_definition_ids.find(what)]
			assert_true(absf(weight / total - float(SHARES_AS_BEFORE[table_id][what])) < 0.0001, "%s in %s: %.4f of a roll" % [what, table_id, weight / total])
	for table_id: String in tables.table_ids():
		for made: String in ["stew", "fried_rice", "cooked_ramen", "mixed_grill", "jam", "boiled_water", "salad"]:
			assert_false(tables.get_table(table_id).item_definition_ids.has(made), "%s is made, not found (%s)" % [made, table_id])


func test_recipe_data_that_cannot_work_is_named() -> void:
	GameLogger.set_capture(true)
	var items: ItemCatalog = ItemCatalog.load_directory()
	assert_eq(RecipeCatalog.load_directory().validate_against(items), PackedStringArray())
	assert_true(_recipe().validate().is_empty(), "setup: the good one")
	var broken: Array[Callable] = [
		func(recipe: RecipeDefinition) -> void: recipe.recipe_id = "Bad Name",
		func(recipe: RecipeDefinition) -> void: recipe.result_quantity = 0,
		func(recipe: RecipeDefinition) -> void: recipe.ingredients = {},
		func(recipe: RecipeDefinition) -> void: recipe.ingredients = {"dev_wood": 0},
		func(recipe: RecipeDefinition) -> void: recipe.any_tool_of = ["dev_wood"],
		func(recipe: RecipeDefinition) -> void:
			recipe.needs_fire = true
			recipe.needs_bench = true,
		func(recipe: RecipeDefinition) -> void: recipe.work_sec = 0.0,
		func(recipe: RecipeDefinition) -> void: recipe.work_sec = INF,
		func(recipe: RecipeDefinition) -> void: recipe.skill_id = "no_such_skill",
		func(recipe: RecipeDefinition) -> void: recipe.xp = -1,
		func(recipe: RecipeDefinition) -> void: recipe.wear_from = "wire",
		func(recipe: RecipeDefinition) -> void: recipe.result_id = "",
		func(recipe: RecipeDefinition) -> void: recipe.repairs = ["melee_hatchet"],
		func(recipe: RecipeDefinition) -> void: _make_it_repair(recipe, recipe.ingredients.keys()[0]),
		func(recipe: RecipeDefinition) -> void: recipe.dismantles = ["melee_hatchet"],
		func(recipe: RecipeDefinition) -> void: _make_it_dismantle(recipe, "melee_hatchet", ""),
		func(recipe: RecipeDefinition) -> void:
			_make_it_dismantle(recipe, "melee_hatchet", "")
			recipe.repairs = ["melee_hatchet"],
	]
	for index: int in broken.size():
		var recipe: RecipeDefinition = _recipe()
		broken[index].call(recipe)
		assert_false(recipe.validate().is_empty(), "fault %d" % index)
		assert_ne(RecipeCatalog.new().add(recipe), OK, "fault %d" % index)
	var apart: RecipeDefinition = _recipe()
	_make_it_dismantle(apart, "melee_hatchet", "scrap_metal")
	assert_true(apart.validate().is_empty(), "setup: a good one that takes something apart")
	var unknown: Array[Callable] = [
		func(recipe: RecipeDefinition) -> void: _make_it_dismantle(recipe, "no_such_item", "scrap_metal"),
		func(recipe: RecipeDefinition) -> void: _make_it_repair(recipe, "no_such_item"),
		func(recipe: RecipeDefinition) -> void: recipe.result_id = "no_such_item",
		func(recipe: RecipeDefinition) -> void: recipe.ingredients = {BATS: 1, "no_such_item": 1},
		func(recipe: RecipeDefinition) -> void: recipe.any_tool_of = ["melee_hammer", "no_such_item"],
		func(recipe: RecipeDefinition) -> void: recipe.result_quantity = 2,
	]
	for index: int in unknown.size():
		var recipe: RecipeDefinition = _recipe()
		unknown[index].call(recipe)
		var catalog: RecipeCatalog = RecipeCatalog.new()
		assert_eq(catalog.add(recipe), OK, "against the items %d" % index)
		assert_eq(catalog.validate_against(items).size(), 1, "against the items %d" % index)
	var twice: RecipeCatalog = RecipeCatalog.new()
	assert_eq(twice.add(_recipe()), OK)
	assert_eq(twice.add(_recipe()), ERR_ALREADY_EXISTS)


func test_the_fire_is_missed_first_then_the_tool_then_the_materials() -> void:
	var stew: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("stew")
	var carried: Dictionary[String, int] = {}
	assert_eq(CraftingRules.missing(stew, carried, false), CraftingRules.REASON_FIRE_OUT)
	assert_eq(CraftingRules.missing(stew, carried, true), CraftingRules.REASON_TOOL_MISSING)
	carried["cooking_pot"] = 1
	assert_eq(CraftingRules.missing(stew, carried, true), CraftingRules.REASON_MATERIALS_MISSING)
	for item_id: String in ["raw_meat", "raw_potato", "vegetable"]:
		carried[item_id] = 5
	assert_eq(CraftingRules.missing(stew, carried, true), CraftingRules.REASON_MATERIALS_MISSING, "no water yet")
	carried["dev_water_bottle"] = 1
	assert_eq(CraftingRules.missing(stew, carried, true), "")
	var gun: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("gun_k17_service")
	assert_eq(CraftingRules.missing(gun, {} as Dictionary[String, int], false), CraftingRules.REASON_BENCH_MISSING, "so it is with the workbench")
	assert_eq(CraftingRules.missing(gun, {} as Dictionary[String, int], true), CraftingRules.REASON_TOOL_MISSING)
	var spear: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("melee_spear")
	for knife: String in KNIVES:
		assert_eq(CraftingRules.missing(spear, {knife: 1, "dev_wood": 2} as Dictionary[String, int], false), "", knife)
	assert_eq(CraftingRules.missing(spear, {"melee_hammer": 1, "dev_wood": 2} as Dictionary[String, int], false), CraftingRules.REASON_TOOL_MISSING)
	assert_eq(CraftingRules.missing(spear, {KNIVES[0]: 1, "dev_wood": 1} as Dictionary[String, int], false), CraftingRules.REASON_MATERIALS_MISSING)


func test_materials_are_taken_from_several_stacks_in_slot_order() -> void:
	var recipe: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("melee_nail_bat")
	var items: Array[ItemInstance] = [_item("nails_late", "dev_nails", 6, 10), _item("bat", BATS, 1, 3), _item("nails_early", "dev_nails", 7, 2), _item("other", "dev_wood", 9, 0)]
	assert_eq(CraftingRules.carried_of(items), {"dev_nails": 13, BATS: 1, "dev_wood": 9} as Dictionary[String, int])
	assert_eq(_taken(recipe, items), {"bat": 1, "nails_early": 7, "nails_late": 3})
	items.remove_at(0)
	assert_eq(CraftingRules.materials_of(recipe, items), [], "seven nails are not ten")


func test_the_least_worn_bat_is_used() -> void:
	var recipe: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("melee_barbed_wire_bat")
	var items: Array[ItemInstance] = [_item("worn", BATS, 1, 0, 0.3), _item("good", BATS, 1, 1, 0.8), _item("wire", "wire", 2, 2)]
	assert_eq(_taken(recipe, items), {"good": 1, "wire": 2})


## A recipe without a fault: a nail bat.
func _recipe() -> RecipeDefinition:
	var recipe: RecipeDefinition = RecipeDefinition.new()
	recipe.recipe_id = "test_bat"
	recipe.result_id = "melee_nail_bat"
	recipe.ingredients = {BATS: 1, "dev_wood": 2}
	recipe.any_tool_of = ["melee_hammer"]
	recipe.work_sec = 5.0
	recipe.skill_id = SkillCatalog.CRAFTING
	recipe.wear_from = BATS
	return recipe


## `recipe` repairs `item_id` instead of making something.
func _make_it_repair(recipe: RecipeDefinition, item_id: String) -> void:
	recipe.result_id = ""
	recipe.wear_from = ""
	recipe.repairs = [item_id]


func _make_it_dismantle(recipe: RecipeDefinition, item_id: String, result_id: String) -> void:
	recipe.result_id = result_id
	recipe.wear_from = ""
	recipe.ingredients = {}
	recipe.dismantles = [item_id]


func _item(item_id: String, definition_id: String, quantity: int, slot: int, condition: float = 1.0) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new()
	item.item_instance_id = item_id
	item.definition_id = definition_id
	item.quantity = quantity
	item.condition = condition
	item.slot_id = "%s%d" % [InventoryService.SLOT_PREFIX, slot]
	return item


## item instance id -> units CraftingRules takes of it.
func _taken(recipe: RecipeDefinition, items: Array[ItemInstance]) -> Dictionary:
	var taken: Dictionary = {}
	for give: Dictionary in CraftingRules.materials_of(recipe, items):
		taken[give[InventoryService.OFFER_ITEM_ID]] = give[InventoryService.OFFER_QUANTITY]
	return taken
