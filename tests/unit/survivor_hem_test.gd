extends TestCase
## The clothes around the hips of the detailed survivors: both halves stay on their
## side, neighbours at the middle stay together, trousers stay inside the shirt.
## Measured on skinned vertices of the real imports, morphs and sway included.

const VIEW = preload("res://tests/capture_survivor_parts.gd")
## Skinning helpers.
const HANDS = preload("res://tests/unit/survivor_hands_test.gd")
const TOPS: PackedStringArray = ["tee", "hoodie", "base"]
const BOTTOMS: PackedStringArray = ["original", "shorts", "base"]
const BODIES: Dictionary[String, Dictionary] = {
	"plain": {},
	"fat and muscle": {"fat": 1.0, "muscle": 1.0},
	"largest": {"frame": 1.0, "fat": 1.0, "muscle": 1.0, "waist": 1.0, "hips": 1.0, "legs": 1.0},
	"smallest": {"frame": -1.0, "waist": -1.0, "hips": -1.0, "legs": -1.0},
}
const CLIPS: Dictionary[StringName, int] = {&"idle": 1, &"walk": 4, &"run": 4}
## The strip at the middle, above the crotch and below the belly.
const MIDDLE_M: float = 0.06
const CROTCH_M: float = 0.80
const BELLY_M: float = 1.0
## Before the repair up to 0.062 of one side stood on the other, and 0.140 between neighbours.
const CROSS_M: float = 0.003
const PULL_M: float = 0.105
## Before the repair the trousers stood up to 0.023 outside a shirt on the plain body, 0.060 on others.
const PLAIN_POKE_M: float = 0.006
const POKE_M: float = 0.025
const TOUCH_M: float = 0.001
const REACH_M: float = 0.3
const HIPS_M: float = 0.25

var _rig: HANDS = HANDS.new()


func test_the_halves_of_the_clothes_do_not_cross_on_a_big_body() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for look: Dictionary in [{}, _look("tee", "shorts"), _look("hoodie", "base"), _look("base", "original")]:
			for body: String in BODIES:
				parts.apply(look.merged(BODIES[body]), false)
				for part: MeshInstance3D in _clothes(parts):
					var rest: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					var shaped := _rig._with_shapes(part, rest)
					var worst := 0.0
					for v: int in rest.size():
						if absf(rest[v].x) < MIDDLE_M and rest[v].y > CROTCH_M and rest[v].y < BELLY_M:
							worst = maxf(worst, -shaped[v].x * signf(rest[v].x))
					assert_true(worst < CROSS_M, "%s %s %s: %.3f m over the middle" % [sex, part.name, body, worst])
		parts.actor.free()


func test_neighbours_at_the_middle_stay_together_in_stride() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for look: Dictionary in [{}, _look("tee", "shorts"), _look("hoodie", "base"), _look("base", "original")]:
			for body: String in BODIES:
				parts.apply(look.merged(BODIES[body]), false)
				for part: MeshInstance3D in _clothes(parts):
					var edges := _middle_edges(part)
					var rest: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					var worst := 0.0
					for clip: StringName in [&"walk", &"run"]:
						for step: int in CLIPS[clip]:
							_rig._pose(parts, clip, (step + 0.5) / CLIPS[clip])
							var skin := _rig._skinned(part, parts.actor._skeleton, true)
							for i: int in range(0, edges.size(), 2):
								worst = maxf(worst, skin[edges[i]].distance_to(skin[edges[i + 1]]) - rest[edges[i]].distance_to(rest[edges[i + 1]]))
					assert_true(worst < PULL_M, "%s %s %s: %.3f m apart" % [sex, part.name, body, worst])
		parts.actor.free()


func test_the_trousers_stay_inside_the_shirt() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for body: String in BODIES:
			for top: String in TOPS:
				for bottom: String in BOTTOMS:
					# A raised thigh below a short hem counts too. Only full trousers cover it on every body.
					if body != "plain" and bottom != "original":
						continue
					var worst := 0.0
					for clip: StringName in CLIPS:
						parts.apply(_look(top, bottom).merged(BODIES[body]), clip == &"idle")
						for step: int in CLIPS[clip]:
							_rig._pose(parts, clip, (step + 0.5) / CLIPS[clip])
							worst = maxf(worst, _poke(parts, top, bottom))
					var bound := PLAIN_POKE_M if body == "plain" else POKE_M
					assert_true(worst < bound, "%s %s over %s, %s: %.3f m out" % [sex, top, bottom, body, worst])
		parts.actor.free()


func _look(top: String, bottom: String) -> Dictionary:
	return {"outer": "none", "top": top, "bottom": bottom}


func _spawn(sex: String) -> SurvivorParts:
	_rig.tree = tree
	return _rig._spawn(sex)


func _clothes(parts: SurvivorParts) -> Array[MeshInstance3D]:
	return parts.actor._parts.filter(func(part: MeshInstance3D) -> bool:
		var id := String(part.name)
		return part.visible and (id == "outer_original" or id.begins_with("bottom_") or id.trim_prefix("top_") in TOPS))


## Pairs of vertices that share a triangle side in the strip at the middle.
func _middle_edges(part: MeshInstance3D) -> PackedInt32Array:
	var arrays := part.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var edges := PackedInt32Array()
	for i: int in tri.size():
		var a := tri[i]
		var b := tri[i + 1 if i % 3 < 2 else i - 2]
		if maxf(absf(rest[a].x), absf(rest[b].x)) < MIDDLE_M and minf(rest[a].y, rest[b].y) > CROTCH_M \
				and maxf(rest[a].y, rest[b].y) < BELLY_M:
			edges.append_array([a, b])
	return edges


## Deepest place where the trousers stand outside the shirt, along the line to the spine.
func _poke(parts: SurvivorParts, top: String, bottom: String) -> float:
	var bones := parts.actor._skeleton
	var shirt := _rig._part(parts, "top_" + top)
	var cloth := _rig._skinned(shirt, bones, true)
	var arrays := shirt.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, order.size(), 3):
		# The sleeves hang beside the hips.
		if absf(rest[order[i]].x) < REACH_M and rest[order[i]].y < BELLY_M + HIPS_M:
			faces.append_array([cloth[order[i]], cloth[order[i + 1]], cloth[order[i + 2]]])
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	var hips := bones.get_bone_global_pose(bones.find_bone("mixamorig_Hips")).origin
	var up := (bones.get_bone_global_pose(bones.find_bone("mixamorig_Spine1")).origin - hips).normalized()
	var deepest := 0.0
	for id: String in ["bottom_" + bottom, "waist_bridge" if bottom == "original" else "body_shin"]:
		for at: Vector3 in _rig._skinned(_rig._part(parts, id), bones, true):
			var along := (at - hips).dot(up)
			if absf(along) > HIPS_M:
				continue
			var centre := hips + up * along
			var away := (at - centre).normalized()
			if not surface.intersect_segment(at + away * TOUCH_M, at + away * REACH_M).is_empty():
				continue
			var hit := surface.intersect_segment(at, centre)
			if not hit.is_empty():
				deepest = maxf(deepest, at.distance_to(hit["position"]))
	return deepest
