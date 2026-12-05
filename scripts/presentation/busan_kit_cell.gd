class_name BusanKitCell
extends RefCounted
## What BusanKit pieces a cell of the real Busan map gets in the
## photo-textured set, and where (branch art-real-busan). Presentation only,
## and the same on every client: everything follows from the map.
##
## Two amounts of detail. Every drawn cell: steps, retaining walls, sign
## boards, shop fronts and what stands on the flat roofs (parapet, water
## tank, stair head, outdoor units). The cells around the player besides:
## the windows of the lowest storeys above the first as real openings,
## with outdoor units, canopies, drain and gas pipes.

## So many of the storeys above the first get real windows near the player
## (the shell shader cuts the wall open there, see busan_shell_real.gdshader).
const KIT_STOREYS: int = 2
const LAYER_STEPS: String = "concrete"
const LAYER_WALL: String = "precast"
const LAYER_PLAIN: String = "plastic"
const WALL_TINT: Color = Color(0.86, 0.85, 0.82)
const STEP_TINT: Color = Color(0.95, 0.94, 0.92)
const SHOP_BACK_TINT: Color = Color(0.03, 0.035, 0.04)
## The glass of a shop front stands this far in front of its dark back.
const SHOP_PANE_OUT_M: float = 0.035
const PARAPET_HEIGHT_M: float = 0.5
const PARAPET_THICKNESS_M: float = 0.16
const PARAPET_CAP_TINT: Color = Color(0.8, 0.8, 0.78)
const ROOF_INSET_M: float = 0.55
const TANK_MIN_SIDE_M: float = 4.0
const PANEL_TANK_MIN_SIDE_M: float = 6.0
const STAIR_MIN_SIDE_M: float = 7.0
const STAIR_HALF: Vector2 = Vector2(1.4, 1.6)
const TANK_HALF_M: float = 0.7
const PANEL_TANK_HALF: Vector2 = Vector2(1.3, 1.0)
const AC_LIFT_M: float = 0.05
const AC_UNDER_WINDOW_M: float = 0.62
const AC_SHARE: float = 0.16
const CANOPY_SHARE: float = 0.2
const BARS_SHARE: float = 0.5
const CANOPY_WIDTH_M: float = 1.8
const PIPE_INSET_M: float = 0.3
const GAS_INSET_M: float = 0.85
const GAS_METER_HEIGHT_M: float = 0.7
const VERTICAL_SIGN_BASE_M: float = 3.1
const VERTICAL_SIGN_INSET_M: float = 0.5
## Shop fronts (round 2, notes/art-real-busan.md "건물 2차"). A front stands
## before the cladding of the first storey on the wall the door is in: a
## row of bays (glass in an aluminium frame, or a roller shutter), a frame
## around the door, a band above them that carries the sign, on some shops
## an awning. The sizes of the bays are those of
## tools/blender/realpilot_env_busan.py (SHOP_HEAD_M, SHOP_DEPTH_M).
const FRONT_MAX_TILES: int = 6
## The outside of the first storey lies this far before the edge its wall stands on.
const FRONT_WALL_OUT_M: float = 0.085
const FRONT_HEAD_M: float = 2.30
const FRONT_DEPTH_M: float = 0.24
## Under the bays, for where the street lies lower than the building's ground.
const FRONT_FOOTING_M: float = 0.6
const FRONT_FOOTING_TINT: Color = Color(0.62, 0.62, 0.6)
const FRONT_SHUT_SHARE: float = 0.2
## Behind a bay with glass: how far inside the edge the same bay stands, seen
## from the room, and how thick the wall above its head is.
const FRONT_INSIDE_M: float = 0.06
const FRONT_LINTEL_M: float = 0.2
## The pieces of a bay of a shop front (BusanKit): glass from top to bottom, the shutter half down, the shutter down.
const BAY_OPEN: String = "shop_bay"
const BAY_HALF: String = "shop_bay_half"
const BAY_SHUT: String = "shop_bay_shut"
const FRONT_SOME_SHUT_SHARE: float = 0.22
const FASCIA_TOP_M: float = 3.28
## The face of the band above the bays, before the edge the wall stands on.
const FASCIA_OUT_M: float = 0.31
## The sign of a shop with a front hangs this much farther out than
## sign_wall_offset_m says, so that its board stands on the band.
const FRONT_SIGN_OUT_M: float = 0.16
const LAYER_FASCIA: String = "enamel_aged"
const FASCIA_MARGIN_M: float = 0.06
const FASCIA_TINTS: Array[Color] = [Color(0.5, 0.5, 0.47), Color(0.33, 0.34, 0.35), Color(0.56, 0.52, 0.42), Color(0.24, 0.27, 0.3), Color(0.44, 0.47, 0.46)]
const SIGN_FRAME_M: float = 0.04
const SIGN_FRAME_OUT_M: float = 0.024
## Photo-textured set: the face of a sign board is its colour made this pale
## (the words on it have the colour itself), unless the colour is pale already.
const SIGN_FACE_PALE: Color = Color(0.93, 0.92, 0.87)
const SIGN_FACE_SHARE: float = 0.8
const SIGN_INK_DARKEN: float = 0.3
const AWNING_SHARE: float = 0.55
const AWNING_STRIPED_SHARE: float = 0.4
## The front edge of an awning above the building's ground (its top lies under the sign).
const AWNING_EDGE_M: float = 2.28
const AWNING_PLAIN_M: float = 1.0
const AWNING_STRIPE_M: float = 0.5
const AWNING_TINTS: Array[Color] = [Color(0.06, 0.2, 0.11), Color(0.05, 0.09, 0.24), Color(0.3, 0.05, 0.06), Color(0.5, 0.22, 0.04), Color(0.55, 0.42, 0.08), Color(0.2, 0.2, 0.21)]
const AWNING_STRIPE_TINT: Color = Color(0.62, 0.61, 0.57)
const STAND_SIGN_SHARE: float = 0.4
const STAND_SIGN_OUT_M: float = 1.15
const STAND_SIGN_ALONG_M: float = 1.6
const STAND_SIGN_TURN: float = 0.5
const CRATES_SHARE: float = 0.45
## A thing that stands before a shop is left out where the ground there is
## this much higher or lower than the building's ground.
const PROP_MAX_STEP_M: float = 0.2
const FACE_NORMALS: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0)]
const HASH_LEVELS: int = 4096


## The front of a shop (cell metres).
class ShopFront:
	extends RefCounted
	## The middle of the foot of the door, on the edge its wall stands on, at
	## the height of the building's ground.
	var door: Vector3 = Vector3.ZERO
	## The way the wall looks.
	var normal: Vector2 = Vector2(0.0, 1.0)
	## Whole tiles of wall beside the door: toward the wall's own -x and +x
	## (BusanKit.wall_pose, BusanTerrainGeometry.shop_front_runs).
	var run_low: int = 0
	var run_high: int = 0
	var module_m: float = 1.0
	## (x, z in cell metres) -> the height of the ground there. Not valid:
	## the building's ground everywhere.
	var ground_at: Callable = Callable()

	func ground_m(at: Vector3) -> float:
		return float(ground_at.call(Vector2(at.x, at.z))) if ground_at.is_valid() else door.y


## One box of a building of the cell (cell metres).
class Building:
	extends RefCounted
	## Its number in the cell: the index of its shell.
	var part: int = 0
	## The box of its storeys above the first (size.y 0: it has one storey).
	var center: Vector3 = Vector3.ZERO
	var size: Vector3 = Vector3.ZERO
	## The height of its levelled ground and of its roof.
	var pad_m: float = 0.0
	var top_m: float = 0.0
	## Storeys above the first.
	var storeys: int = 0
	var look: BusanBuildingLook = null
	## What its walls are multiplied by.
	var wall_tint: Color = Color.WHITE
	var key: int = 0
	## The side its door is in.
	var door_normal: Vector2 = Vector2(0.0, 1.0)
	var has_sign: bool = false
	var sign_board: Transform3D = Transform3D.IDENTITY
	var sign_color: Color = Color.WHITE
	## True for a board that is pale already (BusanPresentationSettings.sign_bright_board_luminance).
	var sign_bright: bool = false
	var shop_frames: Array[Transform3D] = []
	var shop_panes: Array[Transform3D] = []
	## The front of a shop (then it has no shop_frames and shop_panes), or null.
	var front: ShopFront = null


## A number 0 .. 1 that depends on the building and `salt` only.
static func chance(building: Building, salt: int) -> float:
	return chance_of(building.key, salt)


## The same for a building's key (its id's hash, BusanTerrainGeometry.HASH_MASK).
static func chance_of(key: int, salt: int) -> float:
	return float(BusanTerrainGeometry.pixel_hash(key, salt) % HASH_LEVELS) / float(HASH_LEVELS)


## The piece in a bay of a shop front: `side` -1 or 1 of the door, `index`
## bays from the door. How the shop was left: open, all its shutters down, or
## some of them.
static func bay_piece(key: int, side: int, index: int) -> String:
	var left: float = chance_of(key, 400)
	if left < FRONT_SHUT_SHARE:
		return BAY_SHUT
	if left < FRONT_SHUT_SHARE + FRONT_SOME_SHUT_SHARE:
		var pick: float = chance_of(key, 410 + side * 7 + index)
		return BAY_HALF if pick < 0.4 else (BAY_SHUT if pick < 0.7 else BAY_OPEN)
	return BAY_OPEN


## Whole tiles of wall beside the door of a shop that its front covers
## (BusanTerrainGeometry.shop_front_runs), for a building of the plan of `cell`
## whose land is `terrain`.
static func front_runs(definition: MapBuildingDefinition, terrain: BusanCellTerrain, cell: Vector2i, tiles_per_cell: int) -> Vector2i:
	var first_tile: Vector2i = cell * tiles_per_cell
	return BusanTerrainGeometry.shop_front_runs(definition, FRONT_MAX_TILES, func(tile: Vector2i) -> bool:
		var local: Vector2i = tile - first_tile
		return local.x < 0 or local.y < 0 or local.x >= tiles_per_cell or local.y >= tiles_per_cell or not terrain.is_pad_at(local))


## The edges (tile x, tile z, side) on which a building of the plan of `cell`
## of the Busan map has a shop front with glass (open_bay_edges), empty when
## it has no shop front: the photo-textured set draws one on a shop that has a sign.
static func glass_front_edges(generator: BusanMapGenerator, cell: Vector2i, building: ProceduralBuilding) -> Array[Vector3i]:
	var none: Array[Vector3i] = []
	if generator == null or building == null or building.definition == null or not StyleAModels.environment_is_pilot():
		return none
	var definition: MapBuildingDefinition = building.definition
	var look: BusanBuildingLook = BusanBuildingLook.of(definition.building_type, definition.building_id, BusanBuildingLook.block_of(definition.origin_tile))
	if look == null or look.style != BusanBuildingLook.Style.SHOP or generator.sign_of(building).is_empty():
		return none
	var terrain: BusanCellTerrain = generator.terrain_of(cell) as BusanCellTerrain
	if terrain == null:
		return none
	return open_bay_edges(definition, front_runs(definition, terrain, cell, terrain.tiles_per_cell))


## The edges (tile x, tile z, side) behind the bays of a shop front that show
## glass (BAY_OPEN, BAY_HALF): one can look into the shop there, and neither
## wall nor cladding is drawn behind them.
static func open_bay_edges(definition: MapBuildingDefinition, runs: Vector2i) -> Array[Vector3i]:
	var edges: Array[Vector3i] = []
	var side: int = posmod(definition.door_side, StructureGrid.ROTATION_COUNT)
	var out: Vector2i = StructureGrid.SIDE_DIRECTIONS[side]
	# (BusanTerrainGeometry.shop_front_runs: runs.x lies toward this direction.)
	var along: Vector2i = Vector2i(-out.y, out.x)
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var door_tile: Vector2i = door.get(MapBuildingPlan.KEY_TILE, definition.origin_tile)
	var key: int = definition.building_id.hash() & BusanTerrainGeometry.HASH_MASK
	for bay_side: int in [-1, 1]:
		for index: int in range(runs.x if bay_side < 0 else runs.y):
			if bay_piece(key, bay_side, index) != BAY_SHUT:
				var tile: Vector2i = door_tile - along * bay_side * (index + 1)
				edges.append(Vector3i(tile.x, tile.y, side))
	return edges


## The steps and retaining walls of a cell. Returns (slabs of steps, walls).
static func add_ground_works(builder: BusanKit.Builder, terrain: BusanCellTerrain, module_m: float, tuning: BusanPresentationSettings) -> Vector2i:
	var step_alpha: float = RealPilotEnv.layer_alpha(LAYER_STEPS)
	var steps: Array[Transform3D] = BusanTerrainGeometry.step_boxes(terrain, module_m, tuning)
	for box: Transform3D in steps:
		builder.add_box(box, step_alpha, STEP_TINT)
	var wall_alpha: float = RealPilotEnv.layer_alpha(LAYER_WALL)
	var walls: Array[PackedVector3Array] = BusanTerrainGeometry.wall_prisms(terrain, module_m, tuning)
	for prism: PackedVector3Array in walls:
		builder.add_prism(prism, wall_alpha, WALL_TINT)
	return Vector2i(steps.size(), walls.size())


## What a building has at every distance: its sign, its shop front, and on
## a flat roof above the first storey a parapet and what stands there.
static func add_building(builder: BusanKit.Builder, building: Building) -> void:
	var plain: float = RealPilotEnv.layer_alpha(LAYER_PLAIN)
	if building.has_sign:
		_add_sign(builder, building)
	if building.front != null:
		_add_shop_front(builder, building)
	for frame: Transform3D in building.shop_frames:
		builder.add_box(frame, plain, SHOP_BACK_TINT, building.part)
	for index: int in range(building.shop_panes.size()):
		var pane: Transform3D = building.shop_panes[index]
		pane.origin += pane.basis.z.normalized() * SHOP_PANE_OUT_M
		var pick: float = chance(building, 300 + index)
		builder.add(BusanKit.piece("shop_glass" if pick < 0.6 else ("shutter_closed" if pick < 0.85 else "shutter_half")), pane, building.part)
	if building.size.y <= 0.0 or building.look == null:
		return
	_add_roof(builder, building)


## The colour of the face of a sign board in the photo-textured set (sRGB):
## a pale board with words in the board's own colour, as a shop sign of
## printed sheet is. A board that is pale already keeps its colour.
static func sign_face_color(board_color: Color, bright: bool) -> Color:
	if bright:
		return board_color
	return board_color.lerp(SIGN_FACE_PALE, SIGN_FACE_SHARE)


## The colour of the words on such a board (sRGB); `dark`: the colour of
## words on a board that is pale already (`bright`).
static func sign_ink_color(board_color: Color, bright: bool, dark: Color) -> Color:
	if bright:
		return dark
	return board_color.darkened(SIGN_INK_DARKEN)


## A sign board: a box with a pale face in a frame of the sign's colour.
static func _add_sign(builder: BusanKit.Builder, building: Building) -> void:
	var board: Transform3D = building.sign_board
	var bright: bool = building.sign_bright
	builder.add(BusanKit.piece("unit_box"), board, building.part, sign_face_color(building.sign_color, bright).srgb_to_linear())
	var size: Vector3 = board.basis.get_scale()
	var turn: Basis = Basis(board.basis.x.normalized(), Vector3.UP, board.basis.z.normalized())
	var plain: float = RealPilotEnv.layer_alpha(LAYER_PLAIN)
	var tint: Color = sign_ink_color(building.sign_color, bright, building.sign_color.darkened(0.55)).srgb_to_linear()
	var lift: Vector3 = turn.z * (SIGN_FRAME_OUT_M * 0.5)
	for side: float in [-1.0, 1.0]:
		builder.add_box(Transform3D(turn.scaled_local(Vector3(size.x + SIGN_FRAME_M * 2.0, SIGN_FRAME_M, size.z + SIGN_FRAME_OUT_M)), board.origin + Vector3.UP * (side * (size.y + SIGN_FRAME_M) * 0.5) + lift), plain, tint, building.part)
		builder.add_box(Transform3D(turn.scaled_local(Vector3(SIGN_FRAME_M, size.y, size.z + SIGN_FRAME_OUT_M)), board.origin + turn.x * (side * (size.x + SIGN_FRAME_M) * 0.5) + lift), plain, tint, building.part)


## The front of a shop: its bays, the frame of its door, the band that
## carries its sign, and on some shops an awning.
static func _add_shop_front(builder: BusanKit.Builder, building: Building) -> void:
	var front: ShopFront = building.front
	var plain: float = RealPilotEnv.layer_alpha(LAYER_PLAIN)
	var normal: Vector2 = front.normal
	var out: Vector3 = Vector3(normal.x, 0.0, normal.y)
	var along: Vector3 = Vector3(normal.y, 0.0, -normal.x)
	var module: float = front.module_m
	var foot: Vector3 = front.door + out * FRONT_WALL_OUT_M
	var bay_scale: Vector3 = Vector3(module, 1.0, 1.0)
	# While what the local player sees is on (docs/11 §2.22) the bays and the
	# frame of the door belong to no building's switches: they stay when the
	# player stands in the shop (the cutaway cuts them, vision.gdshaderinc).
	# Off: they go with the building, as before.
	var vision: bool = VisionSettings.load_or_default().enabled
	var part: int = -1 if vision else building.part
	for side: int in [-1, 1]:
		var run: int = front.run_low if side < 0 else front.run_high
		for index: int in range(run):
			var at: Vector3 = foot + along * (float(side * (index + 1)) * module)
			var name: String = bay_piece(building.key, side, index)
			builder.add(BusanKit.piece(name), BusanKit.wall_pose(at, normal, bay_scale), part)
			if name == BAY_SHUT or not vision:
				continue
			# A bay with glass has no wall behind it (StructureVisuals.WALL_OPEN):
			# the same bay seen from inside, and the wall above its head.
			var on_edge: Vector3 = at - out * FRONT_WALL_OUT_M
			builder.add(BusanKit.piece(name), BusanKit.wall_pose(on_edge - out * FRONT_INSIDE_M, -normal, bay_scale))
			builder.add_box(BusanKit.wall_pose(on_edge + Vector3.UP * ((FRONT_HEAD_M + BuildingDecorLayout.ROOF_EAVE_M) * 0.5), normal, Vector3(module, BuildingDecorLayout.ROOF_EAVE_M - FRONT_HEAD_M, FRONT_LINTEL_M)), RealPilotEnv.layer_alpha(LAYER_FASCIA), building.wall_tint)
	builder.add(BusanKit.piece("shop_door_frame"), BusanKit.wall_pose(foot, normal, bay_scale), part)
	var low: float = -(float(front.run_low) + 0.5) * module
	var high: float = (float(front.run_high) + 0.5) * module
	var footing_at: Vector3 = foot + along * ((low + high) * 0.5) + out * (FRONT_DEPTH_M * 0.5) - Vector3.UP * (FRONT_FOOTING_M * 0.5 + 0.01)
	builder.add_box(BusanKit.wall_pose(footing_at, normal, Vector3(high - low, FRONT_FOOTING_M, FRONT_DEPTH_M)), RealPilotEnv.layer_alpha(LAYER_STEPS), FRONT_FOOTING_TINT, building.part)
	# The band above the bays, as wide as the bays and the sign together.
	var band_low: float = low - FASCIA_MARGIN_M
	var band_high: float = high + FASCIA_MARGIN_M
	if building.has_sign:
		var sign_at: float = (building.sign_board.origin - front.door).dot(along)
		var sign_half: float = building.sign_board.basis.x.length() * 0.5 + SIGN_FRAME_M + FASCIA_MARGIN_M
		band_low = minf(band_low, sign_at - sign_half)
		band_high = maxf(band_high, sign_at + sign_half)
	var band_height: float = FASCIA_TOP_M - FRONT_HEAD_M
	var band_at: Vector3 = front.door + along * ((band_low + band_high) * 0.5) + out * (FASCIA_OUT_M * 0.5) + Vector3.UP * (FRONT_HEAD_M + band_height * 0.5)
	var band_tint: Color = FASCIA_TINTS[int(chance(building, 401) * float(FASCIA_TINTS.size())) % FASCIA_TINTS.size()]
	builder.add_box(BusanKit.wall_pose(band_at, normal, Vector3(band_high - band_low, band_height, FASCIA_OUT_M)), RealPilotEnv.layer_alpha(LAYER_FASCIA), band_tint, building.part)
	if chance(building, 402) >= AWNING_SHARE:
		return
	var tint: Color = AWNING_TINTS[int(chance(building, 403) * float(AWNING_TINTS.size())) % AWNING_TINTS.size()]
	var striped: bool = chance(building, 404) < AWNING_STRIPED_SHARE
	var count: int = maxi(roundi((high - low) / (AWNING_STRIPE_M if striped else AWNING_PLAIN_M)), 1)
	var width: float = (high - low) / float(count)
	var edge: Vector3 = front.door + out * FASCIA_OUT_M + Vector3.UP * AWNING_EDGE_M
	for index: int in range(count):
		var at: Vector3 = edge + along * (low + (float(index) + 0.5) * width)
		builder.add(BusanKit.piece("awning"), BusanKit.wall_pose(at, normal, Vector3(width, 1.0, 1.0)), building.part, AWNING_STRIPE_TINT if striped and index % 2 == 1 else tint)
	for end: float in [low, high]:
		builder.add(BusanKit.piece("awning_end"), BusanKit.wall_pose(edge + along * end, normal), building.part, tint)


## What stands before a shop near the player: a standing sign on some, goods
## left outside on some. Nothing where the ground there is not the shop's own.
static func _add_shop_things(builder: BusanKit.Builder, building: Building) -> void:
	var front: ShopFront = building.front
	var normal: Vector2 = front.normal
	var out: Vector3 = Vector3(normal.x, 0.0, normal.y)
	var along: Vector3 = Vector3(normal.y, 0.0, -normal.x)
	var side: float = 1.0 if chance(building, 420) < 0.5 else -1.0
	var run: int = front.run_high if side > 0.0 else front.run_low
	if run >= 1 and chance(building, 421) < STAND_SIGN_SHARE:
		var at: Vector3 = front.door + along * (side * minf(STAND_SIGN_ALONG_M, (float(run) + 0.3) * front.module_m)) + out * STAND_SIGN_OUT_M
		at.y = front.ground_m(at)
		if absf(at.y - front.door.y) <= PROP_MAX_STEP_M:
			# Its boards look along the street, a little askew.
			var turn: float = atan2(along.x, along.z) + (chance(building, 422) - 0.5) * STAND_SIGN_TURN
			builder.add(BusanKit.piece("a_frame_sign"), Transform3D(Basis(Vector3.UP, turn), at), building.part, Color.from_hsv(chance(building, 423), 0.6, 0.5).srgb_to_linear())
	var other: int = front.run_low if side > 0.0 else front.run_high
	if other >= 2 and chance(building, 424) < CRATES_SHARE:
		var at: Vector3 = front.door - along * (side * (float(other) - 0.2) * front.module_m) + out * (FRONT_WALL_OUT_M + FRONT_DEPTH_M)
		var ground: float = front.ground_m(at + out * 0.3)
		if absf(ground - front.door.y) <= PROP_MAX_STEP_M:
			at.y = minf(ground, front.door.y)
			builder.add(BusanKit.piece("crate_stack"), BusanKit.wall_pose(at, normal), building.part)


static func _add_roof(builder: BusanKit.Builder, building: Building) -> void:
	var half: Vector2 = Vector2(building.size.x, building.size.z) * 0.5
	var top: float = building.top_m
	var wall_alpha: float = RealPilotEnv.layer_alpha(building.look.wall_key)
	# The parapet: four low walls flush with the walls below, and their cap.
	for face: int in range(FACE_NORMALS.size()):
		var normal: Vector2 = FACE_NORMALS[face]
		var run: float = building.size.x if is_zero_approx(normal.x) else building.size.z
		var out: float = (half.y if is_zero_approx(normal.x) else half.x) - PARAPET_THICKNESS_M * 0.5
		var at: Vector3 = building.center + Vector3(normal.x * out, 0.0, normal.y * out)
		at.y = top + PARAPET_HEIGHT_M * 0.5
		builder.add_box(BusanKit.wall_pose(at, normal, Vector3(run, PARAPET_HEIGHT_M, PARAPET_THICKNESS_M)), wall_alpha, building.wall_tint, building.part)
		at.y = top + PARAPET_HEIGHT_M + 0.03
		builder.add_box(BusanKit.wall_pose(at, normal, Vector3(run + 0.06, 0.06, PARAPET_THICKNESS_M + 0.08)), RealPilotEnv.layer_alpha(LAYER_STEPS), PARAPET_CAP_TINT, building.part)
	var least: float = minf(building.size.x, building.size.z)
	var corner: int = int(chance(building, 11) * 4.0) % 4
	var style: int = building.look.style
	var turn: float = float(int(chance(building, 12) * 4.0)) * PI * 0.5
	if style == BusanBuildingLook.Style.HOME:
		if least >= TANK_MIN_SIDE_M:
			builder.add(BusanKit.piece("water_tank"), Transform3D(Basis(Vector3.UP, turn), _roof_corner(building, corner, Vector2(TANK_HALF_M, TANK_HALF_M))), building.part)
	elif least >= PANEL_TANK_MIN_SIDE_M:
		var long_x: bool = building.size.x >= building.size.z
		builder.add(BusanKit.piece("water_tank_panel"), Transform3D(Basis(Vector3.UP, 0.0 if long_x else PI * 0.5), _roof_corner(building, corner, PANEL_TANK_HALF if long_x else Vector2(PANEL_TANK_HALF.y, PANEL_TANK_HALF.x))), building.part)
	if building.storeys >= 2 and least >= STAIR_MIN_SIDE_M:
		builder.add(BusanKit.piece("stair_room"), Transform3D(Basis(Vector3.UP, PI if corner < 2 else 0.0), _roof_corner(building, (corner + 2) % 4, STAIR_HALF)), building.part, Color.WHITE)
	if style == BusanBuildingLook.Style.SHOP or style == BusanBuildingLook.Style.APARTMENT:
		# Outdoor units in a row on the roof, their backs to the parapet.
		var units: int = 1 + int(chance(building, 13) * 3.0)
		var side: int = (corner + 1) % 4
		var normal: Vector2 = FACE_NORMALS[side]
		var run: float = building.size.x if is_zero_approx(normal.x) else building.size.z
		var out: float = (half.y if is_zero_approx(normal.x) else half.x) - PARAPET_THICKNESS_M - 0.05
		var along: Vector3 = Vector3(normal.y, 0.0, -normal.x)
		for unit: int in range(units):
			var offset: float = (float(unit) - float(units - 1) * 0.5) * 1.1
			if absf(offset) > run * 0.5 - 1.0:
				continue
			var at: Vector3 = building.center + Vector3(normal.x * out, 0.0, normal.y * out) + along * offset
			at.y = top + AC_LIFT_M
			builder.add(BusanKit.piece("ac_unit"), BusanKit.wall_pose(at, -normal), building.part)


## A place on the roof `half` (x, z) and ROOF_INSET_M in from one of its corners.
static func _roof_corner(building: Building, corner: int, half: Vector2) -> Vector3:
	var sign_x: float = 1.0 if corner == 0 or corner == 3 else -1.0
	var sign_z: float = 1.0 if corner < 2 else -1.0
	var reach: Vector2 = Vector2(maxf(building.size.x * 0.5 - half.x - ROOF_INSET_M, 0.0), maxf(building.size.z * 0.5 - half.y - ROOF_INSET_M, 0.0))
	return Vector3(building.center.x + sign_x * reach.x, building.top_m, building.center.z + sign_z * reach.y)


## What a building near the player has besides: real windows in its lowest
## `storeys` storeys above the first, outdoor units, canopies and pipes.
static func add_building_detail(builder: BusanKit.Builder, building: Building, storeys: int, storey_m: float) -> void:
	if building.front != null:
		_add_shop_things(builder, building)
	if building.look == null:
		return
	var style: int = building.look.style
	var half: Vector2 = Vector2(building.size.x, building.size.z) * 0.5
	if building.size.y > 0.0:
		var window: BusanKit.Piece = BusanKit.piece(BusanKit.STYLE_PIECES[style])
		var barred: BusanKit.Piece = BusanKit.piece(BusanKit.BARS_PIECE)
		var opening: Vector2 = BusanKit.STYLE_WINDOW_M[style]
		for face: int in range(FACE_NORMALS.size()):
			var normal: Vector2 = FACE_NORMALS[face]
			var faces_x: bool = not is_zero_approx(normal.x)
			var run: float = building.size.z if faces_x else building.size.x
			var out: float = half.x if faces_x else half.y
			var bays: int = BusanKit.bays_of(run, style)
			var pitch: float = run / float(bays)
			var width: float = BusanKit.opening_width(pitch, style)
			var scale: Vector3 = Vector3(width / opening.x, 1.0, 1.0)
			# Along the wall the way the shader counts its bays: toward +x or +z.
			var along: Vector3 = Vector3(0.0, 0.0, 1.0) if faces_x else Vector3(1.0, 0.0, 0.0)
			var low: Vector3 = building.center + Vector3(normal.x * out, 0.0, normal.y * out) - along * (run * 0.5)
			for storey: int in range(mini(storeys, building.storeys)):
				var floor_m: float = building.top_m - float(building.storeys - storey) * storey_m
				for bay: int in range(bays):
					var at: Vector3 = low + along * ((float(bay) + 0.5) * pitch)
					at.y = floor_m + BusanKit.STYLE_SILL_M[style]
					var pick: float = chance(building, 1000 + face * 97 + storey * 31 + bay)
					var home: bool = style == BusanBuildingLook.Style.HOME
					var piece: BusanKit.Piece = barred if home and storey == 0 and fmod(pick * 7.0, 1.0) < BARS_SHARE else window
					builder.add(piece, BusanKit.wall_pose(at, normal, scale), building.part)
					if style != BusanBuildingLook.Style.SHOP and pick < AC_SHARE:
						builder.add(BusanKit.piece("ac_unit"), BusanKit.wall_pose(at - Vector3.UP * AC_UNDER_WINDOW_M, normal), building.part)
					elif home and pick < AC_SHARE + CANOPY_SHARE:
						builder.add(BusanKit.piece("canopy"), BusanKit.wall_pose(at + Vector3.UP * opening.y, normal, Vector3(width * 1.15 / CANOPY_WIDTH_M, 1.0, 1.0)), building.part)
	# Pipes run from the ground to the roof (the first storey has them too).
	var height: float = building.top_m - building.pad_m
	var drain_face: int = int(chance(building, 21) * 4.0) % 4
	for which: int in range(2):
		var face: int = (drain_face + which * 2) % 4
		var normal: Vector2 = FACE_NORMALS[face]
		var faces_x: bool = not is_zero_approx(normal.x)
		var run: float = building.size.z if faces_x else building.size.x
		var out: float = half.x if faces_x else half.y
		var along: Vector3 = Vector3(0.0, 0.0, 1.0) if faces_x else Vector3(1.0, 0.0, 0.0)
		var at: Vector3 = building.center + Vector3(normal.x * out, 0.0, normal.y * out) + along * (run * 0.5 - PIPE_INSET_M) * (1.0 if which == 0 else -1.0)
		at.y = building.pad_m
		builder.add(BusanKit.piece("drain_pipe"), BusanKit.wall_pose(at, normal, Vector3(1.0, height, 1.0)), building.part)
		if which == 0 and style == BusanBuildingLook.Style.HOME:
			var gas_at: Vector3 = at - along * GAS_INSET_M
			gas_at.y = building.pad_m + GAS_METER_HEIGHT_M
			builder.add(BusanKit.piece("gas_pipe"), BusanKit.wall_pose(gas_at, normal, Vector3(1.0, maxf(height - GAS_METER_HEIGHT_M - 0.4, 0.5), 1.0)), building.part)
			builder.add(BusanKit.piece("gas_meter"), BusanKit.wall_pose(gas_at - Vector3.UP * 0.3, normal), building.part)
	if building.has_sign and style == BusanBuildingLook.Style.SHOP and building.storeys >= 1:
		var normal: Vector2 = building.door_normal
		var faces_x: bool = not is_zero_approx(normal.x)
		var run: float = building.size.z if faces_x else building.size.x
		var out: float = half.x if faces_x else half.y
		var along: Vector3 = Vector3(0.0, 0.0, 1.0) if faces_x else Vector3(1.0, 0.0, 0.0)
		var side: float = 1.0 if chance(building, 31) < 0.5 else -1.0
		var at: Vector3 = building.center + Vector3(normal.x * out, 0.0, normal.y * out) + along * (run * 0.5 - VERTICAL_SIGN_INSET_M) * side
		at.y = building.pad_m + VERTICAL_SIGN_BASE_M
		var sign_tint: Color = Color.from_hsv(chance(building, 32), 0.55, 0.6).srgb_to_linear()
		builder.add(BusanKit.piece("sign_vertical"), BusanKit.wall_pose(at, normal), building.part, sign_tint)
