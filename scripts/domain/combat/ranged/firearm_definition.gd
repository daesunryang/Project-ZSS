class_name FirearmDefinition
extends Resource
## Static definition of one firearm model (F-17, docs/09 §14.31). Files live
## in `res://resources/definitions/firearms/*.tres` and are loaded by
## FirearmCatalog. The ids, kinds, ammunition and slots are a contract with
## the art (notes/f17-firearms.md); every number is PROVISIONAL (docs/15 §39)
## and must be balanced by play-testing. Times are real seconds (action time).

enum Kind { PISTOL, REVOLVER, SMG, HUNTING_RIFLE, SNIPER_RIFLE, ASSAULT_RIFLE, PUMP_SHOTGUN, DOUBLE_SHOTGUN }

## Save/network/contract names, indexed by Kind.
const KIND_NAMES: PackedStringArray = ["pistol", "revolver", "smg", "hunting_rifle", "sniper_rifle", "assault_rifle", "pump_shotgun", "double_shotgun"]
## Where an attachment can go (stage 2, F-26). A model lists the ones it has.
const SLOT_MAGAZINE: String = "magazine"
const SLOT_NAMES: PackedStringArray = ["muzzle", "top", "under", SLOT_MAGAZINE, "stock"]
## How the rounds go in: a full magazine, one after the other, or all at once
## (the cylinder of a revolver, the barrels of a double gun).
enum Loading { MAGAZINE, ONE_BY_ONE, TOGETHER }
const FIREARM_ID_PREFIX: String = "gun_"
const AMMO_ID_PREFIX: String = "ammo_"
## User (2026-12-11): "닳음, 발사 300~1000발". One shot = one use.
const MIN_DURABILITY_SHOTS: int = 300
const MAX_DURABILITY_SHOTS: int = 1000
## Protocol limit of pellet rows in one shot event (ClientFirearmState).
const MAX_PELLETS: int = 16
const HALF_TURN_DEG: float = 180.0

## Stable id; also the ItemDefinition id of the gun (`gun_*`).
@export var firearm_id: String = ""
@export var display_name: String = ""
@export var kind: Kind = Kind.PISTOL
## ItemDefinition id of the rounds it fires (`ammo_*`).
@export var ammo_item_id: String = ""
## Damage of one pellet before the random factor.
@export_range(0.001, 100000.0) var base_damage: float = 1.0
## Pellets per shot (shotguns 8, everything else 1). One round is spent.
@export_range(1, 16) var pellets: int = 1
## Real seconds between two shots.
@export_range(0.001, 1000.0) var fire_interval_sec: float = 0.5
## true: holding the trigger keeps firing (the client repeats the request).
@export var automatic: bool = false
## How far a pellet flies, metres (XZ).
@export_range(0.01, 1000.0) var range_m: float = 30.0
## Up to here a hit does all its damage; from there on it falls evenly to
## far_damage_share of it at range_m.
@export_range(0.0, 1000.0) var full_damage_m: float = 0.0
@export_range(0.001, 1.0) var far_damage_share: float = 1.0
## Bodies a pellet goes through before the one that stops it. Each takes force
## off it (FirearmSettings.pierced_damage_share).
@export_range(0, 15) var pierce: int = 0
## Full opening angle a pellet is spread in, degrees, before bloom.
@export_range(0.0, 180.0) var spread_deg: float = 2.0
## Bloom added per shot: the spread of the next shot is spread_deg x (1 + bloom).
@export_range(0.0, 100.0) var recoil: float = 0.0
@export_range(1, 1000) var magazine_size: int = 1
## From the last round fired to the full gun.
@export_range(0.0, 1000.0) var reload_sec: float = 1.0
## Of that, what a gun loaded ONE_BY_ONE needs however many go in: half of it to
## open, half to close.
@export_range(0.0, 1.0) var reload_fixed_share: float = 0.35
## The bolt waits behind and no round lies in the chamber (submachine guns).
@export var open_bolt: bool = false
## Shots the gun lasts when new; at 0 it is broken until it is repaired (F-10). Kept per item as ItemInstance.condition =
## shots left / max (see uses_left), like a melee weapon's hits.
@export_range(1, 100000) var max_durability: int = MIN_DURABILITY_SHOTS
## NoiseService loudness of one shot (FD-9: heard about 60 m away).
@export_range(0.0, 100000.0) var noise_loudness: float = 60.0
## How often it is found; the `firearms_*` loot tables weigh by it.
@export var rarity: MeleeWeaponDefinition.Rarity = MeleeWeaponDefinition.Rarity.COMMON
## Attachment slots this model has (SLOT_NAMES entries, no duplicates).
@export var slots: PackedStringArray = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_valid_definition_id(firearm_id) or not firearm_id.begins_with(FIREARM_ID_PREFIX):
		errors.append("firearm_id '%s' must be a snake_case id starting with %s" % [firearm_id, FIREARM_ID_PREFIX])
	if kind < 0 or kind >= KIND_NAMES.size():
		errors.append("firearm %s has an unknown kind" % firearm_id)
	if not ItemInstance.is_valid_definition_id(ammo_item_id) or not ammo_item_id.begins_with(AMMO_ID_PREFIX):
		errors.append("firearm %s needs an ammo_item_id starting with %s" % [firearm_id, AMMO_ID_PREFIX])
	if not is_finite(base_damage) or base_damage <= 0.0:
		errors.append("firearm %s base_damage must be > 0" % firearm_id)
	if pellets < 1 or pellets > MAX_PELLETS:
		errors.append("firearm %s pellets must be within [1, %d]" % [firearm_id, MAX_PELLETS])
	if not is_finite(fire_interval_sec) or fire_interval_sec <= 0.0:
		errors.append("firearm %s fire_interval_sec must be > 0" % firearm_id)
	if not is_finite(range_m) or range_m <= 0.0:
		errors.append("firearm %s range_m must be > 0" % firearm_id)
	if not is_finite(full_damage_m) or full_damage_m < 0.0 or not is_finite(far_damage_share) or far_damage_share <= 0.0 or far_damage_share > 1.0:
		errors.append("firearm %s needs full_damage_m >= 0 and far_damage_share within ]0, 1]" % firearm_id)
	if pierce < 0 or pellets * (pierce + 1) > MAX_PELLETS:
		errors.append("firearm %s pierce must be >= 0 and pellets x (pierce + 1) <= %d" % [firearm_id, MAX_PELLETS])
	if not is_finite(spread_deg) or spread_deg < 0.0 or spread_deg > HALF_TURN_DEG:
		errors.append("firearm %s spread_deg must be within [0, 180]" % firearm_id)
	if not is_finite(recoil) or recoil < 0.0:
		errors.append("firearm %s recoil must be >= 0" % firearm_id)
	if magazine_size < 1:
		errors.append("firearm %s magazine_size must be >= 1" % firearm_id)
	if not is_finite(reload_sec) or reload_sec < 0.0:
		errors.append("firearm %s reload_sec must be >= 0" % firearm_id)
	if not is_finite(reload_fixed_share) or reload_fixed_share < 0.0 or reload_fixed_share > 1.0:
		errors.append("firearm %s reload_fixed_share must be within [0, 1]" % firearm_id)
	if max_durability < MIN_DURABILITY_SHOTS or max_durability > MAX_DURABILITY_SHOTS:
		errors.append("firearm %s max_durability must be within [%d, %d]" % [firearm_id, MIN_DURABILITY_SHOTS, MAX_DURABILITY_SHOTS])
	if not is_finite(noise_loudness) or noise_loudness < 0.0:
		errors.append("firearm %s noise_loudness must be >= 0" % firearm_id)
	if rarity < 0 or rarity >= MeleeWeaponDefinition.RARITY_NAMES.size():
		errors.append("firearm %s has an unknown rarity" % firearm_id)
	var seen: Dictionary[String, bool] = {}
	for slot: String in slots:
		if not SLOT_NAMES.has(slot) or seen.has(slot):
			errors.append("firearm %s has an unknown or repeated slot '%s'" % [firearm_id, slot])
		seen[slot] = true
	return errors


func loading() -> Loading:
	match kind:
		Kind.REVOLVER, Kind.DOUBLE_SHOTGUN:
			return Loading.TOGETHER
		Kind.PUMP_SHOTGUN:
			return Loading.ONE_BY_ONE
		Kind.HUNTING_RIFLE, Kind.SNIPER_RIFLE:
			return Loading.MAGAZINE if slots.has(SLOT_MAGAZINE) else Loading.ONE_BY_ONE
	return Loading.MAGAZINE


## How many rounds fit while `loaded` are in it: a magazine changed with a round
## left keeps that one in the chamber.
func capacity(loaded: int) -> int:
	return magazine_size + (1 if loaded > 0 and not open_bolt and loading() == Loading.MAGAZINE else 0)


## Share of base_damage a hit does `distance_m` away from the shooter.
func damage_share_at(distance_m: float) -> float:
	if full_damage_m >= range_m:
		return 1.0
	return clampf(remap(distance_m, full_damage_m, range_m, 1.0, far_damage_share), far_damage_share, 1.0)


## Shots left on an item of this gun whose ItemInstance.condition is
## `condition` (1 = new). Rounded, so a condition that lost its last float
## digits in a JSON save gives the same count (the melee rule, F-3).
func uses_left(condition: float) -> int:
	if not is_finite(condition) or max_durability < 1:
		return 0
	return clampi(roundi(clampf(condition, 0.0, 1.0) * max_durability), 0, max_durability)


## ItemInstance.condition of an item of this gun with `uses` shots left.
func condition_for_uses(uses: int) -> float:
	if max_durability < 1:
		return 0.0
	return float(clampi(uses, 0, max_durability)) / float(max_durability)


## Loot weight in a `firearms_*` loot table (the melee rarity weights).
func loot_weight() -> float:
	return MeleeWeaponDefinition.RARITY_LOOT_WEIGHTS[rarity]


func kind_name() -> String:
	return KIND_NAMES[kind]
