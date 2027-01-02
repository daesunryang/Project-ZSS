extends TestCase
## F-7 (docs/09 §15.5.2): the crops as approved, and how a garden bed and a rain
## barrel change with time. What players do with them: farming_service_test.gd.

const DAY: int = 86400
const START: int = 1000
## The user, 2027-01-02 ("추천대로 하자"; the days of the last eight are those of
## notes/feature-plan-2026-11-20.md): crop -> [name, seed, days, produce, units,
## fewest and most seeds that come back].
const APPROVED: Dictionary = {
	"lettuce": ["상추", "lettuce_seeds", 1, "lettuce", 1, 1, 2],
	"radish": ["무", "radish_seeds", 2, "radish", 2, 1, 2],
	"potato": ["감자", "raw_potato", 3, "raw_potato", 4, 0, 0],
	"tomato": ["토마토", "tomato_seeds", 4, "tomato", 5, 1, 2],
	"strawberry": ["딸기", "strawberry_seeds", 5, "strawberry", 6, 1, 2],
	"spinach": ["시금치", "spinach_seeds", 2, "spinach", 3, 1, 2],
	"carrot": ["당근", "carrot_seeds", 3, "carrot", 4, 1, 2],
	"bean": ["콩", "bean", 4, "bean", 8, 0, 0],
	"cabbage": ["양배추", "cabbage_seeds", 5, "cabbage", 4, 1, 2],
	"chili": ["고추", "chili_seeds", 5, "chili", 8, 1, 2],
	"wheat": ["밀", "wheat", 6, "wheat", 8, 0, 0],
	"corn": ["옥수수", "corn_seeds", 7, "corn", 5, 1, 2],
	"pumpkin": ["호박", "pumpkin_seeds", 7, "pumpkin", 3, 1, 2],
}

var _crops: CropCatalog = CropCatalog.load_directory()
var _bed: StructureDefinition = StructureCatalog.load_directory().get_definition("garden_bed")
var _barrel: StructureDefinition = StructureCatalog.load_directory().get_definition("rain_barrel")


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _piece(definition: StructureDefinition, dry_at: int = START) -> StructureInstance:
	var piece: StructureInstance = StructureInstance.new()
	piece.structure_id = "structure_000001"
	piece.definition_id = definition.definition_id
	piece.dry_at_sec = dry_at
	return piece


func _stack(definition_id: String, id: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new()
	item.definition_id = definition_id
	item.item_instance_id = id
	item.quantity = 1
	return item


func test_the_crops_and_the_pieces_are_the_approved_ones() -> void:
	assert_eq(_crops.all().size(), APPROVED.size())
	assert_eq(_crops.validate_against(ItemCatalog.load_directory()), PackedStringArray())
	for crop_id: String in APPROVED:
		var crop: CropDefinition = _crops.get_crop(crop_id)
		assert_eq([crop.display_name, crop.seed_id, crop.grow_sec, crop.produce_id, crop.produce_quantity, crop.seeds_min, crop.seeds_max], [APPROVED[crop_id][0], APPROVED[crop_id][1], int(APPROVED[crop_id][2]) * DAY] + (APPROVED[crop_id] as Array).slice(3), crop_id)
		assert_eq(_crops.of_seed(crop.seed_id), crop, crop_id)
	assert_null(_crops.of_seed("dev_wood"))
	assert_eq([_bed.grows_crops, _bed.water_capacity, _bed.water_unit_sec], [true, 2, DAY], "two days of water")
	assert_eq([_barrel.grows_crops, _barrel.water_capacity, DAY / _barrel.water_unit_sec], [false, 20, 12], "twelve waters a day, twenty in all")


func test_what_no_crop_or_piece_may_be() -> void:
	for change: Callable in [
			func(crop: CropDefinition) -> void: crop.crop_id = "Bad Id",
			func(crop: CropDefinition) -> void: crop.seed_id = "",
			func(crop: CropDefinition) -> void: crop.display_name = "",
			func(crop: CropDefinition) -> void: crop.grow_sec = 0,
			func(crop: CropDefinition) -> void: crop.produce_quantity = 0,
			func(crop: CropDefinition) -> void: crop.seeds_max = 0]:
		var crop: CropDefinition = _crops.get_crop("lettuce").duplicate() as CropDefinition
		change.call(crop)
		assert_false(crop.validate().is_empty(), str(crop.crop_id))
		assert_ne(CropCatalog.new().add(crop), OK)
	var second: CropDefinition = _crops.get_crop("lettuce").duplicate() as CropDefinition
	assert_ne(_crops.add(second), OK, "one crop an id")
	second.crop_id = "red_lettuce"
	assert_ne(_crops.add(second), OK, "one crop a seed")
	for change: Callable in [
			func(piece: StructureDefinition) -> void: piece.water_capacity = 0,
			func(piece: StructureDefinition) -> void: piece.water_unit_sec = 0,
			func(piece: StructureDefinition) -> void: piece.placement = StructureDefinition.Placement.TILE]:
		var piece: StructureDefinition = _bed.duplicate() as StructureDefinition
		assert_eq(piece.validate(), PackedStringArray())
		change.call(piece)
		assert_false(piece.validate().is_empty())


func test_a_crop_grows_while_the_soil_is_wet_and_waits_while_it_is_dry() -> void:
	var bed: StructureInstance = _piece(_bed)
	FarmRules.plant(bed, _crops.get_crop("radish"), START)
	assert_eq([FarmRules.growth_percent(bed, START), FarmRules.water_units(_bed, bed, START)], [0, 0])
	assert_eq(FarmRules.growth_percent(bed, START + 9 * DAY), 0, "nothing grows in dry soil, nothing dies")
	# Watered three days late: two days of growing are still ahead.
	FarmRules.water(_bed, bed, START + 3 * DAY)
	var from: int = START + 3 * DAY
	assert_eq(FarmRules.water_units(_bed, bed, from), 1)
	assert_eq(FarmRules.growth_percent(bed, from + DAY / 2), 25)
	assert_eq(FarmRules.growth_percent(bed, from + DAY), 50)
	assert_eq(FarmRules.water_units(_bed, bed, from + DAY), 0, "one water, one day")
	assert_eq(FarmRules.growth_percent(bed, from + 5 * DAY), 50, "it waits")
	FarmRules.water(_bed, bed, from + 5 * DAY)
	assert_eq(FarmRules.growth_percent(bed, from + 5 * DAY), 50, "water itself grows nothing")
	assert_eq(FarmRules.growth_percent(bed, from + 6 * DAY - 1), 99, "not ripe a second too early")
	assert_eq(FarmRules.growth_percent(bed, from + 6 * DAY), 100)
	assert_eq(FarmRules.growth_percent(bed, from + 60 * DAY), 100, "it stays ripe")


func test_two_waters_last_two_days_and_stay_in_the_soil_for_the_next_crop() -> void:
	var bed: StructureInstance = _piece(_bed)
	FarmRules.plant(bed, _crops.get_crop("lettuce"), START)
	FarmRules.water(_bed, bed, START)
	FarmRules.water(_bed, bed, START + 10)
	assert_eq(bed.dry_at_sec, START + 2 * DAY, "the second adds to the first")
	assert_eq(FarmRules.growth_percent(bed, START + DAY), 100)
	FarmRules.clear(bed)
	assert_eq([bed.crop_id, bed.crop_sec, FarmRules.growth_percent(bed, START + DAY)], ["", 0, 0])
	assert_eq(FarmRules.water_units(_bed, bed, START + DAY), 1)
	FarmRules.plant(bed, _crops.get_crop("lettuce"), START + DAY)
	assert_eq(FarmRules.growth_percent(bed, START + 2 * DAY), 100, "the water left over is enough")


func test_a_barrel_fills_and_is_emptied() -> void:
	var unit: int = _barrel.water_unit_sec
	var barrel: StructureInstance = _piece(_barrel)
	assert_eq(FarmRules.water_units(_barrel, barrel, START), 0)
	assert_eq(FarmRules.water_units(_barrel, barrel, START + unit - 1), 0)
	assert_eq(FarmRules.water_units(_barrel, barrel, START + 3 * unit), 3)
	assert_eq(FarmRules.water_units(_barrel, barrel, START + 500 * unit), 20, "it runs over")
	# What was taken out of a full one has to come again.
	var late: int = START + 500 * unit
	FarmRules.draw(_barrel, barrel, 5, late)
	assert_eq(FarmRules.water_units(_barrel, barrel, late), 15)
	assert_eq(FarmRules.water_units(_barrel, barrel, late + unit), 16)
	# What had begun to fill is not lost.
	barrel = _piece(_barrel)
	FarmRules.draw(_barrel, barrel, 2, START + 2 * unit + unit / 2)
	assert_eq(FarmRules.water_units(_barrel, barrel, START + 2 * unit + unit / 2), 0)
	assert_eq(FarmRules.water_units(_barrel, barrel, START + 3 * unit), 1)


func test_the_three_looks_of_a_crop() -> void:
	assert_eq([0, 34, 35, 99, 100].map(FarmRules.stage_of), [1, 1, 2, 2, 3])


func test_better_farmers_harvest_more_and_nobody_can_try_again() -> void:
	# [crop, skill 0..1, fewest and most units of produce]
	for row: Array in [["strawberry", 0.0, 6, 6], ["strawberry", 1.0, 9, 9], ["lettuce", 0.0, 1, 1], ["lettuce", 1.0, 1, 2], ["tomato", 0.5, 6, 7]]:
		var crop: CropDefinition = _crops.get_crop(row[0])
		var units: Dictionary[int, int] = {}
		var seeds: Dictionary[int, int] = {}
		for index: int in range(200):
			var bed: StructureInstance = _piece(_bed)
			bed.structure_id = "structure_%06d" % (index + 1)
			FarmRules.plant(bed, crop, START)
			var harvest: Dictionary[String, int] = FarmRules.harvest_of(crop, bed, row[1])
			assert_eq(FarmRules.harvest_of(crop, bed, row[1]), harvest, "the same bed, the same harvest")
			units[harvest[crop.produce_id]] = true
			seeds[harvest[crop.seed_id]] = true
		assert_eq([units.keys().min(), units.keys().max()], [row[2], row[3]], str(row))
		assert_eq([seeds.keys().min(), seeds.keys().max()], [1, 2], "one or two seeds come back")
	var potatoes: StructureInstance = _piece(_bed)
	FarmRules.plant(potatoes, _crops.get_crop("potato"), START)
	assert_eq(FarmRules.harvest_of(_crops.get_crop("potato"), potatoes, 0.0), {"raw_potato": 4} as Dictionary[String, int], "a potato is its own seed")


func test_what_is_planted_or_poured() -> void:
	var items: Array[ItemInstance] = [_stack("dev_wood", "a"), _stack("dev_water_bottle", "b"), _stack("raw_potato", "c"), _stack("dirty_water", "d"), _stack("tomato_seeds", "e")]
	# [action, pointed at, the stack]
	for row: Array in [[FarmRules.ACTION_PLANT, "", "c"], [FarmRules.ACTION_PLANT, "e", "e"], [FarmRules.ACTION_PLANT, "a", "c"], [FarmRules.ACTION_WATER, "", "d"], [FarmRules.ACTION_WATER, "b", "b"], [FarmRules.ACTION_WATER, "e", "d"]]:
		assert_eq(FarmRules.pick(row[0], items, row[1], _crops).item_instance_id, row[2], str(row))
	for action: String in [FarmRules.ACTION_HARVEST, FarmRules.ACTION_DRAW]:
		assert_null(FarmRules.pick(action, items, "d", _crops), action)
	assert_null(FarmRules.pick(FarmRules.ACTION_PLANT, [_stack("dev_wood", "a")], "a", _crops))


func test_what_was_grown_stands_for_its_kind_in_a_recipe() -> void:
	var items: Array[ItemInstance] = [_stack("lettuce", "a"), _stack("tomato", "b"), _stack("strawberry", "c")]
	var carried: Dictionary[String, int] = CraftingRules.carried_of(items)
	assert_eq(carried, {"lettuce": 1, "vegetable": 2, "tomato": 1, "strawberry": 1, "fruit": 1} as Dictionary[String, int])
	var salad: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("salad")
	assert_eq(CraftingRules.missing(salad, carried, false), "")
	var used: Array = CraftingRules.materials_of(salad, items).map(func(give: Dictionary) -> String: return give[InventoryService.OFFER_ITEM_ID])
	used.sort()
	assert_eq(used, ["a", "b", "c"])
	var catalog: ItemCatalog = ItemCatalog.load_directory()
	for item_id: String in CraftingRules.KIND_OF:
		assert_true(catalog.has(item_id) and catalog.has(CraftingRules.KIND_OF[item_id]), item_id)
	for crop: CropDefinition in _crops.all():
		assert_eq(CraftingRules.KIND_OF.has(crop.produce_id), not crop.produce_id in ["raw_potato", "wheat"], crop.produce_id)


func test_what_fills_the_least_goes_into_the_pot_first() -> void:
	var catalog: ItemCatalog = ItemCatalog.load_directory()
	var fills: float = 0.0
	for item_id: String in CraftingRules.KIND_OF:
		if CraftingRules.KIND_OF[item_id] == "vegetable":
			assert_true(catalog.get_definition(item_id).consume_hunger_reduction >= fills, item_id)
			fills = catalog.get_definition(item_id).consume_hunger_reduction
	var recipes: RecipeCatalog = RecipeCatalog.load_directory()
	# [recipe, carried in this order, used up]
	for row: Array in [
			["salad", ["pumpkin", "cabbage", "strawberry", "chili", "tomato"], ["chili", "strawberry", "tomato"]],
			["salad", ["pumpkin", "strawberry", "chili", "vegetable"], ["chili", "strawberry", "vegetable"]],
			["bread", ["dev_water_bottle", "flour", "boiled_water", "flour"], ["boiled_water", "flour", "flour"]],
			["bread", ["dev_water_bottle", "flour", "flour"], ["dev_water_bottle", "flour", "flour"]],
			["bread", ["dirty_water", "flour", "flour"], []]]:
		var items: Array[ItemInstance] = []
		for item_id: String in row[1]:
			items.append(_stack(item_id, "%s_%d" % [item_id, items.size()]))
		var used: Array = CraftingRules.materials_of(recipes.get_recipe(row[0]), items).map(func(give: Dictionary) -> String: return str(give[InventoryService.OFFER_ITEM_ID]).left(-2))
		used.sort()
		assert_eq(used, row[2], str(row))


func test_a_bed_of_wheat_is_four_loaves() -> void:
	var recipes: RecipeCatalog = RecipeCatalog.load_directory()
	var flour: RecipeDefinition = recipes.get_recipe("flour")
	var bread: RecipeDefinition = recipes.get_recipe("bread")
	assert_eq(APPROVED["wheat"][4] / flour.ingredients["wheat"] * flour.result_quantity / bread.ingredients["flour"] * bread.result_quantity, 4)


func test_every_seed_can_be_found() -> void:
	var seeds: LootTable = LootTableCatalog.load_directory().get_table("seeds")
	for crop: CropDefinition in _crops.all():
		assert_eq(seeds.item_definition_ids.has(crop.seed_id), crop.crop_id != "potato", "%s (potatoes lie in the kitchens)" % crop.seed_id)
	assert_eq(seeds.item_definition_ids.size(), _crops.all().size() - 1)
