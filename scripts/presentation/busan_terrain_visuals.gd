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
##     pavement, grass, forest; GROUND_SHADER keeps the borders between
##     them clean), a vertex per tile corner in a cell people
##     walk in and one per 5 m in the backdrop margin; a second and third
##     surface (flat) only in a cell with water or bridges;
##   - under it "BusanBoxes": ONE MultiMesh of boxes for the slabs of
##     steps, the retaining walls, the boards of shop signs and the shop
##     windows beside the doors of the buildings that have a sign;
##   - under it "BusanShells": ONE MultiMesh of boxes, one for every
##     rectangle of every building of the cell (windows by a shader): near
##     the player the storeys above the first (nothing for a building of
##     one storey), far from the player the whole building from the ground
##     up, because the structures of its first storey are known only near
##     the player (BSN-22);
##   - "TerrainTrees_<cell id>": the trees, each standing on the ground:
##     black pines and zelkovas mixed, one batch under the other.
## Besides: "BusanSigns", at most `sign_pool_size` Label3D for the whole
## map: the texts of the signs nearest to the local player. And
## "BusanFarGround": ONE coarse mesh of the ground beyond the drawn cells,
## so that the ground does not end where the drawn cells end.
##
## Because the nodes of a cell hang under its ground mesh, TerrainVisuals
## frees them with it; this class notices and forgets the cell.
##
## Seeing the player: the shell of the building the player stands in is
## taken away (like its roof, BuildingDecorVisuals), and a shell that hides
## the player (the line from the camera to the player passes through its
## box) is cut open around that line (shader, opaque). No other shell is
## cut: a building beside the player is whole.

const BOXES_NODE: String = "BusanBoxes"
const SHELLS_NODE: String = "BusanShells"
const SIGNS_NODE: String = "BusanSigns"
const FAR_GROUND_NODE: String = "BusanFarGround"
const MSEC_PER_SEC: float = 1000.0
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
const PARAM_FRAME: StringName = &"frame_color"
const PARAM_CURTAIN: StringName = &"curtain_color"
const PARAM_CURTAIN_SHARE: StringName = &"curtain_share"
const PARAM_STOREY: StringName = &"storey_m"
const PARAM_WINDOW_SIZE: StringName = &"window_m"
const PARAM_SILL: StringName = &"sill_m"
const PARAM_FRAME_WIDTH: StringName = &"frame_m"
const PARAM_GROUND: StringName = &"ground"
const PARAM_TILES: StringName = &"tiles"
const PARAM_PIXELS_PER_TILE: StringName = &"pixels_per_tile"
const PARAM_TILE_M: StringName = &"tile_m"
## How many different widths the boxes of buildings have (shell_nudge_m).
const SHELL_NUDGE_STEPS: int = 5
## The photo-textured set (StyleAModels.environment_is_pilot, branch
## art-real-busan): the ground is photos by kind of ground, the shells are
## photo walls with windows that lie in the wall, and in place of
## "BusanBoxes" a cell has "BusanKit": ONE mesh of modelled details
## (BusanKitCell), with more of them in the cells around the player.
const KIT_NODE: String = "BusanKit"
const SHELL_SHADER_REAL: Shader = preload("res://assets/shaders/busan_shell_real.gdshader")
const GROUND_SHADER_REAL: Shader = preload("res://assets/shaders/busan_ground_real.gdshader")
const PARAM_PART_HIDE: StringName = &"part_hide"
const PARAM_PART_CUT: StringName = &"part_cut"
const PARAM_ROOF_LAYER: StringName = &"roof_layer"
const PARAM_REVEAL_LAYER: StringName = &"reveal_layer"
const PARAM_KIND_LAYER: StringName = &"kind_layer"
const PARAM_KIND_TINT: StringName = &"kind_tint"
const PARAM_FAR_COLOR: StringName = &"far_color"
const SHELL_ROOF_KEY: String = "roof_green"
const SHELL_REVEAL_KEY: String = "plaster"
## A cell this near the player's cell (the larger difference) has the details of BusanKitCell.add_building_detail.
const KIT_NEAR_CELLS: int = 1
const PARTS_PER_PARAMETER: int = 4
const FLAG_STYLE: float = 2.0
const FLAG_KIT_STOREYS: float = 8.0
const GROUND_KINDS: int = 16
## The photo of every kind of ground (BusanTerrainGeometry.GroundKind) and what it is multiplied by.
const GROUND_PHOTOS: Array[String] = ["dirt", "dirt", "asphalt", "asphalt_road", "asphalt_fine", "paver", "concrete", "dirt", "concrete", "dirty_conc", "forest_floor", "grass", "dirt", "dirty_conc", "gravel", "sidewalk"]
## The photo that grows in patches over a kind of ground ("": none).
const GROUND_OVER: Array[String] = ["grass", "", "", "", "", "", "", "", "", "", "", "", "grass", "gravel", "dirt", ""]
const PARAM_KIND_OTHER: StringName = &"kind_other"
const GROUND_PHOTO_TINTS: Array[Color] = [Color(0.95, 0.95, 0.85), Color(0.5, 0.55, 0.55), Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(1.12, 1.12, 1.12), Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(1.55, 1.42, 1.15), Color(0.92, 0.92, 0.92), Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(0.95, 0.95, 0.85), Color(0.9, 0.9, 0.88), Color(0.95, 0.95, 0.95), Color(1.28, 1.28, 1.25)]
## What the ground beyond the drawn cells is the mean of (kinds of ground).
const FAR_KINDS: PackedInt32Array = [BusanTerrainGeometry.GroundKind.GROUND, BusanTerrainGeometry.GroundKind.GROUND, BusanTerrainGeometry.GroundKind.ROAD_MINOR, BusanTerrainGeometry.GroundKind.PAD]
const SHELL_SHADER: String = """shader_type spatial;
// Upper storeys of a building of the Busan map: one unit box per instance.
// INSTANCE_CUSTOM: x storeys, y width (m), z depth (m), w 1 = this box hides
// the player and is cut open around the line from the camera to the player.
uniform vec3 window_color : source_color = vec3(0.25, 0.35, 0.42);
uniform vec3 frame_color : source_color = vec3(0.8, 0.82, 0.8);
uniform vec3 curtain_color : source_color = vec3(0.7, 0.68, 0.6);
uniform vec3 roof_color : source_color = vec3(0.34, 0.34, 0.35);
uniform float bay_m = 2.4;
uniform float storey_m = 2.8;
uniform vec2 window_m = vec2(0.95, 1.1);
uniform float sill_m = 0.9;
uniform float frame_m = 0.07;
uniform float curtain_share = 0.22;
uniform vec3 focus_position = vec3(0.0);
uniform float cutout_radius = 0.0;
varying vec3 local_position;
varying vec3 local_normal;
varying vec4 extent;

float hash_of(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	local_position = VERTEX + vec3(0.5);
	local_normal = NORMAL;
	extent = INSTANCE_CUSTOM;
}

void fragment() {
	if (cutout_radius > 0.0 && extent.w > 0.5) {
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
		// One window a bay and a storey, as large as a window of the first
		// storey (window_m), in a frame, its sill sill_m above the floor.
		vec2 cell = vec2(across * bays, local_position.y * rows);
		vec2 at = fract(cell);
		vec2 pitch = vec2(run / bays, storey_m);
		vec2 half_glass = min(window_m / pitch, vec2(0.86)) * 0.5;
		vec2 half_frame = half_glass + vec2(frame_m) / pitch;
		vec2 middle = vec2(0.5, clamp((sill_m + window_m.y * 0.5) / storey_m, half_frame.y, 1.0 - half_frame.y));
		vec2 off = abs(at - middle);
		// Soft edges as wide as a pixel.
		vec2 soft = max(fwidth(cell), vec2(0.0001));
		vec2 in_glass = vec2(1.0) - smoothstep(half_glass - soft, half_glass + soft, off);
		vec2 in_frame = vec2(1.0) - smoothstep(half_frame - soft, half_frame + soft, off);
		// A pane is brighter toward its top (the sky in it), a little
		// different from the next one, some have a curtain, and a bar runs
		// down its middle.
		// (Whole numbers only: what is carried from the vertices is not exact.)
		float pick = hash_of(floor(cell) + round(vec2(extent.y, extent.z) * 7.0) + vec2(faces_x ? 13.0 : 0.0, round(local_normal.x + local_normal.z)));
		float up = clamp((at.y - middle.y) / max(half_glass.y, 0.0001) * 0.5 + 0.5, 0.0, 1.0);
		vec3 pane = window_color * mix(0.7, 1.3, up) * mix(0.82, 1.12, pick);
		if (fract(pick * 7.0) < curtain_share) {
			pane = mix(pane, curtain_color, 0.75);
		}
		float half_bar = 0.5 * frame_m / pitch.x;
		pane = mix(pane, frame_color, 1.0 - smoothstep(half_bar - soft.x, half_bar + soft.x, off.x));
		vec3 near = mix(mix(color, frame_color, in_frame.x * in_frame.y), pane, in_glass.x * in_glass.y);
		// Where a bay or a storey is smaller than two pixels: the mean
		// colour (no shimmer far away or along a wall seen from its end).
		vec3 mean = mix(color, window_color, 4.0 * half_glass.x * half_glass.y);
		color = mix(near, mean, clamp(max(soft.x, soft.y) * 2.0 - 0.5, 0.0, 1.0));
	}
	ALBEDO = color;
	ROUGHNESS = 0.92;
}
"""
## The ground of a cell: its colour texture read so that the border between
## two kinds of ground is a clean line (BSN-31). The texture has a few
## pixels a tile and the kind of ground of a pixel's tile in its alpha
## (BusanTerrainGeometry.ground_image_bytes). Around a point the four
## nearest tiles are weighed as a plain smooth texture would weigh them,
## and the kind of ground that has more than half of the weight is drawn
## alone: a border runs straight where tiles step along a diagonal, and it
## is as sharp as a pixel. Far away (a tile smaller than a pixel or two) the
## smooth texture with its mipmaps is drawn instead.
const GROUND_SHADER: String = """shader_type spatial;
uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform float tiles = 50.0;
uniform int pixels_per_tile = 2;
// 1.0 when two alphas name one kind of ground.
float same(float a, float b) {
	return step(abs(a - b), 0.02);
}

void fragment() {
	vec2 at = UV * tiles - vec2(0.5);
	vec2 soft = fwidth(at);
	float far = clamp(max(soft.x, soft.y) * 1.5 - 0.5, 0.0, 1.0);
	vec3 color = texture(ground, UV).rgb;
	if (far < 1.0) {
		ivec2 low = ivec2(floor(at));
		vec2 part = at - floor(at);
		ivec2 last = ivec2(int(tiles) - 1);
		vec4 c00 = texelFetch(ground, clamp(low, ivec2(0), last) * pixels_per_tile, 0);
		vec4 c10 = texelFetch(ground, clamp(low + ivec2(1, 0), ivec2(0), last) * pixels_per_tile, 0);
		vec4 c01 = texelFetch(ground, clamp(low + ivec2(0, 1), ivec2(0), last) * pixels_per_tile, 0);
		vec4 c11 = texelFetch(ground, clamp(low + ivec2(1, 1), ivec2(0), last) * pixels_per_tile, 0);
		float w00 = (1.0 - part.x) * (1.0 - part.y);
		float w10 = part.x * (1.0 - part.y);
		float w01 = (1.0 - part.x) * part.y;
		float w11 = part.x * part.y;
		// The weight of the kind of ground of each of the four tiles.
		float s00 = w00 + w10 * same(c10.a, c00.a) + w01 * same(c01.a, c00.a) + w11 * same(c11.a, c00.a);
		float s10 = w10 + w00 * same(c00.a, c10.a) + w01 * same(c01.a, c10.a) + w11 * same(c11.a, c10.a);
		float s01 = w01 + w00 * same(c00.a, c01.a) + w10 * same(c10.a, c01.a) + w11 * same(c11.a, c01.a);
		float s11 = w11 + w00 * same(c00.a, c11.a) + w10 * same(c10.a, c11.a) + w01 * same(c01.a, c11.a);
		float edge = clamp(max(soft.x, soft.y) * 0.75, 0.02, 0.5);
		w00 *= smoothstep(0.5 - edge, 0.5 + edge, s00) + 0.001;
		w10 *= smoothstep(0.5 - edge, 0.5 + edge, s10) + 0.001;
		w01 *= smoothstep(0.5 - edge, 0.5 + edge, s01) + 0.001;
		w11 *= smoothstep(0.5 - edge, 0.5 + edge, s11) + 0.001;
		vec3 sharp = (c00.rgb * w00 + c10.rgb * w10 + c01.rgb * w01 + c11.rgb * w11) / (w00 + w10 + w01 + w11);
		color = mix(sharp, color, far);
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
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
	## The line from the camera to the player passes through it: cut open.
	var cut: bool = false
	## Where it is in the world, grown by `shell_cutout_margin_m`: near the
	## player (no size for a building of one storey) and far from it.
	var box: AABB = AABB()
	var far_box: AABB = AABB()
	## The tiles the building covers (world tiles).
	var footprint: Rect2i = Rect2i()
	var definition: MapBuildingDefinition = null
	## The cell whose batch it is in.
	var cell: Vector2i = Vector2i.ZERO
	## Photo-textured set: its style of windows (BusanBuildingLook.Style) and
	## how many of its storeys above the first have real windows now.
	var style: int = 0
	var kit_storeys: int = 0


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
	## Shop windows, and the boxes they are made of (frames and panes).
	var shop_windows: int = 0
	var shop_window_boxes: int = 0
	## Boxes of the buildings (instances of "BusanShells"), and how many of
	## them have storeys above the first.
	var shell_boxes: int = 0
	var upper_shells: int = 0
	var shells: Array[ShellSlot] = []
	var signs: Array[BusanTerrainGeometry.SignPlace] = []
	## Draw items of this class's nodes for the cell (mesh surfaces and
	## MultiMeshes; the trees' MultiMesh counts one per surface of its mesh).
	var draw_items: int = 0
	## Photo-textured set: the node "BusanKit", what it is made of, its two
	## meshes (few details, and the details of a cell near the player) and
	## which of them is shown.
	var kit: MeshInstance3D = null
	var kit_base: BusanKit.Builder = null
	var kit_buildings: Array[BusanKitCell.Building] = []
	var kit_mesh: ArrayMesh = null
	var kit_mesh_near: ArrayMesh = null
	var kit_near: bool = false
	var kit_triangles: int = 0
	var kit_triangles_near: int = 0


var _settings: BusanPresentationSettings = null
var _cells: Dictionary[Vector2i, CellLook] = {}
var _box_mesh: BoxMesh = null
var _box_material: StandardMaterial3D = null
var _shell_material: ShaderMaterial = null
var _ground_shader: Shader = null
var _generator: BusanMapGenerator = null
var _tiles: int = 0
## The shells that are cut open now, and what they were chosen for.
var _cut: Array[ShellSlot] = []
var _cut_eye: Vector3 = Vector3.INF
var _cut_target: Vector3 = Vector3.INF
var _cut_stale: bool = true
## The building the local player stands in and the ring of its outer walls
## (world x, z), empty outside a building: set_cut_area().
var _cut_area: Rect2 = Rect2()
var _far_ground: MeshInstance3D = null
var _far_material: StandardMaterial3D = null
var _far_ground_center: Vector2i = Vector2i.MAX
var _far_ground_stale: bool = true
var _far_ground_msec: int = 0
## Times the far ground was made since the start.
var far_ground_builds: int = 0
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
## Photo-textured set (see KIT_NODE).
var _pilot: bool = false
var _ground_real: ShaderMaterial = null
var _palette: PackedColorArray = []
var _far_color: Color = Color.GRAY
var _kit_center: Vector2i = Vector2i.MAX
var _kit_stale: bool = true
## Cells whose kit names other buildings as taken away or cut open than it shows.
var _kit_dirty: Dictionary[Vector2i, bool] = {}
## Times a mesh of details near the player was made since the start.
var kit_near_builds: int = 0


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
func build_cell(root: Node3D, cell: Vector2i, generator: BusanMapGenerator, visual: TerrainVisuals.CellVisual, looks: TerrainPresentationSettings, tree_meshes: Array[Mesh]) -> TerrainVisuals.CellVisual:
	var terrain: BusanCellTerrain = generator.terrain_of(cell) as BusanCellTerrain
	if terrain == null or terrain.surface.is_empty() or terrain.corner_height_cm.is_empty():
		return visual
	var tuning: BusanPresentationSettings = settings()
	_pilot = StyleAModels.environment_is_pilot() and RealPilotEnv.opaque_material() != null
	var size: int = terrain.tiles_per_cell
	var cell_m: float = generator.cell_size_m()
	var module_m: float = cell_m / float(size)
	_module_m = module_m
	_cell_m = cell_m
	_generator = generator
	_tiles = size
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
	if terrain.walkable and _pilot:
		look.kit_base = BusanKit.Builder.new()
		var works: Vector2i = BusanKitCell.add_ground_works(look.kit_base, terrain, module_m, tuning)
		look.step_boxes = works.x
		look.wall_boxes = works.y
		_add_buildings(look, generator, terrain, cell, origin, module_m, tuning, boxes, tints)
		boxes.clear()
		for building: BusanKitCell.Building in look.kit_buildings:
			BusanKitCell.add_building(look.kit_base, building)
		look.kit_mesh = look.kit_base.commit()
		look.kit_triangles = look.kit_base.triangle_count()
		if look.kit_mesh != null:
			look.kit = MeshInstance3D.new()
			look.kit.name = KIT_NODE
			look.kit.mesh = look.kit_mesh
			look.kit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ground.add_child(look.kit)
			look.draw_items += 1
		_kit_stale = true
	elif terrain.walkable:
		for box: Transform3D in BusanTerrainGeometry.step_boxes(terrain, module_m, tuning):
			boxes.append(box)
			tints.append(tuning.step_color)
		look.step_boxes = boxes.size()
		for box: Transform3D in BusanTerrainGeometry.wall_boxes(terrain, module_m, tuning):
			boxes.append(box)
			tints.append(tuning.wall_color)
		look.wall_boxes = boxes.size() - look.step_boxes
		_add_buildings(look, generator, terrain, cell, origin, module_m, tuning, boxes, tints)
	if not boxes.is_empty():
		_prepare_boxes()
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = BOXES_NODE
		batch.multimesh = StyleAModels.make_batch(_box_mesh, boxes, tints)
		batch.material_override = _box_material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.add_child(batch)
		look.draw_items += 1
	# Trees stand on the ground, the kinds mixed: a batch a kind.
	visual.tree_count = terrain.trees.size()
	for kind: int in range(tree_meshes.size()):
		var poses: Array[Transform3D] = []
		for tile: int in terrain.trees:
			if BusanTerrainGeometry.tree_kind(terrain, tile, tree_meshes.size()) == kind:
				poses.append(BusanTerrainGeometry.tree_transform(terrain, tile, module_m, looks.tree_scale_min, looks.tree_scale_max))
		if poses.is_empty():
			continue
		var trees: MultiMeshInstance3D = MultiMeshInstance3D.new()
		trees.multimesh = StyleAModels.make_batch(tree_meshes[kind], poses)
		trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if looks.trees_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		look.draw_items += tree_meshes[kind].get_surface_count()
		if visual.trees != null:
			visual.trees.add_child(trees)
			continue
		visual.trees = trees
		trees.name = TerrainVisuals.TREES_PREFIX + cell_id
		trees.position = origin
		root.add_child(trees)
	_cells[cell] = look
	_apply_cut(cell, look)
	_signs_stale = true
	_hidden_stale = true
	_far_stale = true
	_cut_stale = true
	_far_ground_stale = true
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
	if _pilot and RealPilotEnv.parts_material() != null:
		for parts: ShaderMaterial in [RealPilotEnv.parts_material(), RealPilotEnv.parts_cap_material()]:
			parts.set_shader_parameter(PARAM_FOCUS, GroundHeight.lifted(focus) + Vector3.UP * FOCUS_HEIGHT_M)
			parts.set_shader_parameter(PARAM_CUTOUT, settings().shell_cutout_radius)
	_update_far(focus)
	_update_hidden(focus)
	_update_cut(root, focus)
	_update_kit(focus)
	_update_signs(root, focus)
	_update_far_ground(root, focus)


## While the local player stands inside a building (docs/11 §2.22,
## VisionPresenter.cut_area_changed): the building and the ring of its outer
## walls in world metres (x, z); empty outside a building. The details of the
## cells it touches are drawn with RealPilotEnv.parts_cap_material() (a dark
## top where the cutaway cuts a piece), the others as before.
func set_cut_area(area: Rect2) -> void:
	if area == _cut_area:
		return
	_cut_area = area
	_signs_stale = true
	for cell: Vector2i in _cells:
		_apply_cut(cell, _cells[cell])


func _apply_cut(cell: Vector2i, look: CellLook) -> void:
	if look.kit == null or not is_instance_valid(look.kit):
		return
	var material: ShaderMaterial = RealPilotEnv.parts_cap_material() if BuildingDecorVisuals.cell_touches(cell, _cell_m, _cut_area) else null
	if look.kit.material_override != material:
		look.kit.material_override = material


## Forgets every cell (TerrainVisuals freed them all) and takes the texts
## of the signs away.
func clear() -> void:
	_cells.clear()
	_hidden.clear()
	_cut.clear()
	_kit_dirty.clear()
	_kit_stale = true
	_kit_center = Vector2i.MAX
	_cut_stale = true
	_hidden_stale = true
	_far_stale = true
	_far_center = Vector2i.MAX
	_far_ground_stale = true
	_far_ground_center = Vector2i.MAX
	if is_instance_valid(_far_ground):
		_far_ground.queue_free()
	_far_ground = null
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
func _add_buildings(look: CellLook, generator: BusanMapGenerator, terrain: BusanCellTerrain, cell: Vector2i, origin: Vector3, module_m: float, tuning: BusanPresentationSettings, boxes: Array[Transform3D], tints: PackedColorArray) -> void:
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
		var building_look: BusanBuildingLook = null
		if _pilot:
			building_look = BusanBuildingLook.of(definition.building_type, definition.building_id, BusanBuildingLook.block_of(definition.origin_tile))
			# The tint of the cladding of its first storey (BuildingDecorLayout.exterior_for).
			tint = BuildingDecorLayout.WALL_TINTS[(definition.building_id.hash() >> 3) % BuildingDecorLayout.WALL_TINTS.size()]
			tint.a = RealPilotEnv.layer_alpha(building_look.wall_key)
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
			# (Photo-textured set: the storeys above the first, its shader knows the first one below them.)
			slot.far_data = Color(float(storeys if _pilot else storeys + 1), extent.x, extent.z, 0.0)
			slot.cell = cell
			slot.style = building_look.style if building_look != null else 0
			slot.pose = near[part] if slot.upper else Transform3D(Basis.from_scale(HIDDEN_SCALE), far[part].origin)
			slot.data = Color(float(storeys), extent.x, extent.z, 0.0)
			slot.footprint = footprint
			slot.cell_low = Vector2i(floori(float(footprint.position.x) / float(size)), floori(float(footprint.position.y) / float(size)))
			slot.cell_high = Vector2i(floori(float(footprint.end.x - 1) / float(size)), floori(float(footprint.end.y - 1) / float(size)))
			slot.definition = definition
			slot.far_box = _world_box(far[part], origin, tuning.shell_cutout_margin_m)
			if slot.upper:
				slot.box = _world_box(near[part], origin, tuning.shell_cutout_margin_m)
			look.shells.append(slot)
			tints_of_shells.append(tint)
			if _pilot:
				var record: BusanKitCell.Building = BusanKitCell.Building.new()
				record.part = slot.index
				record.center = near[part].origin if slot.upper else Vector3(far[part].origin.x, pad_m + BuildingDecorLayout.ROOF_EAVE_M, far[part].origin.z)
				record.size = Vector3(extent.x, near[part].basis.get_scale().y if slot.upper else 0.0, extent.z)
				record.pad_m = pad_m
				record.top_m = pad_m + BuildingDecorLayout.ROOF_EAVE_M + float(storeys) * tuning.storey_height_m
				record.storeys = storeys
				record.look = building_look
				record.wall_tint = Color(tint.r, tint.g, tint.b)
				record.key = definition.building_id.hash() & BusanTerrainGeometry.HASH_MASK
				record.door_normal = BusanTerrainGeometry.SIDE_NORMALS[posmod(definition.door_side, StructureGrid.ROTATION_COUNT)]
				look.kit_buildings.append(record)
			if slot.upper:
				look.upper_shells += 1
		var text: String = generator.sign_of(building)
		if not text.is_empty():
			var place: BusanTerrainGeometry.SignPlace = BusanTerrainGeometry.sign_place(definition, text, pad_m, module_m, tuning)
			if building_look != null and building_look.style == BusanBuildingLook.Style.SHOP:
				# Its board stands on the band of the shop front (BusanKitCell).
				place.anchor += Vector3(place.normal.x, 0.0, place.normal.y) * BusanKitCell.FRONT_SIGN_OUT_M
			look.signs.append(place)
			var board: Transform3D = BusanTerrainGeometry.sign_board(place, tuning)
			board.origin -= origin
			boxes.append(board)
			tints.append(place.board_color)
			look.sign_boards += 1
			# A shop has shop windows beside its door (BSN-29), unless the
			# cladding of its first storey has windows of its own.
			var kit_record: BusanKitCell.Building = look.kit_buildings[look.kit_buildings.size() - 1] if _pilot and not look.kit_buildings.is_empty() else null
			if kit_record != null:
				kit_record.has_sign = true
				kit_record.sign_board = board
				kit_record.sign_color = place.board_color
				kit_record.sign_bright = place.board_color.get_luminance() > tuning.sign_bright_board_luminance
			var shop_front: bool = kit_record.look.style == BusanBuildingLook.Style.SHOP if kit_record != null else not BuildingDecorLayout.FACADES.has(BuildingDecorLayout.profile_of(definition, building.archetype_id))
			if shop_front:
				var frames: Array[Transform3D] = []
				var panes: Array[Transform3D] = []
				var first_tile: Vector2i = cell * size
				look.shop_windows += BusanTerrainGeometry.add_shop_windows(frames, panes, definition, pad_m, module_m, tuning, func(tile: Vector2i) -> bool:
					var local: Vector2i = tile - first_tile
					return local.x < 0 or local.y < 0 or local.x >= size or local.y >= size or not terrain.is_pad_at(local))
				for frame: Transform3D in frames:
					boxes.append(Transform3D(frame.basis, frame.origin - origin))
					tints.append(tuning.shop_window_frame_color)
				for pane: Transform3D in panes:
					boxes.append(Transform3D(pane.basis, pane.origin - origin))
					tints.append(tuning.shop_window_glass_color)
				if kit_record != null:
					# Photo-textured set: a shop front in place of the two windows.
					var runs: Vector2i = BusanKitCell.front_runs(definition, terrain, cell, size)
					var foot: Vector2 = BusanTerrainGeometry.door_foot(definition, module_m)
					var front: BusanKitCell.ShopFront = BusanKitCell.ShopFront.new()
					front.door = Vector3(foot.x, pad_m, foot.y) - origin
					front.normal = place.normal
					front.run_low = runs.x
					front.run_high = runs.y
					front.module_m = module_m
					front.ground_at = func(at: Vector2) -> float:
						var tiles: Vector2 = at / module_m
						return terrain.height_m_at(tiles) if tiles.x >= 0.0 and tiles.y >= 0.0 and tiles.x <= float(size) and tiles.y <= float(size) else pad_m
					kit_record.front = front
				look.shop_window_boxes += frames.size() + panes.size()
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


## Where a box of a cell (counted from the cell's low corner `origin`) is
## in the world, grown by `margin_m`.
static func _world_box(box: Transform3D, origin: Vector3, margin_m: float) -> AABB:
	var size: Vector3 = box.basis.get_scale()
	return AABB(origin + box.origin - size * 0.5, size).grow(margin_m)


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
	if _pilot:
		_kit_dirty[slot.cell] = true
	if slot.hidden:
		slot.batch.set_instance_transform(slot.index, Transform3D(Basis.from_scale(HIDDEN_SCALE), slot.far_pose.origin))
		return
	slot.batch.set_instance_transform(slot.index, slot.far_pose if slot.far else slot.pose)
	var data: Color = slot.far_data if slot.far else slot.data
	data.a = 1.0 if slot.cut else 0.0
	if _pilot:
		data.a += FLAG_STYLE * float(slot.style) + FLAG_KIT_STOREYS * float(0 if slot.far else slot.kit_storeys)
	slot.batch.set_instance_custom_data(slot.index, data)


## What the ground of a cell shows in the photo-textured set besides its
## kinds of ground (BusanGroundDetail): none for a coarse cell far away.
func _ground_detail(terrain: BusanCellTerrain) -> BusanGroundDetail.Detail:
	if terrain.backdrop or _generator == null:
		return null
	return BusanGroundDetail.of(terrain, _tiles_of)


## The tile bytes of a cell of the map (empty: no pack has it).
func _tiles_of(cell: Vector2i) -> PackedByteArray:
	var regions: BusanRegionSet = _generator.regions() if _generator != null else null
	if regions == null:
		return PackedByteArray()
	var source: int = regions.source_of_cell(cell)
	return regions.packs[source].tiles_of(cell) if source >= 0 else PackedByteArray()


## The material of the ground of a cell: GROUND_SHADER with the cell's own
## colour texture (its kinds of ground in the alpha).
func _ground_material(terrain: BusanCellTerrain, tuning: BusanPresentationSettings) -> ShaderMaterial:
	var side: int = BusanTerrainGeometry.texture_side(terrain, tuning)
	if _pilot:
		_prepare_ground_real()
	var image: Image = Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, BusanTerrainGeometry.ground_image_bytes(terrain, tuning, true, _palette if _pilot else PackedColorArray(), _ground_detail(terrain) if _pilot else null))
	image.generate_mipmaps()
	if _pilot:
		var real: ShaderMaterial = _ground_real.duplicate() as ShaderMaterial
		real.set_shader_parameter(PARAM_GROUND, ImageTexture.create_from_image(image))
		real.set_shader_parameter(PARAM_TILES, float(terrain.tiles_per_cell))
		@warning_ignore("integer_division")
		real.set_shader_parameter(PARAM_PIXELS_PER_TILE, side / terrain.tiles_per_cell)
		if _generator != null:
			real.set_shader_parameter(PARAM_TILE_M, _generator.cell_size_m() / float(terrain.tiles_per_cell))
		return real
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = GROUND_SHADER
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _ground_shader
	material.set_shader_parameter(PARAM_GROUND, ImageTexture.create_from_image(image))
	material.set_shader_parameter(PARAM_TILES, float(terrain.tiles_per_cell))
	@warning_ignore("integer_division")
	material.set_shader_parameter(PARAM_PIXELS_PER_TILE, side / terrain.tiles_per_cell)
	return material


## The ground of the photo-textured set: which photo every kind of ground
## is, the mean colour of each (the cell textures and the far ground are
## painted with them, so that near and far agree).
func _prepare_ground_real() -> void:
	if _ground_real != null:
		return
	var opaque: ShaderMaterial = RealPilotEnv.opaque_material()
	var layer_tints: PackedVector4Array = opaque.get_shader_parameter(RealPilotEnv.PARAM_TINT)
	var layers: PackedInt32Array = []
	var others: PackedInt32Array = []
	var tints: PackedVector4Array = []
	_palette = PackedColorArray()
	for kind: int in range(GROUND_KINDS):
		var known: bool = kind < GROUND_PHOTOS.size()
		var key: String = GROUND_PHOTOS[kind] if known else GROUND_PHOTOS[0]
		var layer: int = maxi(RealPilotEnv.layer_of(key), 0)
		var own: Color = GROUND_PHOTO_TINTS[kind] if known else Color.WHITE
		var of_layer: Vector4 = layer_tints[layer] if layer < layer_tints.size() else Vector4.ONE
		layers.append(layer)
		var over: String = GROUND_OVER[kind] if kind < GROUND_OVER.size() else ""
		others.append(maxi(RealPilotEnv.layer_of(over), 0) if not over.is_empty() else layer)
		tints.append(Vector4(of_layer.x * own.r, of_layer.y * own.g, of_layer.z * own.b, 1.0))
		var mean: Color = RealPilotEnv.mean_color(key)
		if not over.is_empty():
			mean = mean.lerp(RealPilotEnv.mean_color(over), 0.4)
		_palette.append(Color(mean.r * own.r, mean.g * own.g, mean.b * own.b).linear_to_srgb())
	_far_color = Color(0.0, 0.0, 0.0)
	for kind: int in FAR_KINDS:
		_far_color += _palette[kind] / float(FAR_KINDS.size())
	_far_color.a = 1.0
	_ground_real = ShaderMaterial.new()
	_ground_real.shader = GROUND_SHADER_REAL
	for parameter: StringName in [RealPilotEnv.PARAM_LAYERS, RealPilotEnv.PARAM_SURFACE, RealPilotEnv.PARAM_MEAN]:
		_ground_real.set_shader_parameter(parameter, opaque.get_shader_parameter(parameter))
	_ground_real.set_shader_parameter(PARAM_KIND_LAYER, layers)
	_ground_real.set_shader_parameter(PARAM_KIND_TINT, tints)
	_ground_real.set_shader_parameter(PARAM_KIND_OTHER, others)
	_ground_real.set_shader_parameter(PARAM_FAR_COLOR, _far_color)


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
	if _pilot:
		var opaque: ShaderMaterial = RealPilotEnv.opaque_material()
		_shell_material = ShaderMaterial.new()
		_shell_material.shader = SHELL_SHADER_REAL
		for parameter: StringName in [RealPilotEnv.PARAM_LAYERS, RealPilotEnv.PARAM_SURFACE, RealPilotEnv.PARAM_TINT]:
			_shell_material.set_shader_parameter(parameter, opaque.get_shader_parameter(parameter))
		_shell_material.set_shader_parameter(PARAM_ROOF_LAYER, maxi(RealPilotEnv.layer_of(SHELL_ROOF_KEY), 0))
		_shell_material.set_shader_parameter(PARAM_REVEAL_LAYER, maxi(RealPilotEnv.layer_of(SHELL_REVEAL_KEY), 0))
		_shell_material.set_shader_parameter(PARAM_STOREY, tuning.storey_height_m)
		_shell_material.set_shader_parameter(PARAM_CUTOUT, tuning.shell_cutout_radius)
		return
	var shader: Shader = Shader.new()
	shader.code = SHELL_SHADER
	_shell_material = ShaderMaterial.new()
	_shell_material.shader = shader
	_shell_material.set_shader_parameter(PARAM_WINDOW, tuning.shell_window_color)
	_shell_material.set_shader_parameter(PARAM_ROOF, tuning.shell_roof_color)
	_shell_material.set_shader_parameter(PARAM_BAY, tuning.shell_bay_m)
	_shell_material.set_shader_parameter(PARAM_CUTOUT, tuning.shell_cutout_radius)
	_shell_material.set_shader_parameter(PARAM_FRAME, tuning.shell_window_frame_color)
	_shell_material.set_shader_parameter(PARAM_CURTAIN, tuning.shell_curtain_color)
	_shell_material.set_shader_parameter(PARAM_CURTAIN_SHARE, tuning.shell_curtain_share)
	_shell_material.set_shader_parameter(PARAM_STOREY, tuning.storey_height_m)
	_shell_material.set_shader_parameter(PARAM_WINDOW_SIZE, Vector2(tuning.shell_window_width_m, tuning.shell_window_height_m))
	_shell_material.set_shader_parameter(PARAM_SILL, tuning.shell_window_sill_m)
	_shell_material.set_shader_parameter(PARAM_FRAME_WIDTH, tuning.shell_window_frame_m)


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
		_kit_dirty.erase(cell)
	_kit_stale = true
	_hidden.clear()
	_cut.clear()
	_cut_stale = true
	_hidden_stale = true
	_far_stale = true
	_far_ground_stale = true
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
				_cut_stale = true
				_show(slot)


## Photo-textured set: gives the cells around the player their details (one
## mesh is made a call, the others wait for the next), takes them from the
## cells the player left, and tells every kit which of its buildings are
## taken away or cut open.
func _update_kit(focus: Vector3) -> void:
	if not _pilot or _cell_m <= 0.0:
		return
	var center: Vector2i = Vector2i(floori(focus.x / _cell_m), floori(focus.z / _cell_m))
	if center != _kit_center or _kit_stale:
		_kit_center = center
		_kit_stale = false
		var built: bool = false
		for cell: Vector2i in _cells:
			var look: CellLook = _cells[cell]
			if look.kit_base == null:
				continue
			var near: bool = maxi(absi(cell.x - center.x), absi(cell.y - center.y)) <= KIT_NEAR_CELLS
			if near and look.kit_mesh_near == null:
				if built:
					# The next call makes the next one.
					_kit_stale = true
					continue
				built = true
				_build_kit_near(look)
			if near == look.kit_near or (near and look.kit_mesh_near == null):
				continue
			look.kit_near = near
			if is_instance_valid(look.kit):
				look.kit.mesh = look.kit_mesh_near if near else look.kit_mesh
			for slot: ShellSlot in look.shells:
				slot.kit_storeys = mini(BusanKitCell.KIT_STOREYS, roundi(slot.data.r)) if near and slot.upper else 0
				_show(slot)
	if _kit_dirty.is_empty():
		return
	for cell: Vector2i in _kit_dirty:
		var look: CellLook = _cells.get(cell, null)
		if look == null or not is_instance_valid(look.kit):
			continue
		var hide: PackedFloat32Array = [-1.0, -1.0, -1.0, -1.0]
		var cut: PackedFloat32Array = [-1.0, -1.0, -1.0, -1.0]
		var hidden: int = 0
		var cuts: int = 0
		for slot: ShellSlot in look.shells:
			if slot.hidden and hidden < PARTS_PER_PARAMETER:
				hide[hidden] = float(slot.index)
				hidden += 1
			elif slot.cut and cuts < PARTS_PER_PARAMETER:
				cut[cuts] = float(slot.index)
				cuts += 1
		look.kit.set_instance_shader_parameter(PARAM_PART_HIDE, Vector4(hide[0], hide[1], hide[2], hide[3]))
		look.kit.set_instance_shader_parameter(PARAM_PART_CUT, Vector4(cut[0], cut[1], cut[2], cut[3]))
	_kit_dirty.clear()


func _build_kit_near(look: CellLook) -> void:
	var builder: BusanKit.Builder = BusanKit.Builder.new()
	builder.vertices = look.kit_base.vertices.duplicate()
	builder.normals = look.kit_base.normals.duplicate()
	builder.colors = look.kit_base.colors.duplicate()
	builder.flags = look.kit_base.flags.duplicate()
	for building: BusanKitCell.Building in look.kit_buildings:
		BusanKitCell.add_building_detail(builder, building, BusanKitCell.KIT_STOREYS, settings().storey_height_m)
	look.kit_mesh_near = builder.commit()
	look.kit_triangles_near = builder.triangle_count()
	kit_near_builds += 1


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
			_cut_stale = true
			_show(slot)
	for slot: ShellSlot in inside:
		if not _hidden.has(slot):
			slot.hidden = true
			slot.cut = false
			_cut_stale = true
			_show(slot)
	_hidden = inside


## Gives the nearest signs within reach their text, except the signs of the
## building the player stands in (the cut area holds its outer walls, the
## signs hang on them): from the camera outside the cut wall that text would
## cover the room (docs/11 §2.22).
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
			if distance <= reach and not _cut_area.has_point(Vector2(place.anchor.x, place.anchor.z)):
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
		if _pilot:
			# A pale board with words in the board's colour (BusanKitCell._add_sign).
			label.modulate = BusanKitCell.sign_ink_color(place.board_color, bright, tuning.sign_text_outline_color)
			label.outline_modulate = BusanKitCell.sign_face_color(place.board_color, bright)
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


## Marks the shells that hide the player: those whose box (grown by
## `shell_cutout_margin_m`) the line from the camera to the player passes
## through. The shader cuts only these open (BSN-28): a building beside
## that line stays whole, so nobody looks into a house from the street.
func _update_cut(root: Node3D, focus: Vector3) -> void:
	var camera: Camera3D = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	if camera == null:
		_cut_along(false, Vector3.INF, Vector3.INF)
		return
	_cut_along(true, camera.global_position, GroundHeight.lifted(focus) + Vector3.UP * FOCUS_HEIGHT_M)


## Chooses the shells that are cut open for a camera at `eye` that looks at
## the player at `target` (`has_eye` false: no camera, none is cut).
func _cut_along(has_eye: bool, eye: Vector3, target: Vector3) -> void:
	var found: Array[ShellSlot] = []
	if has_eye and settings().shell_cutout_radius > 0.0 and _cell_m > 0.0:
		if not _cut_stale and eye.is_equal_approx(_cut_eye) and target.is_equal_approx(_cut_target):
			return
		_cut_eye = eye
		_cut_target = target
		# A building is in the batch of one cell and may reach into the next.
		var low: Vector2i = Vector2i(floori(minf(eye.x, target.x) / _cell_m) - 1, floori(minf(eye.z, target.z) / _cell_m) - 1)
		var high: Vector2i = Vector2i(floori(maxf(eye.x, target.x) / _cell_m) + 1, floori(maxf(eye.z, target.z) / _cell_m) + 1)
		for cell: Vector2i in _cells:
			if cell.x < low.x or cell.y < low.y or cell.x > high.x or cell.y > high.y:
				continue
			for slot: ShellSlot in _cells[cell].shells:
				if slot.hidden:
					continue
				var box: AABB = slot.far_box if slot.far else slot.box
				if box.size.y > 0.0 and (box.has_point(eye) or box.has_point(target) or box.intersects_segment(eye, target) != null):
					found.append(slot)
	elif _cut.is_empty() and not _cut_stale:
		return
	else:
		_cut_eye = Vector3.INF
		_cut_target = Vector3.INF
	_cut_stale = false
	for slot: ShellSlot in _cut:
		if not found.has(slot):
			slot.cut = false
			_show(slot)
	for slot: ShellSlot in found:
		if not slot.cut:
			slot.cut = true
			_show(slot)
	_cut = found


## Ids of the buildings whose shells are cut open now, sorted.
func cut_shell_ids() -> PackedStringArray:
	var ids: Dictionary[String, bool] = {}
	for slot: ShellSlot in _cut:
		ids[slot.definition.building_id] = true
	var sorted: PackedStringArray = PackedStringArray(ids.keys())
	sorted.sort()
	return sorted


## Keeps the ground beyond the drawn cells (BSN-30, "BusanFarGround", one
## mesh for the whole map): made again when the player comes into another
## cell or the set of drawn cells changed, at most every
## `far_ground_refresh_sec`.
func _update_far_ground(root: Node3D, focus: Vector3) -> void:
	var tuning: BusanPresentationSettings = settings()
	if tuning.far_ground_radius_cells <= 0 or _generator == null or _cell_m <= 0.0:
		return
	var center: Vector2i = Vector2i(floori(focus.x / _cell_m), floori(focus.z / _cell_m))
	if center != _far_ground_center:
		_far_ground_stale = true
	if not _far_ground_stale:
		return
	var now: int = Time.get_ticks_msec()
	if is_instance_valid(_far_ground) and center == _far_ground_center and now - _far_ground_msec < int(tuning.far_ground_refresh_sec * MSEC_PER_SEC):
		return
	_far_ground_stale = false
	_far_ground_center = center
	_far_ground_msec = now
	var drawn: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in _cells:
		drawn[cell] = true
	var arrays: Array = BusanTerrainGeometry.far_ground_arrays(center, tuning.far_ground_radius_cells, _cell_m, _far_height, drawn, tuning)
	if not is_instance_valid(_far_ground):
		_far_ground = MeshInstance3D.new()
		_far_ground.name = FAR_GROUND_NODE
		_far_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(_far_ground)
	if arrays.is_empty():
		_far_ground.mesh = null
		return
	if _pilot and _ground_real != null:
		# The colour the ground of the drawn cells fades to (busan_ground_real.gdshader).
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for index: int in range(colors.size()):
			if colors[index] == tuning.far_ground_color:
				colors[index] = _far_color
		arrays[Mesh.ARRAY_COLOR] = colors
	if _far_material == null:
		_far_material = StandardMaterial3D.new()
		_far_material.vertex_color_use_as_albedo = true
		_far_material.vertex_color_is_srgb = true
		_far_material.roughness = 1.0
		_far_material.metallic_specular = 0.0
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _far_material)
	_far_ground.mesh = mesh
	far_ground_builds += 1


## The surveyed height at a cell corner (in cells) for the far ground.
func _far_height(corner: Vector2i) -> Vector2:
	return _generator.surveyed_height_at_corner(corner * _tiles) if _generator != null else Vector2.ZERO


## The node of the far ground, or null.
func far_ground() -> MeshInstance3D:
	return _far_ground if is_instance_valid(_far_ground) else null
