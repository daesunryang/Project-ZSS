class_name NavigationService
extends ServerSystem
## Structure-aware query seam for path searches and line blocking. This
## system owns no world graph; every query reads BuildingService's current
## public edge state. Only the rooms of is_shut_off() are kept for a moment.

const SYSTEM_ID: String = "navigation"

## The tiles one can walk to from a place, as they were a moment ago.
class _Room:
	extends RefCounted
	var tiles: Dictionary[Vector2i, bool] = {}
	## False: there are more than closed_room_max_tiles, and not all are here.
	var is_closed: bool = false
	var blocking_edge_count: int = 0
	var looked_at: float = 0.0


var settings: NavigationSettings
var _clock: WorldClock
## Rooms somebody asked about less than replan_timeout_sec ago.
var _rooms: Array[_Room] = []
var _building: BuildingService
var _finder: GridPathFinder
var _edge_query: Callable


func _init(value: NavigationSettings) -> void:
	settings = value


func get_system_id() -> String:
	return SYSTEM_ID


func on_registered(world: ServerWorld) -> void:
	_clock = world.clock
	_building = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	if _building != null:
		_finder = GridPathFinder.new(_building.grid)
		_edge_query = Callable(_building, "is_edge_blocked")


func find_path(from: Vector3, to: Vector3, max_expanded_nodes: int = -1) -> GridPathResult:
	var search: GridPathSearch = begin_search(from, to, max_expanded_nodes)
	if search == null:
		return GridPathResult.new()
	return search.advance(settings.max_expanded_nodes)


func begin_search(from: Vector3, to: Vector3, max_expanded_nodes: int = -1) -> GridPathSearch:
	if _building == null:
		return null
	if _finder == null:
		_finder = GridPathFinder.new(_building.grid)
		_edge_query = Callable(_building, "is_edge_blocked")
	var node_limit: int = settings.max_expanded_nodes
	if max_expanded_nodes >= 0:
		node_limit = mini(node_limit, max_expanded_nodes)
	return _finder.begin_search(from, to, _edge_query, node_limit, settings.max_search_radius_m, settings.max_search_msec)


func blocking_edge_count() -> int:
	return _building.blocking_edge_count() if _building != null else 0


## Whether walls and closed doors all around `to` keep whoever is at `from` from
## walking there. A search finds that out only after it looked at everything
## around `from`; this looks at the other, smaller side.
func is_shut_off(from: Vector3, to: Vector3) -> bool:
	if blocking_edge_count() == 0:
		return false
	var room: _Room = _room_of(_building.grid.tile_of(to))
	return room.is_closed and not room.tiles.has(_building.grid.tile_of(from))


func _room_of(tile: Vector2i) -> _Room:
	_rooms = _rooms.filter(func(room: _Room) -> bool: return room.blocking_edge_count == blocking_edge_count() and _clock.action_time_sec - room.looked_at < settings.replan_timeout_sec)
	for room: _Room in _rooms:
		if room.tiles.has(tile):
			return room
	var found: _Room = _Room.new()
	found.blocking_edge_count = blocking_edge_count()
	found.looked_at = _clock.action_time_sec
	found.tiles[tile] = true
	var reached: Array[Vector2i] = [tile]
	var next: int = 0
	while next < reached.size() and reached.size() <= settings.closed_room_max_tiles:
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var beyond: Vector2i = reached[next] + StructureGrid.SIDE_DIRECTIONS[side]
			if not found.tiles.has(beyond) and not _building.is_edge_blocked(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, reached[next], side)):
				found.tiles[beyond] = true
				reached.append(beyond)
		next += 1
	found.is_closed = reached.size() <= settings.closed_room_max_tiles
	_rooms.append(found)
	return found


## ServerSystem line query hook. Floors, blueprints and open doors are not
## in BuildingService's live blocker set and therefore do not block; windows
## and fences stop bodies only.
func is_line_blocked(from: Vector3, to: Vector3) -> bool:
	if _building == null or _building.blocking_edge_count() == 0:
		return false
	return _building.is_line_blocked(from, to)


func blocks_lines() -> bool:
	return true


