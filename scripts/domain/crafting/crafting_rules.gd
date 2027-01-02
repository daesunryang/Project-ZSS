class_name CraftingRules
extends RefCounted
## What a recipe needs from what somebody carries. Pure functions: the
## server decides with them (CraftingService) and the crafting window shows
## the same answer.

const REASON_FIRE_OUT: String = BuildingService.REASON_FIRE_OUT
const REASON_BENCH_MISSING: String = "bench_missing"
const REASON_TOOL_MISSING: String = "tool_missing"
const REASON_MATERIALS_MISSING: String = BuildingService.REASON_MATERIALS_MISSING
## What a repair is about, or is to be taken apart, is not carried, or does not
## belong to the recipe.
const REASON_ITEM_MISSING: String = "item_missing"
const REASON_NOT_WORN: String = "not_worn"

## How much of its durability one repair gives back. PROVISIONAL (docs/15 §56).
const REPAIR_SHARE: float = 0.5

## What is grown, and the kind a recipe may name instead (F-7): salad takes any
## vegetable, and what asks for boiled water takes bottled water too. In the
## order in which they are used up: what fills the stomach least comes first.
const KIND_OF: Dictionary[String, String] = {
	"chili": "vegetable", "bean": "vegetable", "lettuce": "vegetable", "spinach": "vegetable", "tomato": "vegetable",
	"carrot": "vegetable", "radish": "vegetable", "cabbage": "vegetable", "corn": "vegetable", "pumpkin": "vegetable",
	"strawberry": "fruit",
	"dev_water_bottle": "boiled_water",
}


## Item definition id -> units, of a set of carried stacks; what KIND_OF names
## counts as its kind too. What is broken (F-10) is neither a tool nor a
## material.
## shortcut: a recipe with both a kind and one of its items would count that
## item twice; take it off one of them when such a recipe comes.
static func carried_of(items: Array[ItemInstance]) -> Dictionary[String, int]:
	var carried: Dictionary[String, int] = {}
	for item: ItemInstance in items:
		if item.is_broken():
			continue
		for id: String in [item.definition_id, KIND_OF.get(item.definition_id, "")]:
			if not id.is_empty():
				carried[id] = int(carried.get(id, 0)) + item.quantity
	return carried


## What `recipe` lacks when `at_place` says whether the fire or the workbench
## it is made at is within reach ("" = nothing).
static func missing_place(recipe: RecipeDefinition, at_place: bool) -> String:
	if at_place or not (recipe.needs_fire or recipe.needs_bench):
		return ""
	return REASON_FIRE_OUT if recipe.needs_fire else REASON_BENCH_MISSING


## The first thing missing for `recipe` ("" = nothing): the fire or the
## workbench, then a tool, then the materials.
static func missing(recipe: RecipeDefinition, carried: Dictionary[String, int], at_place: bool) -> String:
	var place: String = missing_place(recipe, at_place)
	if not place.is_empty():
		return place
	if not recipe.any_tool_of.is_empty() and not Array(recipe.any_tool_of).any(func(tool_id: String) -> bool: return carried.has(tool_id)):
		return REASON_TOOL_MISSING
	for item_id: String in recipe.ingredients:
		if int(carried.get(item_id, 0)) < recipe.ingredients[item_id]:
			return REASON_MATERIALS_MISSING
	return ""


## The first thing missing to repair the item `item_id` out of `items`, or to take
## it apart ("" = nothing). The thing itself is not one of the tools.
static func missing_for_item(recipe: RecipeDefinition, items: Array[ItemInstance], item_id: String, at_place: bool) -> String:
	var others: Array[ItemInstance] = items.duplicate()
	for item: ItemInstance in items:
		if item.item_instance_id == item_id and (recipe.repairs.has(item.definition_id) or recipe.dismantles.has(item.definition_id)):
			others.erase(item)
			return REASON_NOT_WORN if recipe.dismantles.is_empty() and item.condition >= ItemInstance.MAX_UNIT_VALUE else missing(recipe, carried_of(others), at_place)
	return REASON_ITEM_MISSING


## The condition of a thing after one repair.
static func repaired(condition: float) -> float:
	return minf(condition + REPAIR_SHARE, ItemInstance.MAX_UNIT_VALUE)


## The stacks `recipe` is made of, as an offer of
## InventoryService.exchange_items; [] when the items are not enough. What the
## recipe names comes before what only is of its kind (KIND_OF), the first slots
## before the others; of the ingredient the result wears like, the least worn one.
static func materials_of(recipe: RecipeDefinition, items: Array[ItemInstance]) -> Array:
	var stacks: Array[ItemInstance] = items.filter(func(item: ItemInstance) -> bool: return not item.is_broken())
	var ranks: Array = KIND_OF.keys()
	stacks.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		if a.definition_id != b.definition_id:
			return [ranks.find(a.definition_id), a.definition_id] < [ranks.find(b.definition_id), b.definition_id]
		if a.definition_id == recipe.wear_from and a.condition != b.condition:
			return a.condition > b.condition
		return InventoryService.slot_index_of(a.slot_id) < InventoryService.slot_index_of(b.slot_id))
	var gives: Array = []
	for item_id: String in recipe.ingredients:
		var left: int = recipe.ingredients[item_id]
		for stack: ItemInstance in stacks:
			if left == 0:
				break
			if stack.definition_id != item_id and KIND_OF.get(stack.definition_id, "") != item_id:
				continue
			var units: int = mini(left, stack.quantity)
			gives.append({InventoryService.OFFER_ITEM_ID: stack.item_instance_id, InventoryService.OFFER_QUANTITY: units})
			left -= units
		if left > 0:
			return []
	return gives
