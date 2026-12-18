extends "res://tools/capture_view.gd"
## C plan 3D: shoots the creation screen on the detailed survivor look, in
## a real window, after import. One PNG per shot beside ZSS_CAPTURE_PATH
## (<base>-<shot>.png); existing files are never overwritten. From the
## build/parts/test copy in Git Bash:
## ZSS_CAPTURE_PATH="D:/LAST-HAVEN/Project-ZSS-wt-survivor-parts/build/parts/creation3d/screen-$(date +%s).png" \
##   "$GODOT" --path . --windowed --resolution 1600x900 --script res://tests/capture_survivor_creation.gd

const SHOTS: PackedStringArray = ["male", "female", "female_face"]
const SETTLE_FRAMES: int = 60

var _screen: CharacterCreationScreen
var _shot: int = 0


func _initialize() -> void:
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	if _path.is_empty() or DisplayServer.get_name() == "headless":
		push_error("[capture] use a window and set ZSS_CAPTURE_PATH to a new PNG path")
		quit(1)
		return
	_screen = (load(CharacterCreationScreen.SCENE_PATH) as PackedScene).instantiate() as CharacterCreationScreen
	root.add_child(_screen)
	_start.call_deferred()


func _start() -> void:
	var traits := TraitRules.new(TraitSettings.load_or_default(), TraitCatalog.load_directory())
	_screen.setup(CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory(), traits))
	_screen.open(true)
	_prepare_shot()


## Drives the real widgets, in SHOTS order, from the shipped defaults.
static func pose(screen: CharacterCreationScreen, shot: String) -> void:
	var edit := screen.get_node("%NameEdit") as LineEdit
	var preview := screen.get_node("%CharacterPreview") as CharacterCreationPreview
	match shot:
		"male":
			edit.text = "김민호"
			screen.select_look_tab(2)
			for step: int in 3:
				(screen.look_row("beard").get_node("Next") as Button).pressed.emit()
			screen.select_look_tab(0)
			(screen.look_row("jaw").get_node("Slider") as HSlider).value = 0.4
		"female":
			edit.text = "이지수"
			(screen.get_node("%LookRows").get_node("LookSexes/LookSex_female") as Button).pressed.emit()
			screen.select_look_tab(2)
			for step: int in 2:
				(screen.look_row("hair").get_node("Next") as Button).pressed.emit()
			screen.select_look_tab(3)
			(screen.look_row("top").get_node("Next") as Button).pressed.emit()
			screen.select_look_tab(4)
			for step: int in 3:
				(screen.look_row("hat").get_node("Next") as Button).pressed.emit()
		"female_face":
			if not preview.is_face():
				(screen.get_node("%FaceButton") as Button).pressed.emit()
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
	if FileAccess.file_exists(target) or not _screen.is_detail_mode():
		push_error("[capture] existing file or not on the detailed look: " + target)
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
