class_name ZombieLook
extends RefCounted
## Public cosmetics only. An empty dictionary means a generic zombie.
const MAX_SLOTS: int = 16
const MAX_ID_LENGTH: int = 16
const OUTFIT_KEYS: PackedStringArray = ["top", "bottom", "shoes", "hat"]
## Optional. Clients draw the living reference height of this kind of person.
const KEY_ORIGIN: String = "origin"
const ORIGIN_PLAYER: String = "player"
const ORIGIN_NPC: String = "npc"
const ORIGINS: PackedStringArray = [ORIGIN_PLAYER, ORIGIN_NPC]


## Freeze this generation's appearance and the result of the clothing draw.
static func inherited(appearance: Dictionary, entity_id: String, job: String, origin: String = "") -> Dictionary:
	if appearance.is_empty():
		return {}
	var look: Dictionary = {"appearance": appearance.duplicate(), "outfit": PersonOutfit.pick(entity_id, job)}
	if ORIGINS.has(origin):
		look[KEY_ORIGIN] = origin
	return look


## Isolated from gameplay RNG. All clients use the catalog's stable slot order.
static func generic_for(zombie_id: String, catalog: AppearanceCatalog) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = PersonOutfit.cosmetic_seed(zombie_id, "appearance")
	return inherited(catalog.random_selection(rng), zombie_id, "")


## Bound the shape before iterating. Old saves may have retired slots or options.
static func valid_shape(raw: Variant) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var look: Dictionary = raw
	if look.size() != (3 if look.has(KEY_ORIGIN) else 2) or typeof(look.get("appearance")) != TYPE_DICTIONARY or typeof(look.get("outfit")) != TYPE_DICTIONARY:
		return false
	if look.has(KEY_ORIGIN) and (typeof(look[KEY_ORIGIN]) != TYPE_STRING or not ORIGINS.has(look[KEY_ORIGIN])):
		return false
	for key: Variant in look:
		if typeof(key) != TYPE_STRING:
			return false
	var appearance: Dictionary = look["appearance"]
	var outfit: Dictionary = look["outfit"]
	if appearance.is_empty() or appearance.size() > MAX_SLOTS or outfit.size() != OUTFIT_KEYS.size():
		return false
	for key: Variant in appearance:
		if not _valid_id(key) or not _valid_id(appearance[key]):
			return false
	for key: Variant in outfit:
		if typeof(key) != TYPE_STRING or not OUTFIT_KEYS.has(key) or typeof(outfit[key]) != TYPE_STRING:
			return false
		if (outfit[key] as String).length() > MAX_ID_LENGTH:
			return false
	return (
		(PersonOutfit.CASUAL_TOPS.has(outfit["top"]) or PersonOutfit.JOB_OUTFITS.has(outfit["top"]))
		and PersonOutfit.BOTTOMS.has(outfit["bottom"])
		and PersonOutfit.SHOES.has(outfit["shoes"])
		and PersonOutfit.HATS.has(outfit["hat"])
	)


static func _valid_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and not (value as String).is_empty() and (value as String).length() <= MAX_ID_LENGTH


## Bad cosmetics never invalidate the rest of a zombie or its cell.
static func restore(raw: Variant, zombie_id: String, catalog: AppearanceCatalog) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).is_empty():
		return {}
	if not valid_shape(raw):
		GameLogger.warning("zombie", "invalid saved look, using generic zombie", {"entity_id": zombie_id, "operation": "restore_look"})
		return {}
	if catalog == null:
		catalog = AppearanceCatalog.load_directory()
	var appearance: Dictionary = catalog.restore_selection(raw["appearance"])
	if AppearanceCatalog.has_disallowed_beard(appearance):
		appearance["beard"] = AppearanceCatalog.NO_BEARD
	var look: Dictionary = {"appearance": appearance, "outfit": (raw["outfit"] as Dictionary).duplicate()}
	if (raw as Dictionary).has(KEY_ORIGIN):
		look[KEY_ORIGIN] = raw[KEY_ORIGIN]
	return look
