class_name TerrainNetModule
extends NetModule
## What a client needs to work out the land of the generated map by itself
## (F-34, docs/09 §15.3.2): rivers, bridges, trees, ground kinds, streets.
## This module has NO RPC of its own, and no land is ever sent.
##
## The join fragment is ProceduralMapService.describe_for_clients() (the
## world seed as text, the generator version, the legacy cells, the size of
## the play area and of a building tile, the generator's fingerprint, the
## kind of map and the region packs of a Busan world), or
## {} when the server has no generated map. It is the same for every
## joining peer, with or without a character: it is no secret (whoever
## walks the map sees it) and decides nothing.
##
## The client keeps it in `client_terrain` (ClientTerrain describes the
## format, checks everything and explains how it is combined with the map
## layout of WorldCellNetModule). Presentation draws from it
## (TerrainVisuals); the server alone decides where anybody can walk.

const MODULE_NAME: String = "TerrainNet"

## Client: the terrain worked out from the server's description.
var client_terrain: ClientTerrain = null
## Client diagnostics: join fragments that held no usable description (an
## empty fragment is not one of them).
var rejected_fragment_count: int = 0

var _world: ServerWorld = null
var _map_bound: bool = false


## `settings`: the generator settings the client works the terrain out
## with; null = the shipped ones (tests give their own).
## `busan_settings`: the Busan map settings of this process (a client reads
## its own region packs from there); null = the shipped ones.
func _init(settings: ProceduralMapSettings = null, busan_settings: BusanMapSettings = null) -> void:
	name = MODULE_NAME
	client_terrain = ClientTerrain.new(settings, busan_settings)


# ------------------------------------------------------------ server side

func on_server_started(world: ServerWorld) -> void:
	_world = world


## The description of the generated map ({} without one).
func build_join_fragment(_player_id: String) -> Dictionary:
	if _world == null:
		return {}
	var map: ProceduralMapService = _world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
	return ClientTerrain.describe(map.describe_for_clients()) if map != null else {}


# ------------------------------------------------------------ client side

func apply_join_fragment(fragment: Dictionary) -> void:
	_bind_map()
	var reason: String = client_terrain.apply(fragment)
	if reason.is_empty():
		return
	rejected_fragment_count += 1
	GameLogger.warning("net", "terrain description of the join snapshot ignored", {"reason": reason, "module": MODULE_NAME, "operation": "apply_join_fragment"})


## Gives the terrain the map layout it is combined with, once.
func _bind_map() -> void:
	if _map_bound or network == null:
		return
	var cells: WorldCellNetModule = network.get_module(WorldCellNetModule.MODULE_NAME) as WorldCellNetModule
	if cells == null:
		GameLogger.error("net", "the world cell module is missing; the terrain cannot be worked out", {"module": MODULE_NAME, "operation": "apply_join_fragment"})
		return
	_map_bound = true
	client_terrain.bind_map(cells.client_map)
