extends TestCase
## C plan step 5 over real ENet: the zombie of a detailed survivor reaches
## every client with the survivor's frozen look and visible wear (spawn,
## late join, reconnect), never changes afterwards, and a headless
## ClientView shows it with the survivor's own model, height, outfit and
## the turned shader. User (2026-12-18): "그 캐릭터가 죽으면 그 얼굴 그대로
## 좀비가 될 예정이야", "텍스처만", identity "알아봐도 된다".

const WORLD: String = "player_zombie_detail_net_test_world"
const HERE: Vector3 = Vector3(1.0, 0.0, 2.0)
const WAIT_MSEC: int = 10000
const SETTLE_TICKS: int = 20
const TICK: float = 1.0 / 60.0
const LETHAL_DAMAGE: float = 100000.0
const HAIR_SEC: float = 200.0
const MALE_LOOK: Dictionary = {"sex": "male", "base": {"height": 60, "fat": 40, "hair": "crop", "beard": "none"}, "outfit": {"outer": "none", "top": "hoodie", "top_color": "blue", "hat": "none"}}
const FEMALE_LOOK: Dictionary = {"sex": "female", "base": {"height": -70, "skin": -45, "hair": "long", "hair_color": "brown"}, "outfit": {"outer": "none", "top": "tee", "bottom": "shorts", "hat": "none"}}

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_cluster = null
	_session_root = null
	_world = null


func after_each() -> void:
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _start_server(corpse_sec: float = 30.0) -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = HERE
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.respawn_delay_sec = 1.0
	_config.survival.infection_chance_bite = 1.0
	_config.character = CharacterSettings.new()
	_config.character.grooming_hair_full_world_sec = HAIR_SEC
	_config.character.grooming_beard_full_world_sec = HAIR_SEC
	_config.character.grooming_soil_full_world_sec = HAIR_SEC
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	# At once and on its feet: tests/unit/zombie_rise_test.gd has the rise.
	_config.zombie.player_rise_delay_sec = 0.0
	_config.zombie.rise_duration_sec = 0.0
	_config.zombie.sight_range_m = 0.0
	_config.zombie.hearing_multiplier = 0.0
	_config.zombie.wander_pause_min_sec = 1.0e9
	_config.zombie.wander_pause_max_sec = 1.0e9
	_config.zombie.wander_speed_mps = 0.0
	_config.zombie.corpse_remove_delay_sec = corpse_sec
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


func _wardrobe() -> WardrobeService:
	return _world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService


func _grooming() -> GroomingService:
	return _world.get_system(GroomingService.SYSTEM_ID) as GroomingService


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _zombies() -> ZombieService:
	return _world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _zombie_module(service: NetworkService) -> ZombieNetModule:
	return service.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule


func _characters(service: NetworkService) -> ClientCharacterState:
	return (service.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule).client_state


## A survivor made on the server before its client joins: created with
## `look`, wearing a cap and grown a little. Stays in the world when
## `stay` (no client of its own). Returns [player_id, cap id].
func _prepare(key: String, look: Variant, stay: bool = false) -> Array:
	var player: PlayerState = _world.join(key)
	var sex: String = str((look as Dictionary)["sex"]) if look != null else "male"
	assert_eq(_world.create_character(player.player_id, key.capitalize(), {"sex": sex}, [], look).reason, "", "create " + key)
	var cap: String = ""
	if look != null:
		cap = _world.inventory.spawn_world_item("wear_cap", 1, _world.cell_id_at(player.position), player.position)
		assert_true(_world.try_pickup(player.player_id, cap).ok, "carry the cap")
		assert_true(_wardrobe().try_wear(player.player_id, cap).ok, "wear the cap")
		for tick: int in range(ceili(HAIR_SEC * 0.4 / (TICK * _world.clock.time_scale))):
			_world.step_systems(TICK)
	if not stay:
		_world.leave(player.player_id)
	return [player.player_id, cap]


func _turn(player_id: String) -> void:
	assert_eq(str(_survival().apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").event.get("event_type", "")), SurvivalService.EVENT_PLAYER_INFECTED)
	assert_true(_survival().apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BITE, LETHAL_DAMAGE)).ok)


func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "ZombieDetailSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


func _material(parts: SurvivorParts, part_name: String) -> ShaderMaterial:
	for part: MeshInstance3D in parts.actor._parts:
		if str(part.name) == part_name:
			return part.material_override as ShaderMaterial
	return null


func _visible_names(actor: StyleAActor) -> PackedStringArray:
	var names: PackedStringArray = []
	for part: MeshInstance3D in actor._parts:
		if part.visible:
			names.append(str(part.name))
	names.sort()
	return names


# ------------------------------------------------------------ 1. the wire

func test_every_client_gets_the_frozen_look_once_and_it_never_changes() -> void:
	assert_true(_start_server(), "server started")
	var prepared: Array = _prepare("alice", MALE_LOOK)
	# Without a character a client is in no cell, so it hears of no zombie.
	_prepare("bob", null)
	_prepare("carol", null)
	var alice_id: String = prepared[0]
	var cap: String = prepared[1]
	var a: NetworkService = await _cluster.join_client("alice")
	var b: NetworkService = await _cluster.join_client("bob")
	if a == null or b == null:
		fail("clients did not join")
		return
	var shown: Dictionary = _wardrobe().display_look(alice_id)
	var wear: Dictionary = _grooming().visible_document(alice_id)
	assert_eq(shown["outfit"]["hat"], "cap")
	assert_true(int(wear.get("hair", 0)) > 0, "grown: %s" % str(wear))
	assert_true(await _wait(func() -> bool: return _characters(b).look(alice_id).get("outfit", {}).get("hat", "") == "cap"), "bob sees the cap on alice")
	# The look is in place when the mirror announces the zombie.
	var at_added: Array[Dictionary] = []
	_zombie_module(b).client_state.zombie_added.connect(func(zombie_id: String) -> void: at_added.append(_zombie_module(b).client_look(zombie_id).duplicate(true)))
	var spawned_events: Array[Dictionary] = []
	_zombie_module(b).client_state.event_received.connect(func(event: Dictionary) -> void:
		if event.get("event_type") == ZombieService.EVENT_SPAWNED:
			spawned_events.append(event))
	_world.get_player(alice_id).position = HERE + Vector3(2.0, 0.0, 0.0)
	_turn(alice_id)
	assert_eq(_zombies().zombie_count(), 1)
	var zombie_id: String = _zombies().zombie_ids()[0]
	var look: Dictionary = _zombies().get_zombie(zombie_id).look
	assert_eq(look[ZombieLook.KEY_DETAIL], shown, "the zombie wears what alice showed")
	assert_eq(look[ZombieLook.KEY_WEAR], _grooming().visible_document(alice_id), "the wear at death")
	assert_eq(look[ZombieLook.KEY_WEAR]["hair"], wear["hair"])
	for client: NetworkService in [a, b]:
		assert_true(await _wait(func() -> bool: return _zombie_module(client).client_look(zombie_id) == look), "%s mirrors the look" % client.client_state.local_player_id)
	assert_eq(at_added.size(), 1)
	assert_eq(at_added[0] if not at_added.is_empty() else {}, look, "already known at zombie_added")
	# The lethal bite shows as a public mark, as it did on the living body.
	assert_eq(spawned_events.size(), 1)
	for forbidden: String in [alice_id, cap, "Alice", "player_id", "trait", "infection", "item_instance_id"]:
		assert_not_contains(JSON.stringify(spawned_events), forbidden)
	# The dead body keeps the cap for everybody; the cap went into the body
	# and up with it (corpse-loot): the zombie carries it, not the ground.
	await _settle()
	assert_eq(_characters(b).look(alice_id).get("outfit", {}).get("hat", ""), "cap", "no flash of the start outfit on the body")
	assert_eq(_world.inventory.get_item(cap).location_id, _zombies().carried_inventory_id(zombie_id), "the zombie carries the cap")
	assert_false(b.client_state.world_items.has(cap), "nothing on the ground")
	assert_eq(_wardrobe().worn_items(alice_id), {})
	# A late joiner and a reconnect get it from the join snapshot.
	var c: NetworkService = await _cluster.join_client("carol")
	assert_not_null(c)
	if c == null:
		return
	assert_eq(_zombie_module(c).client_look(zombie_id), look, "carol (late join)")
	_cluster.remove_client(b)
	var b2: NetworkService = await _cluster.join_client("bob")
	assert_not_null(b2)
	if b2 == null:
		return
	assert_eq(_zombie_module(b2).client_look(zombie_id), look, "bob after reconnecting")
	# The next character changes nothing on any client.
	assert_true(await _wait(func() -> bool: return _characters(a).can_create_character()), "alice may create the next character")
	assert_eq(_world.create_character(alice_id, "Second", {"sex": "female"}, [], FEMALE_LOOK).reason, "")
	await _settle()
	assert_eq(_zombies().get_zombie(zombie_id).look, look, "the server's photograph")
	for client: NetworkService in [a, b2, c]:
		assert_eq(_zombie_module(client).client_look(zombie_id), look)
	var rejected: int = 0
	for client: NetworkService in [a, b2, c]:
		rejected += _zombie_module(client).client_state.rejected_payload_count
	assert_eq(rejected, 0, "the server's own messages pass the client checks")
	# A forged spawn with a broken detail is refused and shows nothing.
	var mirror: ClientZombieState = _zombie_module(c).client_state
	var forged_look: Dictionary = look.duplicate(true)
	forged_look[ZombieLook.KEY_DETAIL]["base"]["height"] = 60.0
	var forged: Dictionary = {"event_type": ZombieService.EVENT_SPAWNED, "zombie_id": "zombie_999999", "world_time": 1.0, "position": [0.0, 0.0, 0.0], "yaw": 0.0, "type": "walker", "look": forged_look}
	mirror.apply_events(mirror.last_snapshot_tick, mirror.last_event_sequence + 1, [forged])
	assert_eq(mirror.rejected_payload_count, 1)
	assert_false(mirror.has_zombie("zombie_999999"))
	assert_eq(_zombie_module(c).client_look("zombie_999999"), {})


func _survival_mirror(service: NetworkService) -> ClientSurvivalState:
	return (service.get_module(SurvivalNetModule.MODULE_NAME) as SurvivalNetModule).client_state


## C plan step 5b (user 2026-12-18 "시체가 일어나게"): the zombie is the body
## getting up. The server marks the body risen after the spawn, saves it,
## tells every client (event, join row) and forgets it with the next
## character; a death without a zombie leaves the body.
func test_the_body_gets_up_as_its_zombie_for_every_client() -> void:
	assert_true(_start_server(), "server started")
	var alice_id: String = _prepare("alice", MALE_LOOK)[0]
	_prepare("bob", null)
	_prepare("carol", null)
	var a: NetworkService = await _cluster.join_client("alice")
	var b: NetworkService = await _cluster.join_client("bob")
	if a == null or b == null:
		fail("clients did not join")
		return
	var order: PackedStringArray = []
	_survival_mirror(b).event_received.connect(func(event: Dictionary) -> void:
		if str(event.get("player_id", "")) == alice_id:
			order.append(str(event["event_type"])))
	assert_false(_survival().is_body_risen(alice_id), "a living body")
	_turn(alice_id)
	assert_eq(_zombies().zombie_count(), 1)
	assert_true(_survival().is_body_risen(alice_id), "risen with its zombie")
	assert_true(bool(_survival().to_player_fragment(alice_id)["body_risen"]), "saved")
	for client: NetworkService in [a, b]:
		assert_true(await _wait(func() -> bool: return _survival_mirror(client).is_body_risen(alice_id)), "%s sees the body get up" % client.client_state.local_player_id)
	assert_true(order.find(SurvivalService.EVENT_PLAYER_DIED) >= 0 and order.find(SurvivalService.EVENT_PLAYER_DIED) < order.find(SurvivalService.EVENT_PLAYER_BODY_ROSE), "died, then rose: %s" % str(order))
	var c: NetworkService = await _cluster.join_client("carol")
	assert_not_null(c)
	if c == null:
		return
	assert_true(_survival_mirror(c).is_body_risen(alice_id), "carol (late join) from the status row")
	# A restart keeps it; a living fragment cannot claim it.
	var fragment: Dictionary = _survival().to_player_fragment(alice_id)
	var restored: Array = PlayerVitals.from_dict(JSON.parse_string(JSON.stringify(fragment)) as Dictionary, _config.survival)
	assert_true((restored[1] as PackedStringArray).is_empty() and (restored[0] as PlayerVitals).body_risen, "read back: %s" % str(restored[1]))
	var living: Dictionary = fragment.duplicate(true)
	living["health"] = 10.0
	living["died_at_world_time"] = PlayerVitals.NOT_DEAD_TIME
	living["died_at_action_time"] = PlayerVitals.NOT_DEAD_TIME
	assert_false((PlayerVitals.from_dict(living, _config.survival)[1] as PackedStringArray).is_empty(), "a living body that rose is refused")
	var older: Dictionary = fragment.duplicate(true)
	older["schema_version"] = PlayerVitals.ACTION_TIME_SCHEMA_VERSION
	assert_false((PlayerVitals.from_dict(older, _config.survival)[0] as PlayerVitals).body_risen, "a v4 fragment has no risen body")
	# A second mark changes nothing.
	_survival().drain_events()
	_survival().mark_body_risen(alice_id, _world.get_player(alice_id).character_generation)
	assert_eq(_survival().drain_events().size(), 0, "already risen")
	# The next character forgets it everywhere; its plain death leaves a body.
	assert_true(await _wait(func() -> bool: return _characters(a).can_create_character()), "alice may create the next character")
	assert_eq(_world.create_character(alice_id, "Second", {"sex": "female"}, [], FEMALE_LOOK).reason, "")
	assert_false(_survival().is_body_risen(alice_id))
	for client: NetworkService in [a, b, c]:
		assert_true(await _wait(func() -> bool: return _survival_mirror(client).is_alive(alice_id) and not _survival_mirror(client).is_body_risen(alice_id)), "%s: a living second character" % client.client_state.local_player_id)
	assert_true(_survival().apply_damage(alice_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok)
	await _settle()
	assert_eq(_zombies().zombie_count(), 1, "no second zombie")
	assert_false(_survival().is_body_risen(alice_id), "the body stays")
	assert_true(await _wait(func() -> bool: return not _survival_mirror(b).is_alive(alice_id)), "bob sees the death")
	assert_false(_survival_mirror(b).is_body_risen(alice_id))
	# A forged row claiming a living risen body is refused.
	assert_false(_survival_mirror(b).apply_player_status({"player_id": alice_id, "alive": true, "resting": false, "body_risen": true}))


# ------------------------------------------------------------ 2. the view

func test_the_view_shows_the_survivor_model_as_the_zombie_without_reapplying() -> void:
	assert_true(_start_server(2.0), "server started")
	var prepared: Array = _prepare("jisu", FEMALE_LOOK, true)
	var jisu: String = prepared[0]
	var minho: String = _prepare("minho", null, true)[0]
	_prepare("watcher", null)
	var bootstrap: GameBootstrap = _start_session("watcher")
	if bootstrap == null:
		return
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_true(await _wait(func() -> bool: return view._player_parts.get(jisu, null) != null), "the watcher shows jisu alive")
	await _settle()
	var living: SurvivorParts = view._player_parts[jisu]
	var living_scale: Vector3 = living.actor.scale
	var living_names: PackedStringArray = _visible_names(living.actor)
	var living_face: ShaderMaterial = _material(living, "face")
	var face_gain: float = float(living_face.get_shader_parameter("skin_gain")) if living_face != null else 1.0
	assert_true(living_names.has("hat_cap"), "alive with the cap: %s" % str(living_names))
	assert_eq(int(living_face.get_shader_parameter("turned_pattern")) if living_face != null else 0, 0, "the living stay untouched")
	var jisu_visual: Node3D = view._player_visuals[jisu]
	var jisu_tag: Label3D = jisu_visual.get_node(ClientView.PLAYER_TAG_NODE) as Label3D
	assert_true(jisu_visual.visible and jisu_tag.visible and jisu_tag.text == "Jisu", "alive: shown with the name")
	# User 2026-12-18 "죽으면 이름표는 없어지게": a death that leaves no zombie
	# keeps the body on the ground, without the name.
	assert_true(await _wait(func() -> bool: return view._player_visuals.has(minho)), "the watcher shows minho")
	var minho_visual: Node3D = view._player_visuals[minho]
	var minho_tag: Label3D = minho_visual.get_node(ClientView.PLAYER_TAG_NODE) as Label3D
	assert_true(minho_tag.visible, "minho alive with the name")
	assert_true(_survival().apply_damage(minho, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok)
	assert_true(await _wait(func() -> bool: return not minho_tag.visible), "the name goes with the death")
	await _settle()
	assert_eq(_zombies().zombie_count(), 0, "a plain death leaves no zombie")
	# corpse-loot ("전부 시체 안"): the body stays as a body container, drawn
	# once by BodyVisuals; minho's own figure is not drawn as well.
	assert_true(await _wait(func() -> bool: return view._body_visuals.has_body_of(minho)), "so the body stays, as a body to search")
	assert_false(minho_visual.visible, "drawn once: not also as minho's own figure")
	var minho_body: StyleAActor = null
	for container_id: String in view._container_state.container_ids():
		if view._body_visuals.actor_of(container_id) != null and str(view._container_state.get_container(container_id)[ClientContainerState.KEY_BODY].get("owner_id", "")) == minho:
			minho_body = view._body_visuals.actor_of(container_id)
	assert_true(minho_body != null and minho_body.visible and minho_body.is_inside_tree(), "the lying body is in the world")
	_turn(jisu)
	# User 2026-12-18 "시체가 일어나게": the body is the zombie now.
	assert_true(await _wait(func() -> bool: return not jisu_visual.visible), "the body got up")
	assert_false(jisu_tag.visible, "and no name is left behind")
	var zombie_id: String = _zombies().zombie_ids()[0] if _zombies().zombie_count() == 1 else ""
	assert_true(await _wait(func() -> bool: return view._zombie_parts.has(zombie_id)), "a turned survivor body")
	if not view._zombie_parts.has(zombie_id):
		return
	await _settle()
	var turned: SurvivorParts = view._zombie_parts[zombie_id]
	assert_eq(turned.sex, "female")
	assert_true(turned.actor.scale.is_equal_approx(living_scale), "the same height: %s vs %s" % [turned.actor.scale, living_scale])
	assert_eq(_visible_names(turned.actor), living_names, "the same parts, cap included")
	var pattern: int = ModularZombieLook.PATTERNS.find(ModularZombieLook.pattern_for(zombie_id)) + 1
	var face: ShaderMaterial = _material(turned, "face")
	var shoes: ShaderMaterial = _material(turned, "shoes_original")
	var eyes: ShaderMaterial = _material(turned, "eyes")
	var scalp: ShaderMaterial = _material(turned, "hair_original")
	for material: ShaderMaterial in [face, shoes, eyes, scalp]:
		assert_not_null(material)
	if face == null or shoes == null or eyes == null or scalp == null:
		return
	assert_eq(int(face.get_shader_parameter("turned_pattern")), pattern)
	assert_eq(int(face.get_shader_parameter("wear_surface")), 1)
	assert_eq(int(shoes.get_shader_parameter("wear_surface")), 2)
	assert_eq(int(eyes.get_shader_parameter("wear_surface")), 0)
	assert_true(bool(eyes.get_shader_parameter("turned_eyes")))
	assert_true(bool(scalp.get_shader_parameter("turned_scalp")))
	assert_true(is_equal_approx(float(scalp.get_shader_parameter("skin_gain")), face_gain), "the forehead edge has the face's skin")
	assert_false(bool(face.get_shader_parameter("turned_runner")))
	assert_true(str(turned.actor._animation.assigned_animation).begins_with("zombie_"), "zombie clips: %s" % turned.actor._animation.assigned_animation)
	assert_eq(turned.actor.find_children("*", "Label3D", true, false).size(), 0, "no name over a zombie")
	assert_eq(living.actor.scale, living_scale, "the dead body is not touched by its zombie")
	assert_true(_visible_names(view._player_parts[jisu].actor).has("hat_cap"), "the hidden dead body still has the cap (no flash if shown again)")
	# Snapshots do not apply the look again.
	var applied: int = turned.apply_count
	var face_before: ShaderMaterial = face
	await _settle()
	await _settle()
	assert_eq(turned.apply_count, applied, "no re-apply per snapshot")
	assert_eq(_material(turned, "face"), face_before, "the same material")
	# Runner tint, then death shade.
	_zombies().get_zombie(zombie_id).type_id = ZombieTypeDefinition.RUNNER_ID
	assert_true(await _wait(func() -> bool: return bool(_material(turned, "face").get_shader_parameter("turned_runner"))), "runner tint")
	assert_true(turned.actor.is_runner())
	assert_true(_zombies().apply_damage_to_zombie(zombie_id, LETHAL_DAMAGE, "test").ok)
	assert_true(await _wait(func() -> bool: return not bool(_material(turned, "face").get_shader_parameter("turned_runner"))), "a dead runner is not tinted")
	assert_not_null(turned.actor._parts[0].material_overlay, "the death shade")
	# A generic zombie keeps the modular body.
	assert_true(_zombies().spawn_zombie(_world, HERE + Vector3(-3.0, 0.0, 0.0)).ok)
	var generic_id: String = ""
	for id: String in _zombies().zombie_ids():
		if id != zombie_id:
			generic_id = id
	assert_true(await _wait(func() -> bool: return view.has_zombie_visual(generic_id)), "the generic zombie is shown")
	var generic: StyleAActor = view._zombie_actors.get(generic_id, null)
	# (Modular or the old model, by the chosen actor model set, as before.)
	assert_true(generic != null and not view._zombie_parts.has(generic_id) and generic.is_modular_zombie() == (StyleAModels.pilot_actor_scene_for("zombie") != null), "the generic body as before")
	# The corpse goes: the body and its caches are released.
	var actor: StyleAActor = turned.actor
	assert_true(await _wait(func() -> bool: return not view.has_zombie_visual(zombie_id)), "the corpse is removed")
	assert_false(is_instance_valid(actor), "the body was freed")
	assert_false(view._zombie_parts.has(zombie_id))
	assert_false(view._zombie_detail_keys.has(zombie_id))


# ------------------------------------------------------------ corpse-loot CL-07

func _corpse_mirror(service: NetworkService) -> ClientContainerState:
	return (service.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule).client_state


func _corpse_hat(state: ClientContainerState, container_id: String) -> String:
	if not state.has_container(container_id):
		return ""
	return str(state.get_container(container_id)[ClientContainerState.KEY_BODY].get("look", {}).get("outfit", {}).get("hat", ""))


## docs/15 CL-07 (user "2. ㅇㅇ"): a dead turned survivor is drawn with what
## its corpse still holds. The cap taken out leaves the drawn corpse for the
## one near (a real ClientView) and for a late joiner; the zombie's own look
## (what everyone saw while it walked) stays as it was.
func test_a_cap_taken_out_of_a_turned_survivors_corpse_leaves_its_drawn_body() -> void:
	assert_true(_start_server(1.0e9), "server started")
	var prepared: Array = _prepare("jisu", FEMALE_LOOK, true)
	var jisu: String = prepared[0]
	var cap: String = prepared[1]
	var watcher: String = _prepare("watcher", null)[0]
	var bootstrap: GameBootstrap = _start_session("watcher")
	if bootstrap == null:
		return
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_true(await _wait(func() -> bool: return view._player_parts.get(jisu, null) != null), "the watcher shows jisu alive")
	_turn(jisu)
	var zombie_id: String = _zombies().zombie_ids()[0] if _zombies().zombie_count() == 1 else ""
	assert_true(await _wait(func() -> bool: return view._zombie_parts.has(zombie_id)), "a turned survivor body")
	if not view._zombie_parts.has(zombie_id):
		return
	var turned: SurvivorParts = view._zombie_parts[zombie_id]
	assert_true(await _wait(func() -> bool: return _visible_names(turned.actor).has("hat_cap")), "the zombie wears the cap")
	var living_look: Dictionary = _zombies().get_zombie(zombie_id).look.duplicate(true)
	assert_true(_zombies().apply_damage_to_zombie(zombie_id, LETHAL_DAMAGE, "test").ok)
	var containers: ContainerService = _world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var body_id: String = containers.container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id))
	assert_false(body_id.is_empty(), "server: the corpse is a body")
	assert_true(await _wait(func() -> bool: return str(view._body_visuals.zombie_look_of(zombie_id).get("outfit", {}).get("hat", "")) == "cap"), "the watcher gets the corpse wearing the cap")
	await _settle()
	assert_true(_visible_names(turned.actor).has("hat_cap"), "the dead zombie is drawn with the cap")
	var applied: int = turned.apply_count
	# The watcher takes the cap out (through the server's own rules).
	containers.search_now(_world, body_id)
	assert_true(containers.try_open(_world, watcher, body_id).ok, "the watcher opens the corpse")
	var taken: ActionResult = containers.try_take(_world, watcher, body_id, cap, InventoryService.WHOLE_STACK)
	assert_true(taken.ok, "the watcher takes the cap: " + taken.reason)
	assert_true(await _wait(func() -> bool: return not _visible_names(turned.actor).has("hat_cap")), "the cap leaves the drawn corpse")
	await _settle()
	assert_eq(turned.apply_count, applied + 1, "applied once for the change")
	assert_eq(_zombies().get_zombie(zombie_id).look, living_look, "server: the zombie's own look is unchanged")
	assert_eq(str(view._zombie_look(zombie_id)[ZombieLook.KEY_DETAIL]["outfit"]["hat"]), "cap", "client: the zombie's own look is unchanged; only the corpse's is drawn")
	assert_eq(view._container_state.rejected_payload_count, 0)
	# A late joiner gets the corpse without the cap.
	_prepare("late", null)
	var late: NetworkService = await _cluster.join_client("late")
	if late == null:
		fail("the late joiner did not join")
		return
	assert_true(await _wait(func() -> bool: return _corpse_mirror(late).has_container(body_id)), "the late joiner sees the corpse")
	assert_eq(_corpse_hat(_corpse_mirror(late), body_id), "none", "without the cap")
	assert_eq(_corpse_mirror(late).get_container(body_id)[ClientContainerState.KEY_BODY], containers.public_body(containers.get_container(body_id)), "exactly what the server makes public")
