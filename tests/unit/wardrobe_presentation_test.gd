extends TestCase
## C plan 3E-2: where clothing is found (the wear_household loot sub-table
## of houses and corner stores, PROVISIONAL docs/15 L3E-10), the wardrobe
## keys, the inventory marks and the Korean result texts.

const LOOT_SAMPLES: int = 4000


func test_clothing_is_found_in_houses_and_stores_and_nothing_else_changed() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	var wearables: WearableCatalog = WearableCatalog.load_directory()
	var items: ItemCatalog = ItemCatalog.load_directory()
	assert_eq(tables.validate_against(items).size(), 0, "; ".join(tables.validate_against(items)))
	var clothing: LootTable = tables.get_table("wear_household")
	assert_not_null(clothing)
	if clothing == null:
		return
	assert_eq(clothing.entry_count(), wearables.size(), "every wearable item, once")
	for index: int in range(clothing.entry_count()):
		assert_not_null(wearables.for_item(clothing.item_definition_ids[index]), clothing.item_definition_ids[index])
		assert_eq(clothing.quantities_max[index], 1, "one piece at a time")
	assert_eq(clothing.subtable_count(), 0, "a sub-table has none of its own")
	# The two building tables roll it as one more sub-table; their own items,
	# weights and quantities are what they were, but for F-8: a cooking pot and
	# four more things to cook with, and in the house more raw eggs and raw meat
	# and dirty water.
	var house: LootTable = tables.get_table("dev_house")
	var store: LootTable = tables.get_table("dev_store")
	assert_eq(Array(house.subtable_ids), ["melee_household", "wear_household", "seeds"])
	assert_eq(Array(house.subtable_weights), [1.0, 1.0, 1.5])
	assert_eq(Array(store.subtable_ids), ["melee_store", "wear_household"])
	assert_eq(Array(store.subtable_weights), [1.0, 1.0])
	assert_eq(house.entry_count(), 30)
	assert_eq(Array(house.weights), [4.0, 4.0, 1.0, 1.5, 1.0, 1.0, 1.5, 1.5, 1.0, 1.0, 1.0, 0.5, 1.0, 0.75, 0.75, 0.75, 1.0, 0.25, 1.0, 1.0, 1.0, 1.0, 0.5, 0.5, 1.0, 1.0, 0.75, 0.75, 0.5, 1.0])
	assert_eq(house.nothing_weight, 2.0)
	assert_eq(store.entry_count(), 21)
	assert_eq(store.nothing_weight, 1.0)
	# Searching finds every piece somewhere, and clothing stays the rare find.
	var found: Dictionary[String, int] = {}
	var others: int = 0
	for table: LootTable in [house, store]:
		for index: int in range(LOOT_SAMPLES):
			for stack: Dictionary in LootRoller.roll(table, LootRoller.seed_for(31, "container_%06d" % index), tables):
				var definition_id: String = str(stack[LootRoller.KEY_DEFINITION_ID])
				if wearables.for_item(definition_id) != null:
					found[definition_id] = found.get(definition_id, 0) + 1
				else:
					others += 1
	for definition_id: String in wearables.item_definition_ids():
		assert_true(found.has(definition_id), "can be found: " + definition_id)
	var pieces: int = 0
	for count: int in found.values():
		pieces += count
	assert_true(pieces * 10 < others, "clothing is a small share of what is found: %d vs %d" % [pieces, others])
	# No other building table rolls clothing.
	for table_id: String in tables.table_ids():
		if table_id != "dev_house" and table_id != "dev_store":
			assert_false(tables.get_table(table_id).subtable_ids.has("wear_household"), table_id)


func test_wardrobe_keys_inventory_marks_and_texts() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(settings.wear_toggle_key, KEY_BRACKETLEFT)
	assert_eq(settings.wear_restore_key, KEY_BRACKETRIGHT)
	var shipped: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	assert_eq(shipped.validate().size(), 0, "; ".join(shipped.validate()))
	assert_eq(shipped.keys_shared_with(CameraSettings.new()).size(), 0)
	var keys: Dictionary[String, Key] = KeyBindingCatalog.read_keys(CameraSettings.new(), shipped)
	assert_eq(KeyBindingCatalog.validate_keys(keys).size(), 0, "; ".join(KeyBindingCatalog.validate_keys(keys)))
	assert_eq(KeyBindingCatalog.group_of("wear_toggle_key"), KeyBindingCatalog.GROUP_ITEMS)
	assert_eq(KeyBindingCatalog.action_of("wear_restore_key"), ClientInputActions.WEAR_RESTORE)
	assert_false(bool(KeyBindingCatalog.check_binding(keys, "wear_toggle_key", KEY_Q)["ok"]), "the drop key is taken")
	var unset: ClientPresentationSettings = ClientPresentationSettings.new()
	unset.wear_toggle_key = KEY_NONE
	unset.wear_min_interval_sec = 0.0
	assert_eq(unset.validate().size(), 2, "; ".join(unset.validate()))

	var catalog: ItemCatalog = ItemCatalog.load_directory()
	var wearables: WearableCatalog = WearableCatalog.load_directory()
	var inventory: Array[Dictionary] = [
		{"item_instance_id": "item_000001", "definition_id": "wear_cap", "quantity": 1},
		{"item_instance_id": "item_000002", "definition_id": "dev_water_bottle", "quantity": 2},
	]
	var lines: PackedStringArray = ClientPresentationFormatter.build_inventory_lines(inventory, catalog, "item_000001", settings, PackedStringArray(["item_000001"]))
	assert_true(lines[1].ends_with(ClientPresentationFormatter.WORN_MARK), lines[1])
	assert_false(lines[2].ends_with(ClientPresentationFormatter.WORN_MARK), lines[2])
	assert_eq(ClientPresentationFormatter.build_inventory_lines(inventory, catalog, "", settings), ClientPresentationFormatter.build_inventory_lines(inventory, catalog, "", settings, PackedStringArray()), "nothing worn: the list as before")
	# The default keys are brackets: shown once, never wrapped in brackets.
	var hint: String = ClientPresentationFormatter.wardrobe_hint_line(inventory, wearables, {}, settings)
	assert_eq(hint, "옷: 입기·벗기 [ 키 / 기본 복장 ] 키")
	assert_false(hint.contains("[[") or hint.contains("]]") or hint.contains("[]"), hint)
	var rebound: ClientPresentationSettings = ClientPresentationSettings.new()
	rebound.wear_toggle_key = KEY_F6
	rebound.wear_restore_key = KEY_PERIOD
	assert_eq(ClientPresentationFormatter.wardrobe_hint_line(inventory, wearables, {}, rebound), "옷: 입기·벗기 F6 키 / 기본 복장 . 키", "the rebound keys")
	assert_true(hint.length() <= 30, "one short line: %d" % hint.length())
	var water_only: Array[Dictionary] = [inventory[1]]
	assert_eq(ClientPresentationFormatter.wardrobe_hint_line(water_only, wearables, {}, settings), "", "no clothing, no line")
	assert_false(ClientPresentationFormatter.wardrobe_hint_line(water_only, wearables, {"hat": "item_9"}, settings).is_empty(), "something worn shows the keys")

	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_WEAR, true, ""), "옷을 입었습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_TAKE_OFF, true, ""), "옷을 벗었습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_RESTORE_START, true, ""), "기본 복장으로 되돌렸습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_WEAR, false, WardrobeService.REASON_JACKET_NEEDS_TEE), "입기 거부: 재킷은 티셔츠 위에만 입을 수 있습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_TAKE_OFF, false, WardrobeService.REASON_NOTHING_WORN), "벗기 거부: 입고 있는 옷이 없습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result("", false, "odd_reason"), "입기 거부: odd_reason", "unknown reasons are shown as they are")
	for reason: String in [WardrobeService.REASON_NOT_WEARABLE, WardrobeService.REASON_ALREADY_WORN, WardrobeService.REASON_UNKNOWN_SLOT, WardrobeService.REASON_NO_DETAILED_LOOK, WardrobeService.REASON_UNKNOWN_PLAYER, InventoryService.REASON_NOT_IN_INVENTORY, InventoryService.REASON_UNKNOWN_ITEM, SurvivalService.REASON_PLAYER_DEAD, NetworkService.RATE_LIMITED]:
		assert_true(ClientPresentationFormatter.WARDROBE_REASON_TEXTS.has(reason), "Korean text for " + reason)
