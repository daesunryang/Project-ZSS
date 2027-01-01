class_name BuildingService
extends ServerSystem
## Server-authoritative grid structures: floors, walls, doors (P3-4a,
## docs/04 §2-§4, §10, docs/00 ADR-024, docs/09 §15.4) and how they are
## built: blueprint -> materials -> work -> completed (P3-5, docs/04 §3, §5,
## docs/00 ADR-025, docs/09 §15.5). System id "building". No networking here
## (StructureNetModule), no nodes.
##
## What it owns: every structure that is in memory (StructureInstance), the
## occupancy index (which slot of the building grid holds which structure),
## the set of edges that block movement, and who is working on what (not
## saved). The server alone decides: clients send intents (definition, tile,
## rotation; a structure id; a carried item), never a position of their own,
## an owner, an amount of progress or a result.
##
## Public API (every ActionResult failure carries a reason code below):
##   try_place(world, player_id, definition_id, tile, rotation)
##   try_deliver(world, player_id, structure_id, item_instance_id, quantity)
##   try_set_work(world, player_id, structure_id, working)
##   try_cancel(world, player_id, structure_id)
##   try_demolish(world, player_id, structure_id)
##   try_set_door(world, player_id, structure_id, open)
##       requests of a player, checked against the player's server state
##   place_structure(world, definition_id, tile, rotation, placed_by = "")
##   complete_structure(world, structure_id)
##   remove_structure(world, structure_id, refund_percent = 0)
##   set_door_open(world, structure_id, open)
##   stop_work(player_id, reason)
##       the same changes as server rules (no actor, no range)
##   damage_structure(world, structure_id, amount, source_id)
##       a blow against a standing piece (ZombieService)
##   breakable_at(slot), breakable_between(from, to)
##       what zombies can break down there, "" = nothing
##   has_structure, get_structure (read-only), structure_ids,
##   structure_count, structure_id_at(slot), is_edge_blocked(slot),
##   public_row, rows, rows_in_cell, structure_ids_in_cell,
##   work_of(player_id), food_of(player_id), workers_of(structure_id),
##   worker_rows(), worker_count(), awaiting_clearance_count()
##   drain_events() -> Array[Dictionary]      (network read surface)
##
## Placement checks, in this order (the first that fails is the reason; a
## refused request changes nothing):
##   1. the player is in the world              not_online
##   2. the player can act                      player_dead, player_resting
##   3. the definition exists                   unknown_structure_definition
##      and is one a player may build         not_player_buildable
##   4. the rotation is 0..3                    bad_rotation
##   5. the tile is inside the play area        out_of_bounds
##   6. the piece is within placement range of
##      the player's SERVER position            too_far
##   7. the piece's cell is in memory           cell_not_loaded
##   8. its slot is free, and what stands on
##      the same tile leaves it room
##      (StructureDefinition.shares_tile_with) slot_occupied
##   9. no living player or zombie stands in a
##      blocking piece's way                    blocked_by_entity
##  10. the cell holds fewer than the limit     structure_limit
## Coordinates are whole tiles, so a request cannot be off the grid. Two
## requests for one slot are handled one after the other: the first takes
## the slot, the second gets slot_occupied (docs/04 §10).
##
## Construction (P3-5; every rule the docs leave open is PROVISIONAL,
## docs/15 §15.5):
##   - A placement makes a `blueprint`: it takes its slot, blocks nothing,
##     costs nothing yet and has no work done. `inventory_costs` is what it
##     needs: the definition's build_costs when it was placed, lowered by
##     the construction skill level of the player who placed it (F-9, FD-8:
##     SkillService.reduced_costs; each material rounded up, never below
##     1). A piece placed by a server rule pays the full costs.
##     BuildingSettings.instant_completion (off by default; tests and
##     development) makes it `completed` at once instead, with nothing paid.
##   - try_deliver: a player in range puts carried items of a kind the piece
##     still needs into it. Only what is still missing is taken; the units
##     leave the inventory (InventoryService.take_items) and are counted in
##     `delivered_materials`. Checks, in order: not_online, player_dead /
##     player_resting, unknown_structure, structure_not_under_construction,
##     too_far, materials_complete, then the item: item_not_in_inventory
##     (unknown, lying in the world or somebody else's: one reason, so
##     nothing can be probed), bad_quantity, material_not_needed. With
##     `item_instance_id` "" every carried stack of a needed kind is used
##     (no_materials_carried when there is none).
##   - try_set_work(.., true): the player starts working on the piece. Work
##     is done in step(): every tick each worker adds
##     action_delta * handling_multiplier seconds of work (SurvivalService:
##     wounds and fatigue; 1 without a survival system); the workers of one
##     piece simply add up. progress = work / definition.build_work_sec, and
##     it never exceeds material_share() (docs/04 §5). The piece becomes
##     `constructing` with the first bit of work. Checks, in order:
##     not_online, player_dead / player_resting, unknown_structure,
##     structure_not_under_construction, too_far, already_working,
##     blocked_by_entity (the work is done, see below), materials_missing
##     (nothing can be done until more is delivered), too_many_workers. A
##     player works on one piece at a time: starting on another one stops
##     the work on the first ("switched").
##   - A worker stops (event structure_work_stopped with the reason) when it
##     asks to (try_set_work(.., false): "stopped"), is further away than
##     work_range_m (too_far), dies (player_dead), falls asleep
##     (player_resting), leaves the world (not_online), when the materials
##     run out (materials_missing), the work is done (work_finished) or the
##     piece goes away (structure_removed, structure_unloaded).
##   - Building experience (F-9): when the work on a piece reaches progress
##     1, every player still working on it gets building experience once
##     (SkillService.record_structure_built), also when the piece then
##     waits for a clear edge. instant_completion gives none.
##   - Completion: at progress 1 the piece becomes `completed`, gets its
##     full health and starts to block. A blocking piece does not complete
##     while a living player or zombie stands within blocker_clearance_m of
##     its edge: it stays `constructing` at progress 1, nobody has to work
##     again, and it completes by itself once the edge is clear (looked at
##     every completion_retry_interval_sec).
##   - try_cancel removes an UNFINISHED piece, try_demolish a finished one;
##     each refuses the other state (structure_not_under_construction /
##     structure_under_construction), so a client that is one step behind
##     never demolishes what it meant to cancel. Only the player who placed
##     the piece may do either (not_owner). Both return a share of the
##     DELIVERED materials (StructureDefinition.cancel_refund_percent /
##     demolish_refund_percent, each kind rounded down) as new world items at
##     the centre of the piece's home tile (InventoryService.
##     place_world_items); the rest is gone. Nothing is ever returned that
##     was not delivered, so a piece completed by the dev switch or by a
##     server rule returns nothing.
##   - any living player may place, deliver, work and open or close any door.
##   - a piece that burns (StructureDefinition.burns: the campfire; docs/09
##     §15.5.1) is lit when it is completed, with the fuel it was built of.
##     From then on try_deliver puts fuel into it: one unit a request unless
##     a quantity is named, never more than fits (fire_full), and nothing of
##     it is ever refunded. Each unit burns fuel_unit_sec of calendar time;
##     with the last one the fire is out until somebody brings more.
##     try_set_work(.., true) at a burning fire cooks (refusals: fire_out,
##     nothing_to_cook): one unit of raw food after the other, each for its
##     ItemDefinition.cook_sec of action time, becomes its cooked_item_id.
##     The cook stops for the reasons a worker does, when the fire goes out
##     (fire_out) and when nothing raw is left (cooking_finished); a unit
##     that was not done stays raw.
##   - what grows in a garden bed and the water of a rain barrel change with
##     calendar time (FarmRules; docs/09 §15.5.2). Players tend them through
##     FarmingService, which changes the fields of the piece and then calls
##     garden_changed().
##   - only a standing piece (completed or damaged) blocks movement.
##
## Damage and repair (docs/09 §15.4.2): a blow takes health from a standing
## piece, which is then `damaged` and works as before; at 0 it leaves the
## world and nothing of it comes back. try_set_work(.., true) at a damaged
## piece mends it, whoever built it: build_work_sec of work bring back all its
## health, paid for as it grows (StructureDefinition.repair_costs) out of what
## the worker carries. It stops with materials_missing when that runs out.
##
## Movement (ServerSystem.resolve_movement_step): completed walls and
## closed doors stop players and zombies; floors and open doors do not. See
## StructureGrid.resolve_step. With no blocking edge in memory a step is
## returned untouched. A window or a fence (StructureDefinition.see_through)
## stops bodies like a wall, but no line of sight, shot or blow
## (is_line_blocked).
##
## Beds (F-12, docs/09 §15.4.1): who lies down to sleep (on_rest_changed) with
## a free bed in reach and nothing in between is put on it, one sleeper a bed,
## and back beside it when the sleep ends. In it fatigue falls faster
## (StructureDefinition.rest_recovery, PlayerModifier.FATIGUE_RECOVERY). Not
## saved, like the rest itself.
##
## World cells (docs/09 §15.1): every structure in memory is in
## ServerWorld.cell_index (kind "structure") under the cell of its slot
## (StructureGrid.slot_home). A cell's structures leave memory and come
## back unchanged through to_cell_document / restore_cell_document /
## release_cell; no event is recorded for that (StructureNetModule tells the
## clients). Structures are not simulated, so activation changes nothing.
##
## Events (drain_events; JSON-safe; every event has event_type, world_time,
## player_id ("" = a server rule) and cell_id). Structure events also carry
## the public row of the structure (structure_id, definition_id, x, z,
## rotation, state, door_open, health_fraction, progress, delivered,
## required):
##   structure_placed     the structure exists now
##   structure_changed    {cause}: "door" its door was opened or closed;
##                        "materials" {delivered_now: {item id: units}} a
##                        player delivered materials; "progress" work moved
##                        it on (recorded when it became `constructing`,
##                        every BuildingSettings.progress_event_step, when
##                        the last worker stopped and when it is finished but
##                        waits for a clear edge); "completed"; "fuel" one
##                        more unit in a fire is burnt up; "garden" a crop
##                        grew (GROWTH_STEP_PERCENT), water dried up or came,
##                        or a player tended it; "damaged" a blow;
##                        "repaired" it got health back (recorded every
##                        progress_event_step and when the work on it ends)
##   structure_removed    {cause: "cancelled" / "demolished" / "destroyed" (its
##                        health is gone) / "" (server rule), refund: {item id: units},
##                        refund_item_instance_ids} the row is its last state
## Work events carry structure_id and:
##   structure_work_started   {food} the player works on the structure now;
##                            at a fire, `food` is the item it cooks ("" at
##                            any other piece). Recorded again when the cook
##                            goes on with another food
##   structure_work_stopped   {reason} it no longer does
##
## Save: per cell document `systems.building` =
##   {schema_version, structures: [StructureInstance.to_dict()]}
## and world_state.json `systems.building`, the same shape, for structures
## that are not saved with a cell document (a world without a saved cell
## store). A save without either has no structures. Schema 2 (P3-5) added
## construction_progress and delivered_materials to every structure;
## schema 1 documents (P3-4a) are read and upgraded
## (StructureInstance.upgrade_v1_entry). Not saved: events, who is working
## (after a restart or a cell reload nobody works; the progress stays).

const SYSTEM_ID: String = "building"
const SCHEMA_VERSION: int = 2
## Version of this system's part of a cell document.
const CELL_SCHEMA_VERSION: int = 2
## The schema before P3-5 (no construction fields); still read.
const SCHEMA_VERSION_P3_4A: int = 1
const ENTITY_KIND_STRUCTURE: String = StructureInstance.ENTITY_KIND
const KEY_STRUCTURES: String = "structures"
## Keys of what decode_structures() returns.
const DECODED_ERRORS: String = "errors"
const DECODED_STRUCTURES: String = "structures"
const DECODED_KEYS: String = "keys"
const DECODED_SLOTS: String = "slots"
const DECODED_DEFINITIONS: String = "definitions"

const EVENT_PLACED: String = "structure_placed"
const EVENT_CHANGED: String = "structure_changed"
const EVENT_REMOVED: String = "structure_removed"
const EVENT_WORK_STARTED: String = "structure_work_started"
const EVENT_WORK_STOPPED: String = "structure_work_stopped"
const KEY_FOOD: String = "food"
const CAUSE_DOOR: String = "door"
const CAUSE_MATERIALS: String = "materials"
const CAUSE_PROGRESS: String = "progress"
const CAUSE_COMPLETED: String = "completed"
const CAUSE_FUEL: String = "fuel"
const CAUSE_GARDEN: String = "garden"
const CAUSE_DAMAGED: String = "damaged"
const CAUSE_REPAIRED: String = "repaired"
const CAUSE_DESTROYED: String = "destroyed"
const CAUSE_CANCELLED: String = "cancelled"
const CAUSE_DEMOLISHED: String = "demolished"

const REASON_UNKNOWN_DEFINITION: String = "unknown_structure_definition"
## A piece only the map places (StructureDefinition.player_buildable).
const REASON_NOT_PLAYER_BUILDABLE: String = "not_player_buildable"
const REASON_BAD_ROTATION: String = "bad_rotation"
const REASON_OUT_OF_BOUNDS: String = "out_of_bounds"
const REASON_TOO_FAR: String = "too_far"
const REASON_CELL_NOT_LOADED: String = "cell_not_loaded"
const REASON_SLOT_OCCUPIED: String = "slot_occupied"
const REASON_BLOCKED_BY_ENTITY: String = "blocked_by_entity"
## The slot is water, a tree, or an edge of one (F-34: set_static_blockers).
const REASON_TERRAIN: String = "blocked_by_terrain"
const REASON_LIMIT: String = "structure_limit"
const REASON_ID_FAILED: String = "structure_id_failed"
const REASON_UNKNOWN_STRUCTURE: String = "unknown_structure"
const REASON_NOT_OWNER: String = "not_owner"
const REASON_NOT_A_DOOR: String = "not_a_door"
const REASON_NOT_USABLE: String = "structure_not_usable"
const REASON_DOOR_ALREADY_IN_STATE: String = "door_already_in_state"
## The world has no building system (StructureNetModule answers with it).
const REASON_UNAVAILABLE: String = "building_unavailable"
## P3-5. The request needs a piece that is still being built / a piece that
## is not being built any more.
const REASON_NOT_UNDER_CONSTRUCTION: String = "structure_not_under_construction"
const REASON_UNDER_CONSTRUCTION: String = "structure_under_construction"
## Every material is there already.
const REASON_MATERIALS_COMPLETE: String = "materials_complete"
## The piece does not need this kind of item (any more).
const REASON_MATERIAL_NOT_NEEDED: String = "material_not_needed"
## The player carries nothing the piece still needs.
const REASON_NO_MATERIALS: String = "no_materials_carried"
## Work cannot go on until more materials are delivered. Also a reason a
## worker stops.
const REASON_MATERIALS_MISSING: String = "materials_missing"
const REASON_ALREADY_WORKING: String = "already_working"
const REASON_NOT_WORKING: String = "not_working"
const REASON_TOO_MANY_WORKERS: String = "too_many_workers"
## A fire: no more fuel fits / it does not burn (also a reason a cook
## stops) / the player carries nothing raw.
const REASON_FIRE_FULL: String = "fire_full"
const REASON_FIRE_OUT: String = "fire_out"
const REASON_NOTHING_TO_COOK: String = "nothing_to_cook"
const REASON_BAD_DAMAGE: String = "bad_damage_amount"
## The materials to return could not be put into the world (nothing changed).
const REASON_REFUND_FAILED: String = "refund_failed"
## Why a worker stopped, besides the refusal reasons above (too_far,
## player_dead, player_resting, not_online, materials_missing).
const STOP_REQUESTED: String = "stopped"
const STOP_SWITCHED: String = "switched"
const STOP_FINISHED: String = "work_finished"
const STOP_COOKED: String = "cooking_finished"
const STOP_REMOVED: String = "structure_removed"
const STOP_UNLOADED: String = "structure_unloaded"
## try_deliver: "" as the item = every carried stack of a needed kind;
## 0 as the quantity = as many units as the piece still needs.
const ANY_CARRIED_ITEM: String = ""
const AS_MUCH_AS_NEEDED: int = 0
## Float slack when a progress is compared with the material share: a save
## is text, and a progress read back from it may differ in its last bits.
const PROGRESS_TOLERANCE: float = 0.000001
## No slot key (they are never negative).
const NO_SLOT: int = -1

## Public row keys (events, StructureNetModule).
const KEY_STRUCTURE_ID: String = "structure_id"
const KEY_DEFINITION_ID: String = "definition_id"
const KEY_X: String = "x"
const KEY_Z: String = "z"
const KEY_ROTATION: String = "rotation"
const KEY_STATE: String = "state"
const KEY_DOOR_OPEN: String = "door_open"
const KEY_HEALTH_FRACTION: String = "health_fraction"
## P3-5: share of the work done (0..1), materials delivered and materials
## needed ({item definition id: units}).
const KEY_PROGRESS: String = "progress"
const KEY_DELIVERED: String = "delivered"
const KEY_REQUIRED: String = "required"
## Units of fuel that still burn (0 = out, or a piece that does not burn).
const KEY_FUEL: String = "fuel"
## What grows in a garden bed ("" = nothing), how far (0..100) and the waters
## in a bed or a barrel.
const KEY_CROP: String = "crop"
const KEY_GROWTH: String = "growth"
const KEY_WATER: String = "water"
## A crop that grew less is not told, and gardens are looked at this often.
const GROWTH_STEP_PERCENT: int = 5
const GARDEN_CHECK_SEC: float = 1.0

## The building grid of this world (module size from the settings).
var grid: StructureGrid
## Diagnostics: events dropped because nobody drained them.
var dropped_event_count: int = 0

var _settings: BuildingSettings
var _catalog: StructureCatalog
var _ids: EntityIdGenerator
var _registry: EntityRegistry
var _clock: WorldClock
## The world this system is registered with (weak: the world owns it).
var _world_ref: WeakRef = null
## Structures in memory. Insertion order = the order they were placed or
## loaded (deterministic iteration).
var _structures: Dictionary[String, StructureInstance] = {}
## Occupancy: StructureGrid.slot_key -> structure id (every state).
var _slots: Dictionary[int, String] = {}
## Edge slots that cannot be crossed now: slot_key -> true. The blocking
## structures and the static blockers (below) together: one set, so a mover
## is stopped and slides the same way whatever is in its way.
var _blocking: Dictionary[int, bool] = {}
## The edges with a see-through piece (in any state): what of _blocking stops
## bodies only.
var _see_through: Dictionary[int, bool] = {}
## Static blockers (F-34: the land itself, docs/09 §15.3.2): edges nobody
## crosses and tiles nothing is built on, that are no structure. By owner
## (a world cell): owner -> [edge keys, tile keys]; and how many owners
## name each key (a cell border belongs to two cells).
var _static_owners: Dictionary[String, Array] = {}
var _static_edges: Dictionary[int, int] = {}
var _static_tiles: Dictionary[int, int] = {}
## Of the static edges: those a structure may stand on (busan-phase0: a
## retaining wall under the wall of a building), and how many owners gave
## each as such.
var _static_buildable: Dictionary[int, int] = {}
## Mover kinds that slide along a blocking edge (from the settings).
var _sliding_kinds: Dictionary[String, bool] = {}
var _events: Array[Dictionary] = []
## Who works on what (not saved): player id -> structure id, in the order
## the work started, and structure id -> its workers in that order.
var _work_of: Dictionary[String, String] = {}
var _crews: Dictionary[String, PackedStringArray] = {}
## Progress (a damaged piece: health, _work_share) each structure had in the
## last event recorded for it (or when it came into memory): decides when the
## next progress event is due.
var _announced: Dictionary[String, float] = {}
## Structures whose work is done but whose edge was not clear: structure id
## -> true. Looked at again every completion_retry_interval_sec.
var _awaiting: Dictionary[String, bool] = {}
## The fires that burn: structure id -> units of fuel in the last event.
var _burning: Dictionary[String, int] = {}
## The standing beds and barrels: structure id -> growth steps and waters in
## the last event.
var _gardens: Dictionary[String, Vector2i] = {}
var _garden_elapsed: float = 0.0
## What each cook has over the fire (not saved): player id -> the kind of
## raw food, and the seconds it was cooked so far.
var _cooking_kind: Dictionary[String, String] = {}
var _cooking_sec: Dictionary[String, float] = {}
## What each worker at a damaged piece mended since it began (share of the
## whole health) and paid for it. Not saved.
var _mended: Dictionary[String, float] = {}
var _mended_for: Dictionary[String, Dictionary] = {}
var _retry_elapsed: float = 0.0
## Who sleeps in which bed, and where it stood before (not saved).
var _bed_of: Dictionary[String, String] = {}
var _beside_bed: Dictionary[String, Vector3] = {}


func _init(settings: BuildingSettings, catalog: StructureCatalog, ids: EntityIdGenerator, registry: EntityRegistry, clock: WorldClock) -> void:
	_settings = settings
	_catalog = catalog
	_ids = ids
	_registry = registry
	_clock = clock
	grid = StructureGrid.new(settings.grid_module_m)
	for kind: String in settings.sliding_mover_kinds:
		_sliding_kinds[kind] = true


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ player requests

## A player places a structure (docs/04 §3 step 4-6): a blueprint that
## waits for materials and work. See the header for the checks. Success
## event: structure_placed.
func try_place(world: ServerWorld, player_id: String, definition_id: String, tile: Vector2i, rotation: int) -> ActionResult:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var reason: String = _request_reason(world, definition_id, tile, rotation)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var definition: StructureDefinition = _catalog.get_definition(definition_id)
	if not definition.player_buildable:
		return ActionResult.failure(REASON_NOT_PLAYER_BUILDABLE)
	if StructureGrid.flat_distance(world.get_player(player_id).position, grid.anchor_of(definition, tile, rotation)) > _settings.placement_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	return _place(world, definition, tile, rotation, player_id)


## A player delivers materials to an unfinished structure (docs/04 §3 step
## 6, §5). `item_instance_id` names a carried stack and `quantity` how many
## units of it at most (AS_MUCH_AS_NEEDED = as many as the piece still
## needs; more than the stack holds is bad_quantity); ANY_CARRIED_ITEM takes
## from every carried stack of a needed kind, in slot order, and then
## `quantity` must be AS_MUCH_AS_NEEDED. Never more is taken than is still
## missing. See the header for the checks. Success event: structure_changed
## {cause: "materials", delivered_now: {item definition id: units taken}}.
func try_deliver(world: ServerWorld, player_id: String, structure_id: String, item_instance_id: String = ANY_CARRIED_ITEM, quantity: int = AS_MUCH_AS_NEEDED) -> ActionResult:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var structure: StructureInstance = _structures.get(structure_id, null)
	if structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	var feeds_fire: bool = _is_fire(structure)
	if not feeds_fire and not structure.is_under_construction():
		return ActionResult.failure(REASON_NOT_UNDER_CONSTRUCTION)
	var player: PlayerState = world.get_player(player_id)
	if StructureGrid.flat_distance(player.position, _anchor_of(structure)) > _settings.deliver_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	var missing: Dictionary[String, int] = _missing_fuel(structure, quantity) if feeds_fire else structure.missing_materials()
	if missing.is_empty():
		return ActionResult.failure(REASON_FIRE_FULL if feeds_fire else REASON_MATERIALS_COMPLETE)
	var takes: Array = []
	if item_instance_id == ANY_CARRIED_ITEM:
		if quantity != AS_MUCH_AS_NEEDED:
			return ActionResult.failure(InventoryService.REASON_BAD_QUANTITY)
		takes = _takes_for(world, player, missing)
		if takes.is_empty():
			return ActionResult.failure(REASON_NO_MATERIALS)
	else:
		var item: ItemInstance = world.inventory.get_item(item_instance_id)
		# One reason for an id nobody has, an item lying in the world and an
		# item somebody else carries: a request cannot probe item ids.
		if item == null or item.location_type != ItemInstance.LOCATION_INVENTORY or item.location_id != player.inventory_id:
			return ActionResult.failure(InventoryService.REASON_NOT_IN_INVENTORY)
		if quantity < AS_MUCH_AS_NEEDED or quantity > item.quantity:
			return ActionResult.failure(InventoryService.REASON_BAD_QUANTITY)
		var needed: int = missing.get(item.definition_id, 0)
		if needed <= 0:
			return ActionResult.failure(REASON_MATERIAL_NOT_NEEDED)
		var offered: int = item.quantity if quantity == AS_MUCH_AS_NEEDED else quantity
		takes.append({InventoryService.OFFER_ITEM_ID: item_instance_id, InventoryService.OFFER_QUANTITY: mini(offered, needed)})
	# The units leave the inventory and are counted in the structure in this
	# one call: no save can see the one without the other.
	var taken: ActionResult = world.inventory.take_items(player.inventory_id, takes)
	if not taken.ok:
		return ActionResult.failure(taken.reason)
	var delivered_now: Dictionary = {}
	for entry: Dictionary in taken.event["taken"]:
		var item_id: String = entry["definition_id"]
		var units: int = entry["quantity"]
		if feeds_fire:
			_add_fuel(structure, _catalog.get_definition(structure.definition_id), units)
		else:
			structure.delivered_materials[item_id] = int(structure.delivered_materials.get(item_id, 0)) + units
		delivered_now[item_id] = int(delivered_now.get(item_id, 0)) + units
	structure.last_modified_at = _clock.world_time_sec
	GameLogger.info("building", "materials delivered", {"entity_id": structure_id, "player_id": player_id, "materials": str(delivered_now), "material_share": structure.material_share()})
	return ActionResult.success(_push_event(EVENT_CHANGED, structure, player_id, {"cause": CAUSE_MATERIALS, "delivered_now": delivered_now}))


## A player starts (`working` true) or stops working on an unfinished or a
## damaged structure. The request names the state it wants, not a toggle. Starting:
## see the header for the checks; a player that works elsewhere switches.
## Stopping: not_online, not_working (the player does not work on THAT
## structure). Success event: structure_work_started /
## structure_work_stopped {reason: "stopped"}.
func try_set_work(world: ServerWorld, player_id: String, structure_id: String, working: bool) -> ActionResult:
	if not working:
		if world == null or not world.is_online(player_id):
			return ActionResult.failure(ServerWorld.REASON_NOT_ONLINE)
		if structure_id.is_empty() or _work_of.get(player_id, "") != structure_id:
			return ActionResult.failure(REASON_NOT_WORKING)
		return ActionResult.success(_stop_work(player_id, STOP_REQUESTED))
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var structure: StructureInstance = _structures.get(structure_id, null)
	if structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	var cooks: bool = _is_fire(structure)
	var mends: bool = structure.construction_state == StructureInstance.State.DAMAGED
	if not cooks and not mends and not structure.is_under_construction():
		return ActionResult.failure(REASON_NOT_UNDER_CONSTRUCTION)
	if StructureGrid.flat_distance(world.get_player(player_id).position, _anchor_of(structure)) > _settings.work_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	if _work_of.get(player_id, "") == structure_id:
		return ActionResult.failure(REASON_ALREADY_WORKING)
	var raw: ItemInstance = _raw_stack(world, player_id) if cooks else null
	if cooks:
		if fuel_units(structure) == 0:
			return ActionResult.failure(REASON_FIRE_OUT)
		if raw == null:
			return ActionResult.failure(REASON_NOTHING_TO_COOK)
	elif mends:
		if not _can_pay(world, player_id, _mending_costs(world, player_id, structure, 0.0)):
			return ActionResult.failure(REASON_MATERIALS_MISSING)
	elif structure.construction_progress >= StructureInstance.FULL_PROGRESS:
		# The work is done: it only waits for whoever stands in its edge.
		return ActionResult.failure(REASON_BLOCKED_BY_ENTITY)
	# (The slack: a saved progress comes back a few float bits smaller.)
	elif structure.construction_progress >= structure.material_share() - PROGRESS_TOLERANCE:
		return ActionResult.failure(REASON_MATERIALS_MISSING)
	var crew: PackedStringArray = _crews.get(structure_id, PackedStringArray())
	if crew.size() >= _settings.max_workers_per_structure:
		return ActionResult.failure(REASON_TOO_MANY_WORKERS)
	if _work_of.has(player_id):
		_stop_work(player_id, STOP_SWITCHED)
	if raw != null:
		_cooking_kind[player_id] = raw.definition_id
		_cooking_sec[player_id] = 0.0
	_work_of[player_id] = structure_id
	crew.append(player_id)
	_crews[structure_id] = crew
	GameLogger.info("building", "work started", {"entity_id": structure_id, "player_id": player_id, "workers": crew.size()})
	return ActionResult.success(_push_work_event(EVENT_WORK_STARTED, player_id, structure_id, structure.cell_id, ""))


## A player cancels an unfinished structure it placed: the piece leaves the
## world, its id is never used again, and the definition's
## cancel_refund_percent of the delivered materials comes back as world
## items. Checks, in order: not_online, player_dead / player_resting,
## unknown_structure, structure_not_under_construction (a finished piece is
## demolished, not cancelled), not_owner, too_far (demolish_range_m),
## refund_failed. Success event: structure_removed {cause: "cancelled"}.
func try_cancel(world: ServerWorld, player_id: String, structure_id: String) -> ActionResult:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var structure: StructureInstance = _structures.get(structure_id, null)
	if structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	if not structure.is_under_construction():
		return ActionResult.failure(REASON_NOT_UNDER_CONSTRUCTION)
	if structure.placed_by != player_id:
		return ActionResult.failure(REASON_NOT_OWNER)
	if StructureGrid.flat_distance(world.get_player(player_id).position, _anchor_of(structure)) > _settings.demolish_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return _remove(world, structure, player_id, definition.cancel_refund_percent if definition != null else 0, CAUSE_CANCELLED)


## A player demolishes a finished structure: it leaves the world, its id is
## never used again, and the definition's demolish_refund_percent of the
## delivered materials comes back as world items. Only the player who
## placed it may (PROVISIONAL). Checks, in order: not_online, player_dead /
## player_resting, unknown_structure (also a structure of a cell that is not
## in memory), structure_under_construction (an unfinished piece is
## cancelled, not demolished), not_owner, too_far, refund_failed. Success
## event: structure_removed {cause: "demolished"}.
func try_demolish(world: ServerWorld, player_id: String, structure_id: String) -> ActionResult:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var structure: StructureInstance = _structures.get(structure_id, null)
	if structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	if structure.is_under_construction():
		return ActionResult.failure(REASON_UNDER_CONSTRUCTION)
	if structure.placed_by != player_id:
		return ActionResult.failure(REASON_NOT_OWNER)
	if StructureGrid.flat_distance(world.get_player(player_id).position, _anchor_of(structure)) > _settings.demolish_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	var container_reason: String = _linked_container_removal_reason(world, structure)
	if not container_reason.is_empty():
		return ActionResult.failure(container_reason)
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return _remove(world, structure, player_id, definition.demolish_refund_percent if definition != null else 0, CAUSE_DEMOLISHED)


## A player opens (`open` true) or closes a door. The request names the
## state it wants, not a toggle, so a client that is one step behind gets a
## refusal instead of the opposite action. Any living player may
## (PROVISIONAL). Checks, in order: not_online, player_dead /
## player_resting, unknown_structure, not_a_door, too_far,
## structure_not_usable (not standing), door_already_in_state,
## blocked_by_entity (closing on somebody). Success event: structure_changed.
func try_set_door(world: ServerWorld, player_id: String, structure_id: String, open: bool) -> ActionResult:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return ActionResult.failure(blocked)
	var structure: StructureInstance = _structures.get(structure_id, null)
	if structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	if definition == null or not definition.is_door:
		return ActionResult.failure(REASON_NOT_A_DOOR)
	if StructureGrid.flat_distance(world.get_player(player_id).position, _anchor_of(structure)) > _settings.door_interact_range_m:
		return ActionResult.failure(REASON_TOO_FAR)
	return _set_door(world, structure, definition, open, player_id)


# ------------------------------------------------------------ server rules

## Places a structure as a server rule: no actor and no range, everything
## else as for a player (checks 3-5 and 7-10 of the header). `placed_by` is
## the player who may demolish it ("" = nobody).
func place_structure(world: ServerWorld, definition_id: String, tile: Vector2i, rotation: int, placed_by: String = "") -> ActionResult:
	if world == null:
		return ActionResult.failure(REASON_UNAVAILABLE)
	var reason: String = _request_reason(world, definition_id, tile, rotation)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	return _place(world, _catalog.get_definition(definition_id), tile, rotation, placed_by)


## Places a structure that stands completed at once, as a server rule: no
## actor, no range, no materials and no work (F-33: the generated map places
## thousands of pieces, docs/09 §15.3.1). The same checks as
## place_structure(), plus blocked_by_entity for a piece that blocks an edge
## somebody stands in. One structure_placed event carries the completed row;
## it is logged at debug level only.
func place_completed_structure(world: ServerWorld, definition_id: String, tile: Vector2i, rotation: int) -> ActionResult:
	if world == null:
		return ActionResult.failure(REASON_UNAVAILABLE)
	var reason: String = _request_reason(world, definition_id, tile, rotation)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	return _place(world, _catalog.get_definition(definition_id), tile, rotation, "", true)


## Completes an unfinished structure as a server rule, whatever materials
## and work it has (seeded buildings, tests). All or nothing: a blocking
## piece with somebody in its edge stays as it is. Its workers stop.
## Nothing is paid, so nothing more is refunded later than was delivered.
## Failures: unknown_structure, structure_not_under_construction,
## blocked_by_entity. Success event: structure_changed {cause: "completed"}.
func complete_structure(world: ServerWorld, structure_id: String) -> ActionResult:
	var structure: StructureInstance = _structures.get(structure_id, null)
	if world == null or structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	if not structure.is_under_construction():
		return ActionResult.failure(REASON_NOT_UNDER_CONSTRUCTION)
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	if _blocks_when_standing(structure, definition) and _is_entity_in_the_way(world, _slot_of(structure)):
		return ActionResult.failure(REASON_BLOCKED_BY_ENTITY)
	var linked: ActionResult = _create_linked_container(world, structure, definition)
	if not linked.ok:
		return linked
	_release_crew(structure_id, STOP_FINISHED)
	return ActionResult.success(_complete(structure, definition))


## Removes a structure as a server rule, in whatever state it is.
## `refund_percent` (0..100) of its delivered materials comes back as world
## items; the default returns nothing. Failures: unknown_structure,
## refund_failed.
func remove_structure(world: ServerWorld, structure_id: String, refund_percent: int = 0) -> ActionResult:
	var structure: StructureInstance = _structures.get(structure_id, null)
	if world == null or structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	return _remove(world, structure, "", refund_percent, "")


## A blow of `amount` against a standing structure. Failures: unknown_structure,
## structure_not_usable (not standing), bad_damage_amount. Success event:
## structure_changed {cause: "damaged"}, or with its last health
## structure_removed {cause: "destroyed"}.
func damage_structure(world: ServerWorld, structure_id: String, amount: float, source_id: String) -> ActionResult:
	var structure: StructureInstance = _structures.get(structure_id, null)
	if world == null or structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	if not structure.is_standing():
		return ActionResult.failure(REASON_NOT_USABLE)
	if not is_finite(amount) or amount <= 0.0:
		return ActionResult.failure(REASON_BAD_DAMAGE)
	structure.health = maxf(structure.health - amount, 0.0)
	structure.last_modified_at = _clock.world_time_sec
	if structure.health <= 0.0:
		GameLogger.info("building", "structure broken down", {"entity_id": structure_id, "source_id": source_id})
		return _remove(world, structure, "", 0, CAUSE_DESTROYED)
	structure.construction_state = StructureInstance.State.DAMAGED
	return ActionResult.success(_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_DAMAGED}))


## Stops a player's work as a server rule ({} when it was not working).
## Returns the structure_work_stopped event.
func stop_work(player_id: String, reason: String) -> Dictionary:
	return _stop_work(player_id, reason)


## Opens or closes a door as a server rule. Failures: unknown_structure,
## not_a_door, structure_not_usable, door_already_in_state,
## blocked_by_entity.
func set_door_open(world: ServerWorld, structure_id: String, open: bool) -> ActionResult:
	var structure: StructureInstance = _structures.get(structure_id, null)
	if world == null or structure == null:
		return ActionResult.failure(REASON_UNKNOWN_STRUCTURE)
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	if definition == null or not definition.is_door:
		return ActionResult.failure(REASON_NOT_A_DOOR)
	return _set_door(world, structure, definition, open, "")


# ------------------------------------------------------------ read surface

func has_structure(structure_id: String) -> bool:
	return _structures.has(structure_id)


## Read-only view of one structure (null if it is not in memory). Do not
## mutate.
func get_structure(structure_id: String) -> StructureInstance:
	return _structures.get(structure_id, null)


func definition_of(structure: StructureInstance) -> StructureDefinition:
	return _catalog.get_definition(structure.definition_id)


## Ids of the structures in memory, in the order they came into memory.
func structure_ids() -> PackedStringArray:
	return PackedStringArray(_structures.keys())


func structure_count() -> int:
	return _structures.size()


## Id of the structure in a slot (StructureGrid.slot_of), "" when it is free.
func structure_id_at(slot: Vector3i) -> String:
	return _slots.get(StructureGrid.slot_key(slot), "")


## True when movement cannot cross this edge slot now.
func is_edge_blocked(slot: Vector3i) -> bool:
	return _blocking.has(StructureGrid.slot_key(slot))


## Id of what stops movement on this edge and zombies can break down, "" =
## nothing: whatever a player built, but only the doors of the map's own houses
## (their roofs rest on the walls).
func breakable_at(slot: Vector3i) -> String:
	if not is_edge_blocked(slot):
		return ""
	var structure: StructureInstance = _structures.get(structure_id_at(slot), null)
	if structure == null or not structure.is_standing() or (structure.placed_by.is_empty() and not _catalog.get_definition(structure.definition_id).is_door):
		return ""
	return structure.structure_id


## The same for the edge between the tiles of two places; "" when those tiles
## have no edge in common.
func breakable_between(from: Vector3, to: Vector3) -> String:
	var tile: Vector2i = grid.tile_of(from)
	var side: int = StructureGrid.SIDE_DIRECTIONS.find(grid.tile_of(to) - tile)
	return breakable_at(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, tile, side)) if side >= 0 else ""


## True when an edge that stops sight, shots and blows is between two
## positions: what blocks movement, except the see-through pieces.
func is_line_blocked(from: Vector3, to: Vector3) -> bool:
	return grid.is_step_blocked(from, to, _blocking, _see_through)


## Number of edges that block movement now.
func blocking_edge_count() -> int:
	return _blocking.size()


## Makes edges uncrossable and tiles unbuildable without a structure (F-34:
## river banks and trees of one world cell). `owner_id` names who they
## belong to; what the same owner set before is replaced. Keys are
## StructureGrid.slot_key of edge slots and of tile slots. Everything that
## asks this system about movement (resolve_movement_step, is_edge_blocked,
## path searches, lines of sight) sees these edges like walls; nothing here
## is saved or sent.
## `buildable_edge_keys` (busan-phase0): edges that block movement in the
## same way but that a structure may stand on (a step in the ground under
## the wall of a building: the wall is placed, and when it is taken away
## the step still cannot be crossed). They may be named in `edge_keys` as
## well. An edge every owner gave as buildable is no "terrain" for a
## placement.
func set_static_blockers(owner_id: String, edge_keys: PackedInt64Array, tile_keys: PackedInt64Array, buildable_edge_keys: PackedInt64Array = PackedInt64Array()) -> void:
	clear_static_blockers(owner_id)
	if edge_keys.is_empty() and tile_keys.is_empty() and buildable_edge_keys.is_empty():
		return
	var edges: Dictionary[int, bool] = {}
	for key: int in edge_keys:
		edges[key] = true
	var buildable: Dictionary[int, bool] = {}
	for key: int in buildable_edge_keys:
		buildable[key] = true
	for key: int in buildable:
		edges[key] = true
		_static_buildable[key] = int(_static_buildable.get(key, 0)) + 1
	var tiles: Dictionary[int, bool] = {}
	for key: int in tile_keys:
		tiles[key] = true
	for key: int in edges:
		_static_edges[key] = int(_static_edges.get(key, 0)) + 1
		_blocking[key] = true
	for key: int in tiles:
		_static_tiles[key] = int(_static_tiles.get(key, 0)) + 1
	_static_owners[owner_id] = [PackedInt64Array(edges.keys()), PackedInt64Array(tiles.keys()), PackedInt64Array(buildable.keys())]


## Takes back what set_static_blockers() gave for this owner.
func clear_static_blockers(owner_id: String) -> void:
	if not _static_owners.has(owner_id):
		return
	var owned: Array = _static_owners[owner_id]
	_static_owners.erase(owner_id)
	for key: int in (owned[0] as PackedInt64Array):
		var left: int = int(_static_edges.get(key, 0)) - 1
		if left > 0:
			_static_edges[key] = left
			continue
		_static_edges.erase(key)
		if not _structure_blocks(key):
			_blocking.erase(key)
	for key: int in (owned[1] as PackedInt64Array):
		var left: int = int(_static_tiles.get(key, 0)) - 1
		if left > 0:
			_static_tiles[key] = left
		else:
			_static_tiles.erase(key)
	for key: int in (owned[2] as PackedInt64Array):
		var left: int = int(_static_buildable.get(key, 0)) - 1
		if left > 0:
			_static_buildable[key] = left
		else:
			_static_buildable.erase(key)


## True when an edge slot is blocked without a structure (water, a tree).
func is_static_edge(slot: Vector3i) -> bool:
	return _static_edges.has(StructureGrid.slot_key(slot))


## True when nobody can stand on a tile and nothing can be built on it
## (water, a tree).
func is_static_tile(tile: Vector2i) -> bool:
	return _static_tiles.has(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE)))


func static_edge_count() -> int:
	return _static_edges.size()


## The free tile nearest to a position (its own tile when that is free),
## looked for in rings up to `max_ring_tiles` tiles away; the position
## itself when there is none. For whoever must not stand in water or in a
## tree (a player that comes back to a place the map changed).
func nearest_free_position(position: Vector3, max_ring_tiles: int) -> Vector3:
	var start: Vector2i = grid.tile_of(position)
	if not is_static_tile(start):
		return position
	for ring: int in range(1, max_ring_tiles + 1):
		for x: int in range(-ring, ring + 1):
			for z: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(z)) != ring:
					continue
				var tile: Vector2i = start + Vector2i(x, z)
				if not is_static_tile(tile):
					var center: Vector3 = grid.tile_center(tile)
					return Vector3(center.x, position.y, center.z)
	return position


## The slot a structure takes (its definition decides tile or edge).
func slot_of_structure(structure_id: String) -> Vector3i:
	var structure: StructureInstance = _structures.get(structure_id, null)
	return _slot_of(structure) if structure != null else Vector3i.ZERO


## The structure a player is working on, "" when it is not working.
func work_of(player_id: String) -> String:
	return _work_of.get(player_id, "")


## The raw food a player has over a fire (item definition id), "" when it
## does not cook.
func food_of(player_id: String) -> String:
	return _cooking_kind.get(player_id, "")


## The players working on a structure, in the order they started (a copy).
func workers_of(structure_id: String) -> PackedStringArray:
	return _crews.get(structure_id, PackedStringArray()).duplicate()


## Everybody who is working: [player_id, structure_id, food] rows in the
## order the work started (StructureNetModule: join fragment).
func worker_rows() -> Array:
	var result: Array = []
	for player_id: String in _work_of:
		result.append([player_id, _work_of[player_id], food_of(player_id)])
	return result


func worker_count() -> int:
	return _work_of.size()


## Structures whose work is done and that wait for a clear edge.
func awaiting_clearance_count() -> int:
	return _awaiting.size()


## Units of fuel that still burn in a structure, one that just began to burn
## up included. 0 = the fire is out, or the piece is no standing fire.
func fuel_units(structure: StructureInstance) -> int:
	if structure.burns_until_sec <= 0 or not _is_fire(structure):
		return 0
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return clampi(ceili((float(structure.burns_until_sec) - _clock.world_time_sec) / float(definition.fuel_unit_sec)), 0, definition.fuel_capacity)


## Why a player cannot tend the bed or the barrel `structure_id`, "" = it can.
func garden_block_reason(world: ServerWorld, player_id: String, structure_id: String) -> String:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return blocked
	if not has_structure(structure_id):
		return REASON_UNKNOWN_STRUCTURE
	return _work_block_reason(world, player_id, get_structure(structure_id)) if _gardens.has(structure_id) else REASON_NOT_USABLE


## Somebody changed what is in a bed or a barrel (FarmingService).
func garden_changed(structure: StructureInstance, player_id: String) -> Dictionary:
	structure.last_modified_at = _clock.world_time_sec
	return _tell_garden(structure, player_id)


## True while this structure is a fire that burns (F-8 asks every tick).
func is_burning(structure_id: String) -> bool:
	return _burning.has(structure_id)


## The burning fire closest to `position` within the work range, "" = none.
func nearest_burning_fire(position: Vector3) -> String:
	var nearest: String = ""
	var nearest_m: float = _settings.work_range_m
	for structure_id: String in _burning:
		var distance_m: float = StructureGrid.flat_distance(position, grid.slot_anchor(slot_of_structure(structure_id)))
		if distance_m <= nearest_m:
			nearest = structure_id
			nearest_m = distance_m
	return nearest


## True while this structure is a workbench that stands.
func is_workbench(structure_id: String) -> bool:
	var structure: StructureInstance = get_structure(structure_id)
	return structure != null and structure.is_standing() and _catalog.get_definition(structure.definition_id).is_workbench


## The standing workbench closest to `position` within the work range, "" = none.
func nearest_workbench(position: Vector3) -> String:
	return _nearest_furniture(position, is_workbench)


## The furniture closest to `position` within the work range that
## `is_wanted` (structure id) -> bool accepts, "" = none.
func _nearest_furniture(position: Vector3, is_wanted: Callable) -> String:
	var nearest: String = ""
	var nearest_m: float = _settings.work_range_m
	var reach: Vector3 = Vector3(nearest_m, 0.0, nearest_m)
	var low: Vector2i = grid.tile_of(position - reach)
	var high: Vector2i = grid.tile_of(position + reach)
	for z: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var structure_id: String = structure_id_at(Vector3i(x, z, StructureGrid.Layer.FURNITURE))
			if structure_id.is_empty():
				continue
			var distance_m: float = StructureGrid.flat_distance(position, _anchor_of(_structures[structure_id]))
			if distance_m <= nearest_m and is_wanted.call(structure_id):
				nearest = structure_id
				nearest_m = distance_m
	return nearest


## True while this structure is a bed that stands.
func is_bed(structure_id: String) -> bool:
	var structure: StructureInstance = get_structure(structure_id)
	return structure != null and structure.is_standing() and _catalog.get_definition(structure.definition_id).is_bed()


## The bed a player sleeps in, "" when it does not.
func bed_of(player_id: String) -> String:
	return _bed_of.get(player_id, "")


## Hook for SurvivalService.rest_changed (ServerComposition connects it): who
## lies down beside a free bed lies in it, who gets up stands beside it again.
func on_rest_changed(player_id: String, resting: bool) -> void:
	var world: ServerWorld = _world()
	var player: PlayerState = world.get_player(player_id) if world != null else null
	if player == null:
		return
	if not resting:
		_leave_bed(world, player_id)
		return
	var bed_id: String = _nearest_furniture(player.position, func(structure_id: String) -> bool: return is_bed(structure_id) and not _bed_of.values().has(structure_id) and _is_way_open(world, player.position, _anchor_of(_structures[structure_id])))
	if bed_id.is_empty():
		return
	_bed_of[player_id] = bed_id
	_beside_bed[player_id] = player.position
	var middle: Vector3 = _anchor_of(_structures[bed_id])
	player.position = Vector3(middle.x, player.position.y, middle.z)
	GameLogger.info("building", "player lies in a bed", {"player_id": player_id, "entity_id": bed_id})


## The sleep ended (also by death: the body and its belongings lie beside the
## bed, not inside it).
func _leave_bed(world: ServerWorld, player_id: String) -> void:
	if not _bed_of.erase(player_id):
		return
	var beside: Vector3 = _beside_bed[player_id]
	_beside_bed.erase(player_id)
	var player: PlayerState = world.get_player(player_id)
	if player != null and _is_way_open(world, player.position, beside):
		player.position = beside


## True when a player can walk straight from one place to the other.
func _is_way_open(world: ServerWorld, from: Vector3, to: Vector3) -> bool:
	return world.resolve_movement(ServerWorld.ENTITY_KIND_PLAYER, from, to) == to


## What everybody may know about a structure (replication row):
##   {structure_id, definition_id, x, z, rotation, state, door_open,
##    health_fraction (0..1), progress (0..1), delivered: {item definition
##    id: units}, required: {item definition id: units}, fuel: units}
## and, a bed or a barrel only, {crop: crop id, growth: 0..100, water: units}.
## A structure and what is in it is something anybody standing there can
## see (docs/00 ADR-009). Not in it: who placed it, the shelter.
func public_row(structure: StructureInstance) -> Dictionary:
	var delivered: Dictionary = {}
	for item_id: String in structure.delivered_materials:
		delivered[item_id] = structure.delivered_materials[item_id]
	var required: Dictionary = {}
	for item_id: String in structure.inventory_costs:
		required[item_id] = structure.inventory_costs[item_id]
	var row: Dictionary = {
		KEY_STRUCTURE_ID: structure.structure_id,
		KEY_DEFINITION_ID: structure.definition_id,
		KEY_X: structure.tile.x,
		KEY_Z: structure.tile.y,
		KEY_ROTATION: structure.rotation,
		KEY_STATE: StructureInstance.state_name(structure.construction_state),
		KEY_DOOR_OPEN: structure.door_open,
		KEY_HEALTH_FRACTION: _health_share(structure),
		KEY_PROGRESS: structure.construction_progress,
		KEY_DELIVERED: delivered,
		KEY_REQUIRED: required,
		KEY_FUEL: fuel_units(structure),
	}
	var definition: StructureDefinition = definition_of(structure)
	if definition != null and definition.holds_water():
		var garden: Vector2i = garden_state(structure)
		row.merge({KEY_CROP: structure.crop_id, KEY_GROWTH: garden.x, KEY_WATER: garden.y})
	return row


## Public rows of every structure in memory, in structure_ids() order.
func rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for structure_id: String in _structures:
		result.append(public_row(_structures[structure_id]))
	return result


## Ids of the structures of one cell that are in memory, sorted.
func structure_ids_in_cell(world: ServerWorld, cell_id: String) -> PackedStringArray:
	return world.cell_index.entities_in_cell(cell_id, ENTITY_KIND_STRUCTURE)


## Public rows of the structures of one cell, sorted by id.
func rows_in_cell(world: ServerWorld, cell_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for structure_id: String in structure_ids_in_cell(world, cell_id):
		if _structures.has(structure_id):
			result.append(public_row(_structures[structure_id]))
	return result


## Returns and clears the events recorded since the previous call (oldest
## first). At most `max_pending_events` are kept between calls.
func drain_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


# ------------------------------------------------------------ ServerSystem

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


## P3-5: the work of this tick. Action time only (docs/00 ADR-006): a
## worker builds as fast at any calendar time scale, and nothing moves while
## the world clock is paused.
func step(world: ServerWorld, action_delta: float, _world_delta: float) -> void:
	if action_delta <= 0.0:
		return
	if not _burning.is_empty():
		_advance_fires()
	_garden_elapsed += action_delta
	if _garden_elapsed >= GARDEN_CHECK_SEC:
		_garden_elapsed = 0.0
		_advance_gardens()
	if not _crews.is_empty():
		_advance_work(world, action_delta)
	if _awaiting.is_empty():
		_retry_elapsed = 0.0
		return
	_retry_elapsed += action_delta
	if _retry_elapsed >= _settings.completion_retry_interval_sec:
		_retry_elapsed = 0.0
		_retry_completions(world)


## A player that left the world works on nothing and sleeps nowhere.
func on_player_offline(world: ServerWorld, player_id: String) -> void:
	_stop_work(player_id, ServerWorld.REASON_NOT_ONLINE)
	_leave_bed(world, player_id)


func provides_player_modifiers() -> bool:
	return true


func player_modifier(player_id: String, key: String) -> float:
	if key != PlayerModifier.FATIGUE_RECOVERY or not is_bed(bed_of(player_id)):
		return 1.0
	return _catalog.get_definition(_structures[bed_of(player_id)].definition_id).rest_recovery


## A new character does not inherit the work of the one that died.
func on_character_started(_world: ServerWorld, player_id: String) -> void:
	_stop_work(player_id, SurvivalService.REASON_PLAYER_DEAD)


func constrains_movement() -> bool:
	return true


## Completed walls and closed doors stop the step; see the header.
func resolve_movement_step(mover_kind: String, from: Vector3, to: Vector3) -> Vector3:
	if _blocking.is_empty():
		return to
	return grid.resolve_step(from, to, _blocking, _settings.collision_skin_m, _sliding_kinds.has(mover_kind))


## The structures that are NOT saved with a cell document ({} = none): all
## of them in a world without a saved cell store, normally none on a
## dedicated server.
func to_world_document() -> Dictionary:
	var world: ServerWorld = _world()
	if world != null and world.saves_all_loaded_entities_in_cells():
		return {}
	var structures: Array[Dictionary] = []
	for structure_id: String in _structures:
		var structure: StructureInstance = _structures[structure_id]
		if world != null and world.saves_cell_document(structure.cell_id):
			continue
		structures.append(structure.to_dict())
	if structures.is_empty():
		return {}
	return {"schema_version": SCHEMA_VERSION, KEY_STRUCTURES: structures}


func restore_world_document(document: Dictionary) -> PackedStringArray:
	var world: ServerWorld = _world()
	if world == null:
		return PackedStringArray(["building: not registered with a world"])
	var errors: PackedStringArray = []
	var decoded: Dictionary = decode_structures(document, _catalog, SCHEMA_VERSION, "building")
	var accepted: PackedInt32Array = _take_decoded(decoded, "building", true, errors)
	if errors.is_empty():
		_adopt_decoded(world, decoded, accepted)
	return errors


# ------------------------------------------------------------ world cells

## The structures of one cell as save data ({} = none), sorted by id.
func to_cell_document(cell_id: String) -> Dictionary:
	var world: ServerWorld = _world()
	if world == null:
		return {}
	var structures: Array[Dictionary] = []
	for structure_id: String in world.cell_index.entities_in_cell(cell_id, ENTITY_KIND_STRUCTURE):
		if _structures.has(structure_id):
			structures.append(_structures[structure_id].to_dict())
	if structures.is_empty():
		return {}
	return {"schema_version": CELL_SCHEMA_VERSION, KEY_STRUCTURES: structures}


## Brings the saved structures of a cell back, exactly as they were saved
## (ids, slot, state, health, door). Validates first: on any error nothing
## changes. A structure that is already in memory wins over its saved copy,
## a structure whose id was retired stays gone, and a saved structure whose
## slot is taken by another structure in memory is left out (all are
## skipped and logged; this only happens when a cell file is older than the
## rest of the save). The cell of each structure is decided by its slot, not
## by `cell_id`, so documents cut with another cell grid restore as well.
func restore_cell_document(world: ServerWorld, cell_id: String, document: Dictionary) -> PackedStringArray:
	return restore_cell_decoded(world, cell_id, document, decode_structures(document, _catalog, CELL_SCHEMA_VERSION, "building: cell %s" % cell_id))


## F-36: reading and checking the saved structures is most of what loading a
## town cell costs, and none of it looks at the world.
func cell_document_decoder(cell_id: String) -> Callable:
	return Callable(BuildingService, "decode_structures").bind(_catalog, CELL_SCHEMA_VERSION, "building: cell %s" % cell_id)


func restore_cell_decoded(world: ServerWorld, cell_id: String, document: Dictionary, decoded: Variant) -> PackedStringArray:
	if typeof(decoded) != TYPE_DICTIONARY or not (decoded as Dictionary).has(DECODED_DEFINITIONS):
		return restore_cell_document(world, cell_id, document)
	var errors: PackedStringArray = []
	var accepted: PackedInt32Array = _take_decoded(decoded as Dictionary, "building: cell %s" % cell_id, false, errors)
	if errors.is_empty():
		_adopt_decoded(world, decoded as Dictionary, accepted)
	return errors


## Forgets the structures of a cell (it was saved). Their ids are released,
## not retired: they still exist. Whoever worked on one of them stops.
func release_cell(world: ServerWorld, cell_id: String) -> void:
	for structure_id: String in world.cell_index.entities_in_cell(cell_id, ENTITY_KIND_STRUCTURE):
		_release_crew(structure_id, STOP_UNLOADED)
		var structure: StructureInstance = _structures.get(structure_id, null)
		if structure != null:
			_forget(structure)
		world.cell_index.remove(structure_id)
		_registry.release(structure_id)


# ------------------------------------------------------------ internals

func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


## "" when the player may make a building request now: it is in the world
## and no system blocks its actions (dead, asleep).
func _actor_block_reason(world: ServerWorld, player_id: String) -> String:
	if world == null or not world.is_online(player_id) or world.get_player(player_id) == null:
		return ServerWorld.REASON_NOT_ONLINE
	return world.player_action_block_reason(player_id)


## "" when the request names an existing definition, a rotation and a tile
## of the play area.
func _request_reason(world: ServerWorld, definition_id: String, tile: Vector2i, rotation: int) -> String:
	if not _catalog.has(definition_id):
		return REASON_UNKNOWN_DEFINITION
	if not StructureGrid.is_valid_rotation(rotation):
		return REASON_BAD_ROTATION
	var half_extent_m: float = world.gameplay.world_half_extent_m
	if not grid.is_tile_inside(tile, half_extent_m):
		return REASON_OUT_OF_BOUNDS
	if _catalog.get_definition(definition_id).two_tiles and not grid.is_tile_inside(tile - StructureGrid.SIDE_DIRECTIONS[rotation], half_extent_m):
		return REASON_OUT_OF_BOUNDS
	return ""


func _slot_of(structure: StructureInstance) -> Vector3i:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	var placement: int = definition.placement if definition != null else StructureDefinition.Placement.TILE
	return StructureGrid.slot_of(placement, structure.tile, structure.rotation)


## Where a structure is (StructureGrid.anchor_of).
func _anchor_of(structure: StructureInstance) -> Vector3:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return grid.anchor_of(definition, structure.tile, structure.rotation) if definition != null else grid.tile_center(structure.tile)


## Key of the second slot of a piece that takes two, NO_SLOT for any other.
static func _second_key(definition: StructureDefinition, structure: StructureInstance) -> int:
	if definition == null or not definition.two_tiles:
		return NO_SLOT
	return StructureGrid.slot_key(StructureGrid.slots_of(definition, structure.tile, structure.rotation)[1])


## The world-state checks of a placement and the placement itself.
func _place(world: ServerWorld, definition: StructureDefinition, tile: Vector2i, rotation: int, placed_by: String, completed: bool = false) -> ActionResult:
	var instant: bool = _settings.instant_completion or completed
	var slots: Array[Vector3i] = StructureGrid.slots_of(definition, tile, rotation)
	var slot: Vector3i = slots[0]
	var cell_id: String = world.cell_id_at(grid.slot_home(slot))
	for taken: Vector3i in slots:
		if not world.is_cell_loaded(world.cell_id_at(grid.slot_home(taken))):
			return ActionResult.failure(REASON_CELL_NOT_LOADED)
		if _slots.has(StructureGrid.slot_key(taken)):
			return ActionResult.failure(REASON_SLOT_OCCUPIED)
		var beside: StructureInstance = get_structure(structure_id_at(StructureGrid.across_tile(taken)))
		if beside != null and not definition.shares_tile_with(_catalog.get_definition(beside.definition_id)):
			return ActionResult.failure(REASON_SLOT_OCCUPIED)
		if not _static_owners.is_empty() and _is_on_static(taken):
			return ActionResult.failure(REASON_TERRAIN)
	if StructureGrid.cuts_furniture(definition, tile, rotation, structure_id_at) or (definition.two_tiles and is_static_edge(StructureGrid.edge_inside(tile, rotation))):
		return ActionResult.failure(REASON_SLOT_OCCUPIED)
	var door_open: bool = definition.is_door and _settings.door_starts_open
	var will_block: bool = instant and definition.blocks_movement and not door_open
	if will_block and _is_entity_in_the_way(world, slot):
		return ActionResult.failure(REASON_BLOCKED_BY_ENTITY)
	if world.cell_index.count_in_cell(cell_id, ENTITY_KIND_STRUCTURE) >= _settings.max_structures_per_cell:
		return ActionResult.failure(REASON_LIMIT)
	var structure_id: String = _ids.next_id(ENTITY_KIND_STRUCTURE)
	if structure_id.is_empty() or _registry.register(structure_id, ENTITY_KIND_STRUCTURE) != OK:
		GameLogger.error("building", "structure id could not be registered", {"entity_id": structure_id, "definition_id": definition.definition_id, "operation": "place"})
		return ActionResult.failure(REASON_ID_FAILED)
	var structure: StructureInstance = StructureInstance.new()
	structure.structure_id = structure_id
	structure.definition_id = definition.definition_id
	structure.tile = tile
	structure.rotation = rotation
	structure.construction_state = StructureInstance.State.COMPLETED if instant else StructureInstance.State.BLUEPRINT
	structure.health = definition.max_health if instant else 0.0
	structure.construction_progress = StructureInstance.FULL_PROGRESS if instant else StructureInstance.NO_PROGRESS
	structure.material_quality = _settings.default_material_quality
	var costs: Dictionary[String, int] = definition.build_costs
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	if skills != null and not placed_by.is_empty():
		costs = skills.reduced_costs(placed_by, SkillService.SKILL_CONSTRUCTION, definition.build_costs)
	for item_id: String in costs:
		structure.inventory_costs[item_id] = costs[item_id]
	structure.last_modified_at = _clock.world_time_sec
	structure.placed_by = placed_by
	structure.door_open = door_open
	_structures[structure_id] = structure
	_index(world, structure, definition, cell_id)
	if instant:
		var linked: ActionResult = _create_linked_container(world, structure, definition)
		if not linked.ok:
			_forget(structure)
			world.cell_index.remove(structure_id)
			_registry.remove(structure_id)
			return ActionResult.failure(linked.reason)
		_light(structure, definition)
		_start_garden(structure, definition)
	# (A map cell places hundreds of completed pieces: their line is at debug
	# level, and its context is only put together when that level is written.)
	if not completed or GameLogger.get_min_level() <= GameLogger.Level.DEBUG:
		var placed_context: Dictionary = {"entity_id": structure_id, "definition_id": definition.definition_id, "player_id": placed_by, "cell_id": structure.cell_id, "x": tile.x, "z": tile.y, "rotation": rotation}
		if completed:
			GameLogger.debug("building", "structure placed completed", placed_context)
		else:
			GameLogger.info("building", "structure placed", placed_context)
	return ActionResult.success(_push_event(EVENT_PLACED, structure, placed_by, {}))


## Takes a structure out of the world and returns `refund_percent` of its
## delivered materials as world items at the centre of its home tile (always
## inside the structure's own cell, which is in memory). The refund is made
## first: when it fails, nothing has changed.
func _remove(world: ServerWorld, structure: StructureInstance, player_id: String, refund_percent: int, cause: String) -> ActionResult:
	var container_reason: String = _linked_container_removal_reason(world, structure)
	if not container_reason.is_empty():
		return ActionResult.failure(container_reason)
	var refund: Dictionary[String, int] = StructureDefinition.refund_of(structure.delivered_materials, refund_percent)
	var refund_ids: Array = []
	if not refund.is_empty():
		var placed: ActionResult = world.inventory.place_world_items(refund, structure.cell_id, grid.slot_home(_slot_of(structure)))
		if not placed.ok:
			GameLogger.error("building", "materials could not be returned", {"entity_id": structure.structure_id, "player_id": player_id, "reason": placed.reason, "operation": "remove"})
			return ActionResult.failure(REASON_REFUND_FAILED)
		refund_ids = placed.event["item_instance_ids"]
	if not structure.container_id.is_empty():
		var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
		var removed_container: ActionResult = containers.remove_empty_container(world, structure.container_id, structure.structure_id)
		if not removed_container.ok:
			GameLogger.error("building", "linked container could not be removed after preflight", {"entity_id": structure.structure_id, "container_id": structure.container_id, "reason": removed_container.reason, "operation": "remove"})
			return ActionResult.failure(removed_container.reason)
	_release_crew(structure.structure_id, STOP_REMOVED)
	_forget(structure)
	world.cell_index.remove(structure.structure_id)
	# Tombstoned: the id of a removed structure is never used again.
	_registry.remove(structure.structure_id)
	structure.last_modified_at = _clock.world_time_sec
	var returned: Dictionary = {}
	for item_id: String in refund:
		returned[item_id] = refund[item_id]
	GameLogger.info("building", "structure removed", {"entity_id": structure.structure_id, "definition_id": structure.definition_id, "player_id": player_id, "cell_id": structure.cell_id, "cause": cause, "refund": str(returned)})
	return ActionResult.success(_push_event(EVENT_REMOVED, structure, player_id, {"cause": cause, "refund": returned, "refund_item_instance_ids": refund_ids}))


func _set_door(world: ServerWorld, structure: StructureInstance, definition: StructureDefinition, open: bool, player_id: String) -> ActionResult:
	if not structure.is_standing():
		return ActionResult.failure(REASON_NOT_USABLE)
	if structure.door_open == open:
		return ActionResult.failure(REASON_DOOR_ALREADY_IN_STATE)
	if not open and definition.blocks_movement and _is_entity_in_the_way(world, _slot_of(structure)):
		return ActionResult.failure(REASON_BLOCKED_BY_ENTITY)
	structure.door_open = open
	structure.last_modified_at = _clock.world_time_sec
	_refresh_blocking(structure, definition)
	GameLogger.info("building", "door changed", {"entity_id": structure.structure_id, "player_id": player_id, "open": open})
	return ActionResult.success(_push_event(EVENT_CHANGED, structure, player_id, {"cause": CAUSE_DOOR}))


## Puts a structure that just came into memory into the occupancy index,
## the cell index and (when it blocks) the blocking set.
func _index(world: ServerWorld, structure: StructureInstance, definition: StructureDefinition, known_cell_id: String = "") -> void:
	var slot: Vector3i = StructureGrid.slot_of(definition.placement, structure.tile, structure.rotation)
	# (`known_cell_id`: the caller worked the cell of this slot out already.)
	structure.cell_id = known_cell_id if not known_cell_id.is_empty() else world.cell_id_at(grid.slot_home(slot))
	world.cell_index.put(structure.structure_id, ENTITY_KIND_STRUCTURE, structure.cell_id)
	var key: int = StructureGrid.slot_key(slot)
	_slots[key] = structure.structure_id
	if definition.two_tiles:
		_slots[_second_key(definition, structure)] = structure.structure_id
	if definition.see_through:
		_see_through[key] = true
	_refresh_blocking(structure, definition)


## Takes a structure out of this system's own maps (not the cell index, not
## the registry: the caller decides between remove and release).
func _forget(structure: StructureInstance) -> void:
	var key: int = StructureGrid.slot_key(_slot_of(structure))
	if _slots.get(key, "") == structure.structure_id:
		_slots.erase(key)
		_see_through.erase(key)
		if not _static_edges.has(key):
			_blocking.erase(key)
	var second: int = _second_key(_catalog.get_definition(structure.definition_id), structure)
	if _slots.get(second, "") == structure.structure_id:
		_slots.erase(second)
	_structures.erase(structure.structure_id)
	_announced.erase(structure.structure_id)
	_awaiting.erase(structure.structure_id)
	_burning.erase(structure.structure_id)
	_gardens.erase(structure.structure_id)


## Registers restored structures and brings them into memory: those of
## `decoded` (decode_structures) that _take_decoded() found new to the world
## (`accepted`, places in the decoded arrays). F-37 (docs/15 F37-004): the
## slot, its key and the definition come from the decoder instead of being
## worked out again here, the cell id string is made once per cell, not
## once per structure, and the structures of a cell go into the cell index
## together. What ends up in memory is what _index() makes.
func _adopt_decoded(world: ServerWorld, decoded: Dictionary, accepted: PackedInt32Array) -> void:
	var structures: Array[StructureInstance] = decoded[DECODED_STRUCTURES]
	var keys: PackedInt64Array = decoded[DECODED_KEYS]
	var slots: Array[Vector3i] = decoded[DECODED_SLOTS]
	var definitions: Array[StructureDefinition] = decoded[DECODED_DEFINITIONS]
	var cell_index: WorldCellIndex = world.cell_index
	var last_cell: Vector2i = Vector2i.ZERO
	var last_cell_id: String = ""
	var in_last_cell: PackedStringArray = []
	for index: int in accepted:
		var structure: StructureInstance = structures[index]
		var definition: StructureDefinition = definitions[index]
		var structure_id: String = structure.structure_id
		var key: int = keys[index]
		_registry.register(structure_id, ENTITY_KIND_STRUCTURE)
		_ids.reserve_existing_id(structure_id)
		_structures[structure_id] = structure
		var cell: Vector2i = world.cell_coords_at(grid.slot_home(slots[index]))
		if last_cell_id.is_empty() or cell != last_cell:
			if not in_last_cell.is_empty():
				cell_index.put_new_in_cell(in_last_cell, ENTITY_KIND_STRUCTURE, last_cell_id)
				in_last_cell = PackedStringArray()
			last_cell = cell
			last_cell_id = world.cell_id_of(cell)
		structure.cell_id = last_cell_id
		in_last_cell.append(structure_id)
		_slots[key] = structure_id
		if definition.two_tiles:
			_slots[_second_key(definition, structure)] = structure_id
		if definition.see_through:
			_see_through[key] = true
		if definition.blocks_movement and structure.is_standing() and not (definition.is_door and structure.door_open):
			_blocking[key] = true
		elif not _static_edges.has(key):
			_blocking.erase(key)
		_announced[structure_id] = _work_share(structure)
		# Finished before it left memory but not completed: it still waits
		# for a clear edge.
		if structure.is_under_construction() and structure.construction_progress >= StructureInstance.FULL_PROGRESS:
			_awaiting[structure_id] = true
		if structure.burns_until_sec > 0 and fuel_units(structure) > 0:
			_burning[structure_id] = fuel_units(structure)
		if definition.holds_water() and structure.is_standing():
			_gardens[structure_id] = _garden_steps(garden_state(structure))
	if not in_last_cell.is_empty():
		cell_index.put_new_in_cell(in_last_cell, ENTITY_KIND_STRUCTURE, last_cell_id)


func _refresh_blocking(structure: StructureInstance, definition: StructureDefinition) -> void:
	var key: int = StructureGrid.slot_key(StructureGrid.slot_of(definition.placement, structure.tile, structure.rotation))
	if definition.blocks_movement and structure.is_standing() and not (definition.is_door and structure.door_open):
		_blocking[key] = true
	elif not _static_edges.has(key):
		_blocking.erase(key)


## True when the structure in an edge slot (if any) blocks movement now.
func _structure_blocks(key: int) -> bool:
	var structure: StructureInstance = _structures.get(_slots.get(key, ""), null)
	if structure == null:
		return false
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return definition != null and definition.is_edge() and definition.blocks_movement and structure.is_standing() and not (definition.is_door and structure.door_open)


## True when a slot is water or a tree, or an edge of one (F-34).
func _is_on_static(slot: Vector3i) -> bool:
	if slot.z == StructureGrid.Layer.TILE or slot.z == StructureGrid.Layer.FURNITURE:
		return is_static_tile(Vector2i(slot.x, slot.y))
	var edge_key: int = StructureGrid.slot_key(slot)
	if _static_edges.has(edge_key) and int(_static_edges[edge_key]) > int(_static_buildable.get(edge_key, 0)):
		return true
	var other: Vector2i = Vector2i(slot.x - 1, slot.y) if slot.z == StructureGrid.Layer.EDGE_LOW_X else Vector2i(slot.x, slot.y - 1)
	return is_static_tile(Vector2i(slot.x, slot.y)) or is_static_tile(other)


## True when a living player or a living zombie is closer than
## `blocker_clearance_m` to this edge slot. Only the zombies of the cells
## the edge (plus the clearance) touches are looked at.
func _is_entity_in_the_way(world: ServerWorld, slot: Vector3i) -> bool:
	var clearance: float = _settings.blocker_clearance_m
	if clearance <= 0.0:
		return false
	# The edge with `clearance` around it, as a box: whoever is in the way
	# stands in it. (A generated cell asks this for every wall piece: most
	# of the time nobody is near, and the box says so without a distance.)
	var ends: PackedVector2Array = grid.edge_ends(slot)
	var low: Vector2 = ends[0] - Vector2(clearance, clearance)
	var high: Vector2 = ends[1] + Vector2(clearance, clearance)
	for player_id: String in world.online_player_ids():
		var position: Vector3 = world.get_player(player_id).position
		if position.x < low.x or position.x > high.x or position.z < low.y or position.z > high.y:
			continue
		if not world.is_player_dead(player_id) and grid.distance_to_edge(position, slot) < clearance:
			return true
	var zombies: ZombieService = null
	# The cells the box touches (one, at a cell border up to four).
	var first: Vector2i = world.cell_coords_at(Vector3(low.x, 0.0, low.y))
	var last: Vector2i = world.cell_coords_at(Vector3(high.x, 0.0, high.y))
	for cell_x: int in range(first.x, last.x + 1):
		for cell_z: int in range(first.y, last.y + 1):
			var cell_id: String = world.cell_id_of(Vector2i(cell_x, cell_z))
			if world.cell_index.count_in_cell(cell_id, ZombieService.ENTITY_KIND_ZOMBIE) == 0:
				continue
			if zombies == null:
				zombies = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
				if zombies == null:
					return false
			for zombie_id: String in world.cell_index.entities_in_cell(cell_id, ZombieService.ENTITY_KIND_ZOMBIE):
				var zombie: ZombieState = zombies.get_zombie(zombie_id)
				if zombie != null and zombie.is_alive() and grid.distance_to_edge(zombie.position, slot) < clearance:
					return true
	return false


## Reading the structures of a save document has two halves. This one
## looks only at the document and the definitions (F-36: it can run on a
## worker thread, see cell_document_decoder); _take_decoded() looks at the
## world. Returns {"errors": PackedStringArray, "structures":
## Array[StructureInstance], and for each structure, at the same place,
## "keys": PackedInt64Array (its slot key), "slots": Array[Vector3i] and
## "definitions": Array[StructureDefinition] (F-37: so that the server
## thread does not work them out again)}; with errors the rest must not be
## used.
static func decode_structures(document: Dictionary, catalog: StructureCatalog, expected_version: int, context: String) -> Dictionary:
	var errors: PackedStringArray = []
	var structures: Array[StructureInstance] = []
	var keys: PackedInt64Array = []
	var slots: Array[Vector3i] = []
	var definitions: Array[StructureDefinition] = []
	var version: Variant = document.get("schema_version", null)
	if not ItemInstance.is_integer_value(version) or (int(version) != expected_version and int(version) != SCHEMA_VERSION_P3_4A):
		errors.append("%s: unsupported schema_version" % context)
		return {DECODED_ERRORS: errors, DECODED_STRUCTURES: structures, DECODED_KEYS: keys, DECODED_SLOTS: slots, DECODED_DEFINITIONS: definitions}
	var from_p3_4a: bool = int(version) == SCHEMA_VERSION_P3_4A
	var entries: Variant = document.get(KEY_STRUCTURES, null)
	if typeof(entries) != TYPE_ARRAY:
		errors.append("%s: structures must be an array" % context)
		return {DECODED_ERRORS: errors, DECODED_STRUCTURES: structures, DECODED_KEYS: keys, DECODED_SLOTS: slots, DECODED_DEFINITIONS: definitions}
	var seen_ids: Dictionary[String, bool] = {}
	var seen_slots: Dictionary[int, bool] = {}
	for entry: Variant in (entries as Array):
		var data: Variant = entry
		if from_p3_4a and typeof(entry) == TYPE_DICTIONARY:
			data = StructureInstance.upgrade_v1_entry(entry as Dictionary)
		var structure: StructureInstance = StructureInstance.from_dict(data as Dictionary) if typeof(data) == TYPE_DICTIONARY else null
		if structure == null:
			errors.append("%s: invalid structure entry" % context)
			continue
		var definition: StructureDefinition = catalog.get_definition(structure.definition_id)
		if definition == null:
			errors.append("%s: unknown definition %s for %s" % [context, structure.definition_id, structure.structure_id])
			continue
		if structure.health > definition.max_health or (structure.door_open and not definition.is_door):
			errors.append("%s: %s does not fit its definition" % [context, structure.structure_id])
			continue
		if not _is_construction_consistent(structure):
			errors.append("%s: %s has a progress that does not fit its state or its materials" % [context, structure.structure_id])
			continue
		var slot: Vector3i = StructureGrid.slot_of(definition.placement, structure.tile, structure.rotation)
		var key: int = StructureGrid.slot_key(slot)
		var second: int = _second_key(definition, structure)
		if seen_ids.has(structure.structure_id) or seen_slots.has(key) or seen_slots.has(second):
			errors.append("%s: duplicate id or slot %s" % [context, structure.structure_id])
			continue
		seen_ids[structure.structure_id] = true
		seen_slots[key] = true
		if second != NO_SLOT:
			seen_slots[second] = true
		structures.append(structure)
		keys.append(key)
		slots.append(slot)
		definitions.append(definition)
	return {DECODED_ERRORS: errors, DECODED_STRUCTURES: structures, DECODED_KEYS: keys, DECODED_SLOTS: slots, DECODED_DEFINITIONS: definitions}


## The half of reading saved structures that looks at the world (server
## thread): which of the decoded structures are new to it (their places in
## the decoded arrays). Adds the decoder's errors and, when `strict` (the
## world document), one for every structure whose id is already known or
## retired or whose slot is taken; otherwise (a cell document) such a
## structure is skipped and logged. With errors the result must not be used.
func _take_decoded(decoded: Dictionary, context: String, strict: bool, errors: PackedStringArray) -> PackedInt32Array:
	var restored: PackedInt32Array = []
	errors.append_array(decoded[DECODED_ERRORS] as PackedStringArray)
	var structures: Array[StructureInstance] = decoded[DECODED_STRUCTURES]
	var keys: PackedInt64Array = decoded[DECODED_KEYS]
	var definitions: Array[StructureDefinition] = decoded[DECODED_DEFINITIONS]
	var skipped: PackedStringArray = []
	for index: int in range(structures.size()):
		var structure: StructureInstance = structures[index]
		var key: int = keys[index]
		var known: bool = _structures.has(structure.structure_id) or _registry.has(structure.structure_id) or _registry.is_tombstoned(structure.structure_id)
		if known or _slots.has(key) or _slots.has(_second_key(definitions[index], structure)):
			if strict:
				errors.append("%s: duplicate or removed id, or taken slot: %s" % [context, structure.structure_id])
			else:
				skipped.append(structure.structure_id)
			continue
		restored.append(index)
	if errors.is_empty() and not skipped.is_empty():
		GameLogger.warning("building", "saved structures skipped: already in memory, removed, or their slot is taken", {"context": context, "structures": ", ".join(skipped), "operation": "restore"})
	return restored


## Records one event: the frame plus the structure's public row.
func _push_event(event_type: String, structure: StructureInstance, player_id: String, fields: Dictionary) -> Dictionary:
	mark_cell_save_dirty(structure.cell_id)
	var event: Dictionary = {"event_type": event_type, "world_time": _clock.world_time_sec, "player_id": player_id, "cell_id": structure.cell_id}
	event.merge(public_row(structure))
	event.merge(fields)
	if event_type != EVENT_REMOVED:
		_announced[structure.structure_id] = _work_share(structure)
	_record(event)
	return event


## Records one work event (no structure row: nothing about the structure
## changed).
func _push_work_event(event_type: String, player_id: String, structure_id: String, cell_id: String, reason: String) -> Dictionary:
	var event: Dictionary = {"event_type": event_type, "world_time": _clock.world_time_sec, "player_id": player_id, "cell_id": cell_id, KEY_STRUCTURE_ID: structure_id}
	if event_type == EVENT_WORK_STOPPED:
		event["reason"] = reason
	else:
		event[KEY_FOOD] = food_of(player_id)
	_record(event)
	return event


func _record(event: Dictionary) -> void:
	_events.append(event)
	while _events.size() > _settings.max_pending_events:
		_events.pop_front()
		dropped_event_count += 1


# ------------------------------------------------------------ construction

## True when the standing piece would stop movement on its edge.
func _blocks_when_standing(structure: StructureInstance, definition: StructureDefinition) -> bool:
	return definition != null and definition.blocks_movement and not (definition.is_door and structure.door_open)


## The state, the progress and the materials of a saved structure agree
## with each other.
static func _is_construction_consistent(structure: StructureInstance) -> bool:
	var progress: float = structure.construction_progress
	if structure.is_standing():
		return progress >= StructureInstance.FULL_PROGRESS
	if structure.construction_state == StructureInstance.State.BLUEPRINT and progress > StructureInstance.NO_PROGRESS:
		return false
	if structure.construction_state == StructureInstance.State.CONSTRUCTING and progress <= StructureInstance.NO_PROGRESS:
		return false
	return not structure.is_under_construction() or progress <= structure.material_share() + PROGRESS_TOLERANCE


## The carried stacks that hold what is `wanted` (item definition id -> units),
## in slot order, for InventoryService.take_items. What they do not hold stays
## in `wanted`.
func _takes_for(world: ServerWorld, player: PlayerState, wanted: Dictionary[String, int]) -> Array:
	var takes: Array = []
	for carried: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		var units: int = mini(carried.quantity, wanted.get(carried.definition_id, 0))
		if units <= 0:
			continue
		takes.append({InventoryService.OFFER_ITEM_ID: carried.item_instance_id, InventoryService.OFFER_QUANTITY: units})
		wanted[carried.definition_id] -= units
	return takes


## "" while the player can go on working on `structure`.
func _work_block_reason(world: ServerWorld, player_id: String, structure: StructureInstance) -> String:
	var blocked: String = _actor_block_reason(world, player_id)
	if not blocked.is_empty():
		return blocked
	if StructureGrid.flat_distance(world.get_player(player_id).position, _anchor_of(structure)) > _settings.work_range_m:
		return REASON_TOO_FAR
	return ""


## One tick of work: every worker that can still work adds
## action_delta * its handling multiplier seconds of work to its structure.
func _advance_work(world: ServerWorld, action_delta: float) -> void:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	for structure_id: String in _crews.keys():
		var structure: StructureInstance = _structures.get(structure_id, null)
		if structure != null and _is_fire(structure):
			_advance_cooking(world, structure, action_delta)
			continue
		var mends: bool = structure != null and structure.construction_state == StructureInstance.State.DAMAGED
		if structure == null or not (mends or structure.is_under_construction()):
			_release_crew(structure_id, STOP_REMOVED)
			continue
		var work_sec: float = 0.0
		# A copy: a worker that stops leaves the crew while it is looked at
		# (packed arrays are shared, not copied, when they are handed around).
		for player_id: String in _crews[structure_id].duplicate():
			var reason: String = _work_block_reason(world, player_id, structure)
			if not reason.is_empty():
				_stop_work(player_id, reason)
				continue
			# Work ability (wounds, fatigue) times the worker's own speed
			# (PlayerModifier.WORK_SPEED: clumsy hands).
			var worked_sec: float = action_delta * (survival.handling_multiplier(player_id) if survival != null else 1.0) * world.player_modifier(player_id, PlayerModifier.WORK_SPEED)
			if mends:
				_mend(world, structure, player_id, worked_sec)
			else:
				work_sec += worked_sec
		if work_sec > 0.0 and _crews.has(structure_id):
			_add_work(world, structure, work_sec)


## Adds `work_sec` seconds of work to a structure under construction, up to
## what its delivered materials allow (docs/04 §5).
func _add_work(world: ServerWorld, structure: StructureInstance, work_sec: float) -> void:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	var cap: float = structure.material_share()
	var progress: float = minf(structure.construction_progress + work_sec / definition.build_work_sec, cap)
	if progress > structure.construction_progress:
		structure.construction_progress = progress
		structure.last_modified_at = _clock.world_time_sec
		mark_cell_save_dirty(structure.cell_id)
	var started: bool = structure.construction_state == StructureInstance.State.BLUEPRINT and progress > StructureInstance.NO_PROGRESS
	if started:
		structure.construction_state = StructureInstance.State.CONSTRUCTING
		GameLogger.info("building", "construction started", {"entity_id": structure.structure_id, "definition_id": structure.definition_id})
	if progress >= StructureInstance.FULL_PROGRESS:
		var finishers: PackedStringArray = workers_of(structure.structure_id)
		_release_crew(structure.structure_id, STOP_FINISHED)
		_finish(world, structure, definition)
		_award_building_xp(world, structure, finishers)
	elif progress >= cap:
		# The materials ran out: the clients get the progress it stopped at.
		_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_PROGRESS})
		_release_crew(structure.structure_id, REASON_MATERIALS_MISSING)
	elif started or progress - float(_announced.get(structure.structure_id, StructureInstance.NO_PROGRESS)) >= _settings.progress_event_step:
		_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_PROGRESS})


## The work on `structure` is done: it is completed, unless it would block
## an edge somebody stands in (then it waits and is looked at again). True
## when it was completed.
func _finish(world: ServerWorld, structure: StructureInstance, definition: StructureDefinition) -> bool:
	if _blocks_when_standing(structure, definition) and _is_entity_in_the_way(world, _slot_of(structure)):
		if not _awaiting.has(structure.structure_id):
			_awaiting[structure.structure_id] = true
			GameLogger.info("building", "a finished structure waits for a clear edge", {"entity_id": structure.structure_id, "definition_id": structure.definition_id})
			_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_PROGRESS})
		return false
	var linked: ActionResult = _create_linked_container(world, structure, definition)
	if not linked.ok:
		if not _awaiting.has(structure.structure_id):
			_awaiting[structure.structure_id] = true
			GameLogger.warning("building", "a finished structure waits for its container", {"entity_id": structure.structure_id, "definition_id": structure.definition_id, "reason": linked.reason})
			_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_PROGRESS})
		return false
	_complete(structure, definition)
	return true


## Creates the definition-linked container exactly once. The structure owns
## the link and the container stores a backlink for save validation/debugging.
func _create_linked_container(world: ServerWorld, structure: StructureInstance, definition: StructureDefinition) -> ActionResult:
	if definition == null or definition.container_definition_id.is_empty():
		return ActionResult.success()
	var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	if containers == null:
		return ActionResult.failure(ContainerService.REASON_UNAVAILABLE)
	if not structure.container_id.is_empty():
		var existing: ContainerInstance = containers.get_container(structure.container_id)
		if existing != null and existing.structure_id == structure.structure_id:
			return ActionResult.success()
		return ActionResult.failure(ContainerService.REASON_UNKNOWN_CONTAINER)
	var created: ActionResult = containers.create_container(world, definition.container_definition_id, grid.slot_home(_slot_of(structure)), "", "structure/%s" % structure.structure_id, structure.structure_id)
	if created.ok:
		structure.container_id = str(created.event.get(ContainerService.KEY_CONTAINER_ID, ""))
	return created


func _linked_container_removal_reason(world: ServerWorld, structure: StructureInstance) -> String:
	if structure.container_id.is_empty():
		return ""
	var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	if containers == null:
		return ContainerService.REASON_UNAVAILABLE
	return containers.empty_removal_reason(world, structure.container_id, structure.structure_id)


## F-9: building experience for the players whose work finished a piece.
func _award_building_xp(world: ServerWorld, structure: StructureInstance, finishers: PackedStringArray) -> void:
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	if skills == null:
		return
	for player_id: String in finishers:
		var result: ActionResult = skills.record_structure_built(player_id)
		if not result.ok:
			GameLogger.warning("building", "building experience refused", {"entity_id": structure.structure_id, "player_id": player_id, "reason": result.reason, "operation": "award_building_xp"})


## Makes an unfinished structure a completed one. Returns the event.
func _complete(structure: StructureInstance, definition: StructureDefinition) -> Dictionary:
	_awaiting.erase(structure.structure_id)
	structure.construction_state = StructureInstance.State.COMPLETED
	structure.construction_progress = StructureInstance.FULL_PROGRESS
	structure.health = definition.max_health
	structure.last_modified_at = _clock.world_time_sec
	_refresh_blocking(structure, definition)
	_light(structure, definition)
	_start_garden(structure, definition)
	GameLogger.info("building", "structure completed", {"entity_id": structure.structure_id, "definition_id": structure.definition_id, "cell_id": structure.cell_id})
	return _push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_COMPLETED})


## Looks again at the finished structures that waited for a clear edge.
func _retry_completions(world: ServerWorld) -> void:
	for structure_id: String in _awaiting.keys():
		var structure: StructureInstance = _structures.get(structure_id, null)
		if structure == null or not structure.is_under_construction():
			_awaiting.erase(structure_id)
			continue
		_finish(world, structure, _catalog.get_definition(structure.definition_id))


## Stops the work of one player ({} when it was not working). When the last
## worker of a structure that is still being built or mended leaves, an event
## with its exact progress is recorded first, so the clients do not keep a value that
## is up to one progress step old.
func _stop_work(player_id: String, reason: String) -> Dictionary:
	var structure_id: String = _work_of.get(player_id, "")
	if structure_id.is_empty():
		return {}
	_work_of.erase(player_id)
	_cooking_kind.erase(player_id)
	_cooking_sec.erase(player_id)
	_mended.erase(player_id)
	_mended_for.erase(player_id)
	var crew: PackedStringArray = _crews.get(structure_id, PackedStringArray())
	var index: int = crew.find(player_id)
	if index >= 0:
		crew.remove_at(index)
	if crew.is_empty():
		_crews.erase(structure_id)
	else:
		_crews[structure_id] = crew
	var structure: StructureInstance = _structures.get(structure_id, null)
	var keeps_going: bool = reason != STOP_REMOVED and reason != STOP_UNLOADED and reason != STOP_FINISHED
	if structure != null and crew.is_empty() and keeps_going and (structure.is_under_construction() or structure.construction_state == StructureInstance.State.DAMAGED) and _work_share(structure) != float(_announced.get(structure_id, StructureInstance.NO_PROGRESS)):
		_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_PROGRESS if structure.is_under_construction() else CAUSE_REPAIRED})
	GameLogger.info("building", "work stopped", {"entity_id": structure_id, "player_id": player_id, "reason": reason})
	return _push_work_event(EVENT_WORK_STOPPED, player_id, structure_id, structure.cell_id if structure != null else "", reason)


# ------------------------------------------------------------ repair (docs/09 §15.4.2)

func _health_share(structure: StructureInstance) -> float:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return clampf(structure.health / definition.max_health, 0.0, 1.0) if definition != null and definition.max_health > 0.0 else 0.0


## How far what players work on here has come: the building, or the health of a
## damaged piece.
func _work_share(structure: StructureInstance) -> float:
	return _health_share(structure) if structure.construction_state == StructureInstance.State.DAMAGED else structure.construction_progress


## What a player still has to pay to have mended `more` (share of the whole
## health) on top of what it mended since it began.
func _mending_costs(world: ServerWorld, player_id: String, structure: StructureInstance, more: float) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = _catalog.get_definition(structure.definition_id).repair_costs(_mended.get(player_id, 0.0) + more)
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	if skills != null:
		costs = skills.reduced_costs(player_id, SkillService.SKILL_CONSTRUCTION, costs)
	var paid: Dictionary = _mended_for.get(player_id, {})
	for item_id: String in costs.keys():
		costs[item_id] -= int(paid.get(item_id, 0))
		if costs[item_id] <= 0:
			costs.erase(item_id)
	return costs


func _can_pay(world: ServerWorld, player_id: String, costs: Dictionary[String, int]) -> bool:
	var left: Dictionary[String, int] = costs.duplicate()
	_takes_for(world, world.get_player(player_id), left)
	return left.values().all(func(units: int) -> bool: return units == 0)


## One player's work of this tick on a damaged piece.
func _mend(world: ServerWorld, structure: StructureInstance, player_id: String, work_sec: float) -> void:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	if structure.construction_state != StructureInstance.State.DAMAGED:
		# Somebody else mended the last of it in this tick.
		return
	var share: float = minf(work_sec / definition.build_work_sec, 1.0 - _health_share(structure))
	var costs: Dictionary[String, int] = _mending_costs(world, player_id, structure, share)
	if not costs.is_empty():
		if not _can_pay(world, player_id, costs):
			_stop_work(player_id, REASON_MATERIALS_MISSING)
			return
		var paid: Dictionary = _mended_for.get_or_add(player_id, {})
		for item_id: String in costs:
			paid[item_id] = int(paid.get(item_id, 0)) + costs[item_id]
		var player: PlayerState = world.get_player(player_id)
		world.inventory.take_items(player.inventory_id, _takes_for(world, player, costs))
	_mended[player_id] = _mended.get(player_id, 0.0) + share
	structure.health = minf(structure.health + share * definition.max_health, definition.max_health)
	structure.last_modified_at = _clock.world_time_sec
	mark_cell_save_dirty(structure.cell_id)
	# (The slack: a sum of shares may end a few float bits short of the whole.)
	if _health_share(structure) >= 1.0 - PROGRESS_TOLERANCE:
		structure.health = definition.max_health
		structure.construction_state = StructureInstance.State.COMPLETED
		GameLogger.info("building", "structure mended", {"entity_id": structure.structure_id, "player_id": player_id})
		_push_event(EVENT_CHANGED, structure, player_id, {"cause": CAUSE_REPAIRED})
		_release_crew(structure.structure_id, STOP_FINISHED)
	elif _health_share(structure) - float(_announced.get(structure.structure_id, 0.0)) >= _settings.progress_event_step:
		_push_event(EVENT_CHANGED, structure, player_id, {"cause": CAUSE_REPAIRED})


# ------------------------------------------------------------ gardens (docs/09 §15.5.2)

## A finished bed is dry, a finished barrel empty.
func _start_garden(structure: StructureInstance, definition: StructureDefinition) -> void:
	if definition.holds_water():
		structure.dry_at_sec = floori(_clock.world_time_sec)
		_gardens[structure.structure_id] = Vector2i.ZERO


## x = growth in percent, y = waters of a standing bed or barrel; zero for every
## other piece.
func garden_state(structure: StructureInstance) -> Vector2i:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	if definition == null or not definition.holds_water() or not structure.is_standing():
		return Vector2i.ZERO
	var now: int = floori(_clock.world_time_sec)
	return Vector2i(FarmRules.growth_percent(structure, now), FarmRules.water_units(definition, structure, now))


static func _garden_steps(state: Vector2i) -> Vector2i:
	return Vector2i(state.x / GROWTH_STEP_PERCENT, state.y)


func _tell_garden(structure: StructureInstance, player_id: String) -> Dictionary:
	_gardens[structure.structure_id] = _garden_steps(garden_state(structure))
	return _push_event(EVENT_CHANGED, structure, player_id, {"cause": CAUSE_GARDEN})


## Tells what grew, dried up or filled since it was last told.
func _advance_gardens() -> void:
	for structure_id: String in _gardens:
		var structure: StructureInstance = _structures[structure_id]
		if _garden_steps(garden_state(structure)) != _gardens[structure_id]:
			_tell_garden(structure, "")


# ------------------------------------------------------------ fires (docs/09 §15.5.1)

func _is_fire(structure: StructureInstance) -> bool:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	return definition != null and definition.burns() and structure.is_standing()


## What one request may put into a fire: {fuel item: units}, {} = it is full.
func _missing_fuel(structure: StructureInstance, quantity: int) -> Dictionary[String, int]:
	var definition: StructureDefinition = _catalog.get_definition(structure.definition_id)
	var room: int = definition.fuel_capacity - fuel_units(structure)
	if room <= 0:
		return {}
	return {definition.fuel_item_id: mini(room, 1 if quantity == AS_MUCH_AS_NEEDED else quantity)}


func _add_fuel(structure: StructureInstance, definition: StructureDefinition, units: int) -> void:
	# (Rounded down: one unit in a cold fire is never counted as two.)
	structure.burns_until_sec = maxi(structure.burns_until_sec, floori(_clock.world_time_sec)) + units * definition.fuel_unit_sec
	_burning[structure.structure_id] = fuel_units(structure)


## A finished fire burns the fuel it was built of.
func _light(structure: StructureInstance, definition: StructureDefinition) -> void:
	if definition.burns():
		_add_fuel(structure, definition, mini(int(structure.inventory_costs.get(definition.fuel_item_id, 0)), definition.fuel_capacity))


## Tells what burnt up since the last tick; nobody cooks at a cold fire.
func _advance_fires() -> void:
	for structure_id: String in _burning.keys():
		var structure: StructureInstance = _structures[structure_id]
		var units: int = fuel_units(structure)
		if units == _burning[structure_id]:
			continue
		_burning[structure_id] = units
		_push_event(EVENT_CHANGED, structure, "", {"cause": CAUSE_FUEL})
		if units == 0:
			_burning.erase(structure_id)
			_release_crew(structure_id, REASON_FIRE_OUT)
			GameLogger.info("building", "a fire went out", {"entity_id": structure_id, "cell_id": structure.cell_id})


func _advance_cooking(world: ServerWorld, structure: StructureInstance, action_delta: float) -> void:
	for player_id: String in workers_of(structure.structure_id):
		var reason: String = _work_block_reason(world, player_id, structure)
		if reason.is_empty():
			reason = _cook(world, player_id, structure, action_delta)
		if not reason.is_empty():
			_stop_work(player_id, reason)


## One tick of one cook. "" while it goes on, else why it stops.
func _cook(world: ServerWorld, player_id: String, structure: StructureInstance, action_delta: float) -> String:
	var raw: ItemInstance = _raw_stack(world, player_id)
	if raw == null:
		return STOP_COOKED
	if food_of(player_id) != raw.definition_id:
		_cooking_kind[player_id] = raw.definition_id
		_cooking_sec[player_id] = 0.0
		# Whoever looks on sees the other food over the fire.
		_push_work_event(EVENT_WORK_STARTED, player_id, structure.structure_id, structure.cell_id, "")
	_cooking_sec[player_id] += action_delta
	var definition: ItemDefinition = world.inventory.definition_of(raw.item_instance_id)
	if _cooking_sec[player_id] < definition.cook_sec:
		return ""
	_cooking_sec[player_id] = 0.0
	var player: PlayerState = world.get_player(player_id)
	# Made in a pot of its own, not on the ground: a pickup by a server rule is
	# told to nobody (NetworkService announces requested pickups only), so the
	# other clients would keep seeing the food lie there.
	var pot: String = world.inventory.create_detached_inventory(1)
	var cooked: String = world.inventory.spawn_detached_item(pot, definition.cooked_item_id, 1)
	if cooked.is_empty():
		GameLogger.error("building", "cooked food could not be made", {"player_id": player_id, "definition_id": definition.cooked_item_id, "operation": "cook"})
		world.inventory.release_detached_inventory(pot)
		return STOP_COOKED
	world.inventory.take_items(player.inventory_id, [{InventoryService.OFFER_ITEM_ID: raw.item_instance_id, InventoryService.OFFER_QUANTITY: 1}])
	if not world.inventory.transfer_item(pot, cooked, player.inventory_id, 1).ok:
		# No free slot: it lies at the feet of the cook.
		world.inventory.drop_item(pot, cooked, world.cell_id_at(player.position), player.position)
	world.inventory.release_detached_inventory(pot)
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	if skills != null:
		skills.record_crafted(player_id, SkillCatalog.COOKING, skills.settings().cooking_xp_per_grilled_item)
	return ""


## The carried stack a player cooks from: of the kind it has over the fire,
## else the first that can be cooked (null = none).
func _raw_stack(world: ServerWorld, player_id: String) -> ItemInstance:
	var first: ItemInstance = null
	for item: ItemInstance in world.inventory.items_in_inventory(world.get_player(player_id).inventory_id):
		var definition: ItemDefinition = world.inventory.definition_of(item.item_instance_id)
		if definition == null or not definition.can_be_cooked():
			continue
		if item.definition_id == food_of(player_id):
			return item
		if first == null:
			first = item
	return first


## Stops everybody who works on one structure.
func _release_crew(structure_id: String, reason: String) -> void:
	# A copy: _stop_work takes each worker out of the crew it is walking.
	for player_id: String in workers_of(structure_id):
		_stop_work(player_id, reason)
