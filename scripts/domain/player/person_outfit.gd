class_name PersonOutfit
extends RefCounted
## Shared by living people and the server when it preserves their clothes.

const CASUAL_TOPS: PackedStringArray = ["jacket", "tee", "hoodie", "vest"]
const BOTTOMS: PackedStringArray = ["pants", "shorts", "skirt"]
const SHOES: PackedStringArray = ["boots", "sneakers", "work_shoes"]
const HATS: PackedStringArray = ["", "", "", "cap", "beanie"]
const JOB_OUTFITS: Dictionary[String, PackedStringArray] = {
	"scrubs": ["scrubs", "pants", "work_shoes", ""],
	"coveralls": ["coveralls", "pants", "boots", ""],
	"security": ["security", "pants", "boots", "cap"],
	"apron": ["apron", "pants", "boots", ""],
}


## Stable, independent draw for each cosmetic slot (CharacterCapsuleLook).
static func cosmetic_seed(entity_id: String, slot: String) -> int:
	return ("%s|%s" % [slot, entity_id]).sha256_text().left(8).hex_to_int()


## A uniform overrides every casual slot, including an empty hat.
static func pick(entity_id: String, job_outfit: String) -> Dictionary[String, String]:
	var uniform: PackedStringArray = JOB_OUTFITS.get(job_outfit, PackedStringArray())
	if not uniform.is_empty():
		return {"top": uniform[0], "bottom": uniform[1], "shoes": uniform[2], "hat": uniform[3]}
	return {
		"top": CASUAL_TOPS[cosmetic_seed(entity_id, "top") % CASUAL_TOPS.size()],
		"bottom": BOTTOMS[cosmetic_seed(entity_id, "bottom") % BOTTOMS.size()],
		"shoes": SHOES[cosmetic_seed(entity_id, "shoes") % SHOES.size()],
		"hat": HATS[cosmetic_seed(entity_id, "hat") % HATS.size()],
	}


## Use the same role and background priority before and after death.
static func job_for(matched: NpcDefinition) -> String:
	if matched == null:
		return ""
	var tags: PackedStringArray = matched.background_tags
	if tags.has("nurse") or matched.job_role == "medical":
		return "scrubs"
	if tags.has("mechanic") or matched.job_role in ["maintenance", "construction", "cleaning"]:
		return "coveralls"
	if tags.has("security_guard") or matched.job_role == "guard":
		return "security"
	if tags.has("gardener") or matched.job_role in ["farming", "cooking", "animal_care"]:
		return "apron"
	return ""
