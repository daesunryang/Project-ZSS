extends "res://tools/capture_view.gd"
## Windowed only, after import. From the worktree in Git Bash:
## ZSS_CAPTURE_PATH="$(pwd -W)/.tmp_s3/creation-$(date +%s).png" "$GODOT" --path .tmp_s3/test --windowed --resolution 1600x900 --script res://tests/capture_character_creation.gd

const SHOTS: PackedStringArray = ["female", "male", "rotated"]
const SETTLE_FRAMES: int = 60

var _screen: CharacterCreationScreen
var _shot: int = 0


func _initialize() -> void:
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	if _path.is_empty() or DisplayServer.get_name() == "headless":
		push_error("[capture] use a window and set ZSS_CAPTURE_PATH to a new PNG path")
		quit(1)
		return
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_screen = (load(CharacterCreationScreen.SCENE_PATH) as PackedScene).instantiate() as CharacterCreationScreen
	root.add_child(_screen)
	_start.call_deferred()


func _start() -> void:
	var traits := TraitRules.new(TraitSettings.load_or_default(), TraitCatalog.load_directory())
	_screen.setup(CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory(), traits))
	# The 13-slot path; tests/capture_survivor_creation.gd shoots the detailed look.
	_screen.set_detail_mode(false)
	_screen.open(true)
	_prepare_shot()


## Exercise the actual controls, in SHOTS order, from the shipped defaults.
static func pose(screen: CharacterCreationScreen, shot: String) -> void:
	var edit := screen.get_node("%NameEdit") as LineEdit
	match shot:
		"female":
			edit.text = "이지수"
			for id: String in ["sex", "hair_style", "hair_style", "brow_style", "face_shape"]:
				(screen.slot_row(id).get_node("Next") as Button).pressed.emit()
		"male":
			edit.text = "김민호"
			for id: String in ["sex", "age", "hair_style", "beard", "beard", "glasses"]:
				(screen.slot_row(id).get_node("Next") as Button).pressed.emit()
		"rotated":
			(screen.get_node("%RotateRight") as Button).pressed.emit()
			(screen.get_node("%RotateRight") as Button).pressed.emit()
	edit.release_focus()


func _prepare_shot() -> void:
	pose(_screen, SHOTS[_shot])
	_wait_frames = SETTLE_FRAMES


func _process(_delta: float) -> bool:
	if _screen == null or not _screen.is_open():
		return false
	if _wait_frames > 0:
		_wait_frames -= 1
		return false
	var target: String = "%s-%s.png" % [_path.get_basename(), SHOTS[_shot]]
	if FileAccess.file_exists(target) or _screen.find_child("body_head*__*", true, false) == null:
		push_error("[capture] existing file or missing realpilot preview: " + target)
		quit(1)
		return false
	_capture(target)
	if not FileAccess.file_exists(target):
		quit(1)
		return false
	_shot += 1
	if _shot == SHOTS.size():
		_screen.close()
		return true
	_prepare_shot()
	return false
