class_name VisionField
extends RefCounted
## What the local player sees right now and has seen before (docs/11 §2.22).
## Client-only and node-free: VisionPresenter feeds it walls, doors and
## buildings and hands its two small pictures to the shaders.
##
## The sight picture: one byte a tile around the eye tile, VisionLos.REACHED
## where a straight line of sight reaches. It is made again only when the
## player steps onto another tile or something that stops sight changes.
##
## The map picture: four numbers a tile, around a middle that moves only when
## the player nears its edge: the tile is in the open (1) or inside a building
## (0); how bright the inside is while out of view (never seen, or seen
## before); the tile belongs to the building the player stands in (1); the
## height up to which the tile is darkened (a ground floor's ceiling).

const SIGHT_CHANGED: int = 1
const MAP_CHANGED: int = 2
const NO_BUILDING: int = -1
const MAP_CHANNELS: int = 4
const CHANNEL_OPEN: int = 0
const CHANNEL_BRIGHTNESS: int = 1
const CHANNEL_OWN: int = 2
const CHANNEL_CEILING: int = 3
## Ceiling of a tile with no building beside it: nothing is that high.
const OPEN_CEILING_M: float = 10000.0
const HALF_TILE: float = 0.5
const RING_TILES: int = 1
## What stands on an edge sight passes: nothing special, a wall with a window, the open front of a shop.
const GLAZED_NONE: int = 0
const GLAZED_WINDOW: int = 1
const GLAZED_FRONT: int = 2

class Building:
	var building_id: String
	var rect: Rect2i
	var tiles: Array[Vector2i] = []
	var ring: Array[Vector2i] = []
	var floor_y: float
	var top_y: float

var _settings: VisionSettings
var _module_m: float
var _grid: VisionGrid = VisionGrid.new()
var _los: VisionLos
var _glazed: Dictionary[int, int] = {}
var _buildings: Array[Building] = []
var _building_numbers: Dictionary[String, int] = {}
var _building_of: Dictionary[Vector2i, int] = {}
var _buildings_by_chunk: Dictionary[Vector2i, PackedInt32Array] = {}
var _has_eye: bool = false
var _eye_tile: Vector2i = Vector2i.ZERO
var _eye: Vector3 = Vector3.ZERO
var _forward: Vector2 = Vector2(0.0, -1.0)
var _marked_yaw: float = 0.0
var _sight_stale: bool = true
var _flags: PackedByteArray = []
var _sight: PackedByteArray = []
var _own: int = NO_BUILDING
var _map_side: int
var _map_centre: Vector2i = Vector2i.ZERO
var _map_ready: bool = false
var _map: PackedFloat32Array = []
var _recomputes: int = 0


func _init(settings: VisionSettings, module_m: float) -> void:
	_settings = settings if settings != null else VisionSettings.new()
	_module_m = maxf(module_m, 0.01)
	_los = VisionLos.new(ceili(_settings.sight_radius_m / _module_m), _settings.angle_bins)
	_map_side = maxi(_settings.window_tiles, _los.side() + 2)
	_sight.resize(_los.side() * _los.side())


func settings() -> VisionSettings:
	return _settings


func module_m() -> float:
	return _module_m


func grid() -> VisionGrid:
	return _grid


func tile_of(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / _module_m), floori(position.z / _module_m))


## A wall or a door on an edge of the building grid stands (and is shut) or not.
func set_edge(slot: Vector3i, blocks: bool) -> void:
	var before: int = _grid.revision()
	_grid.set_edge(slot, blocks and not _glazed.has(StructureGrid.slot_key(slot)))
	if _grid.revision() != before and _near_eye(Vector2i(slot.x, slot.y)):
		_sight_stale = true


## Whether the edge has a window or an open shop front in it: sight passes whatever stands there.
func is_glazed(slot: Vector3i) -> bool:
	return _glazed.has(StructureGrid.slot_key(slot))


## GLAZED_WINDOW, GLAZED_FRONT or GLAZED_NONE for an edge.
func glazed_kind(slot: Vector3i) -> int:
	return _glazed.get(StructureGrid.slot_key(slot), GLAZED_NONE)


func has_building(building_id: String) -> bool:
	return _building_numbers.has(building_id)


## Makes a building known: its tiles are inside, sight passes its `glazed`
## edges (windows, open shop fronts), its ground floor stands on `floor_y`
## (world metres, as drawn) and nothing of it is higher than `top_y`.
func add_building(definition: MapBuildingDefinition, floor_y: float, top_y: float, glazed: Array[Vector3i] = []) -> int:
	if definition == null:
		return NO_BUILDING
	if _building_numbers.has(definition.building_id):
		return _building_numbers[definition.building_id]
	var building: Building = Building.new()
	building.building_id = definition.building_id
	building.rect = Rect2i(definition.origin_tile, definition.size_tiles)
	building.floor_y = floor_y
	building.top_y = top_y
	var number: int = _buildings.size()
	for z: int in definition.size_tiles.y:
		for x: int in definition.size_tiles.x:
			if definition.has_tile(Vector2i(x, z)):
				var tile: Vector2i = definition.origin_tile + Vector2i(x, z)
				building.tiles.append(tile)
				_building_of[tile] = number
				_grid.set_flag(tile, VisionLos.INTERIOR, true)
	var ringed: Dictionary[Vector2i, bool] = {}
	for tile: Vector2i in building.tiles:
		for dz: int in range(-RING_TILES, RING_TILES + 1):
			for dx: int in range(-RING_TILES, RING_TILES + 1):
				var beside: Vector2i = tile + Vector2i(dx, dz)
				if _building_of.get(beside, NO_BUILDING) != number and not ringed.has(beside):
					ringed[beside] = true
					building.ring.append(beside)
	_buildings.append(building)
	_building_numbers[definition.building_id] = number
	var low: Vector2i = VisionGrid.chunk_of(building.rect.position - Vector2i.ONE * RING_TILES)
	var high: Vector2i = VisionGrid.chunk_of(building.rect.end + Vector2i.ONE * RING_TILES)
	for chunk_z: int in range(low.y, high.y + 1):
		for chunk_x: int in range(low.x, high.x + 1):
			var listed: PackedInt32Array = _buildings_by_chunk.get(Vector2i(chunk_x, chunk_z), PackedInt32Array())
			listed.append(number)
			_buildings_by_chunk[Vector2i(chunk_x, chunk_z)] = listed
	add_glazed(glazed)
	if _has_eye and _near_eye(building.rect.get_center()):
		_sight_stale = true
		# The eye tile may now be inside; the pictures are drawn again on the next update.
		_map_ready = false
	return number


## Edges with a window (GLAZED_WINDOW) or an open shop front (GLAZED_FRONT) in them: sight passes them from now on.
func add_glazed(slots: Array[Vector3i], kind: int = GLAZED_WINDOW) -> void:
	for slot: Vector3i in slots:
		var key: int = StructureGrid.slot_key(slot)
		if _glazed.has(key):
			continue
		_glazed[key] = kind
		var before: int = _grid.revision()
		_grid.set_edge(slot, false)
		if _grid.revision() != before and _near_eye(Vector2i(slot.x, slot.y)):
			_sight_stale = true


## The building a tile is inside of, NO_BUILDING in the open.
func building_at(tile: Vector2i) -> int:
	return _building_of.get(tile, NO_BUILDING)


func building_id(number: int) -> String:
	return _buildings[number].building_id if number >= 0 and number < _buildings.size() else ""


## Nothing of the building is higher than this (world metres, as drawn).
func building_top_y(number: int) -> float:
	return _buildings[number].top_y if number >= 0 and number < _buildings.size() else 0.0


func building_floor_y(number: int) -> float:
	return _buildings[number].floor_y if number >= 0 and number < _buildings.size() else 0.0


## The tiles a building lies within (its plan may leave some of them out).
func building_rect(number: int) -> Rect2i:
	return _buildings[number].rect if number >= 0 and number < _buildings.size() else Rect2i()


## The building the local player stands in, NO_BUILDING outside.
func own_building() -> int:
	return _own


func is_inside() -> bool:
	return _own != NO_BUILDING


## Moves the eye. `eye` is the local player's position, `yaw` the orbit
## camera's. Returns SIGHT_CHANGED and/or MAP_CHANGED when a picture changed.
func update(eye: Vector3, yaw: float) -> int:
	var changes: int = 0
	var tile: Vector2i = tile_of(eye)
	_eye = eye
	_forward = VisionLos.forward_of_yaw(yaw)
	var mark: bool = false
	if not _has_eye or tile != _eye_tile or _sight_stale or not _map_ready:
		_has_eye = true
		_eye_tile = tile
		var margin: int = (_map_side - _los.side()) / 2
		if not _map_ready or maxi(absi(tile.x - _map_centre.x), absi(tile.y - _map_centre.y)) > margin:
			_map_centre = tile
			_own = building_at(tile)
			_draw_map()
			changes |= MAP_CHANGED
		elif building_at(tile) != _own:
			_mark_own(false)
			_own = building_at(tile)
			_mark_own(true)
			changes |= MAP_CHANGED
		_flags = _grid.window(tile, _los.window_radius())
		_sight = _los.compute(_flags)
		_sight_stale = false
		_recomputes += 1
		changes |= SIGHT_CHANGED
		mark = true
	if mark or absf(angle_difference(yaw, _marked_yaw)) >= deg_to_rad(_settings.yaw_step_deg):
		_marked_yaw = yaw
		if _remember():
			changes |= MAP_CHANGED
	return changes


## Whether somebody or something lying at `position` is drawn for the local
## player. In the open, seen from the open: always (nothing changes out of
## doors). Inside a building, or seen from inside one: only in view, that is
## with a line of sight and either in front of the camera or very near.
## `height_m` is how high it stands above the floor the eye stands on.
func shows(position: Vector3, height_m: float = 0.0) -> bool:
	if not _settings.enabled or not _has_eye:
		return true
	var tile: Vector2i = tile_of(position)
	if _own == NO_BUILDING and not _grid.is_interior(tile):
		return true
	if absf(height_m) >= _settings.ceiling_height_m:
		return false
	var index: int = _los.index_of(tile - _eye_tile)
	if index < 0 or _sight[index] == 0:
		return false
	var offset: Vector2 = Vector2(position.x - _eye.x, position.z - _eye.z)
	return VisionLos.offset_in_view(offset, _forward, deg_to_rad(_settings.view_half_angle_deg), _settings.behind_radius_m)


## Whether a straight line of sight reaches the tile (whichever way the camera looks).
func reaches(tile: Vector2i) -> bool:
	var index: int = _los.index_of(tile - _eye_tile)
	return _has_eye and index >= 0 and _sight[index] != 0


func was_seen(tile: Vector2i) -> bool:
	return _grid.flags_at(tile) & VisionLos.SEEN != 0


## How often the line of sight has been worked out (for tests and timing).
func recompute_count() -> int:
	return _recomputes


func eye_tile() -> Vector2i:
	return _eye_tile


## The sight picture: sight_side() rows of sight_side() bytes, its first tile at sight_origin_tile().
func sight_bytes() -> PackedByteArray:
	return _sight


func sight_side() -> int:
	return _los.side()


func sight_origin_tile() -> Vector2i:
	return _eye_tile - Vector2i.ONE * _los.window_radius()


## The map picture: map_side() rows of map_side() tiles, MAP_CHANNELS floats each.
func map_floats() -> PackedFloat32Array:
	return _map


func map_side() -> int:
	return _map_side


func map_origin_tile() -> Vector2i:
	@warning_ignore("integer_division")
	return _map_centre - Vector2i.ONE * (_map_side / 2)


## One number of the map picture at a tile (CHANNEL_*), NAN outside the picture.
func map_value(tile: Vector2i, channel: int) -> float:
	var index: int = _map_index(tile)
	return NAN if index < 0 or _map.is_empty() else _map[index + channel]


func _near_eye(tile: Vector2i) -> bool:
	if not _has_eye:
		return true
	@warning_ignore("integer_division")
	var reach: int = _map_side / 2 + RING_TILES
	return absi(tile.x - _eye_tile.x) <= reach and absi(tile.y - _eye_tile.y) <= reach


func _map_index(tile: Vector2i) -> int:
	var at: Vector2i = tile - map_origin_tile()
	if at.x < 0 or at.y < 0 or at.x >= _map_side or at.y >= _map_side:
		return -1
	return (at.y * _map_side + at.x) * MAP_CHANNELS


func _brightness_of(tile: Vector2i) -> float:
	return _settings.remembered_brightness if was_seen(tile) else _settings.unseen_brightness


## Draws the whole map picture around its middle.
func _draw_map() -> void:
	var blank: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 0.0, OPEN_CEILING_M])
	_map = PackedFloat32Array()
	var row: PackedFloat32Array = PackedFloat32Array()
	for _x: int in _map_side:
		row.append_array(blank)
	for _z: int in _map_side:
		_map.append_array(row)
	var origin: Vector2i = map_origin_tile()
	var low: Vector2i = VisionGrid.chunk_of(origin)
	var high: Vector2i = VisionGrid.chunk_of(origin + Vector2i.ONE * (_map_side - 1))
	var drawn: Dictionary[int, bool] = {}
	for chunk_z: int in range(low.y, high.y + 1):
		for chunk_x: int in range(low.x, high.x + 1):
			for number: int in _buildings_by_chunk.get(Vector2i(chunk_x, chunk_z), PackedInt32Array()):
				if drawn.has(number):
					continue
				drawn[number] = true
				var building: Building = _buildings[number]
				var ceiling: float = building.floor_y + _settings.ceiling_height_m
				for tile: Vector2i in building.ring:
					var ring_index: int = _map_index(tile)
					if ring_index >= 0 and _map[ring_index + CHANNEL_OPEN] > HALF_TILE:
						_map[ring_index + CHANNEL_CEILING] = ceiling
				for tile: Vector2i in building.tiles:
					var index: int = _map_index(tile)
					if index >= 0:
						_map[index + CHANNEL_OPEN] = 0.0
						_map[index + CHANNEL_BRIGHTNESS] = _brightness_of(tile)
						_map[index + CHANNEL_CEILING] = ceiling
	_mark_own(true)
	_map_ready = true


## Writes or clears the "the player's own building" mark, the building and the ring around it.
func _mark_own(on: bool) -> void:
	if _own == NO_BUILDING or _map.is_empty():
		return
	var value: float = 1.0 if on else 0.0
	var building: Building = _buildings[_own]
	for tile: Vector2i in building.tiles:
		var index: int = _map_index(tile)
		if index >= 0:
			_map[index + CHANNEL_OWN] = value
	for tile: Vector2i in building.ring:
		var index: int = _map_index(tile)
		if index >= 0:
			_map[index + CHANNEL_OWN] = value


## Marks what is in view now as seen. Returns whether a tile was new.
func _remember() -> bool:
	var fresh: PackedInt32Array = PackedInt32Array()
	_los.in_view(_sight, _forward, deg_to_rad(_settings.view_half_angle_deg), _settings.behind_radius_m / _module_m, _flags, fresh)
	if fresh.is_empty():
		return false
	var side: int = _los.side()
	var origin: Vector2i = sight_origin_tile()
	for window_index: int in fresh:
		@warning_ignore("integer_division")
		var tile: Vector2i = origin + Vector2i(window_index % side, window_index / side)
		_grid.set_flag(tile, VisionLos.SEEN, true)
		_flags[window_index] = _flags[window_index] | VisionLos.SEEN
		var index: int = _map_index(tile)
		if index >= 0:
			_map[index + CHANNEL_BRIGHTNESS] = _settings.remembered_brightness
	return true
