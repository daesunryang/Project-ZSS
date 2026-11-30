class_name ProceduralCellPlan
extends RefCounted
## What the generated map puts in one world cell (F-33, docs/09 §15.3.1):
## the buildings that lie wholly inside it and where its first zombies
## stand. Made by ProceduralMapGenerator.plan_cell(); pure data, the same
## for the same world seed whenever it is asked for.

var cell: Vector2i = Vector2i.ZERO
## ProceduralMapGenerator.CellKind.
var kind: int = 0
## Index into ProceduralMapGenerator.towns(), -1 outside every town.
var town_index: int = -1
var buildings: Array[ProceduralBuilding] = []
## Street positions of the zombies the cell is given once.
var zombie_positions: PackedVector3Array = []
## The generator version this plan was made as (F-34): 1 for a legacy cell
## of a world made before version 2, otherwise the generator's version.
## 0 = a cell nothing is generated in.
var generator_version: int = 0
## The archetype of the building with a place of its own this cell holds
## ("" = none; F-34).
var landmark_archetype_id: String = ""
## The river and bridge tiles of the cell (F-34): [] = none, otherwise one
## byte per tile (ProceduralMapGenerator.river_mask). Not part of what is
## placed; the generator keeps buildings and zombies off it.
var river: PackedByteArray = []
## ProceduralMapGenerator.District of a town cell planned by generator
## version 3 or later (F-35); 0 = none.
var district: int = 0
## Structure pieces (without floors) of the buildings so far: the
## generator stops filling a dense block at its limit.
var edge_pieces: int = 0


## True when nothing is placed in the cell.
func is_empty() -> bool:
	return buildings.is_empty() and zombie_positions.is_empty()


## What ProceduralMapService places in this cell, in placing order (the
## cell record counts along this list). Here: the buildings of the cell. A
## plan whose buildings can cross cell borders (BusanCellPlan) gives one
## part per building that has structure slots in this cell instead.
func placed_buildings() -> Array[ProceduralBuilding]:
	return buildings


## Number of structure pieces of all buildings.
func piece_count(place_floors: bool = true) -> int:
	var total: int = 0
	for building: ProceduralBuilding in buildings:
		total += building.pieces(place_floors).size()
	return total


func container_count() -> int:
	var total: int = 0
	for building: ProceduralBuilding in buildings:
		total += building.definition.containers.size()
	return total


## JSON-safe description of everything in the plan (tests, tools).
func summary() -> Dictionary:
	var rows: Array = []
	for building: ProceduralBuilding in buildings:
		rows.append(building.summary())
	var zombies: Array = []
	for position: Vector3 in zombie_positions:
		zombies.append([position.x, position.z])
	var all: Dictionary = {"cell": [cell.x, cell.y], "kind": kind, "town_index": town_index, "buildings": rows, "zombies": zombies}
	# A plan made as version 1 keeps the summary version 1 gave.
	if generator_version > ProceduralMapGenerator.FIRST_VERSION:
		all["generator_version"] = generator_version
		all["landmark"] = landmark_archetype_id
	if generator_version >= ProceduralMapGenerator.FIRST_DISTRICT_VERSION:
		all["district"] = district
	return all
