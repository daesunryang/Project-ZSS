class_name WorldItemMarkers
extends RefCounted
## Batched client-only item bodies, grouped by the resolved model.

const BATCH_NODE: String = "WorldItemBodies"
const MARKER_PREFIX: String = "WorldItem_"
const LABEL_NODE: String = "Label"
const GROUND_WEAPON_BASIS: Basis = Basis(Vector3.RIGHT, -PI * 0.5)
## A dropped gun (grip at the origin, muzzle -Z, up +Y) lies on its left side, right side up.
const GROUND_GUN_BASIS: Basis = Basis(Vector3.BACK, PI * 0.5)
const GUN_PREFIX: String = "gun_"
const BLADE_ITEMS: PackedStringArray = ["melee_katana", "melee_machete", "melee_hunting_knife", "melee_kitchen_knife", "melee_sickle"]
const AXE_ITEMS: PackedStringArray = ["melee_fire_axe", "melee_hatchet", "melee_hammer", "melee_pickaxe", "melee_sledgehammer"]

var _root: Node3D
var _catalog: ItemCatalog
var _settings: ClientPresentationSettings
## Asked for every item (its position): false hides it from the local player
## (VisionPresenter.shows). Not valid: every item is drawn.
var shows: Callable = Callable()
var _batches: Array[MultiMeshInstance3D] = []
var _heights: Dictionary[String, float] = {}
var _entries: Dictionary[String, Dictionary] = {}
var _ids: PackedStringArray = []
var _transforms: Dictionary[String, Transform3D] = {}
var _labels: Dictionary[String, Node3D] = {}
## A gun and what is on it -> rows of _pieces_with().
var _fitted: Dictionary[String, Array] = {}
## The pieces of such guns -> where they lie (Transform3D).
var _piece_poses: Dictionary[Mesh, Array] = {}
var _focus: Vector3 = Vector3.ZERO
var _mesh: BoxMesh = BoxMesh.new()
var _material: StandardMaterial3D = StandardMaterial3D.new()


func _init(root: Node3D, catalog: ItemCatalog, settings: ClientPresentationSettings) -> void:
	_root = root
	_catalog = catalog
	_settings = settings
	_mesh.size = Vector3.ONE * settings.world_item_marker_size_m
	_material.albedo_color = settings.world_item_marker_color


## Rebuilds the compact MultiMeshes when item or ground visuals change.
func sync(world_items: Dictionary, focus: Vector3 = Vector3.ZERO, surface_height: Callable = Callable()) -> void:
	if not is_instance_valid(_root):
		return
	_focus = focus
	_entries.clear()
	_ids.clear()
	_transforms.clear()
	for item_id: Variant in world_items:
		if typeof(item_id) == TYPE_STRING and _is_drawable(world_items[item_id]) and (not shows.is_valid() or bool(shows.call((world_items[item_id] as Dictionary)[ClientWorldState.KEY_POSITION]))):
			_entries[item_id] = (world_items[item_id] as Dictionary).duplicate()
			_ids.append(item_id)
	_ids.sort()
	_heights.clear()
	for batch: MultiMeshInstance3D in _batches:
		batch.free()
	_batches.clear()
	var asset_by_definition: Dictionary[String, String] = {}
	var ids_by_asset: Dictionary[String, PackedStringArray] = {}
	for item_id: String in _ids:
		var definition_id: String = str(_entries[item_id][ClientWorldState.KEY_DEFINITION_ID])
		if not asset_by_definition.has(definition_id):
			var exact: String = StyleAModels.item_asset_for(definition_id)
			asset_by_definition[definition_id] = _representative_shape(definition_id) if exact.is_empty() else exact
		var asset: String = asset_by_definition[definition_id]
		if not ids_by_asset.has(asset):
			ids_by_asset[asset] = PackedStringArray()
		ids_by_asset[asset].append(item_id)
	_piece_poses.clear()
	for asset: String in ids_by_asset:
		var imported: Mesh = StyleAModels.mesh_for(asset) if not asset.is_empty() else null
		var mesh: Mesh = imported if imported != null else _mesh
		var asset_name: String = asset.trim_prefix(StyleAModels.ITEM_DIRECTORY)
		var body_pose: Transform3D = StyleAModels.body_transform(mesh, Vector3.ZERO)
		var bounds: AABB = mesh.get_aabb()
		var height: float = bounds.size.y
		if asset_name != asset and (_is_melee(asset_name) or asset_name.begins_with(GUN_PREFIX)):
			var lying: Basis = GROUND_WEAPON_BASIS if _is_melee(asset_name) else GROUND_GUN_BASIS
			body_pose = _ground_weapon_pose(bounds, lying)
			height = (body_pose * bounds).size.y
		var poses: Array[Transform3D] = []
		for item_id: String in ids_by_asset[asset]:
			var position: Vector3 = _entries[item_id][ClientWorldState.KEY_POSITION]
			_transforms[item_id] = StyleAModels.body_transform(_mesh, position)
			var lift: float = float(surface_height.call(position)) if imported != null and surface_height.is_valid() else 0.0
			var ground: Vector3 = GroundHeight.lifted(position) + Vector3.UP * lift
			var attachments: PackedStringArray = ItemInstance.attachments_of(_entries[item_id])
			if imported != null and asset_name.begins_with(GUN_PREFIX) and not attachments.is_empty():
				var pieces: Array[Array] = _pieces_with(asset_name, attachments)
				var whole: AABB = pieces[0][1] * (pieces[0][0] as Mesh).get_aabb()
				for piece: Array in pieces:
					whole = whole.merge(piece[1] * (piece[0] as Mesh).get_aabb())
				var fitted_pose: Transform3D = _ground_weapon_pose(whole, GROUND_GUN_BASIS)
				_heights[item_id] = lift + (fitted_pose * whole).size.y
				fitted_pose.origin += ground
				for piece: Array in pieces:
					(_piece_poses.get_or_add(piece[0], []) as Array).append(fitted_pose * (piece[1] as Transform3D))
				continue
			var pose: Transform3D = body_pose
			pose.origin += ground
			poses.append(pose)
			_heights[item_id] = lift + height
		if not poses.is_empty():
			_add_batch(mesh, poses, asset_name, _material if imported == null else null)
	for piece: Mesh in _piece_poses:
		var poses: Array[Transform3D] = []
		poses.assign(_piece_poses[piece])
		_add_batch(piece, poses, "pieces", null)
	_update_labels()


func _add_batch(mesh: Mesh, poses: Array[Transform3D], batch_name: String, material: Material) -> void:
	var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
	batch.name = BATCH_NODE if _batches.is_empty() else BATCH_NODE + "_" + batch_name
	batch.multimesh = StyleAModels.make_batch(mesh, poses)
	batch.material_override = material
	_root.add_child(batch)
	_batches.append(batch)


## The gun and what is on it: rows [Mesh, Transform3D in the space of the gun]. A
## lamp or a laser is off without a hand.
func _pieces_with(firearm_id: String, attachments: PackedStringArray) -> Array[Array]:
	var key: String = firearm_id + "|" + ",".join(attachments)
	if not _fitted.has(key):
		var gun: Node3D = StyleAActor.firearm_model(firearm_id)
		GunAttachments.put_on(gun, attachments)
		var body: MeshInstance3D = GunParts.mesh_of(gun)
		var cut: Array[Mesh] = []
		if GunAttachments.has_magazine(attachments):
			cut = GunParts.cut(firearm_id, body.mesh)
		var rows: Array[Array] = []
		if cut.size() > 1 and cut[1] != null:
			for index: int in cut.size():
				if cut[index] != null:
					rows.append([cut[index], GunAttachments.in_gun(gun, body) * (GunParts.lengthened(cut[1]) if index == 1 else Transform3D.IDENTITY)])
		else:
			rows.append([body.mesh, GunAttachments.in_gun(gun, body)])
		for node: Node in gun.find_children("*", "MeshInstance3D", true, false):
			if node != body:
				rows.append([(node as MeshInstance3D).mesh, GunAttachments.in_gun(gun, node as Node3D)])
		gun.free()
		_fitted[key] = rows
	return _fitted[key]


## Lays a held model flat (`lying`) and centres its bounds on the ground position.
static func _ground_weapon_pose(bounds: AABB, lying: Basis = GROUND_WEAPON_BASIS) -> Transform3D:
	var flat: AABB = Transform3D(lying, Vector3.ZERO) * bounds
	var center: Vector3 = flat.get_center()
	return Transform3D(lying, Vector3(-center.x, -flat.position.y, -center.z))


func _is_melee(definition_id: String) -> bool:
	return definition_id.begins_with("melee_") or definition_id == "dev_melee_pipe"


func _representative_shape(definition_id: String) -> String:
	if definition_id.begins_with("canned_") or definition_id in ["soda", "energy_drink"]:
		return "item_can"
	if definition_id in BLADE_ITEMS:
		return "item_blade"
	if definition_id in AXE_ITEMS:
		return "item_axe"
	if definition_id.contains("_bat") and not definition_id.ends_with("_baton"):
		return "item_bat"
	if _is_melee(definition_id):
		return "item_pipe"
	var definition: ItemDefinition = _catalog.get_definition(definition_id) if _catalog != null else null
	if definition == null:
		return ""
	if definition.stops_bleeding():
		return "item_bandage"
	if definition.cures_infection or definition.consume_thirst_reduction > definition.consume_hunger_reduction:
		return "item_bottle"
	if definition.consume_hunger_reduction > 0.0:
		return "item_ration"
	return ""


## Updates distance-limited labels without touching the body MultiMesh.
func update_focus(focus: Vector3) -> void:
	if focus.distance_squared_to(_focus) < 0.0625:
		return
	_focus = focus
	_update_labels()


func marker_count() -> int:
	return _ids.size()


func body_instance_count() -> int:
	var total: int = 0
	for batch: MultiMeshInstance3D in _batches:
		total += batch.multimesh.instance_count
	return total


func label_count() -> int:
	return _labels.size()


func has_marker(item_instance_id: String) -> bool:
	return _entries.has(item_instance_id)


func transform_of(item_instance_id: String) -> Transform3D:
	return _transforms.get(item_instance_id, Transform3D())


func label_of(item_instance_id: String) -> Label3D:
	var anchor: Node3D = _labels.get(item_instance_id, null)
	return anchor.get_node(LABEL_NODE) as Label3D if anchor != null else null


func _update_labels() -> void:
	var max_distance_sq: float = _settings.world_item_label_distance_m * _settings.world_item_label_distance_m
	var candidates: Array[Dictionary] = []
	for item_id: String in _ids:
		var position: Vector3 = _entries[item_id][ClientWorldState.KEY_POSITION]
		var distance_sq: float = position.distance_squared_to(_focus)
		if distance_sq <= max_distance_sq:
			candidates.append({"id": item_id, "distance_sq": distance_sq})
	candidates.sort_custom(_label_candidate_before)
	var shown_count: int = mini(candidates.size(), _settings.world_item_label_max_count)
	var shown: Dictionary[String, bool] = {}
	for index: int in range(shown_count):
		shown[str(candidates[index]["id"])] = true
	for item_id: String in _labels.keys():
		if not shown.has(item_id):
			_labels[item_id].free()
			_labels.erase(item_id)
	for index: int in range(shown_count):
		var item_id: String = str(candidates[index]["id"])
		var entry: Dictionary = _entries[item_id]
		var position: Vector3 = entry[ClientWorldState.KEY_POSITION]
		var anchor: Node3D = _labels.get(item_id, null)
		if anchor == null:
			anchor = _make_label(item_id)
			_root.add_child(anchor)
			_labels[item_id] = anchor
		anchor.position = GroundHeight.lifted(position)
		var label: Label3D = anchor.get_node(LABEL_NODE) as Label3D
		label.text = ClientPresentationFormatter.world_item_label(entry, _catalog)
		label.position.y = maxf(_heights[item_id], _settings.world_item_marker_size_m) + _settings.world_item_label_margin_m


func _label_candidate_before(a: Dictionary, b: Dictionary) -> bool:
	var a_distance: float = float(a["distance_sq"])
	var b_distance: float = float(b["distance_sq"])
	if not is_equal_approx(a_distance, b_distance):
		return a_distance < b_distance
	return str(a["id"]) < str(b["id"])


func _is_drawable(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var position: Variant = (entry as Dictionary).get(ClientWorldState.KEY_POSITION, null)
	return typeof(position) == TYPE_VECTOR3 and (position as Vector3).is_finite() and not ClientPresentationFormatter.world_item_label(entry as Dictionary, _catalog).is_empty()


func _make_label(item_id: String) -> Node3D:
	var anchor: Node3D = Node3D.new()
	anchor.name = MARKER_PREFIX + item_id
	var label: Label3D = Label3D.new()
	label.layers = ScopeView.LABEL_LAYERS
	label.name = LABEL_NODE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = _settings.world_item_label_pixel_size
	label.font_size = _settings.world_item_label_font_size
	label.modulate = _settings.world_item_label_color
	anchor.add_child(label)
	return anchor
