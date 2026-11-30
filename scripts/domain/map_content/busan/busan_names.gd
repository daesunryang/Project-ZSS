class_name BusanNames
extends RefCounted
## Invented shop names for the real Busan map (busan-phase0, plan §5).
## Pure: the table, the world seed and a building's id and type give the
## same name every time, on the server and on every client.
##
## A shop is either a private one, "[prefix] [trade]" with a trade that
## fits its building type ("새벽약국"), or (BusanMapSettings
## .chain_sign_percent of them, when its type has a chain) a branch of an
## invented chain ("하루온 편의점 용호점"). A building type without trades
## and chains gets no sign ("").

## Hex digits of a hash used as a seed: 60 bits, always a positive int.
const SEED_HEX_DIGITS: int = 15
const PERCENT_MAX: int = 100
## A private name is written without a space up to this many letters.
const JOINED_MAX_LETTERS: int = 5

var _table: BusanNameTable


func _init(table: BusanNameTable) -> void:
	_table = table if table != null else BusanNameTable.new()


func table() -> BusanNameTable:
	return _table


## The sign of a building ("" = none).
func sign_of(world_seed: int, building_id: String, building_type: String, chain_percent: int) -> String:
	var trades: PackedStringArray = _table.trades_of(building_type)
	var chains: Array[PackedStringArray] = _table.chains_of(building_type)
	var has_private: bool = not trades.is_empty() and not _table.prefixes.is_empty()
	var has_chain: bool = not chains.is_empty() and not _table.branch_places.is_empty()
	if not has_private and not has_chain:
		return ""
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ("busan|sign|%d|%s" % [world_seed, building_id]).sha256_text().substr(0, SEED_HEX_DIGITS).hex_to_int()
	var roll: int = rng.randi_range(1, PERCENT_MAX)
	if has_chain and (roll <= chain_percent or not has_private):
		var chain: PackedStringArray = chains[rng.randi_range(0, chains.size() - 1)]
		return chain_name(chain[0], _table.branch_places[rng.randi_range(0, _table.branch_places.size() - 1)], chain[1])
	return private_name(_table.prefixes[rng.randi_range(0, _table.prefixes.size() - 1)], trades[rng.randi_range(0, trades.size() - 1)])


## "[prefix][trade]", with a space between them when the name is long.
static func private_name(prefix: String, trade: String) -> String:
	return prefix + trade if prefix.length() + trade.length() <= JOINED_MAX_LETTERS else "%s %s" % [prefix, trade]


## "[chain] [place][branch word]".
static func chain_name(chain: String, place: String, branch_word: String) -> String:
	return "%s %s%s" % [chain, place, branch_word]


## Every name the table can give (tests: none holds a banned word).
func all_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for building_type: String in _table.building_types():
		for trade: String in _table.trades_of(building_type):
			for prefix: String in _table.prefixes:
				names.append(private_name(prefix, trade))
		for chain: PackedStringArray in _table.chains_of(building_type):
			for place: String in _table.branch_places:
				names.append(chain_name(chain[0], place, chain[1]))
	return names
