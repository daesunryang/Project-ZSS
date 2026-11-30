class_name TraitCatalog
extends RefCounted
## Read-only lookup of TraitDefinition resources by trait_id (the trait
## counterpart of NpcCatalog). An empty catalog is valid: no trait can be
## chosen then.

const DEFAULT_DIRECTORY: String = "res://resources/definitions/traits"

var _definitions: Dictionary[String, TraitDefinition] = {}


## Adds a definition. Fails on invalid or duplicate ids.
func add(definition: TraitDefinition) -> Error:
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		GameLogger.error("traits", "invalid trait definition", {"trait_id": definition.trait_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	if _definitions.has(definition.trait_id):
		GameLogger.error("traits", "duplicate trait definition", {"trait_id": definition.trait_id, "operation": "catalog_add"})
		return ERR_ALREADY_EXISTS
	_definitions[definition.trait_id] = definition
	return OK


func has(trait_id: String) -> bool:
	return _definitions.has(trait_id)


func get_definition(trait_id: String) -> TraitDefinition:
	return _definitions.get(trait_id, null)


func size() -> int:
	return _definitions.size()


## Trait ids, sorted.
func trait_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_definitions.keys())
	ids.sort()
	return ids


## The definitions of one kind in display order: cheapest first (for bad
## traits: the one that gives least first), then by id.
func definitions_of_kind(kind: String) -> Array[TraitDefinition]:
	var result: Array[TraitDefinition] = []
	for trait_id: String in trait_ids():
		if _definitions[trait_id].kind == kind:
			result.append(_definitions[trait_id])
	result.sort_custom(_display_before)
	return result


## True when the two traits cannot be chosen together.
func conflicts(trait_id: String, other_id: String) -> bool:
	var definition: TraitDefinition = _definitions.get(trait_id, null)
	var other: TraitDefinition = _definitions.get(other_id, null)
	if definition == null or other == null:
		return false
	return definition.excludes.has(other_id) or other.excludes.has(trait_id)


## Errors between the definitions: every excluded id exists and the pair is
## listed on both sides. (Each definition itself was validated when added.)
func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for trait_id: String in trait_ids():
		for other_id: String in _definitions[trait_id].excludes:
			var other: TraitDefinition = _definitions.get(other_id, null)
			if other == null:
				errors.append("trait %s: excludes unknown trait '%s'" % [trait_id, other_id])
			elif not other.excludes.has(trait_id):
				errors.append("trait %s excludes %s, but %s does not exclude %s" % [trait_id, other_id, other_id, trait_id])
	return errors


## Product of a multiplier key, or sum of an additive key, over the traits
## of one character (unknown ids are skipped). The key's neutral value when
## no trait carries it.
func combined_effect(character_traits: PackedStringArray, key: String) -> float:
	var multiplier: bool = TraitEffect.is_multiplier(key)
	var value: float = TraitEffect.neutral_value(key)
	for trait_id: String in character_traits:
		var definition: TraitDefinition = _definitions.get(trait_id, null)
		if definition == null or not definition.effects.has(key):
			continue
		if multiplier:
			value *= definition.effect(key)
		else:
			value += definition.effect(key)
	return value


## Product of the experience multipliers of one skill over the traits.
func skill_xp_multiplier(character_traits: PackedStringArray, skill_id: String) -> float:
	var value: float = TraitEffect.NO_MULTIPLIER
	for trait_id: String in character_traits:
		var definition: TraitDefinition = _definitions.get(trait_id, null)
		if definition != null and definition.skill_xp_multipliers.has(skill_id):
			value *= float(definition.skill_xp_multipliers[skill_id])
	return value


## {skill id: level} a character with these traits starts at: the highest
## start level any of its traits gives for a skill.
func skill_start_levels(character_traits: PackedStringArray) -> Dictionary[String, int]:
	var levels: Dictionary[String, int] = {}
	for trait_id: String in character_traits:
		var definition: TraitDefinition = _definitions.get(trait_id, null)
		if definition == null:
			continue
		for skill_id: Variant in definition.skill_start_levels:
			levels[str(skill_id)] = maxi(int(levels.get(str(skill_id), 0)), int(definition.skill_start_levels[skill_id]))
	return levels


## Loads every TraitDefinition `.tres` in `directory`.
static func load_directory(directory: String = DEFAULT_DIRECTORY) -> TraitCatalog:
	var catalog: TraitCatalog = TraitCatalog.new()
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("traits", "trait definition directory missing", {"path": directory, "operation": "catalog_load"})
		return catalog
	var file_names: PackedStringArray = dir.get_files()
	file_names.sort()
	for file_name: String in file_names:
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var definition: TraitDefinition = ResourceLoader.load(directory.path_join(resource_name)) as TraitDefinition
		if definition == null:
			GameLogger.error("traits", "not a trait definition", {"path": resource_name, "operation": "catalog_load"})
			continue
		catalog.add(definition)
	return catalog


static func _display_before(a: TraitDefinition, b: TraitDefinition) -> bool:
	if absi(a.point_cost) != absi(b.point_cost):
		return absi(a.point_cost) < absi(b.point_cost)
	return a.trait_id < b.trait_id
