class_name FarmingService
extends ServerSystem
## Players tend garden beds and rain barrels (F-7, docs/09 §15.5.2). System id
## "farming". One request, try_tend: what it does follows from the piece
## (FarmRules.action_of).
##   plant    an empty bed, with the seeds `item_instance_id`: a work of
##            WORK_SEC on the knees (CraftingService.start_work)
##   water    a bed where something grows, with the water `item_instance_id`:
##            at once, one water
##   harvest  a ripe crop: a work like planting; more at a higher farming level
##   draw     a rain barrel: up to DRAW_UNITS dirty waters at once
##
## Refusals, first failure wins: what BuildingService.garden_block_reason names,
## then seeds_missing / water_missing (not carried, or nothing of the kind),
## soil_wet, barrel_empty, inventory_full, or why a work cannot start
## (CraftingService). A work that was overtaken ends with garden_changed.
##
## Holds no state: what grows is in the structures (StructureInstance), which
## BuildingService saves and tells.

const SYSTEM_ID: String = "farming"

const REASON_SEEDS_MISSING: String = "seeds_missing"
const REASON_WATER_MISSING: String = "water_missing"
const REASON_SOIL_WET: String = "soil_wet"
const REASON_BARREL_EMPTY: String = "barrel_empty"
const REASON_GARDEN_CHANGED: String = "garden_changed"

const RAIN_ITEM_ID: String = "dirty_water"
## PROVISIONAL (docs/15 §63): seconds on the knees, one stack of water at a
## time, experience for every day the harvested crop took.
const WORK_SEC: float = 3.0
const DRAW_UNITS: int = 5
const XP_PER_DAY: int = 10
const DAY_SEC: int = 86400

var _crops: CropCatalog


func _init(crops: CropCatalog) -> void:
	_crops = crops


func get_system_id() -> String:
	return SYSTEM_ID


func try_tend(world: ServerWorld, player_id: String, structure_id: String, item_instance_id: String) -> ActionResult:
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var reason: String = building.garden_block_reason(world, player_id, structure_id)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var garden: StructureInstance = building.get_structure(structure_id)
	var player: PlayerState = world.get_player(player_id)
	var crafting: CraftingService = world.get_system(CraftingService.SYSTEM_ID) as CraftingService
	var action: String = _action_at(building, garden)
	if action == FarmRules.ACTION_DRAW:
		return _draw(world, building, player, garden)
	if action == FarmRules.ACTION_HARVEST:
		@warning_ignore("integer_division")
		return _started(crafting.start_work(world, player_id, _work(action, {}, XP_PER_DAY * garden.crop_sec / DAY_SEC), structure_id, _harvest.bind(structure_id)), structure_id)
	var item: ItemInstance = world.inventory.get_item(item_instance_id)
	# One reason for an id nobody has and an item somebody else carries.
	if item == null or item.location_type != ItemInstance.LOCATION_INVENTORY or item.location_id != player.inventory_id or not FarmRules.fits(action, item.definition_id, _crops):
		return ActionResult.failure(REASON_SEEDS_MISSING if action == FarmRules.ACTION_PLANT else REASON_WATER_MISSING)
	if action == FarmRules.ACTION_PLANT:
		return _started(crafting.start_work(world, player_id, _work(action, {item.definition_id: 1}, 0), structure_id, _plant.bind(structure_id, item.definition_id)), structure_id)
	var definition: StructureDefinition = building.definition_of(garden)
	if building.garden_state(garden).y >= definition.water_capacity:
		return ActionResult.failure(REASON_SOIL_WET)
	var taken: ActionResult = world.inventory.take_items(player.inventory_id, [{InventoryService.OFFER_ITEM_ID: item_instance_id, InventoryService.OFFER_QUANTITY: 1}])
	if not taken.ok:
		return taken
	FarmRules.water(definition, garden, floori(world.clock.world_time_sec))
	return ActionResult.success(building.garden_changed(garden, player_id))


## Like every other success it names the piece (CraftingService tells the work).
func _started(result: ActionResult, structure_id: String) -> ActionResult:
	return ActionResult.success({BuildingService.KEY_STRUCTURE_ID: structure_id}) if result.ok else result


func _draw(world: ServerWorld, building: BuildingService, player: PlayerState, barrel: StructureInstance) -> ActionResult:
	var units: int = mini(building.garden_state(barrel).y, DRAW_UNITS)
	if units == 0:
		return ActionResult.failure(REASON_BARREL_EMPTY)
	var added: ActionResult = world.inventory.add_items(player.inventory_id, {RAIN_ITEM_ID: units})
	if not added.ok:
		return added
	units -= int((added.event["left"] as Dictionary).get(RAIN_ITEM_ID, 0))
	if units == 0:
		return ActionResult.failure(InventoryService.REASON_INVENTORY_FULL)
	FarmRules.draw(building.definition_of(barrel), barrel, units, floori(world.clock.world_time_sec))
	return ActionResult.success(building.garden_changed(barrel, player.player_id))


## What it comes to when the player gets up again (CraftingService.start_work).
func _plant(world: ServerWorld, player_id: String, recipe: RecipeDefinition, structure_id: String, seed_id: String) -> String:
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var garden: StructureInstance = building.get_structure(structure_id)
	if garden == null or _action_at(building, garden) != FarmRules.ACTION_PLANT:
		return REASON_GARDEN_CHANGED
	var bag: String = world.get_player(player_id).inventory_id
	if not world.inventory.take_items(bag, CraftingRules.materials_of(recipe, world.inventory.items_in_inventory(bag))).ok:
		return REASON_SEEDS_MISSING
	FarmRules.plant(garden, _crops.of_seed(seed_id), floori(world.clock.world_time_sec))
	building.garden_changed(garden, player_id)
	return ""


func _harvest(world: ServerWorld, player_id: String, _recipe: RecipeDefinition, structure_id: String) -> String:
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var garden: StructureInstance = building.get_structure(structure_id)
	if garden == null or _action_at(building, garden) != FarmRules.ACTION_HARVEST:
		return REASON_GARDEN_CHANGED
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	var skill: float = float(skills.level_of(player_id, SkillCatalog.FARMING) - SkillSettings.MIN_LEVEL) / (skills.settings().max_level - SkillSettings.MIN_LEVEL)
	# (A crop that is no longer in the game only leaves the bed.)
	var crop: CropDefinition = _crops.get_crop(garden.crop_id)
	var harvest: Dictionary[String, int] = {}
	if crop != null:
		harvest = FarmRules.harvest_of(crop, garden, skill)
	FarmRules.clear(garden)
	building.garden_changed(garden, player_id)
	world.give_items(world.get_player(player_id), harvest)
	GameLogger.info("farming", "harvested", {"entity_id": structure_id, "player_id": player_id, "items": str(harvest)})
	return ""


func _action_at(building: BuildingService, garden: StructureInstance) -> String:
	return FarmRules.action_of(building.definition_of(garden).grows_crops, garden.crop_id, building.garden_state(garden).x)


func _work(action: String, ingredients: Dictionary[String, int], xp: int) -> RecipeDefinition:
	var work: RecipeDefinition = RecipeDefinition.new()
	work.recipe_id = action
	work.ingredients = ingredients
	work.work_sec = WORK_SEC
	work.skill_id = SkillCatalog.FARMING
	work.xp = xp
	return work
