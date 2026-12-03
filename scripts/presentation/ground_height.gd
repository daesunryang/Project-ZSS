class_name GroundHeight
extends RefCounted
## How high the drawn ground is at a place of the world (busan-phase0,
## notes/busan-phase0.md §3.3 E6, "H1"). SHOWN ONLY: the server's rules are
## flat, every position that is sent or compared stays on y = 0. A client
## adds this height when it places what it draws: people, zombies, NPCs,
## structures, items, containers, decoration, the camera.
##
## 0.0 everywhere unless the bound terrain is a known Busan map, so on the
## procedural map (and while the terrain is unknown) everything stands
## where it always stood.
##
## One lookup for the whole client process, not an object that is handed
## around: what is drawn is placed in a dozen classes that another branch
## reworks, and each needs one line this way. The last bound terrain is the
## one that counts (a process shows one world).
##
## The lands of the cells last asked about are kept here (CACHE_CELLS), so
## a lookup per person per frame never works a cell out again while the
## generator's own cache is emptied by the terrain being built around.

const CACHE_CELLS: int = 128

static var _terrain: ClientTerrain = null
## The revision of `_terrain` the fields below belong to.
static var _revision: int = -1
## Counts every time the answers may have changed (see revision()).
static var _epoch: int = 0
static var _generator: BusanMapGenerator = null
static var _cell_m: float = 0.0
static var _module_m: float = 0.0
static var _cells: Dictionary[Vector2i, BusanCellTerrain] = {}
## The looks of the Busan map (how high a storey is drawn), loaded when
## first asked for.
static var _looks: BusanPresentationSettings = null


## The terrain heights are read from, from now on (TerrainNetModule.client_terrain).
static func bind(terrain: ClientTerrain) -> void:
	_terrain = terrain
	_revision = -1
	_epoch += 1
	_forget()


## Forgets `terrain` when it is the bound one (a view that goes away).
static func unbind(terrain: ClientTerrain) -> void:
	if _terrain == terrain:
		bind(null)


## True when at() is 0.0 everywhere: no terrain, an unknown one, or a map
## without heights (the procedural map).
static func is_flat() -> bool:
	_refresh()
	return _generator == null


## Changes whenever at() may answer differently than before (the bound
## terrain changed). What is placed once and kept is placed again then.
static func revision() -> int:
	_refresh()
	return _epoch


## The height of the drawn ground at a world position, metres (x and z
## count, y is ignored).
static func at(position: Vector3) -> float:
	_refresh()
	if _generator == null:
		return 0.0
	var cell: Vector2i = Vector2i(floori(position.x / _cell_m), floori(position.z / _cell_m))
	var land: BusanCellTerrain = _cells.get(cell, null)
	if land == null:
		land = _generator.terrain_of(cell) as BusanCellTerrain
		if land == null:
			return 0.0
		if _cells.size() >= CACHE_CELLS:
			_cells.clear()
		_cells[cell] = land
	return land.height_m_at(Vector2(position.x / _module_m - float(cell.x * land.tiles_per_cell), position.z / _module_m - float(cell.y * land.tiles_per_cell)))


## How far above its eaves the roof of a building is drawn: the height of
## the storeys above the first, which the Busan map draws as a shell
## (BusanTerrainVisuals). 0.0 on any other map and for a building of one
## storey, so there the roof lies where it always lay.
static func roof_lift_m(building: ProceduralBuilding) -> float:
	_refresh()
	if _generator == null or building == null:
		return 0.0
	if _looks == null:
		_looks = BusanPresentationSettings.load_or_default()
	return float(BusanTerrainGeometry.shell_storeys(_generator.levels_of(building), _looks)) * _looks.storey_height_m


## `position` moved up by the height of the ground under it.
static func lifted(position: Vector3) -> Vector3:
	return position + Vector3(0.0, at(position), 0.0)


## A point that is seen above the drawn ground (a camera), put where it
## would be over the flat ground the rules know: as much lower as the
## ground under `reference` (the local player) is high. Rays against the
## flat ground start here.
static func flattened(point: Vector3, reference: Vector3) -> Vector3:
	return point - Vector3(0.0, at(reference), 0.0)


static func _refresh() -> void:
	var now: int = _terrain.revision if _terrain != null else -1
	if now == _revision:
		return
	_revision = now
	_epoch += 1
	_forget()
	if _terrain == null or not _terrain.is_known():
		return
	var generator: BusanMapGenerator = _terrain.generator() as BusanMapGenerator
	if generator == null or not generator.is_usable() or generator.cell_size_m() <= 0.0 or _terrain.grid_module_m() <= 0.0:
		return
	_generator = generator
	_cell_m = generator.cell_size_m()
	_module_m = _terrain.grid_module_m()


static func _forget() -> void:
	_generator = null
	_cell_m = 0.0
	_module_m = 0.0
	_cells.clear()
