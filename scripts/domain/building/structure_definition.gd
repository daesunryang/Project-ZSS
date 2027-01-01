class_name StructureDefinition
extends Resource
## Static definition of a grid structure (docs/04 §2, docs/00 ADR-005,
## ADR-024). Instances (StructureInstance) reference it by `definition_id`
## only; Resources are never stored in saves. One `.tres` per definition in
## `res://resources/definitions/structures/`, loaded by StructureCatalog.
##
## Where a piece sits on the building grid (StructureGrid):
##   TILE  it fills one grid tile (a floor). One tile piece per tile.
##   EDGE  it stands on one side of a tile (a wall, a door). The side is
##         chosen by the rotation of the placed piece; one edge piece per
##         edge, whichever of the two tiles it was placed from.
##   FURNITURE  it stands on a tile, also on a floor somebody laid there (a
##         storage box, a workbench). One per tile, not where a fire burns
##         (shares_tile_with). A bed takes the next tile as well (two_tiles).
## A door is an edge piece: it takes the same slot a wall would take
## (docs/04 §2 "문/창문: 벽 슬롯"), not a slot inside a wall. PROVISIONAL
## (docs/15 P3-092, P3-093).

enum Placement { TILE, EDGE, FURNITURE }

## Save / log names, indexed by Placement.
const PLACEMENT_NAMES: PackedStringArray = ["tile", "edge", "furniture"]
## Bounds of `build_costs`: kinds of items one piece may need, and units of
## one kind. They bound a structure row on the wire (ClientStructureState).
const MAX_COST_KINDS: int = 8
const MAX_COST_QUANTITY: int = 10000
const FULL_PERCENT: int = 100
## A piece mended from nothing costs this share of building it. PROVISIONAL
## (docs/15 §61).
const REPAIR_COST_SHARE: float = 0.5

@export var definition_id: String = ""
@export var display_name: String = ""
## What a piece players build is for, one line of the build menu (BuildWindow).
@export var description: String = ""
@export_enum("tile", "edge", "furniture") var placement: int = Placement.TILE
## False for a piece only the map places (busan-phase0: the blocked door
## and the furniture pile of the Busan map): it is not among the pieces a
## player builds, and the server refuses a player's request to place it
## (BuildingService.try_place, not_player_buildable).
@export var player_buildable: bool = true
## True when the standing piece stops the server-side movement of players
## and zombies (a door: only while it is closed). Edge pieces only: the
## collision looks at tile edges, not at tiles.
@export var blocks_movement: bool = false
## True when a piece that blocks movement stops bodies only: sight, shots,
## blasts and blows pass through or over it (a window, a fence; F-12).
@export var see_through: bool = false
## True when players can open and close the piece (edge pieces only).
@export var is_door: bool = false
## Furniture that fills the tile in front of its own as well (a bed;
## StructureGrid.slots_of).
@export var two_tiles: bool = false
## A bed: how many times faster fatigue falls for who sleeps in it. 0 = nobody
## lies down on this piece. PROVISIONAL (docs/15 §60).
@export_range(0.0, 10.0) var rest_recovery: float = 0.0
## Optional placeholder mesh size in metres. Vector3.ZERO uses the standard
## tile / edge dimensions from ClientPresentationSettings. This keeps
## furniture-like tile pieces data-driven without changing network rows.
@export var visual_size_m: Vector3 = Vector3.ZERO
## ContainerDefinition created when this piece completes. Empty means the
## structure never becomes a container.
@export var container_definition_id: String = ""
## Health of the completed piece: what zombies break down (docs/09 §15.4.2).
@export_range(1.0, 1000000.0) var max_health: float = 100.0
## What building one piece costs (docs/04 §5: a blueprint defines the
## material requirement): item definition id -> quantity. Recorded on the
## placed piece (StructureInstance.inventory_costs); players deliver these
## materials to the blueprint (P3-5, BuildingService.try_deliver). {} = a
## piece that needs no materials.
@export var build_costs: Dictionary[String, int] = {}
## Work one piece takes from nothing to completed: seconds (action time,
## docs/00 ADR-006) of ONE worker whose handling multiplier is 1. More
## workers and a lower multiplier scale it (BuildingService). PROVISIONAL
## (docs/15 P3-126).
@export_range(0.1, 100000.0) var build_work_sec: float = 5.0
## Refund rule (docs/04 §5: part of the structure definition): the share of
## the DELIVERED materials, in whole percent, that comes back as world items
## when the unfinished piece is cancelled / when the completed piece is
## demolished. Each kind is rounded down, so a refund never exceeds what was
## delivered; the rest is gone. PROVISIONAL (docs/15 P3-133, P3-134).
@export_range(0, 100) var cancel_refund_percent: int = 100
@export_range(0, 100) var demolish_refund_percent: int = 50
## A piece that burns once it stands (a campfire; docs/09 §15.5.1): the item
## it burns ("" = it does not burn), how many units it holds at most, and how
## long one unit burns, seconds of calendar time. The units still burning
## decide how large the fire is, and raw food is cooked at it
## (ItemDefinition.cooked_item_id). PROVISIONAL (docs/15 §52).
@export var fuel_item_id: String = ""
@export_range(0, 1000) var fuel_capacity: int = 0
@export_range(1, 10000000) var fuel_unit_sec: int = 3600
## Recipes that need a bench are made at this piece once it stands
## (RecipeDefinition.needs_bench, F-12).
@export var is_workbench: bool = false
## Something is planted in this piece once it stands (a garden bed; F-7,
## docs/09 §15.5.2).
@export var grows_crops: bool = false
## How many waters this piece holds, 0 = none. A bed: how many may be poured on
## it, one lasts water_unit_sec of calendar time. Any other piece collects rain
## for players to take: one more water every water_unit_sec. PROVISIONAL
## (docs/15 §63).
@export_range(0, 1000) var water_capacity: int = 0
@export_range(1, 10000000) var water_unit_sec: int = 86400


func is_edge() -> bool:
	return placement == Placement.EDGE


func is_bed() -> bool:
	return rest_recovery > 0.0


## A garden bed or a rain barrel (FarmRules).
func holds_water() -> bool:
	return water_capacity > 0


func burns() -> bool:
	return not fuel_item_id.is_empty()


## Whether both can stand on one tile: furniture on a floor, but not a fire
## under or on anything.
func shares_tile_with(other: StructureDefinition) -> bool:
	return is_edge() or other.is_edge() or (placement != other.placement and not burns() and not other.burns())


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_valid_definition_id(definition_id):
		errors.append("definition_id '%s' must be snake_case" % definition_id)
	if placement < 0 or placement >= PLACEMENT_NAMES.size():
		errors.append("%s: unknown placement" % definition_id)
	if blocks_movement and placement != Placement.EDGE:
		errors.append("%s: only edge pieces can block movement" % definition_id)
	if see_through and not blocks_movement:
		errors.append("%s: only a piece that blocks movement can be see_through" % definition_id)
	if (two_tiles or rest_recovery != 0.0) and placement != Placement.FURNITURE:
		errors.append("%s: only furniture can take two tiles or be slept in" % definition_id)
	if not is_finite(rest_recovery) or rest_recovery < 0.0:
		errors.append("%s: rest_recovery must be >= 0" % definition_id)
	if is_door and placement != Placement.EDGE:
		errors.append("%s: a door must be an edge piece" % definition_id)
	if not visual_size_m.is_finite() or visual_size_m.x < 0.0 or visual_size_m.y < 0.0 or visual_size_m.z < 0.0 or (visual_size_m != Vector3.ZERO and (visual_size_m.x <= 0.0 or visual_size_m.y <= 0.0 or visual_size_m.z <= 0.0)):
		errors.append("%s: visual_size_m must be zero or positive on every axis" % definition_id)
	if not container_definition_id.is_empty() and not ItemInstance.is_valid_definition_id(container_definition_id):
		errors.append("%s: container_definition_id must be snake_case or empty" % definition_id)
	if not is_finite(max_health) or max_health <= 0.0:
		errors.append("%s: max_health must be > 0" % definition_id)
	if build_costs.size() > MAX_COST_KINDS:
		errors.append("%s: build_costs names more than %d kinds of items" % [definition_id, MAX_COST_KINDS])
	for item_id: String in build_costs:
		if not ItemInstance.is_valid_definition_id(item_id) or build_costs[item_id] < 1 or build_costs[item_id] > MAX_COST_QUANTITY:
			errors.append("%s: build_costs must map item definition ids to quantities 1..%d" % [definition_id, MAX_COST_QUANTITY])
			break
	if not is_finite(build_work_sec) or build_work_sec <= 0.0:
		errors.append("%s: build_work_sec must be > 0" % definition_id)
	for percent: int in [cancel_refund_percent, demolish_refund_percent]:
		if percent < 0 or percent > FULL_PERCENT:
			errors.append("%s: refund percents must be 0..%d" % [definition_id, FULL_PERCENT])
			break
	if burns() and not ItemInstance.is_valid_definition_id(fuel_item_id):
		errors.append("%s: fuel_item_id must be snake_case or empty" % definition_id)
	if burns() != (fuel_capacity > 0) or fuel_unit_sec < 1:
		errors.append("%s: a piece that burns, and only such a piece, needs fuel_capacity > 0; fuel_unit_sec must be >= 1" % definition_id)
	if water_capacity < 0 or water_unit_sec < 1 or (grows_crops and not holds_water()):
		errors.append("%s: water_capacity must be >= 0 (> 0 where crops grow) and water_unit_sec >= 1" % definition_id)
	if holds_water() and placement != Placement.FURNITURE:
		errors.append("%s: only furniture holds water" % definition_id)
	return errors


## What mending a piece that lost `share` (0..1) of its health costs, before the
## construction skill: that share of half the build costs, each kind rounded up.
func repair_costs(share: float) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = {}
	for item_id: String in build_costs:
		# (The slack: a third and two thirds are one whole.)
		costs[item_id] = maxi(ceili(float(build_costs[item_id]) * share * REPAIR_COST_SHARE - 0.0001), 1)
	return costs


## What comes back of `delivered` (item definition id -> units) at `percent`:
## each kind rounded down, kinds that round to nothing left out. Whole-number
## math, so 100 percent is exactly what was delivered and no refund is ever
## larger than it.
static func refund_of(delivered: Dictionary[String, int], percent: int) -> Dictionary[String, int]:
	var refund: Dictionary[String, int] = {}
	var share: int = clampi(percent, 0, FULL_PERCENT)
	for item_id: String in delivered:
		# Whole-number division on purpose: a refund is rounded down.
		var units: int = delivered[item_id] * share / FULL_PERCENT
		if units > 0:
			refund[item_id] = units
	return refund
