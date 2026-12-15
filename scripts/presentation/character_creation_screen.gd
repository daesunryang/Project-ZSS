class_name CharacterCreationScreen
extends Control
## The character creation screen (docs/00 ADR-015, docs/09 §14.24, docs/11
## §2.8): a name field, one row per appearance slot (previous / next), a
## random button, a confirm button and a line for the reason of a refusal.
## Beside them the trait picker (docs/11 "특성 고르기", notes/skills-traits.md
## §5): the traits of the data in three groups, each with its name, what it
## does, what it costs or gives, and a toggle; the points that are left; a
## trait a chosen one excludes is disabled and says why; the confirm button
## is disabled while the points are below 0.
##
## The rows are built from the AppearanceCatalog the server uses, so a slot
## or an option added to the data shows up here without code changes; the
## texts of slots and options come from the data too. The screen decides
## nothing: confirming checks the name with the server's own rules (so an
## obviously bad name is explained at once) and emits `create_requested`;
## the owner (ClientView) sends the request and reports the server's answer
## with show_server_reason() or close().
##
## Client only. Never loaded by a server.

## The player confirmed: the cleaned name, a copy of the selection
## {slot_id: option_id} for every slot and the chosen trait ids (sorted).
signal create_requested(character_name: String, appearance: Dictionary, traits: PackedStringArray)

const SCENE_PATH: String = "res://scenes/ui/character_creation_screen.tscn"
## Child names of a slot row (tests and tools find widgets by these).
const ROW_PREFIX: String = "Slot_"
const NODE_SLOT_NAME: String = "SlotName"
const NODE_PREVIOUS: String = "Previous"
const NODE_SWATCH: String = "Swatch"
const NODE_VALUE: String = "Value"
const NODE_NEXT: String = "Next"
const PREVIOUS_TEXT: String = "◀"
const NEXT_TEXT: String = "▶"
const SLOT_NAME_MIN_WIDTH: float = 110.0
const VALUE_MIN_WIDTH: float = 170.0
const SWATCH_SIZE: Vector2 = Vector2(28.0, 28.0)
## Trait picker: node names (tests and tools find widgets by these).
const TRAIT_ROW_PREFIX: String = "Trait_"
const TRAIT_GROUP_PREFIX: String = "TraitGroup_"
const NODE_TRAIT_HEAD: String = "Head"
const NODE_TRAIT_TOGGLE: String = "Toggle"
const NODE_TRAIT_COST: String = "Cost"
const NODE_TRAIT_DESCRIPTION: String = "Description"
const TRAIT_COST_MIN_WIDTH: float = 40.0
const TRAIT_DESCRIPTION_FONT_SIZE: int = 13
const TRAIT_GROUP_FONT_SIZE: int = 18
const TRAIT_DESCRIPTION_COLOR: Color = Color(1.0, 1.0, 1.0, 0.65)
const TRAIT_BLOCKED_COLOR: Color = Color(1.0, 0.6, 0.45, 0.95)
const TRAIT_COST_COLOR: Color = Color(1.0, 0.75, 0.55)
const TRAIT_GAIN_COLOR: Color = Color(0.6, 0.9, 0.65)
const POINTS_OK_COLOR: Color = Color(1.0, 1.0, 1.0)
const POINTS_SHORT_COLOR: Color = Color(1.0, 0.45, 0.4)
## setup() argument: seed the random button from the clock.
const RANDOM_SEED: int = -1
## Leave room at 720p for confirmation and credits. Taller windows show more rows.
const PANEL_HEIGHT_LIMIT: float = 800.0
const PANEL_VERTICAL_GAP: float = 32.0

@onready var _hint_label: Label = %HintLabel
@onready var _preview: CharacterCreationPreview = %CharacterPreview
@onready var _panel: PanelContainer = %Panel
@onready var _name_edit: LineEdit = %NameEdit
@onready var _name_rule_label: Label = %NameRuleLabel
@onready var _slot_rows: VBoxContainer = %SlotRows
@onready var _error_label: Label = %ErrorLabel
@onready var _random_button: Button = %RandomButton
@onready var _confirm_button: Button = %ConfirmButton
@onready var _donate_button: Button = %DonateButton
@onready var _trait_points_label: Label = %TraitPointsLabel
@onready var _trait_hint_label: Label = %TraitHintLabel
@onready var _trait_rows: VBoxContainer = %TraitRows

var _model: CharacterCreationModel = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Waiting for the server's answer to a request.
var _busy: bool = false
## The donate button (user request 2026-11-29 "후원도 설정해줘"): hidden
## unless DonationSettings has an https page. Tests replace the opener.
var _donation: DonationSettings = null
var _open_url: Callable = func(address: String) -> void: OS.shell_open(address)


## True when the screen has to be open: the server says the local player
## may create a character and no automatic creation (`--character-name=`)
## does it instead.
static func should_open(can_create: bool, auto_create: bool) -> bool:
	return can_create and not auto_create


func _ready() -> void:
	visible = false
	resized.connect(_resize_panel)
	_resize_panel()
	_random_button.pressed.connect(_on_random_pressed)
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_name_edit.text_submitted.connect(_on_name_submitted)
	_donate_button.pressed.connect(_on_donate_pressed)
	set_donation(DonationSettings.load_or_default())


func _resize_panel() -> void:
	_panel.custom_minimum_size.y = clampf(size.y - PANEL_VERTICAL_GAP, 0.0, PANEL_HEIGHT_LIMIT)


## Uses `settings` for the donate button (shown only for a valid page).
## `opener` replaces the browser call (tests); an invalid Callable keeps it.
func set_donation(settings: DonationSettings, opener: Callable = Callable()) -> void:
	_donation = settings
	if opener.is_valid():
		_open_url = opener
	var enabled: bool = settings != null and settings.is_enabled()
	_donate_button.visible = enabled
	if enabled:
		_donate_button.text = settings.label
		_donate_button.tooltip_text = settings.url


## True when the donate button is shown.
func is_donate_visible() -> bool:
	return _donate_button != null and _donate_button.visible


func _on_donate_pressed() -> void:
	if _donation == null or not _donation.is_enabled():
		return
	_open_url.call(_donation.url)


## Builds the rows for `rules.catalog` (call once, after the node is in the
## tree). `rng_seed` fixes the random button for tests.
func setup(rules: CharacterRules, rng_seed: int = RANDOM_SEED) -> void:
	_model = CharacterCreationModel.new(rules)
	if rng_seed == RANDOM_SEED:
		_rng.randomize()
	else:
		_rng.seed = rng_seed
	_name_edit.max_length = rules.settings.name_max_length
	_name_rule_label.text = ClientPresentationFormatter.format_name_rule(rules.settings)
	for child: Node in _slot_rows.get_children():
		_slot_rows.remove_child(child)
		child.queue_free()
	for slot: AppearanceSlot in rules.catalog.slots():
		_slot_rows.add_child(_build_row(slot))
	_refresh_rows()
	for child: Node in _trait_rows.get_children():
		_trait_rows.remove_child(child)
		child.queue_free()
	for kind: String in TraitDefinition.KINDS:
		var definitions: Array[TraitDefinition] = rules.traits.catalog.definitions_of_kind(kind)
		if definitions.is_empty():
			continue
		_trait_rows.add_child(_build_trait_group(kind))
		for definition: TraitDefinition in definitions:
			_trait_rows.add_child(_build_trait_row(definition))
	_refresh_traits()


## Shows the screen. The name and look of the last time are kept (a player
## whose character died often wants a variation of it).
func open(first_character: bool) -> void:
	_hint_label.text = ClientPresentationFormatter.creation_hint(first_character)
	_error_label.text = ""
	_set_busy(false)
	visible = true
	if _model != null:
		_preview.open(_model.rules.catalog, _model.selection())
	if is_inside_tree():
		_name_edit.grab_focus()


func close() -> void:
	_set_busy(false)
	visible = false
	_preview.close()


func is_open() -> bool:
	return visible


## True between a confirmed request and the server's answer.
func is_busy() -> bool:
	return _busy


## The server refused the request (`reason` is its code), or "" to clear the
## message. The player can try again.
func show_server_reason(reason: String) -> void:
	_set_busy(false)
	_error_label.text = ClientPresentationFormatter.format_creation_reason(reason, _model.rules.settings) if _model != null else reason


## Slot ids of the rows, top to bottom.
func slot_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for row: Node in _slot_rows.get_children():
		if not row.is_queued_for_deletion():
			ids.append(str(row.name).trim_prefix(ROW_PREFIX))
	return ids


## The row of a slot (children: SlotName, Previous, Swatch, Value, Next),
## or null.
func slot_row(slot_id: String) -> Control:
	return _slot_rows.get_node_or_null(ROW_PREFIX + slot_id) as Control


## A copy of the current selection {slot_id: option_id}.
func selection() -> Dictionary:
	return _model.selection() if _model != null else {}


## Trait ids of the picker's rows, top to bottom.
func trait_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for row: Node in _trait_rows.get_children():
		if not row.is_queued_for_deletion() and str(row.name).begins_with(TRAIT_ROW_PREFIX):
			ids.append(str(row.name).trim_prefix(TRAIT_ROW_PREFIX))
	return ids


## The row of a trait (children: Head/Toggle, Head/Cost, Description), or
## null.
func trait_row(trait_id: String) -> Control:
	return _trait_rows.get_node_or_null(TRAIT_ROW_PREFIX + trait_id) as Control


## The toggle of a trait, or null.
func trait_toggle(trait_id: String) -> CheckBox:
	var row: Control = trait_row(trait_id)
	return row.get_node(NODE_TRAIT_HEAD).get_node(NODE_TRAIT_TOGGLE) as CheckBox if row != null else null


## A copy of the chosen trait ids, in the order they were chosen.
func chosen_traits() -> PackedStringArray:
	return _model.chosen_traits() if _model != null else PackedStringArray()


## Points left with the current choice.
func remaining_points() -> int:
	return _model.remaining_points() if _model != null else 0


## True while the confirm button cannot be pressed.
func is_confirm_disabled() -> bool:
	return _confirm_button.disabled


func _build_trait_group(kind: String) -> Label:
	var title: Label = Label.new()
	title.name = TRAIT_GROUP_PREFIX + kind
	title.text = TraitPresentationFormatter.group_title(kind)
	title.add_theme_font_size_override("font_size", TRAIT_GROUP_FONT_SIZE)
	return title


func _build_trait_row(definition: TraitDefinition) -> VBoxContainer:
	var row: VBoxContainer = VBoxContainer.new()
	row.name = TRAIT_ROW_PREFIX + definition.trait_id
	row.add_theme_constant_override("separation", 0)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = NODE_TRAIT_HEAD
	row.add_child(head)
	var toggle: CheckBox = CheckBox.new()
	toggle.name = NODE_TRAIT_TOGGLE
	toggle.text = definition.display_name
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.toggled.connect(_on_trait_toggled.bind(definition.trait_id))
	head.add_child(toggle)
	var cost: Label = Label.new()
	cost.name = NODE_TRAIT_COST
	cost.text = TraitPresentationFormatter.format_cost(definition.point_cost)
	cost.custom_minimum_size.x = TRAIT_COST_MIN_WIDTH
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost.modulate = TRAIT_COST_COLOR if definition.point_cost > 0 else TRAIT_GAIN_COLOR
	head.add_child(cost)
	var description: Label = Label.new()
	description.name = NODE_TRAIT_DESCRIPTION
	description.add_theme_font_size_override("font_size", TRAIT_DESCRIPTION_FONT_SIZE)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(description)
	return row


## Makes the picker show the model's choice: the toggles, which traits are
## blocked and why, the points and whether the character can be created.
func _refresh_traits() -> void:
	if _model == null:
		return
	var catalog: TraitCatalog = _model.rules.traits.catalog
	for trait_id: String in trait_ids():
		var definition: TraitDefinition = catalog.get_definition(trait_id)
		var row: Control = trait_row(trait_id)
		if definition == null or row == null:
			continue
		var toggle: CheckBox = trait_toggle(trait_id)
		var description: Label = row.get_node(NODE_TRAIT_DESCRIPTION) as Label
		var blocked: String = _model.trait_block_reason(trait_id)
		toggle.set_pressed_no_signal(_model.is_trait_chosen(trait_id))
		toggle.disabled = not blocked.is_empty()
		description.modulate = TRAIT_DESCRIPTION_COLOR if blocked.is_empty() else TRAIT_BLOCKED_COLOR
		match blocked:
			CharacterCreationModel.BLOCK_CONFLICT:
				var other: TraitDefinition = catalog.get_definition(_model.blocking_trait(trait_id))
				description.text = TraitPresentationFormatter.format_conflict(other.display_name if other != null else "")
			CharacterCreationModel.BLOCK_TOO_MANY:
				description.text = TraitPresentationFormatter.format_too_many(_model.rules.traits.max_traits())
			_:
				description.text = definition.description
	var remaining: int = _model.remaining_points()
	_trait_points_label.text = TraitPresentationFormatter.format_points(remaining)
	_trait_points_label.modulate = POINTS_OK_COLOR if remaining >= 0 else POINTS_SHORT_COLOR
	_trait_hint_label.text = TraitPresentationFormatter.format_points_problem(remaining)
	_refresh_confirm()


## The confirm button is off while a request waits for its answer and while
## the trait points are below 0.
func _refresh_confirm() -> void:
	_confirm_button.disabled = _busy or (_model != null and not _model.has_enough_points())


func _on_trait_toggled(_pressed: bool, trait_id: String) -> void:
	if _model == null:
		return
	_model.toggle_trait(trait_id)
	_refresh_traits()


func _build_row(slot: AppearanceSlot) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = ROW_PREFIX + slot.slot_id
	var slot_name: Label = Label.new()
	slot_name.name = NODE_SLOT_NAME
	slot_name.text = slot.display_name
	slot_name.custom_minimum_size.x = SLOT_NAME_MIN_WIDTH
	row.add_child(slot_name)
	var previous: Button = Button.new()
	previous.name = NODE_PREVIOUS
	previous.text = PREVIOUS_TEXT
	previous.pressed.connect(_on_cycle_pressed.bind(slot.slot_id, -1))
	row.add_child(previous)
	var swatch: ColorRect = ColorRect.new()
	swatch.name = NODE_SWATCH
	swatch.custom_minimum_size = SWATCH_SIZE
	swatch.visible = slot.kind == AppearanceSlot.KIND_COLOR
	row.add_child(swatch)
	var value: Label = Label.new()
	value.name = NODE_VALUE
	value.custom_minimum_size.x = VALUE_MIN_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	var next: Button = Button.new()
	next.name = NODE_NEXT
	next.text = NEXT_TEXT
	next.pressed.connect(_on_cycle_pressed.bind(slot.slot_id, 1))
	row.add_child(next)
	return row


## Makes every row show the model's choice.
func _refresh_rows() -> void:
	for slot_id: String in slot_ids():
		var row: Control = slot_row(slot_id)
		var option: AppearanceOption = _model.option(slot_id)
		if row == null or option == null:
			continue
		row.visible = _model.is_slot_visible(slot_id)
		(row.get_node(NODE_VALUE) as Label).text = option.display_name
		(row.get_node(NODE_SWATCH) as ColorRect).color = option.color
	_preview.update_selection(_model.rules.catalog, _model.selection())


func _set_busy(busy: bool) -> void:
	_busy = busy
	_refresh_confirm()


func _on_cycle_pressed(slot_id: String, step: int) -> void:
	if _model == null:
		return
	_model.cycle(slot_id, step)
	_refresh_rows()


func _on_random_pressed() -> void:
	if _model == null:
		return
	_model.randomize_selection(_rng)
	_refresh_rows()


func _on_name_submitted(_text: String) -> void:
	_on_confirm_pressed()


func _on_confirm_pressed() -> void:
	if _model == null or _busy or not _model.has_enough_points():
		return
	var checked: ActionResult = _model.check(_name_edit.text)
	if not checked.ok:
		show_server_reason(checked.reason)
		return
	_error_label.text = ""
	_set_busy(true)
	create_requested.emit(str(checked.event[CharacterProfile.KEY_NAME]), (checked.event[CharacterProfile.KEY_APPEARANCE] as Dictionary).duplicate(), PackedStringArray(checked.event[CharacterProfile.KEY_TRAITS]))
