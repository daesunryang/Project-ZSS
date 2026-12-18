class_name LaunchConfig
extends RefCounted
## Parsed launch options (pure: no engine side effects, unit testable).
##
## User options come after `--` on the Godot command line, e.g.
##   godot --headless --path . -- --server --log-level=DEBUG --run-frames=120
##
## Role resolution order:
##   1. explicit `--server` / `--client`
##   2. the `dedicated_server` feature tag (dedicated server export)
##   3. client
## `--headless` alone does NOT imply server: a client can run headless for tests.

enum Role { CLIENT, SERVER }

const ARG_SERVER: String = "--server"
const ARG_CLIENT: String = "--client"
const ARG_LOG_LEVEL: String = "--log-level="
const ARG_WORLD_ID: String = "--world-id="
const ARG_RUN_FRAMES: String = "--run-frames="
const ARG_RUN_SECONDS: String = "--run-seconds="
const ARG_PORT: String = "--port="
const ARG_CONNECT: String = "--connect="
const ARG_PLAYER_KEY: String = "--player-key="
const ARG_SAVE_ROOT: String = "--save-root="
## Client (P2-T9): create the character with this name and the default
## appearance without showing the creation screen (headless clients, quick
## starts). The server still checks the name.
const ARG_CHARACTER_NAME: String = "--character-name="
## Client (C plan 3C, with --character-name=): the detailed look of that
## character as a JSON object (a SurvivorLook document). Only its being an
## object is checked here; the server checks the look.
const ARG_CHARACTER_LOOK: String = "--character-look="
## Server (busan-phase0): what a NEW world is made as, "procedural" or
## "busan_namgu" (BusanMapSettings.MAP_IDS), and the Busan regions it uses
## besides the default ones ("a,b"). A saved world keeps the kind it was
## made as; regions can be added to a saved Busan world.
const ARG_MAP: String = "--map="
const ARG_MAP_REGIONS: String = "--map-regions="
const REGION_SEPARATOR: String = ","
## Saves may only be redirected inside the user data directory.
const SAVE_ROOT_PREFIX: String = "user://"
const MIN_PORT: int = 1
const MAX_PORT: int = 65535
const MAX_WORLD_ID_LENGTH: int = 64
const WORLD_ID_PATTERN: String = "^[a-z0-9_]+$"
## 0 means "run until stopped".
const RUN_FOREVER: int = 0

var role: Role = Role.CLIENT
## How the role was chosen: "argument", "feature_tag" or "default".
var role_source: String = "default"
## Empty string means "use AppSettings.log_level".
var log_level_override: String = ""
## Empty string means "use AppSettings.default_world_id".
var world_id_override: String = ""
## Number of main-loop frames before a graceful shutdown (smoke tests). 0 = forever.
var run_frames: int = RUN_FOREVER
## Real seconds before a graceful shutdown (multi-process smoke tests). 0 = forever.
var run_seconds: float = 0.0
## 0 means "use NetworkSettings.port".
var port_override: int = 0
## Client: server address to connect to ("" = stay offline).
var connect_address: String = ""
## Client: optional port given as --connect=host:port (0 = use port settings).
var connect_port: int = 0
## Client: PROVISIONAL identity key (no authentication, docs/15 P1-1).
var player_key: String = ""
## Server: save root override ("" = SaveSettings default).
var save_root_override: String = ""
## Client: name of the character to create without a creation screen
## ("" = show the screen).
var character_name: String = ""
## Client: detailed look of that character ({} = a 13-slot request).
var character_look: Dictionary = {}
## Server: the map of a new world ("" = what BusanMapSettings.enabled says)
## and extra Busan regions.
var map_id: String = ""
var map_region_ids: PackedStringArray = []
## Parse problems. A non-empty list means the launch must be aborted.
var errors: PackedStringArray = []


## Parses `user_args` (OS.get_cmdline_user_args()). `is_dedicated_build`
## should be OS.has_feature("dedicated_server").
static func parse(user_args: PackedStringArray, is_dedicated_build: bool) -> LaunchConfig:
	var config: LaunchConfig = LaunchConfig.new()
	var wants_server: bool = false
	var wants_client: bool = false
	for arg: String in user_args:
		if arg == ARG_SERVER:
			wants_server = true
		elif arg == ARG_CLIENT:
			wants_client = true
		elif arg.begins_with(ARG_LOG_LEVEL):
			var level_text: String = arg.substr(ARG_LOG_LEVEL.length())
			if GameLogger.parse_level(level_text) < 0:
				config.errors.append("unknown log level '%s'" % level_text)
			else:
				config.log_level_override = level_text.to_upper()
		elif arg.begins_with(ARG_WORLD_ID):
			var world_id: String = arg.substr(ARG_WORLD_ID.length())
			if is_valid_world_id(world_id):
				config.world_id_override = world_id
			else:
				config.errors.append("invalid world id '%s'" % world_id)
		elif arg.begins_with(ARG_RUN_FRAMES):
			var frames_text: String = arg.substr(ARG_RUN_FRAMES.length())
			if frames_text.is_valid_int() and int(frames_text) >= 0:
				config.run_frames = int(frames_text)
			else:
				config.errors.append("invalid frame count '%s'" % frames_text)
		elif arg.begins_with(ARG_RUN_SECONDS):
			var seconds_text: String = arg.substr(ARG_RUN_SECONDS.length())
			if seconds_text.is_valid_float() and float(seconds_text) > 0.0:
				config.run_seconds = float(seconds_text)
			else:
				config.errors.append("invalid run seconds '%s'" % seconds_text)
		elif arg.begins_with(ARG_PORT):
			var port_text: String = arg.substr(ARG_PORT.length())
			if is_valid_port_text(port_text):
				config.port_override = int(port_text)
			else:
				config.errors.append("invalid port '%s'" % port_text)
		elif arg.begins_with(ARG_CONNECT):
			_parse_connect(config, arg.substr(ARG_CONNECT.length()))
		elif arg.begins_with(ARG_PLAYER_KEY):
			config.player_key = arg.substr(ARG_PLAYER_KEY.length())
			if config.player_key.is_empty():
				config.errors.append("empty player key")
		elif arg.begins_with(ARG_SAVE_ROOT):
			var root: String = arg.substr(ARG_SAVE_ROOT.length())
			if root.begins_with(SAVE_ROOT_PREFIX) and not root.contains(".."):
				config.save_root_override = root
			else:
				config.errors.append("save root must be inside user:// ('%s')" % root)
		elif arg.begins_with(ARG_CHARACTER_NAME):
			var given_name: String = arg.substr(ARG_CHARACTER_NAME.length())
			if given_name.strip_edges().is_empty() or given_name.length() > CharacterNameRules.HARD_MAX_LENGTH:
				config.errors.append("character name must have 1..%d characters" % CharacterNameRules.HARD_MAX_LENGTH)
			else:
				config.character_name = given_name
		elif arg.begins_with(ARG_CHARACTER_LOOK):
			var parsed: Variant = JSON.parse_string(arg.substr(ARG_CHARACTER_LOOK.length()))
			if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
				config.errors.append("--character-look must be a JSON object")
			else:
				config.character_look = parsed
		elif arg.begins_with(ARG_MAP):
			var wanted_map: String = arg.substr(ARG_MAP.length())
			if BusanMapSettings.is_map_id(wanted_map):
				config.map_id = wanted_map
			else:
				config.errors.append("unknown map '%s' (known: %s)" % [wanted_map, ", ".join(BusanMapSettings.MAP_IDS)])
		elif arg.begins_with(ARG_MAP_REGIONS):
			for region_id: String in arg.substr(ARG_MAP_REGIONS.length()).split(REGION_SEPARATOR, false):
				if not BusanMapIndex.is_region_id(region_id) or config.map_region_ids.has(region_id):
					config.errors.append("invalid map region '%s'" % region_id)
				else:
					config.map_region_ids.append(region_id)
			if config.map_region_ids.is_empty() and config.errors.is_empty():
				config.errors.append("--map-regions needs at least one region id")
		else:
			config.errors.append("unknown argument '%s'" % arg)

	if wants_server and wants_client:
		config.errors.append("--server and --client are mutually exclusive")
	elif wants_server:
		config.role = Role.SERVER
		config.role_source = "argument"
	elif wants_client:
		if is_dedicated_build:
			config.errors.append("--client is not available in a dedicated server build")
		config.role = Role.CLIENT
		config.role_source = "argument"
	elif is_dedicated_build:
		config.role = Role.SERVER
		config.role_source = "feature_tag"
	if config.role == Role.SERVER and not config.connect_address.is_empty():
		config.errors.append("--connect is only valid for clients")
	if config.role == Role.SERVER and not config.character_name.is_empty():
		config.errors.append("--character-name is only valid for clients")
	if not config.character_look.is_empty() and config.character_name.is_empty():
		config.errors.append("--character-look needs --character-name")
	if config.role != Role.SERVER and (not config.map_id.is_empty() or not config.map_region_ids.is_empty()):
		config.errors.append("--map and --map-regions are only valid for servers")
	if config.map_id == BusanMapSettings.MAP_ID_PROCEDURAL and not config.map_region_ids.is_empty():
		config.errors.append("--map-regions needs the Busan map")
	if not config.connect_address.is_empty() and config.player_key.is_empty():
		config.errors.append("--connect requires --player-key")
	return config


static func _parse_connect(config: LaunchConfig, value: String) -> void:
	var host: String = value
	var separator: int = value.rfind(":")
	if separator >= 0:
		host = value.substr(0, separator)
		var port_text: String = value.substr(separator + 1)
		if not is_valid_port_text(port_text):
			config.errors.append("invalid connect port '%s'" % port_text)
			return
		config.connect_port = int(port_text)
	if host.is_empty():
		config.errors.append("empty connect host")
		return
	config.connect_address = host


static func is_valid_port_text(text: String) -> bool:
	return text.is_valid_int() and int(text) >= MIN_PORT and int(text) <= MAX_PORT


## World ids are lowercase ASCII letters, digits and underscores (safe as a
## save directory name, docs/10 §3).
static func is_valid_world_id(world_id: String) -> bool:
	if world_id.is_empty() or world_id.length() > MAX_WORLD_ID_LENGTH:
		return false
	var regex: RegEx = RegEx.create_from_string(WORLD_ID_PATTERN)
	return regex.search(world_id) != null


func is_server() -> bool:
	return role == Role.SERVER


func role_name() -> String:
	return "server" if role == Role.SERVER else "client"
