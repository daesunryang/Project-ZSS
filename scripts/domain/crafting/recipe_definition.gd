class_name RecipeDefinition
extends Resource
## One thing a player can make (F-8, docs/09 §14.33): what goes in, what
## comes out, where and how long. Or, with `repairs` instead of a result, how
## worn things are repaired (F-10); or, with `dismantles` instead of
## ingredients, what a thing comes apart into (F-18). Static data; every number is PROVISIONAL
## (docs/15 §56).

@export var recipe_id: String = ""
## Place in the crafting window, lowest first.
@export var order: int = 0
## Heading in the list of guns and rounds, "" = in the first list.
@export var group: String = ""
@export var result_id: String = ""
@export_range(1, 1000) var result_quantity: int = 1
## The items this repairs, one at a time (CraftingRules.repaired).
@export var repairs: PackedStringArray = []
## The items this takes apart, one at a time; the item is used up.
@export var dismantles: PackedStringArray = []
## Item definition id -> units used up.
@export var ingredients: Dictionary[String, int] = {}
## One of these must be carried; it is not used up. Empty = no tool.
@export var any_tool_of: PackedStringArray = []
## Made at a burning fire (BuildingService.nearest_burning_fire) or anywhere.
@export var needs_fire: bool = false
## Made at a standing workbench (BuildingService.nearest_workbench, F-12).
@export var needs_bench: bool = false
## Seconds of action time an unhurt, rested player takes.
@export_range(0.1, 3600.0) var work_sec: float = 10.0
## The skill that gets `xp` experience (a trained one of SkillCatalog).
@export var skill_id: String = ""
@export_range(0, 100000) var xp: int = 0
## The ingredient whose wear the result keeps ("" = the result is new).
@export var wear_from: String = ""


## True when the player has to say which of its things it is about.
func needs_item() -> bool:
	return not (repairs.is_empty() and dismantles.is_empty())


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_valid_definition_id(recipe_id):
		errors.append("recipe_id '%s' must be snake_case" % recipe_id)
	if result_id.is_empty() == repairs.is_empty() or not repairs.is_empty() and not dismantles.is_empty():
		errors.append("%s: either makes something, repairs something or takes something apart" % recipe_id)
	if result_quantity < 1:
		errors.append("%s: result_quantity must be >= 1" % recipe_id)
	if ingredients.is_empty() == dismantles.is_empty():
		errors.append("%s: takes either ingredients or something apart" % recipe_id)
	for item_id: String in ingredients:
		if ingredients[item_id] < 1:
			errors.append("%s: needs at least 1 %s" % [recipe_id, item_id])
		if any_tool_of.has(item_id):
			errors.append("%s: %s cannot be both used up and a tool" % [recipe_id, item_id])
		if repairs.has(item_id):
			errors.append("%s: %s cannot be both used up and repaired" % [recipe_id, item_id])
	if needs_fire and needs_bench:
		errors.append("%s: made at a fire or at a bench, not both" % recipe_id)
	if not is_finite(work_sec) or work_sec <= 0.0:
		errors.append("%s: work_sec must be finite and > 0" % recipe_id)
	if not SkillCatalog.has_skill(skill_id) or SkillCatalog.is_conditioned(skill_id) or xp < 0:
		errors.append("%s: needs a trained skill and xp >= 0" % recipe_id)
	if not wear_from.is_empty() and not ingredients.has(wear_from):
		errors.append("%s: wear_from must be an ingredient" % recipe_id)
	return errors
