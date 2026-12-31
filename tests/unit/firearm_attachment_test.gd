extends TestCase
## F-26: attachments of the guns with the shipped data: the id table of
## notes/f17-firearms.md, what each one changes, putting one on and taking it
## off (FirearmService.request_fit), and what comes back.

const WORLD: String = "attachment_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const EPSILON: float = 0.0001
const SAMPLE_PISTOL: String = "gun_k17_service"
const SAMPLE_RIFLE: String = "gun_cr7_carbine"
const SCOPE: String = "att_scope_2x"
const DOT: String = "att_red_dot"
const BIG_MAGAZINE: String = "att_ext_mag_pistol"
const SUPPRESSOR: String = "att_suppressor_pistol"

## id -> [slot letter, the kinds it fits]. Copied from notes/f17-firearms.md.
const CONTRACT: Dictionary = {
	"att_suppressor_pistol": ["M", ["pistol", "smg"]],
	"att_suppressor_rifle": ["M", ["hunting_rifle", "sniper_rifle", "assault_rifle"]],
	"att_long_barrel": ["M", ["pistol", "revolver", "hunting_rifle", "sniper_rifle", "pump_shotgun"]],
	"att_red_dot": ["T", ["pistol", "revolver", "smg", "assault_rifle", "pump_shotgun", "double_shotgun"]],
	"att_scope_2x": ["T", ["smg", "hunting_rifle", "sniper_rifle", "assault_rifle", "pump_shotgun"]],
	"att_scope_4x": ["T", ["hunting_rifle", "sniper_rifle", "assault_rifle"]],
	"att_scope_8x": ["T", ["hunting_rifle", "sniper_rifle"]],
	"att_vertical_grip": ["U", ["smg", "assault_rifle", "pump_shotgun", "sniper_rifle"]],
	"att_laser_sight": ["U", ["pistol", "revolver", "smg", "hunting_rifle", "sniper_rifle", "assault_rifle", "pump_shotgun", "double_shotgun"]],
	"att_tactical_light": ["U", ["pistol", "revolver", "smg", "hunting_rifle", "sniper_rifle", "assault_rifle", "pump_shotgun", "double_shotgun"]],
	"att_ext_mag_pistol": ["G", ["pistol", "smg"]],
	"att_ext_mag_rifle": ["G", ["hunting_rifle", "sniper_rifle", "assault_rifle"]],
	"att_stock": ["S", ["smg", "assault_rifle", "pump_shotgun"]],
}
const SLOT_LETTERS: Dictionary = {"M": "muzzle", "T": "top", "U": "under", "G": "magazine", "S": "stock"}
## id -> what it changes (agreed with the user, 2026-12-28): shares of the
## bare gun's number, or the zoom.
const EFFECTS: Dictionary = {
	"att_suppressor_pistol": {"noise_loudness": 0.5},
	"att_suppressor_rifle": {"noise_loudness": 0.5},
	"att_long_barrel": {"range_m": 1.2, "full_damage_m": 1.2, "spread_deg": 0.85},
	"att_red_dot": {"spread_deg": 0.85},
	"att_scope_2x": {"spread_deg": 0.8},
	"att_scope_4x": {"spread_deg": 0.65},
	"att_scope_8x": {"spread_deg": 0.5},
	"att_vertical_grip": {"recoil": 0.75},
	"att_laser_sight": {"spread_deg": 0.85},
	"att_tactical_light": {},
	"att_ext_mag_pistol": {"magazine_size": 1.5, "reload_sec": 1.1},
	"att_ext_mag_rifle": {"magazine_size": 1.5, "reload_sec": 1.1},
	"att_stock": {"recoil": 0.7, "spread_deg": 0.9},
}
const ZOOMS: Dictionary = {"att_scope_2x": 2.0, "att_scope_4x": 4.0, "att_scope_8x": 8.0}
const NUMBERS: PackedStringArray = ["base_damage", "fire_interval_sec", "range_m", "full_damage_m", "far_damage_share", "spread_deg", "recoil", "magazine_size", "reload_sec", "noise_loudness", "max_durability"]

var _firearms: FirearmCatalog = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_firearms = FirearmCatalog.load_directory()


func after_each() -> void:
	GameLogger.set_capture(false)


func _world() -> ServerWorld:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	world.seed_new_world(DevWorldSeed.new())
	return world


func _service(world: ServerWorld) -> FirearmService:
	return world.get_system(FirearmService.SYSTEM_ID) as FirearmService


func _give(world: ServerWorld, player: PlayerState, definition_id: String, quantity: int = 1) -> String:
	var item_id: String = world.inventory.spawn_world_item(definition_id, quantity, DevWorldSeed.DEV_CELL_ID, player.position)
	assert_true(world.try_pickup(player.player_id, item_id).ok, "test setup: pick up " + definition_id)
	return item_id


func _load(world: ServerWorld, player: PlayerState, gun_id: String, rounds: int, condition: float = 1.0) -> void:
	assert_true(world.inventory.set_item_firearm_state(player.inventory_id, gun_id, rounds, condition).ok, "test setup")


func _run(world: ServerWorld, seconds: float) -> void:
	for _tick: int in range(ceili(seconds / TICK)):
		world.step_systems(TICK)


## Puts `attachment_id` on the gun and waits until it is on.
func _fit(world: ServerWorld, player: PlayerState, attachment_id: String, gun_id: String = "") -> void:
	var result: ActionResult = _service(world).request_fit(world, player.player_id, _give(world, player, attachment_id), gun_id)
	assert_true(result.ok, "%s: %s" % [attachment_id, result.reason])
	_run(world, float(result.event.get("duration_sec", 0.0)) + TICK * 2.0)


func _carried(world: ServerWorld, player: PlayerState, definition_id: String) -> int:
	var total: int = 0
	for item: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		total += item.quantity if item.definition_id == definition_id else 0
	return total


func test_the_shipped_attachments_match_the_id_table() -> void:
	var expected: Array = CONTRACT.keys()
	expected.sort()
	assert_eq(Array(_firearms.attachment_ids()), expected)
	var items: ItemCatalog = ItemCatalog.load_directory()
	for attachment_id: String in CONTRACT:
		var attachment: AttachmentDefinition = _firearms.get_attachment(attachment_id)
		if attachment == null:
			continue
		assert_eq(attachment.validate().size(), 0, "; ".join(attachment.validate()))
		assert_eq(attachment.slot, SLOT_LETTERS[CONTRACT[attachment_id][0]], attachment_id)
		assert_eq(Array(attachment.fits), CONTRACT[attachment_id][1], attachment_id)
		assert_eq(attachment.zoom, ZOOMS.get(attachment_id, 1.0), attachment_id)
		assert_true(attachment.fit_sec >= 2.0 and attachment.fit_sec <= 4.0, attachment_id + ": 2 to 4 seconds")
		var item: ItemDefinition = items.get_definition(attachment_id)
		assert_not_null(item, attachment_id + " is an item")
		if item != null:
			assert_eq(item.max_stack, 1)
			assert_false(item.display_name.is_empty())
	for firearm_id: String in _firearms.firearm_ids():
		var gun: FirearmDefinition = _firearms.get_definition(firearm_id)
		for attachment_id: String in CONTRACT:
			var fits: bool = gun.slots.has(SLOT_LETTERS[CONTRACT[attachment_id][0]]) and (CONTRACT[attachment_id][1] as Array).has(gun.kind_name())
			assert_eq(_firearms.can_fit(firearm_id, attachment_id), fits, "%s on %s" % [attachment_id, firearm_id])
	assert_false(_firearms.can_fit(SAMPLE_PISTOL, "att_unknown"))
	assert_false(_firearms.can_fit("gun_unknown", DOT))


func test_an_attachment_changes_what_it_says_and_nothing_else() -> void:
	for attachment_id: String in EFFECTS:
		for firearm_id: String in _firearms.firearm_ids():
			if not _firearms.can_fit(firearm_id, attachment_id):
				continue
			var bare: FirearmDefinition = _firearms.get_definition(firearm_id)
			var fitted: FirearmDefinition = _firearms.fitted(firearm_id, PackedStringArray([attachment_id]))
			assert_eq(fitted.validate().size(), 0, "; ".join(fitted.validate()))
			for number: String in NUMBERS:
				var expected: float = float(bare.get(number)) * float((EFFECTS[attachment_id] as Dictionary).get(number, 1.0))
				var off: float = absf(float(fitted.get(number)) - expected)
				assert_true(off <= (0.5 if number == "magazine_size" else EPSILON), "%s on %s: %s is %s, not %s" % [attachment_id, firearm_id, number, str(fitted.get(number)), str(expected)])
	var bare_rifle: FirearmDefinition = _firearms.get_definition(SAMPLE_RIFLE)
	assert_eq(_firearms.fitted(SAMPLE_RIFLE, PackedStringArray()), bare_rifle, "nothing on it: the gun itself")
	var both: FirearmDefinition = _firearms.fitted(SAMPLE_RIFLE, PackedStringArray([SCOPE, "att_laser_sight"]))
	assert_true(absf(both.spread_deg - bare_rifle.spread_deg * 0.8 * 0.85) < EPSILON, "two of them multiply")
	assert_eq(bare_rifle.spread_deg, FirearmCatalog.load_directory().get_definition(SAMPLE_RIFLE).spread_deg, "the shared definition is untouched")
	assert_eq(_firearms.fitted(SAMPLE_RIFLE, PackedStringArray(["att_unknown"])).spread_deg, bare_rifle.spread_deg, "an id nobody knows (an old save) does nothing")
	assert_null(_firearms.fitted("gun_unknown", PackedStringArray([SCOPE])))


func test_an_attachment_goes_on_in_its_time_and_works() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	_load(world, alice, gun_id, 5)
	var item_id: String = _give(world, alice, SUPPRESSOR)
	_service(world).drain_events()
	var started: ActionResult = _service(world).request_fit(world, alice.player_id, item_id, "")
	assert_true(started.ok, started.reason)
	assert_eq(started.event["event_type"], FirearmService.EVENT_FIT_STARTED)
	assert_eq(started.event["attacker_id"], alice.player_id)
	assert_eq(started.event["firearm_id"], SAMPLE_PISTOL)
	assert_eq(started.event["duration_sec"], _firearms.get_attachment(SUPPRESSOR).fit_sec)
	assert_true(SaveService.is_json_safe(started.event))
	_run(world, _firearms.get_attachment(SUPPRESSOR).fit_sec - TICK * 2.0)
	assert_eq(world.inventory.get_item(gun_id).attachments.size(), 0, "not yet")
	# Both hands are busy.
	assert_eq(_service(world).request_fire(world, alice.player_id, 0.0, gun_id).reason, FirearmService.REASON_FITTING)
	assert_eq(_service(world).request_reload(world, alice.player_id, gun_id).reason, FirearmService.REASON_FITTING)
	assert_eq(_service(world).request_fit(world, alice.player_id, item_id, "").reason, FirearmService.REASON_FITTING)
	_run(world, TICK * 4.0)
	assert_eq(world.inventory.get_item(gun_id).attachments, PackedStringArray([SUPPRESSOR]))
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 5, "the rounds stay in it")
	assert_null(world.inventory.get_item(item_id), "it is part of the gun now")
	var events: Array[Dictionary] = _service(world).drain_events()
	assert_eq(events.map(func(event: Dictionary) -> String: return event["event_type"]), [FirearmService.EVENT_FIT_STARTED, FirearmService.EVENT_FITTED])
	assert_eq(events[1]["attachments"], [SUPPRESSOR])
	# The shot is heard half as far away.
	var shot: ActionResult = _service(world).request_fire(world, alice.player_id, 0.0, gun_id)
	assert_true(shot.ok, shot.reason)
	assert_eq(shot.event["attachments"], [SUPPRESSOR])
	var noise: NoiseService = world.get_system(NoiseService.SYSTEM_ID) as NoiseService
	var heard: Array[NoisePerception] = noise.query_audible(alice.position, 1.0, NoiseService.SINCE_ALWAYS)
	assert_eq(heard[heard.size() - 1].event.loudness, _firearms.get_definition(SAMPLE_PISTOL).noise_loudness * 0.5)


func test_the_gun_that_is_meant() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var service: FirearmService = _service(world)
	var dot_id: String = _give(world, alice, DOT)
	assert_eq(service.request_fit(world, alice.player_id, dot_id, "").reason, FirearmService.REASON_NO_FITTING_GUN, "no gun at all")
	var coach: String = _give(world, alice, "gun_db_coach")
	assert_eq(service.request_fit(world, alice.player_id, dot_id, "").reason, FirearmService.REASON_NO_FITTING_GUN, "no rail on it")
	var first: String = _give(world, alice, SAMPLE_PISTOL)
	var second: String = _give(world, alice, "gun_k45_military")
	var theirs: String = _give(world, bob, SAMPLE_PISTOL)
	assert_eq(service.request_fit(world, alice.player_id, dot_id, coach).reason, FirearmService.REASON_NO_FITTING_GUN, "the named gun is meant, or none")
	assert_eq(service.request_fit(world, alice.player_id, dot_id, theirs).reason, FirearmService.REASON_NO_FIREARM, "not somebody else's gun")
	assert_eq(service.request_fit(world, bob.player_id, dot_id, theirs).reason, FirearmService.REASON_NO_ATTACHMENT, "not somebody else's attachment")
	assert_eq(service.request_fit(world, alice.player_id, "", first).reason, FirearmService.REASON_NO_ATTACHMENT)
	var bandage: String = _give(world, alice, "dev_bandage")
	assert_eq(service.request_fit(world, alice.player_id, bandage, first).reason, FirearmService.REASON_NO_ATTACHMENT)
	assert_eq(service.request_fit(world, "nobody", dot_id, first).reason, FirearmService.REASON_UNKNOWN_PLAYER)
	assert_true(service.request_fit(world, alice.player_id, dot_id, second).ok)
	_run(world, 4.0)
	assert_eq(world.inventory.get_item(second).attachments, PackedStringArray([DOT]), "the named one")
	# Without a name: the first gun whose place is still free.
	assert_true(world.inventory.set_item_attachments(alice.inventory_id, first, PackedStringArray([DOT])).ok)
	assert_true(world.inventory.set_item_attachments(alice.inventory_id, second, PackedStringArray()).ok)
	_fit(world, alice, DOT)
	assert_eq(world.inventory.get_item(second).attachments, PackedStringArray([DOT]))


func test_what_was_there_comes_back() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_RIFLE)
	_fit(world, alice, DOT, gun_id)
	_fit(world, alice, "att_laser_sight", gun_id)
	_fit(world, alice, SCOPE, gun_id)
	assert_eq(world.inventory.get_item(gun_id).attachments, PackedStringArray(["att_laser_sight", SCOPE]), "one per place")
	assert_eq(_carried(world, alice, DOT), 1, "the one it replaced is back")
	# The gun itself chosen: the last one put on comes off.
	var off: ActionResult = _service(world).request_fit(world, alice.player_id, gun_id, "")
	assert_true(off.ok, off.reason)
	_run(world, 5.0)
	assert_eq(world.inventory.get_item(gun_id).attachments, PackedStringArray(["att_laser_sight"]))
	assert_eq(_carried(world, alice, SCOPE), 1)
	assert_true(_service(world).request_fit(world, alice.player_id, gun_id, "").ok)
	_run(world, 5.0)
	assert_eq(_service(world).request_fit(world, alice.player_id, gun_id, "").reason, FirearmService.REASON_NOTHING_FITTED)


func test_a_bigger_magazine_holds_more_and_gives_the_rest_back() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	_give(world, alice, "ammo_9mm", 40)
	_fit(world, alice, BIG_MAGAZINE, gun_id)
	assert_true(_service(world).request_reload(world, alice.player_id, gun_id).ok)
	_run(world, 5.0)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 26, "17 x 1.5")
	assert_eq(_carried(world, alice, "ammo_9mm"), 14)
	assert_true(_service(world).request_fit(world, alice.player_id, gun_id, "").ok)
	_run(world, 5.0)
	assert_eq(world.inventory.get_item(gun_id).loaded_rounds, 18, "a full small magazine and the round in the chamber")
	assert_eq(_carried(world, alice, "ammo_9mm"), 22, "no round is lost")


func test_a_full_backpack_and_a_broken_gun_lose_nothing() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	assert_true(world.inventory.set_item_attachments(alice.inventory_id, gun_id, PackedStringArray([DOT, SUPPRESSOR])).ok)
	while _carried(world, alice, "dev_melee_pipe") < world.inventory.capacity_of(alice.inventory_id) - 1:
		_give(world, alice, "dev_melee_pipe")
	assert_true(_service(world).request_fit(world, alice.player_id, gun_id, "").ok)
	_run(world, 5.0)
	assert_eq(_carried(world, alice, SUPPRESSOR), 0)
	var lying: Array = Array(world.inventory.world_item_ids()).filter(func(item_id: String) -> bool: return world.inventory.get_item(item_id).definition_id == SUPPRESSOR)
	assert_eq(lying.size(), 1, "no room: it lies at the feet")
	if lying.size() == 1:
		assert_true(world.inventory.world_position_of(lying[0]).distance_to(alice.position) < 1.0)
	# The last shot: the gun stays, so the sight has no place in the bag either.
	_load(world, alice, gun_id, 1, _firearms.get_definition(SAMPLE_PISTOL).condition_for_uses(1))
	var shot: ActionResult = _service(world).request_fire(world, alice.player_id, 0.0, gun_id)
	assert_true(shot.ok and bool(shot.event["firearm_broke"]), shot.reason)
	assert_true(world.inventory.get_item(gun_id).is_broken())
	assert_eq([world.inventory.get_item(gun_id).attachments.size(), _carried(world, alice, DOT)], [0, 0])
	assert_eq(Array(world.inventory.world_item_ids()).filter(func(item_id: String) -> bool: return world.inventory.get_item(item_id).definition_id == DOT).size(), 1, "it comes back, to the feet")
	var pipes: Array[ItemInstance] = world.inventory.items_in_inventory(alice.inventory_id).filter(func(item: ItemInstance) -> bool: return item.definition_id == "dev_melee_pipe")
	assert_true(world.remove_player_item(alice.player_id, pipes[0].item_instance_id, 1).ok)
	var sight: String = _give(world, alice, DOT)
	assert_eq(_service(world).request_fit(world, alice.player_id, sight, "").reason, FirearmService.REASON_NO_FITTING_GUN, "nothing goes on a broken gun")
	assert_eq(_service(world).request_fit(world, alice.player_id, sight, gun_id).reason, FirearmService.REASON_NO_FIREARM)


func test_fitting_ends_when_its_conditions_are_gone() -> void:
	for gone: String in ["gun", "attachment", "life"]:
		var world: ServerWorld = _world()
		var alice: PlayerState = world.join("alice")
		var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
		var item_id: String = _give(world, alice, DOT)
		assert_true(_service(world).request_fit(world, alice.player_id, item_id, gun_id).ok)
		_run(world, 0.5)
		match gone:
			"gun":
				assert_true(world.try_drop_item(alice.player_id, gun_id).ok)
			"attachment":
				assert_true(world.try_drop_item(alice.player_id, item_id).ok)
			"life":
				(world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService).apply_damage(alice.player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BITE, NEVER))
		_service(world).drain_events()
		_run(world, 5.0)
		var events: Array[Dictionary] = _service(world).drain_events()
		assert_eq(events.map(func(event: Dictionary) -> String: return event["event_type"]), [FirearmService.EVENT_FIT_CANCELLED], gone)
		assert_eq(world.inventory.get_item(gun_id).attachments.size(), 0, gone)
		assert_not_null(world.inventory.get_item(item_id), gone + ": nothing is lost")
		assert_false(_service(world).is_fitting(alice.player_id), gone)


func test_hands_that_load_a_gun_do_not_fit() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	_give(world, alice, _firearms.get_definition(SAMPLE_PISTOL).ammo_item_id, 10)
	var item_id: String = _give(world, alice, DOT)
	assert_true(_service(world).request_reload(world, alice.player_id, gun_id).ok)
	assert_eq(_service(world).request_fit(world, alice.player_id, item_id, gun_id).reason, FirearmService.REASON_RELOADING)
	_run(world, 5.0)
	assert_true(_service(world).request_fit(world, alice.player_id, item_id, gun_id).ok)
	assert_eq(_service(world).request_reload(world, alice.player_id, gun_id).reason, FirearmService.REASON_FITTING)


func test_everybody_hears_who_aims_which_gun() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var service: FirearmService = _service(world)
	var types: Callable = func() -> Array: return service.drain_events().map(func(event: Dictionary) -> String: return event["event_type"])
	assert_eq(service.request_aim(world, alice.player_id, true, "").reason, FirearmService.REASON_NO_FIREARM)
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	assert_true(world.inventory.set_item_attachments(alice.inventory_id, gun_id, PackedStringArray(["att_laser_sight"])).ok)
	var aimed: ActionResult = service.request_aim(world, alice.player_id, true, gun_id)
	assert_true(aimed.ok, aimed.reason)
	var event: Dictionary = service.drain_events()[0]
	assert_eq([event["event_type"], event["firearm_id"], event["attachments"], event["loaded_rounds"]], [FirearmService.EVENT_AIMED, SAMPLE_PISTOL, ["att_laser_sight"], 0])
	# Said again and again, for those who come near later.
	_run(world, FirearmService.AIM_REPEAT_SEC * 3.0 + TICK)
	assert_eq(types.call(), [FirearmService.EVENT_AIMED, FirearmService.EVENT_AIMED, FirearmService.EVENT_AIMED])
	assert_true(service.request_aim(world, alice.player_id, false, "").ok)
	_run(world, FirearmService.AIM_REPEAT_SEC * 2.0)
	assert_eq(types.call(), [FirearmService.EVENT_LOWERED], "once")
	assert_true(service.request_aim(world, alice.player_id, false, "").ok)
	assert_eq(types.call(), [], "nothing was up")
	# The gun leaves the hands: lowered.
	assert_true(service.request_aim(world, alice.player_id, true, gun_id).ok)
	assert_true(world.try_drop_item(alice.player_id, gun_id).ok)
	service.drain_events()
	_run(world, TICK)
	assert_eq(types.call(), [FirearmService.EVENT_LOWERED])


func test_attachments_stay_with_the_gun_and_are_checked() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var gun_id: String = _give(world, alice, SAMPLE_PISTOL)
	var plain: Dictionary = world.inventory.get_item(gun_id).to_dict()
	assert_false(plain.has(ItemInstance.KEY_ATTACHMENTS), "a gun without any keeps the data it always had")
	assert_true(world.inventory.set_item_attachments(alice.inventory_id, gun_id, PackedStringArray([DOT, SUPPRESSOR])).ok)
	var item: ItemInstance = world.inventory.get_item(gun_id)
	var data: Dictionary = item.to_dict()
	assert_eq(data[ItemInstance.KEY_ATTACHMENTS], [DOT, SUPPRESSOR])
	assert_eq(ItemInstance.from_dict(JSON.parse_string(JSON.stringify(data))).attachments, PackedStringArray([DOT, SUPPRESSOR]), "through a save")
	var copy: ItemInstance = ItemInstance.new()
	assert_false(copy.has_same_state(item))
	copy.copy_state_from(item)
	assert_true(copy.has_same_state(item))
	for bad: Variant in ["att_red_dot", [1], ["Bad Id"], [DOT, DOT], ["a", "b", "c", "d", "e", "f"], null]:
		var broken: Dictionary = data.duplicate()
		broken[ItemInstance.KEY_ATTACHMENTS] = bad
		assert_true(ItemInstance.validate_dict(broken).size() > 0, "refused: " + str(bad))
	assert_true(world.try_drop_item(alice.player_id, gun_id).ok)
	assert_true(world.try_pickup(alice.player_id, gun_id).ok)
	assert_eq(world.inventory.get_item(gun_id).attachments, PackedStringArray([DOT, SUPPRESSOR]))
	assert_eq(world.inventory.set_item_attachments(alice.inventory_id, "item_none", PackedStringArray()).reason, InventoryService.REASON_UNKNOWN_ITEM)


func test_attachments_are_in_the_loot_by_rarity() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	var pools: Dictionary = {"attachments_civilian": "gen_gun_store", "attachments_police": "gen_police", "attachments_military": "gen_armory"}
	var found: Dictionary[String, bool] = {}
	for table_id: String in pools:
		var table: LootTable = tables.get_table(table_id)
		assert_not_null(table, table_id)
		if table == null:
			continue
		for index: int in range(table.entry_count()):
			var attachment: AttachmentDefinition = _firearms.get_attachment(table.item_definition_ids[index])
			assert_not_null(attachment, "%s holds attachments only: %s" % [table_id, table.item_definition_ids[index]])
			if attachment != null:
				found[attachment.attachment_id] = true
				assert_eq(table.weights[index], attachment.loot_weight(), "%s: %s" % [table_id, attachment.attachment_id])
		assert_true(tables.get_table(pools[table_id]).subtable_ids.has(table_id), pools[table_id])
	assert_eq(found.size(), CONTRACT.size(), "every one can be found")
