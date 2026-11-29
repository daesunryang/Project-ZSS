class_name CharacterCapsuleLook
extends RefCounted
## Appearance selection for the fallback capsule (docs/09 §14.24). The
## capsule shows the top colour, height and radius roles. StyleAActor uses
## the remaining appearance slots for the skinned model. Pure: no nodes.

const KEY_RADIUS: String = "radius"
const KEY_HEIGHT: String = "height"
const KEY_COLOR: String = "color"
## A capsule is at least as high as it is wide.
const MIN_HEIGHT_PER_RADIUS: float = 2.0


## {"radius": float, "height": float, "color": Color} for `selection`
## ({slot_id: option_id}). Slots or options this client does not know are
## ignored: the base size and `fallback_color` are used for them.
static func build(catalog: AppearanceCatalog, selection: Dictionary, base_radius: float, base_height: float, fallback_color: Color) -> Dictionary:
	var radius: float = base_radius
	var height: float = base_height
	var color: Color = fallback_color
	var color_option: AppearanceOption = _chosen(catalog, selection, AppearanceSlot.ROLE_CAPSULE_COLOR)
	if color_option != null:
		color = color_option.color
	var height_option: AppearanceOption = _chosen(catalog, selection, AppearanceSlot.ROLE_CAPSULE_HEIGHT)
	if height_option != null:
		height = base_height * height_option.scale
	var radius_option: AppearanceOption = _chosen(catalog, selection, AppearanceSlot.ROLE_CAPSULE_RADIUS)
	if radius_option != null:
		radius = base_radius * radius_option.scale
	height = maxf(height, radius * MIN_HEIGHT_PER_RADIUS)
	return {KEY_RADIUS: radius, KEY_HEIGHT: height, KEY_COLOR: color}


## Stable client-only selection for cosmetic slots absent from the appearance catalog.
static func cosmetic_index(entity_id: String, slot: String, option_count: int) -> int:
	return ("%s|%s" % [slot, entity_id]).sha256_text().left(8).hex_to_int() % option_count


## The option `selection` holds for the slot with `role`, or null.
static func _chosen(catalog: AppearanceCatalog, selection: Dictionary, role: String) -> AppearanceOption:
	var slot: AppearanceSlot = catalog.slot_with_role(role)
	if slot == null:
		return null
	var option_id: Variant = selection.get(slot.slot_id, null)
	if typeof(option_id) != TYPE_STRING:
		return null
	return slot.get_option(option_id as String)
