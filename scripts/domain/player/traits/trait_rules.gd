class_name TraitRules
extends RefCounted
## The rules of choosing traits (notes/skills-traits.md §5): TraitSettings
## plus the TraitCatalog. Pure: no nodes, no world. ServerWorld (through
## CharacterRules) uses it to decide a creation request; the creation
## screen uses the same object so it never offers what the server refuses.
##
## Points: remaining = start_points - sum of point_cost of the chosen
## traits. A good trait costs points, a bad one gives points; a selection is
## allowed while remaining >= 0.

const REASON_BAD_TYPE: String = "bad_type"
const REASON_TOO_MANY: String = "trait_too_many"
const REASON_UNKNOWN: String = "trait_unknown"
const REASON_DUPLICATE: String = "trait_duplicate"
const REASON_CONFLICT: String = "trait_conflict"
const REASON_POINTS_NEGATIVE: String = "trait_points_negative"
const REASONS: PackedStringArray = [REASON_TOO_MANY, REASON_UNKNOWN, REASON_DUPLICATE, REASON_CONFLICT, REASON_POINTS_NEGATIVE]
## Key of the checked list in a success event.
const KEY_TRAITS: String = "traits"

var settings: TraitSettings
var catalog: TraitCatalog


func _init(trait_settings: TraitSettings = null, trait_catalog: TraitCatalog = null) -> void:
	settings = trait_settings if trait_settings != null else TraitSettings.new()
	catalog = trait_catalog if trait_catalog != null else TraitCatalog.new()


## Most traits a selection may have.
func max_traits() -> int:
	return mini(settings.max_traits, TraitSettings.HARD_MAX_TRAITS)


## Points left after choosing `chosen` (unknown ids count as 0).
func remaining_points(chosen: PackedStringArray) -> int:
	var remaining: int = settings.start_points
	for trait_id: String in chosen:
		var definition: TraitDefinition = catalog.get_definition(trait_id)
		if definition != null:
			remaining -= definition.point_cost
	return remaining


## The first trait of `chosen` that cannot go together with `trait_id`
## ("" = none).
func conflicting_trait(trait_id: String, chosen: PackedStringArray) -> String:
	for other_id: String in chosen:
		if other_id != trait_id and catalog.conflicts(trait_id, other_id):
			return other_id
	return ""


## Checks an untrusted trait list (the argument of a creation request).
## Order: type (an Array or PackedStringArray of Strings), size, every id
## known, no id twice, no conflicting pair, points. Success event:
##   {"traits": PackedStringArray, sorted by id}
func check_selection(raw: Variant) -> ActionResult:
	if typeof(raw) != TYPE_ARRAY and typeof(raw) != TYPE_PACKED_STRING_ARRAY:
		return ActionResult.failure(REASON_BAD_TYPE)
	var chosen: PackedStringArray = []
	for value: Variant in raw:
		if typeof(value) != TYPE_STRING:
			return ActionResult.failure(REASON_BAD_TYPE)
		chosen.append(value as String)
	if chosen.size() > max_traits():
		return ActionResult.failure(REASON_TOO_MANY)
	var seen: Dictionary[String, bool] = {}
	for trait_id: String in chosen:
		if not catalog.has(trait_id):
			return ActionResult.failure(REASON_UNKNOWN)
		if seen.has(trait_id):
			return ActionResult.failure(REASON_DUPLICATE)
		seen[trait_id] = true
	for trait_id: String in chosen:
		if not conflicting_trait(trait_id, chosen).is_empty():
			return ActionResult.failure(REASON_CONFLICT)
	if remaining_points(chosen) < 0:
		return ActionResult.failure(REASON_POINTS_NEGATIVE)
	chosen.sort()
	return ActionResult.success({KEY_TRAITS: chosen})


## A loaded list brought in line with today's trait data: unknown ids and
## repeats are dropped, the rest is sorted. Points and conflicts are not
## judged again: a character keeps what it was created with even if the
## costs changed since.
func restore_selection(saved: PackedStringArray) -> PackedStringArray:
	var kept: PackedStringArray = []
	for trait_id: String in saved:
		if catalog.has(trait_id) and not kept.has(trait_id):
			kept.append(trait_id)
	kept.sort()
	return kept
