class_name ClientView
extends Node3D
## Client-only camera, input and world presentation.
## Never instantiated on the server (docs/09 §11).

@onready var _camera: Camera3D = %Camera
@onready var _players_root: Node3D = %Players
@onready var _zombies_root: Node3D = %Zombies
@onready var _npcs_root: Node3D = %Npcs
@onready var _npc_debug_path_root: Node3D = %NpcDebugPathRoot
@onready var _world_items_root: Node3D = %WorldItems
@onready var _structures_root: Node3D = %Structures
@onready var _world_map_root: Node3D = %WorldMap
@onready var _map_label: Label = %MapLabel
@onready var _left_hud_panel: PanelContainer = %LeftHudPanel
@onready var _left_hud_stack: VBoxContainer = %LeftHudStack
@onready var _survival_label: Label = %SurvivalLabel
@onready var _event_log_label: Label = %EventLogLabel
@onready var _attack_result_label: Label = %AttackResultLabel
@onready var _inventory_label: Label = %InventoryLabel
@onready var _consume_result_label: Label = %ConsumeResultLabel
@onready var _trade_label: Label = %TradeLabel
@onready var _containers_root: Node3D = %Containers
@onready var _container_label: Label = %ContainerLabel
@onready var _build_label: Label = %BuildLabel
@onready var _right_hud_panel: PanelContainer = %RightHudPanel
@onready var _right_hud_stack: VBoxContainer = %RightHudStack
@onready var _npc_debug_panel: PanelContainer = %NpcDebugPanel
@onready var _npc_debug_label: Label = %NpcDebugLabel
@onready var _dialogue_panel: PanelContainer = %DialoguePanel
@onready var _dialogue_label: Label = %DialogueLabel
@onready var _creation_screen: CharacterCreationScreen = %CharacterCreationScreen

## Children of a player's visual.
const PLAYER_BODY_NODE: String = "Body"
const PLAYER_TAG_NODE: String = "NameTag"
## CanvasLayer of the settings screen: above the HUD (layer 1) and the
## crafting window.
const SETTINGS_LAYER: int = 10
const CRAFTING_LAYER: int = 5
## How far from the middle of a fire a pan stands when others cook there too.
const SHARED_FIRE_M: float = 0.15

var _settings: CameraSettings = null
var _presentation: ClientPresentationSettings = null
var _network: NetworkService = null
var _state: ClientWorldState = null
var _zombie_module: ZombieNetModule
var _zombie_state: ClientZombieState = null
var _npc_state: ClientNpcState = null
var _npc_visuals: NpcVisuals = null
var _npc_debug_module: NpcDebugNetModule = null
var _npc_debug_presentation: NpcDebugPresentation = null
var _survival_state: ClientSurvivalState = null
var _combat_module: CombatNetModule = null
var _combat_feel: CombatFeel
## F-17: fire / reload requests and what is shown of the guns.
var _firearm_module: FirearmNetModule = null
var _firearm_view: FirearmView
var _firearm_catalog: FirearmCatalog
var _scope: ScopeView = null
## The orbit pitch when the scope was taken to the eye.
var _pitch_before_scope: float = 0.0
## The gun the inventory cursor was on last: attachments go on that one.
var _last_gun_id: String = ""
## The gun the server was told is raised ("" = none).
var _raised_gun_id: String = ""
var _grenade_module: GrenadeNetModule = null
var _grenade_view: GrenadeView
var _intent_sender: MoveIntentSender = null
var _attack_policy: AttackIntentPolicy = null
var _yaw: float = 0.0
var _pitch: float = 0.0
var _camera_distance_m: float = 0.0
var _target_height_offset_m: float = 0.0
## How far the camera has come to the shoulder of an aiming player, 0 .. 1.
var _aim_share: float = 0.0
## player_id -> Node3D "Player_<id>" with the children "Body" (the capsule,
## MeshInstance3D) and "NameTag" (Label3D).
var _player_visuals: Dictionary[String, Node3D] = {}
## player_id -> what the capsule and the name tag were last built from
## (the mirrors change many times a second; meshes are rebuilt on change).
var _player_look_keys: Dictionary[String, String] = {}
var _player_actors: Dictionary[String, StyleAActor] = {}
## C plan 3D: player_id -> the detailed model of a player with a detailed
## look (its actor is the one in _player_actors). It must stay referenced
## while its actor lives: the actor's signals call into it.
var _player_parts: Dictionary[String, SurvivorParts] = {}
## player_id -> the detailed look and its hash, copied once per character
## change (not per position update) and dropped when the rows change.
var _player_looks: Dictionary[String, Dictionary] = {}
var _player_look_hashes: Dictionary[String, int] = {}
## player_id -> the visible wear (C plan step 4), cached with the look; its
## hash is part of _player_look_hashes, so the model changes only with it.
var _player_wear: Dictionary[String, Dictionary] = {}
var _player_run_threshold_mps: float = 0.0
var _player_snapshot_hz: float = 20.0
## One MultiMesh per zombie state/material; ids map to their last transform
## only for presentation queries and tests, never to one node per zombie.
var _zombie_batches: Dictionary[String, MultiMeshInstance3D] = {}
var _zombie_transforms: Dictionary[String, Transform3D] = {}
## Where each zombie is drawn between two snapshots (docs/15 ZS-02), the
## server time between the last two and the tick of the last one.
var _zombie_tracks: Dictionary[String, SnapshotTrack] = {}
var _zombie_interval_sec: float = 0.0
var _zombie_snapshot_tick: int = ClientZombieState.NO_TICK
## Zombies of each batch in the order of its instances.
var _zombie_batch_ids: Dictionary[String, PackedStringArray] = {}
var _zombie_actors: Dictionary[String, StyleAActor] = {}
## C plan step 5: zombies of detailed survivors show the survivor's own
## model (SurvivorParts, turned). The key is what the model shows now, so
## a snapshot never applies the look again.
var _zombie_parts: Dictionary[String, SurvivorParts] = {}
var _zombie_detail_keys: Dictionary[String, int] = {}
## New zombies of the dead whose person is still drawn: not drawn yet.
var _rise_hold: ZombieRiseHold = ZombieRiseHold.new()
var _zombie_capsule_mesh: CapsuleMesh = null
var _dead_player_material: StandardMaterial3D = null
var _zombie_materials: Dictionary[String, StandardMaterial3D] = {}
var _event_lines: PackedStringArray = []
var _attack_result_until_sec: float = 0.0
var _inventory_module: InventoryNetModule = null
## Flood guard of the consume key (same rule as the attack guard).
var _consume_policy: AttackIntentPolicy = null
## Static item definitions: names for the HUD and "is this consumable".
var _item_catalog: ItemCatalog = null
var _consume_result_until_sec: float = 0.0
## Hash of the inventory mirror the HUD summary was built from.
var _inventory_signature: int = 0
## Ids of the carried items that are not broken (see _tell_what_broke).
var _whole_items: Dictionary[String, bool] = {}
## Lie down / get up requests go through the survival module (P2-T8).
var _survival_module: SurvivalNetModule = null
## Flood guard of the rest key (same rule as the attack guard).
var _rest_policy: AttackIntentPolicy = null
## Lie prone / stand up requests and everybody's posture (P2-T11).
var _posture_module: PostureNetModule = null
var _posture_state: ClientPostureState = null
## Flood guard of the prone key (the interval of the rest key).
var _posture_policy: AttackIntentPolicy = null
## The player a "use on another player" key would name now (P2-T12), as
## last shown in the HUD ("" = nobody).
var _treat_target: String = ""
## Markers of the items lying in the world (P2-T15) and the hash of the
## mirror rows they were last built from.
var _world_item_markers: WorldItemMarkers = null
var _world_items_signature: int = 0
## The carried stack the inventory cursor is on (P2-T15; "" = nothing) and
## its position in the cursor order, kept so the cursor stays in place when
## its stack leaves the inventory.
var _selected_item_id: String = InventorySelectionPolicy.NO_SELECTION
var _selected_index: int = 0
## Flood guard of the drop key (same rule as the attack guard).
var _drop_policy: AttackIntentPolicy = null
## The world item the pickup key would name now (P2-T15), as last shown in
## the HUD ("" = nothing in reach).
var _pickup_candidate: String = ""
## Trade requests and the mirror of the local player's trade (P2-T16).
var _trade_module: TradeNetModule = null
var _trade_state: ClientTradeState = null
## Flood guard of the trade keys (same rule as the attack guard).
var _trade_policy: AttackIntentPolicy = null
## Wardrobe (C plan 3E-2): flood guard and which items are clothing.
var _wear_policy: AttackIntentPolicy = null
var _wearables: WearableCatalog = null
## Character names and appearance, and the creation request (P2-T9).
var _character_module: CharacterNetModule = null
var _character_state: ClientCharacterState = null
## Trait definitions (names for the HUD line of the own character's traits).
var _trait_catalog: TraitCatalog = null
## Appearance definitions the placeholder look is computed from (the
## module's when connected, so the client and the mirror agree).
var _appearance_catalog: AppearanceCatalog = AppearanceCatalog.new()
## The map layout the server sent with the join (P3-2) and the placeholder
## map built from it: ground, edges and the cell overlay.
var _map: ClientWorldMap = null
var _world_map: WorldMapVisuals = null
## F-34: rivers, bridges, trees and streets around the local player.
var _terrain_visuals: TerrainVisuals = null
## What the local player sees: line of sight, darkening, camera pull-in (docs/11 §2.22).
var _vision: VisionPresenter = null
var _vision_hidden_items: int = 0
## busan-phase0: the terrain GroundHeight reads the drawn heights from
## (unbound when this view goes away).
var _ground_terrain: ClientTerrain = null
## The cell the local player is in, as last shown in the HUD ("" = not
## known) and what that HUD line was built from.
var _current_cell_id: String = ""
var _map_hud_key: String = ""
## Containers (P3-3): the requests and the mirror, the static definitions
## (names), the markers and the hash of the mirror rows they were built from.
var _container_module: ContainerNetModule = null
var _container_state: ClientContainerState = null
var _container_catalog: ContainerCatalog = null
var _container_markers: ContainerMarkers = null
## Player bodies lying in the world (container rows with a body; corpse-loot).
var _body_visuals: BodyVisuals = null
var _containers_signature: int = 0
var _storage_visual_signature: int = 0
var _item_surfaces_stale: bool = false
var _container_bodies_stale: bool = false
## Flood guard of the container keys (same rule as the attack guard).
var _container_policy: AttackIntentPolicy = null
## The container the open key would name now, as last shown in the HUD ("" =
## none in reach).
var _container_candidate: String = ContainerIntentPolicy.NO_CONTAINER
## The stack inside the open container the container cursor is on ("" =
## nothing) and its position in the cursor order.
var _container_selected_id: String = ContainerIntentPolicy.NO_SELECTION
var _container_selected_index: int = 0
## What the container HUD block was last built from.
var _container_hud_key: String = ""
## P3-4b is isolated in BuildPresentation so this shared view only wires it.
var _build_presentation: BuildPresentation = null
## F-9: the local player's skill levels (owner-only mirror).
var _skill_state: ClientSkillState = null
## Status indicators: the local player's levels (owner-only mirror) and the
## row of icons under the survival text (built on first use).
var _status_state: ClientStatusState = null
var _status_icon_row: HFlowContainer = null
var _status_icon_ids: PackedStringArray = []
## F-31: talk requests and the mirror of the local player's conversation.
var _dialogue_module: NpcDialogueNetModule = null
var _dialogue_state: ClientDialogueState = null
## Flood guard of the talk keys (same rule as the attack guard).
var _talk_policy: AttackIntentPolicy = null
## The NPC the talk key would name now, as last shown in the panel ("" =
## nobody in reach).
var _talk_candidate: String = NpcTalkIntentPolicy.NO_NPC
## Until when the last line of a conversation that ended stays in the panel.
var _dialogue_closed_until_sec: float = 0.0
## What the dialogue panel was last built from.
var _dialogue_hud_key: String = ""
## The player's own settings and the settings screen (docs/11 §22). The
## logic lives in UserSettingsController and SettingsMenu; this view only
## gives them its camera, sun, environment and window and asks them whether
## game input is on.
var _user_settings: UserSettingsController = null
var _settings_menu: SettingsMenu = null
## F-8: what the local player can make and who makes what.
var _crafting_module: CraftingNetModule = null
var _crafting_window: CraftingWindow = null
## The build menu, null until there is a world to build in.
var _build_window: BuildWindow = null
var _recipes: RecipeCatalog = null


func _ready() -> void:
	var mood: EnvironmentMoodSettings = %WorldEnvironment.environment as EnvironmentMoodSettings
	if mood != null:
		mood.apply_to_sun(%Sun)
	%VersionLabel.text = BuildInfo.summary()
	_settings = CameraSettings.load_or_default()
	var errors: PackedStringArray = _settings.validate()
	if not errors.is_empty():
		GameLogger.error("presentation", "invalid camera settings; using built-in defaults", {"errors": "; ".join(errors), "operation": "client_view_ready"})
		_settings = CameraSettings.new()
	_presentation = ClientPresentationSettings.load_or_default()
	errors = _presentation.validate()
	if not errors.is_empty():
		GameLogger.error("presentation", "invalid client presentation settings; using built-in defaults", {"errors": "; ".join(errors), "operation": "client_view_ready"})
		_presentation = ClientPresentationSettings.new()
	# The player's settings change this view's own copies (sensitivity,
	# camera distance, keys); the shared loaded resources stay as shipped.
	_user_settings = UserSettingsController.for_client(_settings, _presentation, CombatFeelSettings.load_or_default())
	_settings = _user_settings.camera_settings()
	_presentation = _user_settings.presentation_settings()
	_apply_hud_style()
	_yaw = 0.0
	_pitch = _settings.initial_pitch_rad
	_camera_distance_m = _settings.camera_distance_m
	_target_height_offset_m = 0.0
	_intent_sender = MoveIntentSender.new(
		_settings.move_resend_interval_sec,
		_settings.direction_change_epsilon,
		_settings.yaw_change_epsilon_rad
	)
	_attack_policy = AttackIntentPolicy.new(_presentation.attack_min_interval_sec)
	_consume_policy = AttackIntentPolicy.new(_presentation.consume_min_interval_sec)
	_rest_policy = AttackIntentPolicy.new(_presentation.rest_min_interval_sec)
	_posture_policy = AttackIntentPolicy.new(_presentation.rest_min_interval_sec)
	_drop_policy = AttackIntentPolicy.new(_presentation.drop_min_interval_sec)
	_trade_policy = AttackIntentPolicy.new(_presentation.trade_min_interval_sec)
	_wear_policy = AttackIntentPolicy.new(_presentation.wear_min_interval_sec)
	_item_catalog = ItemCatalog.load_directory()
	_wearables = WearableCatalog.load_directory()
	var movement: GameplaySettings = GameplaySettings.load_or_default()
	_player_run_threshold_mps = (movement.move_speed_mps + movement.run_speed_mps) * 0.5
	_world_item_markers = WorldItemMarkers.new(_world_items_root, _item_catalog, _presentation)
	_world_map = WorldMapVisuals.new(_world_map_root, _presentation)
	_terrain_visuals = TerrainVisuals.new(self, TerrainPresentationSettings.load_or_default())
	_npc_visuals = NpcVisuals.new(_npcs_root, _presentation)
	_vision = VisionPresenter.new()
	_npc_visuals.shows = _vision.shows
	_world_item_markers.shows = _vision.shows
	_combat_feel = CombatFeel.new(_user_settings.combat_feel_settings(), _camera, _combat_actor, _combat_position)
	_npc_visuals.start_fall = _combat_feel.show_fall
	add_child(_combat_feel)
	_firearm_catalog = FirearmCatalog.load_directory()
	_firearm_view = FirearmView.new(_firearm_catalog, FirearmSettings.load_or_default(), _combat_actor)
	add_child(_firearm_view)
	_scope = ScopeView.new()
	add_child(_scope)
	_grenade_view = GrenadeView.new(GrenadeSettings.load_or_default(), _combat_actor)
	add_child(_grenade_view)
	_container_policy = AttackIntentPolicy.new(_presentation.container_min_interval_sec)
	_talk_policy = AttackIntentPolicy.new(_presentation.npc_talk_min_interval_sec)
	_container_catalog = ContainerCatalog.load_directory()
	_container_markers = ContainerMarkers.new(_containers_root, _container_catalog, _presentation)
	_body_visuals = BodyVisuals.new(_containers_root)
	_body_visuals.player_body_gone.connect(_on_player_body_gone)
	var shared_keys: PackedStringArray = _presentation.keys_shared_with(_settings)
	if not shared_keys.is_empty():
		GameLogger.error("presentation", "presentation keys are also movement, pickup or camera-height keys", {"settings": ", ".join(shared_keys), "operation": "client_view_ready"})
	ClientInputActions.register(_settings, _presentation)
	SurvivorParts.read_ahead()
	_prepare_player_resources()
	_prepare_zombie_resources()
	_creation_screen.create_requested.connect(_on_create_requested)
	_setup_settings_menu()
	_setup_crafting_window()
	_apply_mouse_mode()
	_update_camera()
	_bind_network.call_deferred()
	GameLogger.info("presentation", "client view ready", {"display_driver": DisplayServer.get_name()})


## Applies one data-driven treatment to the stacked HUD columns. The scene
## owns layout; presentation settings own contrast and spacing.
func _apply_hud_style() -> void:
	_left_hud_panel.offset_right = _left_hud_panel.offset_left + float(_presentation.hud_left_column_width_px)
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = _presentation.hud_panel_color
	panel_style.content_margin_left = float(_presentation.hud_panel_padding_px)
	panel_style.content_margin_top = float(_presentation.hud_panel_padding_px)
	panel_style.content_margin_right = float(_presentation.hud_panel_padding_px)
	panel_style.content_margin_bottom = float(_presentation.hud_panel_padding_px)
	panel_style.corner_radius_top_left = _presentation.hud_panel_corner_radius_px
	panel_style.corner_radius_top_right = _presentation.hud_panel_corner_radius_px
	panel_style.corner_radius_bottom_left = _presentation.hud_panel_corner_radius_px
	panel_style.corner_radius_bottom_right = _presentation.hud_panel_corner_radius_px
	for panel: PanelContainer in [_left_hud_panel, _right_hud_panel, _npc_debug_panel, _dialogue_panel]:
		panel.add_theme_stylebox_override(&"panel", panel_style.duplicate() as StyleBox)
	for stack: VBoxContainer in [_left_hud_stack, _right_hud_stack]:
		stack.add_theme_constant_override(&"separation", _presentation.hud_stack_separation_px)
	var column_labels: Array[Label] = [
		_survival_label,
		_inventory_label,
		_trade_label,
		_event_log_label,
		_container_label,
		_build_label,
		_npc_debug_label,
		_dialogue_label,
	]
	for label: Label in column_labels:
		label.add_theme_color_override(&"font_outline_color", _presentation.hud_text_outline_color)
		label.add_theme_constant_override(&"outline_size", _presentation.hud_text_outline_size_px)
	for label: Label in [_survival_label, _inventory_label, _trade_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _exit_tree() -> void:
	if _vision != null:
		_vision.shutdown()
	GroundHeight.unbind(_ground_terrain)
	if _npc_debug_presentation != null:
		_npc_debug_presentation.shutdown()
	if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var orbit: Vector2 = CameraOrbitMath.apply_mouse_delta(
			_yaw,
			_pitch,
			_user_settings.mouse_look_delta(motion.relative),
			_mouse_step_rad(),
			_settings.min_pitch_rad,
			_settings.max_pitch_rad
		)
		_yaw = orbit.x
		_pitch = orbit.y
		_update_camera()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button: InputEventMouseButton = event as InputEventMouseButton
		var steps_farther: int = 0
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			steps_farther = -1
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			steps_farther = 1
		if steps_farther != 0:
			_camera_distance_m = CameraOrbitMath.zoom_distance(_camera_distance_m, steps_farther, _settings.zoom_step_m, _settings.min_camera_distance_m, _settings.max_camera_distance_m)
			_update_camera()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var in_world: bool = _state != null and _state.players.has(_state.local_player_id)
	if _rise_hold.step(delta):
		_sync_zombie_visuals()
	_move_zombies(delta)
	_simplify_zombies(delta)
	_tend_fires()
	_update_vision(in_world)
	if _terrain_visuals.update_building_decor(_local_player_position(), in_world):
		_item_surfaces_stale = true
	if _item_surfaces_stale:
		_sync_world_item_markers()
	if _container_bodies_stale:
		_container_bodies_stale = false
		_sync_container_markers()
	if _attack_result_label.visible and _now_sec() >= _attack_result_until_sec:
		_attack_result_label.visible = false
	if _consume_result_label.visible and _now_sec() >= _consume_result_until_sec:
		_consume_result_label.visible = false
	if _dialogue_closed_until_sec > 0.0 and _now_sec() >= _dialogue_closed_until_sec:
		_dialogue_closed_until_sec = 0.0
		_refresh_dialogue_hud()


## Whoever cooks kneels at the fire (docs/11 §2.23), and so does whoever
## makes something: with the recipe's pot or pan on the fire, or without a fire
## by hand (§2.32). At a workbench it is done standing.
func _tend_fires() -> void:
	if _build_presentation == null:
		return
	var works: ClientCraftingState = _crafting_module.client_state if _crafting_module != null else ClientCraftingState.new()
	var pots: PackedStringArray = []
	var busy_fires: Array = _player_actors.keys().map(works.place_of)
	for player_id: String in _player_actors:
		if works.recipe_of(player_id).is_empty():
			_player_actors[player_id].tend(_build_presentation.cooking_place(player_id), _build_presentation.food_over_fire(player_id))
			continue
		var place_id: String = works.place_of(player_id)
		var fire: Variant = _build_presentation.fire_place(place_id)
		var recipe: RecipeDefinition = _recipes.get_recipe(works.recipe_of(player_id))
		if fire != null:
			pots.append(place_id)
			if busy_fires.count(place_id) > 1:
				# shortcut: each pan stands on its cook's side; those of two who
				# kneel shoulder to shoulder still touch.
				var side: Vector3 = _player_actors[player_id].global_position - (fire as Vector3)
				fire = (fire as Vector3) + Vector3(side.x, 0.0, side.z).limit_length(SHARED_FIRE_M)
		_player_actors[player_id].tend(fire, recipe.any_tool_of[0] if recipe != null and not recipe.any_tool_of.is_empty() else "", fire == null, _build_presentation.bench_place(place_id),
			_build_presentation.garden_place(place_id), works.recipe_of(player_id) == FarmRules.ACTION_HARVEST)
	_build_presentation.visuals().show_pots(pots)


func _physics_process(delta: float) -> void:
	_update_camera(delta)
	if Input.is_action_just_pressed(ClientInputActions.NPC_DEBUG_OVERLAY) and _npc_debug_presentation != null and not _settings_menu_blocks_input():
		_npc_debug_presentation.toggle()
		_npc_debug_panel.visible = _npc_debug_presentation.is_open()
	if _npc_debug_presentation != null:
		_npc_debug_presentation.tick(_npc_state)
	_update_batched_label_focus()
	_update_treat_target()
	_update_pickup_candidate()
	_update_container_candidate()
	_update_talk_candidate()
	_update_map_hud()
	_refresh_crafting()
	# No game input while the character creation screen (P2-T9), the settings
	# screen (docs/11 §22), the crafting window or the build menu is open; all but
	# the first stop a moving character.
	if not is_game_input_enabled():
		_grenade_view.clear_aim()
		_update_firearm_aim(false)
		if _settings_menu_blocks_input() or _list_window_blocks_input():
			_send_stop_intent()
		return
	if Input.is_action_just_pressed(ClientInputActions.CAMERA_HEIGHT_UP):
		_target_height_offset_m = CameraOrbitMath.target_height_offset(_target_height_offset_m, 1, _settings.target_height_step_m, _settings.min_target_height_offset_m, _settings.max_target_height_offset_m)
		_update_camera()
	if Input.is_action_just_pressed(ClientInputActions.CAMERA_HEIGHT_DOWN):
		_target_height_offset_m = CameraOrbitMath.target_height_offset(_target_height_offset_m, -1, _settings.target_height_step_m, _settings.min_target_height_offset_m, _settings.max_target_height_offset_m)
		_update_camera()
	# P3-3: the container keys. The cursor is local; the others ask the server.
	if Input.is_action_just_pressed(ClientInputActions.CONTAINER_OPEN):
		if Input.is_action_pressed(ClientInputActions.TREAT_OTHER):
			_press_container_lock()
		else:
			_press_container_open()
	if Input.is_action_just_pressed(ClientInputActions.CONTAINER_PREVIOUS):
		move_container_selection(-1)
	if Input.is_action_just_pressed(ClientInputActions.CONTAINER_NEXT):
		move_container_selection(1)
	if Input.is_action_just_pressed(ClientInputActions.CONTAINER_TAKE):
		_request_container_take()
	if Input.is_action_just_pressed(ClientInputActions.CONTAINER_PUT):
		_request_container_put()
	# F-31: the talk keys. Only ids are sent; the server decides.
	if Input.is_action_just_pressed(ClientInputActions.NPC_TALK):
		_press_talk()
	if Input.is_action_just_pressed(ClientInputActions.NPC_TALK_END):
		_press_talk_end()
	for number: int in range(1, ClientInputActions.TALK_CHOICE_COUNT + 1):
		if Input.is_action_just_pressed(ClientInputActions.talk_choice_action(number)):
			_press_talk_choice(number)
	var was_build_mode: bool = _build_presentation != null and _build_presentation.is_build_mode()
	var build_input: Dictionary = _build_presentation.tick(_camera, _map) if _build_presentation != null else {"attack": false, "pickup": false}
	if _build_presentation != null and was_build_mode != _build_presentation.is_build_mode():
		# Rebuild only the local look key so its private material override and
		# name tag gain/lose the build-mode opacity immediately.
		_sync_player_visuals()
		_refresh_dialogue_hud()
		_refresh_survival_hud()
	# P3-2: the cell overlay, a testing aid (local only).
	if Input.is_action_just_pressed(ClientInputActions.CELL_OVERLAY):
		set_cell_overlay_visible(not is_cell_overlay_visible())
	# P2-T15: the inventory cursor (local only) and putting the selected
	# stack down.
	if Input.is_action_just_pressed(ClientInputActions.SELECT_PREVIOUS):
		move_selection(-1)
	if Input.is_action_just_pressed(ClientInputActions.SELECT_NEXT):
		move_selection(1)
	if Input.is_action_just_pressed(ClientInputActions.DROP):
		_request_drop_selected()
	# C plan 3E-2: the wardrobe keys. Only ids are sent; the server decides.
	if Input.is_action_just_pressed(ClientInputActions.WEAR_TOGGLE):
		press_wear_toggle()
	if Input.is_action_just_pressed(ClientInputActions.WEAR_RESTORE):
		press_wear_restore()
	# C plan step 4: grooming intents; the server decides.
	if Input.is_action_just_pressed(ClientInputActions.TRIM):
		press_trim()
	if Input.is_action_just_pressed(ClientInputActions.WASH):
		press_wash()
	# P2-T16: the trade keys. What each means depends on the mirrored session.
	if Input.is_action_just_pressed(ClientInputActions.TRADE_REQUEST):
		_request_trade()
	if Input.is_action_just_pressed(ClientInputActions.TRADE_ACCEPT):
		_press_trade_accept()
	if Input.is_action_just_pressed(ClientInputActions.TRADE_DECLINE):
		_press_trade_decline()
	if Input.is_action_just_pressed(ClientInputActions.TRADE_OFFER_ADD):
		_change_trade_offer(_presentation.trade_offer_step)
	if Input.is_action_just_pressed(ClientInputActions.TRADE_OFFER_REMOVE):
		_change_trade_offer(-_presentation.trade_offer_step)
	# F-17: while the aim button is held the attack button fires the gun (or
	# throws the grenade under the cursor) and the rest key reloads it;
	# otherwise both mean what they always meant.
	var aiming: bool = Input.is_action_pressed(ClientInputActions.AIM) and not (_build_presentation != null and _build_presentation.is_build_mode())
	var grenade_id: String = str(_selected_grenade().get("item_instance_id", ""))
	_update_firearm_aim(aiming and grenade_id.is_empty())
	if aiming and not grenade_id.is_empty():
		_aim_grenade(grenade_id)
	else:
		_grenade_view.clear_aim()
	if aiming and grenade_id.is_empty():
		_firearm_input()
	elif not aiming and Input.is_action_just_pressed(ClientInputActions.ATTACK) and not bool(build_input["attack"]):
		_request_melee_attack()
	for action: StringName in ClientInputActions.USE_ACTION_KINDS:
		if Input.is_action_just_pressed(action):
			_request_use(ClientInputActions.USE_ACTION_KINDS[action])
	if Input.is_action_just_pressed(ClientInputActions.REST) and not aiming:
		_request_rest()
	if Input.is_action_just_pressed(ClientInputActions.PRONE):
		_request_prone()
	if _network == null or _state == null or _state.local_player_id.is_empty():
		return
	var sample: Vector2 = Vector2(
		Input.get_axis(ClientInputActions.MOVE_LEFT, ClientInputActions.MOVE_RIGHT),
		Input.get_axis(ClientInputActions.MOVE_BACKWARD, ClientInputActions.MOVE_FORWARD)
	)
	var local_intent: Vector2 = InputIntentMath.sample_to_local_intent(sample, _settings.input_deadzone)
	var world_intent: Vector2 = InputIntentMath.camera_relative_direction(local_intent, _yaw)
	var sprinting: bool = Input.is_action_pressed(ClientInputActions.SPRINT)
	var now_sec: float = float(Time.get_ticks_msec()) / 1000.0
	if _intent_sender.should_send(world_intent, _yaw, now_sec, sprinting, _firearm_view.is_aiming()):
		_network.send_move_intent(world_intent, _yaw, sprinting)
	if Input.is_action_just_pressed(ClientInputActions.PICKUP) and not bool(build_input["pickup"]):
		_request_nearest_pickup()


func _bind_network() -> void:
	var bootstrap: GameBootstrap = get_parent() as GameBootstrap
	if bootstrap == null or bootstrap.get_client_view() != self:
		GameLogger.error("presentation", "client view has no owning bootstrap", {"operation": "bind_network"})
		return
	_network = bootstrap.get_network()
	if _network == null:
		return
	_state = _network.client_state
	_player_snapshot_hz = _network.get_settings().snapshot_rate_hz
	if not _state.changed.is_connected(_on_world_state_changed):
		_state.changed.connect(_on_world_state_changed)
	_bind_zombies(_network.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule)
	var npc_module: NpcNetModule = _network.get_module(NpcNetModule.MODULE_NAME) as NpcNetModule
	if npc_module != null:
		_npc_state = npc_module.client_state
		if not _npc_state.changed.is_connected(_on_npc_state_changed):
			_npc_state.changed.connect(_on_npc_state_changed)
			_npc_state.npc_removed.connect(_on_npc_removed)
	_npc_debug_module = _network.get_module(NpcDebugNetModule.MODULE_NAME) as NpcDebugNetModule
	if _npc_debug_module != null:
		_npc_debug_presentation = NpcDebugPresentation.new(_npc_debug_path_root, _npc_debug_label, _camera, _presentation, _npc_debug_module)
	_survival_module = _network.get_module(SurvivalNetModule.MODULE_NAME) as SurvivalNetModule
	if _survival_module != null:
		_survival_state = _survival_module.client_state
		if not _survival_state.changed.is_connected(_on_survival_state_changed):
			_survival_state.changed.connect(_on_survival_state_changed)
		if not _survival_state.event_received.is_connected(_on_survival_event):
			_survival_state.event_received.connect(_on_survival_event)
		if not _survival_module.rest_result.is_connected(_on_rest_result):
			_survival_module.rest_result.connect(_on_rest_result)
	_posture_module = _network.get_module(PostureNetModule.MODULE_NAME) as PostureNetModule
	if _posture_module != null:
		_posture_state = _posture_module.client_state
		# A posture changes what the capsules and the HUD show, like survival.
		if not _posture_state.changed.is_connected(_on_survival_state_changed):
			_posture_state.changed.connect(_on_survival_state_changed)
		if not _posture_module.posture_result.is_connected(_on_posture_result):
			_posture_module.posture_result.connect(_on_posture_result)
	_combat_module = _network.get_module(CombatNetModule.MODULE_NAME) as CombatNetModule
	if _combat_module != null:
		if not _combat_module.melee_result.is_connected(_on_melee_result):
			_combat_module.melee_result.connect(_on_melee_result)
		if not _combat_module.combat_event.is_connected(_on_combat_event):
			_combat_module.combat_event.connect(_on_combat_event)
	_firearm_module = _network.get_module(FirearmNetModule.MODULE_NAME) as FirearmNetModule
	if _firearm_module != null and not _firearm_module.firearm_event.is_connected(_on_firearm_event):
		_firearm_module.firearm_event.connect(_on_firearm_event)
		_firearm_module.fire_result.connect(_on_firearm_result)
		_firearm_module.reload_result.connect(_on_firearm_result)
		_firearm_module.fit_result.connect(_on_firearm_result)
	_grenade_module = _network.get_module(GrenadeNetModule.MODULE_NAME) as GrenadeNetModule
	if _grenade_module != null and not _grenade_module.grenade_event.is_connected(_on_grenade_event):
		_grenade_module.grenade_event.connect(_on_grenade_event)
		_grenade_module.throw_result.connect(_on_throw_result)
	_inventory_module = _network.get_module(InventoryNetModule.MODULE_NAME) as InventoryNetModule
	if _inventory_module != null and not _inventory_module.consume_result.is_connected(_on_consume_result):
		_inventory_module.consume_result.connect(_on_consume_result)
	if _inventory_module != null and not _inventory_module.use_on_result.is_connected(_on_use_on_result):
		_inventory_module.use_on_result.connect(_on_use_on_result)
	if _inventory_module != null and not _inventory_module.treatment_seen.is_connected(_on_treatment_seen):
		_inventory_module.treatment_seen.connect(_on_treatment_seen)
	if _inventory_module != null and not _inventory_module.drop_result.is_connected(_on_drop_result):
		_inventory_module.drop_result.connect(_on_drop_result)
	if not _network.pickup_result.is_connected(_on_pickup_result):
		_network.pickup_result.connect(_on_pickup_result)
	_trade_module = _network.get_module(TradeNetModule.MODULE_NAME) as TradeNetModule
	if _trade_module != null:
		_trade_state = _trade_module.client_state
		if not _trade_state.changed.is_connected(_on_trade_state_changed):
			_trade_state.changed.connect(_on_trade_state_changed)
		if not _trade_state.session_closed.is_connected(_on_trade_closed):
			_trade_state.session_closed.connect(_on_trade_closed)
		if not _trade_state.notice_received.is_connected(_on_trade_notice):
			_trade_state.notice_received.connect(_on_trade_notice)
		if not _trade_module.trade_result.is_connected(_on_trade_result):
			_trade_module.trade_result.connect(_on_trade_result)
	_crafting_module = _network.get_module(CraftingNetModule.MODULE_NAME) as CraftingNetModule
	if _crafting_module != null and not _crafting_module.craft_result.is_connected(_on_craft_result):
		_crafting_module.craft_result.connect(_on_craft_result)
		_crafting_module.client_state.crafting_ended.connect(_on_crafting_ended)
	_character_module = _network.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule
	if _character_module != null:
		_character_state = _character_module.client_state
		var rules: CharacterRules = _character_module.character_rules()
		_appearance_catalog = rules.catalog
		_trait_catalog = rules.traits.catalog if rules.traits != null else null
		_creation_screen.setup(rules)
		if not _character_state.changed.is_connected(_on_character_state_changed):
			_character_state.changed.connect(_on_character_state_changed)
		if not _character_module.create_result.is_connected(_on_create_result):
			_character_module.create_result.connect(_on_create_result)
		if not _character_module.wardrobe_result.is_connected(_on_wardrobe_result):
			_character_module.wardrobe_result.connect(_on_wardrobe_result)
	var cell_module: WorldCellNetModule = _network.get_module(WorldCellNetModule.MODULE_NAME) as WorldCellNetModule
	if cell_module != null:
		_map = cell_module.client_map
		if not _map.changed.is_connected(_on_map_changed):
			_map.changed.connect(_on_map_changed)
	var terrain_module: TerrainNetModule = _network.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	if terrain_module != null:
		_terrain_visuals.bind(terrain_module.client_terrain)
		_ground_terrain = terrain_module.client_terrain
		GroundHeight.bind(_ground_terrain)
		if not _ground_terrain.changed.is_connected(_on_ground_changed):
			_ground_terrain.changed.connect(_on_ground_changed)
		terrain_module.client_terrain.changed.connect(_on_visual_surfaces_changed)
	_container_module = _network.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule
	if _container_module != null:
		_container_state = _container_module.client_state
		if not _container_state.changed.is_connected(_on_container_state_changed):
			_container_state.changed.connect(_on_container_state_changed)
		if not _container_state.session_closed.is_connected(_on_container_closed):
			_container_state.session_closed.connect(_on_container_closed)
		if not _container_module.container_result.is_connected(_on_container_result):
			_container_module.container_result.connect(_on_container_result)
	var structure_module: StructureNetModule = _network.get_module(StructureNetModule.MODULE_NAME) as StructureNetModule
	if structure_module != null:
		var building: BuildingSettings = BuildingSettings.load_or_default()
		var structure_catalog: StructureCatalog = StructureCatalog.load_directory()
		_build_presentation = BuildPresentation.new(_structures_root, _build_label, _presentation, building, structure_catalog, _item_catalog, structure_module, _state)
		_build_presentation.set_garden(CropCatalog.load_directory(), func() -> Array[Dictionary]: return _state.inventory, func() -> String: return _selected_item_id)
		_setup_build_window()
		_vision.bind(structure_module.client_state, structure_catalog, _ground_terrain, building.grid_module_m, MapContentDefinition.load_or_null())
		if _vision.field() != null:
			# A wall with a window in its cladding is drawn with one; none behind
			# the glass of a shop front; walls and doors are cut by the cutaway.
			# (Switched off: the walls are drawn as before it.)
			_build_presentation.visuals().wall_look = _vision.wall_look
			_vision.looks_changed = _build_presentation.visuals().mark_stale
			_vision.cut_area_changed = _on_cut_area_changed
		_terrain_visuals.enable_building_decor(_map, structure_module.client_state, building.grid_module_m)
		if _container_markers != null:
			_container_markers.sight_blocked = _build_presentation.wall_between
		structure_module.client_state.changed.connect(_on_visual_surfaces_changed)
	_dialogue_module = _network.get_module(NpcDialogueNetModule.MODULE_NAME) as NpcDialogueNetModule
	if _dialogue_module != null:
		_dialogue_state = _dialogue_module.client_state
		if not _dialogue_state.changed.is_connected(_refresh_dialogue_hud):
			_dialogue_state.changed.connect(_refresh_dialogue_hud)
		if not _dialogue_state.view_shown.is_connected(_on_dialogue_view_shown):
			_dialogue_state.view_shown.connect(_on_dialogue_view_shown)
		if not _dialogue_state.conversation_closed.is_connected(_on_dialogue_closed):
			_dialogue_state.conversation_closed.connect(_on_dialogue_closed)
		if not _dialogue_module.dialogue_result.is_connected(_on_dialogue_result):
			_dialogue_module.dialogue_result.connect(_on_dialogue_result)
	var skill_module: SkillNetModule = _network.get_module(SkillNetModule.MODULE_NAME) as SkillNetModule
	if skill_module != null:
		_skill_state = skill_module.client_state
		if not _skill_state.changed.is_connected(_refresh_survival_hud):
			_skill_state.changed.connect(_refresh_survival_hud)
		if _build_presentation != null:
			_build_presentation.set_skills(_skill_state, SkillSettings.load_or_default())
	var status_module: StatusNetModule = _network.get_module(StatusNetModule.MODULE_NAME) as StatusNetModule
	if status_module != null:
		_status_state = status_module.client_state
		if not _status_state.changed.is_connected(_refresh_status_hud):
			_status_state.changed.connect(_refresh_status_hud)
	_on_map_changed()
	_sync_creation_screen()
	_sync_player_visuals()
	_sync_zombie_visuals()
	_sync_npc_visuals()
	_sync_world_item_markers()
	_sync_container_markers()
	_refresh_survival_hud()
	_refresh_inventory_hud()
	_refresh_trade_hud()
	_refresh_container_hud()
	_load_recent_events()


func _on_world_state_changed() -> void:
	_sync_player_visuals()
	_sync_world_item_markers()
	_update_camera()
	_refresh_inventory_hud()


## Items lying in the world (P2-T15). The mirror signals every change of
## anything (positions arrive many times a second): the markers are touched
## only when the world items themselves changed.
func _sync_world_item_markers() -> void:
	if _state == null:
		return
	var signature: int = _state.world_items.hash()
	if signature == _world_items_signature and not _item_surfaces_stale:
		return
	_world_items_signature = signature
	_item_surfaces_stale = false
	var cache: Dictionary[Vector2i, ProceduralCellTerrain] = {}
	var surface: Callable = func(at: Vector3) -> float:
		var terrain_height: float = _terrain_visuals.surface_height_at(at, cache)
		var floor_height: float = _build_presentation.visuals().floor_height_at(at) if _build_presentation != null else 0.0
		return maxf(terrain_height, floor_height)
	_world_item_markers.sync(_state.world_items, _local_player_position(), surface)


func _on_visual_surfaces_changed() -> void:
	_item_surfaces_stale = true
	_container_bodies_stale = true


## busan-phase0: the drawn ground may have changed its heights
## (GroundHeight): whatever is placed once and kept is placed again.
func _on_ground_changed() -> void:
	_world_items_signature = -1
	_containers_signature = -1
	_on_visual_surfaces_changed()
	if _build_presentation != null:
		_build_presentation.visuals().mark_stale()
	_sync_player_visuals()
	_sync_zombie_visuals()
	_sync_npc_visuals()


func has_world_item_visual(item_id: String) -> bool:
	return _world_item_markers != null and _world_item_markers.has_marker(item_id)


func world_item_visual_transform(item_id: String) -> Transform3D:
	return _world_item_markers.transform_of(item_id) if _world_item_markers != null else Transform3D()


func world_item_visual_label(item_id: String) -> Label3D:
	return _world_item_markers.label_of(item_id) if _world_item_markers != null else null


func _local_player_position() -> Vector3:
	if _state == null or _state.local_player_id.is_empty() or not _state.players.has(_state.local_player_id):
		return Vector3.ZERO
	return _state.position_of(_state.local_player_id)


## Meshes remain batched while the small set of nearby labels follows the
## local player as it crosses each configured distance boundary.
func _update_batched_label_focus() -> void:
	var focus: Vector3 = _local_player_position()
	if _world_item_markers != null:
		_world_item_markers.update_focus(focus)
	if _container_markers != null:
		_container_markers.update_focus(focus)


func _on_survival_state_changed() -> void:
	_sync_player_visuals()
	_refresh_survival_hud()
	_refresh_trade_hud()
	_refresh_container_hud()


# ------------------------------------------------------------ map (P3-2)

## The server's map layout arrived (or was withdrawn): the ground and the
## edges are rebuilt from it. Nothing here comes from the client's own
## world settings.
func _on_map_changed() -> void:
	_world_map.sync(_map)
	_map_hud_key = ""
	_update_map_hud()


## Id of the world cell the local player is in, by the server's layout and
## the mirrored position ("" while either is unknown).
func current_cell_id() -> String:
	return _current_cell_id


func is_cell_overlay_visible() -> bool:
	return _world_map != null and _world_map.is_overlay_visible()


## Shows or hides the cell borders around the local player (the debug key).
## Local only: nothing is sent.
func set_cell_overlay_visible(visible: bool) -> void:
	_world_map.set_overlay_visible(visible)
	_map_hud_key = ""
	_update_map_hud()


## Keeps the HUD's map line and the cell overlay current: the cell changes
## when the local player moves, without any signal of its own.
func _update_map_hud() -> void:
	var in_world: bool = _map != null and _map.is_known() and _state != null and not _state.local_player_id.is_empty() and _state.players.has(_state.local_player_id)
	var position: Vector3 = _state.position_of(_state.local_player_id) if in_world else Vector3.ZERO
	_current_cell_id = _map.cell_id_at(position) if in_world else ""
	if in_world:
		_world_map.update_overlay(_map, position)
	_terrain_visuals.update(position, in_world)
	var lines: PackedStringArray = ClientPresentationFormatter.build_map_lines(_current_cell_id, position, is_cell_overlay_visible(), _presentation)
	var key: String = "\n".join(lines)
	if key == _map_hud_key and _map_label.visible == not lines.is_empty():
		return
	_map_hud_key = key
	_map_label.text = key
	_map_label.visible = not lines.is_empty()


func _bind_zombies(module: ZombieNetModule) -> void:
	if module == null or module == _zombie_module:
		return
	_zombie_module = module
	_zombie_state = module.client_state
	_zombie_state.changed.connect(_on_zombie_state_changed)
	_zombie_state.zombie_added.connect(_on_zombie_added)
	_zombie_state.zombie_removed.connect(_on_zombie_removed)
	_zombie_state.event_received.connect(_on_zombie_event)


func _on_zombie_state_changed() -> void:
	_sync_zombie_visuals()


func _on_zombie_added(zombie_id: String) -> void:
	# Keep a rig for combat events in this batch. The module already holds
	# its look (event_arriving), so a detailed survivor gets its own model
	# now; the look itself is applied on changed.
	if StyleAModels.actor_model_set() == ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT:
		_ensure_zombie_actor(zombie_id)
	else:
		_sync_zombie_visuals()


func _on_zombie_removed(zombie_id: String) -> void:
	_rise_hold.release(zombie_id)
	_zombie_transforms.erase(zombie_id)
	_zombie_tracks.erase(zombie_id)
	_remove_zombie_actor(zombie_id)
	if StyleAModels.actor_model_set() != ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT:
		_sync_zombie_visuals()


func _on_zombie_event(event: Dictionary) -> void:
	var local_player_id: String = _state.local_player_id if _state != null else ""
	_hold_risen_zombie(event)
	var event_type: String = str(event.get(ZombieNetProtocol.KEY_EVENT_TYPE, ""))
	if event_type in [ZombieService.EVENT_ATTACKED, ZombieService.EVENT_HIT_STRUCTURE]:
		var id: String = str(event[ZombieNetProtocol.KEY_ZOMBIE_ID])
		var zombie: Dictionary = _zombie_state.get_zombie(id)
		var actor: StyleAActor = _zombie_actors.get(id, null)
		if actor != null:
			actor.play_zombie_attack(str(event.get("wound_type", "scratch")), float(zombie.get("yaw", 0.0)))
		if event_type == ZombieService.EVENT_HIT_STRUCTURE and not zombie.is_empty():
			add_child(WoodBlow.new(GroundHeight.lifted(zombie["position"]), bool(event["destroyed"])))
	_combat_feel.on_zombie_event(event, local_player_id)
	_append_event_line(ClientPresentationFormatter.format_zombie_event(event, local_player_id))


## A zombie that just rose from a person waits until that person is gone
## (docs/09 §14.12). Zombies that only come into view never wait.
func _hold_risen_zombie(event: Dictionary) -> void:
	var zombie_id: String = str(event[ZombieNetProtocol.KEY_ZOMBIE_ID])
	match str(event[ZombieNetProtocol.KEY_EVENT_TYPE]):
		ZombieService.EVENT_SPAWNED:
			var origin: String = str(_zombie_look(zombie_id).get(ZombieLook.KEY_ORIGIN, ""))
			if ZombieLook.ORIGINS.has(origin):
				_rise_hold.hold(zombie_id, origin, _zombie_state.get_zombie(zombie_id).get("position", Vector3.ZERO), _presentation.zombie_rise_hold_max_sec)
		ZombieService.EVENT_DIED:
			_rise_hold.release(zombie_id)


## Emitted before the mirror's changed signal hides the body: its zombie is
## drawn from the same frame on.
func _on_npc_removed(npc_id: String) -> void:
	if _rise_hold.release_nearest(ZombieLook.ORIGIN_NPC, _npc_visuals.transform_of(npc_id).origin):
		_sync_zombie_visuals()


## The body of a dead player got up (or was cleared away).
func _on_player_body_gone(position: Vector3) -> void:
	if _rise_hold.release_nearest(ZombieLook.ORIGIN_PLAYER, position):
		_sync_zombie_visuals()


func _on_npc_state_changed() -> void:
	_sync_npc_visuals()


func _on_combat_event(event: Dictionary) -> void:
	if str(event.get(ClientCombatState.KEY_EVENT_TYPE, "")) == ClientCombatState.EVENT_MELEE_ATTACK:
		var actor: StyleAActor = _player_actors.get(str(event[ClientCombatState.KEY_ATTACKER_ID]), null)
		if actor != null:
			actor.play_attack(StyleAActor.SWING, float(event[ClientCombatState.KEY_AIM_YAW]), str(event[ClientCombatState.KEY_WEAPON_ID]))
	_combat_feel.on_melee_event(event, _state.local_player_id if _state != null else "")
	_append_event_line(ClientPresentationFormatter.format_combat_event(event))


func _on_firearm_event(event: Dictionary) -> void:
	_firearm_view.on_event(event, _now_sec())
	# The reloading mark of the gun line.
	_refresh_inventory_hud()


## The answer to a fire, reload or fit request is shown where the attack results
## are shown; refusals of normal play (the interval) show nothing.
func _on_firearm_result(_request_id: int, ok: bool, reason: String) -> void:
	if not ok:
		_firearm_view.refused(reason, _now_sec())
	_show_attack_result(FirearmView.result_text(ok, reason))


func _on_throw_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_attack_result(GrenadeView.result_text(ok, reason))


func _on_grenade_event(event: Dictionary) -> void:
	_grenade_view.on_event(event, _now_sec())


func _show_attack_result(text: String) -> void:
	if text.is_empty():
		return
	_attack_result_label.text = text
	_attack_result_label.visible = true
	_attack_result_until_sec = _now_sec() + _presentation.attack_result_duration_sec


## The inventory cursor as the guns mean it: on something else, the gun it was on
## last is still the one that is aimed, as long as it is carried.
func _gun_cursor() -> String:
	var chosen: String = FirearmView.request_item_id(_state.inventory, _selected_item_id, _firearm_catalog)
	if not chosen.is_empty():
		_last_gun_id = chosen
	return FirearmView.request_item_id(_state.inventory, _last_gun_id, _firearm_catalog)


## The row of the gun of the local mirror the next request means ({} = none).
func _gun_row() -> Dictionary:
	if _state == null or _state.local_player_id.is_empty():
		return {}
	return FirearmView.gun_row(_state.inventory, _gun_cursor(), _firearm_catalog)


## That gun with what is on it (null = none carried).
func _aimed_firearm() -> FirearmDefinition:
	var row: Dictionary = _gun_row()
	return _firearm_catalog.fitted(str(row.get("definition_id", "")), ItemInstance.attachments_of(row))


## Shows the aim line while the aim button is held and a gun is carried.
func _update_firearm_aim(aiming: bool) -> void:
	_firearm_view.follow(_state.local_player_id if _state != null else "")
	var firearm: FirearmDefinition = _aimed_firearm() if aiming and _state != null and _state.players.has(_state.local_player_id) else null
	var row: Dictionary = _gun_row() if firearm != null else {}
	var emptied: bool = firearm != null and int(row.get(ItemInstance.KEY_LOADED_ROUNDS, 0)) == 0
	_firearm_view.set_aim(firearm, GroundHeight.lifted(_state.position_of(_state.local_player_id)) if firearm != null else Vector3.ZERO, _yaw, _now_sec(), emptied, ItemInstance.attachments_of(row), str(row.get("item_instance_id", "")))
	# The gun points where the view goes, not where the last snapshot says.
	var actor: StyleAActor = _combat_actor(_state.local_player_id) if firearm != null else null
	if actor != null:
		actor.show_between(actor.position, _yaw)
	# The others see it too.
	var gun_id: String = str(row.get("item_instance_id", ""))
	if gun_id != _raised_gun_id and _firearm_module != null and _network != null and _network.is_client():
		_raised_gun_id = gun_id
		_firearm_module.request_aim(not gun_id.is_empty(), gun_id)


## The row of the grenade under the inventory cursor ({} = something else).
func _selected_grenade() -> Dictionary:
	if _state == null or not _state.players.has(_state.local_player_id):
		return {}
	return _grenade_view.selected_row(_state.inventory, _selected_item_id)


## Aiming a grenade: the camera's pitch says how far, the attack button asks
## for the throw. Where it lands and whom it hurts is the server's.
func _aim_grenade(grenade_id: String) -> void:
	var distance_m: float = _grenade_view.distance_for(_pitch, _settings.min_pitch_rad)
	_grenade_view.set_aim(_state.position_of(_state.local_player_id), _yaw, distance_m)
	if _grenade_module != null and Input.is_action_just_pressed(ClientInputActions.ATTACK):
		_grenade_module.request_throw(_yaw, distance_m, grenade_id)


## Aiming: the attack button asks for a shot (held: one per interval of an
## automatic gun), the rest key for a reload. Only the aim and the chosen
## gun are sent; the server decides.
func _firearm_input() -> void:
	if _firearm_module == null or _network == null or not _network.is_client() or _state == null or _state.local_player_id.is_empty():
		return
	var item_id: String = FirearmView.request_item_id(_state.inventory, _gun_cursor(), _firearm_catalog)
	if Input.is_action_just_pressed(ClientInputActions.REST):
		_firearm_module.request_reload(item_id)
	elif _firearm_view.wants_shot(Input.is_action_just_pressed(ClientInputActions.ATTACK), Input.is_action_pressed(ClientInputActions.ATTACK), _aimed_firearm(), _now_sec()):
		_firearm_module.request_fire(_yaw, item_id)


## Resolve the presentation body independently of the position in the mirror.
func _combat_actor(id: String) -> StyleAActor:
	if _player_actors.has(id):
		return _player_actors[id]
	if _zombie_actors.has(id):
		return _zombie_actors[id]
	return _npcs_root.get_node_or_null(NodePath("NpcBody_" + id)) as StyleAActor if NpcState.is_valid_npc_id(id) else null


## Return null when a position has not been replicated to this view. A zombie
## is where it is drawn, so an effect does not appear beside it.
func _combat_position(id: String) -> Variant:
	var at: Variant = null
	if _state != null and _state.players.has(id):
		at = _state.position_of(id)
	elif _npc_state != null and _npc_state.npcs.has(id):
		at = _npc_state.npcs[id].get(NpcNetProtocol.KEY_POSITION)
	elif _zombie_tracks.has(id):
		at = _zombie_tracks[id].position
	return GroundHeight.lifted(at as Vector3) if typeof(at) == TYPE_VECTOR3 else at


func _on_melee_result(_request_id: int, ok: bool, reason: String) -> void:
	_attack_result_label.text = ClientPresentationFormatter.format_attack_result(ok, reason)
	_attack_result_label.visible = true
	_attack_result_until_sec = _now_sec() + _presentation.attack_result_duration_sec


func _on_consume_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_consume_result(ok, reason))


## The answer to a rest request is shown where the use results are shown.
func _on_rest_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_rest_result(ok, reason))


## The answer to a posture request is shown where the use results are shown.
func _on_posture_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_posture_result(ok, reason))


## A survival event that deserves a notice (P2-T10: why the local player
## woke) is shown where the use results are shown.
func _on_survival_event(event: Dictionary) -> void:
	if str(event.get("event_type", "")) == SurvivalService.EVENT_PLAYER_BODY_ROSE:
		var player_id: String = str(event["player_id"])
		var place: Vector3 = _state.position_of(player_id) if _state != null else Vector3.ZERO
		# A body that is drawn goes with a later message (_on_player_body_gone).
		if not _body_visuals.has_body_at(player_id, place) and _rise_hold.release_nearest(ZombieLook.ORIGIN_PLAYER, place):
			_sync_zombie_visuals()
	_combat_feel.on_survival_event(event, _state.local_player_id if _state != null else "")
	# Nobody should have to look for the close button while something bites.
	if str(event.get("event_type", "")) == SurvivalService.EVENT_PLAYER_WOUNDED and _state != null and str(event["player_id"]) == _state.local_player_id:
		_close_list_windows()
	var notice: String = ClientPresentationFormatter.format_survival_notice(event)
	if not notice.is_empty():
		_show_consume_text(notice)


func _show_consume_text(text: String) -> void:
	_consume_result_label.text = text
	_consume_result_label.visible = true
	_consume_result_until_sec = _now_sec() + _presentation.consume_result_duration_sec


func _prepare_player_resources() -> void:
	_dead_player_material = StandardMaterial3D.new()
	_dead_player_material.albedo_color = _presentation.dead_player_color


func _prepare_zombie_resources() -> void:
	_zombie_capsule_mesh = CapsuleMesh.new()
	_zombie_capsule_mesh.radius = _presentation.zombie_capsule_radius_m
	_zombie_capsule_mesh.height = _presentation.zombie_capsule_height_m
	for state_name: String in ZombieState.STATE_NAMES:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = ClientPresentationFormatter.zombie_color(state_name, _presentation)
		_zombie_materials[state_name] = material
		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = "ZombieBatch_" + state_name
		batch.material_override = material
		_zombies_root.add_child(batch)
		_zombie_batches[state_name] = batch


func _sync_player_visuals() -> void:
	if _state == null:
		return
	for existing_id: String in _player_visuals.keys():
		if not _state.players.has(existing_id):
			# Out of the tree at once (queue_free alone keeps the node, and its
			# name, until the end of the frame).
			_players_root.remove_child(_player_visuals[existing_id])
			_player_visuals[existing_id].queue_free()
			_player_visuals.erase(existing_id)
			_player_look_keys.erase(existing_id)
			_player_actors.erase(existing_id)
			_player_parts.erase(existing_id)
			_player_looks.erase(existing_id)
			_player_look_hashes.erase(existing_id)
			_player_wear.erase(existing_id)
	for player_id: String in _state.players:
		var visual: Node3D = _player_visuals.get(player_id, null)
		if visual == null:
			visual = _make_player_visual(player_id)
			_players_root.add_child(visual)
			_player_visuals[player_id] = visual
		var actor: StyleAActor = _player_actors.get(player_id, null)
		var body: MeshInstance3D = visual.get_node(PLAYER_BODY_NODE) as MeshInstance3D
		var tag: Label3D = visual.get_node(PLAYER_TAG_NODE) as Label3D
		var entry: Dictionary = _state.players[player_id]
		var alive: bool = _survival_state == null or not _survival_state.has_player(player_id) or _survival_state.is_alive(player_id)
		# Lying down to rest is visible on every client (P2-T8): the capsule
		# lies on the ground like a dead one but keeps its living colour.
		var posture: PlayerPosture.Kind = _posture_state.posture_of(player_id) if _posture_state != null else PlayerPosture.Kind.STANDING
		var resting: bool = (_survival_state != null and _survival_state.is_resting(player_id)) or (alive and posture == PlayerPosture.Kind.RESTING)
		var lying: bool = ClientPresentationFormatter.player_is_lying(alive, resting)
		# Lying prone is visible on every client too (P2-T11): the capsule
		# leans forward, so it is told apart from a sleeper on its back.
		var prone: bool = ClientPresentationFormatter.player_is_prone(alive, resting, posture)
		var is_local: bool = player_id == _state.local_player_id
		var presentation_alpha: float = BuildModePolicy.local_player_alpha(_build_presentation != null and _build_presentation.is_build_mode(), _presentation.build_mode_local_player_alpha) if is_local else 1.0
		# Name and appearance (P2-T9): the top colour is the capsule colour,
		# height and body type its size. Without a character row the usual
		# capsule in the local / remote colour is shown and no name.
		var character_name: String = _character_state.character_name(player_id) if _character_state != null else ""
		var selection: Dictionary = _character_state.appearance(player_id) if _character_state != null else {}
		var detail: Dictionary = _cached_look(player_id)
		var mesh: CapsuleMesh = body.mesh as CapsuleMesh
		# The mirrors change many times a second (positions): the capsule and
		# the name are rebuilt only when what they show changed.
		# Before the dead look, which darkens at once whoever does not fall.
		if not alive:
			_combat_feel.show_fall(actor)
		var look_key: String = "%s|%d|%d|%s|%s|%.3f" % [character_name, selection.hash(), _player_look_hashes.get(player_id, 0), str(alive), str(is_local), presentation_alpha]
		if _player_look_keys.get(player_id, "") != look_key:
			_player_look_keys[player_id] = look_key
			var look: Dictionary = CharacterCapsuleLook.build(_appearance_catalog, selection, _settings.capsule_radius_m, _settings.capsule_height_m, _settings.local_player_color if is_local else _settings.remote_player_color)
			mesh.radius = float(look[CharacterCapsuleLook.KEY_RADIUS])
			mesh.height = float(look[CharacterCapsuleLook.KEY_HEIGHT])
			if alive or is_local:
				var material: StandardMaterial3D = StandardMaterial3D.new()
				var body_color: Color = look[CharacterCapsuleLook.KEY_COLOR] if alive else _presentation.dead_player_color
				body_color.a *= presentation_alpha
				material.albedo_color = body_color
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if body_color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
				body.material_override = material
			else:
				body.material_override = _dead_player_material
			tag.text = character_name
			# The name goes with the death (user decision 2026-12-18).
			tag.visible = alive and not character_name.is_empty()
			var tag_color: Color = _presentation.name_tag_dead_color if not alive else (_presentation.name_tag_local_color if is_local else _presentation.name_tag_remote_color)
			tag_color.a *= presentation_alpha
			tag.modulate = tag_color
			actor = _fit_player_actor(player_id, visual, detail)
			var parts: SurvivorParts = _player_parts.get(player_id, null)
			if parts != null:
				parts.set_look(SurvivorLook.to_values(detail), _player_wear.get(player_id, {}))
				parts.set_shade(presentation_alpha, not alive)
				# The name tag sits above the detailed model's own height.
				mesh.height = parts.height_m()
			elif actor != null:
				actor.apply_appearance(_appearance_catalog, selection, _settings.capsule_height_m, presentation_alpha, not alive)
		var radius: float = mesh.radius
		var height: float = mesh.height
		visual.visible = _player_shown(player_id)
		visual.position = GroundHeight.lifted(entry.get("position", Vector3.ZERO) as Vector3)
		var yaw: float = _yaw if is_local and _firearm_view.is_aiming() else float(entry.get("yaw", 0.0))
		var bed: Variant = _build_presentation.bed_under(_state.position_of(player_id)) if alive and resting and _build_presentation != null else null
		if bed != null:
			# The head on the pillow: the model faces away from its yaw (docs/11 §2.33).
			visual.position = (bed as Transform3D) * StyleAActor.SLEEP_SOLES_M
			yaw = (bed as Transform3D).basis.get_euler().y + PI
		if actor != null:
			var clip: StringName = StyleAActor.SLEEP if bed != null else (StyleAActor.LIE if lying else (StyleAActor.PRONE if prone else &""))
			actor.sync_pose(visual.position, yaw, _state.last_snapshot_tick, _player_snapshot_hz, _player_run_threshold_mps, clip)
		var tilt: float = ClientPresentationFormatter.player_pose_tilt_rad(alive, resting, prone, _presentation)
		var center_height: float = radius if lying else ClientPresentationFormatter.player_body_center_height(radius, height, tilt)
		body.position = Vector3.UP * center_height
		body.rotation = Vector3(tilt, yaw, 0.0)
		# The name stays upright above whatever the capsule does.
		tag.position = Vector3.UP * ((radius * 2.0 if lying else (center_height * 2.0 if prone else height)) + _presentation.name_tag_margin_m)


## Whether a player is drawn: not once its dead body got up as its zombie
## (C plan step 5b, "시체가 일어나게"), else everybody the vision shows.
func _player_shown(player_id: String) -> bool:
	if _survival_state != null and _survival_state.is_body_risen(player_id):
		return false
	# A dead player whose body lies in the world as a container is drawn by
	# that body only (corpse-loot: no double body).
	# shortcut: any body of the player counts, also one of an earlier death; upgrade when bodies carry the generation to the client.
	if _body_visuals != null and _body_visuals.has_body_of(player_id) and _survival_state != null and _survival_state.has_player(player_id) and not _survival_state.is_alive(player_id):
		return false
	return _vision == null or not _vision.is_on() or player_id == _state.local_player_id or _vision.shows(_state.position_of(player_id))


## A player's placeholder: a root that follows position and facing, the
## capsule (its own mesh: every character has its own size) and the name.
func _make_player_visual(player_id: String) -> Node3D:
	var visual: Node3D = Node3D.new()
	visual.name = "Player_" + player_id
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = PLAYER_BODY_NODE
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = _settings.capsule_radius_m
	mesh.height = _settings.capsule_height_m
	body.mesh = mesh
	visual.add_child(body)
	# The actor comes with the first look (_fit_player_actor), so a player
	# with a detailed look never builds a 13-slot model first.
	var tag: Label3D = Label3D.new()
	tag.name = PLAYER_TAG_NODE
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.pixel_size = _presentation.name_tag_pixel_size
	tag.font_size = _presentation.name_tag_font_size
	tag.visible = false
	visual.add_child(tag)
	return visual


## The detailed look of a player as the mirror has it ({} = 13 slots only),
## copied once per character change.
func _cached_look(player_id: String) -> Dictionary:
	if not _player_looks.has(player_id):
		var look: Dictionary = _character_state.look(player_id) if _character_state != null else {}
		var wear: Dictionary = _character_state.grooming(player_id) if _character_state != null else {}
		_player_looks[player_id] = look
		_player_wear[player_id] = wear
		_player_look_hashes[player_id] = [look, wear].hash()
	return _player_looks[player_id]


## The actor that shows `look`: the detailed model of its sex, or the
## 13-slot model when there is none. Swaps (and frees the old actor) only
## when that changes: a late row, the other sex, a next character without
## a detailed look. A gun in the hand moves to the new actor.
func _fit_player_actor(player_id: String, visual: Node3D, look: Dictionary) -> StyleAActor:
	var model: String = str(look.get(SurvivorLook.KEY_SEX, ""))
	var actor: StyleAActor = _player_actors.get(player_id, null)
	var parts: SurvivorParts = _player_parts.get(player_id, null)
	if actor != null and (parts.sex if parts != null else "") == model:
		return actor
	var firearm: String = actor.shown_firearm_id() if actor != null else ""
	var attachments: PackedStringArray = actor.shown_attachments() if actor != null else PackedStringArray()
	if actor != null:
		visual.remove_child(actor)
		actor.queue_free()
	_player_parts.erase(player_id)
	var next: StyleAActor = null
	if not model.is_empty():
		parts = SurvivorParts.create(model)
		if parts != null:
			parts.follow_clips()
			_player_parts[player_id] = parts
			next = parts.actor
		else:
			GameLogger.error("character", "detailed model unavailable", {"entity_id": player_id, "operation": "fit_player_actor", "model": model})
	if next == null:
		next = StyleAActor.create("person", player_id)
	_player_actors[player_id] = next
	(visual.get_node(PLAYER_BODY_NODE) as Node3D).visible = next == null
	if next != null:
		visual.add_child(next)
		if not firearm.is_empty():
			next.show_firearm(firearm, attachments)
	return next


## The body of a zombie, built once with the look the module already holds
## (it arrives before zombie_added): a detailed survivor's own model, or
## the modular zombie. A body of the other kind (a look that changed on
## re-entry) is replaced.
func _ensure_zombie_actor(zombie_id: String) -> StyleAActor:
	var sex: String = str(_zombie_detail(zombie_id).get(SurvivorLook.KEY_SEX, ""))
	if _zombie_actors.has(zombie_id):
		var parts: SurvivorParts = _zombie_parts.get(zombie_id, null)
		if (parts.sex if parts != null else "") == sex:
			return _zombie_actors[zombie_id]
		_remove_zombie_actor(zombie_id)
	var actor: StyleAActor = null
	if not sex.is_empty():
		var turned: SurvivorParts = SurvivorParts.create(sex)
		if turned != null and turned.turn_into_zombie(zombie_id):
			_zombie_parts[zombie_id] = turned
			actor = turned.actor
		else:
			GameLogger.error("zombie", "detailed zombie model unavailable, using the modular zombie", {"entity_id": zombie_id, "operation": "ensure_zombie_actor", "model": sex})
			if turned != null:
				turned.actor.free()
	if actor == null:
		actor = StyleAActor.create("zombie", zombie_id, "", true)
		if actor != null:
			actor.scale.y = _presentation.zombie_capsule_height_m / StyleAActor.MODEL_HEIGHT_M
	_zombie_actors[zombie_id] = actor
	if actor != null:
		actor.name = "ZombieBody_" + zombie_id
		_zombies_root.add_child(actor)
	return actor


func _zombie_look(zombie_id: String) -> Dictionary:
	return _zombie_module.client_look(zombie_id) if _zombie_module != null else {}


func _zombie_detail(zombie_id: String) -> Dictionary:
	return _zombie_look(zombie_id).get(ZombieLook.KEY_DETAIL, {})


## A turned survivor shows its frozen look, wear, runner tint and death
## shade; only a change of one of them applies anything. A dead one is drawn
## with what its body still holds (docs/15 CL-07: a piece taken out leaves).
func _show_turned_zombie(zombie_id: String, parts: SurvivorParts, runner: bool, dead: bool) -> void:
	var look: Dictionary = _zombie_look(zombie_id)
	var detail: Dictionary = look[ZombieLook.KEY_DETAIL]
	if dead and _body_visuals != null:
		var body_look: Dictionary = _body_visuals.zombie_look_of(zombie_id)
		if not body_look.is_empty():
			detail = body_look
	var key: int = [look, detail, runner, dead].hash()
	if _zombie_detail_keys.get(zombie_id, 0) == key:
		return
	_zombie_detail_keys[zombie_id] = key
	parts.set_turned_runner(runner)
	parts.set_look(SurvivorLook.to_values(detail), look.get(ZombieLook.KEY_WEAR, {}))
	parts.set_shade(1.0, dead)


## A turned person keeps the living reference height; generic zombies use their own.
func _zombie_reference_height(look: Dictionary) -> float:
	match look.get(ZombieLook.KEY_ORIGIN, ""):
		ZombieLook.ORIGIN_PLAYER:
			return _settings.capsule_height_m
		ZombieLook.ORIGIN_NPC:
			return _presentation.npc_capsule_height_m
	return _presentation.zombie_capsule_height_m


func _remove_zombie_actor(zombie_id: String) -> void:
	var actor: StyleAActor = _zombie_actors.get(zombie_id)
	if actor != null:
		actor.free()
	_zombie_actors.erase(zombie_id)
	_zombie_parts.erase(zombie_id)
	_zombie_detail_keys.erase(zombie_id)


func _sync_zombie_visuals() -> void:
	if _zombie_state == null:
		return
	_note_zombie_snapshot()
	_zombie_transforms.clear()
	var ids_by_state: Dictionary[String, PackedStringArray] = {}
	for state_name: String in ZombieState.STATE_NAMES:
		ids_by_state[state_name] = PackedStringArray()
	for zombie_id: String in _zombie_state.zombie_ids():
		var entry: Dictionary = _zombie_state.get_zombie(zombie_id)
		var state_name: String = str(entry.get("state", ClientZombieState.STATE_IDLE))
		if not ids_by_state.has(state_name):
			state_name = ClientZombieState.STATE_IDLE
		ids_by_state[state_name].append(zombie_id)
	for state_name: String in ZombieState.STATE_NAMES:
		var ids: PackedStringArray = ids_by_state[state_name]
		var fallback: Array[Transform3D] = []
		var fallback_ids: PackedStringArray = []
		ids.sort()
		for zombie_id: String in ids:
			var entry: Dictionary = _zombie_state.get_zombie(zombie_id)
			var dead: bool = state_name == ClientZombieState.STATE_DEAD
			var track: SnapshotTrack = _track_zombie(zombie_id, entry, dead)
			_zombie_transforms[zombie_id] = _zombie_transform(track, dead)
			var actor := _ensure_zombie_actor(zombie_id)
			var shown: bool = not _rise_hold.is_held(zombie_id) and (_vision == null or _vision.shows(entry.get("position", Vector3.ZERO) as Vector3))
			if actor == null:
				if shown:
					fallback.append(_zombie_transforms[zombie_id])
					fallback_ids.append(zombie_id)
				continue
			actor.visible = shown
			# Before the look of the dead, which is there at once otherwise.
			if dead:
				_combat_feel.show_fall(actor)
			var runner: bool = not dead and str(entry.get("type", "")) == ZombieTypeDefinition.RUNNER_ID
			actor.set_runner(runner)
			var turned: SurvivorParts = _zombie_parts.get(zombie_id, null)
			if turned != null:
				_show_turned_zombie(zombie_id, turned, runner, dead)
			elif actor.is_modular_zombie():
				if _appearance_catalog.size() == 0:
					_appearance_catalog = AppearanceCatalog.load_directory()
				var look: Dictionary = _zombie_look(zombie_id)
				actor.apply_zombie_look(_appearance_catalog, look, _zombie_reference_height(look), dead)
			actor.position = GroundHeight.lifted(entry.get("position", Vector3.ZERO) as Vector3)
			if state_name == ClientZombieState.STATE_RISING:
				actor.play_rise(_zombie_state.rise_elapsed_sec(zombie_id, float(Engine.physics_ticks_per_second)), float(entry.get("yaw", 0.0)))
			actor.sync_pose(actor.position, float(entry.get("yaw", 0.0)), _zombie_state.last_snapshot_tick, float(Engine.physics_ticks_per_second), INF, StyleAActor.LIE if dead else &"")
			actor.show_between(GroundHeight.lifted(track.position), track.yaw)
		_zombie_batch_ids[state_name] = fallback_ids
		var batch: MultiMeshInstance3D = _zombie_batches[state_name]
		if not fallback.is_empty() or (batch.multimesh != null and batch.multimesh.instance_count > 0):
			batch.multimesh = StyleAModels.make_batch(_zombie_capsule_mesh, fallback)
	for zombie_id: String in _zombie_actors.keys():
		if not _zombie_transforms.has(zombie_id):
			_remove_zombie_actor(zombie_id)
	for zombie_id: String in _zombie_tracks.keys():
		if not _zombie_transforms.has(zombie_id):
			_zombie_tracks.erase(zombie_id)


## Remembers the time between the last two snapshots, also when the newest one
## moved nobody (then the mirror does not report a change).
func _note_zombie_snapshot() -> void:
	var tick: int = _zombie_state.last_snapshot_tick
	if tick == _zombie_snapshot_tick:
		return
	var ticks: int = tick - _zombie_snapshot_tick if _zombie_snapshot_tick != ClientZombieState.NO_TICK else 0
	_zombie_interval_sec = clampf(float(ticks) / float(Engine.physics_ticks_per_second), 0.0, _presentation.zombie_interpolation_max_sec)
	_zombie_snapshot_tick = tick


func _track_zombie(zombie_id: String, entry: Dictionary, dead: bool) -> SnapshotTrack:
	var at: Vector3 = entry.get("position", Vector3.ZERO)
	var yaw: float = float(entry.get("yaw", 0.0))
	var track: SnapshotTrack = _zombie_tracks.get(zombie_id, null)
	if track == null:
		track = SnapshotTrack.new(at, yaw)
		_zombie_tracks[zombie_id] = track
	elif dead:
		track.snap(at, yaw)
	else:
		track.move_to(at, yaw, _zombie_interval_sec, _presentation.zombie_interpolation_snap_distance_m)
	return track


func _zombie_transform(track: SnapshotTrack, dead: bool) -> Transform3D:
	var center_height: float = _presentation.zombie_capsule_radius_m if dead else _presentation.zombie_capsule_height_m * 0.5
	var basis := Basis.from_euler(Vector3(_presentation.dead_tilt_rad if dead else 0.0, track.yaw, 0.0))
	return Transform3D(basis, GroundHeight.lifted(track.position) + Vector3.UP * center_height)


## Every drawn frame: moves the zombies that are between two snapshots.
## Position and yaw only; looks, clips and pace follow the mirror.
func _move_zombies(delta: float) -> void:
	if _zombie_state == null:
		return
	_note_zombie_snapshot()
	var moved: bool = false
	for zombie_id: String in _zombie_tracks:
		var track: SnapshotTrack = _zombie_tracks[zombie_id]
		if not track.step(delta):
			continue
		moved = true
		# Only the living are between two snapshots (a death is drawn at once).
		_zombie_transforms[zombie_id] = _zombie_transform(track, false)
		var actor: StyleAActor = _zombie_actors.get(zombie_id, null)
		if actor != null:
			actor.show_between(GroundHeight.lifted(track.position), track.yaw)
	if not moved:
		return
	for state_name: String in _zombie_batch_ids:
		var ids: PackedStringArray = _zombie_batch_ids[state_name]
		for index: int in ids.size():
			_zombie_batches[state_name].multimesh.set_instance_transform(index, _zombie_transforms.get(ids[index], Transform3D()))


## Every drawn frame, also when nobody moved: generic zombies far from the
## camera take a new pose less often, and only the nearest few show their
## detailed model (docs/15 ZL-05, ZL-06). Without a camera all are near.
func _simplify_zombies(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var margin_m: float = _presentation.zombie_far_margin_m
	var distances: Dictionary[StyleAActor, float] = {}
	var standing: PackedFloat64Array = []
	for zombie_id: String in _zombie_actors:
		var actor: StyleAActor = _zombie_actors[zombie_id]
		if actor == null or not actor.is_modular_zombie() or _zombie_parts.has(zombie_id):
			continue
		var distance_m: float = camera.global_position.distance_to(actor.global_position) if camera != null else 0.0
		actor.step_distance(delta, distance_m, _presentation.zombie_far_pose_frames, margin_m)
		# A light one has to come this much closer, so that two do not take turns.
		distances[actor] = distance_m + (margin_m if actor.is_light() else 0.0)
		if not actor.is_down():
			standing.append(distances[actor])
	var limit_m: float = _presentation.zombie_detail_distance_m
	var standing_limit_m: float = limit_m
	if standing.size() > _presentation.zombie_detail_count:
		standing.sort()
		standing_limit_m = minf(limit_m, standing[_presentation.zombie_detail_count - 1])
	# A body is cheap (it takes no poses) and must not use up a place.
	for actor: StyleAActor in distances:
		actor.show_light(distances[actor] > (limit_m if actor.is_down() else standing_limit_m))


func _sync_npc_visuals() -> void:
	if _npc_state != null and _npc_visuals != null:
		_npc_visuals.sync(_npc_state.npcs, _appearance_catalog, _npc_state.last_snapshot_tick)


func zombie_visual_count() -> int:
	return _zombie_transforms.size()


func has_zombie_visual(zombie_id: String) -> bool:
	return _zombie_transforms.has(zombie_id)


func zombie_visual_transform(zombie_id: String) -> Transform3D:
	return _zombie_transforms.get(zombie_id, Transform3D())


func _refresh_survival_hud() -> void:
	if _survival_state == null or _survival_state.local_player_id.is_empty() or not _survival_state.has_player(_survival_state.local_player_id):
		_survival_label.visible = false
		_refresh_status_hud()
		return
	var needs: Dictionary = {}
	for kind: String in NeedKind.KIND_NAMES:
		needs[kind] = _survival_state.need_category(kind)
	var vitals: Dictionary = {
		"alive": _survival_state.is_alive(_survival_state.local_player_id),
		"health": _survival_state.health(),
		"stamina": _survival_state.stamina(),
		"needs": needs,
		"wounds": _survival_state.wounds(),
		"infection_stage": _survival_state.infection_stage(),
		"character_generation": _survival_state.character_generation(),
		"character_name": _character_state.character_name(_survival_state.local_player_id) if _character_state != null else "",
		"resting": _survival_state.is_resting(_survival_state.local_player_id),
		"in_bed": _build_presentation != null and _state != null and _build_presentation.bed_under(_state.position_of(_survival_state.local_player_id)) != null,
		"posture": PlayerPosture.name_of(_local_posture()),
	}
	var lines: PackedStringArray = ClientPresentationFormatter.build_movement_lines(_settings, _presentation.crafting_key, _build_presentation != null and _build_presentation.is_build_mode())
	lines.append_array(ClientPresentationFormatter.build_survival_lines(vitals, _presentation))
	var carried: Array[Dictionary] = _state.inventory if _state != null else ([] as Array[Dictionary])
	lines.append_array(ClientPresentationFormatter.build_treatment_lines(vitals, carried, _item_catalog, _presentation))
	lines.append_array(ClientPresentationFormatter.build_rest_lines(vitals, _presentation))
	lines.append_array(ClientPresentationFormatter.build_posture_lines(vitals, _presentation))
	lines.append_array(ClientPresentationFormatter.build_treat_target_lines(vitals, _player_label(_treat_target) if not _treat_target.is_empty() else "", _presentation))
	if _skill_state != null:
		lines.append_array(SkillPresentationFormatter.build_skill_lines(_skill_state.rows))
	if _character_state != null:
		lines.append_array(TraitPresentationFormatter.build_trait_lines(_character_state.own_traits(), _trait_catalog))
	_survival_label.text = "\n".join(lines)
	_survival_label.visible = true
	_refresh_status_hud()


## Rebuilds the row of status icons under the survival text: one small
## coloured box per indicator the server reports at caution or worse
## (StatusPresentationFormatter). Hidden while the survival text is hidden
## or every indicator is fine. The client knows levels only.
func _refresh_status_hud() -> void:
	var icons: Array[Dictionary] = []
	if _status_state != null and _survival_label.visible:
		icons = StatusPresentationFormatter.build_icons(_status_state.levels)
	if _status_icon_row == null:
		if icons.is_empty():
			return
		_status_icon_row = HFlowContainer.new()
		_status_icon_row.name = "StatusIconRow"
		_status_icon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_icon_row.add_theme_constant_override(&"h_separation", StatusPresentationFormatter.ICON_SEPARATION_PX)
		_status_icon_row.add_theme_constant_override(&"v_separation", StatusPresentationFormatter.ICON_SEPARATION_PX)
		_left_hud_stack.add_child(_status_icon_row)
		_left_hud_stack.move_child(_status_icon_row, _survival_label.get_index() + 1)
	for child: Node in _status_icon_row.get_children():
		_status_icon_row.remove_child(child)
		child.queue_free()
	_status_icon_ids = PackedStringArray()
	for icon: Dictionary in icons:
		_status_icon_row.add_child(_make_status_icon(icon))
		_status_icon_ids.append(str(icon[StatusPresentationFormatter.KEY_STATUS_ID]))
	_status_icon_row.visible = not icons.is_empty()


func _make_status_icon(icon: Dictionary) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.name = "StatusIcon_" + str(icon[StatusPresentationFormatter.KEY_STATUS_ID])
	box.custom_minimum_size = StatusPresentationFormatter.ICON_MIN_SIZE_PX
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.tooltip_text = "%s: %s" % [icon[StatusPresentationFormatter.KEY_NAME], icon[StatusPresentationFormatter.KEY_LEVEL_NAME]]
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = icon[StatusPresentationFormatter.KEY_COLOR]
	style.set_corner_radius_all(StatusPresentationFormatter.ICON_CORNER_RADIUS_PX)
	box.add_theme_stylebox_override(&"panel", style)
	var label: Label = Label.new()
	label.text = str(icon[StatusPresentationFormatter.KEY_GLYPH])
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", StatusPresentationFormatter.ICON_FONT_SIZE_PX)
	label.add_theme_color_override(&"font_color", StatusPresentationFormatter.ICON_TEXT_COLOR)
	box.add_child(label)
	return box


## The indicators that have an icon on the HUD now, in display order.
func status_icon_ids() -> PackedStringArray:
	return _status_icon_ids if _status_icon_row != null and _status_icon_row.visible else PackedStringArray()


## Rebuilds the inventory list (P2-T15: one line per carried stack, the
## cursor, the pickup candidate) when the local inventory mirror, the cursor
## or the candidate changed. Hidden while not joined (the mirror says
## nothing then).
func _refresh_inventory_hud() -> void:
	if _state == null or _state.local_player_id.is_empty():
		_inventory_label.visible = false
		return
	# The cursor follows the mirror: it stays on its stack, or takes the
	# stack that is now at its place when that one left the inventory.
	_selected_item_id = InventorySelectionPolicy.resolve(_state.inventory, _selected_item_id, _selected_index)
	_selected_index = maxi(InventorySelectionPolicy.index_of(_state.inventory, _selected_item_id), 0)
	var candidate: Dictionary = _state.world_items.get(_pickup_candidate, {})
	var gun_text: String = GrenadeView.HUD_TEXT if not _selected_grenade().is_empty() else FirearmView.hud_text(_state.inventory, _gun_cursor(), _firearm_catalog, _item_catalog, _firearm_view.is_reloading(), _firearm_view.is_fitting())
	var gun_id: String = _gun_cursor()
	if gun_id != _selected_item_id and FirearmView.is_for_fitting(_state.inventory, _selected_item_id, _firearm_catalog):
		gun_id = FirearmView.fit_target(_state.inventory, _selected_item_id, _last_gun_id, _firearm_catalog)
	var fit_line: String = FirearmView.fit_line(_state.inventory, _selected_item_id, _firearm_catalog, _item_catalog, KeyBindingCatalog.key_label(_presentation.wear_toggle_key), gun_id)
	if not fit_line.is_empty():
		gun_text += ("" if gun_text.is_empty() else "\n") + fit_line
	var worn: Dictionary = _character_state.own_worn() if _character_state != null else {}
	# The wardrobe keys: a rebind in the settings screen shows at once.
	var wear: Dictionary = _character_state.grooming(_state.local_player_id) if _character_state != null else {}
	var signature: int = [_state.inventory.hash(), _selected_item_id, _pickup_candidate, candidate.hash(), gun_text, worn.hash(), _presentation.wear_toggle_key, _presentation.wear_restore_key, wear.hash(), _presentation.trim_key, _presentation.wash_key].hash()
	if _inventory_label.visible and signature == _inventory_signature:
		return
	_inventory_signature = signature
	_tell_what_broke()
	var lines: PackedStringArray = ClientPresentationFormatter.build_inventory_lines(_state.inventory, _item_catalog, _selected_item_id, _presentation, PackedStringArray(worn.values()))
	var wardrobe_line: String = ClientPresentationFormatter.wardrobe_hint_line(_state.inventory, _wearables, worn, _presentation)
	if not wardrobe_line.is_empty():
		lines.append(wardrobe_line)
	var grooming_line: String = ClientPresentationFormatter.grooming_hint_line(wear, _presentation)
	if not grooming_line.is_empty():
		lines.append(grooming_line)
	if not gun_text.is_empty():
		lines.append(gun_text)
	lines.append_array(ClientPresentationFormatter.build_pickup_lines(candidate, _item_catalog, _settings.pickup_key))
	_inventory_label.text = "\n".join(lines)
	_inventory_label.visible = true
	# The survival HUD counts the carried bandages.
	_refresh_survival_hud()


## A weapon that was whole when the inventory was last looked at and is broken
## now broke in the player's hands (F-10); one it got broken did not.
func _tell_what_broke() -> void:
	var whole: Dictionary[String, bool] = {}
	for row: Dictionary in _state.inventory:
		var item_id: String = str(row["item_instance_id"])
		if float(row.get("condition", ItemInstance.MAX_UNIT_VALUE)) > 0.0:
			whole[item_id] = true
		elif _whole_items.has(item_id):
			_show_consume_text(ClientPresentationFormatter.format_weapon_broke(ClientPresentationFormatter.item_display_name(str(row["definition_id"]), _item_catalog)))
	_whole_items = whole


## The carried stack the inventory cursor is on ("" = nothing is carried).
func selected_item_id() -> String:
	return _selected_item_id


## The world item the pickup key would name now ("" = nothing in reach).
func pickup_candidate_id() -> String:
	return _pickup_candidate


## Moves the inventory cursor one stack forwards (`direction` > 0) or
## backwards (< 0), wrapping at both ends. Local only: nothing is sent.
func move_selection(direction: int) -> void:
	if _state == null or _state.local_player_id.is_empty():
		return
	_selected_item_id = InventorySelectionPolicy.step(_state.inventory, _selected_item_id, direction)
	_selected_index = maxi(InventorySelectionPolicy.index_of(_state.inventory, _selected_item_id), 0)
	_refresh_inventory_hud()


## Drop key (P2-T15): asks the server to put units of the selected stack
## down where the player stands: one key press = the configured quantity, or
## the whole stack with the stack modifier held. Only the item id and the
## quantity are sent; the server decides.
func _request_drop_selected() -> void:
	var connected: bool = (
		_inventory_module != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	if not _drop_policy.should_send(connected, _now_sec()):
		return
	var quantity: int = InventorySelectionPolicy.drop_quantity(_state.inventory, _selected_item_id, _presentation.drop_quantity, Input.is_action_pressed(ClientInputActions.DROP_STACK))
	if quantity == InventorySelectionPolicy.NOTHING_TO_DROP:
		_show_consume_text(ClientPresentationFormatter.nothing_selected_text())
		return
	_inventory_module.request_drop(_selected_item_id, quantity)


## Wear key (C plan 3E-2): the stack under the inventory cursor is taken off
## when the local character wears it, put on when it is clothing. An attachment is
## put on a gun, from a gun the last one is taken off. Anything else is a local
## notice and nothing is sent. The server decides.
func press_wear_toggle() -> void:
	if not _wardrobe_connected() or not _wear_policy.should_send(true, _now_sec()):
		return
	var worn: Dictionary = _character_state.own_worn()
	if _selected_item_id.is_empty():
		_show_consume_text(ClientPresentationFormatter.nothing_to_wear_text())
		return
	for slot: String in worn:
		if str(worn[slot]) == _selected_item_id:
			_character_module.request_take_off(slot)
			return
	if FirearmView.is_for_fitting(_state.inventory, _selected_item_id, _firearm_catalog):
		if _firearm_module != null:
			_firearm_module.request_fit(_selected_item_id, FirearmView.fit_target(_state.inventory, _selected_item_id, _last_gun_id, _firearm_catalog))
		return
	var row: Dictionary = {}
	for entry: Dictionary in _state.inventory:
		if str(entry.get("item_instance_id", "")) == _selected_item_id:
			row = entry
	if _wearables.for_item(str(row.get("definition_id", ""))) == null:
		_show_consume_text(ClientPresentationFormatter.not_wearable_text())
		return
	_character_module.request_wear(_selected_item_id)


## Restore key (C plan 3E-2): everything extra comes off.
func press_wear_restore() -> void:
	if not _wardrobe_connected() or not _wear_policy.should_send(true, _now_sec()):
		return
	if _character_state.own_worn().is_empty():
		_show_consume_text(ClientPresentationFormatter.nothing_worn_text())
		return
	_character_module.request_restore_start()


## Trim and wash keys (C plan step 4): intents only. The server answers
## nothing_to_trim / nothing_to_wash itself (the client shows only steps).
func press_trim() -> void:
	if _wardrobe_connected() and _wear_policy.should_send(true, _now_sec()):
		_character_module.request_trim()


func press_wash() -> void:
	if _wardrobe_connected() and _wear_policy.should_send(true, _now_sec()):
		_character_module.request_wash()


func _wardrobe_connected() -> bool:
	return _character_module != null and _character_state != null and _network != null and _network.is_client() and _state != null and not _state.local_player_id.is_empty()


func _on_wardrobe_result(_request_id: int, action: String, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_wardrobe_result(action, ok, reason))


## The answer to a drop request is shown where the use results are shown.
func _on_drop_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_drop_result(ok, reason))


## The answer to a pickup request is shown where the use results are shown
## (P2-T15: a full inventory must be noticed now that items travel over the
## ground).
func _on_pickup_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_pickup_result(ok, reason))


## Keeps the HUD's pickup line current: the candidate changes when the local
## player moves or an item appears or goes, without any signal of its own.
func _update_pickup_candidate() -> void:
	var candidate: String = ""
	if _state != null and not _state.local_player_id.is_empty():
		candidate = InputIntentMath.nearest_world_item_id(_state.position_of(_state.local_player_id), _state.world_items, _presentation.pickup_candidate_range_m)
	if candidate == _pickup_candidate:
		return
	_pickup_candidate = candidate
	_refresh_inventory_hud()


func _load_recent_events() -> void:
	_event_lines.clear()
	if _combat_module != null:
		for event: Dictionary in _combat_module.recent_events():
			_append_event_line(ClientPresentationFormatter.format_combat_event(event))
	if _zombie_state != null:
		var local_player_id: String = _state.local_player_id if _state != null else ""
		for event: Dictionary in _zombie_state.recent_events():
			_append_event_line(ClientPresentationFormatter.format_zombie_event(event, local_player_id))
	_refresh_event_log()


func _append_event_line(line: String) -> void:
	if line.is_empty():
		return
	_event_lines.append(line)
	while _event_lines.size() > _presentation.hud_event_line_count:
		_event_lines.remove_at(0)
	_refresh_event_log()


func _refresh_event_log() -> void:
	_event_log_label.text = "최근 이벤트\n" + "\n".join(_event_lines)
	_event_log_label.visible = not _event_lines.is_empty()


## Once a frame: what the local player sees (docs/11 §2.22). The pictures the
## shaders read follow the player; whoever stands out of view is not drawn.
## Only the building the local player stands in is drawn with the materials
## the cutaway cuts (docs/11 §2.22, VisionPresenter.cut_area_changed).
func _on_cut_area_changed(area: Rect2) -> void:
	if _build_presentation != null:
		_build_presentation.visuals().set_cut_area(area)
	if _terrain_visuals != null:
		_terrain_visuals.set_cut_area(area)


func _update_vision(in_world: bool) -> void:
	if _vision == null:
		return
	var eye: Vector3 = _local_player_position()
	_vision.update(eye, GroundHeight.lifted(eye), _yaw, _camera.global_position if _camera != null else Vector3.ZERO, in_world)
	if _body_visuals != null:
		_body_visuals.update_visibility(_vision.shows if _vision.is_on() else Callable())
	if not _vision.is_on():
		return
	for zombie_id: String in _zombie_actors:
		var actor: StyleAActor = _zombie_actors[zombie_id]
		if actor != null and _zombie_state != null:
			actor.visible = not _rise_hold.is_held(zombie_id) and _vision.shows(_zombie_state.get_zombie(zombie_id).get("position", Vector3.ZERO) as Vector3)
	if _state != null:
		for player_id: String in _player_visuals:
			_player_visuals[player_id].visible = _player_shown(player_id)
		if _vision.take_changed():
			# Items and NPCs are drawn in batches: they are laid out again only when another one is hidden or shown.
			var hidden: PackedStringArray = []
			for item_id: Variant in _state.world_items:
				var entry: Variant = _state.world_items[item_id]
				if typeof(entry) == TYPE_DICTIONARY and typeof((entry as Dictionary).get(ClientWorldState.KEY_POSITION)) == TYPE_VECTOR3 and not _vision.shows((entry as Dictionary)[ClientWorldState.KEY_POSITION]):
					hidden.append(str(item_id))
			var signature: int = hash(hidden)
			if signature != _vision_hidden_items:
				_vision_hidden_items = signature
				_item_surfaces_stale = true
			_sync_npc_visuals()


func _update_camera(delta: float = 0.0) -> void:
	if _camera == null or _settings == null:
		return
	var player_position: Vector3 = Vector3.ZERO
	if _state != null and not _state.local_player_id.is_empty():
		player_position = GroundHeight.lifted(_state.position_of(_state.local_player_id))
	var target: Vector3 = player_position + Vector3.UP * (_settings.target_height_m + _target_height_offset_m)
	_aim_share = move_toward(_aim_share, 1.0 if _firearm_view != null and _firearm_view.is_aiming() else 0.0, delta / _settings.aim_camera_sec)
	var near: float = smoothstep(0.0, 1.0, _aim_share)
	var looked_at: Vector3 = CameraOrbitMath.shoulder_target(target, _yaw, _settings.aim_shoulder_m, near)
	_camera.global_position = CameraOrbitMath.camera_position_above_ground(looked_at, _yaw, _pitch, CameraOrbitMath.aim_distance(_camera_distance_m, _settings.aim_camera_distance_m, near), player_position.y, _settings.minimum_ground_clearance_m)
	if not GroundHeight.is_flat():
		_camera.global_position.y = maxf(_camera.global_position.y, GroundHeight.at(_camera.global_position) + _settings.minimum_ground_clearance_m)
	var ahead: Vector3 = looked_at - _camera.global_position
	if _vision != null:
		# Not through the wall of a building the player is not in (docs/11 §2.22).
		_camera.global_position = _vision.camera_position(target, _camera.global_position, delta)
	_camera.look_at(_camera.global_position + ahead, Vector3.UP)
	# So near, the own name would cover what the player aims at.
	if _state != null and _player_visuals.has(_state.local_player_id):
		(_player_visuals[_state.local_player_id].get_node(PLAYER_TAG_NODE) as Label3D).transparency = near
		_update_scope(player_position, _player_visuals[_state.local_player_id])


## Once the gun is up, its scope is looked through; the orbit is left as it was.
func _update_scope(player_position: Vector3, body: Node3D) -> void:
	var zoom: float = _firearm_view.scope_zoom() if _firearm_view != null and _aim_share == 1.0 else 1.0
	if zoom == 1.0:
		if _scope.visible:
			_scope.leave(_camera)
			_show_scoped(false)
			_pitch = _pitch_before_scope
			_update_camera()
		return
	if not _scope.visible:
		_pitch_before_scope = _pitch
		_show_scoped(true)
	var actor: StyleAActor = _combat_actor(_state.local_player_id)
	var muzzle: Vector3 = actor.gun_muzzle() if actor != null else Vector3.INF
	var muzzle_y: float = muzzle.y if muzzle.is_finite() else player_position.y + FirearmView.MUZZLE_HEIGHT_M
	var kick_rad: float = actor.gun_kick_rad() if actor != null else 0.0
	_scope.look(_camera, player_position, muzzle_y, _yaw, _pitch - _pitch_before_scope + kick_rad, zoom, body, FirearmView.hud_text(_state.inventory, _gun_cursor(), _firearm_catalog, _item_catalog, false))


## The panels would cover the round picture.
func _show_scoped(scoped: bool) -> void:
	_firearm_view.scoped = scoped
	for panel: Control in [_left_hud_panel, _right_hud_panel]:
		panel.modulate.a = 0.0 if scoped else 1.0


## How far a pixel of the mouse turns the view: through a scope that much less.
func _mouse_step_rad() -> float:
	return _settings.mouse_sensitivity_rad_per_pixel / (_firearm_view.scope_zoom() if _scope.visible else 1.0)


## Pickup key: asks the server for the candidate the HUD shows (the nearest
## world item in reach, in the mirror). The server checks its own range.
## Without one it is the key of the nearest door, garden bed or rain barrel.
func _request_nearest_pickup() -> void:
	_update_pickup_candidate()
	if _pickup_candidate.is_empty():
		if _build_presentation == null or not _build_presentation.use_near():
			_show_consume_text(ClientPresentationFormatter.nothing_to_pick_up_text())
		return
	_network.request_pickup(_pickup_candidate)


func _request_melee_attack() -> void:
	var connected: bool = (
		_combat_module != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	if not _attack_policy.should_send(connected, _now_sec()):
		return
	_combat_module.request_melee_attack(_yaw)


## A use key (food, drink, bandage, cure): asks the server to use the first item of
## that kind in the mirrored inventory (or, with the modifier held, to use it
## on another player). Only ids are sent; the server decides whether and how
## it works.
func _request_use(kind: ConsumeIntentPolicy.Kind) -> void:
	var connected: bool = (
		_inventory_module != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	if not _consume_policy.should_send(connected, _now_sec()):
		return
	var item_id: String = ConsumeIntentPolicy.first_item_id_of_kind(_state.inventory, _item_catalog, kind)
	if item_id.is_empty():
		_show_consume_text(ClientPresentationFormatter.nothing_to_use_text(kind))
		return
	# P2-T12, P2-T13: with the treat-other modifier held, a use key
	# (treatment, food or drink) means "on the player I am looking at". Only
	# the item and that player's id are sent.
	var mode: ConsumeIntentPolicy.UseMode = ConsumeIntentPolicy.use_mode(kind, Input.is_action_pressed(ClientInputActions.TREAT_OTHER))
	if mode == ConsumeIntentPolicy.UseMode.ON_SELF:
		_inventory_module.request_consume(item_id)
		return
	# F-25: a treatment may also be meant for a living NPC in reach.
	var target_id: String = _treat_target_id(kind == ConsumeIntentPolicy.Kind.BANDAGE or kind == ConsumeIntentPolicy.Kind.CURE)
	if target_id.is_empty():
		_show_consume_text(ClientPresentationFormatter.no_treat_target_text())
		return
	_inventory_module.request_use_on(item_id, target_id)


## The player a "use on another player" key would name now: the nearest
## other living player in the camera direction within reach, in the mirror
## ("" = nobody). A suggestion only; the server decides.
func _treat_target_id(include_npcs: bool = false) -> String:
	if _state == null or _state.local_player_id.is_empty():
		return TreatTargetPolicy.NO_TARGET
	var dead: PackedStringArray = []
	if _survival_state != null:
		for player_id: String in _state.players:
			if _survival_state.has_player(player_id) and not _survival_state.is_alive(player_id):
				dead.append(player_id)
	var candidates: Dictionary = _state.players
	if include_npcs and _npc_state != null:
		# F-25: the mirrored NPCs that are not bodies, beside the players
		# (TreatTargetPolicy only reads ids and positions).
		candidates = _state.players.duplicate()
		for npc_id: String in _npc_state.npcs:
			if not _npc_state.is_dead(npc_id):
				candidates[npc_id] = _npc_state.npcs[npc_id]
	return TreatTargetPolicy.pick_target(_state.local_player_id, candidates, dead, _yaw, _presentation.treat_target_range_m, deg_to_rad(_presentation.treat_target_half_angle_deg))


## Keeps the HUD's "treat target" line current: the candidate changes when
## anybody moves or the camera turns, without any mirror signal of its own.
func _update_treat_target() -> void:
	var target_id: String = _treat_target_id()
	if target_id == _treat_target:
		return
	_treat_target = target_id
	_refresh_survival_hud()
	# The same candidate is whom the trade request key would ask.
	_refresh_trade_hud()


## Name shown for a player: its character name, or its id without one.
func _player_label(player_id: String) -> String:
	var character_name: String = _character_state.character_name(player_id) if _character_state != null else ""
	return character_name if not character_name.is_empty() else player_id


## The answer to a use-on-another-player request is shown where the use
## results are shown.
func _on_use_on_result(_request_id: int, ok: bool, reason: String) -> void:
	_show_consume_text(ClientPresentationFormatter.format_use_on_result(ok, reason))


## Somebody treated the local player, or one player tended to another: a
## line in the event log.
func _on_treatment_seen(notice: Dictionary) -> void:
	var names: Dictionary = {}
	for key: String in ["user_id", "target_id"]:
		var player_id: String = str(notice.get(key, ""))
		names[player_id] = _player_label(player_id)
	_append_event_line(ClientPresentationFormatter.format_treatment_notice(notice, names, _item_catalog))


# ------------------------------------------------------------ trade (P2-T16)

## Rebuilds the trade block: whom the request key would ask, a pending
## request, or both offers of the open session. Hidden while not joined.
func _refresh_trade_hud() -> void:
	if _trade_state == null or _state == null or _state.local_player_id.is_empty():
		_trade_label.visible = false
		return
	var session: Dictionary = _trade_state.session()
	var names: Dictionary = {}
	var partner_id: String = _trade_state.partner_id()
	if not partner_id.is_empty():
		names[partner_id] = _player_label(partner_id)
	var alive: bool = _survival_state == null or not _survival_state.has_player(_state.local_player_id) or _survival_state.is_alive(_state.local_player_id)
	var lines: PackedStringArray = ClientPresentationFormatter.build_trade_lines(session, _state.local_player_id, names, _player_label(_treat_target) if not _treat_target.is_empty() else "", alive, _item_catalog, _presentation)
	_trade_label.text = "\n".join(lines)
	_trade_label.visible = not lines.is_empty()


## True when a trade key may send something now (joined, and the local
## flood guard of the trade keys allows it).
func _trade_key_allowed() -> bool:
	var connected: bool = (
		_trade_module != null
		and _trade_state != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	return _trade_policy.should_send(connected, _now_sec())


## Trade request key: asks the player the camera looks at (the candidate of
## the "use on another player" keys). Only that player's id is sent; the
## server decides.
func _request_trade() -> void:
	if not _trade_key_allowed() or not TradeIntentPolicy.can_request(_trade_state.phase()):
		return
	var target_id: String = _treat_target_id()
	if target_id.is_empty():
		_show_consume_text(ClientPresentationFormatter.no_treat_target_text())
		return
	_trade_module.request_trade(target_id)


## Trade accept key: accepts a request addressed to the local player,
## confirms the offers of the open session as the mirror shows them (the
## revision it shows is sent along), or takes the confirmation back.
func _press_trade_accept() -> void:
	if not _trade_key_allowed():
		return
	match TradeIntentPolicy.accept_action(_trade_state.phase(), _trade_state.is_requester(), _trade_state.my_confirmed()):
		TradeIntentPolicy.AcceptAction.ACCEPT:
			_trade_module.request_accept(_trade_state.session_id())
		TradeIntentPolicy.AcceptAction.CONFIRM:
			_trade_module.request_confirm(_trade_state.session_id(), _trade_state.revision(), true)
		TradeIntentPolicy.AcceptAction.UNCONFIRM:
			_trade_module.request_confirm(_trade_state.session_id(), _trade_state.revision(), false)


## Trade decline key: declines a request, takes the own request back or
## cancels the session (one intent on the server: the caller backs out).
func _press_trade_decline() -> void:
	if not _trade_key_allowed():
		return
	if TradeIntentPolicy.decline_action(_trade_state.phase(), _trade_state.is_requester()) != TradeIntentPolicy.DeclineAction.NONE:
		_trade_module.request_cancel(_trade_state.session_id())


## Trade offer keys: `delta` more (or fewer) units of the stack under the
## inventory cursor in the own offer. Only the stack's id and the wanted
## quantity are sent; the server decides.
func _change_trade_offer(delta: int) -> void:
	if not _trade_key_allowed() or _trade_state.phase() != TradeSession.PHASE_OPEN:
		return
	var quantity: int = TradeIntentPolicy.offer_quantity_after(_state.inventory, _trade_state.my_offer(), _selected_item_id, delta)
	if quantity == TradeIntentPolicy.NO_CHANGE:
		return
	_trade_module.request_offer(_trade_state.session_id(), _selected_item_id, quantity)


## The mirrored session changed: the HUD block, and a notice for a change
## the local player did not ask for (a refused exchange, an adjusted offer).
func _on_trade_state_changed() -> void:
	_refresh_trade_hud()
	var notice: String = ClientPresentationFormatter.format_trade_change(_trade_state.session(), _state.local_player_id if _state != null else "")
	if not notice.is_empty():
		_show_consume_text(notice)


## The local player's request or session ended: told where the use results
## are shown (completed, or why it was cancelled and by whom).
func _on_trade_closed(state: Dictionary) -> void:
	var local_id: String = _state.local_player_id if _state != null else ""
	var partner_id: String = ClientTradeState.partner_of(state, local_id)
	_show_consume_text(ClientPresentationFormatter.format_trade_closed(state, local_id, {partner_id: _player_label(partner_id)}))


## The answer to a trade request of any kind: a refusal is shown where the
## use results are shown (an accepted one shows in the HUD block).
func _on_trade_result(_request_id: int, ok: bool, reason: String) -> void:
	# A session that was cancelled under the request has just said why.
	if reason == TradeService.REASON_SESSION_CANCELLED:
		return
	var text: String = ClientPresentationFormatter.format_trade_result(ok, reason)
	if not text.is_empty():
		_show_consume_text(text)


## Two other players traded: a line in the event log.
func _on_trade_notice(notice: Dictionary) -> void:
	var names: Dictionary = {}
	var ids: Variant = notice.get("player_ids", [])
	for player_id: Variant in (ids as Array if typeof(ids) == TYPE_ARRAY else []):
		names[str(player_id)] = _player_label(str(player_id))
	_append_event_line(ClientPresentationFormatter.format_trade_notice(notice, names))


# ------------------------------------------------------------ containers (P3-3)

## The container the open key would name now ("" = none in reach).
func container_candidate_id() -> String:
	return _container_candidate


## The stack inside the open container the container cursor is on ("" =
## nothing is open, or it is empty).
func selected_container_item_id() -> String:
	return _container_selected_id


## Moves the container cursor one stack forwards (`direction` > 0) or
## backwards (< 0), wrapping at both ends. Local only: nothing is sent.
func move_container_selection(direction: int) -> void:
	if _container_state == null or not ContainerIntentPolicy.can_transfer(_container_state.phase()):
		return
	var contents: Array[Dictionary] = _container_state.contents()
	_container_selected_id = ContainerIntentPolicy.step(contents, _container_selected_id, direction)
	_container_selected_index = maxi(ContainerIntentPolicy.index_of(contents, _container_selected_id), 0)
	_refresh_container_hud()


## The mirror of the containers or of the local session changed: the
## markers, and the HUD block.
func _on_container_state_changed() -> void:
	_container_bodies_stale = true
	_refresh_container_hud()


## Containers standing in the world: the markers are touched only when the
## mirrored containers themselves changed.
func _sync_container_markers() -> void:
	if _container_state == null:
		return
	var signature: int = _container_state.containers.hash()
	var storage: Dictionary[Vector3, Transform3D] = {}
	if _build_presentation != null:
		storage = _build_presentation.visuals().completed_storage()
	var storage_signature: int = storage.hash()
	if signature == _containers_signature and storage_signature == _storage_visual_signature:
		return
	_containers_signature = signature
	_storage_visual_signature = storage_signature
	_container_markers.sync(_container_state.containers, _local_player_position(), storage)
	if _body_visuals.sync(_container_state.containers, _appearance_catalog, _settings.capsule_height_m, _start_body_fall):
		_sync_zombie_visuals()


## A body (another model) takes over the fall of the body it replaces, or of
## the player's own figure, which is hidden from now on.
func _start_body_fall(player_id: String, actor: StyleAActor, before: StyleAActor) -> void:
	var from: StyleAActor = before if before != null else _player_actors.get(player_id, null)
	if from != null:
		_combat_feel.show_fall(actor, from)


func has_container_visual(container_id: String) -> bool:
	return _container_markers != null and _container_markers.has_marker(container_id)


func container_visual_transform(container_id: String) -> Transform3D:
	return _container_markers.transform_of(container_id) if _container_markers != null else Transform3D()


func container_visual_label(container_id: String) -> Label3D:
	return _container_markers.label_of(container_id) if _container_markers != null else null


## Keeps the HUD's "open" line current: the candidate changes when the local
## player moves or a container appears or goes, without any signal of its
## own.
func _update_container_candidate() -> void:
	var candidate: String = ContainerIntentPolicy.NO_CONTAINER
	if _container_state != null and _state != null and not _state.local_player_id.is_empty() and _state.players.has(_state.local_player_id):
		candidate = ContainerIntentPolicy.nearest_container_id(_state.position_of(_state.local_player_id), _container_state.containers, _presentation.container_candidate_range_m)
	if candidate == _container_candidate:
		return
	_container_candidate = candidate
	_refresh_container_hud()


## Rebuilds the container block: what the open key would open, the running
## search, or the content of the open container with its cursor. Hidden
## while not joined and when there is nothing to say.
func _refresh_container_hud() -> void:
	if _container_state == null or _state == null or _state.local_player_id.is_empty():
		_container_label.visible = false
		return
	var contents: Array[Dictionary] = _container_state.contents()
	# The cursor follows the mirror: it stays on its stack, or takes the stack
	# that is now at its place when that one left the container.
	_container_selected_id = ContainerIntentPolicy.resolve(contents, _container_selected_id, _container_selected_index)
	_container_selected_index = maxi(ContainerIntentPolicy.index_of(contents, _container_selected_id), 0)
	var alive: bool = _survival_state == null or not _survival_state.has_player(_state.local_player_id) or _survival_state.is_alive(_state.local_player_id)
	var open_label: String = ClientPresentationFormatter.container_display_name(str(_container_state.get_container(_container_state.open_container_id()).get(ClientContainerState.KEY_DEFINITION_ID, "")), _container_catalog)
	var candidate: Dictionary = _container_state.get_container(_container_candidate)
	var candidate_label: String = ClientPresentationFormatter.container_label(candidate, _container_catalog)
	# The open container decides, else the candidate (an open body has no put key).
	var shown: Dictionary = candidate if _container_state.open_container_id().is_empty() else _container_state.get_container(_container_state.open_container_id())
	var is_body: bool = not (shown.get(ClientContainerState.KEY_BODY, {}) as Dictionary).is_empty()
	var is_mine: bool = shown.get(ClientContainerState.KEY_OWNER_ID, "") == _state.local_player_id
	var locked: bool = shown.get(ClientContainerState.KEY_LOCKED, false) == true
	var lines: PackedStringArray = ClientPresentationFormatter.build_container_lines(_container_state.phase(), open_label, _container_state.search_sec(), contents, _item_catalog, _container_selected_id, candidate_label, alive, _presentation, is_body, is_mine, locked)
	var key: String = "\n".join(lines)
	if key == _container_hud_key and _container_label.visible == not lines.is_empty():
		return
	_container_hud_key = key
	_container_label.text = key
	_container_label.visible = not lines.is_empty()


## True when a container key may send something now (joined, and the local
## flood guard of the container keys allows it).
func _container_key_allowed() -> bool:
	var connected: bool = (
		_container_module != null
		and _container_state != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	return _container_policy.should_send(connected, _now_sec())


## Container open key: closes the container that is open or being searched,
## otherwise asks the server to open the nearest one in reach. Only the
## container's id is sent; the server decides.
func _press_container_open() -> void:
	if not _container_key_allowed():
		return
	_update_container_candidate()
	match ContainerIntentPolicy.open_key_action(_container_state.phase(), _container_candidate):
		ContainerIntentPolicy.OpenAction.CLOSE:
			_container_module.request_close(_container_state.open_container_id())
		ContainerIntentPolicy.OpenAction.OPEN:
			_container_module.request_open(_container_candidate)
		_:
			_show_consume_text(ClientPresentationFormatter.nothing_to_open_text())


## Container open key with the modifier: asks the server to lock the container
## that is open, else the nearest one, or to unlock it. Whose it is, the server
## knows.
func _press_container_lock() -> void:
	if not _container_key_allowed():
		return
	_update_container_candidate()
	var container_id: String = _container_state.open_container_id() if not _container_state.open_container_id().is_empty() else _container_candidate
	if container_id.is_empty():
		_show_consume_text(ClientPresentationFormatter.nothing_to_open_text())
		return
	_container_module.request_set_lock(container_id, _container_state.get_container(container_id).get(ClientContainerState.KEY_LOCKED, false) != true)


## Container take key: asks for units of the stack under the container
## cursor (the whole stack with the stack modifier held). Only the ids and
## the quantity are sent; the server decides.
func _request_container_take() -> void:
	if not _container_key_allowed():
		return
	if not ContainerIntentPolicy.can_transfer(_container_state.phase()):
		_show_consume_text(ClientPresentationFormatter.container_not_open_text())
		return
	var quantity: int = ContainerIntentPolicy.take_quantity(_container_state.contents(), _container_selected_id, _presentation.container_transfer_quantity, Input.is_action_pressed(ClientInputActions.DROP_STACK))
	if quantity == ContainerIntentPolicy.NOTHING_TO_MOVE:
		_show_consume_text(ClientPresentationFormatter.nothing_to_take_text())
		return
	_container_module.request_take(_container_state.open_container_id(), _container_selected_id, quantity)


## Container put key: asks to put units of the stack under the INVENTORY
## cursor into the open container (the whole stack with the stack modifier
## held).
func _request_container_put() -> void:
	if not _container_key_allowed():
		return
	if not ContainerIntentPolicy.can_transfer(_container_state.phase()):
		_show_consume_text(ClientPresentationFormatter.container_not_open_text())
		return
	var quantity: int = ContainerIntentPolicy.put_quantity(_state.inventory, _selected_item_id, _presentation.container_transfer_quantity, Input.is_action_pressed(ClientInputActions.DROP_STACK))
	if quantity == ContainerIntentPolicy.NOTHING_TO_MOVE:
		_show_consume_text(ClientPresentationFormatter.nothing_to_put_text())
		return
	_container_module.request_put(_container_state.open_container_id(), _selected_item_id, quantity)


## The answer to a container request: a refusal is shown where the use
## results are shown (an accepted one shows in the HUD block).
func _on_container_result(_request_id: int, ok: bool, reason: String) -> void:
	var text: String = ClientPresentationFormatter.format_container_result(ok, reason)
	if not text.is_empty():
		_show_consume_text(text)


## The server ended the local session (walked away, hit while searching,
## ...): told where the use results are shown.
func _on_container_closed(_container_id: String, reason: String) -> void:
	_container_selected_id = ContainerIntentPolicy.NO_SELECTION
	_container_selected_index = 0
	var text: String = ClientPresentationFormatter.format_container_closed(reason)
	if not text.is_empty():
		_show_consume_text(text)


# ------------------------------------------------------------ talking to NPCs (F-31)

## The NPC the talk key would name now ("" = nobody in reach).
func talk_candidate_id() -> String:
	_update_talk_candidate()
	return _talk_candidate


## The text of the dialogue panel ("" while it is hidden).
func dialogue_panel_text() -> String:
	return _dialogue_label.text if _dialogue_panel.visible else ""


## Keeps the panel's "talk to" line current: the candidate changes when the
## local player or an NPC moves, without any signal of its own.
func _update_talk_candidate() -> void:
	var candidate: String = NpcTalkIntentPolicy.NO_NPC
	if _npc_state != null and _state != null and not _state.local_player_id.is_empty() and _state.players.has(_state.local_player_id):
		candidate = NpcTalkIntentPolicy.nearest_npc_id(_state.position_of(_state.local_player_id), _npc_state.npcs, _presentation.npc_talk_candidate_range_m)
	if candidate == _talk_candidate:
		return
	_talk_candidate = candidate
	_refresh_dialogue_hud()


## Rebuilds the dialogue panel: the open conversation, the last line of one
## that just ended, or whom the talk key would ask. Hidden while not joined
## and when there is nothing to say.
func _refresh_dialogue_hud() -> void:
	if _dialogue_state == null or _state == null or _state.local_player_id.is_empty():
		_dialogue_panel.visible = false
		return
	var alive: bool = _survival_state == null or not _survival_state.has_player(_state.local_player_id) or _survival_state.is_alive(_state.local_player_id)
	var candidate_name: String = str(_npc_state.get_npc(_talk_candidate).get(NpcNetProtocol.KEY_NAME, "")) if _npc_state != null and not _talk_candidate.is_empty() else ""
	var number_keys_free: bool = _build_presentation == null or not _build_presentation.is_build_mode()
	var lines: PackedStringArray = NpcTalkPresentationFormatter.build_lines(_dialogue_state.snapshot(), _dialogue_closed_until_sec > 0.0, candidate_name, alive, number_keys_free, _presentation)
	var key: String = "\n".join(lines)
	if key == _dialogue_hud_key and _dialogue_panel.visible == not lines.is_empty():
		return
	_dialogue_hud_key = key
	_dialogue_label.text = key
	_dialogue_panel.visible = not lines.is_empty()


## True when a talk key may send something now (joined, and the local flood
## guard of the talk keys allows it).
func _talk_key_allowed() -> bool:
	var connected: bool = (
		_dialogue_module != null
		and _dialogue_state != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	return _talk_policy.should_send(connected, _now_sec())


## Talk key: asks the server to talk to the nearest living NPC in reach.
## Only that NPC's id is sent; the server decides.
func _press_talk() -> void:
	if _dialogue_state == null or _dialogue_state.open:
		return
	if not _talk_key_allowed():
		return
	_update_talk_candidate()
	if not NpcTalkIntentPolicy.can_start(_dialogue_state.open, _talk_candidate):
		_show_consume_text(NpcTalkPresentationFormatter.nobody_to_talk_to_text())
		return
	_dialogue_module.request_start(_talk_candidate)


## A number key: the n-th answer of the view the mirror shows. Only the
## choice id (with the NPC and the turn of that view) is sent.
func _press_talk_choice(number: int) -> void:
	if _dialogue_state == null or not _dialogue_state.open:
		return
	# In the build mode the number keys choose what to build.
	if _build_presentation != null and _build_presentation.is_build_mode():
		return
	var choice_id: String = NpcTalkIntentPolicy.choice_id_for_number(_dialogue_state.open, _dialogue_state.choices, number)
	if choice_id == NpcTalkIntentPolicy.NO_CHOICE:
		_show_consume_text(NpcTalkPresentationFormatter.no_such_choice_text())
		return
	if _talk_key_allowed():
		_dialogue_module.request_choose(choice_id)


## End key: ends the open conversation.
func _press_talk_end() -> void:
	if _dialogue_state == null or not _dialogue_state.open or not _talk_key_allowed():
		return
	_dialogue_module.request_end()


## A conversation began or went on: an older "it ended" text makes way.
func _on_dialogue_view_shown(_view: Dictionary) -> void:
	_dialogue_closed_until_sec = 0.0
	_refresh_dialogue_hud()


## The conversation ended, or the NPC would not talk: its last line and why
## stay in the panel for a moment.
func _on_dialogue_closed(_view: Dictionary) -> void:
	_dialogue_closed_until_sec = _now_sec() + _presentation.npc_talk_closed_duration_sec
	_refresh_dialogue_hud()


## The answer to a talk request of any kind: a refusal is shown where the
## use results are shown (an accepted one shows in the panel).
func _on_dialogue_result(_request_id: int, ok: bool, reason: String) -> void:
	var text: String = NpcTalkPresentationFormatter.format_result(ok, reason)
	if not text.is_empty():
		_show_consume_text(text)


## Rest key (P2-T8): asks the server to lie down, or to get up when the
## mirror says the local player is lying. Only the wanted state is sent; the
## server decides.
func _request_rest() -> void:
	var connected: bool = (
		_survival_module != null
		and _survival_state != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	if not _rest_policy.should_send(connected, _now_sec()):
		return
	_survival_module.request_rest(not _survival_state.is_resting(_state.local_player_id))


## Prone key (P2-T11): asks the server to lie prone, or to stand up when the
## mirror says the local player is prone. Only the wanted posture is sent;
## the server decides (and wakes a sleeper that wants to lie prone).
func _request_prone() -> void:
	var connected: bool = (
		_posture_module != null
		and _network != null
		and _network.is_client()
		and _state != null
		and not _state.local_player_id.is_empty()
	)
	if not _posture_policy.should_send(connected, _now_sec()):
		return
	_posture_module.request_posture(PlayerPosture.Kind.STANDING if _local_posture() == PlayerPosture.Kind.PRONE else PlayerPosture.Kind.PRONE)


## Posture of the local player as the mirrors know it: asleep when either
## mirror says so, otherwise what the posture mirror says.
func _local_posture() -> PlayerPosture.Kind:
	if _state == null or _state.local_player_id.is_empty():
		return PlayerPosture.Kind.STANDING
	if _survival_state != null and _survival_state.is_resting(_state.local_player_id):
		return PlayerPosture.Kind.RESTING
	return _posture_state.posture_of(_state.local_player_id) if _posture_state != null else PlayerPosture.Kind.STANDING


# ------------------------------------------------------------ character creation (P2-T9)

## False while the character creation screen, the settings screen, the crafting
## window or the build menu is open: no move, attack, use, rest or pickup input is
## sent then.
func is_game_input_enabled() -> bool:
	return (_creation_screen == null or not _creation_screen.is_open()) and not _settings_menu_blocks_input() and not _list_window_blocks_input()


func _on_character_state_changed() -> void:
	_player_looks.clear()
	_sync_player_visuals()
	_refresh_survival_hud()
	# The worn marks of the inventory list (C plan 3E-2).
	_refresh_inventory_hud()
	_sync_creation_screen()


## Opens the screen when the server says the local player may create a
## character (it has none, or its character is dead and the wait is over)
## and closes it otherwise. A session started with `--character-name=`
## creates without the screen.
func _sync_creation_screen() -> void:
	var can_create: bool = _character_state != null and _character_state.can_create_character()
	var auto_create: bool = _character_module != null and _character_module.is_auto_create_enabled()
	var should_open: bool = CharacterCreationScreen.should_open(can_create, auto_create)
	if should_open and not _creation_screen.is_open():
		var local_id: String = _state.local_player_id if _state != null else ""
		_creation_screen.open(not _character_state.has_character(local_id))
		_apply_mouse_mode()
	elif not should_open and _creation_screen.is_open():
		_creation_screen.close()
		_apply_mouse_mode()


## The screen's confirm button: only the intent is sent; the server decides.
func _on_create_requested(character_name: String, appearance: Dictionary, traits: PackedStringArray, look: Dictionary) -> void:
	if _character_module == null or _character_module.request_create_character(character_name, appearance, traits, look) == CharacterNetModule.NO_REQUEST:
		_creation_screen.show_server_reason(NetworkService.NOT_JOINED)


## The server's answer. An accepted request closes the screen through the
## creation state the server sends with it; a refusal is shown.
func _on_create_result(_request_id: int, ok: bool, reason: String) -> void:
	if ok:
		_sync_creation_screen()
	else:
		_creation_screen.show_server_reason(reason)


## The mouse is free while the creation screen, the settings screen, the crafting
## window or the build menu is open and captured for the camera otherwise (never
## touched on a headless display).
func _apply_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var screen_open: bool = (_creation_screen != null and _creation_screen.is_open()) or (_settings_menu != null and _settings_menu.is_open()) or _list_windows().any(func(window: ListWindow) -> bool: return window.is_open())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if screen_open else Input.MOUSE_MODE_CAPTURED


func _now_sec() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


# ------------------------------------------------------------ crafting (F-8, docs/11 §2.32)

## The crafting window and the build menu, as far as they are there.
func _list_windows() -> Array[ListWindow]:
	var windows: Array[ListWindow] = []
	for window: ListWindow in [_crafting_window, _build_window]:
		if window != null:
			windows.append(window)
	return windows


func _list_window_blocks_input() -> bool:
	return _list_windows().any(func(window: ListWindow) -> bool: return window.blocks_game_input())


func _close_list_windows() -> void:
	for window: ListWindow in _list_windows():
		window.close()


## Puts a window on the layer of both.
func _add_list_window(window: ListWindow, window_name: String) -> void:
	window.name = window_name
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = window_name.replace("Window", "Layer")
	layer.layer = CRAFTING_LAYER
	add_child(layer)
	layer.add_child(window)
	window.opened.connect(_apply_mouse_mode)
	window.closed.connect(_apply_mouse_mode)


## The build menu (tools and tests).
func build_window() -> BuildWindow:
	return _build_window


func _setup_build_window() -> void:
	_build_window = BuildWindow.new()
	_add_list_window(_build_window, "BuildWindow")
	_build_window.setup(_build_presentation, _item_catalog, _user_settings.menu, func() -> bool: return is_game_input_enabled() and _can_craft() and _build_presentation.is_build_mode())


## The crafting window (tools and tests).
func crafting_window() -> CraftingWindow:
	return _crafting_window


func _setup_crafting_window() -> void:
	_crafting_window = CraftingWindow.new()
	_add_list_window(_crafting_window, "CraftingWindow")
	_recipes = RecipeCatalog.load_directory()
	_crafting_window.setup(_recipes, _item_catalog, _user_settings.menu, func() -> bool: return is_game_input_enabled() and _can_craft() and not (_build_presentation != null and _build_presentation.is_build_mode()))
	_crafting_window.start_requested.connect(func(recipe_id: String, item_id: String) -> void: _crafting_module.request_start(recipe_id, item_id))
	_crafting_window.stop_requested.connect(func() -> void: _crafting_module.request_stop())


## True while the local player is in the world and alive.
func _can_craft() -> bool:
	return _crafting_module != null and _network.is_client() and _state.players.has(_state.local_player_id) and (_survival_state == null or not _survival_state.has_player(_state.local_player_id) or _survival_state.is_alive(_state.local_player_id))


## Every tick: the window and its bar show what the player has and does.
func _refresh_crafting() -> void:
	if not _can_craft():
		_close_list_windows()
		_crafting_window.refresh([], false, "", 0.0)
		return
	if _build_window != null:
		_build_window.refresh(_state.inventory)
	var works: ClientCraftingState = _crafting_module.client_state
	var inventory: Array[Dictionary] = []
	var fire_near: bool = false
	var bench_near: bool = false
	if _crafting_window.is_open():
		inventory = _state.inventory
		fire_near = _build_presentation != null and _build_presentation.is_burning_fire_near()
		bench_near = _build_presentation != null and _build_presentation.is_workbench_near()
	_crafting_window.refresh(inventory, fire_near, works.recipe_of(_state.local_player_id), works.share_of(_state.local_player_id), _skill_state.level_of(SkillCatalog.REPAIR) if _skill_state != null else SkillSettings.MIN_LEVEL, bench_near)


func _on_craft_result(_request_id: int, ok: bool, reason: String) -> void:
	if not ok and reason != CraftingService.REASON_NOT_CRAFTING:
		_crafting_window.show_message(ClientPresentationFormatter.format_crafting_refusal(reason))


func _on_crafting_ended(player_id: String, recipe_id: String, reason: String) -> void:
	if player_id != _state.local_player_id:
		return
	var text: String = ClientPresentationFormatter.format_crafting_end(_crafting_window.result_name(recipe_id), reason, _crafting_window.work_name(recipe_id))
	_crafting_window.show_message(text)
	if not text.is_empty():
		_show_consume_text(text)


# ------------------------------------------------------------ settings screen (docs/11 §22)

## The settings screen, or null before _ready (tools and tests).
func settings_menu() -> SettingsMenu:
	return _settings_menu


## The player's settings of this view (tools and tests).
func user_settings() -> UserSettingsController:
	return _user_settings


## Gives the settings the camera, sun, environment and window, and puts the
## screen on its own layer above the HUD.
func _setup_settings_menu() -> void:
	_user_settings.attach(_camera, %Sun, %WorldEnvironment, get_window())
	_user_settings.camera_distance_changed.connect(_on_default_camera_distance_changed)
	# A rebound wardrobe key shows in the inventory hint without waiting for a state change.
	_user_settings.changed.connect(func(_section: UserSettings.Section) -> void: _refresh_inventory_hud())
	_settings_menu = SettingsMenu.instantiate()
	if _settings_menu == null:
		return
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "SettingsLayer"
	layer.layer = SETTINGS_LAYER
	add_child(layer)
	layer.add_child(_settings_menu)
	_settings_menu.setup(_user_settings, _settings_menu_key_taken)
	_settings_menu.opened.connect(_apply_mouse_mode)
	_settings_menu.closed.connect(_apply_mouse_mode)


## True while another panel uses the settings key (the creation screen is
## open, or a conversation is open and its end key is the settings key).
func _settings_menu_key_taken() -> bool:
	var talking: bool = _dialogue_state != null and _dialogue_state.open
	return SettingsMenu.other_panel_takes_key(_creation_screen != null and _creation_screen.is_open(), talking, _presentation.npc_talk_end_key, _user_settings.menu.menu_key)


func _settings_menu_blocks_input() -> bool:
	return _settings_menu != null and _settings_menu.blocks_game_input()


## One stop intent when the character was moving (the server would stop it
## after its no-input timeout anyway).
func _send_stop_intent() -> void:
	if _network == null or _state == null or _state.local_player_id.is_empty():
		return
	if _intent_sender.should_send(Vector2.ZERO, _yaw, _now_sec(), false):
		_network.send_move_intent(Vector2.ZERO, _yaw, false)


## The default distance changed on the settings screen: the zoom starts there.
func _on_default_camera_distance_changed(distance_m: float) -> void:
	_camera_distance_m = distance_m
	_update_camera()
