class_name SurvivorLookLabels
extends RefCounted
## Korean texts and grouping of the detailed survivor look (C plan 3D) for
## the creation screen. Every key of SurvivorLook appears in exactly one
## group; tests check that a key added to SurvivorLook gets a label here.
## The stage 2 review window (tests/capture_survivor_parts.gd) keeps its own
## copy so the game never loads a file from tests/.

const SEX: Dictionary = {"male": "남성", "female": "여성"}
const TABS: PackedStringArray = ["얼굴", "체형", "머리", "옷", "장신구"]
## One Dictionary per tab: section heading -> keys, top to bottom.
const GROUPS: Array[Dictionary] = [
	{"얼굴형": ["face_width", "face_length", "cheek", "jaw", "chin"],
	 "눈": ["eye_size", "eye_spacing", "eye_tilt", "eye_height"],
	 "코와 입": ["nose_width", "nose_height", "nose_depth", "mouth_width", "lip_size"],
	 "피부": ["skin", "age", "freckles"]},
	{"체격": ["height", "frame", "fat", "muscle"],
	 "비율": ["shoulders", "arms", "legs", "waist", "hips"]},
	{"머리카락": ["hair", "hair_color"], "눈썹": ["brow", "brow_color"],
	 "수염": ["beard", "beard_color"]},
	{"상의": ["outer", "top", "top_color"], "하의와 신발": ["bottom", "bottom_color", "shoes"]},
	{"머리와 얼굴": ["hat", "glasses", "mask", "ears"], "소지품": ["neck", "bag", "gloves", "wrist"]},
]
## The heading a woman does not see (SurvivorLook allows no beard).
const MALE_ONLY_GROUP: String = "수염"
const LABELS: Dictionary = {
	"face_width": "얼굴 너비", "face_length": "얼굴 길이", "cheek": "광대", "jaw": "턱 너비", "chin": "턱끝",
	"eye_size": "눈 크기", "eye_spacing": "눈 간격", "eye_tilt": "눈꼬리", "eye_height": "눈 높이",
	"nose_width": "코 너비", "nose_height": "코 위치", "nose_depth": "콧대", "mouth_width": "입 너비",
	"lip_size": "입술 두께", "skin": "피부 밝기", "age": "나이", "freckles": "주근깨",
	"height": "키", "frame": "골격", "fat": "체지방", "muscle": "근육량", "shoulders": "어깨너비",
	"arms": "팔 길이", "legs": "다리 길이", "waist": "허리", "hips": "골반",
	"hair": "모양", "hair_color": "머리색", "brow": "모양", "brow_color": "눈썹 색",
	"beard": "모양", "beard_color": "수염 색", "outer": "겉옷", "top": "상의", "top_color": "상의 색",
	"bottom": "하의", "bottom_color": "하의 색", "shoes": "신발", "hat": "모자", "glasses": "안경",
	"ears": "귀", "mask": "마스크", "bag": "가방", "gloves": "장갑", "wrist": "손목", "neck": "목",
}
const OPTIONS: Dictionary = {
	"hair": {"original": "기본", "crop": "짧은 머리", "long": "긴 머리"},
	"hair_color": {"original": "기본", "brown": "갈색", "blond": "금발", "gray": "회색"},
	"brow": {"original": "기본", "straight": "일자", "arched": "아치"},
	"brow_color": {"original": "기본", "brown": "갈색", "gray": "회색"},
	"beard": {"none": "없음", "stubble": "짧게", "mustache": "콧수염", "full": "덥수룩"},
	"beard_color": {"original": "기본", "brown": "갈색", "gray": "회색"},
	"outer": {"original": "재킷", "none": "없음"},
	"top": {"tee": "티셔츠", "hoodie": "후드", "base": "기본 이너"},
	"top_color": {"original": "기본", "olive": "올리브", "blue": "파랑", "red": "빨강", "black": "검정"},
	"bottom": {"original": "긴바지", "shorts": "반바지", "base": "기본 이너"},
	"bottom_color": {"original": "기본", "olive": "올리브", "blue": "파랑", "black": "검정"},
	"shoes": {"original": "기본", "sneakers": "운동화"},
	"hat": {"none": "없음", "cap": "캡", "beanie": "비니", "trail": "등산 모자"},
	"glasses": {"none": "없음", "round": "원형", "square": "사각", "sun": "선글라스", "goggles": "고글"},
	"mask": {"none": "없음", "cloth": "천 마스크"},
	"ears": {"none": "없음", "stud": "링 귀걸이"},
	"neck": {"none": "없음", "scarf": "목도리", "chain": "목걸이"},
	"bag": {"none": "없음", "pack": "백팩", "sling": "크로스백", "hip": "힙색"},
	"gloves": {"none": "없음", "work": "작업 장갑", "half": "반장갑"},
	"wrist": {"none": "없음", "watch": "손목시계", "band": "가죽 팔찌"},
}
const CLOTHING_TAB: int = 3
## Shown under the clothing tab: why choosing a top changes the jacket.
const CLOTHING_NOTE: String = "상의를 고르면 겉옷을 벗습니다. 고른 옷은 아이템으로 주어지지 않습니다."


## The Korean text of an option (the id itself if a label is missing).
static func option_text(key: String, option_id: String) -> String:
	return str((OPTIONS.get(key, {}) as Dictionary).get(option_id, option_id))
