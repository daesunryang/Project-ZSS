class_name TraitSettings
extends Resource
## Rules of choosing traits at character creation (notes/skills-traits.md
## §5). Defaults in `res://data/tuning/trait_settings.tres`. Both values
## are PROVISIONAL (docs/15 §34.3, TR-001 and TR-002).

const DEFAULT_PATH: String = "res://data/tuning/trait_settings.tres"
## Protocol limit: no request, row or save carries more trait ids than this,
## whatever max_traits says.
const HARD_MAX_TRAITS: int = 32

## Points a new character has before it chooses. The rule the user set is
## "the total must not be below 0" with nothing to start from, so 0.
@export_range(0, 100) var start_points: int = 0
## Most traits one character may have.
@export_range(0, 32) var max_traits: int = 12


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if start_points < 0:
		errors.append("trait start_points must be >= 0")
	if max_traits < 0 or max_traits > HARD_MAX_TRAITS:
		errors.append("trait max_traits must be within 0..%d" % HARD_MAX_TRAITS)
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> TraitSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is TraitSettings:
		return loaded as TraitSettings
	GameLogger.warning("config", "trait settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return TraitSettings.new()
