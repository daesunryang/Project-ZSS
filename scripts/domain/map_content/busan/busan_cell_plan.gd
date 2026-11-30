class_name BusanCellPlan
extends ProceduralCellPlan
## What the real Busan map puts in one world cell (busan-phase0,
## notes/busan-phase0.md §3.3 E3). `buildings` lists a building only in the
## cell that owns it (the cell of its first tile), so roofs, NPC homes and
## searches see every building once. A real building can cross cell
## borders: what the server places in THIS cell is `placed`, one entry per
## building that has structure slots here (the building itself when all of
## it lies in this cell, otherwise a BusanBuildingPart).

## What ProceduralMapService places in this cell, in placing order: the
## real buildings (pack BLDG order), then the generated lot buildings.
var placed: Array[ProceduralBuilding] = []
## Index into BusanRegionSet.packs of the cell's region, -1 for none.
var region_index: int = -1


func placed_buildings() -> Array[ProceduralBuilding]:
	return placed


## True when nothing is placed in the cell.
func is_empty() -> bool:
	return placed.is_empty() and zombie_positions.is_empty()


## Number of structure pieces placed in this cell.
func placed_piece_count(place_floors: bool = true) -> int:
	var total: int = 0
	for building: ProceduralBuilding in placed:
		total += building.pieces(place_floors).size()
	return total


## Number of containers placed in this cell.
func placed_container_count() -> int:
	var total: int = 0
	for building: ProceduralBuilding in placed:
		total += building.placed_container_indices().size()
	return total
