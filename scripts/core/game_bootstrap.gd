class_name GameBootstrap
extends Node
## Starts a client or server session (docs/09 §4 GameBootstrap).
##
## Lifecycle: created by Main, `start()` called once, then lives as long as
## the session. Server sessions never load presentation scenes; scene paths
## are loaded lazily per role so the server does not even load client
## resources.
##
## Networking: a server always loads (or creates) the authoritative world and
## listens; a client connects only when launched with --connect. The
## NetworkService node sits at GameBootstrap/NetworkService in every process
## so RPC node paths match between server and clients.

signal session_started(role_name: String, world_id: String)

const WORLD_SCENE_PATH: String = "res://scenes/world/game_world.tscn"
const CLIENT_VIEW_SCENE_PATH: String = "res://scenes/main/client_view.tscn"
const NETWORK_NODE_NAME: String = "NetworkService"

var _world: GameWorld = null
var _client_view: Node = null
var _role_name: String = ""
var _network: NetworkService = null


## Builds the session for `config`. Returns OK or an error code (already logged).
func start(config: LaunchConfig, settings: AppSettings) -> Error:
	if _world != null:
		GameLogger.error("bootstrap", "start() called twice", {"operation": "bootstrap_start"})
		return ERR_ALREADY_IN_USE
	_role_name = config.role_name()
	var world_id: String = config.world_id_override if not config.world_id_override.is_empty() else settings.default_world_id

	var world_scene: PackedScene = _load_scene(WORLD_SCENE_PATH)
	if world_scene == null:
		return ERR_CANT_OPEN
	var world: GameWorld = world_scene.instantiate() as GameWorld
	if world == null:
		GameLogger.error("bootstrap", "world scene root is not a GameWorld", {"path": WORLD_SCENE_PATH, "operation": "bootstrap_start"})
		return ERR_INVALID_DATA
	var setup_result: Error = world.setup(world_id)
	if setup_result != OK:
		world.free()
		return setup_result
	_world = world
	add_child(_world)

	if not config.is_server():
		var view_scene: PackedScene = _load_scene(CLIENT_VIEW_SCENE_PATH)
		if view_scene == null:
			return ERR_CANT_OPEN
		_client_view = view_scene.instantiate()
		add_child(_client_view)

	var network_result: Error = _start_network(config, settings, world_id)
	if network_result != OK:
		return network_result

	GameLogger.info("bootstrap", "session started", {
		"role": _role_name, "role_source": config.role_source, "world_id": world_id,
	})
	session_started.emit(_role_name, world_id)
	return OK


func get_world() -> GameWorld:
	return _world


## Client presentation root, or null on the server.
func get_client_view() -> Node:
	return _client_view


func get_role_name() -> String:
	return _role_name


## The session's NetworkService, or null for an offline client.
func get_network() -> NetworkService:
	return _network


func _start_network(config: LaunchConfig, settings: AppSettings, world_id: String) -> Error:
	if not config.is_server() and config.connect_address.is_empty():
		return OK  # offline client (no --connect)
	var network_settings: NetworkSettings = NetworkSettings.load_or_default()
	var errors: PackedStringArray = network_settings.validate()
	if not errors.is_empty():
		GameLogger.error("bootstrap", "invalid network settings", {"errors": "; ".join(errors), "operation": "start_network"})
		return ERR_INVALID_DATA
	var composition: CompositionConfig = CompositionConfig.from_defaults()
	if config.is_server():
		# P3-3: a dedicated server's world gets the test map content (buildings
		# and containers), once. Compositions built elsewhere (tests, tools)
		# get none unless they ask for it (docs/09 §15.3).
		composition.map_content = MapContentDefinition.load_or_null()
		# F-33: and the generated map around it (towns and farms, placed cell by
		# cell the first time a cell is loaded, docs/09 §15.3.1).
		composition.procedural_map = ProceduralMapSettings.load_or_null()
		# busan-phase0: what a NEW world is made as (--map=, --map-regions=;
		# without them data/tuning/busan_map_settings.tres decides, which
		# ships with the procedural map). A saved world keeps its kind.
		composition.map_id = config.map_id
		composition.map_region_ids = config.map_region_ids
		# A new Busan world has nothing at the origin (it lies outside the
		# baked area): no development items and no development zombies there.
		if composition.busan_map != null and (config.map_id == BusanMapSettings.MAP_ID_BUSAN or (config.map_id.is_empty() and composition.busan_map.enabled)):
			composition.dev_seed = DevWorldSeed.new()
			composition.zombie = composition.zombie.duplicate() as ZombieSettings
			composition.zombie.dev_spawn_count = 0
		# P4-1: and the dev NPCs, once (docs/09 §17.1). F-28: with the generated
		# map each lives alone in a generated building chosen with the world
		# seed (docs/09 §17.13); without it, in the buildings of the test map
		# their definitions name. Without the map there is nowhere to place them.
		if composition.map_content != null:
			composition.npc_roster = NpcRoster.load_or_null()
	errors = composition.validate()
	if not errors.is_empty():
		GameLogger.error("bootstrap", "invalid gameplay settings", {"errors": "; ".join(errors), "operation": "start_network"})
		return ERR_INVALID_DATA
	_network = NetworkService.new()
	_network.name = NETWORK_NODE_NAME
	add_child(_network)
	var module_result: Error = ServerComposition.install_net_modules(_network, composition)
	if module_result != OK:
		return module_result
	if config.is_server():
		# P2-T9: a dedicated server asks players to create their characters
		# (data/tuning/character_settings.tres). Compositions built elsewhere
		# (tests, tools) keep the compatible default (docs/09 §14.24).
		composition.require_character_creation = composition.character.server_requires_character_creation
		return _start_server(config, settings, network_settings, composition, world_id)
	# P2-T9: --character-name= creates the character without the screen.
	if not config.character_name.is_empty():
		var character_net: CharacterNetModule = _network.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule
		if character_net != null:
			# The 13 slots name the sex the look names (the server refuses a mismatch).
			var slots: Dictionary = {"sex": config.character_look["sex"]} if config.character_look.get("sex") is String else {}
			character_net.set_auto_create(config.character_name, slots, config.character_look)
	var port: int = config.connect_port if config.connect_port > 0 else (config.port_override if config.port_override > 0 else network_settings.port)
	return _network.start_client(config.connect_address, port, config.player_key, network_settings)


func _start_server(config: LaunchConfig, settings: AppSettings, network_settings: NetworkSettings, composition: CompositionConfig, world_id: String) -> Error:
	var save_root: String = config.save_root_override if not config.save_root_override.is_empty() else settings.save_root
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(save_root, settings.save_backup_keep), composition, settings.background_world_saves, Callable(), settings.background_cell_loads)
	var server_world: ServerWorld = persistence.load_or_create(world_id)
	if server_world == null:
		return ERR_FILE_CORRUPT
	var port: int = config.port_override if config.port_override > 0 else network_settings.port
	return _network.start_server(server_world, persistence, network_settings, port)


func _load_scene(path: String) -> PackedScene:
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		GameLogger.error("bootstrap", "failed to load scene", {"path": path, "operation": "load_scene"})
	return scene
