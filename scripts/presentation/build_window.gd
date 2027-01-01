class_name BuildWindow
extends ListWindow
## The build menu (F-12, docs/11 §2.35): every piece a player can build, what it is for,
## what it takes, and how long zombies need to break it. Picking one puts it in the hand
## and closes the menu; what the player lacks is only told, since a blueprint is put down
## first and gets its materials later. It sends nothing: BuildPresentation places the piece.
##
## Open in the build mode only. ClientView calls refresh() while it is open.

const ROW_PREFIX: String = "Piece_"
const NODE_PICK: String = "PickButton"
const WALLS_TITLE: String = "바닥·벽"
const FURNITURE_TITLE: String = "가구·불·텃밭"
const PREVIEW_HEIGHT_PX: float = 250.0

var _build: BuildPresentation = null
## In the order of the list.
var _pieces: Array[StructureDefinition] = []
var _chosen: StructureDefinition = null
var _zombies: ZombieSettings = null
var _rows: Dictionary[String, Button] = {}
## The leaf of a door, in the frame on the turntable.
var _leaf: MeshInstance3D = null
## What the player has, as last told by refresh(), and what the chosen piece costs.
var _inventory: Array[Dictionary] = []
var _costs: Dictionary[String, int] = {}
## The last press of the mouse on a row was the second one of a double click.
var _twice: bool = false


func setup(build: BuildPresentation, items: ItemCatalog, look: SettingsMenuSettings, may_open: Callable) -> void:
	_build = build
	_pieces = build.pieces()
	_chosen = _pieces[0]
	_zombies = ZombieSettings.load_or_default()
	_build_frame("건축", items, look, may_open)
	_columns.add_child(_build_list())
	var details: BoxContainer = _build_about(PREVIEW_HEIGHT_PX)
	_leaf = MeshInstance3D.new()
	_model.add_child(_leaf)
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_button(NODE_PICK, "이걸로 짓기", _pick))
	_columns.add_child(details)


## Shows what the player has now: the rows of its inventory (ItemInstance.to_dict).
func refresh(inventory: Array[Dictionary]) -> void:
	# The costs fall with the construction level.
	if _open and (inventory != _inventory or _build.shown_costs(_chosen) != _costs):
		_inventory = inventory.duplicate(true)
		_show_all()


func _on_open_changed() -> void:
	if not _open:
		return
	for piece: StructureDefinition in _pieces:
		if piece.definition_id == _build.selected_definition_id():
			_chosen = piece
	_show_all()


func _show_all() -> void:
	for piece: StructureDefinition in _pieces:
		var row: Button = _rows[piece.definition_id]
		row.set_pressed_no_signal(piece == _chosen)
		(row.get_node(NODE_REASON) as Label).text = _build.key_of(piece.definition_id)
	_title.text = _chosen.display_name
	_effect.text = _chosen.description
	_costs = _build.shown_costs(_chosen)
	var bag: Array[ItemInstance] = []
	for entry: Dictionary in _inventory:
		var item: ItemInstance = ItemInstance.from_dict(entry)
		if item != null:
			bag.append(item)
	_clear_needs()
	_add_materials(_costs, CraftingRules.carried_of(bag))
	_add_need("시간", "%d초" % roundi(_chosen.build_work_sec), true)
	if _chosen.blocks_movement and _zombies.structure_damage > 0.0:
		_add_need("버팀", "좀비 하나가 부수는 데 %d초" % roundi(ceilf(_chosen.max_health / _zombies.structure_damage) * _zombies.attack_cooldown_sec), true)
	_show_mesh(StructureVisuals.model_of(_chosen.definition_id), true)
	var leaf: Array = StructureVisuals.LEAVES.get(_chosen.definition_id, [])
	_leaf.mesh = null if leaf.is_empty() else StyleAModels.mesh_for(leaf[0])
	_leaf.position.x = 0.0 if leaf.is_empty() else leaf[1]


func _build_list() -> Control:
	var scroll: ScrollContainer = _scroll_list()
	var list: BoxContainer = scroll.get_child(0) as BoxContainer
	for is_furniture: bool in [false, true]:
		list.add_child(_label(FURNITURE_TITLE if is_furniture else WALLS_TITLE, SettingsMenuTheme.HEADING))
		for piece: StructureDefinition in _pieces:
			if (piece.burns() or piece.placement == StructureDefinition.Placement.FURNITURE) != is_furniture:
				continue
			var row: Button = _list_row(ROW_PREFIX + piece.definition_id, piece.display_name, _press_row.bind(piece))
			(row.get_node(NODE_REASON) as Label).theme_type_variation = SettingsMenuTheme.NOTE
			row.gui_input.connect(_on_row_input)
			_rows[piece.definition_id] = row
			list.add_child(row)
	return scroll


func _on_row_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		_twice = click.double_click


## A double click picks when the button is let go: pressed it would also place the piece.
func _press_row(piece: StructureDefinition) -> void:
	_chosen = piece
	if _twice:
		_twice = false
		_pick()
	else:
		_show_all()


func _pick() -> void:
	_build.select(_chosen.definition_id)
	close()
