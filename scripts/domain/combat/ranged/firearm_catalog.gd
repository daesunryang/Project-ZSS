class_name FirearmCatalog
extends RefCounted
## Read-only lookup of FirearmDefinition resources by firearm id, which is
## the id of the gun's item (same pattern as MeleeWeaponCatalog).

const DEFAULT_DIRECTORY: String = "res://resources/definitions/firearms"

var _definitions: Dictionary[String, FirearmDefinition] = {}


## Adds a definition. Fails on invalid data or a duplicate id.
func add(definition: FirearmDefinition) -> Error:
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		GameLogger.error("firearms", "invalid firearm definition", {"firearm_id": definition.firearm_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	if _definitions.has(definition.firearm_id):
		GameLogger.error("firearms", "duplicate firearm definition", {"firearm_id": definition.firearm_id, "operation": "catalog_add"})
		return ERR_ALREADY_EXISTS
	_definitions[definition.firearm_id] = definition
	return OK


func has(firearm_id: String) -> bool:
	return _definitions.has(firearm_id)


## The firearm an item of `definition_id` is, or null.
func get_definition(firearm_id: String) -> FirearmDefinition:
	return _definitions.get(firearm_id, null)


func size() -> int:
	return _definitions.size()


## All firearm ids, sorted.
func firearm_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_definitions.keys())
	ids.sort()
	return ids


## Checks the catalog against the data it refers to: the gun and its
## ammunition are items, a gun does not stack (each carries its own rounds
## and wear), a melee weapon is not a gun, and the noise system accepts the
## shot. `noise_profile` is FirearmSettings.noise_frequency_profile.
func validate_against(items: ItemCatalog, noise: NoiseSettings, melee: MeleeWeaponCatalog, noise_profile: String) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not _definitions.is_empty() and not noise.is_valid_profile(noise_profile):
		errors.append("firearm noise_frequency_profile %s is unknown" % noise_profile)
	for firearm_id: String in firearm_ids():
		var firearm: FirearmDefinition = _definitions[firearm_id]
		var item: ItemDefinition = items.get_definition(firearm_id)
		if item == null:
			errors.append("firearm %s has no item definition" % firearm_id)
		elif item.max_stack != 1:
			errors.append("firearm %s item must not stack (max_stack 1)" % firearm_id)
		if not items.has(firearm.ammo_item_id):
			errors.append("firearm %s refers to unknown ammunition %s" % [firearm_id, firearm.ammo_item_id])
		if melee != null and melee.for_item(firearm_id) != null:
			errors.append("firearm %s item also grants a melee weapon" % firearm_id)
		if firearm.noise_loudness > noise.max_loudness:
			errors.append("firearm %s noise_loudness exceeds noise max_loudness" % firearm_id)
	return errors


## Loads every FirearmDefinition `.tres` in `directory`.
static func load_directory(directory: String = DEFAULT_DIRECTORY) -> FirearmCatalog:
	var catalog: FirearmCatalog = FirearmCatalog.new()
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("firearms", "firearm definition directory missing", {"path": directory, "operation": "catalog_load"})
		return catalog
	var file_names: PackedStringArray = dir.get_files()
	file_names.sort()
	for file_name: String in file_names:
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var definition: FirearmDefinition = ResourceLoader.load(directory.path_join(resource_name)) as FirearmDefinition
		if definition == null:
			GameLogger.error("firearms", "not a firearm definition", {"path": resource_name, "operation": "catalog_load"})
			continue
		catalog.add(definition)
	return catalog
