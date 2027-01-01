class_name FarmRules
extends RefCounted
## How a garden bed and a rain barrel change with time (F-7, docs/09 §15.5.2).
## Pure functions on the four fields of StructureInstance that only such a
## piece has; `now` is calendar time, whole seconds. Nothing has to run while
## nobody is near: the state at any time follows from the fields.
##
## A bed: the crop grows while the soil is wet, that is up to dry_at_sec. One
## water lasts StructureDefinition.water_unit_sec. In dry soil it waits, it
## never dies. ripe_at_sec is when it is ripe if the soil stays wet.
## A barrel: one more water is in it every water_unit_sec; dry_at_sec is when it
## would have been empty.

## What tending a piece does now.
const ACTION_PLANT: String = "plant"
const ACTION_WATER: String = "water"
const ACTION_HARVEST: String = "harvest"
const ACTION_DRAW: String = "draw"

const RIPE_PERCENT: int = 100
## Below this a crop is a sprout (stage 1), then it grows (2) until ripe (3).
const GROWN_PERCENT: int = 35
const STAGES: int = 3
## What a bed is watered with, the cheapest first.
const WATER_ITEMS: PackedStringArray = ["dirty_water", "boiled_water", "dev_water_bottle"]
## How much more the best farmer harvests. PROVISIONAL (docs/15 §63).
const MAX_YIELD_BONUS: float = 0.5


static func action_of(grows_crops: bool, crop_id: String, growth_percent: int) -> String:
	if not grows_crops:
		return ACTION_DRAW
	if crop_id.is_empty():
		return ACTION_PLANT
	return ACTION_HARVEST if growth_percent >= RIPE_PERCENT else ACTION_WATER


## Whether an item is what `action` uses up.
static func fits(action: String, item_id: String, crops: CropCatalog) -> bool:
	match action:
		ACTION_PLANT:
			return crops.of_seed(item_id) != null
		ACTION_WATER:
			return WATER_ITEMS.has(item_id)
	return false


## The stack `action` should use: the one the player points at when it fits,
## else the cheapest water or the first seed. Null = nothing carried fits.
static func pick(action: String, items: Array[ItemInstance], wanted_id: String, crops: CropCatalog) -> ItemInstance:
	var fitting: Array[ItemInstance] = items.filter(func(item: ItemInstance) -> bool: return fits(action, item.definition_id, crops))
	var best: ItemInstance = null
	for item: ItemInstance in fitting:
		if item.item_instance_id == wanted_id:
			return item
		if best == null or WATER_ITEMS.find(item.definition_id) < WATER_ITEMS.find(best.definition_id):
			best = item
	return best


## 0..100; 100 only when ripe.
static func growth_percent(garden: StructureInstance, now: int) -> int:
	if garden.crop_id.is_empty():
		return 0
	var left: int = maxi(garden.ripe_at_sec - mini(now, garden.dry_at_sec), 0)
	return clampi(RIPE_PERCENT - ceili(float(left) * RIPE_PERCENT / garden.crop_sec), 0, RIPE_PERCENT)


static func stage_of(percent: int) -> int:
	if percent >= RIPE_PERCENT:
		return STAGES
	return 1 if percent < GROWN_PERCENT else 2


static func water_units(definition: StructureDefinition, garden: StructureInstance, now: int) -> int:
	var unit: float = definition.water_unit_sec
	var units: int = ceili((garden.dry_at_sec - now) / unit) if definition.grows_crops else floori((now - garden.dry_at_sec) / unit)
	return clampi(units, 0, definition.water_capacity)


static func plant(garden: StructureInstance, crop: CropDefinition, now: int) -> void:
	garden.crop_id = crop.crop_id
	garden.crop_sec = crop.grow_sec
	garden.ripe_at_sec = now + crop.grow_sec
	garden.dry_at_sec = maxi(garden.dry_at_sec, now)


## One water more in the soil. What grew late by the drought is ripe later.
static func water(definition: StructureDefinition, garden: StructureInstance, now: int) -> void:
	var dry_for: int = maxi(now - garden.dry_at_sec, 0)
	garden.ripe_at_sec += dry_for
	garden.dry_at_sec += dry_for + definition.water_unit_sec


## Takes `units` (not more than are in it) out of a barrel.
static func draw(definition: StructureDefinition, barrel: StructureInstance, units: int, now: int) -> void:
	barrel.dry_at_sec = maxi(barrel.dry_at_sec, now - definition.water_capacity * definition.water_unit_sec) + units * definition.water_unit_sec


static func clear(garden: StructureInstance) -> void:
	garden.crop_id = ""
	garden.crop_sec = 0
	garden.ripe_at_sec = 0


## What a ripe crop gives: item id -> units. `skill` (0..1) is how far the farmer
## is on the way to the highest level; a part of a unit is a chance of one. The
## same bed gives the same however often somebody begins to harvest it.
static func harvest_of(crop: CropDefinition, garden: StructureInstance, skill: float) -> Dictionary[String, int]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([garden.structure_id, garden.ripe_at_sec])
	var exact: float = crop.produce_quantity * (1.0 + MAX_YIELD_BONUS * clampf(skill, 0.0, 1.0))
	var harvest: Dictionary[String, int] = {crop.produce_id: floori(exact) + int(rng.randf() < exact - floorf(exact))}
	var seeds: int = rng.randi_range(crop.seeds_min, crop.seeds_max)
	if seeds > 0:
		harvest[crop.seed_id] = int(harvest.get(crop.seed_id, 0)) + seeds
	return harvest
