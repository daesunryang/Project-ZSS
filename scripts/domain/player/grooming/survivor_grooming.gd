class_name SurvivorGrooming
extends RefCounted
## The visible wear of a detailed survivor (C plan step 4, docs/09 §14.24
## "자라는 머리와 오염"): what the server sends and the model shows. User
## decisions (2026-12-17): "게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면
## 원래 길이로 복원", "먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐".
##
## Only steps travel, never the server's own numbers (time, wounds):
##   hair, beard  0..GROWTH_STEPS   (0 = trimmed, GROWTH_STEPS = longest)
##   soil         0..SOIL_STEPS     (0 = washed)
##   marks        PART_COUNT ints in BodyPart order:
##                MARK_CLOSED -2 a closed cut, MARK_BRUISE -1 a bruise,
##                MARK_NONE 0, 1..BLOOD_STEPS drying blood after the
##                bleeding stopped (BLOOD_STEPS = freshest),
##                MARK_BLEEDING bleeding now.
## A survivor with nothing to show has the empty document {}.
## Shared by GroomingService (server) and ClientCharacterState (client).

const KEY_HAIR: String = "hair"
const KEY_BEARD: String = "beard"
const KEY_SOIL: String = "soil"
const KEY_MARKS: String = "marks"

const GROWTH_STEPS: int = 20
const SOIL_STEPS: int = 10
const BLOOD_STEPS: int = 4
const MARK_CLOSED: int = -2
const MARK_BRUISE: int = -1
const MARK_NONE: int = 0
const MARK_BLEEDING: int = BLOOD_STEPS + 1
## BodyPart.NAMES.size(): head, torso, arms, hands, legs, feet (left first).
const PART_COUNT: int = 10

## Shader values (survivor_detail.gdshader marks_*).
const SHADER_BLEEDING: float = 2.0


## A clean survivor: no marks on any part.
static func no_marks() -> Array:
	var marks: Array = []
	marks.resize(PART_COUNT)
	marks.fill(MARK_NONE)
	return marks


## {} when nothing shows, otherwise the four keys.
static func document(hair: int, beard: int, soil: int, marks: Array) -> Dictionary:
	if hair == 0 and beard == 0 and soil == 0 and marks == no_marks():
		return {}
	return {KEY_HAIR: hair, KEY_BEARD: beard, KEY_SOIL: soil, KEY_MARKS: marks.duplicate()}


## A document read back from a save (JSON gives its integers back as
## floats): the same document with integers, or {} when it does not hold a
## valid one (a whole number stays itself, anything else is refused).
static func from_saved(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		return {}
	var saved: Dictionary = value
	var doc: Dictionary = {}
	for key: String in [KEY_HAIR, KEY_BEARD, KEY_SOIL]:
		if not _is_whole(saved.get(key, null)):
			return {}
		doc[key] = int(saved[key])
	var marks: Variant = saved.get(KEY_MARKS, null)
	if typeof(marks) != TYPE_ARRAY:
		return {}
	var whole_marks: Array = []
	for mark: Variant in marks as Array:
		if not _is_whole(mark):
			return {}
		whole_marks.append(int(mark))
	doc[KEY_MARKS] = whole_marks
	return doc if saved.size() == doc.size() and is_valid(doc) else {}


static func _is_whole(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)) and float(value) == floorf(float(value)))


## True for {} and for a document document() can make (the client checks
## what the network brings before showing it).
static func is_valid(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var doc: Dictionary = value
	if doc.is_empty():
		return true
	if doc.size() != 4:
		return false
	for key: String in [KEY_HAIR, KEY_BEARD]:
		if not _int_in(doc.get(key, null), 0, GROWTH_STEPS):
			return false
	if not _int_in(doc.get(KEY_SOIL, null), 0, SOIL_STEPS):
		return false
	var marks: Variant = doc.get(KEY_MARKS, null)
	if typeof(marks) != TYPE_ARRAY or (marks as Array).size() != PART_COUNT:
		return false
	for mark: Variant in marks:
		if not _int_in(mark, MARK_CLOSED, MARK_BLEEDING):
			return false
	return true


## 0..1 hair growth of a valid document.
static func hair_growth(doc: Dictionary) -> float:
	return float(doc.get(KEY_HAIR, 0)) / GROWTH_STEPS


static func beard_growth(doc: Dictionary) -> float:
	return float(doc.get(KEY_BEARD, 0)) / GROWTH_STEPS


static func soil_amount(doc: Dictionary) -> float:
	return float(doc.get(KEY_SOIL, 0)) / SOIL_STEPS


## The shader value of one mark: -2, -1, 0, (0, 1] or 2.
static func shader_mark(mark: int) -> float:
	if mark == MARK_BLEEDING:
		return SHADER_BLEEDING
	if mark > 0:
		return float(mark) / BLOOD_STEPS
	return float(mark)


## The PART_COUNT shader values of a valid document (all 0 for {}).
static func shader_marks(doc: Dictionary) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	values.resize(PART_COUNT)
	var marks: Array = doc.get(KEY_MARKS, no_marks())
	for index: int in PART_COUNT:
		values[index] = shader_mark(int(marks[index]))
	return values


static func _int_in(value: Variant, low: int, high: int) -> bool:
	return typeof(value) == TYPE_INT and int(value) >= low and int(value) <= high
