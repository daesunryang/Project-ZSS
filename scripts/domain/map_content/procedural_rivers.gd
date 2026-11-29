class_name ProceduralRivers
extends RefCounted
## The rivers of the generated map (F-34, docs/09 §15.3.2). Pure: made from
## random numbers of the world seed, asked tile by tile or cell by cell;
## nothing of the whole map is stored.
##
## A river is the graph of a function across the whole map: one that flows
## along z has its middle at x = f(z), one that flows along x at z = f(x),
## where f is a place plus two sine waves (a wide bend and a narrow one).
## Its water is every tile within `half_width` tiles of the middle on its
## line, joined to the next line so the water never breaks. A river
## therefore cuts the map in two: two places are on the same bank exactly
## when they are on the same side of f (same_bank()), and the only ways
## across are bridges.
##
## Footbridges: every `footbridge_spacing` lines a few lines of the river
## are a bridge straight across it, so a river can be crossed where no road
## does. Road bridges are decided by ProceduralMapGenerator (it knows the
## roads); here a tile is LAND, WATER or FOOTBRIDGE.
##
## A river keeps clear of the reserved square of the starting town and of
## the map edge along its whole length; a map too small for that has none.

const LAND: int = 0
const WATER: int = 1
const BRIDGE: int = 2
## Flows along z (its middle is an x) or along x (its middle is a z).
const AXIS_Z: int = 0
const AXIS_X: int = 1
## Share of the meander the wide bend takes; the narrow bend takes the rest.
const WIDE_BEND_SHARE: float = 0.75
const WIDE_WAVELENGTH_MIN_M: float = 700.0
const WIDE_WAVELENGTH_MAX_M: float = 1100.0
const NARROW_WAVELENGTH_MIN_M: float = 220.0
const NARROW_WAVELENGTH_MAX_M: float = 360.0
const PERMILLE: int = 1000
## Lines between two looks at the middle of a river when a cell is only
## asked whether the river can be in it.
const REACH_SAMPLE_LINES: int = 10

## One river: axis, base (tiles), two waves (amplitude in tiles, angular
## step per tile, phase), half width (tiles), footbridge phase (lines).
var _axis: PackedInt32Array = []
var _base: PackedFloat64Array = []
var _wide_amplitude: PackedFloat64Array = []
var _wide_step: PackedFloat64Array = []
var _wide_phase: PackedFloat64Array = []
var _narrow_amplitude: PackedFloat64Array = []
var _narrow_step: PackedFloat64Array = []
var _narrow_phase: PackedFloat64Array = []
var _bridge_phase: PackedInt32Array = []
## Lowest and highest tile across its axis a river can reach.
var _band_low: PackedInt32Array = []
var _band_high: PackedInt32Array = []
## The most tiles the middle of a river moves from one line to the next.
var _max_slope: PackedFloat64Array = []
var _half_width: int = 0
var _bridge_spacing: int = 0
var _bridge_width: int = 0
var _tiles_per_cell: int = 1


## `usable_half_m`: the play area around the origin the rivers stay in.
func _init(settings: ProceduralMapSettings, rng: RandomNumberGenerator, module_m: float, tiles_per_cell: int, usable_half_m: float) -> void:
	_tiles_per_cell = maxi(tiles_per_cell, 1)
	_half_width = settings.river_half_width_tiles
	_bridge_spacing = roundi(settings.footbridge_spacing_m / module_m)
	_bridge_width = settings.footbridge_width_tiles
	_add(settings, rng, module_m, settings.river_count, settings.reserved_half_extent_m, usable_half_m)


## More rivers, between the square of half side "inner_half_m" around the
## origin and the map edge at "outer_half_m" (F-35: the land around what
## generator version 2 laid out). They draw from "rng", a stream of their
## own.
func add_outer(settings: ProceduralMapSettings, rng: RandomNumberGenerator, module_m: float, count: int, inner_half_m: float, outer_half_m: float) -> void:
	_add(settings, rng, module_m, count, inner_half_m, outer_half_m)


@warning_ignore("integer_division")
func _add(settings: ProceduralMapSettings, rng: RandomNumberGenerator, module_m: float, river_count: int, inner_half_m: float, usable_half_m: float) -> void:
	# The rivers take turns: one along z, one along x, ...
	var first_axis: int = rng.randi_range(0, 1)
	for index: int in range(river_count):
		# Every river draws the same numbers, placed or not.
		var axis: int = AXIS_Z if (index + first_axis) % 2 == 0 else AXIS_X
		var wide_m: float = settings.river_meander_m * WIDE_BEND_SHARE * float(rng.randi_range(PERMILLE / 2, PERMILLE)) / float(PERMILLE)
		var narrow_m: float = settings.river_meander_m * (1.0 - WIDE_BEND_SHARE) * float(rng.randi_range(PERMILLE / 2, PERMILLE)) / float(PERMILLE)
		var wide_wavelength_m: float = lerpf(WIDE_WAVELENGTH_MIN_M, WIDE_WAVELENGTH_MAX_M, float(rng.randi_range(0, PERMILLE)) / float(PERMILLE))
		var narrow_wavelength_m: float = lerpf(NARROW_WAVELENGTH_MIN_M, NARROW_WAVELENGTH_MAX_M, float(rng.randi_range(0, PERMILLE)) / float(PERMILLE))
		var wide_phase: float = TAU * float(rng.randi_range(0, PERMILLE)) / float(PERMILLE)
		var narrow_phase: float = TAU * float(rng.randi_range(0, PERMILLE)) / float(PERMILLE)
		var side: float = 1.0 if rng.randi_range(0, 1) == 0 else -1.0
		var place: float = float(rng.randi_range(0, PERMILLE)) / float(PERMILLE)
		var bridge_phase: int = rng.randi_range(0, maxi(_bridge_spacing - 1, 0))
		# The whole band of the river lies between the reserved square and the
		# map edge.
		var reach_m: float = wide_m + narrow_m + float(_half_width + 2) * module_m
		var nearest_m: float = inner_half_m + settings.river_margin_m + reach_m
		var farthest_m: float = usable_half_m - settings.river_margin_m - reach_m
		if farthest_m < nearest_m:
			continue
		var base_m: float = side * lerpf(nearest_m, farthest_m, place)
		_axis.append(axis)
		_base.append(base_m / module_m)
		_wide_amplitude.append(wide_m / module_m)
		_wide_step.append(TAU * module_m / wide_wavelength_m)
		_wide_phase.append(wide_phase)
		_narrow_amplitude.append(narrow_m / module_m)
		_narrow_step.append(TAU * module_m / narrow_wavelength_m)
		_narrow_phase.append(narrow_phase)
		_bridge_phase.append(bridge_phase)
		_band_low.append(floori((base_m - reach_m) / module_m))
		_band_high.append(ceili((base_m + reach_m) / module_m))
		_max_slope.append(wide_m / module_m * TAU * module_m / wide_wavelength_m + narrow_m / module_m * TAU * module_m / narrow_wavelength_m)


func count() -> int:
	return _axis.size()


## AXIS_Z or AXIS_X.
func axis_of(river: int) -> int:
	return _axis[river]


## The tile across its axis the middle of a river is in, on line `along`
## (a z tile for a river along z, an x tile for one along x).
func middle_at(river: int, along: int) -> int:
	var at: float = float(along) + 0.5
	return floori(_base[river] + _wide_amplitude[river] * sin(at * _wide_step[river] + _wide_phase[river]) + _narrow_amplitude[river] * sin(at * _narrow_step[river] + _narrow_phase[river]))


## True when line `along` of a river is one of its footbridges.
func is_footbridge_line(river: int, along: int) -> bool:
	return _bridge_spacing > 0 and _bridge_width > 0 and posmod(along - _bridge_phase[river], _bridge_spacing) < _bridge_width


## LAND, WATER or BRIDGE (a footbridge) for one tile. Water of one river
## under the footbridge of another stays water.
func kind_at(tile: Vector2i) -> int:
	var kind: int = LAND
	for river: int in range(_axis.size()):
		var across: int = tile.x if _axis[river] == AXIS_Z else tile.y
		if across < _band_low[river] or across > _band_high[river]:
			continue
		var along: int = tile.y if _axis[river] == AXIS_Z else tile.x
		var here: int = middle_at(river, along)
		var next: int = middle_at(river, along + 1)
		if across < mini(here, next) - _half_width or across > maxi(here, next) + _half_width:
			continue
		if not is_footbridge_line(river, along):
			return WATER
		kind = BRIDGE
	return kind


## -1 or 1: the side of a river a tile is on; 0 on its water or bridges.
func side_of(river: int, tile: Vector2i) -> int:
	var across: int = tile.x if _axis[river] == AXIS_Z else tile.y
	if across < _band_low[river]:
		return -1
	if across > _band_high[river]:
		return 1
	var along: int = tile.y if _axis[river] == AXIS_Z else tile.x
	var here: int = middle_at(river, along)
	var next: int = middle_at(river, along + 1)
	if across < mini(here, next) - _half_width:
		return -1
	return 1 if across > maxi(here, next) + _half_width else 0


## True when no river lies between two tiles (a tile on a river is on both
## of its banks).
func same_bank(a: Vector2i, b: Vector2i) -> bool:
	for river: int in range(_axis.size()):
		var side_a: int = side_of(river, a)
		var side_b: int = side_of(river, b)
		if side_a != 0 and side_b != 0 and side_a != side_b:
			return false
	return true


## True when the band a river can reach touches a cell (cheap; the cell may
## still hold no water).
func may_touch_cell(cell: Vector2i) -> bool:
	for river: int in range(_axis.size()):
		var low: int = (cell.x if _axis[river] == AXIS_Z else cell.y) * _tiles_per_cell
		if low <= _band_high[river] and low + _tiles_per_cell - 1 >= _band_low[river]:
			return true
	return false


## The river tiles of one cell: an empty array when it has none, otherwise
## one byte per tile (x + z * tiles_per_cell): LAND, WATER or BRIDGE.
func cell_mask(cell: Vector2i) -> PackedByteArray:
	var mask: PackedByteArray = []
	var size: int = _tiles_per_cell
	for river: int in range(_axis.size()):
		var along_z: bool = _axis[river] == AXIS_Z
		var across_low: int = (cell.x if along_z else cell.y) * size
		if across_low > _band_high[river] or across_low + size - 1 < _band_low[river]:
			continue
		var along_low: int = (cell.y if along_z else cell.x) * size
		if not _can_reach(river, across_low, along_low):
			continue
		var here: int = middle_at(river, along_low)
		for line: int in range(size):
			var next: int = middle_at(river, along_low + line + 1)
			var from: int = maxi(mini(here, next) - _half_width - across_low, 0)
			var to: int = mini(maxi(here, next) + _half_width - across_low, size - 1)
			here = next
			if to < from:
				continue
			if mask.is_empty():
				mask.resize(size * size)
			var bridge: bool = is_footbridge_line(river, along_low + line)
			for across: int in range(from, to + 1):
				var index: int = across + line * size if along_z else line + across * size
				# Water of another river stays water under this footbridge.
				if not bridge:
					mask[index] = WATER
				elif mask[index] == LAND:
					mask[index] = BRIDGE
	return mask


## True when a river has water or a bridge in a cell (cheaper than its
## mask).
func touches_cell(cell: Vector2i) -> bool:
	var size: int = _tiles_per_cell
	for river: int in range(_axis.size()):
		var along_z: bool = _axis[river] == AXIS_Z
		var across_low: int = (cell.x if along_z else cell.y) * size
		if across_low > _band_high[river] or across_low + size - 1 < _band_low[river]:
			continue
		var along_low: int = (cell.y if along_z else cell.x) * size
		if not _can_reach(river, across_low, along_low):
			continue
		var here: int = middle_at(river, along_low)
		for line: int in range(size):
			var next: int = middle_at(river, along_low + line + 1)
			if mini(maxi(here, next) + _half_width - across_low, size - 1) >= maxi(mini(here, next) - _half_width - across_low, 0):
				return true
			here = next
	return false


## False when a river is surely not in the cell whose first tiles are
## across_low / along_low: its middle is looked at every few lines, and it
## cannot move far enough in between.
func _can_reach(river: int, across_low: int, along_low: int) -> bool:
	var size: int = _tiles_per_cell
	var slack: int = _half_width + ceili(_max_slope[river] * float(REACH_SAMPLE_LINES)) + 1
	var line: int = 0
	while line <= size:
		var middle: int = middle_at(river, along_low + line)
		if middle >= across_low - slack and middle <= across_low + size - 1 + slack:
			return true
		line += REACH_SAMPLE_LINES
	return false


## JSON-safe description of every river (tests, the layout fingerprint).
func summary() -> Array:
	var rows: Array = []
	for river: int in range(_axis.size()):
		rows.append([_axis[river], _base[river], _wide_amplitude[river], _wide_step[river], _wide_phase[river], _narrow_amplitude[river], _narrow_step[river], _narrow_phase[river], _bridge_phase[river], _half_width])
	return rows
