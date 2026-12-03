class_name BusanBuildingAccess
extends RefCounted
## How far people get into one building of the real Busan map (busan-phase0,
## docs/15 §35 BSN-11, BSN-15..19). User, 2026-11-30: "아파트 같은 경우는
## 2,3,4 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나
## 아니면 입구부터 막혀있는 식으로 조절해".
##
## The rule, decided per building from what its pack says (its rectangle
## and storeys) and the numbers of BusanMapSettings, never from the world
## seed and never from another building or region: the same building gets
## the same answer in every world, on the server and on every client, and
## adding a region changes no answer.
##   - A real building of `tall_building_levels_from` storeys or more is
##     tall. Buildings generated on lots and lower real buildings are open:
##     every storey they show counts as open.
##   - `entrance_blocked_per_10000` of the tall buildings are closed at the
##     entrance: every outer door is a blocked door, nothing can be walked
##     into and nothing is kept inside (no containers, no rooms).
##   - Every other tall building is open up to `open_levels` storeys (drawn
##     from tall_open_levels_min..max, never more than it has); above that
##     its stairs are blocked by a pile of furniture.
##
## What the engine builds of it today: ONE storey (docs F-11, several
## storeys, is not built: the building grid, movement, paths, the network
## rows and the saves are flat). So `built_levels` is 1 for a building that
## can be entered and 0 for a closed one, whatever `open_levels` says, and
## the pile stands on the ground floor: one tile by an outer wall (the
## "stair tile") is closed off from the rooms by pile pieces. `open_levels`
## is kept so that the storeys can be opened when F-11 is there.

const NO_TILE: Vector2i = Vector2i(2147483647, 2147483647)
## The storeys the engine builds of a building that can be entered.
const BUILT_LEVELS: int = 1
const PER_10000: int = 10000
## Hex digits of one draw, and which draw is which (BusanBuildingAccess.draw).
const DRAW_HEX_DIGITS: int = 8
const DRAW_ENTRANCE: int = 0
const DRAW_OPEN_LEVELS: int = 1
const DRAW_STAIR_TILE: int = 2

## Storeys the building shows (the pack's number, or the drawn number of a
## building generated on a lot).
var shown_levels: int = 1
## True for a real building of tall_building_levels_from storeys or more.
var tall: bool = false
## True when every outer door is blocked: nobody gets in.
var entrance_blocked: bool = false
## Storeys the rule leaves open (0 = closed at the entrance).
var open_levels: int = 1
## Storeys the server builds and people walk in: 0 or BUILT_LEVELS.
var built_levels: int = BUILT_LEVELS
## True when the storeys above `open_levels` are closed off by a pile.
var stairs_blocked: bool = false
## Tile of the world where the blocked stairs stand, NO_TILE for none (also
## when no tile of the building could be closed off).
var stair_tile: Vector2i = NO_TILE
## The pile: edge pieces ({definition_id, tile, rotation}, MapBuildingPlan
## keys) between the stair tile and the rooms. The same objects as
## ProceduralBuilding.blocking_pieces.
var pile_pieces: Array[Dictionary] = []


## True when the building has a stair tile closed off by a pile.
func has_stair_pile() -> bool:
	return stair_tile != NO_TILE


## Storeys people can walk in today: `built_levels`.
func enterable_levels() -> int:
	return built_levels


## One of the numbers a building's answers are drawn from: 32 bits of the
## SHA-256 of its rectangle (tiles of the world), `which` = DRAW_*. Whole
## numbers and a fixed text only, so every machine draws the same.
static func draw(rect: Rect2i, which: int) -> int:
	var digest: String = ("busan|access|%d|%d|%d|%d" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]).sha256_text()
	return digest.substr(which * DRAW_HEX_DIGITS, DRAW_HEX_DIGITS).hex_to_int()


## The rule for a real building with this rectangle and these storeys
## (without the stair tile: that needs the rooms, BusanMapGenerator).
static func decide(rect: Rect2i, levels: int, settings: BusanMapSettings) -> BusanBuildingAccess:
	var access: BusanBuildingAccess = BusanBuildingAccess.new()
	access.shown_levels = maxi(levels, 1)
	access.open_levels = access.shown_levels
	access.tall = access.shown_levels >= settings.tall_building_levels_from
	if not access.tall:
		return access
	if draw(rect, DRAW_ENTRANCE) % PER_10000 < settings.entrance_blocked_per_10000:
		access.entrance_blocked = true
		access.open_levels = 0
		access.built_levels = 0
		return access
	var span: int = settings.tall_open_levels_max - settings.tall_open_levels_min + 1
	access.open_levels = mini(access.shown_levels, settings.tall_open_levels_min + draw(rect, DRAW_OPEN_LEVELS) % maxi(span, 1))
	access.stairs_blocked = access.shown_levels > access.open_levels
	return access


## The answer for a building the rule does not touch (generated on a lot).
static func open_building(levels: int) -> BusanBuildingAccess:
	var access: BusanBuildingAccess = BusanBuildingAccess.new()
	access.shown_levels = maxi(levels, 1)
	access.open_levels = access.shown_levels
	return access
