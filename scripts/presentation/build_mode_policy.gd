class_name BuildModePolicy
extends RefCounted
## Pure client-side geometry for build previews and structure targeting.
## Results are suggestions only; BuildingService remains authoritative.

const NO_HIT: Dictionary = {"hit": false}
const AIM_SAMPLE_STEP_FRACTION: float = 0.25
const AIM_RANGE_EPSILON_M: float = 0.0001
const TARGET_LAYERS: Array[int] = [StructureGrid.Layer.TILE, StructureGrid.Layer.EDGE_LOW_X, StructureGrid.Layer.EDGE_LOW_Z, StructureGrid.Layer.FURNITURE]


## Opacity multiplier for this client's player visual. Build mode is local
## presentation only; leaving it restores the original opacity.
static func local_player_alpha(build_mode: bool, build_mode_alpha: float) -> float:
	return build_mode_alpha if build_mode else 1.0


static func ground_hit(ray_origin: Vector3, ray_direction: Vector3, ground_y: float, ray_length_m: float) -> Variant:
	if not ray_origin.is_finite() or not ray_direction.is_finite() or ray_length_m <= 0.0:
		return null
	var direction: Vector3 = ray_direction.normalized()
	if direction.is_zero_approx() or is_zero_approx(direction.y):
		return null
	var distance: float = (ground_y - ray_origin.y) / direction.y
	if distance < 0.0 or distance > ray_length_m:
		return null
	return ray_origin + direction * distance


## Picks the grid slot nearest the ground point under the centre ray while
## keeping its anchor between the preview minimum and placement range, and
## off the tile/edges occupied by the local player. This only moves the client
## ghost; the server still owns placement validation.
static func aimed_placement(ray_origin: Vector3, ray_direction: Vector3, ground_y: float, ray_length_m: float, player_position: Vector3, minimum_distance_m: float, placement_range_m: float, definition: StructureDefinition, grid: StructureGrid, rotation_steps: int) -> Dictionary:
	if definition == null or grid == null or minimum_distance_m < 0.0 or placement_range_m <= 0.0 or minimum_distance_m > placement_range_m or not player_position.is_finite():
		return NO_HIT
	var hit: Variant = ground_hit(ray_origin, ray_direction, ground_y, ray_length_m)
	if not hit is Vector3:
		return NO_HIT
	var ground_point: Vector3 = hit as Vector3
	var flat_aim: Vector2 = Vector2(ground_point.x - player_position.x, ground_point.z - player_position.z)
	if flat_aim.is_zero_approx():
		flat_aim = Vector2(ray_direction.x, ray_direction.z)
	if flat_aim.is_zero_approx():
		return NO_HIT
	var forward: Vector2 = flat_aim.normalized()
	var preferred_distance: float = clampf(flat_aim.length(), minimum_distance_m, placement_range_m)
	var step_m: float = maxf(grid.module_m * AIM_SAMPLE_STEP_FRACTION, AIM_RANGE_EPSILON_M)
	var step_count: int = ceili(placement_range_m / step_m) + 1
	var candidate: Dictionary = _placement_at_distance(player_position, ground_y, forward, preferred_distance, definition, grid, rotation_steps)
	if _candidate_fits_aim(candidate, definition, grid, player_position, minimum_distance_m, placement_range_m):
		return candidate
	# Search nearest to the intended point. A far intersection searches back
	# toward the player; an intersection on the player searches forward.
	for index: int in range(1, step_count + 1):
		var delta_m: float = float(index) * step_m
		var inward_distance: float = preferred_distance - delta_m
		if inward_distance >= 0.0:
			candidate = _placement_at_distance(player_position, ground_y, forward, inward_distance, definition, grid, rotation_steps)
			if _candidate_fits_aim(candidate, definition, grid, player_position, minimum_distance_m, placement_range_m):
				return candidate
		var outward_distance: float = preferred_distance + delta_m
		if outward_distance <= placement_range_m:
			candidate = _placement_at_distance(player_position, ground_y, forward, outward_distance, definition, grid, rotation_steps)
			if _candidate_fits_aim(candidate, definition, grid, player_position, minimum_distance_m, placement_range_m):
				return candidate
	return NO_HIT


static func _placement_at_distance(player_position: Vector3, ground_y: float, forward: Vector2, distance_m: float, definition: StructureDefinition, grid: StructureGrid, rotation_steps: int) -> Dictionary:
	var point: Vector3 = Vector3(
		player_position.x + forward.x * distance_m,
		ground_y,
		player_position.z + forward.y * distance_m
	)
	return placement_at(point, definition, grid, rotation_steps)


static func _candidate_fits_aim(candidate: Dictionary, definition: StructureDefinition, grid: StructureGrid, player_position: Vector3, minimum_distance_m: float, placement_range_m: float) -> bool:
	if candidate.is_empty() or not bool(candidate.get("hit", false)):
		return false
	var anchor: Vector3 = candidate["anchor"]
	var distance: float = StructureGrid.flat_distance(player_position, anchor)
	if distance < minimum_distance_m - AIM_RANGE_EPSILON_M or distance > placement_range_m + AIM_RANGE_EPSILON_M:
		return false
	var player_tile: Vector2i = grid.tile_of(player_position)
	if not definition.is_edge():
		return not (candidate["slots"] as Array[Vector3i]).any(func(taken: Vector3i) -> bool: return Vector2i(taken.x, taken.y) == player_tile)
	var slot: Vector3i = candidate["slot"]
	for rotation: int in range(StructureGrid.ROTATION_COUNT):
		if slot == StructureGrid.slot_of(StructureDefinition.Placement.EDGE, player_tile, rotation):
			return false
	return true


## Placement at a ground point. Edge pieces start at the nearest edge; each
## rotation step advances to the next edge clockwise.
static func placement_at(hit: Vector3, definition: StructureDefinition, grid: StructureGrid, rotation_steps: int) -> Dictionary:
	if definition == null or grid == null or not hit.is_finite():
		return NO_HIT
	var tile: Vector2i = grid.tile_of(hit)
	var rotation: int = posmod(rotation_steps, StructureGrid.ROTATION_COUNT)
	if definition.is_edge():
		var low: Vector3 = Vector3(float(tile.x) * grid.module_m, hit.y, float(tile.y) * grid.module_m)
		var local: Vector2 = Vector2(hit.x - low.x, hit.z - low.z)
		var distances: Array[float] = [local.y, grid.module_m - local.x, grid.module_m - local.y, local.x]
		var nearest: int = 0
		for side: int in range(1, distances.size()):
			if distances[side] < distances[nearest]:
				nearest = side
		rotation = posmod(nearest + rotation_steps, StructureGrid.ROTATION_COUNT)
	var slots: Array[Vector3i] = StructureGrid.slots_of(definition, tile, rotation)
	return {"hit": true, "definition": definition, "tile": tile, "rotation": rotation, "slot": slots[0], "slots": slots, "anchor": grid.anchor_of(definition, tile, rotation)}


static func preview_is_valid(candidate: Dictionary, mirror: ClientStructureState, player_position: Vector3, bounds_min: Vector2, bounds_max: Vector2, placement_range_m: float, module_m: float) -> bool:
	if candidate.is_empty() or not bool(candidate.get("hit", false)) or mirror == null:
		return false
	var tiles: Array[Vector2i] = [candidate["tile"]]
	for slot: Vector3i in candidate["slots"]:
		if not mirror.structure_id_at(slot).is_empty():
			return false
		if slot.z == StructureGrid.Layer.FURNITURE:
			tiles.append(Vector2i(slot.x, slot.y))
	if StructureGrid.cuts_furniture(candidate["definition"], candidate["tile"], candidate["rotation"], mirror.structure_id_at):
		return false
	for tile: Vector2i in tiles:
		var low: Vector2 = Vector2(float(tile.x) * module_m, float(tile.y) * module_m)
		var high: Vector2 = low + Vector2.ONE * module_m
		if low.x < bounds_min.x or low.y < bounds_min.y or high.x > bounds_max.x or high.y > bounds_max.y:
			return false
	return StructureGrid.flat_distance(player_position, candidate["anchor"]) <= placement_range_m


## Structure closest to the camera ray inside `reach_m`. The target radius
## is presentation-only; the server checks the actual action range again.
##
## busan-phase0: only the slots within reach of the player are looked at
## (the answer is the same: nothing farther can be the target). Looking at
## every mirrored structure took 67 ms a physics tick on the Busan map,
## where a client mirrors more than twenty thousand. Two structures exactly
## as far along the ray: the one with the lower id.
static func target_structure(ray_origin: Vector3, ray_direction: Vector3, player_position: Vector3, mirror: ClientStructureState, grid: StructureGrid, ray_length_m: float, reach_m: float, target_radius_m: float) -> String:
	if mirror == null or grid == null or reach_m <= 0.0 or target_radius_m <= 0.0:
		return ""
	var direction: Vector3 = ray_direction.normalized()
	var best_id: String = ""
	var best_along: float = INF
	# An anchor is at most half a tile from the low corner of its tile.
	var low: Vector2i = grid.tile_of(player_position - Vector3(reach_m, 0.0, reach_m)) - Vector2i.ONE
	var high: Vector2i = grid.tile_of(player_position + Vector3(reach_m, 0.0, reach_m)) + Vector2i.ONE
	var slots: Array[Vector3i] = []
	if (high.x - low.x + 1) * (high.y - low.y + 1) * TARGET_LAYERS.size() <= mirror.structure_count():
		for tile_z: int in range(low.y, high.y + 1):
			for tile_x: int in range(low.x, high.x + 1):
				for layer: int in TARGET_LAYERS:
					slots.append(Vector3i(tile_x, tile_z, layer))
	else:
		# Fewer structures than slots within reach: look at the structures.
		for structure_id: String in mirror.structure_ids():
			slots.append(mirror.slot_of(structure_id))
	for slot: Vector3i in slots:
		var structure_id: String = mirror.structure_id_at(slot)
		if structure_id.is_empty() or _is_behind(slot, mirror):
			continue
		var anchor: Vector3 = grid.slot_anchor(slot)
		var relative: Vector3 = anchor - ray_origin
		var along: float = relative.dot(direction)
		if along < 0.0 or along > ray_length_m or along > best_along or (along == best_along and structure_id >= best_id):
			continue
		if StructureGrid.flat_distance(player_position, mirror.anchor_of(structure_id, grid)) > reach_m:
			continue
		if (relative - direction * along).length() <= target_radius_m:
			best_id = structure_id
			best_along = along
	return best_id


## Of a floor and what stands on it only one can be aimed at: the furniture,
## but the floor while only that is still being built.
static func _is_behind(slot: Vector3i, mirror: ClientStructureState) -> bool:
	var across: Vector3i = StructureGrid.across_tile(slot)
	if across == slot or mirror.structure_id_at(across).is_empty():
		return false
	var is_furniture: bool = slot.z == StructureGrid.Layer.FURNITURE
	var base: Dictionary = mirror.get_structure(mirror.structure_id_at(across if is_furniture else slot))
	var on_it: Dictionary = mirror.get_structure(mirror.structure_id_at(slot if is_furniture else across))
	return (_stands(on_it) and not _stands(base)) == is_furniture


static func _stands(entry: Dictionary) -> bool:
	return str(entry.get(ClientStructureState.KEY_STATE, "")) in ["completed", "damaged"]


## True when a standing piece that stops movement (a wall, a closed door)
## is between two places of the world, as far as the mirrored structures
## say: every tile edge the straight line crosses is looked up. Used to
## keep the label of a container behind a wall from showing (busan-phase0).
static func wall_between(from: Vector3, to: Vector3, module_m: float, mirror: ClientStructureState, catalog: StructureCatalog) -> bool:
	var x: float = from.x / module_m
	var z: float = from.z / module_m
	var run_x: float = to.x / module_m - x
	var run_z: float = to.z / module_m - z
	var tile: Vector2i = Vector2i(floori(x), floori(z))
	var last: Vector2i = Vector2i(floori(to.x / module_m), floori(to.z / module_m))
	var step_x: int = 1 if run_x > 0.0 else -1
	var step_z: int = 1 if run_z > 0.0 else -1
	# How far along the line (0..1) the next line of the grid is crossed.
	var next_x: float = (float(tile.x + (1 if run_x > 0.0 else 0)) - x) / run_x if run_x != 0.0 else INF
	var next_z: float = (float(tile.y + (1 if run_z > 0.0 else 0)) - z) / run_z if run_z != 0.0 else INF
	var pace_x: float = absf(1.0 / run_x) if run_x != 0.0 else INF
	var pace_z: float = absf(1.0 / run_z) if run_z != 0.0 else INF
	for crossing: int in range(absi(last.x - tile.x) + absi(last.y - tile.y)):
		if next_x < next_z:
			if _stops_sight(Vector3i(tile.x + (1 if step_x > 0 else 0), tile.y, StructureGrid.Layer.EDGE_LOW_X), mirror, catalog):
				return true
			tile.x += step_x
			next_x += pace_x
		else:
			if _stops_sight(Vector3i(tile.x, tile.y + (1 if step_z > 0 else 0), StructureGrid.Layer.EDGE_LOW_Z), mirror, catalog):
				return true
			tile.y += step_z
			next_z += pace_z
	return false


## True for an edge with a standing wall or a closed door on it, none one sees
## through.
static func _stops_sight(slot: Vector3i, mirror: ClientStructureState, catalog: StructureCatalog) -> bool:
	var structure_id: String = mirror.structure_id_at(slot)
	if structure_id.is_empty():
		return false
	var entry: Dictionary = mirror.get_structure(structure_id)
	var definition: StructureDefinition = catalog.get_definition(str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")))
	if definition == null or not definition.blocks_movement or definition.see_through or not _stands(entry):
		return false
	return not (definition.is_door and entry.get(ClientStructureState.KEY_DOOR_OPEN, false) == true)
