class_name SurvivorLook
extends RefCounted
## The detailed survivor look (C plan stage 3A, notes/survivor-parts.md):
## the values and rules shared by the creation screen, the stage 2 review
## window and, from stage 3B, the server. Pure data: no nodes, no models.
## It sits next to the 13-slot AppearanceCatalog and does not replace it yet:
## saves, RPCs and the protocol still carry the 13 slots (docs/15 §41).
##
## Two forms:
##   document  what a save or a request holds:
##             {"sex": String,
##              "base": {slider key: int hundredths, feature key: option id},
##              "outfit": {slot key: option id}}
##             Sliders are integers (-100..100 or 0..100) so the look reads
##             back exactly through JSON (AGENTS.md §12, float precision).
##   values    what SurvivorParts.apply() takes: a flat Dictionary
##             {slider key: float in [-1, 1], choice key: option id}.
## "base" is who the character is (face, body, hair). "outfit" is what the
## character wears. Choosing an outfit option here grants no item: ownership
## is checked when items are connected (stage 3B and later).

const KEY_SEX: String = "sex"
const KEY_BASE: String = "base"
const KEY_OUTFIT: String = "outfit"
const SEXES: PackedStringArray = ["male", "female"]
const DEFAULT_SEX: String = "male"
## Slider resolution: the review window moves in steps of 0.01.
const SLIDER_STEPS: int = 100

## Sliders, in the review window's order. Value: the lowest allowed value
## (the highest is always 1.0). Middle 0 is the scanned model.
const SLIDERS: Dictionary[String, float] = {
	"face_width": -1.0, "face_length": -1.0, "cheek": -1.0, "jaw": -1.0, "chin": -1.0,
	"eye_size": -1.0, "eye_spacing": -1.0, "eye_tilt": -1.0, "eye_height": -1.0,
	"nose_width": -1.0, "nose_height": -1.0, "nose_depth": -1.0, "mouth_width": -1.0,
	"lip_size": -1.0, "skin": -1.0, "age": 0.0, "freckles": 0.0,
	"height": -1.0, "frame": -1.0, "fat": 0.0, "muscle": 0.0, "shoulders": -1.0,
	"arms": -1.0, "legs": -1.0, "waist": -1.0, "hips": -1.0,
}
## Choices that belong to the body. The first option is the default
## (the one SurvivorParts shows when the key is missing).
const FEATURES: Dictionary = {
	"hair": ["original", "crop", "long"],
	"hair_color": ["original", "brown", "blond", "gray"],
	"brow": ["original", "straight", "arched"],
	"brow_color": ["original", "brown", "gray"],
	"beard": ["none", "stubble", "mustache", "full"],
	"beard_color": ["original", "brown", "gray"],
}
## Choices of clothing and accessories. The first option is the default.
const OUTFIT: Dictionary = {
	"outer": ["original", "none"],
	"top": ["tee", "hoodie", "base"],
	"top_color": ["original", "olive", "blue", "red", "black"],
	"bottom": ["original", "shorts", "base"],
	"bottom_color": ["original", "olive", "blue", "black"],
	"shoes": ["original", "sneakers"],
	"hat": ["none", "cap", "beanie", "trail"],
	"glasses": ["none", "round", "square", "sun", "goggles"],
	"mask": ["none", "cloth"],
	"ears": ["none", "stud"],
	"neck": ["none", "scarf", "chain"],
	"bag": ["none", "pack", "sling", "hip"],
	"gloves": ["none", "work", "half"],
	"wrist": ["none", "watch", "band"],
}
## The scanned jacket is worn over the tee only.
const JACKET: String = "original"
const JACKET_TOP: String = "tee"
const NO_BEARD: String = "none"

const REASON_BAD_TYPE: String = "bad_type"
const REASON_TOO_LARGE: String = "look_too_large"
const REASON_UNKNOWN_KEY: String = "unknown_look_key"
const REASON_UNKNOWN_SEX: String = "unknown_sex"
const REASON_UNKNOWN_OPTION: String = "unknown_look_option"
const REASON_OUT_OF_RANGE: String = "look_value_out_of_range"
const REASON_BEARD_NOT_ALLOWED: String = "beard_not_allowed"
const REASON_JACKET_NEEDS_TEE: String = "jacket_needs_tee"


## Every slider and choice of the review window.
static func keys() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray(SLIDERS.keys())
	result.append_array(PackedStringArray(FEATURES.keys()))
	result.append_array(PackedStringArray(OUTFIT.keys()))
	return result


## The options of a choice key, or an empty array for a slider / unknown key.
static func options_of(key: String) -> PackedStringArray:
	if FEATURES.has(key):
		return PackedStringArray(FEATURES[key])
	if OUTFIT.has(key):
		return PackedStringArray(OUTFIT[key])
	return PackedStringArray()


## One entry of the values form (the review window's live edit).
static func is_valid_value(key: String, value: Variant) -> bool:
	if SLIDERS.has(key):
		return _slider_steps(key, value, false) != null
	return typeof(value) == TYPE_STRING and options_of(key).has(value as String)


## The look of a character that never chose: every value at its default.
static func default_document(sex: String = DEFAULT_SEX) -> Dictionary:
	var base: Dictionary = {}
	for key: String in SLIDERS:
		base[key] = 0
	for key: String in FEATURES:
		base[key] = FEATURES[key][0]
	var outfit: Dictionary = {}
	for key: String in OUTFIT:
		outfit[key] = OUTFIT[key][0]
	return {KEY_SEX: sex, KEY_BASE: base, KEY_OUTFIT: outfit}


## Checks an untrusted document (a request or a stored look). Success event:
##   {"look": complete document} (a missing key has its default, docs/15
##   P2-162; sliders as int). Failure reasons: bad_type, look_too_large,
##   unknown_look_key, unknown_sex, unknown_look_option,
##   look_value_out_of_range, beard_not_allowed, jacket_needs_tee.
## `raw` is not changed.
static func check_document(raw: Variant) -> ActionResult:
	if typeof(raw) != TYPE_DICTIONARY:
		return ActionResult.failure(REASON_BAD_TYPE)
	var given: Dictionary = raw
	if given.size() > 3:
		return ActionResult.failure(REASON_TOO_LARGE)
	for key: Variant in given:
		if typeof(key) != TYPE_STRING:
			return ActionResult.failure(REASON_BAD_TYPE)
		if not ((key as String) in [KEY_SEX, KEY_BASE, KEY_OUTFIT]):
			return ActionResult.failure(REASON_UNKNOWN_KEY)
	var sex: Variant = given.get(KEY_SEX, DEFAULT_SEX)
	if typeof(sex) != TYPE_STRING:
		return ActionResult.failure(REASON_BAD_TYPE)
	if not SEXES.has(sex as String):
		return ActionResult.failure(REASON_UNKNOWN_SEX)
	var look: Dictionary = default_document(sex as String)
	for part: String in [KEY_BASE, KEY_OUTFIT]:
		var entries: Variant = given.get(part, {})
		if typeof(entries) != TYPE_DICTIONARY:
			return ActionResult.failure(REASON_BAD_TYPE)
		var target: Dictionary = look[part]
		if (entries as Dictionary).size() > target.size():
			return ActionResult.failure(REASON_TOO_LARGE)
		for key: Variant in (entries as Dictionary):
			var value: Variant = (entries as Dictionary)[key]
			if typeof(key) != TYPE_STRING:
				return ActionResult.failure(REASON_BAD_TYPE)
			if not target.has(key as String):
				return ActionResult.failure(REASON_UNKNOWN_KEY)
			if SLIDERS.has(key as String):
				var steps: Variant = _slider_steps(key as String, value, true)
				if steps == null:
					return ActionResult.failure(REASON_BAD_TYPE if not _is_number(value) else REASON_OUT_OF_RANGE)
				target[key as String] = steps
			else:
				if typeof(value) != TYPE_STRING:
					return ActionResult.failure(REASON_BAD_TYPE)
				if not options_of(key as String).has(value as String):
					return ActionResult.failure(REASON_UNKNOWN_OPTION)
				target[key as String] = value as String
	var combination: String = _combination_error(look)
	if not combination.is_empty():
		return ActionResult.failure(combination)
	return ActionResult.success({"look": look})


## Converts the review window's values (sparse, floats) to a checked
## document. Same failures as check_document(), plus unknown_look_key for a
## key that is neither a slider nor a choice. Sliders round to 0.01.
static func from_values(sex: String, values: Dictionary) -> ActionResult:
	var base: Dictionary = {}
	var outfit: Dictionary = {}
	for key: Variant in values:
		if typeof(key) != TYPE_STRING:
			return ActionResult.failure(REASON_BAD_TYPE)
		var value: Variant = values[key]
		if SLIDERS.has(key as String):
			var steps: Variant = _slider_steps(key as String, value, false)
			if steps == null:
				return ActionResult.failure(REASON_BAD_TYPE if not _is_number(value) else REASON_OUT_OF_RANGE)
			base[key] = steps
		elif FEATURES.has(key as String):
			base[key] = value
		elif OUTFIT.has(key as String):
			outfit[key] = value
		else:
			return ActionResult.failure(REASON_UNKNOWN_KEY)
	return check_document({KEY_SEX: sex, KEY_BASE: base, KEY_OUTFIT: outfit})


## The complete values form of a checked document (sex not included: the
## caller picks the model with it).
static func to_values(document: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	var base: Dictionary = document[KEY_BASE]
	for key: String in SLIDERS:
		values[key] = float(base[key]) / SLIDER_STEPS
	for key: String in FEATURES:
		values[key] = base[key]
	var outfit: Dictionary = document[KEY_OUTFIT]
	for key: String in OUTFIT:
		values[key] = outfit[key]
	return values


static func _combination_error(look: Dictionary) -> String:
	var outfit: Dictionary = look[KEY_OUTFIT]
	if outfit["outer"] == JACKET and outfit["top"] != JACKET_TOP:
		return REASON_JACKET_NEEDS_TEE
	# A beard kept under a mask stays valid (the mask only hides it).
	if look[KEY_SEX] == "female" and look[KEY_BASE]["beard"] != NO_BEARD:
		return REASON_BEARD_NOT_ALLOWED
	return ""


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


## Integer hundredths of a slider value, or null when it is not a finite
## number inside the slider's range. `stored` reads hundredths (a document;
## a JSON-loaded float must be whole), otherwise a float in [-1, 1].
static func _slider_steps(key: String, value: Variant, stored: bool) -> Variant:
	if not _is_number(value):
		return null
	var number: float = float(value)
	if not is_finite(number):
		return null
	var lowest: int = roundi(SLIDERS[key] * SLIDER_STEPS)
	if stored:
		# Range first: int() of a huge float is undefined.
		if number != floorf(number) or number < lowest or number > SLIDER_STEPS:
			return null
		return int(number)
	if number < SLIDERS[key] or number > 1.0:
		return null
	return roundi(number * SLIDER_STEPS)
