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
## At the very middle of a shirt each thigh carries at least this share of the hem.
const CENTRE_M: float = 0.015
const BOTH_SHARE: float = 0.3
## Before the repair the trousers stood up to 0.023 outside a shirt on the plain body, 0.060 on others.
const PLAIN_POKE_M: float = 0.006
const POKE_M: float = 0.025
const CUT_POKE_M: float = 0.003
## A raised thigh of a big body shows this much of the tights below the jacket.
const JACKET_POKE_M: float = 0.045
## The front edge of a shirt.
const FRONT_M: float = 0.03
const EDGE_M: float = 0.03
## In a crouch the front edge stays behind the belly.
const CURL_M: float = 0.0
const SINK_M: float = 0.004
## Share of a strap that may lie under the shirt on the thinnest body, above that of the plain body.
## Before the repair .13 to .20 on the men.
const SUNK_MORE: float = 0.065
## Mean distance of the hip belt at the back, its own thickness included. Before the repair up to
## 0.052 over a shirt of the largest body.
const BELT_REST_M: float = 0.025
## It may stand off this much more in a crouch.
const BELT_OFF_M: float = 0.010
const BACK_M: float = -0.05
## Of the two open ends of a bare leg the ankle is below this, the thigh above.
const LEG_M: float = 0.45
## Skin this far above the hem belongs under the trousers. Cloth this close behind it has let it through.
const COVERED_M: float = 0.03
## An end drawn together this close to the middle of the thigh is closed.
const THIGH_X_M: float = 0.098
const CLOSED_M: float = 0.03
## Points of skin that may show in a crouch, which the game does not use yet. Elsewhere none.
const CROUCH_SIGHT: int = 2
const LEG_CLIPS: Dictionary[StringName, int] = {&"idle": 1, &"walk": 2, &"run": 4, &"crouch_walk": 4}
## The thighs are highest at a quarter and three quarters of a walk.
const STRIDES: Dictionary[StringName, int] = {&"idle": 1, &"walk": 2, &"run": 4}
## Cells of the view that may show the lining at the edge of the cloth. Before the repair up to 50.
const LINING_SIGHT: int = 3
## Cells of the view on the hips, to either side and up and down, and their size.
const GRID: Vector2i = Vector2i(20, 17)
const GRID_M: float = 0.015
## A swinging jacket shows its hem from below up to here above the hips.
const LIFT_M: float = 0.05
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


## A hem that changes thighs at one line folds over there when a thigh is raised.
func test_both_thighs_carry_the_middle_of_the_shirts() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for top: String in TOPS:
			var part := _rig._part(parts, "top_" + top)
			var arrays := part.mesh.surface_get_arrays(0)
			var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each: int = bones.size() / rest.size()
			var least := 1.0
			for v: int in rest.size():
				if absf(rest[v].x) > CENTRE_M:
					continue
				var thigh: Dictionary[String, float] = {"mixamorig_LeftUpLeg": 0.0, "mixamorig_RightUpLeg": 0.0}
				for i: int in range(v * each, (v + 1) * each):
					var bone := parts.actor._skeleton.get_bone_name(_rig._bone(part, parts.actor._skeleton, bones[i]))
					if thigh.has(bone):
						thigh[bone] += weights[i]
				var both: float = thigh.values()[0] + thigh.values()[1]
				if both > 0.05:
					least = minf(least, minf(thigh.values()[0], thigh.values()[1]) / both)
			assert_true(least > BOTH_SHARE, "%s %s: one thigh carries only %.2f" % [sex, top, least])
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
							worst = maxf(worst, _poke(parts, "top_" + top,
									["bottom_" + bottom, "waist_bridge" if bottom == "original" else "body_shin"]))
					var bound := PLAIN_POKE_M if body == "plain" else POKE_M
					assert_true(worst < bound, "%s %s over %s, %s: %.3f m out" % [sex, top, bottom, body, worst])
		parts.actor.free()


func test_the_jacket_covers_what_is_left_of_the_scanned_trousers() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for body: String in BODIES:
			for bottom: String in ["shorts", "base"]:
				var cut := 0.0
				var over := 0.0
				for clip: StringName in CLIPS:
					parts.apply({"bottom": bottom}.merged(BODIES[body]), clip == &"idle")
					for step: int in CLIPS[clip]:
						_rig._pose(parts, clip, (step + 0.5) / CLIPS[clip])
						cut = maxf(cut, _poke(parts, "bottom_" + bottom, ["outer_original"], true))
						over = maxf(over, _poke(parts, "outer_original", ["bottom_" + bottom]))
				assert_true(cut < CUT_POKE_M, "%s %s, %s: the cut %.3f m out" % [sex, bottom, body, cut])
				assert_true(over < (PLAIN_POKE_M if body == "plain" else JACKET_POKE_M), "%s jacket over %s, %s: %.3f m out" % [sex, bottom, body, over])
		parts.actor.free()


func test_the_front_hem_lies_in_the_lap_in_a_crouch() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for body: String in ["plain", "largest"]:
			for top: String in TOPS:
				for bottom: String in ["original", "shorts"]:
					parts.apply(_look(top, bottom).merged(BODIES[body]), false, true)
					var worst := -INF
					for step: int in 2:
						_rig._pose(parts, SurvivorParts.CROUCH_CLIP, step * 0.5)
						worst = maxf(worst, _curl(parts, top))
					assert_true(worst < CURL_M, "%s %s over %s, %s: %.3f m off" % [sex, top, bottom, body, worst])
		parts.actor.free()


func test_the_straps_lie_on_the_shirt_of_a_thin_body() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for bag: String in ["hip", "sling"]:
			for top: String in TOPS:
				var sunk := PackedFloat32Array()
				for body: String in ["plain", "smallest"]:
					parts.apply(_look(top, "original").merged({"bag": bag}).merged(BODIES[body]))
					_rig._pose(parts, &"idle", 0.0)
					sunk.append(_sunk(parts, "top_" + top, "bag_" + bag))
				assert_true(sunk[1] < sunk[0] + SUNK_MORE, "%s %s over %s: %.3f sunk, %.3f on the plain body" % [sex, bag, top, sunk[1], sunk[0]])
		parts.actor.free()


func test_the_hip_belt_lies_on_the_back_at_rest_and_in_a_crouch() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for body: String in BODIES:
			for top: String in ["", "tee", "hoodie", "base"]:
				var look := {"bag": "hip"} if top.is_empty() else _look(top, "original").merged({"bag": "hip"})
				look.merge(BODIES[body])
				var cover := "outer_original" if top.is_empty() else "top_" + top
				parts.apply(look)
				_rig._pose(parts, &"idle", 0.0)
				var rest := _stand_off(parts, cover)
				assert_true(rest < BELT_REST_M, "%s %s, %s: %.3f m off at rest" % [sex, cover, body, rest])
				parts.apply(look, false, true)
				var worst := 0.0
				for step: int in 4:
					_rig._pose(parts, SurvivorParts.CROUCH_CLIP, step / 4.0)
					worst = maxf(worst, _stand_off(parts, cover))
				assert_true(worst < rest + BELT_OFF_M, "%s %s, %s: %.3f m off, %.3f at rest" % [sex, cover, body, worst, rest])
		parts.actor.free()


## The scanned legs ended in a ragged edge just inside the short trousers. A raised thigh showed it.
func test_the_bare_leg_fills_the_trouser_leg() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var edge := _leg_edge(_rig._part(parts, "body_shin"))
		for bottom: String in ["shorts", "base"]:
			for body: String in BODIES:
				for clip: StringName in LEG_CLIPS:
					var most := Vector2i.ZERO
					parts.apply(_look("tee", bottom).merged(BODIES[body]), clip == &"idle", clip == SurvivorParts.CROUCH_CLIP)
					for step: int in LEG_CLIPS[clip]:
						_rig._pose(parts, clip, (step + 0.5) / LEG_CLIPS[clip])
						most = most.max(_leg_seen(parts, "bottom_" + bottom, edge))
					var bound := CROUCH_SIGHT if clip == SurvivorParts.CROUCH_CLIP else 0
					assert_true(most.x <= bound and most.y <= bound, "%s %s, %s, %s: %d points of the cut end in sight, %d of the leg outside"
							% [sex, bottom, body, clip, most.x, most.y])
		parts.actor.free()


## The lining from the hem of the jacket inwards crossed the legs of the short trousers,
## where a raised thigh showed it. Too high, it comes through the back of the jacket.
func test_the_lining_of_the_jacket_stays_out_of_the_trouser_legs() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		for bottom: String in ["shorts", "base"]:
			for body: String in BODIES:
				var most := Vector2i.ZERO
				for clip: StringName in STRIDES:
					parts.apply({"bottom": bottom}.merged(BODIES[body]), clip == &"idle")
					for step: int in STRIDES[clip]:
						_rig._pose(parts, clip, (step + 0.5) / STRIDES[clip])
						most = most.max(_lining_seen(parts, "bottom_" + bottom))
				assert_true(most.x <= LINING_SIGHT and most.y == 0, "%s jacket over %s, %s: %d cells of the lining in sight inside the trousers, %d outside the jacket"
						% [sex, bottom, body, most.x, most.y])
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


## Deepest place where the lower clothes stand outside the cover, along the line to the spine.
## `scraps`: only the vertices that draw_in moves count.
func _poke(parts: SurvivorParts, cover: String, lower: PackedStringArray, scraps: bool = false) -> float:
	var bones := parts.actor._skeleton
	var shirt := _rig._part(parts, cover)
	var cloth := _rig._skinned(shirt, bones, true)
	var arrays := shirt.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# What the jacket draws in is not part of its outside.
	var drawn := _drawn_in(shirt) if cover == "outer_original" else PackedByteArray()
	var faces := PackedVector3Array()
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, order.size(), 3):
		if not drawn.is_empty() and drawn[order[i]] + drawn[order[i + 1]] + drawn[order[i + 2]] > 0:
			continue
		# The sleeves hang beside the hips.
		if absf(rest[order[i]].x) < REACH_M and rest[order[i]].y < BELLY_M + HIPS_M:
			faces.append_array([cloth[order[i]], cloth[order[i + 1]], cloth[order[i + 2]]])
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	var hips := bones.get_bone_global_pose(bones.find_bone("mixamorig_Hips")).origin
	var up := (bones.get_bone_global_pose(bones.find_bone("mixamorig_Spine1")).origin - hips).normalized()
	var deepest := 0.0
	for id: String in lower:
		var part := _rig._part(parts, id)
		var counted := _drawn_in(part) if scraps else PackedByteArray()
		var skin := _rig._skinned(part, bones, true)
		for v: int in skin.size():
			if scraps and counted[v] == 0:
				continue
			var at := skin[v]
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


## Vertices on the open upper end of the bare legs.
func _leg_edge(part: MeshInstance3D) -> PackedInt32Array:
	var arrays := part.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sides: Dictionary[Array, int] = {}
	for i: int in order.size():
		var pair := [rest[order[i]].snappedf(0.00001), rest[order[i + 1 if i % 3 < 2 else i - 2]].snappedf(0.00001)]
		pair.sort()
		sides[pair] = sides.get(pair, 0) + 1
	var open: Dictionary[Vector3, bool] = {}
	for pair: Array in sides:
		if sides[pair] == 1:
			open[pair[0]] = true
			open[pair[1]] = true
	var edge := PackedInt32Array()
	for v: int in rest.size():
		if rest[v].y > LEG_M and open.has(rest[v].snappedf(0.00001)) \
				and Vector2(absf(rest[v].x) - THIGH_X_M, rest[v].z).length() > CLOSED_M:
			edge.append(v)
	return edge


func _surface(parts: SurvivorParts, ids: PackedStringArray) -> TriangleMesh:
	var faces := PackedVector3Array()
	for id: String in ids:
		var part := _rig._part(parts, id)
		var skin := _rig._skinned(part, parts.actor._skeleton, true)
		for v: int in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array:
			faces.append(skin[v])
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	return surface


## Points of the bare legs in sight from any side at their own height:
## x on the cut end, y in front of the trousers that should cover them.
func _leg_seen(parts: SurvivorParts, trousers: String, edge: PackedInt32Array) -> Vector2i:
	var leg := _rig._part(parts, "body_shin")
	var arrays := leg.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var skin := _rig._skinned(leg, parts.actor._skeleton, true)
	var facing := PackedVector3Array()
	facing.resize(skin.size())
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, order.size(), 3):
		var side := (skin[order[i + 2]] - skin[order[i]]).cross(skin[order[i + 1]] - skin[order[i]])
		for k: int in 3:
			facing[order[i + k]] += side
	var hem := INF
	for at: Vector3 in _rig._part(parts, trousers).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		hem = minf(hem, at.y)
	var cloth := _surface(parts, [trousers])
	var all := _surface(parts, [trousers, "body_shin", "top_tee"])
	var seen := Vector2i.ZERO
	for v: int in skin.size():
		if rest[v].y < hem + COVERED_M:
			continue
		var end := edge.has(v)
		for turn: int in 8:
			var away := Vector3.BACK.rotated(Vector3.UP, turn * TAU / 8.0)
			var out := facing[v].normalized().dot(away) > 0.5 \
					and not cloth.intersect_segment(skin[v], skin[v] - away * COVERED_M).is_empty()
			if (end or out) and all.intersect_segment(skin[v] + away * TOUCH_M, skin[v] + away * 2.0).is_empty():
				seen += Vector2i(int(end), int(out))
				break
	return seen


## Where the lining of the jacket is the first thing to see around the hips, looking from eight sides
## through a grid: x inside the trousers, y outside the jacket. The next cloth behind it tells which.
func _lining_seen(parts: SurvivorParts, trousers: String) -> Vector2i:
	var jacket := _rig._part(parts, "outer_original")
	var drawn := _drawn_in(jacket)
	var skin := _rig._skinned(jacket, parts.actor._skeleton, true)
	var order: PackedInt32Array = jacket.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var lining := PackedVector3Array()
	var shell := PackedVector3Array()
	for i: int in range(0, order.size(), 3):
		var face := PackedVector3Array([skin[order[i]], skin[order[i + 1]], skin[order[i + 2]]])
		if drawn[order[i]] + drawn[order[i + 1]] + drawn[order[i + 2]] > 0:
			lining.append_array(face)
		else:
			shell.append_array(face)
	var outside := TriangleMesh.new()
	outside.create_from_faces(shell)
	var cloth := _surface(parts, [trousers])
	var legs := cloth.get_faces()
	var all := TriangleMesh.new()
	all.create_from_faces(lining + shell + _surface(parts, [trousers, "body_shin"]).get_faces())
	var hips := parts.actor._skeleton.get_bone_global_pose(parts.actor._skeleton.find_bone("mixamorig_Hips")).origin
	var seen := Vector2i.ZERO
	for turn: int in 8:
		var away := Vector3.BACK.rotated(Vector3.UP, turn * TAU / 8.0)
		var across := Vector3.UP.cross(away)
		for column: int in range(-GRID.x, GRID.x + 1):
			for row: int in range(-GRID.y, GRID.y + 1):
				var at := hips + (across * column + Vector3.UP * row) * GRID_M
				var hit := all.intersect_segment(at + away, at - away)
				if not hit.is_empty() and hit["face_index"] * 3 < lining.size():
					seen.x += int(_behind(cloth, legs, hit["position"], away) < 0.0)
					seen.y += int(hit["position"].y > hips.y + LIFT_M and _behind(outside, shell, hit["position"], away) > 0.0)
	return seen


## Above 0 when the next cloth behind the point shows its outside to the viewer, below 0 its inside.
## The normal of the hit itself always points to the viewer.
func _behind(cloth: TriangleMesh, faces: PackedVector3Array, at: Vector3, away: Vector3) -> float:
	var hit := cloth.intersect_segment(at - away * TOUCH_M, at - away * REACH_M)
	if hit.is_empty():
		return 0.0
	var first: int = hit["face_index"] * 3
	return away.dot((faces[first + 2] - faces[first]).cross(faces[first + 1] - faces[first]))


## 1 for each vertex that the shape draw_in moves.
func _drawn_in(part: MeshInstance3D) -> PackedByteArray:
	var rest: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var moved: PackedVector3Array = part.mesh.surface_get_blend_shape_arrays(0)[part.find_blend_shape_by_name("draw_in")][Mesh.ARRAY_VERTEX]
	var marks := PackedByteArray()
	for v: int in rest.size():
		marks.append(0 if rest[v].is_equal_approx(moved[v]) else 1)
	return marks


## How far the front edge of the shirt stands out from the belly, square to the spine.
func _curl(parts: SurvivorParts, top: String) -> float:
	var bones := parts.actor._skeleton
	var shirt := _rig._part(parts, "top_" + top)
	var rest: PackedVector3Array = shirt.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var low := INF
	for at: Vector3 in rest:
		if at.z > FRONT_M:
			low = minf(low, at.y)
	var up := (bones.get_bone_global_pose(bones.find_bone("mixamorig_Spine1")).origin
			- bones.get_bone_global_pose(bones.find_bone("mixamorig_Hips")).origin).normalized()
	var out := (Vector3.BACK - up * up.z).normalized()
	var cloth := _rig._skinned(shirt, bones, true)
	var hem := -INF
	var belly := -INF
	for v: int in rest.size():
		if rest[v].z < FRONT_M or absf(rest[v].x) > REACH_M:
			continue
		if rest[v].y < low + EDGE_M:
			hem = maxf(hem, cloth[v].dot(out))
		elif rest[v].y > BELLY_M and rest[v].y < BELLY_M + HIPS_M:
			belly = maxf(belly, cloth[v].dot(out))
	return hem - belly


## Share of the strap's vertices that lie under the shirt.
func _sunk(parts: SurvivorParts, cover: String, bag: String) -> float:
	var bones := parts.actor._skeleton
	var shirt := _rig._part(parts, cover)
	var cloth := _rig._skinned(shirt, bones, true)
	var arrays := shirt.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, order.size(), 3):
		if absf(rest[order[i]].x) < REACH_M:
			faces.append_array([cloth[order[i]], cloth[order[i + 1]], cloth[order[i + 2]]])
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	var strap := _rig._skinned(_rig._part(parts, bag), bones, true)
	var under := 0
	for at: Vector3 in strap:
		var away := (at * Vector3(1.0, 0.0, 1.0)).normalized()
		if not surface.intersect_segment(at + away * SINK_M, at + away * HIPS_M).is_empty():
			under += 1
	return float(under) / strap.size()


## Mean distance from the belt at the back to the cloth, along the line to the spine.
func _stand_off(parts: SurvivorParts, cover: String) -> float:
	var bones := parts.actor._skeleton
	var shirt := _rig._part(parts, cover)
	var cloth := _rig._skinned(shirt, bones, true)
	var arrays := shirt.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces := PackedVector3Array()
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, order.size(), 3):
		if absf(rest[order[i]].x) < REACH_M:
			faces.append_array([cloth[order[i]], cloth[order[i + 1]], cloth[order[i + 2]]])
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	var hips := bones.get_bone_global_pose(bones.find_bone("mixamorig_Hips")).origin
	var up := (bones.get_bone_global_pose(bones.find_bone("mixamorig_Spine1")).origin - hips).normalized()
	var bag := _rig._part(parts, "bag_hip")
	var flat: PackedVector3Array = bag.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var skin := _rig._skinned(bag, bones, true)
	var sum := 0.0
	var count := 0
	for v: int in skin.size():
		if flat[v].z > BACK_M:
			continue
		var centre := hips + up * (skin[v] - hips).dot(up)
		var hit := surface.intersect_segment(skin[v], centre)
		sum += skin[v].distance_to(hit["position"]) if not hit.is_empty() else 0.0
		count += 1
	return sum / count
