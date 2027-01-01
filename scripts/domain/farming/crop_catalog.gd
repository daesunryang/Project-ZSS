class_name CropCatalog
extends RefCounted
## Read-only lookup of CropDefinition resources (same pattern as
## RecipeCatalog).

const DEFAULT_DIRECTORY: String = "res://resources/definitions/crops"

var _crops: Dictionary[String, CropDefinition] = {}


func add(crop: CropDefinition) -> Error:
	var errors: PackedStringArray = crop.validate()
	if not errors.is_empty():
		GameLogger.error("farming", "invalid crop", {"crop_id": crop.crop_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	if _crops.has(crop.crop_id) or of_seed(crop.seed_id) != null:
		GameLogger.error("farming", "duplicate crop or seed", {"crop_id": crop.crop_id, "operation": "catalog_add"})
		return ERR_ALREADY_EXISTS
	_crops[crop.crop_id] = crop
	return OK


## Null for an unknown crop.
func get_crop(crop_id: String) -> CropDefinition:
	return _crops.get(crop_id, null)


## What grows out of an item, null when nothing does.
func of_seed(item_id: String) -> CropDefinition:
	for crop: CropDefinition in _crops.values():
		if crop.seed_id == item_id:
			return crop
	return null


func all() -> Array[CropDefinition]:
	return _crops.values()


## Names of seeds and produce that do not exist as items.
func validate_against(items: ItemCatalog) -> PackedStringArray:
	var errors: PackedStringArray = []
	for crop: CropDefinition in _crops.values():
		for item_id: String in [crop.seed_id, crop.produce_id]:
			if items.get_definition(item_id) == null:
				errors.append("crop %s: unknown item '%s'" % [crop.crop_id, item_id])
	return errors


static func load_directory(directory: String = DEFAULT_DIRECTORY) -> CropCatalog:
	var catalog: CropCatalog = CropCatalog.new()
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("farming", "crop directory missing", {"path": directory, "operation": "catalog_load"})
		return catalog
	for file_name: String in dir.get_files():
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var crop: CropDefinition = ResourceLoader.load(directory.path_join(resource_name)) as CropDefinition
		if crop == null:
			GameLogger.error("farming", "not a crop", {"path": resource_name, "operation": "catalog_load"})
			continue
		catalog.add(crop)
	return catalog
