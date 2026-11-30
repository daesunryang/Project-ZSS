extends TestCase
## busan-phase0: invented shop names (BusanNames, BusanNameTable; plan §5).
## Behaviour under test:
##   - the shipped table follows the rules: enough words, every row can be
##     read, and NO name it can give (every prefix with every trade, every
##     chain with every branch) holds a banned word (a real chain or
##     company);
##   - a sign is the same for the same world seed and building id and fits
##     the building type (a pharmacy is a pharmacy); a type without trades
##     gets none;
##   - the banned-word check itself finds what it must.

const SEED: int = 20261130
const MIN_PREFIXES: int = 50
const MIN_TRADES: int = 35
const MIN_CHAINS: int = 6
const MAX_CHAINS: int = 10


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _table() -> BusanNameTable:
	return BusanNameTable.load_or_default()


func test_the_shipped_table_follows_the_rules() -> void:
	var table: BusanNameTable = _table()
	assert_eq("\n".join(table.validate()), "", "every row can be read")
	assert_true(table.prefixes.size() >= MIN_PREFIXES, "about sixty prefixes (%d)" % table.prefixes.size())
	assert_true(table.trades.size() >= MIN_TRADES, "about forty trades (%d)" % table.trades.size())
	assert_true(table.chains.size() >= MIN_CHAINS and table.chains.size() <= MAX_CHAINS, "six to eight invented chains (%d)" % table.chains.size())
	assert_true(table.banned_words.size() >= 40, "a list of real chains and companies no name may hold")
	for must_be_banned: String in ["GS25", "세븐일레븐", "이마트", "스타벅스", "롯데", "삼성", "현대", "맥도날드", "BBQ", "교촌", "국민은행", "신한"]:
		assert_true(table.banned_words.has(must_be_banned), "%s is banned" % must_be_banned)
	var twice: Dictionary[String, bool] = {}
	for prefix: String in table.prefixes:
		assert_false(twice.has(prefix), "prefix %s is listed once" % prefix)
		twice[prefix] = true
	# The building types of the generated map that are shops have a trade.
	for building_type: String in ["store", "clinic", "pharmacy", "supermarket", "gas_station"]:
		assert_true(table.trades_of(building_type).size() > 0, "%s has a trade" % building_type)
	assert_eq(table.trades_of("pharmacy"), PackedStringArray(["약국"]), "a pharmacy is a pharmacy")
	assert_true(table.trades_of("clinic").has("의원"))
	assert_true(table.trades_of("gas_station").has("주유소"))
	assert_true(table.trades_of("supermarket").has("마트"))
	assert_eq(table.trades_of("house").size(), 0, "a home has no trade")
	# Every type the settings give a sign has words for it.
	var settings: BusanMapSettings = BusanMapSettings.load_or_default()
	for building_type: String in settings.sign_building_types:
		assert_true(table.trades_of(building_type).size() + table.chains_of(building_type).size() > 0, "sign_building_types: %s has a trade or a chain" % building_type)


func test_no_name_the_table_can_give_holds_a_banned_word() -> void:
	var table: BusanNameTable = _table()
	var names: PackedStringArray = BusanNames.new(table).all_names()
	assert_true(names.size() >= table.prefixes.size() * table.trades.size(), "every prefix with every trade, and the chains (%d names)" % names.size())
	var bad: PackedStringArray = []
	for name: String in names:
		var word: String = table.banned_word_in(name)
		if not word.is_empty():
			bad.append("%s (%s)" % [name, word])
	assert_eq(", ".join(bad), "", "no name holds a real chain's or company's name")
	# The words themselves, too: a prefix or a chain that is a banned word
	# would be found above only together with a trade.
	for word: String in table.prefixes:
		assert_eq(table.banned_word_in(word), "", "prefix %s" % word)
	for row: String in table.chains:
		assert_eq(table.banned_word_in(row.split(BusanNameTable.FIELD_SEPARATOR)[1]), "", "chain %s" % row)
	assert_true(names.has("새벽약국"), "a short name is written without a space")
	assert_true(names.has("파도소리 돼지국밥"), "a long one with a space")
	assert_true(names.has("하루온 편의점 용호점"), "a chain with its branch")
	assert_true(names.has("남녘은행 용호지점"))


func test_the_banned_word_check_finds_what_it_must() -> void:
	var table: BusanNameTable = _table()
	assert_eq(table.banned_word_in("스타벅스 용호점"), "스타벅스")
	assert_eq(table.banned_word_in("새벽 스타 벅스"), "스타벅스", "spaces do not hide a word")
	assert_eq(table.banned_word_in("gs25 용호점"), "GS25", "nor does the case of letters")
	assert_eq(table.banned_word_in("새벽약국"), "")
	var small: BusanNameTable = BusanNameTable.new()
	small.prefixes = PackedStringArray(["삼성"])
	small.trades = PackedStringArray(["store:슈퍼"])
	small.banned_words = PackedStringArray(["삼성"])
	assert_eq(small.banned_word_in(BusanNames.new(small).all_names()[0]), "삼성", "a table with a real name in it is caught")
	var broken: BusanNameTable = BusanNameTable.new()
	broken.trades = PackedStringArray(["store"])
	broken.chains = PackedStringArray(["store:only_two"])
	assert_true(broken.validate().size() >= 3, "empty lists and unreadable rows are errors")


func test_a_sign_is_the_same_every_time_and_fits_the_building() -> void:
	var names: BusanNames = BusanNames.new(_table())
	var first: String = names.sign_of(SEED, "gen_p5_p9_3", "store", 15)
	assert_false(first.is_empty())
	assert_eq(names.sign_of(SEED, "gen_p5_p9_3", "store", 15), first)
	assert_eq(BusanNames.new(_table()).sign_of(SEED, "gen_p5_p9_3", "store", 15), first, "from any object")
	assert_eq(names.sign_of(SEED, "gen_p5_p9_3", "house", 15), "", "a home has no sign")
	assert_eq(names.sign_of(SEED, "gen_p5_p9_3", "", 15), "")
	var differing: int = 0
	var chains: int = 0
	for index: int in range(200):
		var building_id: String = "gen_p5_p9_%d" % index
		var pharmacy: String = names.sign_of(SEED, building_id, "pharmacy", 15)
		assert_true(pharmacy.ends_with("약국"), "a pharmacy's sign ends with its trade: %s" % pharmacy)
		assert_true(names.sign_of(SEED, building_id, "gas_station", 0).ends_with("주유소"))
		if names.sign_of(SEED + 1, building_id, "store", 15) != names.sign_of(SEED, building_id, "store", 15):
			differing += 1
		if names.sign_of(SEED, building_id, "store", 100).ends_with("점"):
			chains += 1
		assert_false(names.sign_of(SEED, building_id, "store", 0).ends_with("지점"), "without chains no branch of the invented bank")
	assert_true(differing > 150, "another world seed, other names (%d of 200)" % differing)
	assert_eq(chains, 200, "with chain_sign_percent 100 every store is a branch of a chain")
	assert_eq(BusanNames.new(null).sign_of(SEED, "gen_p5_p9_3", "store", 15), "", "without a table there are no signs")
