class_name AttachmentDefinition
extends Resource
## Static definition of one gun attachment (F-26, docs/09 §14.31). Files live in
## `res://resources/definitions/attachments/*.tres`, loaded by FirearmCatalog,
## which also applies them to a gun (fitted). Ids, slots and kinds are a
## contract with the art (notes/f17-firearms.md); the numbers are PROVISIONAL
## (docs/15 F17-027).

const ATTACHMENT_ID_PREFIX: String = "att_"

## Stable id; also the ItemDefinition id (`att_*`).
@export var attachment_id: String = ""
## FirearmDefinition.SLOT_NAMES entry it goes into. One attachment per slot.
@export var slot: String = ""
## FirearmDefinition.KIND_NAMES entries of the guns it fits.
@export var fits: PackedStringArray = []
## What it multiplies on the gun.
@export_range(0.01, 10.0) var range_share: float = 1.0
@export_range(0.01, 10.0) var spread_share: float = 1.0
@export_range(0.01, 10.0) var recoil_share: float = 1.0
@export_range(0.01, 10.0) var noise_share: float = 1.0
@export_range(0.01, 10.0) var magazine_share: float = 1.0
@export_range(0.01, 10.0) var reload_share: float = 1.0
## How much nearer the target looks through it (1 = no scope).
@export_range(1.0, 20.0) var zoom: float = 1.0
## Real seconds to put it on or take it off.
@export_range(0.0, 60.0) var fit_sec: float = 2.0
## How often it is found; the `attachments_*` loot tables weigh by it.
@export var rarity: MeleeWeaponDefinition.Rarity = MeleeWeaponDefinition.Rarity.COMMON


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_valid_definition_id(attachment_id) or not attachment_id.begins_with(ATTACHMENT_ID_PREFIX):
		errors.append("attachment_id '%s' must be a snake_case id starting with %s" % [attachment_id, ATTACHMENT_ID_PREFIX])
	if not FirearmDefinition.SLOT_NAMES.has(slot):
		errors.append("attachment %s has an unknown slot '%s'" % [attachment_id, slot])
	if fits.is_empty():
		errors.append("attachment %s fits no kind of gun" % attachment_id)
	for kind_name: String in fits:
		if not FirearmDefinition.KIND_NAMES.has(kind_name):
			errors.append("attachment %s fits an unknown kind '%s'" % [attachment_id, kind_name])
	for share: float in [range_share, spread_share, recoil_share, noise_share, magazine_share, reload_share]:
		if not is_finite(share) or share <= 0.0:
			errors.append("attachment %s shares must be > 0" % attachment_id)
	if not is_finite(zoom) or zoom < 1.0 or not is_finite(fit_sec) or fit_sec < 0.0:
		errors.append("attachment %s needs zoom >= 1 and fit_sec >= 0" % attachment_id)
	if rarity < 0 or rarity >= MeleeWeaponDefinition.RARITY_NAMES.size():
		errors.append("attachment %s has an unknown rarity" % attachment_id)
	return errors


## Changes the numbers of `gun` (a copy: FirearmCatalog.fitted).
func apply_to(gun: FirearmDefinition) -> void:
	gun.range_m *= range_share
	gun.full_damage_m *= range_share
	gun.spread_deg *= spread_share
	gun.recoil *= recoil_share
	gun.noise_loudness *= noise_share
	gun.magazine_size = ceili(gun.magazine_size * magazine_share - 0.001)
	gun.reload_sec *= reload_share


## Loot weight in an `attachments_*` loot table (the melee rarity weights).
func loot_weight() -> float:
	return MeleeWeaponDefinition.RARITY_LOOT_WEIGHTS[rarity]
