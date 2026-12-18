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
## {slot_id: option_id} for every slot, the chosen trait ids (sorted) and
## the checked detailed look ({} when the 13-slot path is used; C plan 3D).
signal create_requested(character_name: String, appearance: Dictionary, traits: PackedStringArray, look: Dictionary)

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
## Narrow windows: the smallest panel scale (1024 px wide still fits).
const PANEL_MIN_SCALE: float = 0.6
## Detailed look (C plan 3D): node names (tests and tools find widgets by
## these). A choice row has SlotName / Previous / Value / Next like a slot
## row; a slider row has SlotName / Slider / Value.
const LOOK_ROW_PREFIX: String = "Look_"
const LOOK_SEX_PREFIX: String = "LookSex_"
const LOOK_TAB_PREFIX: String = "LookTab_"
const NODE_SLIDER: String = "Slider"
const LOOK_HEADING_FONT_SIZE: int = 15
const LOOK_HEADING_COLOR: Color = Color("f2bd76")
const LOOK_NOTE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.65)
const LOOK_NUMBER_MIN_WIDTH: float = 40.0
const LOOK_TAB_MIN_WIDTH: float = 64.0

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
@onready var _mode_survivor: Button = %ModeSurvivor
@onready var _mode_simple: Button = %ModeSimple
@onready var _look_scroll: ScrollContainer = %LookScroll
@onready var _look_rows: VBoxContainer = %LookRows
@onready var _slot_scroll: ScrollContainer = %SlotScroll
@onready var _reset_button: Button = %ResetButton

var _model: CharacterCreationModel = null
## The tab of the detailed look whose rows exist (only that tab is built).
var _look_tab: int = 0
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
	_reset_button.pressed.connect(_on_reset_pressed)
	_mode_survivor.pressed.connect(set_detail_mode.bind(true))
	_mode_simple.pressed.connect(set_detail_mode.bind(false))
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_name_edit.text_submitted.connect(_on_name_submitted)
	_donate_button.pressed.connect(_on_donate_pressed)
	set_donation(DonationSettings.load_or_default())


## A window narrower than the three columns shrinks the whole panel evenly
## (down to PANEL_MIN_SCALE) instead of cutting off the confirm button or
## the traits; scaled controls still take clicks and drags.
func _resize_panel() -> void:
	var center: Control = _panel.get_parent() as Control
	var needed: float = _panel.get_combined_minimum_size().x + PANEL_VERTICAL_GAP
	var factor: float = clampf(size.x / needed, PANEL_MIN_SCALE, 1.0) if needed > 0.0 and size.x > 0.0 else 1.0
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.scale = Vector2.ONE * factor
	center.position = Vector2.ZERO
	center.size = size / factor
	_panel.custom_minimum_size.y = clampf(size.y / factor - PANEL_VERTICAL_GAP, 0.0, PANEL_HEIGHT_LIMIT)


## How much a narrow window shrinks the panel (1.0 = not at all).
func panel_scale() -> float:
	return (_panel.get_parent() as Control).scale.x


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
	set_detail_mode(_model.is_detail_enabled())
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
		_preview.open(_model.rules.catalog, _model.selection(), _model.look_document())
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
	_refresh_preview()


## The preview shows exactly what confirming would send.
func _refresh_preview() -> void:
	_preview.show_choice(_model.rules.catalog, _model.selection(), _model.look_document())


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
	if _model.is_detail_enabled():
		_model.randomize_look(_rng)
		_build_look_rows()
	else:
		_model.randomize_selection(_rng)
	_refresh_rows()


## Back to the scanned survivor of the current sex (detailed look) or to the
## default of every slot (13 slots). The name and the traits stay.
func _on_reset_pressed() -> void:
	if _model == null:
		return
	if _model.is_detail_enabled():
		_model.reset_look()
		_build_look_rows()
	else:
		_model.reset_selection()
	_refresh_rows()


# ------------------------------------------------------------ detailed look (C plan 3D)

## True while the detailed survivor look is chosen (the default).
func is_detail_mode() -> bool:
	return _model != null and _model.is_detail_enabled()


## The detailed look (true) or the 13 slots (false). Both keep their choices.
func set_detail_mode(enabled: bool) -> void:
	if _model == null:
		return
	_model.set_detail_enabled(enabled)
	_mode_survivor.set_pressed_no_signal(enabled)
	_mode_simple.set_pressed_no_signal(not enabled)
	_look_scroll.visible = enabled
	_slot_scroll.visible = not enabled
	if enabled:
		_build_look_rows()
	_refresh_rows()


## The tab of the detailed look (0 face, 1 body, 2 hair, 3 clothes, 4 accessories).
func select_look_tab(index: int) -> void:
	if index < 0 or index >= SurvivorLookLabels.TABS.size():
		return
	_look_tab = index
	_build_look_rows()


func look_tab() -> int:
	return _look_tab


## Male / female preset of the detailed look.
func select_look_sex(sex: String) -> void:
	if _model == null or not _model.select_look_sex(sex):
		return
	_build_look_rows()
	_refresh_rows()


## The row of a detailed key in the shown tab, or null.
func look_row(key: String) -> Control:
	return _look_rows.get_node_or_null(LOOK_ROW_PREFIX + key) as Control


## The detailed look that confirming would send ({} on the 13-slot path).
func look_document() -> Dictionary:
	return _model.look_document() if _model != null else {}


## Rebuilds the rows of the shown tab (the preset row and the tabs stay on
## top). Called on a tab, sex, random or reset change, never per frame.
func _build_look_rows() -> void:
	for child: Node in _look_rows.get_children():
		_look_rows.remove_child(child)
		child.queue_free()
	var sexes: HBoxContainer = HBoxContainer.new()
	sexes.name = "LookSexes"
	sexes.alignment = BoxContainer.ALIGNMENT_CENTER
	_look_rows.add_child(sexes)
	for sex: String in SurvivorLook.SEXES:
		var preset: Button = _toggle(sexes, LOOK_SEX_PREFIX + sex, str(SurvivorLookLabels.SEX[sex]), sex == _model.look_sex())
		preset.pressed.connect(select_look_sex.bind(sex))
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.name = "LookTabs"
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_look_rows.add_child(tabs)
	for index: int in SurvivorLookLabels.TABS.size():
		var tab: Button = _toggle(tabs, LOOK_TAB_PREFIX + str(index), SurvivorLookLabels.TABS[index], index == _look_tab)
		tab.custom_minimum_size.x = LOOK_TAB_MIN_WIDTH
		tab.pressed.connect(select_look_tab.bind(index))
	var groups: Dictionary = SurvivorLookLabels.GROUPS[_look_tab]
	for title: String in groups:
		if title == SurvivorLookLabels.MALE_ONLY_GROUP and _model.look_sex() != "male":
			continue
		var heading: Label = Label.new()
		heading.text = title
		heading.add_theme_font_size_override("font_size", LOOK_HEADING_FONT_SIZE)
		heading.add_theme_color_override("font_color", LOOK_HEADING_COLOR)
		_look_rows.add_child(heading)
		for key: String in groups[title]:
			_look_rows.add_child(_build_look_slider(key) if SurvivorLook.SLIDERS.has(key) else _build_look_choice(key))
	if _look_tab == SurvivorLookLabels.CLOTHING_TAB:
		var note: Label = Label.new()
		note.text = SurvivorLookLabels.CLOTHING_NOTE
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_color_override("font_color", LOOK_NOTE_COLOR)
		_look_rows.add_child(note)
	_refresh_look_rows()


func _toggle(parent: Control, node_name: String, text: String, pressed: bool) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.toggle_mode = true
	button.button_pressed = pressed
	parent.add_child(button)
	return button


func _build_look_slider(key: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = LOOK_ROW_PREFIX + key
	var title: Label = Label.new()
	title.name = NODE_SLOT_NAME
	title.text = str(SurvivorLookLabels.LABELS.get(key, key))
	title.custom_minimum_size.x = SLOT_NAME_MIN_WIDTH
	row.add_child(title)
	var slider: HSlider = HSlider.new()
	slider.name = NODE_SLIDER
	slider.min_value = SurvivorLook.SLIDERS[key]
	slider.max_value = 1.0
	slider.step = 1.0 / SurvivorLook.SLIDER_STEPS
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_look_slider_changed.bind(key))
	row.add_child(slider)
	var number: Label = Label.new()
	number.name = NODE_VALUE
	number.custom_minimum_size.x = LOOK_NUMBER_MIN_WIDTH
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	return row


func _build_look_choice(key: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = LOOK_ROW_PREFIX + key
	var title: Label = Label.new()
	title.name = NODE_SLOT_NAME
	title.text = str(SurvivorLookLabels.LABELS.get(key, key))
	title.custom_minimum_size.x = SLOT_NAME_MIN_WIDTH
	row.add_child(title)
	var previous: Button = Button.new()
	previous.name = NODE_PREVIOUS
	previous.text = PREVIOUS_TEXT
	previous.pressed.connect(_on_look_cycle_pressed.bind(key, -1))
	row.add_child(previous)
	var value: Label = Label.new()
	value.name = NODE_VALUE
	value.custom_minimum_size.x = VALUE_MIN_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	var next: Button = Button.new()
	next.name = NODE_NEXT
	next.text = NEXT_TEXT
	next.pressed.connect(_on_look_cycle_pressed.bind(key, 1))
	row.add_child(next)
	return row


## Makes the rows of the shown tab show the model's values (a top change
## also moves the jacket row).
func _refresh_look_rows() -> void:
	for row: Node in _look_rows.get_children():
		var row_name: String = str(row.name)
		if not row_name.begins_with(LOOK_ROW_PREFIX) or row.is_queued_for_deletion():
			continue
		var key: String = row_name.trim_prefix(LOOK_ROW_PREFIX)
		var value: Variant = _model.look_value(key)
		if SurvivorLook.SLIDERS.has(key):
			(row.get_node(NODE_SLIDER) as HSlider).set_value_no_signal(float(value))
			(row.get_node(NODE_VALUE) as Label).text = str(roundi(float(value) * SurvivorLook.SLIDER_STEPS))
		else:
			(row.get_node(NODE_VALUE) as Label).text = SurvivorLookLabels.option_text(key, str(value))


func _on_look_slider_changed(value: float, key: String) -> void:
	if _model == null or not _model.set_look_value(key, snappedf(value, 1.0 / SurvivorLook.SLIDER_STEPS)):
		return
	_refresh_look_rows()
	_refresh_preview()


func _on_look_cycle_pressed(key: String, step: int) -> void:
	if _model == null:
		return
	var options: PackedStringArray = SurvivorLook.options_of(key)
	var index: int = posmod(options.find(str(_model.look_value(key))) + step, options.size())
	if not _model.set_look_value(key, options[index]):
		return
	_refresh_look_rows()
	_refresh_preview()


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
	create_requested.emit(str(checked.event[CharacterProfile.KEY_NAME]), (checked.event[CharacterProfile.KEY_APPEARANCE] as Dictionary).duplicate(), PackedStringArray(checked.event[CharacterProfile.KEY_TRAITS]), (checked.event.get(CharacterProfile.KEY_LOOK, {}) as Dictionary).duplicate(true))
