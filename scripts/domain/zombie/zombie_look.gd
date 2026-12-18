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
## Optional, player zombies only, always together (C plan step 5, user
## decision 2026-12-18 "그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야"):
## KEY_DETAIL is the complete integer SurvivorLook document the survivor
## showed at death (worn items included); KEY_WEAR the SurvivorGrooming
## document it showed ({} = clean). A photograph: never an item, a name,
## an id, a stat or a wound.
const KEY_DETAIL: String = "detail"
const KEY_WEAR: String = "wear"


## Freeze this generation's appearance and the result of the clothing draw.
## `detail` / `wear` (player zombies only) are kept when they are a valid
## pair, otherwise the zombie has the 13-slot look alone (logged).
static func inherited(appearance: Dictionary, entity_id: String, job: String, origin: String = "", detail: Dictionary = {}, wear: Dictionary = {}) -> Dictionary:
	if appearance.is_empty():
		return {}
	var look: Dictionary = {"appearance": appearance.duplicate(), "outfit": PersonOutfit.pick(entity_id, job)}
	if ORIGINS.has(origin):
		look[KEY_ORIGIN] = origin
	if origin == ORIGIN_PLAYER and not detail.is_empty():
		var pair: Dictionary = {KEY_DETAIL: detail.duplicate(true), KEY_WEAR: wear.duplicate(true)}
		if valid_detail(pair, look["appearance"]):
			look.merge(pair)
		else:
			GameLogger.warning("zombie", "invalid detailed look at death, using the 13-slot look", {"entity_id": entity_id, "operation": "inherit_look"})
	return look


## True when `look` has a detailed survivor look.
static func has_detail(look: Dictionary) -> bool:
	return look.has(KEY_DETAIL)


## Strict check of {KEY_DETAIL, KEY_WEAR} (the wire and a spawn): the
## complete SurvivorLook document with integer sliders, a valid wear
## document, no beard growth on a woman, the 13-slot sex (when named) equal
## to the detailed one.
static func valid_detail(look: Dictionary, appearance: Dictionary) -> bool:
	var detail: Variant = look.get(KEY_DETAIL, null)
	var wear: Variant = look.get(KEY_WEAR, null)
	if typeof(detail) != TYPE_DICTIONARY or not SurvivorGrooming.is_valid(wear):
		return false
	var checked: ActionResult = SurvivorLook.check_document(detail)
	if not checked.ok or not _same_integer_document(detail as Dictionary, checked.event["look"] as Dictionary):
		return false
	return _wear_fits(detail as Dictionary, wear as Dictionary, appearance)


## `given` is exactly `complete` (every key, the same types: a slider stored
## as a float is refused).
static func _same_integer_document(given: Dictionary, complete: Dictionary) -> bool:
	if given.size() != complete.size():
		return false
	for part: String in [SurvivorLook.KEY_BASE, SurvivorLook.KEY_OUTFIT]:
		var entries: Dictionary = given[part]
		var expected: Dictionary = complete[part]
		if entries.size() != expected.size():
			return false
		for key: String in expected:
			if typeof(entries.get(key)) != typeof(expected[key]) or entries[key] != expected[key]:
				return false
	return true


static func _wear_fits(detail: Dictionary, wear: Dictionary, appearance: Dictionary) -> bool:
	var sex: String = detail[SurvivorLook.KEY_SEX]
	if appearance.has("sex") and appearance["sex"] != sex:
		return false
	return sex != "female" or int(wear.get(SurvivorGrooming.KEY_BEARD, 0)) == 0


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
	if look.has(KEY_DETAIL) != look.has(KEY_WEAR):
		return false
	var expected_size: int = 2 + (1 if look.has(KEY_ORIGIN) else 0) + (2 if look.has(KEY_DETAIL) else 0)
	if look.size() != expected_size or typeof(look.get("appearance")) != TYPE_DICTIONARY or typeof(look.get("outfit")) != TYPE_DICTIONARY:
		return false
	if look.has(KEY_ORIGIN) and (typeof(look[KEY_ORIGIN]) != TYPE_STRING or not ORIGINS.has(look[KEY_ORIGIN])):
		return false
	if look.has(KEY_DETAIL) and (look.get(KEY_ORIGIN, "") != ORIGIN_PLAYER or not valid_detail(look, look["appearance"])):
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
	var saved_detail: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY and ((raw as Dictionary).has(KEY_DETAIL) or (raw as Dictionary).has(KEY_WEAR)):
		saved_detail = {KEY_DETAIL: (raw as Dictionary).get(KEY_DETAIL), KEY_WEAR: (raw as Dictionary).get(KEY_WEAR)}
		raw = (raw as Dictionary).duplicate()
		(raw as Dictionary).erase(KEY_DETAIL)
		(raw as Dictionary).erase(KEY_WEAR)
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
	if not saved_detail.is_empty():
		look.merge(_restored_detail(saved_detail, look, zombie_id))
	return look


## The saved detailed look read back through JSON (whole floats become
## ints). A bad detail drops both keys, a bad wear only itself ({} =
## clean); the 13-slot look stays either way.
static func _restored_detail(saved: Dictionary, look: Dictionary, zombie_id: String) -> Dictionary:
	var checked: ActionResult = SurvivorLook.check_document(saved[KEY_DETAIL])
	if look.get(KEY_ORIGIN, "") != ORIGIN_PLAYER or not checked.ok:
		GameLogger.warning("zombie", "invalid saved detailed look dropped", {"entity_id": zombie_id, "operation": "restore_look"})
		return {}
	var pair: Dictionary = {KEY_DETAIL: checked.event["look"], KEY_WEAR: _whole_numbers(saved[KEY_WEAR])}
	if not _wear_fits(pair[KEY_DETAIL], {}, look["appearance"]):
		GameLogger.warning("zombie", "saved detailed look disagrees with the 13 slots, dropped", {"entity_id": zombie_id, "operation": "restore_look"})
		return {}
	if not SurvivorGrooming.is_valid(pair[KEY_WEAR]) or not _wear_fits(pair[KEY_DETAIL], pair[KEY_WEAR], look["appearance"]):
		GameLogger.warning("zombie", "invalid saved wear dropped", {"entity_id": zombie_id, "operation": "restore_look"})
		pair[KEY_WEAR] = {}
	return pair


## A copy with every whole float (JSON) as an int; other values unchanged.
static func _whole_numbers(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			var number: float = value
			return int(number) if is_finite(number) and number == floorf(number) and absf(number) < 1e9 else value
		TYPE_ARRAY:
			var items: Array = []
			for item: Variant in (value as Array):
				items.append(_whole_numbers(item))
			return items
		TYPE_DICTIONARY:
			var entries: Dictionary = {}
			for key: Variant in (value as Dictionary):
				entries[key] = _whole_numbers((value as Dictionary)[key])
			return entries
	return value
