class_name FirearmCatalog
extends RefCounted
## Read-only lookup of FirearmDefinition resources by firearm id, which is
## the id of the gun's item (same pattern as MeleeWeaponCatalog), and of the
## AttachmentDefinition resources that go on them (F-26).

const DEFAULT_DIRECTORY: String = "res://resources/definitions/firearms"
const ATTACHMENT_DIRECTORY: String = "res://resources/definitions/attachments"

var _definitions: Dictionary[String, FirearmDefinition] = {}
var _attachments: Dictionary[String, AttachmentDefinition] = {}
## "gun id|attachment ids" -> the gun with them on it.
var _fitted: Dictionary[String, FirearmDefinition] = {}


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


func add_attachment(attachment: AttachmentDefinition) -> Error:
	var errors: PackedStringArray = attachment.validate()
	if not errors.is_empty() or _attachments.has(attachment.attachment_id):
		GameLogger.error("firearms", "invalid or duplicate attachment definition", {"attachment_id": attachment.attachment_id, "errors": "; ".join(errors), "operation": "catalog_add"})
		return ERR_INVALID_DATA
	_attachments[attachment.attachment_id] = attachment
	return OK


## The attachment an item of `attachment_id` is, or null.
func get_attachment(attachment_id: String) -> AttachmentDefinition:
	return _attachments.get(attachment_id, null)


## All attachment ids, sorted.
func attachment_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_attachments.keys())
	ids.sort()
	return ids


func can_fit(firearm_id: String, attachment_id: String) -> bool:
	var firearm: FirearmDefinition = get_definition(firearm_id)
	var attachment: AttachmentDefinition = get_attachment(attachment_id)
	return firearm != null and attachment != null and firearm.slots.has(attachment.slot) and attachment.fits.has(firearm.kind_name())


## The attachment of `attachments` in `slot`, "" when it is free.
func attachment_in(attachments: PackedStringArray, slot: String) -> String:
	for attachment_id: String in attachments:
		if _attachments.has(attachment_id) and _attachments[attachment_id].slot == slot:
			return attachment_id
	return ""


## The gun with `attachments` on it: its definition with their effects. The one
## place where they count, for the server's rules and the client's picture.
## Unknown ids do nothing. Null for an unknown gun. Not to be changed.
func fitted(firearm_id: String, attachments: PackedStringArray) -> FirearmDefinition:
	var bare: FirearmDefinition = get_definition(firearm_id)
	if bare == null or attachments.is_empty():
		return bare
	var key: String = firearm_id + "|" + ",".join(attachments)
	if not _fitted.has(key):
		var gun: FirearmDefinition = bare.duplicate() as FirearmDefinition
		for attachment_id: String in attachments:
			if _attachments.has(attachment_id):
				_attachments[attachment_id].apply_to(gun)
		_fitted[key] = gun
	return _fitted[key]


## How much nearer the target looks through what is on a gun (1: no scope).
func zoom_of(attachments: PackedStringArray) -> float:
	var zoom: float = 1.0
	for attachment_id: String in attachments:
		if _attachments.has(attachment_id):
			zoom = maxf(zoom, _attachments[attachment_id].zoom)
	return zoom


func is_suppressed(attachments: PackedStringArray) -> bool:
	for attachment_id: String in attachments:
		if _attachments.has(attachment_id) and _attachments[attachment_id].noise_share < 1.0:
			return true
	return false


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
	for attachment_id: String in attachment_ids():
		if not items.has(attachment_id):
			errors.append("attachment %s has no item definition" % attachment_id)
	return errors


## Loads every FirearmDefinition and AttachmentDefinition `.tres`.
static func load_directory(directory: String = DEFAULT_DIRECTORY, attachment_directory: String = ATTACHMENT_DIRECTORY) -> FirearmCatalog:
	var catalog: FirearmCatalog = FirearmCatalog.new()
	for definition: Resource in _load_all(directory):
		if definition is FirearmDefinition:
			catalog.add(definition as FirearmDefinition)
	for definition: Resource in _load_all(attachment_directory):
		if definition is AttachmentDefinition:
			catalog.add_attachment(definition as AttachmentDefinition)
	return catalog


static func _load_all(directory: String) -> Array[Resource]:
	var loaded: Array[Resource] = []
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		GameLogger.error("firearms", "definition directory missing", {"path": directory, "operation": "catalog_load"})
		return loaded
	var file_names: PackedStringArray = dir.get_files()
	file_names.sort()
	for file_name: String in file_names:
		# Exported builds list remapped resources with a ".remap" suffix.
		var resource_name: String = file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var definition: Resource = ResourceLoader.load(directory.path_join(resource_name))
		if not (definition is FirearmDefinition or definition is AttachmentDefinition):
			GameLogger.error("firearms", "not a firearm or attachment definition", {"path": resource_name, "operation": "catalog_load"})
			continue
		loaded.append(definition)
	return loaded
