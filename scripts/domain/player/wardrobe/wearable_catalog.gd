class_name WearableCatalog
extends RefCounted
## Read-only lookup of WearableDefinition resources by the item that is worn
## (same pattern as MeleeWeaponCatalog.for_item).

const DEFAULT_DIRECTORY: String = "res://resources/definitions/wearables"

## item definition id -> definition
var _definitions: Dictionary[String, WearableDefinition] = {}


## Adds a definition. Fails on invalid data or an item that is already
## wearable.
func add(definition: WearableDefinition) -> Error:
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		GameLogger.error("wardrobe", "invalid wearable definition", {"definition_id": definition.item_definition_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	if _definitions.has(definition.item_definition_id):
		GameLogger.error("wardrobe", "duplicate wearable definition", {"definition_id": definition.item_definition_id, "operation": "catalog_add"})
		return ERR_ALREADY_EXISTS
	_definitions[definition.item_definition_id] = definition
	return OK


## The wearable of an item definition, or null when it is not worn.
func for_item(item_definition_id: String) -> WearableDefinition:
	return _definitions.get(item_definition_id, null)


func size() -> int:
	return _definitions.size()


## Worn item definition ids, sorted.
func item_definition_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_definitions.keys())
	ids.sort()
	return ids


## Every worn item exists in the item catalog and does not stack: one worn
## reference names exactly one carried instance.
func validate_against(items: ItemCatalog) -> PackedStringArray:
	var errors: PackedStringArray = []
	for item_definition_id: String in item_definition_ids():
		var item: ItemDefinition = items.get_definition(item_definition_id)
		if item == null:
			errors.append("wearable refers to unknown item %s" % item_definition_id)
		elif item.max_stack != 1:
			errors.append("wearable item %s must not stack (max_stack 1)" % item_definition_id)
	return errors


## Loads every WearableDefinition `.tres` in `directory`.
static func load_directory(directory: String = DEFAULT_DIRECTORY) -> WearableCatalog:
	var catalog: WearableCatalog = WearableCatalog.new()
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("wardrobe", "wearable definition directory missing", {"path": directory, "operation": "catalog_load"})
		return catalog
	var file_names: PackedStringArray = dir.get_files()
	file_names.sort()
	for file_name: String in file_names:
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var definition: WearableDefinition = ResourceLoader.load(directory.path_join(resource_name)) as WearableDefinition
		if definition == null:
			GameLogger.error("wardrobe", "not a wearable definition", {"path": resource_name, "operation": "catalog_load"})
			continue
		catalog.add(definition)
	return catalog
