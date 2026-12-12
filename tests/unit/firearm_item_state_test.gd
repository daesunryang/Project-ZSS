extends TestCase
## F-17: a gun's loaded rounds are state of its ItemInstance. They are saved,
## validated, and follow the gun wherever the inventory moves it: put down,
## picked up, handed over, put into a container, traded, saved and loaded.

const PICKUP_RANGE: float = 3.0
const GUN: String = "gun_test"
const AMMO: String = "ammo_test"
const CELL: String = "cell_0_0"
const HERE: Vector3 = Vector3(1, 0, 1)
const ROUNDS: int = 7
const CONDITION: float = 0.5
const CAPACITY: int = 4

var _catalog: ItemCatalog = null
var _service: InventoryService = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_catalog = ItemCatalog.new()
	for row: Array in [[GUN, 1], [AMMO, 5]]:
		var definition: ItemDefinition = ItemDefinition.new()
		definition.definition_id = row[0]
		definition.max_stack = row[1]
		_catalog.add(definition)
	_service = _new_service()


func after_each() -> void:
	GameLogger.set_capture(false)


func _new_service() -> InventoryService:
	return InventoryService.new(_catalog, EntityIdGenerator.new(), EntityRegistry.new(), PICKUP_RANGE)


## A loaded, worn gun carried in a new inventory: [inventory id, item id].
func _carried_gun() -> Array:
	var inventory_id: String = _service.create_inventory(CAPACITY)
	var gun_id: String = _service.spawn_world_item(GUN, 1, CELL, HERE)
	assert_true(_service.try_pickup(inventory_id, gun_id, HERE).ok)
	assert_true(_service.set_item_firearm_state(inventory_id, gun_id, ROUNDS, CONDITION).ok)
	return [inventory_id, gun_id]


func _assert_gun(service: InventoryService, gun_id: String, where: String) -> void:
	var item: ItemInstance = service.get_item(gun_id)
	assert_not_null(item, where)
	if item != null:
		assert_eq(item.loaded_rounds, ROUNDS, where + ": rounds")
		assert_eq(item.condition, CONDITION, where + ": wear")


func test_loaded_rounds_are_saved_only_when_there_are_some() -> void:
	var gun: Array = _carried_gun()
	var item: ItemInstance = _service.get_item(gun[1])
	var data: Dictionary = item.to_dict()
	assert_eq(data[ItemInstance.KEY_LOADED_ROUNDS], ROUNDS)
	assert_eq(ItemInstance.validate_dict(data).size(), 0)
	assert_eq(ItemInstance.from_dict(JSON.parse_string(JSON.stringify(data))).loaded_rounds, ROUNDS, "through JSON")
	# An item without rounds keeps the dictionary it always had, and data
	# saved before guns existed still loads (schema_version stays 1).
	assert_true(_service.set_item_firearm_state(gun[0], gun[1], 0, CONDITION).ok)
	var empty: Dictionary = item.to_dict()
	assert_false(empty.has(ItemInstance.KEY_LOADED_ROUNDS))
	assert_eq(empty["schema_version"], 1)
	assert_eq(ItemInstance.from_dict(empty).loaded_rounds, 0)
	for bad: Variant in [-1, 1.5, "3", null, [2]]:
		var broken: Dictionary = empty.duplicate()
		broken[ItemInstance.KEY_LOADED_ROUNDS] = bad
		assert_true(ItemInstance.validate_dict(broken).size() > 0, "refused: %s" % str(bad))
		assert_null(ItemInstance.from_dict(broken))


func test_items_with_different_rounds_are_not_the_same() -> void:
	var first: ItemInstance = ItemInstance.new()
	var second: ItemInstance = ItemInstance.new()
	assert_true(first.has_same_state(second))
	second.loaded_rounds = 1
	assert_false(first.has_same_state(second), "they never share a stack")
	second.condition = CONDITION
	first.copy_state_from(second)
	assert_eq(first.loaded_rounds, 1)
	assert_eq(first.condition, CONDITION)
	assert_true(first.has_same_state(second))


func test_set_item_firearm_state_checks_its_input() -> void:
	var gun: Array = _carried_gun()
	var other: String = _service.create_inventory(CAPACITY)
	var lying: String = _service.spawn_world_item(GUN, 1, CELL, HERE)
	var events: Array[Dictionary] = []
	_service.transaction_committed.connect(func(event: Dictionary) -> void: events.append(event))
	assert_eq(_service.set_item_firearm_state("inventory_999999", gun[1], 1, 1.0).reason, InventoryService.REASON_UNKNOWN_INVENTORY)
	assert_eq(_service.set_item_firearm_state(gun[0], "item_999999", 1, 1.0).reason, InventoryService.REASON_UNKNOWN_ITEM)
	assert_eq(_service.set_item_firearm_state(other, gun[1], 1, 1.0).reason, InventoryService.REASON_NOT_IN_INVENTORY)
	assert_eq(_service.set_item_firearm_state(gun[0], lying, 1, 1.0).reason, InventoryService.REASON_NOT_IN_INVENTORY)
	for condition: float in [NAN, INF, -0.1, 1.1]:
		assert_eq(_service.set_item_firearm_state(gun[0], gun[1], 1, condition).reason, InventoryService.REASON_BAD_CONDITION)
	assert_eq(_service.set_item_firearm_state(gun[0], gun[1], -1, 1.0).reason, InventoryService.REASON_BAD_LOADED_ROUNDS)
	assert_true(_service.set_item_firearm_state(gun[0], gun[1], ROUNDS, CONDITION).ok, "what it already is")
	assert_eq(events.size(), 0, "nothing changed, nothing announced")
	_assert_gun(_service, gun[1], "after the refusals")
	var changed: ActionResult = _service.set_item_firearm_state(gun[0], gun[1], ROUNDS - 1, CONDITION)
	assert_true(changed.ok)
	assert_eq(events.size(), 1)
	assert_eq(events[0]["event_type"], InventoryService.EVENT_ITEM_STATE_CHANGED)
	assert_eq(events[0]["loaded_rounds"], ROUNDS - 1)
	assert_eq(events[0]["item_instance_id"], gun[1])


func test_the_rounds_follow_the_gun_through_every_move() -> void:
	var gun: Array = _carried_gun()
	var mine: String = gun[0]
	var gun_id: String = gun[1]
	var theirs: String = _service.create_inventory(CAPACITY)
	var crate: String = _service.create_detached_inventory(CAPACITY)
	assert_true(_service.drop_item(mine, gun_id, CELL, HERE).ok)
	_assert_gun(_service, gun_id, "put down")
	# The cell document (a streamed-out cell) keeps them.
	var cell_restored: InventoryService = _new_service()
	assert_eq(cell_restored.restore_cell_snapshot(CELL, JSON.parse_string(JSON.stringify(_service.cell_snapshot(CELL)))).size(), 0)
	_assert_gun(cell_restored, gun_id, "cell document")
	assert_true(_service.try_pickup(theirs, gun_id, HERE).ok)
	_assert_gun(_service, gun_id, "picked up")
	assert_true(_service.transfer_item(theirs, gun_id, mine, 1).ok)
	_assert_gun(_service, gun_id, "handed over")
	assert_true(_service.transfer_item(mine, gun_id, crate, 1).ok)
	_assert_gun(_service, gun_id, "in a container")
	assert_true(JSON.stringify(_service.detached_snapshot(crate)).contains("\"%s\":%d" % [ItemInstance.KEY_LOADED_ROUNDS, ROUNDS]), "the container document keeps them")
	assert_true(_service.transfer_item(crate, gun_id, mine, 1).ok)
	_assert_gun(_service, gun_id, "out of the container")
	# A trade: the gun for ammunition.
	var ammo_id: String = _service.spawn_world_item(AMMO, 3, CELL, HERE)
	assert_true(_service.try_pickup(theirs, ammo_id, HERE).ok)
	var traded: ActionResult = _service.exchange_items(mine, [{"item_instance_id": gun_id, "quantity": 1}], theirs, [{"item_instance_id": ammo_id, "quantity": 2}])
	assert_true(traded.ok, traded.reason)
	var arrived: Array[ItemInstance] = _service.items_in_inventory(theirs).filter(func(item: ItemInstance) -> bool: return item.definition_id == GUN)
	assert_eq(arrived.size(), 1)
	if arrived.size() == 1:
		_assert_gun(_service, arrived[0].item_instance_id, "traded")
		# The world save keeps them.
		var restored: InventoryService = _new_service()
		assert_eq(restored.restore_snapshot(JSON.parse_string(JSON.stringify(_service.to_snapshot()))).size(), 0)
		_assert_gun(restored, arrived[0].item_instance_id, "world save")
