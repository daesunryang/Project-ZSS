class_name BusanNameTable
extends Resource
## The words shop signs of the real Busan map are made of (busan-phase0,
## plan §5): invented names only. A name is "[a native word, a thing of
## nature or a virtue] + [a trade]", or one of a few invented chains with a
## branch name. NEVER a real brand, franchise or company name, and never a
## parody that is one letter off: `banned_words` lists what must not appear
## in any name, and a unit test builds every name this table can give and
## checks it (tests/unit/busan_names_test.gd).
##
## PROVISIONAL: none of these names was looked up in a trademark register
## yet (plan §5.1 rule 9, a user decision before release).

const DEFAULT_PATH: String = "res://resources/definitions/busan/busan_name_table.tres"
const FIELD_SEPARATOR: String = ":"
const TRADE_FIELDS: int = 2
const CHAIN_FIELDS: int = 3

## The first word of a shop's name.
@export var prefixes: PackedStringArray = []
## "building_type:trade": the trades a building of a type can have
## (MapBuildingDefinition.building_type; "pharmacy:약국").
@export var trades: PackedStringArray = []
## "building_type:chain name:branch word": the invented chains
## ("store:하루온 편의점:점").
@export var chains: PackedStringArray = []
## Place words of a branch name ("용호" -> "용호점"). Real place names are
## fine here.
@export var branch_places: PackedStringArray = []
## Words no name may contain (real chains and companies).
@export var banned_words: PackedStringArray = []


## The trades of a building type ([] = it gets no sign).
func trades_of(building_type: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for row: String in trades:
		var fields: PackedStringArray = row.split(FIELD_SEPARATOR)
		if fields.size() == TRADE_FIELDS and fields[0] == building_type:
			found.append(fields[1])
	return found


## The chains of a building type: [[name, branch word], ...].
func chains_of(building_type: String) -> Array[PackedStringArray]:
	var found: Array[PackedStringArray] = []
	for row: String in chains:
		var fields: PackedStringArray = row.split(FIELD_SEPARATOR)
		if fields.size() == CHAIN_FIELDS and fields[0] == building_type:
			found.append(PackedStringArray([fields[1], fields[2]]))
	return found


## The building types that have a trade or a chain.
func building_types() -> PackedStringArray:
	var types: PackedStringArray = []
	for row: String in trades + chains:
		var building_type: String = row.split(FIELD_SEPARATOR)[0]
		if not types.has(building_type):
			types.append(building_type)
	return types


## The banned word a text contains ("" = none). Letters are compared
## without case and without spaces.
func banned_word_in(text: String) -> String:
	var plain: String = text.to_lower().replace(" ", "")
	for word: String in banned_words:
		if not word.is_empty() and plain.contains(word.to_lower().replace(" ", "")):
			return word
	return ""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if prefixes.is_empty():
		errors.append("busan names: prefixes must not be empty")
	if branch_places.is_empty():
		errors.append("busan names: branch_places must not be empty")
	for row: String in trades:
		if row.split(FIELD_SEPARATOR).size() != TRADE_FIELDS or row.split(FIELD_SEPARATOR)[1].is_empty():
			errors.append("busan names: trade '%s' must be building_type:trade" % row)
	for row: String in chains:
		if row.split(FIELD_SEPARATOR).size() != CHAIN_FIELDS or row.split(FIELD_SEPARATOR)[1].is_empty():
			errors.append("busan names: chain '%s' must be building_type:name:branch word" % row)
	for word: String in prefixes + branch_places:
		if word.is_empty() or word.contains(FIELD_SEPARATOR):
			errors.append("busan names: a word is empty or holds a separator")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> BusanNameTable:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is BusanNameTable:
		return loaded as BusanNameTable
	GameLogger.warning("config", "busan name table missing; shops get no signs", {"path": path, "operation": "load_settings"})
	return BusanNameTable.new()
