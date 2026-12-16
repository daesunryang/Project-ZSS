class_name ModularPersonLook
extends RefCounted
## Pure appearance rules. Part ids include the sex suffix used by the GLB.

const OUTFIT_ALIASES: Dictionary[String, String] = {
	"vest": "tee", "scrubs": "tee", "apron": "tee",
	"coveralls": "jacket", "security": "jacket",
	"skirt": "shorts", "work_shoes": "boots", "cap": "", "beanie": "",
}
## Both sexes have identical coverage. Tested against person_modular_cover.json
## so exported clients need no loose JSON file.
const COVERS: Dictionary[String, Array] = {
	"top_jacket": ["forearm", "torso", "waist"],
	"top_hoodie": ["forearm", "torso", "waist"],
	"top_tee": ["torso", "waist"],
	"bottom_pants": ["ankle", "shin", "thigh", "waist"],
	"bottom_shorts": ["thigh", "waist"],
	"shoes_boots": ["ankle", "foot"],
	"shoes_sneakers": ["ankle", "foot"],
}
const BODY_REGIONS: PackedStringArray = ["ankle", "collar", "foot", "forearm", "shin", "thigh", "torso", "waist"]
const SHAPE_KEYS: PackedStringArray = [
	"face_round", "face_long", "face_square", "age_middle", "age_old",
	"body_thin", "body_heavy", "body_muscle",
]
const BODY_SHAPES: Dictionary[String, Dictionary] = {
	"slim": {"body_thin": 1.0},
	"lean": {"body_thin": 0.5},
	"average": {},
	"athletic": {"body_muscle": 1.0},
	"sturdy": {"body_heavy": 0.5, "body_muscle": 0.5},
	"heavy": {"body_heavy": 1.0},
}
const DARK_UNIFORM_TINT: Color = Color("68788c")
const DARK_UNIFORM_THRESHOLD: float = 0.25
const DARK_UNIFORM_BLEND: float = 0.48
const DEAD_DARKEN: float = 0.35
const BROW_TINT: Color = Color("826451")
const BROW_BLEND: float = 0.23
## Light hair makes brows vanish on aged skin, so brows darken with hair luminance.
const BROW_DARKEN: float = 0.45
## Beards share the brow atlas but read darker than hair under the chin.
const BEARD_LIGHTEN: float = 0.25


## A partial selection before the first character row uses the catalog defaults.
static func parts_for(selection: Dictionary, outfit: Dictionary) -> PackedStringArray:
	var female: bool = selection.get("sex") == "female"
	var suffix: String = "__f" if female else "__m"
	var head: String = "body_headaged" if selection.get("age") == "old" else "body_head"
	var parts: PackedStringArray = [
		head + suffix, "hair_" + str(selection.get("hair_style", "short")) + suffix,
		"brow_" + str(selection.get("brow_style", "base")) + suffix,
	]
	var beard: String = selection.get("beard", AppearanceCatalog.NO_BEARD)
	if not female and beard != AppearanceCatalog.NO_BEARD:
		parts.append("beard_" + beard + suffix)
	if selection.get("glasses") == "glasses":
		parts.append("acc_glasses" + suffix)
	var covered: Dictionary[String, bool] = {}
	for slot: String in outfit:
		var id: String = outfit[slot]
		var garment: String = slot + "_" + str(OUTFIT_ALIASES.get(id, id))
		if not COVERS.has(garment):
			continue
		parts.append(garment + suffix)
		for region: String in COVERS[garment]:
			covered[region] = true
	for region: String in BODY_REGIONS:
		if not covered.has(region):
			parts.append("body_" + region + suffix)
	return parts


## Missing weights are zero, including when an existing part changes shape.
static func shapes_for(selection: Dictionary) -> Dictionary:
	var weights: Dictionary = BODY_SHAPES.get(selection.get("body_type", "average"), {}).duplicate()
	var face: String = selection.get("face_shape", "base")
	var age: String = selection.get("age", "young")
	if face != "base":
		weights["face_" + face] = 1.0
	if age != "young":
		weights["age_" + age] = 1.0
	return weights


## The original outfit determines the security uniform contrast in both sets.
static func colors_for(catalog: AppearanceCatalog, selection: Dictionary, outfit: Dictionary) -> Dictionary[String, Color]:
	var colors: Dictionary[String, Color] = {}
	for slot_id: String in ["skin_tone", "hair_color", "top_color", "bottom_color"]:
		var slot: AppearanceSlot = catalog.get_slot(slot_id)
		if slot == null:
			continue
		var option: AppearanceOption = slot.get_option(str(selection.get(slot_id, "")))
		if option == null:
			option = slot.get_option(slot.default_option_id)
		if option != null:
			colors[slot_id] = option.color
	if outfit.get("top") == "security" and colors.has("top_color") and colors["top_color"].v < DARK_UNIFORM_THRESHOLD:
		colors["top_color"] = colors["top_color"].lerp(DARK_UNIFORM_TINT, DARK_UNIFORM_BLEND)
	return colors


## Thin brow strands fall below the default 0.5 cutoff at mip levels and vanish.
const BROW_ALPHA_SCISSOR: float = 0.3


static func apply_cutout(material: BaseMaterial3D, name_key: String) -> void:
	if name_key == "brow":
		material.alpha_scissor_threshold = BROW_ALPHA_SCISSOR


## Beard parts use the brow material but follow the hair colour.
static func material_key(part_name: String, material_name: String) -> String:
	return "beard" if material_name == "brow" and part_name.begins_with("beard_") else material_name


## A surface starts from the shared source colour on every application.
static func surface_color(material_name: String, base: Color, colors: Dictionary[String, Color], alpha: float, dead: bool) -> Color:
	var result: Color = _tint(material_name, base, colors)
	if dead:
		result = result.darkened(DEAD_DARKEN)
	result.a *= alpha
	return result


static func _tint(material_name: String, base: Color, colors: Dictionary[String, Color]) -> Color:
	match material_name:
		"skin", "skin_aged", "skin_light":
			return colors.get("skin_tone", base).lightened(0.08 if material_name == "skin_light" and colors.has("skin_tone") else 0.0)
		"jacket", "jacket_light":
			return colors.get("top_color", base).lightened(0.13 if material_name == "jacket_light" and colors.has("top_color") else 0.0)
		"pants":
			return colors.get("bottom_color", base)
		"hair":
			return colors.get("hair_color", base)
		"brow":
			if colors.has("hair_color"):
				var hair: Color = colors["hair_color"]
				return hair.lerp(BROW_TINT, BROW_BLEND).darkened(BROW_DARKEN * hair.get_luminance())
		"beard":
			if colors.has("hair_color"):
				return colors["hair_color"].lightened(BEARD_LIGHTEN)
			return base
		"eyelid", "lip_upper", "lip_lower":
			if colors.has("skin_tone"):
				return colors["skin_tone"].lerp(base, 0.40)
	return base
