class_name CraftingService
extends ServerSystem
## Players make things from what they carry (F-8, docs/09 §14.33), repair
## what is worn with it (F-10) and take guns apart (F-18). System id
## "crafting"; the last system with a step (ServerComposition), so that it sees
## what this tick did to whoever is at work. Another system can have such a
## work done and finish it itself (start_work: FarmingService).
##
## A request names a recipe, and the item when it is to be repaired or taken apart: which
## fire or workbench and which stacks are used is decided here. A repair takes fewer
## materials at a higher repair level (SkillService.reduced_costs, the level
## at the start), gives CraftingRules.REPAIR_SHARE of the durability back and
## can be done again and again. What is taken apart leaves; the parts come, and what was
## in and on it (FirearmService.contents_of). The work goes on by itself, `handling_multiplier` *
## PlayerModifier.WORK_SPEED seconds of work a second (like building), until
## it is done or something in _stop_reason() ends it. Nothing is used up
## before it is done; then the materials leave and the result arrives in one
## transaction. A stopped work starts from the beginning.
##
## Refusals of try_start, first failure wins: not_online, player_dead,
## player_resting, player_prone, unknown_recipe (also a recipe that needs an
## item without one, or the reverse), already_crafting, busy (another work of
## _other_work), then what CraftingRules.missing or missing_for_item names.
##
## Rows (rows(), drain_events(), ActionResult.event; JSON-safe):
##   {player_id, recipe_id, place_id (the fire or workbench, "" = anywhere),
##   done (0..1), left_sec (at the speed of now), reason}
## An event with recipe_id "" says that the player's work ended, and why.
## While it goes on an event follows only when the speed changed.
##
## Nothing is saved: after a restart the materials are still there.

const SYSTEM_ID: String = "crafting"

const REASON_UNKNOWN_RECIPE: String = "unknown_recipe"
const REASON_ALREADY_CRAFTING: String = "already_crafting"
const REASON_NOT_CRAFTING: String = "not_crafting"
const REASON_BUSY: String = "busy"
## Why a work ended, besides the refusals above.
const STOP_FINISHED: String = "finished"
const STOP_STOPPED: String = "stopped"
const STOP_MOVED: String = "moved"
const STOP_INTERRUPTED: String = "interrupted"
const STOP_SWITCHED: String = "switched"

## How far the player may shift without stopping. PROVISIONAL (docs/15 §56).
const MOVE_TOLERANCE_M: float = 0.5
## A smaller change of the working speed is not told.
const TOLD_SPEED_STEP: float = 0.05
const MIN_SPEED: float = 0.01
## Undrained events kept for the network layer; the oldest are dropped.
const MAX_PENDING_EVENTS: int = 256


class Work extends RefCounted:
	var recipe: RecipeDefinition = null
	## The item that is repaired or taken apart, "" = something is made.
	var item_id: String = ""
	## The fire or the workbench it is done at, "" = anywhere.
	var place_id: String = ""
	var from: Vector3 = Vector3.ZERO
	var done_sec: float = 0.0
	## Seconds of work a second, as last told.
	var speed: float = 1.0
	var hurt: bool = false
	## start_work(): what it comes to.
	var finish: Callable = Callable()


var _recipes: RecipeCatalog
## player_id -> what it is making.
var _works: Dictionary[String, Work] = {}
## Inventories that changed since the last step: only their materials are
## counted again (counting goes through every item of the world).
var _changed: Dictionary[String, bool] = {}
var _events: Array[Dictionary] = []


func _init(recipes: RecipeCatalog) -> void:
	_recipes = recipes


func get_system_id() -> String:
	return SYSTEM_ID


func try_start(world: ServerWorld, player_id: String, recipe_id: String, item_id: String = "") -> ActionResult:
	var recipe: RecipeDefinition = _recipes.get_recipe(recipe_id)
	var reason: String = _block_reason(world, player_id)
	if reason.is_empty():
		if recipe == null or recipe.needs_item() == item_id.is_empty():
			reason = REASON_UNKNOWN_RECIPE
		elif _works.has(player_id):
			reason = REASON_ALREADY_CRAFTING
		elif _other_work(world, player_id):
			reason = REASON_BUSY
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var work: Work = Work.new()
	work.recipe = recipe
	work.item_id = item_id
	if not item_id.is_empty():
		work.recipe = recipe.duplicate()
		work.recipe.ingredients = _skills(world).reduced_costs(player_id, recipe.skill_id, recipe.ingredients)
	var from: Vector3 = world.get_player(player_id).position
	if recipe.needs_fire:
		work.place_id = _building(world).nearest_burning_fire(from)
	elif recipe.needs_bench:
		work.place_id = _building(world).nearest_workbench(from)
	return _begin(world, player_id, work)


## A work of another system at `place_id`. `recipe` says what it needs, how long
## it takes and what is learned; it is in no catalog and has no result.
## `finish` (world, player id, recipe) -> String does what it comes to and uses
## up the ingredients; "" = done, else why it came to nothing.
func start_work(world: ServerWorld, player_id: String, recipe: RecipeDefinition, place_id: String, finish: Callable) -> ActionResult:
	var reason: String = _block_reason(world, player_id)
	if reason.is_empty() and _works.has(player_id):
		reason = REASON_ALREADY_CRAFTING
	elif reason.is_empty() and _other_work(world, player_id):
		reason = REASON_BUSY
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var work: Work = Work.new()
	work.recipe = recipe
	work.place_id = place_id
	work.finish = finish
	return _begin(world, player_id, work)


func try_stop(world: ServerWorld, player_id: String) -> ActionResult:
	if world == null or not world.is_online(player_id):
		return ActionResult.failure(ServerWorld.REASON_NOT_ONLINE)
	if not _works.has(player_id):
		return ActionResult.failure(REASON_NOT_CRAFTING)
	return ActionResult.success(_end(player_id, STOP_STOPPED))


## One row for everybody who is at work (the join snapshot).
func rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for player_id: String in _works:
		result.append(_row(player_id, _works[player_id]))
	return result


## Returns and clears the events recorded since the previous call (oldest
## first). At most MAX_PENDING_EVENTS are kept between calls.
func drain_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


## Hooks connected by ServerComposition: a hit interrupts the work, and a
## change of the player's inventory has the materials looked at again. Both
## take effect in this tick's step.
func on_player_damaged(player_id: String) -> void:
	if _works.has(player_id):
		_works[player_id].hurt = true


func on_inventory_transaction(event: Dictionary) -> void:
	for part: Dictionary in [event] + Array(event.get("sides", [])):
		for key: String in ["inventory_id", "from_inventory_id", "to_inventory_id"]:
			_changed[str(part.get(key, ""))] = true


# ------------------------------------------------------------ ServerSystem

func step(world: ServerWorld, action_delta: float, _world_delta: float) -> void:
	var changed: Dictionary[String, bool] = _changed
	_changed = {}
	for player_id: String in _works.keys():
		var work: Work = _works[player_id]
		var reason: String = _stop_reason(world, player_id, work, changed)
		if not reason.is_empty():
			_end(player_id, reason)
			continue
		var speed: float = _speed_of(world, player_id)
		work.done_sec += action_delta * speed
		if work.done_sec >= work.recipe.work_sec:
			_finish(world, player_id, work)
		elif absf(speed - work.speed) > TOLD_SPEED_STEP:
			work.speed = speed
			_push_event(_row(player_id, work))


## A player who comes back, or starts a new character, is not at work.
func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_end(player_id, ServerWorld.REASON_NOT_ONLINE)


func on_character_started(_world: ServerWorld, player_id: String) -> void:
	_end(player_id, SurvivalService.REASON_PLAYER_DEAD)


# ------------------------------------------------------------ helpers

func _begin(world: ServerWorld, player_id: String, work: Work) -> ActionResult:
	var reason: String = _missing(world, player_id, work)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	work.from = world.get_player(player_id).position
	work.speed = _speed_of(world, player_id)
	_works[player_id] = work
	GameLogger.info("crafting", "started", {"player_id": player_id, "recipe_id": work.recipe.recipe_id, "entity_id": work.place_id, "item_id": work.item_id})
	return ActionResult.success(_push_event(_row(player_id, work)))


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _skills(world: ServerWorld) -> SkillService:
	return world.get_system(SkillService.SYSTEM_ID) as SkillService


## "" when the player can use its hands. Lying prone is no way to work: a
## hidden player would make things in safety.
func _block_reason(world: ServerWorld, player_id: String) -> String:
	if world == null or not world.is_online(player_id) or world.get_player(player_id) == null:
		return ServerWorld.REASON_NOT_ONLINE
	return world.player_attack_block_reason(player_id)


func _stop_reason(world: ServerWorld, player_id: String, work: Work, changed: Dictionary[String, bool]) -> String:
	var blocked: String = _block_reason(world, player_id)
	if not blocked.is_empty():
		return blocked
	if work.hurt:
		return STOP_INTERRUPTED
	if StructureGrid.flat_distance(world.get_player(player_id).position, work.from) > MOVE_TOLERANCE_M:
		return STOP_MOVED
	if _other_work(world, player_id):
		return STOP_SWITCHED
	if changed.has(world.get_player(player_id).inventory_id):
		return _missing(world, player_id, work)
	return CraftingRules.missing_place(work.recipe, _is_at_place(world, work))


## Whether the fire it is done at still burns, or the workbench still stands.
func _is_at_place(world: ServerWorld, work: Work) -> bool:
	return _building(world).is_burning(work.place_id) or _building(world).is_workbench(work.place_id)


func _missing(world: ServerWorld, player_id: String, work: Work) -> String:
	var items: Array[ItemInstance] = world.inventory.items_in_inventory(world.get_player(player_id).inventory_id)
	var at_place: bool = _is_at_place(world, work)
	return CraftingRules.missing(work.recipe, CraftingRules.carried_of(items), at_place) if work.item_id.is_empty() else CraftingRules.missing_for_item(work.recipe, items, work.item_id, at_place)


## True while the player does something else with its hands. Asked instead of
## announced: none of these systems knows this one.
func _other_work(world: ServerWorld, player_id: String) -> bool:
	var trade: TradeSession = (world.get_system(TradeService.SYSTEM_ID) as TradeService).session_of(player_id)
	var guns: FirearmService = world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	return (
		not _building(world).work_of(player_id).is_empty()
		or (world.get_system(ContainerService.SYSTEM_ID) as ContainerService).session_phase(player_id) != ContainerService.PHASE_NONE
		or (trade != null and trade.phase == TradeSession.PHASE_OPEN)
		or guns.is_reloading(player_id) or guns.is_fitting(player_id) or guns.cooldown_remaining(player_id) > 0.0
		or (world.get_system(CombatService.SYSTEM_ID) as CombatService).cooldown_remaining(player_id) > 0.0
		or (world.get_system(GrenadeService.SYSTEM_ID) as GrenadeService).cooldown_remaining(player_id) > 0.0
	)


## Seconds of work this player does in one second.
func _speed_of(world: ServerWorld, player_id: String) -> float:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	return maxf(survival.handling_multiplier(player_id) * world.player_modifier(player_id, PlayerModifier.WORK_SPEED), MIN_SPEED)


func _finish(world: ServerWorld, player_id: String, work: Work) -> void:
	var recipe: RecipeDefinition = work.recipe
	if work.finish.is_valid():
		var failure: String = work.finish.call(world, player_id, recipe)
		if failure.is_empty():
			_skills(world).record_crafted(player_id, recipe.skill_id, recipe.xp)
		_end(player_id, STOP_FINISHED if failure.is_empty() else failure)
		return
	var is_done: bool
	if work.item_id.is_empty():
		is_done = _make(world, player_id, recipe)
	else:
		is_done = _repair(world, player_id, work) if recipe.dismantles.is_empty() else _dismantle(world, player_id, work)
	if not is_done:
		GameLogger.error("crafting", "the result could not be made", {"player_id": player_id, "recipe_id": recipe.recipe_id, "item_id": work.item_id, "operation": "finish"})
		_end(player_id, CraftingRules.REASON_MATERIALS_MISSING)
		return
	_skills(world).record_crafted(player_id, recipe.skill_id, recipe.xp)
	_end(player_id, STOP_FINISHED)


## The materials leave and the thing lasts longer. False: nothing changed.
func _repair(world: ServerWorld, player_id: String, work: Work) -> bool:
	var bag: String = world.get_player(player_id).inventory_id
	var item: ItemInstance = world.inventory.get_item(work.item_id)
	return item != null and world.inventory.take_items(bag, CraftingRules.materials_of(work.recipe, world.inventory.items_in_inventory(bag))).ok and world.inventory.set_item_condition(bag, work.item_id, CraftingRules.repaired(item.condition)).ok


## The gun leaves; its parts and what was in and on it come. False: nothing
## changed.
func _dismantle(world: ServerWorld, player_id: String, work: Work) -> bool:
	var player: PlayerState = world.get_player(player_id)
	var guns: FirearmService = world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	var gun: ItemInstance = world.inventory.get_item(work.item_id)
	if gun == null:
		return false
	var back: Dictionary[String, int] = guns.contents_of(gun)
	back[work.recipe.result_id] = work.recipe.result_quantity
	if not world.inventory.take_items(player.inventory_id, [{InventoryService.OFFER_ITEM_ID: work.item_id, InventoryService.OFFER_QUANTITY: 1}]).ok:
		return false
	world.give_items(player, back)
	return true


## The materials leave and the result arrives. False: nothing changed.
func _make(world: ServerWorld, player_id: String, recipe: RecipeDefinition) -> bool:
	var player: PlayerState = world.get_player(player_id)
	var gives: Array = CraftingRules.materials_of(recipe, world.inventory.items_in_inventory(player.inventory_id))
	var condition: float = ItemInstance.MAX_UNIT_VALUE
	for give: Dictionary in gives:
		var material: ItemInstance = world.inventory.get_item(str(give[InventoryService.OFFER_ITEM_ID]))
		if material.definition_id == recipe.wear_from:
			condition = minf(condition, material.condition)
	# Made on a bench nobody sees, not on the ground: a pickup by a server rule
	# is told to nobody (see BuildingService._cook). Slots for what comes back.
	var bench: String = world.inventory.create_detached_inventory(gives.size() + 1)
	var made: String = world.inventory.spawn_detached_item(bench, recipe.result_id, recipe.result_quantity)
	if gives.is_empty() or made.is_empty():
		world.inventory.destroy_detached_inventory(bench)
		return false
	world.inventory.set_item_condition(bench, made, condition)
	var result: Array = [{InventoryService.OFFER_ITEM_ID: made, InventoryService.OFFER_QUANTITY: recipe.result_quantity}]
	if not world.inventory.exchange_items(player.inventory_id, gives, bench, result).ok:
		# No free slot even without the materials: it lies at the player's feet.
		if world.inventory.drop_item(bench, made, world.cell_id_at(player.position), player.position).ok:
			world.inventory.take_items(player.inventory_id, gives)
		else:
			GameLogger.error("crafting", "no place for the result", {"player_id": player_id, "recipe_id": recipe.recipe_id, "operation": "finish"})
	# The materials that came to the bench whole are gone for good.
	world.inventory.destroy_detached_inventory(bench)
	return true


func _row(player_id: String, work: Work) -> Dictionary:
	return {
		"player_id": player_id,
		"recipe_id": work.recipe.recipe_id,
		"place_id": work.place_id,
		"done": work.done_sec / work.recipe.work_sec,
		"left_sec": (work.recipe.work_sec - work.done_sec) / work.speed,
		"reason": "",
	}


## Ends a player's work and tells why. {} when it was not at work.
func _end(player_id: String, reason: String) -> Dictionary:
	if not _works.has(player_id):
		return {}
	var recipe_id: String = _works[player_id].recipe.recipe_id
	_works.erase(player_id)
	GameLogger.info("crafting", "ended", {"player_id": player_id, "recipe_id": recipe_id, "reason": reason})
	return _push_event({"player_id": player_id, "recipe_id": "", "place_id": "", "done": 0.0, "left_sec": 0.0, "reason": reason})


func _push_event(row: Dictionary) -> Dictionary:
	_events.append(row)
	if _events.size() > MAX_PENDING_EVENTS:
		_events.pop_front()
	return row
