class_name StructureDressing
extends RefCounted
## What a completed structure without a model of its own is drawn as: a few
## models the game already has, put together (busan-phase0, docs/15 §35
## BSN-18, BSN-21). Presentation only, PROVISIONAL (no art direction
## approved it), no new asset.
##
##   dev_blocked_door    "막힌 문": the frame and the closed leaf of an
##                       ordinary door with planks nailed across it on both
##                       sides. It reads as a door nobody opens.
##   dev_furniture_pile  "가구 더미": a cabinet, a table on its side, boxes
##                       and a chair thrown on top, across the edge it
##                       blocks. Two piles, chosen by the place it stands.
##
## Every part is given in the structure's own frame: origin at the middle
## of its edge on the ground, x along the edge, z across it, y up.
## StructureVisuals batches the parts of all structures by model.

const KEY_ASSET: String = "asset"
const KEY_POSE: String = "pose"
## Models of StyleAModels, and the one box this class makes itself.
const ASSET_FRAME: String = "dev_door"
const ASSET_LEAF: String = "door_leaf"
const ASSET_PLANK: String = "dressing_plank"
const ASSET_CABINET: String = "dev_cabinet"
const ASSET_CRATE: String = "dev_crate"
const ASSET_TABLE: String = "buildings/table"
const ASSET_CHAIR: String = "buildings/chair"
const ASSET_BOXES: String = "buildings/stacked_boxes"
const BLOCKED_DOOR: String = "dev_blocked_door"
const FURNITURE_PILE: String = "dev_furniture_pile"
## The closed leaf hangs here in the frame (StructureVisuals.DOOR_HINGE_M).
const LEAF_HINGE_M: float = -0.37
## A plank: length along the edge, height, thickness (metres).
const PLANK_SIZE: Vector3 = Vector3(1.04, 0.15, 0.035)
const PLANK_COLOR: Color = Color(0.45, 0.33, 0.2)
## How far the middle of a plank is from the middle of the door, across it.
const PLANK_OFFSET_M: float = 0.125
## The planks of one side: height of the middle (m) and roll (degrees).
const PLANKS: Array[Vector2] = [Vector2(0.62, 9.0), Vector2(1.12, -6.0), Vector2(1.63, 11.0)]
## The piles: [asset, position, yaw degrees, pitch degrees, roll degrees, scale].
const PILES: Array[Array] = [
	[
		[ASSET_CABINET, Vector3(-0.08, 0.0, 0.04), 8.0, 0.0, 0.0, 1.0],
		[ASSET_CHAIR, Vector3(0.38, 1.48, 0.02), 0.0, 0.0, 80.0, 1.0],
		[ASSET_CRATE, Vector3(0.08, 0.0, 0.36), 14.0, 0.0, 0.0, 0.9],
		[ASSET_CRATE, Vector3(-0.06, 0.0, -0.36), -11.0, 0.0, 0.0, 0.9],
		[ASSET_CHAIR, Vector3(-0.04, 1.33, -0.38), 0.0, 0.0, 180.0, 1.0],
	],
	[
		[ASSET_TABLE, Vector3(0.3, 0.5, 0.06), 0.0, 0.0, 90.0, 0.74],
		[ASSET_BOXES, Vector3(0.0, 0.0, -0.36), 6.0, 0.0, 0.0, 0.7],
		[ASSET_CRATE, Vector3(-0.06, 0.99, 0.06), 31.0, 12.0, 0.0, 0.8],
		[ASSET_CHAIR, Vector3(0.14, 0.0, 0.44), 140.0, 0.0, 0.0, 1.0],
		[ASSET_CHAIR, Vector3(-0.1, 1.54, -0.36), 15.0, 0.0, 172.0, 0.9],
	],
]

static var _plank_mesh: BoxMesh = null


## A whole number for a slot of the structure grid that stays the same for
## the place: which pile stands there.
static func variant_of(slot: Vector3i) -> int:
	return absi((slot.x * 73856093) ^ (slot.y * 19349663) ^ (slot.z * 83492791))


## The number of different looks of a definition.
static func variant_count(definition_id: String) -> int:
	return PILES.size() if definition_id == FURNITURE_PILE else 1


## True when completed structures of this definition are drawn by this class.
static func has_dressing(definition_id: String) -> bool:
	return definition_id == BLOCKED_DOOR or definition_id == FURNITURE_PILE


## The parts of one structure: [{asset, pose}], poses in the structure's own
## frame. `variant`: any whole number that stays the same for the place
## (the pile is chosen by it). [] for a definition without dressing.
static func parts_of(definition_id: String, variant: int) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	match definition_id:
		BLOCKED_DOOR:
			parts.append({KEY_ASSET: ASSET_FRAME, KEY_POSE: Transform3D.IDENTITY})
			parts.append({KEY_ASSET: ASSET_LEAF, KEY_POSE: Transform3D(Basis.IDENTITY, Vector3(LEAF_HINGE_M, 0.0, 0.0))})
			for side: float in [-1.0, 1.0]:
				for plank: Vector2 in PLANKS:
					var basis: Basis = Basis(Vector3.BACK, deg_to_rad(plank.y) * side)
					parts.append({KEY_ASSET: ASSET_PLANK, KEY_POSE: Transform3D(basis, Vector3(0.0, plank.x, PLANK_OFFSET_M * side))})
		FURNITURE_PILE:
			for row: Array in PILES[posmod(variant, PILES.size())]:
				var turn: Basis = Basis.from_euler(Vector3(deg_to_rad(float(row[3])), deg_to_rad(float(row[2])), deg_to_rad(float(row[4]))))
				parts.append({KEY_ASSET: str(row[0]), KEY_POSE: Transform3D(turn.scaled_local(Vector3.ONE * float(row[5])), row[1] as Vector3)})
	return parts


## The mesh of a part: a model of StyleAModels, or the plank. Null when the
## model is not imported (the part is left out then).
static func mesh_for(asset: String) -> Mesh:
	if asset != ASSET_PLANK:
		return StyleAModels.mesh_for(asset)
	if _plank_mesh == null:
		_plank_mesh = BoxMesh.new()
		_plank_mesh.size = PLANK_SIZE
		var wood: StandardMaterial3D = StandardMaterial3D.new()
		wood.albedo_color = PLANK_COLOR
		wood.roughness = 1.0
		_plank_mesh.material = wood
	return _plank_mesh


## True when every model the dressing of a definition needs is there
## (otherwise the structure keeps its plain box).
static func is_available(definition_id: String) -> bool:
	if not has_dressing(definition_id):
		return false
	for variant: int in range(variant_count(definition_id)):
		for part: Dictionary in parts_of(definition_id, variant):
			if mesh_for(str(part[KEY_ASSET])) == null:
				return false
	return true
