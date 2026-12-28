class_name FirearmView
extends Node3D
## What a client shows of the guns (F-17, docs/09 §14.31): the aim line and
## the spread while aiming, a muzzle flash, one tracer per pellet and the empty
## case for every shot it is told about, the gun in the shooter's hand, the HUD line
## of the chosen gun, and the pace of the local fire requests.
##
## Presentation only, a temporary look. Nothing here decides anything: the
## spread it draws is an estimate from the local player's own shot events
## (the server's bloom is not replicated), and a request it lets through can
## still be refused by the server.
##
## Times are seconds of the caller's clock (ClientView._now_sec), passed in,
## so every rule here runs without a window or a frame loop.

## Where a shot leaves a shooter without a gun to see: above the feet and ahead
## of the body.
const MUZZLE_HEIGHT_M: float = 1.3
const MUZZLE_FORWARD_M: float = 0.6
const TRACER_SEC: float = 0.1
const FLASH_SEC: float = 0.05
## How long a gun stays in the hand of somebody who fired or reloads.
const HELD_SEC: float = 0.8
const AIM_COLOR: Color = Color(1.0, 1.0, 1.0, 0.8)
const SPREAD_COLOR: Color = Color(1.0, 0.75, 0.2, 0.6)
const TRACER_COLOR: Color = Color(1.0, 0.9, 0.5, 1.0)
const FLASH_COLOR: Color = Color(1.0, 0.8, 0.4, 1.0)
const FLASH_ENERGY: float = 4.0
const FLASH_RANGE_M: float = 6.0
## The flame of a shot: pictures side by side, foot at the muzzle (CREDITS.md).
const FLAME: Texture2D = preload("res://assets/textures/firearm/muzzle_flash.png")
const FLAME_PICTURES: int = 4
const FLAME_LENGTH_M: float = 0.8
## The dim foot of the pictures, inside the barrel: the bright part starts at the muzzle.
const FLAME_FOOT_PX: float = 24.0
## A stronger cartridge has a longer flame.
const FLAME_SIZES: Dictionary[String, float] = {"ammo_9mm": 0.45, "ammo_45": 0.5, "ammo_357": 0.8, "ammo_556": 0.7, "ammo_762": 0.9, "ammo_762x39": 0.85, "ammo_12ga": 1.0}
const HUD_SEPARATOR: String = " · "
## Refusals of normal play that need no text.
const QUIET_REASONS: PackedStringArray = [FirearmService.REASON_ON_COOLDOWN, FirearmService.REASON_RELOADING]
const REASON_TEXTS: Dictionary[String, String] = {
	FirearmService.REASON_NO_FIREARM: "총이 없습니다",
	FirearmService.REASON_NOT_A_FIREARM: "총이 아닙니다",
	FirearmService.REASON_MAGAZINE_EMPTY: "탄창이 비었습니다",
	FirearmService.REASON_MAGAZINE_FULL: "탄창이 가득 찼습니다",
	FirearmService.REASON_NO_AMMO: "맞는 탄약이 없습니다",
	PostureService.REASON_PLAYER_PRONE: "엎드린 채로는 쏠 수 없습니다",
}

var _firearms: FirearmCatalog
var _rules: FirearmSettings
## id -> StyleAActor (or null): the body of a player this view shows.
var _actor_of: Callable
var _mesh: ImmediateMesh = ImmediateMesh.new()
var _flash: OmniLight3D = OmniLight3D.new()
var _cases: SpentCases = SpentCases.new()
## Rows [from: Vector3, to: Vector3, until_sec: float].
var _tracers: Array[Array] = []
## [origin: Vector3, yaw: float, range_m: float, spread_deg: float], or empty.
var _aim: Array = []
var _flash_until_sec: float = 0.0
## player id -> when the gun leaves the hand again.
var _held_until_sec: Dictionary[String, float] = {}
## The local player's gun shown for as long as it aims ("" = none).
var _aimed_firearm_id: String = ""
var _local_player_id: String = ""
var _next_shot_at_sec: float = 0.0
## Local estimate of the bloom: [value, at_sec].
var _bloom: float = 0.0
var _bloom_at_sec: float = 0.0
var _reloading: bool = false


func _init(firearms: FirearmCatalog, rules: FirearmSettings, actor_of: Callable) -> void:
	_firearms = firearms
	_rules = rules
	_actor_of = actor_of
	var lines: MeshInstance3D = MeshInstance3D.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lines.mesh = _mesh
	lines.material_override = material
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	_flash.light_color = FLASH_COLOR
	_flash.light_energy = FLASH_ENERGY
	_flash.omni_range = FLASH_RANGE_M
	_flash.visible = false
	for turn: int in range(2):
		var flame: Sprite3D = Sprite3D.new()
		flame.texture = FLAME
		flame.hframes = FLAME_PICTURES
		flame.pixel_size = FLAME_LENGTH_M / float(FLAME.get_height())
		flame.offset.y = float(FLAME.get_height()) * 0.5 - FLAME_FOOT_PX
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.rotation.y = PI * 0.5 * float(turn)
		_flash.add_child(flame)
	add_child(_flash)
	add_child(_cases)


# ------------------------------------------------------------ pure rules

## The inventory row (ItemInstance dictionary of the local mirror) of the
## gun the next request means: the cursor's stack when that is a gun,
## otherwise the first gun in cursor order (what the server takes for "").
## {} when no gun is carried.
static func gun_row(inventory: Array[Dictionary], selected_id: String, firearms: FirearmCatalog) -> Dictionary:
	var rows: Dictionary[String, Dictionary] = {}
	for entry: Dictionary in inventory:
		if firearms.has(str(entry.get("definition_id", ""))):
			rows[str(entry["item_instance_id"])] = entry
	if rows.has(selected_id):
		return rows[selected_id]
	for item_id: String in InventorySelectionPolicy.ordered_item_ids(inventory):
		if rows.has(item_id):
			return rows[item_id]
	return {}


## The item id a fire or reload request carries: the cursor's stack when it
## is a gun, otherwise "" (the server then takes the first gun).
static func request_item_id(inventory: Array[Dictionary], selected_id: String, firearms: FirearmCatalog) -> String:
	for entry: Dictionary in inventory:
		if str(entry["item_instance_id"]) == selected_id and firearms.has(str(entry.get("definition_id", ""))):
			return selected_id
	return ""


## The carried rounds of `ammo_item_id` outside the magazines.
static func spare_rounds(inventory: Array[Dictionary], ammo_item_id: String) -> int:
	var total: int = 0
	for entry: Dictionary in inventory:
		if str(entry.get("definition_id", "")) == ammo_item_id:
			total += InventorySelectionPolicy.quantity_of_row(entry)
	return total


## "총 이름 · 탄창 12/15 · 예비 30" for the gun of gun_row (plus " · 장전 중"
## while `reloading`); "" when no gun is carried.
static func hud_text(inventory: Array[Dictionary], selected_id: String, firearms: FirearmCatalog, items: ItemCatalog, reloading: bool) -> String:
	var row: Dictionary = gun_row(inventory, selected_id, firearms)
	if row.is_empty():
		return ""
	var firearm: FirearmDefinition = firearms.get_definition(str(row["definition_id"]))
	var parts: PackedStringArray = [
		ClientPresentationFormatter.item_display_name(firearm.firearm_id, items),
		"탄창 %d/%d" % [int(row.get(ItemInstance.KEY_LOADED_ROUNDS, 0)), firearm.magazine_size],
		"예비 %d" % spare_rounds(inventory, firearm.ammo_item_id),
	]
	if reloading:
		parts.append("장전 중")
	return HUD_SEPARATOR.join(parts)


## The text for the answer to a fire or reload request ("" = show nothing).
static func result_text(ok: bool, reason: String) -> String:
	if ok or QUIET_REASONS.has(reason):
		return ""
	return REASON_TEXTS.get(reason, "총 요청 거부: %s" % reason)


# ------------------------------------------------------------ local player

## Whose view this is ("" = nobody yet). A new local player forgets what
## was shown for the previous one.
func follow(local_player_id: String) -> void:
	if local_player_id == _local_player_id:
		return
	_set_aimed_firearm("")
	_local_player_id = local_player_id
	_reloading = false
	_bloom = 0.0
	_next_shot_at_sec = 0.0
	_aim = []
	_tracers.clear()


## True while the local player aims a gun.
func is_aiming() -> bool:
	return not _aimed_firearm_id.is_empty()


## True while the server reloads the local player's gun.
func is_reloading() -> bool:
	return _reloading


## True when a fire request should be sent now: the trigger was pulled this
## frame, or is held with an automatic gun, and the gun's interval has
## passed since the last request this let through. During a reload only a pull
## with a gun loaded one by one: that ends it. `firearm` null (no gun in
## the mirror) asks on every pull and lets the server answer.
func wants_shot(pulled: bool, held: bool, firearm: FirearmDefinition, now_sec: float) -> bool:
	if not (pulled or (held and firearm != null and firearm.automatic)) or now_sec < _next_shot_at_sec:
		return false
	if _reloading:
		return firearm != null and firearm.loading() == FirearmDefinition.Loading.ONE_BY_ONE
	# A held trigger keeps the rate of the gun, whatever the length of a picture.
	var steady: bool = not pulled and now_sec - _next_shot_at_sec <= _rules.fire_jitter_sec
	_next_shot_at_sec = (_next_shot_at_sec if steady else now_sec) + (firearm.fire_interval_sec if firearm != null else 0.0)
	return true


## The spread (degrees) the local player's next shot is expected to have.
func expected_spread_deg(firearm: FirearmDefinition, now_sec: float) -> float:
	return FirearmHitRules.current_spread_deg(firearm.spread_deg, FirearmHitRules.recovered_bloom(_bloom, now_sec - _bloom_at_sec, _rules.bloom_recovery_per_sec))


## Shows (firearm set) or hides (null) the aim of the local player standing
## at `origin` (drawn position, feet) and looking along `yaw`, and keeps the
## gun in its hand meanwhile. `emptied`: no round is in it.
func set_aim(firearm: FirearmDefinition, origin: Vector3, yaw: float, now_sec: float, emptied: bool = false) -> void:
	_aim = [] if firearm == null else [origin, yaw, firearm.range_m, expected_spread_deg(firearm, now_sec)]
	_set_aimed_firearm("" if firearm == null else firearm.firearm_id, emptied)


func _set_aimed_firearm(firearm_id: String, emptied: bool = false) -> void:
	if firearm_id == _aimed_firearm_id:
		return
	_aimed_firearm_id = firearm_id
	var actor: StyleAActor = _actor_of.call(_local_player_id) as StyleAActor if not _local_player_id.is_empty() else null
	if actor == null:
		return
	if not firearm_id.is_empty():
		actor.show_firearm(firearm_id)
		actor.set_firearm_emptied(emptied)
	elif not _held_until_sec.has(_local_player_id):
		actor.hide_firearm()


# ------------------------------------------------------------ events

## One public firearm event (ClientFirearmState): a shot flashes, draws its
## pellets and puts the gun in the shooter's hand; the local player's own
## events also drive the spread estimate and the reloading mark.
func on_event(event: Dictionary, now_sec: float) -> void:
	var event_type: String = str(event.get(ClientFirearmState.KEY_EVENT_TYPE, ""))
	var shooter_id: String = str(event.get(ClientFirearmState.KEY_ATTACKER_ID, ""))
	var firearm_id: String = str(event.get(ClientFirearmState.KEY_FIREARM_ID, ""))
	var own: bool = not shooter_id.is_empty() and shooter_id == _local_player_id
	if own:
		_reloading = event_type == ClientFirearmState.EVENT_RELOAD_STARTED
	var actor: StyleAActor = _actor_of.call(shooter_id) as StyleAActor
	if actor != null and event_type != ClientFirearmState.EVENT_RELOAD_CANCELLED:
		if not actor.cases_out.is_connected(_on_cases_out):
			actor.cases_out.connect(_on_cases_out.bind(actor))
		actor.show_firearm(firearm_id)
		_held_until_sec[shooter_id] = now_sec + HELD_SEC
	if actor != null and event_type == ClientFirearmState.EVENT_RELOAD_STARTED:
		var duration_sec: float = float(event.get(ClientFirearmState.KEY_DURATION, 0.0))
		actor.start_reload(duration_sec, bool(event.get(ClientFirearmState.KEY_EMPTIED, false)), int(event.get(ClientFirearmState.KEY_ROUNDS, 1)))
		_held_until_sec[shooter_id] += duration_sec
	elif actor != null and event_type == ClientFirearmState.EVENT_RELOAD_CANCELLED:
		actor.stop_reload()
		if _held_until_sec.has(shooter_id):
			_held_until_sec[shooter_id] = now_sec + HELD_SEC
	if event_type != ClientFirearmState.EVENT_SHOT:
		return
	var firearm: FirearmDefinition = _firearms.get_definition(firearm_id)
	if own and firearm != null:
		_bloom = minf(FirearmHitRules.recovered_bloom(_bloom, now_sec - _bloom_at_sec, _rules.bloom_recovery_per_sec) + firearm.recoil, _rules.max_bloom)
		_bloom_at_sec = now_sec
	var at: Vector3 = event[ClientFirearmState.KEY_POSITION]
	if actor != null and firearm != null:
		actor.fire_firearm(firearm, bool(event.get(ClientFirearmState.KEY_EMPTIED, false)))
	var muzzle: Vector3 = _muzzle(actor, at, float(event[ClientFirearmState.KEY_AIM_YAW]))
	for pellet: Dictionary in event[ClientFirearmState.KEY_PELLETS]:
		var end: Vector2 = pellet[ClientFirearmState.PELLET_END]
		_tracers.append([muzzle, GroundHeight.lifted(Vector3(end.x, at.y, end.y)) + Vector3.UP * MUZZLE_HEIGHT_M, now_sec + TRACER_SEC])
	_flash.position = muzzle
	# Up in the picture is along the aim, turned about the barrel by chance.
	_flash.basis = Basis.looking_at(FirearmHitRules.point_along(Vector3.ZERO, float(event[ClientFirearmState.KEY_AIM_YAW]), 1.0)) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, randf() * TAU)
	for flame: Sprite3D in _flash.get_children():
		flame.frame = randi() % FLAME_PICTURES
		flame.scale = Vector3.ONE * FLAME_SIZES.get(firearm.ammo_item_id if firearm != null else "", 1.0)
	_flash.visible = true
	_flash_until_sec = now_sec + FLASH_SEC
	update(now_sec)


func _on_cases_out(at: Transform3D, way: Vector3, count: int, actor: StyleAActor) -> void:
	var firearm: FirearmDefinition = _firearms.get_definition(actor.shown_firearm_id())
	if firearm != null:
		_cases.throw_out(firearm.ammo_item_id, at, way, count, actor.global_position.y)


## Where a shot of somebody standing at `position` (server position, feet)
## aiming along `yaw` is drawn to start.
static func muzzle_point(position: Vector3, yaw: float) -> Vector3:
	return GroundHeight.lifted(position) + Vector3.UP * MUZZLE_HEIGHT_M + FirearmHitRules.point_along(Vector3.ZERO, yaw, MUZZLE_FORWARD_M)


static func _muzzle(actor: StyleAActor, position: Vector3, yaw: float) -> Vector3:
	var at: Vector3 = actor.gun_muzzle() if actor != null else Vector3.INF
	return at if at.is_finite() else muzzle_point(position, yaw)


## How many tracers are still drawn (tests).
func tracer_count() -> int:
	return _tracers.size()


func is_flashing() -> bool:
	return _flash.visible


# ------------------------------------------------------------ drawing

func _process(_delta: float) -> void:
	update(float(Time.get_ticks_msec()) / 1000.0)


## Drops what has run out and redraws the lines.
func update(now_sec: float) -> void:
	_tracers = _tracers.filter(func(row: Array) -> bool: return now_sec < float(row[2]))
	_flash.visible = _flash.visible and now_sec < _flash_until_sec
	for player_id: String in _held_until_sec.keys():
		if now_sec < _held_until_sec[player_id]:
			continue
		_held_until_sec.erase(player_id)
		var actor: StyleAActor = _actor_of.call(player_id) as StyleAActor
		if actor != null and not (player_id == _local_player_id and not _aimed_firearm_id.is_empty()):
			actor.hide_firearm()
	_mesh.clear_surfaces()
	var aimed: bool = not _aim.is_empty() and not _reloading
	if _tracers.is_empty() and not aimed:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for row: Array in _tracers:
		_line(row[0], row[1], TRACER_COLOR)
	if aimed:
		var origin: Vector3 = _aim[0]
		var from: Vector3 = _muzzle(_actor_of.call(_local_player_id) as StyleAActor, origin, _aim[1])
		var half_rad: float = deg_to_rad(float(_aim[3])) * 0.5
		# The middle of the cone, then its two edges.
		for row: Array in [[0.0, AIM_COLOR], [-half_rad, SPREAD_COLOR], [half_rad, SPREAD_COLOR]]:
			var end: Vector3 = FirearmHitRules.point_along(origin, float(_aim[1]) + float(row[0]), float(_aim[2]))
			_line(from, Vector3(end.x, from.y, end.z), row[1])
	_mesh.surface_end()


func _line(from: Vector3, to: Vector3, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(from)
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(to)
