extends SceneTree
## C plan 3E-2 capture helper (headless, not used by the game or the tests):
## writes a server save in which one player already has a character with a
## detailed look and carries a few clothing items, so that the real server
## and the real game window (tests/capture_wardrobe_ingame.gd) can show the
## wardrobe keys without walking to a house first. It goes through the
## server's own rules (join, create_character, try_pickup) and the normal
## save. Nothing here is a game rule.
##   ZSS_SEED_SAVE_ROOT  the server's --save-root (user://...)
##   ZSS_SEED_PLAYER_KEY the window's --player-key
## Prints "[wardrobe-seed] RESULT ok=true player=<id> items=<ids>".

const VALUES: Dictionary = {"hair": "long", "outer": "none", "top": "hoodie", "hat": "trail", "height": 0.3}
const ITEMS: Array[String] = ["wear_cap", "wear_sunglasses", "wear_jacket", "wear_tee", "dev_water_bottle"]


func _initialize() -> void:
	var save_root: String = OS.get_environment("ZSS_SEED_SAVE_ROOT")
	var player_key: String = OS.get_environment("ZSS_SEED_PLAYER_KEY")
	if save_root.is_empty() or player_key.is_empty():
		push_error("[wardrobe-seed] set ZSS_SEED_SAVE_ROOT and ZSS_SEED_PLAYER_KEY")
		quit(2)
		return
	var settings: AppSettings = AppSettings.load_or_default()
	var composition: CompositionConfig = CompositionConfig.from_defaults()
	# As GameBootstrap does for a dedicated server: players create characters.
	composition.require_character_creation = composition.character.server_requires_character_creation
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(save_root, settings.save_backup_keep), composition)
	var world: ServerWorld = persistence.load_or_create(settings.default_world_id)
	if world == null:
		push_error("[wardrobe-seed] the world could not be created")
		quit(3)
		return
	var look: ActionResult = SurvivorLook.from_values("female", VALUES)
	if not look.ok:
		push_error("[wardrobe-seed] look: " + look.reason)
		quit(4)
		return
	var player: PlayerState = world.join(player_key)
	var created: ActionResult = world.create_character(player.player_id, "이지수", {"sex": "female"}, [], look.event["look"])
	if not created.ok:
		push_error("[wardrobe-seed] create_character: " + created.reason)
		quit(4)
		return
	var ids: PackedStringArray = []
	for definition_id: String in ITEMS:
		var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(player.position), player.position)
		var picked: ActionResult = world.try_pickup(player.player_id, item_id)
		if not picked.ok:
			push_error("[wardrobe-seed] pickup %s: %s" % [definition_id, picked.reason])
			quit(5)
			return
		ids.append(item_id)
	world.leave(player.player_id)
	var saved: Error = persistence.save_now_and_wait(world)
	print("[wardrobe-seed] RESULT ok=%s player=%s items=%s" % [saved == OK, player.player_id, ",".join(ids)])
	quit(0 if saved == OK else 6)
