class_name KeyBindingCatalog
extends RefCounted
## Every key the player may change on the settings screen (docs/11 §22.2):
## the keys of CameraSettings and ClientPresentationSettings, with the input
## action each one drives, its group and its Korean name, and the rules a new
## key must follow. Pure: no Node, no file. Client only.
##
## Rules (a refused key keeps the old one and says why):
##   - two actions never share a key (the same rule as the two settings
##     resources' validate() and keys_shared_with());
##   - the number keys 1-9 choose the answers of a conversation
##     (ClientInputActions.TALK_CHOICE_*, fixed), so only the build-mode keys
##     that are off outside the build mode may use them (the answers are off
##     inside it);
##   - the settings key (SettingsMenuSettings.menu_key, Esc) is only the
##     conversation end key's default; the Windows key is never used.

## Where a key setting lives.
enum Source { CAMERA, PRESENTATION }

## Columns of ENTRIES.
const COL_SETTING: int = 0
const COL_SOURCE: int = 1
const COL_ACTION: int = 2
const COL_GROUP: int = 3
const COL_LABEL: int = 4

const GROUP_MOVE: String = "이동·카메라"
const GROUP_ACTION: String = "행동"
const GROUP_ITEMS: String = "소지품"
const GROUP_TRADE: String = "거래"
const GROUP_CONTAINER: String = "보관함"
const GROUP_BUILD: String = "건축"
const GROUP_TALK: String = "대화"
const GROUP_TOOLS: String = "개발 도구"

## One row per key, in the order of the list on the screen:
## [setting name, Source, input action, group, Korean name].
const ENTRIES: Array[Array] = [
	["move_forward_key", Source.CAMERA, ClientInputActions.MOVE_FORWARD, GROUP_MOVE, "앞으로"],
	["move_backward_key", Source.CAMERA, ClientInputActions.MOVE_BACKWARD, GROUP_MOVE, "뒤로"],
	["move_left_key", Source.CAMERA, ClientInputActions.MOVE_LEFT, GROUP_MOVE, "왼쪽으로"],
	["move_right_key", Source.CAMERA, ClientInputActions.MOVE_RIGHT, GROUP_MOVE, "오른쪽으로"],
	["sprint_key", Source.CAMERA, ClientInputActions.SPRINT, GROUP_MOVE, "달리기 (누르고 있기)"],
	["camera_height_up_key", Source.CAMERA, ClientInputActions.CAMERA_HEIGHT_UP, GROUP_MOVE, "카메라 높이 올리기"],
	["camera_height_down_key", Source.CAMERA, ClientInputActions.CAMERA_HEIGHT_DOWN, GROUP_MOVE, "카메라 높이 내리기"],
	["pickup_key", Source.CAMERA, ClientInputActions.PICKUP, GROUP_ACTION, "줍기·문 여닫기"],
	["consume_key", Source.PRESENTATION, ClientInputActions.CONSUME, GROUP_ACTION, "음식 먹기"],
	["drink_key", Source.PRESENTATION, ClientInputActions.DRINK, GROUP_ACTION, "물 마시기"],
	["bandage_key", Source.PRESENTATION, ClientInputActions.USE_BANDAGE, GROUP_ACTION, "붕대 감기"],
	["cure_key", Source.PRESENTATION, ClientInputActions.USE_CURE, GROUP_ACTION, "치료제 쓰기"],
	["treat_other_modifier_key", Source.PRESENTATION, ClientInputActions.TREAT_OTHER, GROUP_ACTION, "다른 사람에게 쓰기·상자 잠그기 (함께 누르기)"],
	["rest_key", Source.PRESENTATION, ClientInputActions.REST, GROUP_ACTION, "눕기·일어나기"],
	["prone_key", Source.PRESENTATION, ClientInputActions.PRONE, GROUP_ACTION, "엎드리기·일어서기"],
	["select_previous_key", Source.PRESENTATION, ClientInputActions.SELECT_PREVIOUS, GROUP_ITEMS, "이전 물건 고르기"],
	["select_next_key", Source.PRESENTATION, ClientInputActions.SELECT_NEXT, GROUP_ITEMS, "다음 물건 고르기"],
	["drop_key", Source.PRESENTATION, ClientInputActions.DROP, GROUP_ITEMS, "내려놓기"],
	["drop_stack_modifier_key", Source.PRESENTATION, ClientInputActions.DROP_STACK, GROUP_ITEMS, "묶음째 (함께 누르기)"],
	["wear_toggle_key", Source.PRESENTATION, ClientInputActions.WEAR_TOGGLE, GROUP_ITEMS, "옷 입기·벗기"],
	["wear_restore_key", Source.PRESENTATION, ClientInputActions.WEAR_RESTORE, GROUP_ITEMS, "기본 복장으로 되돌리기"],
	["trim_key", Source.PRESENTATION, ClientInputActions.TRIM, GROUP_ITEMS, "원래 길이로 다듬기"],
	["wash_key", Source.PRESENTATION, ClientInputActions.WASH, GROUP_ITEMS, "씻기"],
	["crafting_key", Source.PRESENTATION, ClientInputActions.CRAFT, GROUP_ITEMS, "제작 창·건축 메뉴 열기·닫기"],
	["trade_request_key", Source.PRESENTATION, ClientInputActions.TRADE_REQUEST, GROUP_TRADE, "거래 요청"],
	["trade_accept_key", Source.PRESENTATION, ClientInputActions.TRADE_ACCEPT, GROUP_TRADE, "수락·확정"],
	["trade_decline_key", Source.PRESENTATION, ClientInputActions.TRADE_DECLINE, GROUP_TRADE, "거절·취소"],
	["trade_offer_add_key", Source.PRESENTATION, ClientInputActions.TRADE_OFFER_ADD, GROUP_TRADE, "내놓을 수 올리기"],
	["trade_offer_remove_key", Source.PRESENTATION, ClientInputActions.TRADE_OFFER_REMOVE, GROUP_TRADE, "내놓을 수 내리기"],
	["container_open_key", Source.PRESENTATION, ClientInputActions.CONTAINER_OPEN, GROUP_CONTAINER, "열기·닫기"],
	["container_previous_key", Source.PRESENTATION, ClientInputActions.CONTAINER_PREVIOUS, GROUP_CONTAINER, "이전 칸"],
	["container_next_key", Source.PRESENTATION, ClientInputActions.CONTAINER_NEXT, GROUP_CONTAINER, "다음 칸"],
	["container_take_key", Source.PRESENTATION, ClientInputActions.CONTAINER_TAKE, GROUP_CONTAINER, "꺼내기"],
	["container_put_key", Source.PRESENTATION, ClientInputActions.CONTAINER_PUT, GROUP_CONTAINER, "넣기"],
	["build_mode_key", Source.PRESENTATION, ClientInputActions.BUILD_MODE, GROUP_BUILD, "건축 모드 켜기·끄기"],
	["build_floor_key", Source.PRESENTATION, ClientInputActions.BUILD_FLOOR, GROUP_BUILD, "바닥 고르기"],
	["build_wall_key", Source.PRESENTATION, ClientInputActions.BUILD_WALL, GROUP_BUILD, "벽 고르기"],
	["build_door_key", Source.PRESENTATION, ClientInputActions.BUILD_DOOR, GROUP_BUILD, "문 고르기"],
	["build_storage_box_key", Source.PRESENTATION, ClientInputActions.BUILD_STORAGE_BOX, GROUP_BUILD, "보관 상자 고르기"],
	["build_campfire_key", Source.PRESENTATION, ClientInputActions.BUILD_CAMPFIRE, GROUP_BUILD, "모닥불 고르기"],
	["build_workbench_key", Source.PRESENTATION, ClientInputActions.BUILD_WORKBENCH, GROUP_BUILD, "작업대 고르기"],
	["build_window_key", Source.PRESENTATION, ClientInputActions.BUILD_WINDOW, GROUP_BUILD, "창문 벽 고르기"],
	["build_fence_key", Source.PRESENTATION, ClientInputActions.BUILD_FENCE, GROUP_BUILD, "울타리 고르기"],
	["build_gate_key", Source.PRESENTATION, ClientInputActions.BUILD_GATE, GROUP_BUILD, "울타리 문 고르기"],
	["build_bed_key", Source.PRESENTATION, ClientInputActions.BUILD_BED, GROUP_BUILD, "침대 고르기"],
	["build_rotate_key", Source.PRESENTATION, ClientInputActions.BUILD_ROTATE, GROUP_BUILD, "돌리기"],
	["build_deliver_key", Source.PRESENTATION, ClientInputActions.BUILD_DELIVER, GROUP_BUILD, "자재 넣기"],
	["build_work_key", Source.PRESENTATION, ClientInputActions.BUILD_WORK, GROUP_BUILD, "작업 시작·멈추기"],
	["build_remove_key", Source.PRESENTATION, ClientInputActions.BUILD_REMOVE, GROUP_BUILD, "취소·철거"],
	["npc_talk_key", Source.PRESENTATION, ClientInputActions.NPC_TALK, GROUP_TALK, "말 걸기"],
	["npc_talk_end_key", Source.PRESENTATION, ClientInputActions.NPC_TALK_END, GROUP_TALK, "대화 끝내기"],
	["cell_overlay_key", Source.PRESENTATION, ClientInputActions.CELL_OVERLAY, GROUP_TOOLS, "셀 경계 보이기"],
	["npc_debug_overlay_key", Source.PRESENTATION, ClientInputActions.NPC_DEBUG_OVERLAY, GROUP_TOOLS, "NPC AI 디버그"],
]

## Keys that may use the number keys 1-9: they act only in the build mode,
## where the number keys do not choose answers.
const DIGIT_KEY_SETTINGS: PackedStringArray = ["build_floor_key", "build_wall_key", "build_door_key", "build_storage_box_key", "build_campfire_key", "build_workbench_key", "build_window_key", "build_fence_key", "build_gate_key", "build_bed_key", "build_rotate_key"]
## The only key that may be the settings key (its shipped default; the
## conversation is ended first while it is open).
const MENU_KEY_SETTINGS: PackedStringArray = ["npc_talk_end_key"]
## Never assignable.
const FORBIDDEN_KEYS: Array[Key] = [KEY_NONE, KEY_META, KEY_UNKNOWN]

## Shorter names than OS.get_keycode_string() for keys whose name is a word
## for a sign. Every other key uses the engine's name ("W", "F3", "PageUp").
const SHORT_NAMES: Dictionary[Key, String] = {
	KEY_ESCAPE: "Esc",
	KEY_PERIOD: ".",
	KEY_COMMA: ",",
	KEY_SLASH: "/",
	KEY_BACKSLASH: "\\",
	KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'",
	KEY_BRACKETLEFT: "[",
	KEY_BRACKETRIGHT: "]",
	KEY_QUOTELEFT: "`",
	KEY_MINUS: "-",
	KEY_EQUAL: "=",
	KEY_META: "Windows",
}


## The setting names, in list order.
static func setting_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for entry: Array in ENTRIES:
		names.append(entry[COL_SETTING])
	return names


static func has_setting(setting: String) -> bool:
	return _entry(setting).size() > 0


static func label_of(setting: String) -> String:
	var entry: Array = _entry(setting)
	return str(entry[COL_LABEL]) if entry.size() > 0 else setting


static func group_of(setting: String) -> String:
	var entry: Array = _entry(setting)
	return str(entry[COL_GROUP]) if entry.size() > 0 else ""


static func action_of(setting: String) -> StringName:
	var entry: Array = _entry(setting)
	return entry[COL_ACTION] if entry.size() > 0 else &""


## The groups in list order, each once.
static func groups() -> PackedStringArray:
	var result: PackedStringArray = []
	for entry: Array in ENTRIES:
		if not result.has(entry[COL_GROUP]):
			result.append(entry[COL_GROUP])
	return result


## setting name -> key, read from the two settings resources.
static func read_keys(camera: CameraSettings, presentation: ClientPresentationSettings) -> Dictionary[String, Key]:
	var keys: Dictionary[String, Key] = {}
	for entry: Array in ENTRIES:
		var holder: Resource = camera if entry[COL_SOURCE] == Source.CAMERA else presentation
		keys[entry[COL_SETTING]] = holder.get(entry[COL_SETTING]) as Key
	return keys


## Writes the known settings of `keys` into the two settings resources (in
## place: give them the view's own copies, never the shared loaded ones).
static func write_keys(keys: Dictionary[String, Key], camera: CameraSettings, presentation: ClientPresentationSettings) -> void:
	for entry: Array in ENTRIES:
		var setting: String = entry[COL_SETTING]
		if not keys.has(setting):
			continue
		var holder: Resource = camera if entry[COL_SOURCE] == Source.CAMERA else presentation
		holder.set(setting, keys[setting])


## Whether `setting` may take `key` given the other keys in `keys`.
## Returns {"ok": bool, "message": String (Korean, "" when ok),
## "conflict": the setting that already has the key ("" when none)}.
static func check_binding(keys: Dictionary[String, Key], setting: String, key: Key, menu_key: Key = KEY_ESCAPE) -> Dictionary:
	if not has_setting(setting):
		return _refused("알 수 없는 조작입니다.")
	if FORBIDDEN_KEYS.has(key):
		return _refused("%s 키는 쓸 수 없습니다." % key_label(key) if key == KEY_META else "이 키는 쓸 수 없습니다.")
	if key == menu_key and not MENU_KEY_SETTINGS.has(setting):
		return _refused("%s는 설정 화면을 여닫는 키라 다른 조작에 쓸 수 없습니다." % key_label(menu_key))
	if is_answer_digit(key) and not DIGIT_KEY_SETTINGS.has(setting):
		return _refused("숫자 1~9는 대화에서 답을 고르는 키라 건축 모드의 고르기·돌리기 키에만 쓸 수 있습니다.")
	for other: String in keys:
		if other != setting and keys[other] == key:
			return {"ok": false, "message": "%s 키는 이미 '%s'에 쓰고 있습니다. 그쪽을 먼저 다른 키로 바꾸세요." % [key_label(key), label_of(other)], "conflict": other}
	return {"ok": true, "message": "", "conflict": ""}


## Problems of a whole set of keys (empty = usable): a missing or unknown
## setting, or a key check_binding() would refuse.
static func validate_keys(keys: Dictionary[String, Key], menu_key: Key = KEY_ESCAPE) -> PackedStringArray:
	var problems: PackedStringArray = []
	for setting: String in setting_names():
		if not keys.has(setting):
			problems.append("%s is missing" % setting)
			continue
		var result: Dictionary = check_binding(keys, setting, keys[setting], menu_key)
		if not bool(result["ok"]):
			problems.append("%s: %s" % [setting, str(result["message"])])
	for setting: String in keys:
		if not has_setting(setting):
			problems.append("%s is not a key setting" % setting)
	return problems


## True for the number keys that choose conversation answers.
static func is_answer_digit(key: Key) -> bool:
	return ClientInputActions.talk_choice_keys().has(key)


## The key's name as the settings screen shows it.
static func key_label(key: Key) -> String:
	if SHORT_NAMES.has(key):
		return SHORT_NAMES[key]
	var name: String = OS.get_keycode_string(key)
	if name.begins_with("Kp "):
		return "숫자패드 " + name.substr(3)
	return name if not name.is_empty() else "?"


## The key a settings file writes ("W", "Period", "PageUp"): the engine's
## own name, which OS.find_keycode_from_string() reads back.
static func key_to_text(key: Key) -> String:
	return OS.get_keycode_string(key)


## The key named by `text` (KEY_NONE when the text names no key).
static func key_from_text(text: String) -> Key:
	if text.strip_edges().is_empty():
		return KEY_NONE
	return OS.find_keycode_from_string(text.strip_edges()) as Key


static func _entry(setting: String) -> Array:
	for entry: Array in ENTRIES:
		if entry[COL_SETTING] == setting:
			return entry
	return []


static func _refused(message: String) -> Dictionary:
	return {"ok": false, "message": message, "conflict": ""}
