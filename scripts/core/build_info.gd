class_name BuildInfo
extends RefCounted
## Static build/version information for logs, UI and diagnostics.
##
## The game version is read from ProjectSettings `application/config/version`
## so there is exactly one place to bump it.
## PROTOCOL_VERSION is the network protocol revision checked in the join
## handshake. PROVISIONAL (docs/15 P1-3): clients must match it exactly; the
## game version is only logged. Save schema versions live with each saved
## document type (ItemInstance/PlayerState/ServerWorld SCHEMA_VERSION).

## Engine version this project is pinned to (docs/00 ADR-001).
const REQUIRED_ENGINE_MAJOR: int = 4
const REQUIRED_ENGINE_MINOR: int = 7
const REQUIRED_ENGINE_PATCH: int = 2
const REQUIRED_ENGINE_STATUS: String = "stable"
## Network protocol revision. Bump on any RPC signature/semantics change.
## 2: Phase 2 P2-0 (third ENet channel, join snapshot "modules").
## 3: Phase 2 N1 (ZombieNet, SurvivalNet, CombatNet modules: zombie
##    snapshots/events, survival replication, melee attack intent).
## 4: P2-T2 (InventoryNet module: drop intent and its result, world items
##    added, owner inventory items removed/changed).
## 5: P2-T3..T5 (InventoryNet: consume intent and its result; P2-T4: the
##    SurvivalNet owner snapshot / join fragment carry "character_generation",
##    format 2; the pickup result may say "player_dead").
## 6: P2-T6..T8, bumped once for the three tickets. P2-T8 changes the wire:
##    SurvivalNet gets the rest intent and its result (_rpc_request_rest,
##    _rpc_rest_result), the owner snapshot and every status row / join
##    fragment row carry "resting" (format 3), there are public and owner
##    events "player_rest_started" / "player_rest_ended", and pickup, drop,
##    consume and melee results may say "player_resting". P2-T6 / P2-T7 only
##    add result reasons to the consume intent ("not_bleeding",
##    "not_infected", "too_late"); its messages are unchanged.
## 7: P2-T9 (character name and appearance). New module CharacterNet: the
##    creation intent and its result (_rpc_request_create_character,
##    _rpc_create_result), character rows (_rpc_character_rows), the owner's
##    creation state (_rpc_creation_state) and a join fragment. A joined peer
##    may now be without a character: it is in nobody's snapshot, gets a
##    SurvivalNet join fragment without "self", and other peers get
##    _rpc_player_joined for it only when its first character exists. Where
##    creation is required a dead character no longer respawns by itself.
## 8: P2-T10..T12, bumped once for the three tickets. P2-T10 (sleep tuning):
##    the owner event "player_rest_ended" may carry the causes "low_health",
##    "thirst", "hunger" and "infection" (a client of protocol 7 drops such an
##    event), and the rest result may say "cannot_rest_<danger>". No RPC or
##    message format changed in P2-T10. P2-T11 (prone and stealth): new
##    module PostureNet with the wanted-posture intent and its result
##    (_rpc_request_posture, _rpc_posture_result), posture rows to every
##    peer (_rpc_posture_rows) and a join fragment; the melee result may say
##    "player_prone". The rest RPCs of SurvivalNet are unchanged. P2-T12
##    (treating other players): InventoryNet gets the use-on-a-player intent
##    and its result (_rpc_request_use_on, _rpc_use_on_result) and treatment
##    notices to the target and to bystanders (_rpc_treatment_notice). The
##    consume intent is unchanged.
## 9: P2-T14 (handing an item over to another player). InventoryNet gets the
##    hand-over intent and its result (_rpc_request_hand_over,
##    _rpc_hand_over_result) and hand-over notices to the receiver and to
##    bystanders (_rpc_hand_over_notice). The receiver's new or grown stacks
##    arrive through the existing owner-only _rpc_inventory_item_changed. No
##    existing RPC or message format changed.
## 10: P2-T15 (items travel over the ground, docs/00 ADR-021). The three
##    hand-over RPCs of protocol 9 are gone. The drop intent carries a
##    quantity: _rpc_request_drop(request_id, item_instance_id, quantity),
##    0 = the whole stack; a part of a stack reaches the owner as
##    _rpc_inventory_item_changed and everybody as _rpc_world_items_added. A
##    pickup may merge into carried stacks: the owner then gets
##    _rpc_inventory_item_changed for the stacks that grew and
##    _rpc_inventory_item only if the picked-up item still exists.
## 11: P2-T16 (trades between two players, docs/00 ADR-022). New module
##    TradeNet: five intents (_rpc_request_trade, _rpc_request_trade_accept,
##    _rpc_request_trade_cancel, _rpc_request_trade_offer,
##    _rpc_request_trade_confirm) with one result (_rpc_trade_result),
##    session states to the two parties (_rpc_trade_state) and a notice of a
##    completed trade to everybody else (_rpc_trade_notice). The join
##    snapshot has an empty "TradeNet" fragment. No existing RPC or message
##    format changed; both sides of a completed trade get their inventory
##    change through the existing owner-only InventoryNet messages.
## 12: P3-4a (grid structures, docs/00 ADR-024, docs/09 §15.4). New module
##    StructureNet: three intents (_rpc_request_place, _rpc_request_demolish,
##    _rpc_request_door) with one result (_rpc_structure_result), and
##    structures to everybody (_rpc_structure_rows for added or changed
##    structures, _rpc_structures_removed). The join snapshot has a
##    "StructureNet" fragment with every structure the server has in memory.
##    No existing RPC or message format changed.
## 13: P3-2 (replication scope by world cell, docs/09 §15.2). A client is told
##    only about the world items and zombies of the cells around its player.
##    New: InventoryNet._rpc_world_items_removed(item_instance_ids) (the
##    items of a cell the client is no longer told about, one message for
##    many); the zombie wire events "zombie_entered" and "zombie_left"; the
##    join fragments "WorldCellNet" (the map layout: cell size and bounds)
##    and "InterestNet" (empty). Changed meaning: the join snapshot's
##    "world_items" and the ZombieNet join fragment hold the joining peer's
##    cells only; zombie event sequence numbers count per client (the
##    ZombieNet join fragment starts each client at 0); combat event
##    sequences may have holes; a refused pickup reports an unknown id as
##    "item_not_in_world". No existing RPC signature changed.
## 14: P3-5 (blueprints, materials, work; docs/00 ADR-025, docs/09 §15.5).
##    StructureNet: three new intents (_rpc_request_deliver,
##    _rpc_request_work, _rpc_request_cancel), answered with the existing
##    _rpc_structure_result, and who is working to the clients
##    (_rpc_work_changed). Changed format: a structure row of
##    _rpc_structure_rows has 11 values (progress, delivered and required
##    materials were added), and the "StructureNet" join fragment is schema 2
##    with a "workers" list. The owner of an inventory that materials left
##    gets the existing owner-only InventoryNet messages.
## 15: P3-3 (containers, docs/00 ADR-026, docs/09 §15.3). New module
##    ContainerNet: four intents (_rpc_request_container_open,
##    _rpc_request_container_close, _rpc_request_container_take,
##    _rpc_request_container_put) with one result (_rpc_container_result),
##    containers to the peers that are told about their cell
##    (_rpc_container_rows, _rpc_containers_removed), the session of the
##    player that opened one (_rpc_container_session) and the changes of its
##    content to whoever has it open (_rpc_container_items). The join
##    snapshot has a "ContainerNet" fragment with the containers of the
##    joining peer's cells. No existing RPC or message format changed; what a
##    player takes out or puts in reaches it through the existing owner-only
##    InventoryNet messages.
## 16: P4-7 (NPC public replication, docs/09 §17.5). New module NpcNet:
##    interest-scoped join rows, reliable npc_entered / npc_left /
##    npc_action_changed events on channel 0, and 5 Hz position snapshots
##    on channel 2. No client-to-server RPC. Public rows contain only id,
##    name, appearance, position, yaw, observable action label and posture.
## 17: P4-8 (NPC AI debug overlay, docs/09 §17.9). New module NpcDebugNet:
##    authorized development subscriptions and private 2 Hz snapshots on
##    reliable channel 0. Dedicated-server defaults remain disabled.
## 18: 2026-11-20 walk/run split. The movement intent adds a server-validated
##    `sprinting: bool`; clients still send direction/yaw only as intent and
##    never choose their speed or stamina result.
## 19: F-9 player skill levels. New module SkillNet: the owner's skill rows
##    in the join snapshot ("SkillNet" fragment) and _rpc_skill_snapshot to
##    the owner on change. No client -> server RPC; no existing message
##    changed (structure costs may now be lower than the definition's).
## 20: F-25 NPC health (docs/09 §17.12). The public NPC row has an eighth
##    field, the condition index (ok / hurt / dead), and NpcNet has the new
##    event npc_condition_changed. `target_id` of zombie and combat events
##    can now be an NPC id; a hit on an NPC goes to the attacker and to the
##    peers that know that NPC. The use-on request accepts an NPC id as its
##    target (a bandage or a cure). No new RPC.
## 21: F-31 NPCs notice players and talk (docs/09 §17.16). The public NPC
##    row has a ninth field, the reaction index (none / wary / hide / greet
##    / afraid / talk), and NpcNet has the new event npc_reaction_changed.
##    New module NpcDialogueNet: three intents (_rpc_request_talk,
##    _rpc_request_choose, _rpc_request_end) with one result
##    (_rpc_dialogue_result, which carries the conversation view) and
##    _rpc_dialogue_ended for a conversation the server ended, all to the
##    talker only. The join snapshot has an empty "NpcDialogueNet" fragment.
##    A gift or a swap in a conversation reaches the talker through the
##    existing owner-only InventoryNet messages.
## 22: F-34: join fragment TerrainNet (world seed for client-side terrain).
##    New module TerrainNet without any RPC: its join fragment is the world
##    seed as text, the generator version, the legacy cells, the size of
##    the play area and of a building tile and the generator's layout
##    fingerprint ({} on a server without a generated map). No existing
##    message changed.
## 23: F-32 NPC companion and hostile stance rows and swing events.
## 24: F-35 generator version 3 (a wider world, districts, homes of many
##    kinds). The TerrainNet join fragment got "legacy_cells_2": the cells
##    that keep the plan of generator version 2. A client of protocol 23
##    would work out another map.
## 25: one skill list for players and NPCs (notes/skills-traits.md). The
##    SkillNet snapshot carries the ids of SkillCatalog ("building" became
##    "construction") and only the skills that have experience.
## 26: busan-phase0 (the real Busan map). The TerrainNet join fragment got
##    "map_id" ("procedural" or "busan_namgu") and "regions" ([[region id,
##    content version, sha256], ...], empty for a procedural world): a
##    client works a Busan world out from its own region packs and only
##    when every listed pack is the same file. A client of protocol 25
##    would refuse the fragment.
## 27: F-2 zombie kinds. The zombie row got a 6th value, the kind
##    ("normal", "runner"), and zombie_spawned / zombie_entered a "type"
##    field. A client of protocol 26 would refuse every zombie row.
## 28: F-17 firearms. New module FirearmNet: two intents (_rpc_request_fire,
##    _rpc_request_reload), their results to the requester and
##    _rpc_firearm_events (shots with their pellets, reloads). The join
##    snapshot has a "FirearmNet" fragment (the newest event sequence). An
##    inventory item may carry "loaded_rounds".
## 29: CharacterNet and NpcNet share six new appearance slots and revised hair style ids, zombie look on entered/spawned/join.
## 30: C plan 3C. _rpc_request_create_character got a 5th argument, the
##    optional detailed look (null or a SurvivorLook document), and a
##    character row may carry "look" (the checked SurvivorLook document).
##    A client of protocol 29 would send 4 arguments and refuse such rows.
## 31: C plan 3E-2. CharacterNet got the wardrobe intent
##    (_rpc_request_wardrobe / _rpc_wardrobe_result); a row's "look" is the
##    look to show (starting look plus what is worn) and the owner's own row
##    may carry "worn" {slot: item_instance_id}, which a protocol 30 client
##    refuses.
## 32: C plan step 4. The wardrobe intent also takes "trim" and "wash"
##    (target ""), and a row with a look may carry "grooming" (visible
##    SurvivorGrooming steps), which a protocol 31 client refuses.
## 33: C plan step 5. A zombie look on spawned/entered/join may carry
##    "detail" (the complete SurvivorLook document of the dead survivor)
##    and "wear" (its visible SurvivorGrooming steps), which a protocol 32
##    client refuses.
## 34: C plan step 5b. SurvivalNet status rows carry "body_risen" and the
##    owner and public events include "player_body_rose" (the dead body got
##    up as its zombie), which a protocol 33 client refuses.
## 35: corpse-loot. A container row has a seventh field, the public body
##    ({} for an ordinary container; kind, owner_id, yaw and for a player
##    body its look, wear and appearance), and the container join fragment
##    is schema 2, which a protocol 34 client refuses.
## 36: zombie-rise. A zombie row may carry the state 7 ("rising"),
##    zombie_spawned and zombie_entered of such a zombie "rise_elapsed", and
##    the zombie join fragment "rising" {zombie_id: seconds}, which a
##    protocol 35 client refuses.
## 37: campfire. A structure row may name the piece "campfire", which a
##    protocol 36 client does not know and drops.
## 38: campfire-cook. A structure row has a twelfth value, the units of fuel
##    that still burn, and the structure join fragment is schema 3, which a
##    protocol 37 client refuses.
## 39: cook-food-kind. _rpc_work_changed has a fifth value and a worker of
##    the structure join fragment (schema 4) a third, the food a cook has
##    over the fire, which a protocol 38 client refuses.
## 40: grenade. New module GrenadeNet: the throw intent (_rpc_request_throw),
##    its result to the requester and _rpc_grenade_event (thrown, exploded).
## 41: gun-reload. FirearmNet: the fit and aim intents (_rpc_request_fit,
##    _rpc_request_aim), _rpc_fit_result and five more firearm events; an
##    inventory item and a firearm event may carry "attachments".
## 42: crafting. New module CraftingNet: the intents to make something and to
##    stop (_rpc_request_start, _rpc_request_stop), their result to the
##    requester and who is making what (_rpc_rows, join fragment).
## 43: cookware. Six more items and three more recipes, and fried rice needs a
##    pan: a protocol 42 client would show other needs than the server has.
## 44: repair. _rpc_request_start of CraftingNet has a third value, the item
##    that is to be repaired; the condition of a broken melee weapon is 0 and
##    it stays in the inventory.
## 45: gun-repair. A broken gun stays in the inventory too, with condition 0: a
##    protocol 44 client would aim it.
## 46: gun crafting. Three more items and 43 more recipes; _rpc_request_start of
##    CraftingNet may name a gun that is to be taken apart.
## 47: workbench. A structure row may name the piece "workbench", a tile may
##    hold a floor and furniture on it, guns are made at a workbench only, and
##    a row of CraftingNet has "place_id" instead of "fire_id".
## 48: window, fence, gate and bed. A structure row may name "window_wall",
##    "fence", "fence_gate" and "bed"; a bed takes two tiles, and who sleeps in
##    one is moved onto it.
## 49: zombies break pieces down. New zombie event "zombie_hit_structure"; a
##    "damaged" piece can be worked on (repair), and a door of the map can go.
## 50: barricade. A structure row may name "barricade".
## 51: gardens. A structure row may name "garden_bed" or "rain_barrel" and then
##    has three values more; new intent _rpc_request_tend of StructureNet, and
##    a row of CraftingNet may say "plant" or "harvest".
## 52: eight more crops, flour and bread (the messages are the same). An older
##    client knows neither the items nor the recipes nor what grows there.
## 53: box lock. A container row has two values more (who built it, locked), the
##    "ContainerNet" join fragment is schema 3; new intent
##    _rpc_request_container_lock.
const PROTOCOL_VERSION: int = 53

const _VERSION_SETTING: String = "application/config/version"
const _NAME_SETTING: String = "application/config/name"
const _UNKNOWN_VERSION: String = "0.0.0"


## Game version string, e.g. "0.0.1".
static func game_version() -> String:
	return str(ProjectSettings.get_setting(_VERSION_SETTING, _UNKNOWN_VERSION))


## Game display name.
static func game_name() -> String:
	return str(ProjectSettings.get_setting(_NAME_SETTING, "LAST HAVEN"))


## Running engine version as "major.minor.patch.status".
static func engine_version_string() -> String:
	var info: Dictionary = Engine.get_version_info()
	return "%d.%d.%d.%s" % [int(info["major"]), int(info["minor"]), int(info["patch"]), str(info["status"])]


## True when the running engine matches the pinned version exactly.
static func is_supported_engine(info: Dictionary = Engine.get_version_info()) -> bool:
	return (
		int(info.get("major", -1)) == REQUIRED_ENGINE_MAJOR
		and int(info.get("minor", -1)) == REQUIRED_ENGINE_MINOR
		and int(info.get("patch", -1)) == REQUIRED_ENGINE_PATCH
		and str(info.get("status", "")) == REQUIRED_ENGINE_STATUS
	)


## True when `version` is a "MAJOR.MINOR.PATCH" string of non-negative integers.
static func is_valid_semver(version: String) -> bool:
	var parts: PackedStringArray = version.split(".")
	if parts.size() != 3:
		return false
	for part: String in parts:
		if part.is_empty() or not part.is_valid_int() or int(part) < 0:
			return false
	return true


## One-line summary used in startup logs.
static func summary() -> String:
	return "%s v%s (engine %s, debug=%s)" % [
		game_name(), game_version(), engine_version_string(), str(OS.is_debug_build())
	]
