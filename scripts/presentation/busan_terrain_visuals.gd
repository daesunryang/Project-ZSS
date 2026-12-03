class_name BusanTerrainVisuals
extends RefCounted
## What a client draws of the real Busan map (busan-phase0,
## notes/busan-phase0.md "2026-12-03 화면"). TerrainVisuals hands every
## cell of a Busan world to build_cell() instead of drawing it itself; on
## the procedural map nothing of this class is used. Presentation only.
## Geometry: BusanTerrainGeometry. Looks: BusanPresentationSettings.
##
## Per drawn cell (all without shadows, nothing transparent):
##   - "TerrainFlat_<cell id>": ONE mesh of the ground at its heights with
##     one small colour texture (streets, alleys, paths, steps, sand,
##     pavement, grass, forest), a vertex per tile corner in a cell people
##     walk in and one per 5 m in the backdrop margin; a second and third
##     surface (flat) only in a cell with water or bridges;
##   - under it "BusanBoxes": ONE MultiMesh of boxes for the slabs of
##     steps, the retaining walls and the boards of shop signs;
##   - under it "BusanShells": ONE MultiMesh of boxes, one for every
##     rectangle of every building of the cell (windows by a shader): near
##     the player the storeys above the first (nothing for a building of
##     one storey), far from the player the whole building from the ground
##     up, because the structures of its first storey are known only near
##     the player (BSN-22);
##   - "TerrainTrees_<cell id>": the trees, as on the procedural map, each
##     standing on the ground.
## Besides: "BusanSigns", at most `sign_pool_size` Label3D for the whole
## map: the texts of the signs nearest to the local player.
##
## Because the nodes of a cell hang under its ground mesh, TerrainVisuals
## frees them with it; this class notices and forgets the cell.
##
## Seeing the player: the shell of the building the player stands in is
## taken away (like its roof, BuildingDecorVisuals), and every shell is cut
## open around the line from the camera to the player (shader, opaque).

const BOXES_NODE: String = "BusanBoxes"
const SHELLS_NODE: String = "BusanShells"
const SIGNS_NODE: String = "BusanSigns"
const SIGN_PREFIX: String = "BusanSign_"
const UNIT_BOX: Vector3 = Vector3.ONE
## Where the shells are cut open around: this high above the player's feet.
const FOCUS_HEIGHT_M: float = 1.0
## Free space between a sign's board and its text.
const SIGN_TEXT_CLEARANCE_M: float = 0.012
## The signs with text are chosen again when the player moved this far.
const SIGN_REFRESH_M: float = 1.0
const HIDDEN_SCALE: Vector3 = Vector3.ZERO
const PARAM_WINDOW: StringName = &"window_color"
const PARAM_ROOF: StringName = &"roof_color"
const PARAM_BAY: StringName = &"bay_m"
const PARAM_FOCUS: StringName = &"focus_position"
const PARAM_CUTOUT: StringName = &"cutout_radius"
## How many different widths the boxes of buildings have (shell_nudge_m).
const SHELL_NUDGE_STEPS: int = 5
const SHELL_SHADER: String = """shader_type spatial;
// Upper storeys of a building of the Busan map: one unit box per instance.
// INSTANCE_CUSTOM: x storeys, y width (m), z depth (m).
uniform vec3 window_color : source_color = vec3(0.17, 0.21, 0.27);
uniform vec3 roof_color : source_color = vec3(0.34, 0.34, 0.35);
uniform float bay_m = 2.4;
uniform vec3 focus_position = vec3(0.0);
uniform float cutout_radius = 0.0;
varying vec3 local_position;
varying vec3 local_normal;
varying vec3 extent;

void vertex() {
	local_position = VERTEX + vec3(0.5);
	local_normal = NORMAL;
	extent = INSTANCE_CUSTOM.xyz;
}

void fragment() {
	if (cutout_radius > 0.0) {
		vec3 focus_view = (VIEW_MATRIX * vec4(focus_position, 1.0)).xyz;
		if (focus_view.z < 0.0 && VERTEX.z > focus_view.z) {
			vec2 offset = VERTEX.xy / -VERTEX.z - focus_view.xy / -focus_view.z;
			if (dot(offset, offset) < cutout_radius * cutout_radius) {
				discard;
			}
		}
	}
	// The colour of an instance arrives as it was written (sRGB): make it
	// linear, as the colours of the uniforms are.
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	if (local_normal.y > 0.5) {
		color = roof_color;
	} else if (local_normal.y > -0.5) {
		bool faces_x = abs(local_normal.x) > 0.5;
		float run = faces_x ? extent.z : extent.y;
		float across = faces_x ? local_position.z : local_position.x;
		float bays = max(round(run / bay_m), 1.0);
		float rows = max(extent.x, 1.0);
		float u = fract(across * bays);
		float v = fract(local_position.y * rows);
		// Soft edges as wide as a pixel, and the mean colour where a bay
		// or a storey is smaller than two pixels (no shimmer far away or
		// along a wall seen from its end).
		float du = max(fwidth(across * bays), 0.0001);
		float dv = max(fwidth(local_position.y * rows), 0.0001);
		float window_u = smoothstep(0.16 - du, 0.16 + du, u) * (1.0 - smoothstep(0.84 - du, 0.84 + du, u));
		float window_v = smoothstep(0.3 - dv, 0.3 + dv, v) * (1.0 - smoothstep(0.76 - dv, 0.76 + dv, v));
		window_u = mix(window_u, 0.68, clamp(du * 2.0 - 0.5, 0.0, 1.0));
		window_v = mix(window_v, 0.46, clamp(dv * 2.0 - 0.5, 0.0, 1.0));
		color = mix(color, window_color, window_u * window_v);
	}
	ALBEDO = color;
	ROUGHNESS = 0.92;
}
"""


## One box of a building: where it is in its cell's MultiMesh.
class ShellSlot:
	extends RefCounted
	var batch: MultiMesh = null
	var index: int = 0
	## Near the player: the storeys above the first (no size for a building
	## of one storey).
	var pose: Transform3D = Transform3D.IDENTITY
	var data: Color = Color()
	## Far from the player: the whole building from the ground up.
	var far_pose: Transform3D = Transform3D.IDENTITY
	var far_data: Color = Color()
	## True for a building with storeys above the first.
	var upper: bool = false
	## The cells the building reaches into, low and high (both included).
	var cell_low: Vector2i = Vector2i.ZERO
	var cell_high: Vector2i = Vector2i.ZERO
	## What is shown now.
	var far: bool = false
	var hidden: bool = false
	## The tiles the building covers (world tiles).
	var footprint: Rect2i = Rect2i()
	var definition: MapBuildingDefinition = null


## What was drawn for one cell.
class CellLook:
	extends RefCounted
	var ground: MeshInstance3D = null
	var walkable: bool = false
	var vertex_count: int = 0
	var triangle_count: int = 0
	var texture_side: int = 0
	var step_boxes: int = 0
	var wall_boxes: int = 0
	var sign_boards: int = 0
	## Boxes of the buildings (instances of "BusanShells"), and how many of
	## them have storeys above the first.
	var shell_boxes: int = 0
	var upper_shells: int = 0
	var shells: Array[ShellSlot] = []
	var signs: Array[BusanTerrainGeometry.SignPlace] = []
	## Draw items of this class's nodes for the cell (mesh surfaces and
	## MultiMeshes; the trees' MultiMesh counts one per surface of its mesh).
	var draw_items: int = 0


var _settings: BusanPresentationSettings = null
var _cells: Dictionary[Vector2i, CellLook] = {}
var _box_mesh: BoxMesh = null
var _box_material: StandardMaterial3D = null
var _shell_material: ShaderMaterial = null
var _water_material: StandardMaterial3D = null
var _bridge_material: StandardMaterial3D = null
var _sign_root: Node3D = null
var _sign_labels: Array[Label3D] = []
var _signs_stale: bool = true
var _sign_focus: Vector3 = Vector3.INF
var _hidden: Array[ShellSlot] = []
var _hidden_tile: Vector2i = Vector2i.MAX
var _hidden_stale: bool = true
var _module_m: float = 1.0
var _cell_m: float = 0.0
## The cell the far boxes were chosen for.
var _far_center: Vector2i = Vector2i.MAX
var _far_stale: bool = true


## `settings`: null = the shipped ones, loaded when a Busan cell is first drawn.
func _init(settings: BusanPresentationSettings = null) -> void:
	_settings = settings


## True for the generator of a Busan world: its cells are drawn here.
func handles(generator: ProceduralMapGenerator) -> bool:
	return generator is BusanMapGenerator


func settings() -> BusanPresentationSettings:
	if _settings == null:
		_settings = BusanPresentationSettings.load_or_default()
	return _settings


## Draws one cell under `root` and says what was drawn in `visual` (its
## nodes are freed by TerrainVisuals, with everything that hangs under the
## ground mesh). A cell no pack has gets nothing.
func build_cell(root: Node3D, cell: Vector2i, generator: BusanMapGenerator, visual: TerrainVisuals.CellVisual, looks: TerrainPresentationSettings, tree_mesh: Mesh) -> TerrainVisuals.CellVisual:
	var terrain: BusanCellTerrain = generator.terrain_of(cell) as BusanCellTerrain
	if terrain == null or terrain.surface.is_empty() or terrain.corner_height_cm.is_empty():
		return visual
	var tuning: BusanPresentationSettings = settings()
	var size: int = terrain.tiles_per_cell
	var cell_m: float = generator.cell_size_m()
	var module_m: float = cell_m / float(size)
	_module_m = module_m
	_cell_m = cell_m
	var origin: Vector3 = TerrainPresentation.cell_origin(cell, cell_m)
	var cell_id: String = WorldCellGrid.id_of(cell)
	var look: CellLook = CellLook.new()
	look.walkable = terrain.walkable
	# The ground.
	var step: int = 1 if terrain.walkable else tuning.backdrop_step_tiles
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BusanTerrainGeometry.ground_arrays(terrain, module_m, step))
	mesh.surface_set_material(0, _ground_material(terrain, tuning))
	look.vertex_count = BusanTerrainGeometry.ground_vertex_count(size, step)
	look.triangle_count = BusanTerrainGeometry.ground_triangle_count(size, step)
	look.texture_side = BusanTerrainGeometry.texture_side(terrain, tuning)
	look.draw_items = 1
	visual.tinted = true
	visual.quad_count = 1
	for index: int in range(size * size):
		if BusanMapPack.is_way(terrain.surface[index]):
			visual.road_tiles += 1
	if terrain.has_river():
		_prepare_water(looks)
		var water: Array[Rect2i] = TerrainPresentation.kind_rects(terrain.river, size, ProceduralCellTerrain.WATER)
		var bridges: Array[Rect2i] = TerrainPresentation.kind_rects(terrain.river, size, ProceduralCellTerrain.BRIDGE)
		visual.water_tiles = TerrainPresentation.rects_area(water)
		visual.bridge_tiles = TerrainPresentation.rects_area(bridges)
		look.draw_items += _add_flat(mesh, water, module_m, looks.water_height_m, _water_material)
		look.draw_items += _add_flat(mesh, bridges, module_m, looks.bridge_height_m, _bridge_material)
		visual.quad_count += water.size() + bridges.size()
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = TerrainVisuals.FLAT_PREFIX + cell_id
	ground.mesh = mesh
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position = origin
	root.add_child(ground)
	visual.flat = ground
	look.ground = ground
	# Steps, retaining walls, sign boards: one batch of boxes.
	var boxes: Array[Transform3D] = []
	var tints: PackedColorArray = []
	if terrain.walkable:
		for box: Transform3D in BusanTerrainGeometry.step_boxes(terrain, module_m, tuning):
			boxes.append(box)
			tints.append(tuning.step_color)
		look.step_boxes = boxes.size()
		for box: Transform3D in BusanTerrainGeometry.wall_boxes(terrain, module_m, tuning):
			boxes.append(box)
			tints.append(tuning.wall_color)
		look.wall_boxes = boxes.size() - look.step_boxes
		_add_buildings(look, generator, cell, origin, module_m, tuning, boxes, tints)
	if not boxes.is_empty():
		_prepare_boxes()
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = BOXES_NODE
		batch.multimesh = StyleAModels.make_batch(_box_mesh, boxes, tints)
		batch.material_override = _box_material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.add_child(batch)
		look.draw_items += 1
	# Trees stand on the ground.
	visual.tree_count = terrain.trees.size()
	if visual.tree_count > 0 and tree_mesh != null:
		var trees: MultiMesh = MultiMesh.new()
		trees.transform_format = MultiMesh.TRANSFORM_3D
		trees.mesh = tree_mesh
		trees.instance_count = visual.tree_count
		for index: int in range(visual.tree_count):
			trees.set_instance_transform(index, BusanTerrainGeometry.tree_transform(terrain, terrain.trees[index], module_m, looks.tree_scale_min, looks.tree_scale_max))
		visual.trees = MultiMeshInstance3D.new()
		visual.trees.name = TerrainVisuals.TREES_PREFIX + cell_id
		visual.trees.multimesh = trees
		visual.trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if looks.trees_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.trees.position = origin
		root.add_child(visual.trees)
		look.draw_items += tree_mesh.get_surface_count()
	_cells[cell] = look
	_signs_stale = true
	_hidden_stale = true
	_far_stale = true
	return visual


## Keeps what follows the local player current: which shell is taken away,
## where the shells are cut open, which signs have text. `focus`: the
## player's position as the rules know it (y = 0 ground).
func update(root: Node3D, focus: Vector3) -> void:
	if _cells.is_empty():
		return
	_forget_freed()
	if _shell_material != null:
		_shell_material.set_shader_parameter(PARAM_FOCUS, GroundHeight.lifted(focus) + Vector3.UP * FOCUS_HEIGHT_M)
	_update_far(focus)
	_update_hidden(focus)
	_update_signs(root, focus)


## Forgets every cell (TerrainVisuals freed them all) and takes the texts
## of the signs away.
func clear() -> void:
	_cells.clear()
	_hidden.clear()
	_hidden_stale = true
	_far_stale = true
	_far_center = Vector2i.MAX
	_signs_stale = true
	_sign_focus = Vector3.INF
	for label: Label3D in _sign_labels:
		if is_instance_valid(label):
			label.visible = false


# ------------------------------------------------------------ reading (tests, reports)

func cell_count() -> int:
	return _cells.size()


## What was drawn for a cell, or null.
func look_of(cell: Vector2i) -> CellLook:
	return _cells.get(cell, null)


## Signs that show their text now.
func sign_text_count() -> int:
	var shown: int = 0
	for label: Label3D in _sign_labels:
		if is_instance_valid(label) and label.visible:
			shown += 1
	return shown


## The texts of the signs that are shown now.
func sign_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for label: Label3D in _sign_labels:
		if is_instance_valid(label) and label.visible:
			texts.append(label.text)
	return texts


## Boxes of buildings that are drawn from the ground up now.
func far_box_count() -> int:
	var total: int = 0
	for cell: Vector2i in _cells:
		for slot: ShellSlot in _cells[cell].shells:
			if slot.far:
				total += 1
	return total


## The id of the building whose shell is taken away ("" = none).
func hidden_shell_id() -> String:
	return _hidden[0].definition.building_id if not _hidden.is_empty() else ""


# ------------------------------------------------------------ building

## The storey shells and sign boards of the buildings of a cell.
func _add_buildings(look: CellLook, generator: BusanMapGenerator, cell: Vector2i, origin: Vector3, module_m: float, tuning: BusanPresentationSettings, boxes: Array[Transform3D], tints: PackedColorArray) -> void:
	var plan: ProceduralCellPlan = generator.plan_cell(cell)
	if plan == null or plan.buildings.is_empty():
		return
	var tints_of_shells: PackedColorArray = []
	var size: int = roundi(_cell_m / module_m)
	for building: ProceduralBuilding in plan.buildings:
		var definition: MapBuildingDefinition = building.definition
		if definition == null:
			continue
		var pad_m: float = generator.tile_height_m(definition.origin_tile)
		var levels: int = generator.levels_of(building)
		var storeys: int = BusanTerrainGeometry.shell_storeys(levels, tuning)
		var near: Array[Transform3D] = BusanTerrainGeometry.shell_boxes(definition, levels, pad_m, module_m, Vector2(origin.x, origin.z), tuning)
		var far: Array[Transform3D] = BusanTerrainGeometry.far_boxes(definition, levels, pad_m, module_m, Vector2(origin.x, origin.z), tuning)
		var tint: Color = tuning.shell_color_of(BuildingDecorLayout.profile_of(definition, building.archetype_id), definition.building_id)
		var footprint: Rect2i = building.footprint()
		var nudge: float = float(posmod(definition.building_id.hash() / 7, SHELL_NUDGE_STEPS)) * tuning.shell_nudge_m
		for part: int in range(far.size()):
			far[part] = _narrower(far[part], nudge)
			if part < near.size():
				near[part] = _narrower(near[part], nudge)
			var slot: ShellSlot = ShellSlot.new()
			slot.index = look.shells.size()
			slot.upper = part < near.size()
			slot.far_pose = far[part]
			var extent: Vector3 = far[part].basis.get_scale()
			slot.far_data = Color(float(storeys + 1), extent.x, extent.z, 0.0)
			slot.pose = near[part] if slot.upper else Transform3D(Basis.from_scale(HIDDEN_SCALE), far[part].origin)
			slot.data = Color(float(storeys), extent.x, extent.z, 0.0)
			slot.footprint = footprint
			slot.cell_low = Vector2i(floori(float(footprint.position.x) / float(size)), floori(float(footprint.position.y) / float(size)))
			slot.cell_high = Vector2i(floori(float(footprint.end.x - 1) / float(size)), floori(float(footprint.end.y - 1) / float(size)))
			slot.definition = definition
			look.shells.append(slot)
			tints_of_shells.append(tint)
			if slot.upper:
				look.upper_shells += 1
		var text: String = generator.sign_of(building)
		if not text.is_empty():
			var place: BusanTerrainGeometry.SignPlace = BusanTerrainGeometry.sign_place(definition, text, pad_m, module_m, tuning)
			look.signs.append(place)
			var board: Transform3D = BusanTerrainGeometry.sign_board(place, tuning)
			board.origin -= origin
			boxes.append(board)
			tints.append(place.board_color)
			look.sign_boards += 1
	look.shell_boxes = look.shells.size()
	if look.shells.is_empty():
		return
	_prepare_boxes()
	_prepare_shells(tuning)
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = _box_mesh
	batch.instance_count = look.shells.size()
	for slot: ShellSlot in look.shells:
		slot.batch = batch
		batch.set_instance_color(slot.index, tints_of_shells[slot.index])
		_show(slot)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = SHELLS_NODE
	node.multimesh = batch
	node.material_override = _shell_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	look.ground.add_child(node)
	look.draw_items += 1


## The same box, `by_m` narrower along x and z.
static func _narrower(box: Transform3D, by_m: float) -> Transform3D:
	var size: Vector3 = box.basis.get_scale()
	return Transform3D(Basis.from_scale(Vector3(maxf(size.x - by_m, 0.0), size.y, maxf(size.z - by_m, 0.0))), box.origin)


## Gives a box of a building the pose it has now: nothing while the player
## stands in the building, the whole building while it is far, otherwise
## its upper storeys.
func _show(slot: ShellSlot) -> void:
	if slot.batch == null:
		return
	if slot.hidden:
		slot.batch.set_instance_transform(slot.index, Transform3D(Basis.from_scale(HIDDEN_SCALE), slot.far_pose.origin))
		return
	slot.batch.set_instance_transform(slot.index, slot.far_pose if slot.far else slot.pose)
	slot.batch.set_instance_custom_data(slot.index, slot.far_data if slot.far else slot.data)


func _ground_material(terrain: BusanCellTerrain, tuning: BusanPresentationSettings) -> StandardMaterial3D:
	var side: int = BusanTerrainGeometry.texture_side(terrain, tuning)
	var image: Image = Image.create_from_data(side, side, false, Image.FORMAT_RGB8, BusanTerrainGeometry.ground_image_bytes(terrain, tuning))
	image.generate_mipmaps()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.texture_repeat = false
	material.roughness = 1.0
	material.metallic_specular = 0.0
	return material


func _add_flat(mesh: ArrayMesh, rects: Array[Rect2i], module_m: float, height_m: float, material: StandardMaterial3D) -> int:
	if rects.is_empty():
		return 0
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, TerrainPresentation.quad_arrays(rects, module_m, height_m))
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return 1


func _prepare_water(looks: TerrainPresentationSettings) -> void:
	if _water_material != null:
		return
	_water_material = StandardMaterial3D.new()
	_water_material.albedo_color = looks.water_color
	_water_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bridge_material = StandardMaterial3D.new()
	_bridge_material.albedo_color = looks.bridge_color
	_bridge_material.cull_mode = BaseMaterial3D.CULL_DISABLED


func _prepare_boxes() -> void:
	if _box_mesh != null:
		return
	_box_mesh = BoxMesh.new()
	_box_mesh.size = UNIT_BOX
	_box_material = StandardMaterial3D.new()
	_box_material.vertex_color_use_as_albedo = true
	# The colours of the settings are sRGB, like every other colour drawn.
	_box_material.vertex_color_is_srgb = true
	_box_material.roughness = 1.0
	_box_material.metallic_specular = 0.0


func _prepare_shells(tuning: BusanPresentationSettings) -> void:
	if _shell_material != null:
		return
	var shader: Shader = Shader.new()
	shader.code = SHELL_SHADER
	_shell_material = ShaderMaterial.new()
	_shell_material.shader = shader
	_shell_material.set_shader_parameter(PARAM_WINDOW, tuning.shell_window_color)
	_shell_material.set_shader_parameter(PARAM_ROOF, tuning.shell_roof_color)
	_shell_material.set_shader_parameter(PARAM_BAY, tuning.shell_bay_m)
	_shell_material.set_shader_parameter(PARAM_CUTOUT, tuning.shell_cutout_radius)


# ------------------------------------------------------------ following the player

func _forget_freed() -> void:
	var gone: Array[Vector2i] = []
	for cell: Vector2i in _cells:
		if not is_instance_valid(_cells[cell].ground):
			gone.append(cell)
	if gone.is_empty():
		return
	for cell: Vector2i in gone:
		_cells.erase(cell)
	_hidden.clear()
	_hidden_stale = true
	_far_stale = true
	_signs_stale = true


## Draws the buildings far from the player from the ground up (BSN-22): a
## building one of whose cells is `shell_far_from_cells` or more cells from
## the player's cell (the larger of the two differences).
func _update_far(focus: Vector3) -> void:
	if _cell_m <= 0.0:
		return
	var center: Vector2i = Vector2i(floori(focus.x / _cell_m), floori(focus.z / _cell_m))
	if center == _far_center and not _far_stale:
		return
	_far_center = center
	_far_stale = false
	var from: int = settings().shell_far_from_cells
	for cell: Vector2i in _cells:
		for slot: ShellSlot in _cells[cell].shells:
			var distance: int = maxi(maxi(absi(slot.cell_low.x - center.x), absi(slot.cell_high.x - center.x)), maxi(absi(slot.cell_low.y - center.y), absi(slot.cell_high.y - center.y)))
			var far: bool = distance >= from
			if far != slot.far:
				slot.far = far
				_show(slot)


## Takes away the shell of the building the player stands in.
func _update_hidden(focus: Vector3) -> void:
	var tile: Vector2i = Vector2i(floori(focus.x / _module_m), floori(focus.z / _module_m))
	if tile == _hidden_tile and not _hidden_stale:
		return
	_hidden_tile = tile
	_hidden_stale = false
	var inside: Array[ShellSlot] = []
	for cell: Vector2i in _cells:
		for slot: ShellSlot in _cells[cell].shells:
			if slot.footprint.has_point(tile) and slot.definition.has_tile(tile - slot.definition.origin_tile):
				inside.append(slot)
		if not inside.is_empty():
			# Every part of that one building is in this cell's batch.
			break
	for slot: ShellSlot in _hidden:
		if not inside.has(slot):
			slot.hidden = false
			_show(slot)
	for slot: ShellSlot in inside:
		if not _hidden.has(slot):
			slot.hidden = true
			_show(slot)
	_hidden = inside


## Gives the nearest signs within reach their text.
func _update_signs(root: Node3D, focus: Vector3) -> void:
	var tuning: BusanPresentationSettings = settings()
	if tuning.sign_pool_size <= 0:
		return
	if not _signs_stale and focus.distance_squared_to(_sign_focus) < SIGN_REFRESH_M * SIGN_REFRESH_M:
		return
	_signs_stale = false
	_sign_focus = focus
	var reach: float = tuning.sign_text_distance_m * tuning.sign_text_distance_m
	var near: Array[Dictionary] = []
	for cell: Vector2i in _cells:
		for place: BusanTerrainGeometry.SignPlace in _cells[cell].signs:
			var distance: float = Vector2(place.anchor.x - focus.x, place.anchor.z - focus.z).length_squared()
			if distance <= reach:
				near.append({"distance": distance, "id": place.building_id, "place": place})
	near.sort_custom(_nearer)
	if near.is_empty() and _sign_labels.is_empty():
		return
	_prepare_signs(root, tuning)
	for index: int in range(_sign_labels.size()):
		var label: Label3D = _sign_labels[index]
		if index >= near.size():
			label.visible = false
			continue
		var place: BusanTerrainGeometry.SignPlace = near[index]["place"]
		label.text = place.text
		var bright: bool = place.board_color.get_luminance() > tuning.sign_bright_board_luminance
		label.modulate = tuning.sign_text_outline_color if bright else tuning.sign_text_color
		label.outline_modulate = tuning.sign_text_color if bright else tuning.sign_text_outline_color
		label.transform = BusanTerrainGeometry.sign_text_transform(place, tuning, SIGN_TEXT_CLEARANCE_M)
		label.visible = true


static func _nearer(a: Dictionary, b: Dictionary) -> bool:
	if a["distance"] != b["distance"]:
		return a["distance"] < b["distance"]
	return str(a["id"]) < str(b["id"])


func _prepare_signs(root: Node3D, tuning: BusanPresentationSettings) -> void:
	if is_instance_valid(_sign_root):
		return
	_sign_labels.clear()
	_sign_root = Node3D.new()
	_sign_root.name = SIGNS_NODE
	root.add_child(_sign_root)
	for index: int in range(tuning.sign_pool_size):
		var label: Label3D = Label3D.new()
		label.name = SIGN_PREFIX + str(index)
		label.font_size = tuning.sign_font_size
		label.pixel_size = tuning.sign_pixel_size
		label.modulate = tuning.sign_text_color
		label.outline_modulate = tuning.sign_text_outline_color
		label.outline_size = tuning.sign_outline_size
		# Opaque: cut out by alpha, never sorted with transparent things.
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.shaded = false
		label.double_sided = false
		label.visible = false
		_sign_root.add_child(label)
		_sign_labels.append(label)
