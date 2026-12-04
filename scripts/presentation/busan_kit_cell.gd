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
const FACE_NORMALS: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0)]
const HASH_LEVELS: int = 4096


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
	var shop_frames: Array[Transform3D] = []
	var shop_panes: Array[Transform3D] = []


## A number 0 .. 1 that depends on the building and `salt` only.
static func chance(building: Building, salt: int) -> float:
	return float(BusanTerrainGeometry.pixel_hash(building.key, salt) % HASH_LEVELS) / float(HASH_LEVELS)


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
		builder.add(BusanKit.piece("unit_box"), building.sign_board, building.part, building.sign_color.srgb_to_linear())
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
