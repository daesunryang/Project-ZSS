class_name WearableDefinition
extends Resource
## One item a character can wear over its starting outfit (C plan 3E-1,
## docs/09 §14.24 "추가 착용"). Files live in
## `res://resources/definitions/wearables/*.tres` and are loaded by
## WearableCatalog, the same way melee weapons name the item that grants
## them. Wearing gives nothing but the look: no bonus, no weight, no
## capacity (user, 2026-12-16: "시작 복장은 기본으로 보관하고, 추가로 획득한
## 옷만 아이템으로 교체").

## Outfit keys an item may take (SurvivorLook.OUTFIT without the colours).
const SLOTS: PackedStringArray = ["outer", "top", "bottom", "shoes", "hat", "glasses", "mask", "ears", "neck", "bag", "gloves", "wrist"]
## Options that are no garment: wearing nothing, or the bare base layer.
const NOT_WORN_OPTIONS: PackedStringArray = ["none", "base"]
const ID_PATTERN: String = "^[a-z][a-z0-9_]*$"

## ItemDefinition id of the item that is worn.
@export var item_definition_id: String = ""
## SurvivorLook outfit key the item fills (one of SLOTS).
@export var slot: String = ""
## SurvivorLook option the slot shows while the item is worn.
@export var option: String = ""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if RegEx.create_from_string(ID_PATTERN).search(item_definition_id) == null:
		errors.append("item_definition_id '%s' must be snake_case" % item_definition_id)
	if not SLOTS.has(slot):
		errors.append("slot '%s' is not a wearable outfit key" % slot)
	elif not SurvivorLook.options_of(slot).has(option) or NOT_WORN_OPTIONS.has(option):
		errors.append("option '%s' is not a garment of slot %s" % [option, slot])
	return errors
