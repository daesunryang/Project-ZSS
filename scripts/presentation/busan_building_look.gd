class_name BusanBuildingLook
extends RefCounted
## How a building of the real Busan map looks in the photo-textured set
## (branch art-real-busan, notes/art-real-busan.md). Presentation only:
## nothing here is known to the server, and nothing depends on the world
## seed. A building's look follows from its type, its id and the cell its
## lowest tile lies in, so every client draws the same street.
##
## Korean streets, not American ones: detached houses and villas are red
## brick, small exterior tiles or dryvit with a flat roof and a parapet;
## apartments are painted concrete panels; shops are tiled. A block (cell)
## uses few of these so that its cladding pieces stay few draw calls.

## What the windows of the storeys above the first are like.
enum Style { HOME = 0, APARTMENT = 1, SHOP = 2 }

const FACADE_VILLA: String = "villa"
const FACADE_APARTMENT: String = "apartment"
## Variants of the brick cladding (RealPilotEnv.VARIANTS) and the layer each shows.
const BRICK_VARIANTS: Dictionary[String, String] = {
	"": "brick", "~red": "brick_red", "~tile": "ext_tile_s", "~brown": "tile_brown",
	"~stripe": "tile_stripe", "~olive": "tile_olive", "~stucco": "dryvit",
}
const PANEL_VARIANTS: Dictionary[String, String] = {"": "panel", "~dryvit": "dryvit", "~conc": "conc_wall"}
const HOME_POOL: PackedStringArray = ["~red", "~stucco", "", "~tile", "~red", "~brown"]
const VILLA_POOL: PackedStringArray = ["~red", "~tile", "~brown", "", "~stucco", "~olive"]
const SHOP_POOL: PackedStringArray = ["~tile", "~brown", "~stucco", "~olive", "~tile"]
const APARTMENT_POOL: PackedStringArray = ["", "~dryvit", "~conc"]
const HOME_TYPES: PackedStringArray = ["house", "cabin", "trailer"]
const SHOP_TYPES: PackedStringArray = ["store", "supermarket", "pharmacy", "clinic", "hospital", "gun_store", "gas_station", "police_station", "fire_station", "school"]
const PLAIN_WALL_KEY: String = "plaster"
const CELL_HASH_X: int = 73856093
## Buildings whose first tile lies in the same square of this many tiles are one block.
const BLOCK_TILES: int = 50
const CELL_HASH_Z: int = 19349663

## Cladding of the first storey: BuildingDecorLayout profile ("villa",
## "apartment"), "" = as on the generated map.
var facade_profile: String = ""
## Variant of that cladding ("~red"), "" = the plain piece.
var variant: String = ""
## Roof profile for BuildingDecorLayout.roofs_for, "" = as on the generated map.
var roof_profile: String = ""
## The texture layer of the walls of the storeys above the first.
var wall_key: String = PLAIN_WALL_KEY
var style: int = Style.HOME


## The look of a building of type `building_type` with id `building_id`
## whose lowest tile lies in `cell`.
static func of(building_type: String, building_id: String, cell: Vector2i) -> BusanBuildingLook:
	var look: BusanBuildingLook = BusanBuildingLook.new()
	var block: int = absi(cell.x * CELL_HASH_X ^ cell.y * CELL_HASH_Z)
	# A block has two neighbouring entries of a pool; a building takes one.
	var pick: int = block + (posmod(building_id.hash() >> 9, 2))
	if building_type == "apartment":
		look.facade_profile = FACADE_APARTMENT
		look.roof_profile = FACADE_APARTMENT
		look.variant = APARTMENT_POOL[pick % APARTMENT_POOL.size()]
		look.wall_key = PANEL_VARIANTS[look.variant]
		look.style = Style.APARTMENT
		return look
	var pool: PackedStringArray = []
	if building_type == "villa":
		pool = VILLA_POOL
	elif HOME_TYPES.has(building_type):
		pool = HOME_POOL
	elif SHOP_TYPES.has(building_type):
		pool = SHOP_POOL
		look.style = Style.SHOP
	if pool.is_empty():
		# Churches, warehouses, workshops, sheds: as on the generated map.
		return look
	look.facade_profile = FACADE_VILLA
	look.roof_profile = FACADE_VILLA
	look.variant = pool[pick % pool.size()]
	look.wall_key = BRICK_VARIANTS[look.variant]
	return look


## The block a building belongs to (for `of`): from its first tile, so that
## everything that draws the building agrees.
static func block_of(origin_tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(origin_tile.x) / float(BLOCK_TILES)), floori(float(origin_tile.y) / float(BLOCK_TILES)))


## Every cladding variant a Busan building can have, by cladding piece.
static func facade_variants() -> Dictionary[String, PackedStringArray]:
	var brick: PackedStringArray = []
	for variant_name: String in BRICK_VARIANTS:
		if not variant_name.is_empty():
			brick.append(variant_name)
	var panel: PackedStringArray = []
	for variant_name: String in PANEL_VARIANTS:
		if not variant_name.is_empty():
			panel.append(variant_name)
	return {"villa_brick": brick, "apartment_panel": panel}
