class_name CropDefinition
extends Resource
## One thing that grows in a garden bed (F-7, docs/09 §15.5.2): the item it is
## planted with, how long it grows and what it gives. Static data; every number
## is PROVISIONAL (docs/15 §63).

@export var crop_id: String = ""
@export var display_name: String = ""
## The item that is planted, one of it. May be the crop itself (a potato).
@export var seed_id: String = ""
## Calendar seconds of wet soil from planting to ripe.
@export_range(1, 100000000) var grow_sec: int = 86400
@export var produce_id: String = ""
@export_range(1, 1000) var produce_quantity: int = 1
## Seeds that come back with the harvest.
@export_range(0, 1000) var seeds_min: int = 1
@export_range(0, 1000) var seeds_max: int = 2


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for id: String in [crop_id, seed_id, produce_id]:
		if not ItemInstance.is_valid_definition_id(id):
			errors.append("crop '%s': '%s' must be snake_case" % [crop_id, id])
	if display_name.is_empty():
		errors.append("%s: needs a name" % crop_id)
	if grow_sec < 1 or produce_quantity < 1:
		errors.append("%s: grow_sec and produce_quantity must be >= 1" % crop_id)
	if seeds_min < 0 or seeds_max < seeds_min:
		errors.append("%s: needs 0 <= seeds_min <= seeds_max" % crop_id)
	return errors
