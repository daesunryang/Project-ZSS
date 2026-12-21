class_name BodyContainers
extends RefCounted
## The rules that tie bodies to their owners (corpse-loot, docs/09
## §15.3.6). User decisions (2026-12-19): "옷은 시체가 가지고 있게", "npc든
## 좀비든 죽으면 시체조사 가능 / 아이템 파밍가능", "전부 시체 안", "더 오래
## 남김" (10 minutes, provisional), "무작위로 조금".
##
## A body is a ContainerService body (create_body); this class decides when
## one is made, what goes into it and when it goes. It holds no state of
## its own: everything is in the container system and the zombie system,
## and both save it. Built and wired by ServerComposition, kept alive by the
## world (attach).
##
##   leave_player_body       SurvivalService.belongings_sink: everything the
##                           dying character carries (worn items included)
##                           goes into its body at the place of the death;
##                           the body shows the starting look with what is
##                           worn and is removed after
##                           ContainerSettings.player_body_remove_delay_sec
##                           (action time) with whatever is left inside.
##   on_player_zombie_spawned  the body got up: what is inside goes with the
##                           zombie (its carried inventory), the body goes.
##   leave_npc_body          NpcHealth.belongings_sink: the same for an NPC;
##   on_npc_rose / on_npc_body_removed  the body goes with the NPC's body.
##   on_zombie_killed        every zombie corpse is a body: what the zombie
##                           carried goes in; an ordinary zombie (not a
##                           person who turned) gets the loot table
##                           ContainerSettings.zombie_body_loot_table_id,
##                           rolled at the first search.
##   on_zombie_corpse_removed  the body goes with the corpse.
## A body that cannot be made (the cell is full of containers, a test world
## without the "body" definition) leaves everything on the ground as before
## (logged); the sinks then answer false.

const WORLD_META: String = "body_containers"

var _containers: ContainerService
var _zombies: ZombieService
var _settings: ContainerSettings
var _wardrobe: WardrobeService
var _grooming: GroomingService
var _world_ref: WeakRef = null


func _init(containers: ContainerService, zombies: ZombieService, settings: ContainerSettings, wardrobe: WardrobeService = null, grooming: GroomingService = null) -> void:
	_containers = containers
	_zombies = zombies
	_settings = settings if settings != null else ContainerSettings.new()
	_wardrobe = wardrobe
	_grooming = grooming


## The world keeps this object alive as long as it exists.
static func attach(world: ServerWorld, bodies: BodyContainers) -> void:
	bodies._world_ref = weakref(world)
	world.set_meta(WORLD_META, bodies)


# ------------------------------------------------------------ players

## Everything the dead player carries goes into its body. False when no
## body could be made: the caller then puts the belongings on the ground.
func leave_player_body(player_id: String) -> bool:
	var world: ServerWorld = _world()
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if state == null:
		return false
	var body: Dictionary = _body_data(ContainerInstance.BODY_KIND_PLAYER, player_id, state.yaw)
	var look: Dictionary = {}
	var appearance: Dictionary = {}
	if state.has_character():
		appearance = state.character.appearance.duplicate(true)
		if state.character.has_look():
			var checked: ActionResult = SurvivorLook.check_document(state.character.look)
			if checked.ok:
				look = checked.event["look"]
	body[ContainerInstance.BODY_LOOK] = look
	body[ContainerInstance.BODY_WORN] = _wardrobe.worn_pairs(player_id) if _wardrobe != null else {}
	body[ContainerInstance.BODY_WEAR] = _grooming.visible_document(player_id) if _grooming != null else {}
	body[ContainerInstance.BODY_APPEARANCE] = appearance
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, state.character_generation)
	var remove_at: float = world.clock.action_time_sec + _settings.player_body_remove_delay_sec
	return not _make_body(world, state.position, body, key, state.inventory_id, "", remove_at).is_empty()


## ZombieService.player_zombie_spawned: the body of that character of the
## player got up as `zombie_id`, wearing what is still inside.
func on_player_zombie_spawned(player_id: String, character_generation: int, zombie_id: String) -> void:
	var world: ServerWorld = _world()
	if world == null:
		return
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, character_generation)
	var body: ContainerInstance = _containers.get_container(_containers.container_id_of_source(key))
	if body != null:
		_zombies.set_risen_detail(zombie_id, _containers.public_body(body)[ContainerInstance.BODY_LOOK])
	_into_zombie(world, key, zombie_id)


# ------------------------------------------------------------ NPCs

## Everything the dead NPC carries goes into its body (NpcHealth). False
## when no body could be made.
func leave_npc_body(npc_id: String) -> bool:
	var world: ServerWorld = _world()
	var npcs: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService if world != null else null
	var npc: NpcState = npcs.get_npc(npc_id) if npcs != null else null
	if npc == null:
		return false
	var carried: NpcBehaviourState = npc.component(NpcBehaviourState.COMPONENT_ID) as NpcBehaviourState
	var inventory_id: String = carried.inventory_id if carried != null else ""
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_NPC, npc_id)
	return not _make_body(world, npc.position, _body_data(ContainerInstance.BODY_KIND_NPC, npc_id, npc.yaw), key, inventory_id, "", ContainerInstance.NO_REMOVE_TIME).is_empty()


func on_npc_rose(npc_id: String, zombie_id: String) -> void:
	var world: ServerWorld = _world()
	if world != null:
		_into_zombie(world, ContainerService.body_source_key(ContainerInstance.BODY_KIND_NPC, npc_id), zombie_id)


func on_npc_body_removed(npc_id: String) -> void:
	_remove(ContainerService.body_source_key(ContainerInstance.BODY_KIND_NPC, npc_id), "npc_body_removed")


# ------------------------------------------------------------ zombies

## ZombieService.zombie_killed: the corpse is a body.
func on_zombie_killed(zombie_id: String) -> void:
	var world: ServerWorld = _world()
	var zombie: ZombieState = _zombies.get_zombie(zombie_id) if world != null else null
	if zombie == null:
		return
	var carried: String = _zombies.take_carried_inventory(zombie_id)
	# A person who turned carries what it had; only ordinary zombies are
	# rolled for (user: "무작위로 조금").
	var person: bool = ZombieLook.ORIGINS.has(str(zombie.look.get(ZombieLook.KEY_ORIGIN, "")))
	var table: String = "" if person or not _containers.has_loot_table(_settings.zombie_body_loot_table_id) else _settings.zombie_body_loot_table_id
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id)
	var body: Dictionary = _body_data(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id, zombie.yaw)
	# A turned player's body loses a worn piece that is taken out (CL-07).
	if not zombie.worn_look.is_empty() and ZombieLook.has_detail(zombie.look):
		body.merge(zombie.worn_look.duplicate(true))
	_make_body(world, zombie.position, body, key, carried, table, ContainerInstance.NO_REMOVE_TIME)
	if not carried.is_empty():
		world.inventory.destroy_detached_inventory(carried)


func on_zombie_corpse_removed(zombie_id: String) -> void:
	_remove(ContainerService.body_source_key(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id), "corpse_removed")


# ------------------------------------------------------------ internals

func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


func _body_data(kind: String, owner_id: String, yaw: float) -> Dictionary:
	return {ContainerInstance.BODY_KIND: kind, ContainerInstance.BODY_OWNER_ID: owner_id, ContainerInstance.BODY_YAW: wrapf(yaw, -PI, PI)}


## Makes the body and moves every stack of `from_inventory_id` ("" = none)
## into it. Returns the body's container id, "" when it could not be made
## (then nothing moved: the caller leaves the belongings on the ground). A
## stack that does not fit goes on the ground beside it (logged).
func _make_body(world: ServerWorld, position: Vector3, body: Dictionary, source_key: String, from_inventory_id: String, loot_table_id: String, remove_at: float) -> String:
	var at: Vector3 = world.clamp_to_world(position)
	var held: Array[ItemInstance] = world.inventory.items_in_inventory(from_inventory_id) if not from_inventory_id.is_empty() else ([] as Array[ItemInstance])
	var slots: int = maxi(world.inventory.capacity_of(from_inventory_id) if not from_inventory_id.is_empty() else 0, held.size())
	var made: ActionResult = _containers.create_body(world, at, slots, body, source_key, loot_table_id, remove_at)
	if not made.ok:
		GameLogger.warning("containers", "body not made; belongings stay on the ground", {"source": source_key, "reason": made.reason, "operation": "make_body"})
		if not held.is_empty():
			world.inventory.drop_all_items(from_inventory_id, world.cell_id_at(at), at)
		return ""
	var container_id: String = str(made.event.get(ContainerService.KEY_CONTAINER_ID, ""))
	var into: String = _containers.get_container(container_id).inventory_id
	if _move_all(world, from_inventory_id, into, source_key) > 0:
		world.inventory.drop_all_items(from_inventory_id, world.cell_id_at(at), at)
	# Its look shows the worn items only now that they are inside.
	if not (body.get(ContainerInstance.BODY_LOOK, {}) as Dictionary).is_empty() and not held.is_empty():
		_containers.refresh_body_row(container_id)
	return container_id


## The body's items become the zombie's carried inventory and the body goes.
func _into_zombie(world: ServerWorld, source_key: String, zombie_id: String) -> void:
	var container_id: String = _containers.container_id_of_source(source_key)
	if container_id.is_empty() or not _zombies.has_zombie(zombie_id):
		return
	var body: ContainerInstance = _containers.get_container(container_id)
	var carried: String = world.inventory.create_detached_inventory(body.slot_count)
	# The worn-item -> option link goes with the items (docs/15 CL-07).
	var worn_look: Dictionary = {}
	if not (body.body.get(ContainerInstance.BODY_LOOK, {}) as Dictionary).is_empty():
		worn_look = {ContainerInstance.BODY_LOOK: body.body[ContainerInstance.BODY_LOOK], ContainerInstance.BODY_WORN: body.body.get(ContainerInstance.BODY_WORN, {})}
	if carried.is_empty() or not _zombies.give_carried_inventory(zombie_id, carried, worn_look):
		GameLogger.error("containers", "a risen body's items stay in the body", {"entity_id": container_id, "zombie_id": zombie_id, "operation": "into_zombie"})
		return
	_move_all(world, body.inventory_id, carried, source_key)
	_containers.remove_body(world, container_id, "rose")
	GameLogger.info("containers", "a body rose with its items", {"entity_id": container_id, "zombie_id": zombie_id, "items": world.inventory.items_in_inventory(carried).size()})


func _remove(source_key: String, cause: String) -> void:
	var world: ServerWorld = _world()
	var container_id: String = _containers.container_id_of_source(source_key)
	if world != null and not container_id.is_empty():
		_containers.remove_body(world, container_id, cause)


## Moves every stack of one inventory into another. Returns how many did not
## move (logged).
func _move_all(world: ServerWorld, from_inventory_id: String, to_inventory_id: String, source_key: String) -> int:
	if from_inventory_id.is_empty():
		return 0
	var left: int = 0
	for item: ItemInstance in world.inventory.items_in_inventory(from_inventory_id):
		var moved: ActionResult = world.inventory.transfer_item(from_inventory_id, item.item_instance_id, to_inventory_id, item.quantity)
		if not moved.ok:
			left += 1
			GameLogger.warning("containers", "a stack did not move into the body", {"source": source_key, "item_instance_id": item.item_instance_id, "reason": moved.reason, "operation": "move_all"})
	return left
