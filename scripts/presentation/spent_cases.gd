class_name SpentCases
extends Node3D
## The empty cases that guns throw out (docs/11 §2.27): they fly, bounce once and
## stay lying, the oldest go when there are too many. Presentation only; numbers
## PROVISIONAL, the sizes are those of the real cartridges.

const MOST: int = 60
const GRAVITY: float = 9.8
const SEEN_M: float = 25.0
## [radius, length, colour of the hull ahead of the brass (nothing: all brass)].
const SIZES: Dictionary[String, Array] = {
	"ammo_9mm": [0.0049, 0.0192],
	"ammo_45": [0.0060, 0.0228],
	"ammo_357": [0.0048, 0.0328],
	"ammo_556": [0.0048, 0.0447],
	"ammo_762": [0.0060, 0.0512],
	"ammo_762x39": [0.0057, 0.0387],
	"ammo_12ga": [0.0102, 0.0700, LooseRounds.RED_HULL],
}
const BRASS_FOOT_M: float = 0.016
const SPIN_RAD: float = 22.0
## What is left of the speed after the ground.
const BOUNCE: float = 0.3
const SKID: float = 0.45

static var _meshes: Dictionary[String, ArrayMesh] = {}

## Still in the air: [node, velocity, spin axis, floor y, has bounced].
var _flying: Array[Array] = []


## `at`: the port of the gun (world), `way`: m/s in the space of `at`; `floor_y`:
## the ground they fall on.
func throw_out(ammo_id: String, at: Transform3D, way: Vector3, count: int, floor_y: float) -> void:
	var turned: Basis = at.basis.orthonormalized()
	for _index: int in count:
		if get_child_count() >= MOST:
			_drop_oldest()
		var case: MeshInstance3D = MeshInstance3D.new()
		case.mesh = _mesh(ammo_id)
		case.visibility_range_end = SEEN_M
		case.transform = Transform3D(turned, at.origin)
		add_child(case)
		var velocity: Vector3 = turned * way * randf_range(0.8, 1.2) + Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.3), randf_range(-0.2, 0.2))
		var spin: Vector3 = Vector3(randf_range(-1.0, 1.0), 1.0, randf_range(-1.0, 1.0)).normalized()
		_flying.append([case, velocity, spin, floor_y + float(SIZES[ammo_id][0]), false])


func _drop_oldest() -> void:
	var oldest: Node = get_child(0)
	_flying = _flying.filter(func(row: Array) -> bool: return row[0] != oldest)
	oldest.free()


func _process(delta: float) -> void:
	for row: Array in _flying:
		var case: MeshInstance3D = row[0]
		var velocity: Vector3 = row[1]
		case.position += velocity * delta + Vector3.DOWN * GRAVITY * delta * delta * 0.5
		velocity.y -= GRAVITY * delta
		case.basis = Basis(row[2] as Vector3, SPIN_RAD * delta) * case.basis
		if case.position.y <= float(row[3]) and velocity.y < 0.0:
			case.position.y = row[3]
			velocity = Vector3(velocity.x * SKID, -velocity.y * BOUNCE, velocity.z * SKID)
			if row[4]:
				velocity = Vector3.ZERO
				case.basis = Basis(Vector3.UP, randf() * TAU)
			row[4] = true
		row[1] = velocity
	_flying = _flying.filter(func(row: Array) -> bool: return row[1] != Vector3.ZERO)


static func _mesh(ammo_id: String) -> ArrayMesh:
	if not _meshes.has(ammo_id):
		var size: Array = SIZES[ammo_id]
		var mesh: ArrayMesh = ArrayMesh.new()
		var length: float = size[1]
		if size.size() > 2:
			LooseRounds._add(mesh, size[0], size[0], BRASS_FOOT_M, (length - BRASS_FOOT_M) * 0.5, LooseRounds.BRASS, 0.9)
			LooseRounds._add(mesh, size[0], size[0], length - BRASS_FOOT_M, -BRASS_FOOT_M * 0.5, size[2], 0.0)
		else:
			LooseRounds._add(mesh, size[0], size[0], length, 0.0, LooseRounds.BRASS, 0.9)
		_meshes[ammo_id] = mesh
	return _meshes[ammo_id]
