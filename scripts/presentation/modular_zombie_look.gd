class_name ModularZombieLook
extends RefCounted
## Presentation rules for the shared person rig. Keep the palette and atlas
## names available in exports without loading loose JSON (tested against it).

const PREFIX: String = "res://assets/models/realpilot/people/person_modular_zombie_"
const EYE_PATH: String = PREFIX + "eye_albedo.jpg"
const PATTERNS: PackedStringArray = ["a", "b", "c"]
const ATLASES: Dictionary[String, String] = {
	"skin": "skin", "skin_aged": "skin", "skin_light": "skin",
	"jacket": "jacket", "jacket_light": "jacket", "pants": "pants", "shoes": "shoes",
}
const SKIN_TONES: Dictionary[String, Color] = {
	"tone_1": Color(0.809965, 0.803845, 0.785859),
	"tone_2": Color(0.785968, 0.779826, 0.755812),
	"tone_3": Color(0.747454, 0.740454, 0.712106),
	"tone_4": Color(0.695366, 0.684054, 0.653990),
	"tone_5": Color(0.623041, 0.619495, 0.582523),
	"tone_6": Color(0.521280, 0.516876, 0.485096),
	"tone_7": Color(0.411987, 0.411895, 0.388739),
	"tone_8": Color(0.302190, 0.315034, 0.301360),
}
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
const RGB_WEIGHT: float = 0.22
const LUMA_WEIGHT: float = 0.61
const SKIN_OFFSET := Vector3(0.117, 0.154, 0.155)
const CLIPS: Dictionary[StringName, StringName] = {
	&"idle": &"zombie_idle", &"walk": &"zombie_walk", &"run": &"zombie_run",
	&"attack": &"zombie_attack", &"bite": &"zombie_bite", &"hit": &"zombie_hit",
	&"die": &"zombie_die", &"lie": &"zombie_lie", &"crawl": &"zombie_crawl",
	&"rise": &"zombie_rise",
}
const ATTACK_CONTACT_SEC: float = 11.0 / 30.0


## Stable per zombie, independent of inherited clothes and gameplay RNG.
static func pattern_for(zombie_id: String) -> String:
	return PATTERNS[PersonOutfit.cosmetic_seed(zombie_id, "wound") % PATTERNS.size()]


## The art table and its extension rule are both in sRGB.
static func skin_for(tone: String, original: Color) -> Color:
	if SKIN_TONES.has(tone):
		return SKIN_TONES[tone]
	var rgb := Vector3(original.r, original.g, original.b)
	var result := RGB_WEIGHT * rgb + Vector3.ONE * (LUMA_WEIGHT * rgb.dot(LUMA)) + SKIN_OFFSET
	return Color(result.x, result.y, result.z)


## Preserve all living-person clothing, hair and eyebrow rules.
static func colors_for(catalog: AppearanceCatalog, selection: Dictionary, outfit: Dictionary) -> Dictionary[String, Color]:
	var colors := ModularPersonLook.colors_for(catalog, selection, outfit)
	colors["skin_tone"] = skin_for(selection.get("skin_tone", ""), colors.get("skin_tone", Color.WHITE))
	return colors


## Only skin receives a tangent-space detail normal.
static func detail_path(material_name: String, pattern: String, normal: bool = false) -> String:
	var atlas: String = ATLASES.get(material_name, "")
	if atlas.is_empty() or (normal and atlas != "skin"):
		return ""
	return PREFIX + pattern + "_" + atlas + ("_normal.jpg" if normal else "_albedo.png")


## A stationary prone pose has no separate zombie clip.
static func clip_for(role: StringName) -> StringName:
	return CLIPS.get(&"lie" if role == &"prone" else role, &"")


static func attack_role(wound_type: String) -> StringName:
	return &"bite" if wound_type == Wound.type_name(Wound.Type.BITE) else &"attack"
