class_name RecipeCatalog
extends RefCounted
## Read-only lookup of RecipeDefinition resources by recipe id (same pattern
## as ItemCatalog).

const DEFAULT_DIRECTORY: String = "res://resources/definitions/recipes"

var _recipes: Dictionary[String, RecipeDefinition] = {}


func add(recipe: RecipeDefinition) -> Error:
	var errors: PackedStringArray = recipe.validate()
	if not errors.is_empty():
		GameLogger.error("crafting", "invalid recipe", {"recipe_id": recipe.recipe_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	if _recipes.has(recipe.recipe_id):
		GameLogger.error("crafting", "duplicate recipe", {"recipe_id": recipe.recipe_id, "operation": "catalog_add"})
		return ERR_ALREADY_EXISTS
	_recipes[recipe.recipe_id] = recipe
	return OK


## Null for an unknown recipe.
func get_recipe(recipe_id: String) -> RecipeDefinition:
	return _recipes.get(recipe_id, null)


## Every recipe that makes something, in the order of the crafting window.
func all() -> Array[RecipeDefinition]:
	var recipes: Array[RecipeDefinition] = _recipes.values().filter(func(recipe: RecipeDefinition) -> bool: return not recipe.needs_item())
	recipes.sort_custom(func(a: RecipeDefinition, b: RecipeDefinition) -> bool: return a.order < b.order)
	return recipes


## How an item is repaired (F-10), null when it cannot be.
func repair_of(item_id: String) -> RecipeDefinition:
	for recipe: RecipeDefinition in _recipes.values():
		if recipe.repairs.has(item_id):
			return recipe
	return null


## How an item is taken apart (F-18), null when it cannot be.
func dismantle_of(item_id: String) -> RecipeDefinition:
	for recipe: RecipeDefinition in _recipes.values():
		if recipe.dismantles.has(item_id):
			return recipe
	return null


## Names of items no recipe may use because they do not exist, and results
## that do not fit one stack.
func validate_against(items: ItemCatalog) -> PackedStringArray:
	var errors: PackedStringArray = []
	for recipe: RecipeDefinition in _recipes.values():
		for item_id: String in recipe.ingredients.keys() + Array(recipe.any_tool_of) + Array(recipe.dismantles) + (Array(recipe.repairs) if recipe.result_id.is_empty() else [recipe.result_id]):
			if items.get_definition(item_id) == null:
				errors.append("recipe %s: unknown item '%s'" % [recipe.recipe_id, item_id])
		var result: ItemDefinition = items.get_definition(recipe.result_id)
		if result != null and recipe.result_quantity > result.max_stack:
			errors.append("recipe %s: %d %s do not fit one stack" % [recipe.recipe_id, recipe.result_quantity, recipe.result_id])
	return errors


static func load_directory(directory: String = DEFAULT_DIRECTORY) -> RecipeCatalog:
	var catalog: RecipeCatalog = RecipeCatalog.new()
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("crafting", "recipe directory missing", {"path": directory, "operation": "catalog_load"})
		return catalog
	for file_name: String in dir.get_files():
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var recipe: RecipeDefinition = ResourceLoader.load(directory.path_join(resource_name)) as RecipeDefinition
		if recipe == null:
			GameLogger.error("crafting", "not a recipe", {"path": resource_name, "operation": "catalog_load"})
			continue
		catalog.add(recipe)
	return catalog
