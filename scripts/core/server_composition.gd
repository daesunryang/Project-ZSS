class_name ServerComposition
extends RefCounted
## The single place where server systems and network modules are assembled
## (docs/09 §14.5). GameBootstrap, WorldPersistence and NetTestCluster all go
## through here, so production and tests run the same composition.
##
## Ownership (Phase 2 plan): each feature bundle adds only its own lines in
## create_world() / install_net_modules(); bundles merge in the agreed order.


## Builds an empty ServerWorld with its clock and all registered systems.
## Returns null (and logs) if a system cannot be registered.
static func create_world(world_id: String, config: CompositionConfig) -> ServerWorld:
	var world: ServerWorld = ServerWorld.new(world_id, config.gameplay, config.catalog)
	world.clock = config.clock.create_clock()
	# P2-T9 (docs/09 §14.24): name rules, appearance data and whether players
	# create their characters themselves (false unless the caller says so).
	world.character_rules = CharacterRules.new(config.character, config.appearance, config.trait_rules())
	world.require_character_creation = config.require_character_creation
	# --- systems (registration order = step order = save order) ---
	# P3-1 (docs/09 §15.1): world cells. The grid is set before anything is
	# placed in the world; the cell service is registered first, so every
	# other system sees this tick's active cells and a player entering the
	# world has its cells loaded before the other systems hear of it.
	world.cell_grid = WorldCellGrid.new(config.world_cells)
	if world.register_system(WorldCellService.new(config.world_cells)) != OK:
		return null
	# Phase 2-B: survival (B1). Registered before the systems that use it.
	var survival: SurvivalService = SurvivalService.new(config.survival, world.ids, world.clock)
	if world.register_system(survival) != OK:
		return null
	# P2-T11: posture (standing / prone / asleep), movement and visibility.
	# After survival, whose rest it reads; before the footsteps and the
	# zombies, so both see this tick's posture and movement. Survival only
	# announces rests and deaths; it does not know this system.
	var posture: PostureService = PostureService.new(config.posture, world.clock)
	if world.register_system(posture) != OK:
		return null
	survival.rest_changed.connect(posture.on_rest_changed)
	survival.player_died.connect(posture.on_player_died)
	# Phase 2-A: noise (A1). Before its listeners (zombies) so expired noise
	# is gone before they query it in the same tick.
	if world.register_system(NoiseService.new(config.noise, world.clock, config.gameplay.world_half_extent_m)) != OK:
		return null
	# Phase 2-A: player movement noise (A3). After noise (it emits into it)
	# and before zombies, so a footstep is heard in the tick it is made.
	if world.register_system(PlayerNoiseService.new(config.player_noise)) != OK:
		return null
	# Phase 2-A: zombies (A2). After survival and noise, which they use.
	var zombies: ZombieService = ZombieService.new(config.zombie, world.ids, world.registry, world.clock)
	if world.register_system(zombies) != OK:
		return null
	# P2-T5 (docs/00 ADR-008): a player who dies of infection leaves a zombie.
	# Survival only announces deaths; the zombie system decides. The world
	# owns both systems, and the connection holds no reference to either.
	survival.player_died.connect(zombies.on_player_died)
	# C plan step 5b: that zombie is the body getting up, so the body goes.
	# The body is gone from the character that died, not from the next one.
	zombies.player_zombie_spawned.connect(survival.mark_body_risen.unbind(1))
	# F-9: player skill levels. Before building, which reads the levels for
	# material costs and gives building experience. Its step only looks at
	# hunger once per calendar hour (fitness and strength). Running and
	# crawling reach it through the signals of survival and posture, which
	# do not know it; combat and item use call it like building does.
	var skills: SkillService = SkillService.new(config.skills)
	if world.register_system(skills) != OK:
		return null
	survival.player_sprinted.connect(skills.record_sprint)
	posture.player_crawled.connect(skills.record_crawl)
	# Status indicators (docs/02 "상태 지표"): fear, stress, boredom, ... and
	# the levels of everything the HUD shows. After survival, posture and
	# the zombies, which it only reads (this tick's wounds, movement and
	# zombie positions). Item use calls it like it calls the skills; a hit
	# reaches it through survival's signal.
	var status: StatusService = StatusService.new(config.status, config.survival, world.clock)
	if world.register_system(status) != OK:
		return null
	survival.player_damaged.connect(status.on_player_damaged)
	# Character traits (notes/skills-traits.md §6): what a character's traits
	# do. It owns no rule: survival, skills, status, zombies, containers and
	# building ask the world for a player's modifiers and this system
	# answers. After the skills, whose start levels it sets when a character
	# is created (and which empty themselves for a new character first).
	if world.register_system(TraitService.new(config.traits, config.gameplay.inventory_slot_capacity)) != OK:
		return null
	# C plan 3E-1 (docs/09 §14.24 "추가 착용"): items worn over the starting
	# outfit, by reference. A worn item that leaves its wearer's inventory in
	# any transaction is taken off at once.
	var wardrobe: WardrobeService = WardrobeService.new(config.wearables)
	if world.register_system(wardrobe) != OK:
		return null
	world.inventory.transaction_committed.connect(wardrobe.on_inventory_transaction)
	# C plan step 4 (docs/09 §14.24 "자라는 머리와 오염"): growing hair, dirt
	# and drying blood of detailed survivors. After survival, whose wounds
	# of this tick it only reads; a stopped bleeding starts drying at the
	# stop itself (bleeding_stopped), so a save right after keeps it.
	var grooming: GroomingService = GroomingService.new(config.character)
	if world.register_system(grooming) != OK:
		return null
	survival.bleeding_stopped.connect(grooming.on_bleeding_stopped)
	# C plan step 5: the dead body keeps what it wore (frozen before the death
	# drop), and the zombie of a detailed survivor is a photograph of it: the
	# frozen look and the wear it showed, no item.
	survival.player_dying.connect(wardrobe.on_player_dying)
	zombies.detail_look_source = func(player_id: String) -> Dictionary:
		return {ZombieLook.KEY_DETAIL: wardrobe.display_look(player_id), ZombieLook.KEY_WEAR: grooming.visible_document(player_id)}
	# P3-4a (docs/09 §15.4): grid structures. After the zombies, whose
	# positions a placement looks at. It constrains the movement of players
	# and zombies. P3-5 (docs/09 §15.5): its step() advances the work on
	# structures under construction; after survival, whose deaths, rests and
	# handling multipliers of this tick it reads.
	var building: BuildingService = BuildingService.new(config.building, config.structures, world.ids, world.registry, world.clock)
	if world.register_system(building) != OK:
		return null
	survival.rest_changed.connect(building.on_rest_changed)
	# P3-6: live structure edge queries for bounded zombie paths and opaque
	# line checks. It must follow building, whose public grid state it reads.
	if world.register_system(NavigationService.new(config.navigation)) != OK:
		return null
	# Phase 2-C: melee combat (C1). After survival, noise and zombies, which
	# it uses. It acts on requests (request_melee_attack), not in step().
	if world.register_system(CombatService.new(config.combat, config.melee_weapons, world.clock)) != OK:
		return null
	# F-17 (docs/09 §14.31): firearms. After combat; like it, it uses
	# survival, noise and the zombies. Its step ends the running reloads.
	if world.register_system(FirearmService.new(config.firearm, config.firearms, world.clock)) != OK:
		return null
	# Grenades (docs/09 §14.32): their step blows up what is due.
	if world.register_system(GrenadeService.new(config.grenade, world.clock)) != OK:
		return null
	# P3-3 (docs/09 §15.3): containers. After survival and posture, which can
	# stop a player from acting, so its step sees what this tick did to
	# whoever has a container open (a death, a rest, a move). A hit interrupts
	# a search: survival only announces hits; it does not know this system.
	var containers: ContainerService = ContainerService.new(config.containers, config.container_definitions, config.loot_tables, world.ids, world.registry, world.clock)
	if world.register_system(containers) != OK:
		return null
	survival.player_damaged.connect(containers.on_player_damaged)
	# corpse-loot (docs/09 §15.3.6): the dead keep their belongings in their
	# bodies, which are containers. The rules live in BodyContainers; the
	# world keeps it alive. Survival, the zombies and the NPCs only announce.
	var bodies: BodyContainers = BodyContainers.new(containers, zombies, config.containers, wardrobe, grooming)
	BodyContainers.attach(world, bodies)
	survival.belongings_sink = bodies.leave_player_body
	zombies.player_zombie_spawned.connect(bodies.on_player_zombie_spawned)
	zombies.zombie_killed.connect(bodies.on_zombie_killed)
	zombies.corpse_removed.connect(bodies.on_zombie_corpse_removed)
	# P3-3: the map content (buildings and the containers inside), placed once
	# per world through the building and the container system, after both.
	# Without content (config.map_content null: tests, tools) it places nothing.
	if world.register_system(MapContentService.new(config.map_content, config.structures)) != OK:
		return null
	# F-33 (docs/09 §15.3.1): the generated map, placed cell by cell the first
	# time a cell is loaded, through the building, container and zombie
	# systems. After the hand-made map content, whose area it leaves alone.
	# Without settings (config.procedural_map null: tests, tools) it places
	# nothing and saves nothing.
	var procedural_map: ProceduralMapService = ProceduralMapService.new(config.procedural_map, config.building.grid_module_m)
	# busan-phase0: what a new world is made as (the procedural map, or the
	# real Busan map from its region packs). A saved world keeps its kind.
	procedural_map.configure_map(config.busan_map, config.map_id, config.map_region_ids)
	if world.register_system(procedural_map) != OK:
		return null
	# P4-1 (docs/09 §17.1): NPCs. After the map content, in whose buildings
	# the roster places them (once per world; without a roster nobody).
	# Components and stages of later tickets are registered here, before the
	# world is seeded or restored.
	var npcs: NpcService = NpcService.new(config.npc, config.npc_definitions, config.npc_roster, config.map_content, StructureGrid.new(config.building.grid_module_m), world.ids, world.registry, world.clock)
	if world.register_system(npcs) != OK:
		return null
	# F-28 (docs/09 §17.13): where the NPCs live. With a generated map every
	# NPC of the roster gets a generated building of its own; the spots it
	# uses there are derived from the building. Without one (tests, tools)
	# the NPCs live on the home spots their definitions name.
	var npc_homes: NpcHomes = NpcHomes.new(config.npc_homes, config.map_content, StructureGrid.new(config.building.grid_module_m), config.catalog)
	npc_homes.set_generator_source(Callable(procedural_map, "generator"))
	npcs.set_homes(npc_homes)
	if npcs.register_component(NpcHome.COMPONENT_ID, NpcHome.make) != OK:
		return null
	if npcs.register_component(NpcNeeds.COMPONENT_ID, NpcNeeds.create.bind(config.npc_needs)) != OK:
		return null
	if npcs.register_component(NpcEmotions.COMPONENT_ID, NpcEmotions.create.bind(config.npc_mind)) != OK:
		return null
	if npcs.register_component(NpcMemoryStore.COMPONENT_ID, NpcMemoryStore.create.bind(config.npc_mind)) != OK:
		return null
	if npcs.register_component(RelationshipStore.COMPONENT_ID, RelationshipStore.create) != OK:
		return null
	# P4-3 (docs/09 §17.3): the schedule component and the scheduler stage.
	# P4-4 (docs/09 §17.6): what the NPCs decide, its component and the threat
	# sensor stage. The decider chooses nothing until it has an executor
	# (P4-5b gives it one below; without config.npc_behaviour it has none).
	var npc_decider: NpcDecider = config.npc_decider
	if npc_decider == null and config.npc_decision != null and config.npc_actions != null:
		npc_decider = NpcUtilityDecider.new(config.npc_decision, config.npc_actions, config.npc_needs)
	var npc_scheduler: NpcScheduler = NpcScheduler.install(npcs, config.npc_schedule, npc_decider)
	if npc_scheduler == null:
		return null
	if npc_decider is NpcUtilityDecider and (npc_decider as NpcUtilityDecider).install(npcs, npc_scheduler) != OK:
		return null
	# P4-5a (docs/09 §17.7): the executor component and stage, AFTER the
	# scheduler: what an NPC decides in a tick it starts doing in that tick.
	# A decider that has on_executor_attached(executor) is given the stage
	# (test deciders that drive the movement executor themselves).
	var npc_executor: NpcExecutor = NpcExecutor.install(npcs, config.npc_executor, npc_scheduler, config.structures, StructureGrid.new(config.building.grid_module_m), config.npc_spots, config.map_content, npc_homes)
	if npc_executor == null:
		return null
	if config.npc_decider != null and config.npc_decider.has_method(NpcExecutor.DECIDER_HOOK):
		config.npc_decider.call(NpcExecutor.DECIDER_HOOK, npc_executor)
	# P4-5b (docs/09 §17.8): the behaviour component and stage, after the
	# executor, and the join of the two layers: the utility decider gets its
	# executor, so the NPCs decide and act from here on. Without
	# config.npc_behaviour (tests that want NPCs to stand still) nothing is
	# installed and the decider chooses nothing.
	var npc_survival: NpcSurvivalSense = null
	var npc_relocation: NpcRelocation = null
	if config.npc_behaviour != null:
		var npc_behaviours: NpcBehaviours = NpcBehaviours.install(npcs, config.npc_behaviour, npc_executor, config.catalog, StructureGrid.new(config.building.grid_module_m), config.npc_spots, config.map_content, npc_homes)
		if npc_behaviours == null:
			return null
		if config.npc_decider != null and config.npc_decider.has_method(NpcBehaviours.DECIDER_HOOK):
			config.npc_decider.call(NpcBehaviours.DECIDER_HOOK, npc_behaviours)
		# (A decider that was made with an executor of its own keeps it.)
		if npc_decider is NpcUtilityDecider and (npc_decider as NpcUtilityDecider).executor() == null:
			(npc_decider as NpcUtilityDecider).set_executor(npc_behaviours.action_executor())
		# F-29 (docs/09 §17.14): survival first. An NPC that lives alone
		# searches the buildings around its home, every NPC remembers where
		# it met zombies, treats itself by choice and fights when it is
		# cornered. Without config.npc_scavenge none of that exists.
		if config.npc_scavenge != null:
			if npcs.register_component(NpcScavengeState.COMPONENT_ID, NpcScavengeState.make) != OK:
				return null
			npc_survival = NpcSurvivalSense.new(config.npc_scavenge, npc_homes, config.melee_weapons)
			npc_survival.attach(world, npcs)
			npc_behaviours.enable_survival(npc_survival, NpcFighting.new(config.melee_weapons, config.combat))
			if npc_decider is NpcUtilityDecider:
				(npc_decider as NpcUtilityDecider).set_survival(npc_survival)
			# F-30 (docs/09 §17.15): an NPC that lives alone moves to another
			# shelter by itself. Without config.npc_relocation nobody moves.
			if config.npc_relocation != null:
				if npcs.register_component(NpcRelocationState.COMPONENT_ID, NpcRelocationState.make) != OK:
					return null
				npc_relocation = npc_behaviours.enable_relocation(config.npc_relocation)
				npc_relocation.attach(world, npcs)
				if npc_decider is NpcUtilityDecider:
					(npc_decider as NpcUtilityDecider).set_relocation(npc_relocation)

	# F-31 (docs/09 §17.16): NPCs notice players, react to them and talk
	# with them. After the behaviours, whose action "meet" it asks the
	# decision layer for. Without config.npc_social nobody takes notice of
	# players. It works without the behaviour layer too (the NPCs stand
	# still, but react and talk).
	var npc_social: NpcSocial = null
	var npc_bonds: NpcBonds = null
	if config.npc_social != null:
		npc_social = NpcSocial.install(npcs, config.npc_social, config.npc_dialogue_lines, npc_scheduler, config.npc_decision.threat_sight_range_m if config.npc_decision != null else NpcDecisionSettings.new().threat_sight_range_m, config.npc_decision.day_length_world_sec if config.npc_decision != null else NpcDecisionSettings.new().day_length_world_sec, config.melee_weapons, npc_homes)
		if npc_social == null:
			return null
		var social_behaviours: NpcBehaviours = npcs.get_stage(NpcBehaviours.STAGE_ID) as NpcBehaviours
		if social_behaviours != null:
			social_behaviours.enable_social(config.npc_social)
		if npc_decider is NpcUtilityDecider:
			(npc_decider as NpcUtilityDecider).set_social(npc_social)

	if npc_social != null and config.npc_bond != null:
		npc_bonds = NpcBonds.new(config.npc_bond, npc_social, npc_scheduler)
		if npcs.register_component(NpcBondState.COMPONENT_ID, NpcBondState.make) != OK or npcs.add_stage(npc_bonds) != OK:
			return null
		npc_social.npc_harmed_by_player.connect(npc_bonds.on_harmed)
		npc_social.dialogue().conversation_went_badly.connect(npc_bonds.on_bad_talk)
		npc_social.dialogue().set_bonds(npc_bonds)

	# F-25 (docs/09 §17.12): the NPCs' bodies, LAST of the NPC stages: what a
	# tick did to an NPC is in its vitals before the tick ends. Zombies and
	# melee swings reach the NPCs only through these two narrow sources.
	if config.npc_health != null:
		var npc_health: NpcHealth = NpcHealth.install(npcs, config.survival, config.npc_health)
		if npc_health == null:
			return null
		# corpse-loot: what a dead NPC carries goes into its body, which goes
		# with the NPC's body (risen: into the zombie).
		npc_health.belongings_sink = bodies.leave_npc_body
		npc_health.npc_rose.connect(bodies.on_npc_rose)
		npc_health.npc_body_removed.connect(bodies.on_npc_body_removed)
		if npc_survival != null:
			# F-29: a zombie's hit is remembered where it happened, and an NPC
			# whose decision layer has an action that treats it uses that
			# instead of the stage's own rule.
			npc_health.npc_damaged.connect(npc_survival.on_npc_damaged)
			npc_health.self_treat_by_action = npc_decider is NpcUtilityDecider and (npc_decider as NpcUtilityDecider).has_treat_action()
		if npc_relocation != null:
			# F-30: an NPC that dies on its way gives the building it was
			# moving to back.
			npc_health.npc_died.connect(npc_relocation.on_npc_died)
		if npc_bonds != null:
			npc_health.npc_died.connect(npc_bonds.on_died)
		if npc_social != null:
			# F-31: a player's hit is remembered (the record, the
			# relationship, a memory), and whoever saw a player kill counts
			# it again.
			npc_health.npc_damaged.connect(npc_social.on_npc_damaged)
			npc_health.npc_died.connect(npc_social.on_npc_died)
		if zombies.add_target_source(NpcZombieTargets.new(npc_health)) != OK:
			return null
		var combat: CombatService = world.get_system(CombatService.SYSTEM_ID) as CombatService
		if combat == null or combat.add_target_source(NpcMeleeTargets.new(npc_health, config.npc_health)) != OK:
			return null
		# F-17: a pellet hits an NPC that stands in its way (user: "맞힘").
		var firearm_system: FirearmService = world.get_system(FirearmService.SYSTEM_ID) as FirearmService
		if firearm_system == null or firearm_system.add_target_source(NpcMeleeTargets.new(npc_health, config.npc_health)) != OK:
			return null
		var grenades: GrenadeService = world.get_system(GrenadeService.SYSTEM_ID) as GrenadeService
		if grenades == null or grenades.add_target_source(NpcMeleeTargets.new(npc_health, config.npc_health)) != OK:
			return null

	# P4-8: a read-only query over the exact scheduler/executor instances.
	# Metadata is runtime-only and avoids changing the established NPC APIs.
	NpcDebugQuery.attach(world, NpcDebugQuery.new(world, npcs, npc_scheduler, npc_executor, config.npc_debug))
	# P2-T16: trades between two players. Last, so its step sees what this
	# tick did to its parties (a death, a rest, a move). It is told about
	# every inventory transaction, to keep offers backed by what is carried.
	var trade: TradeService = TradeService.new(config.trade, world.clock)
	if world.register_system(trade) != OK:
		return null
	world.inventory.transaction_committed.connect(trade.on_inventory_transaction)
	# F-8 (docs/09 §14.33): making things. After everything else a player can
	# do with its hands, so its step sees what this tick started; it asks those
	# systems, none of them knows it.
	var crafting: CraftingService = CraftingService.new(config.recipes)
	if world.register_system(crafting) != OK:
		return null
	survival.player_damaged.connect(crafting.on_player_damaged)
	world.inventory.transaction_committed.connect(crafting.on_inventory_transaction)
	# F-7 (docs/09 §15.5.2): gardens. Asks the building and the crafting system.
	if world.register_system(FarmingService.new(config.crops)) != OK:
		return null
	return world


## Adds every feature NetModule to `service` (server and client alike, so
## RPC node paths match). Must run before start_server/start_client.
static func install_net_modules(service: NetworkService, config: CompositionConfig) -> Error:
	# --- network modules ---
	# P3-2 (docs/09 §15.2): which cells each joined peer is told about. FIRST:
	# its join fragment gives a joining peer its cells before the other
	# modules build theirs, and every tick it looks at the players before the
	# other modules send. No RPC.
	var interest_net: InterestNetModule = InterestNetModule.new(config.interest)
	var error: Error = service.register_module(interest_net)
	if error != OK:
		interest_net.free()
		return error
	# Phase 2-N1a: zombie replication (ch2 snapshots, ch0 events, join fragment).
	var zombie_net: ZombieNetModule = ZombieNetModule.new(config.zombie_net)
	error = service.register_module(zombie_net)
	if error != OK:
		zombie_net.free()
		return error
	# P4-7 (docs/09 §17.5): public NPC rows, interest reconciliation and
	# 5 Hz position snapshots. The action label is what the NPC's decision
	# component says it does (P4-4, docs/09 §17.6).
	# F-25: the condition (ok / hurt / dead) is what the NPC's vitals say.
	# F-31: the reaction (none / wary / ... / talk) is what its social
	# component shows.
	var npc_net: NpcNetModule = NpcNetModule.new(config.npc_net, NpcDecisionComponent.label_of, NpcVitals.condition_of, NpcSocialState.reaction_of)
	error = service.register_module(npc_net)
	if error != OK:
		npc_net.free()
		return error
	# F-31 (docs/09 §17.16): talk intents and conversation views, to the
	# talker only. After the NPC module, which knows the NPCs a peer was told
	# about; it flushes the inventory module's pending save for a gift.
	var npc_dialogue_net: NpcDialogueNetModule = NpcDialogueNetModule.new(config.npc_dialogue_net)
	error = service.register_module(npc_dialogue_net)
	if error != OK:
		npc_dialogue_net.free()
		return error
	# P4-8: private, development-only debug subscription on reliable ch0.
	var npc_debug_net: NpcDebugNetModule = NpcDebugNetModule.new(config.npc_debug)
	error = service.register_module(npc_debug_net)
	if error != OK:
		npc_debug_net.free()
		return error
	# P3-1, P3-2 (docs/09 §15.1, §15.2): the map layout for the clients and
	# the world items of the cells a peer gains or loses. No RPC of its own.
	var world_cell_net: WorldCellNetModule = WorldCellNetModule.new()
	error = service.register_module(world_cell_net)
	if error != OK:
		world_cell_net.free()
		return error
	# F-34 (docs/09 §15.3.2): what a client needs to work out the rivers,
	# trees and streets of the generated map by itself. After the world cell
	# module, whose map layout the client combines it with. No RPC.
	var terrain_net: TerrainNetModule = TerrainNetModule.new(null, config.busan_map)
	error = service.register_module(terrain_net)
	if error != OK:
		terrain_net.free()
		return error
	# P3-4a (docs/09 §15.4): placement / demolish / door intents and
	# replication of structures.
	var structure_net: StructureNetModule = StructureNetModule.new(config.structure_net, config.structures)
	error = service.register_module(structure_net)
	if error != OK:
		structure_net.free()
		return error
	# Phase 2-N1c: survival owner detail + public observable facts.
	var survival_net: SurvivalNetModule = SurvivalNetModule.new(config.survival_net, config.survival)
	error = service.register_module(survival_net)
	if error != OK:
		survival_net.free()
		return error
	# Phase 2-N1b: melee attack intent + combat event replication. A refused
	# module never entered the tree, so it is freed here.
	var combat_net: CombatNetModule = CombatNetModule.new(config.combat_net, config.combat.max_abs_aim_yaw)
	var combat_net_error: Error = service.register_module(combat_net)
	if combat_net_error != OK:
		combat_net.free()
		return combat_net_error
	# F-17: fire and reload intents + firearm event replication.
	var firearm_net: FirearmNetModule = FirearmNetModule.new(config.firearm_net, config.firearm.max_abs_aim_yaw)
	error = service.register_module(firearm_net)
	if error != OK:
		firearm_net.free()
		return error
	# Grenades (docs/09 §14.32): throw intent + throws and blasts.
	var grenade_net: GrenadeNetModule = GrenadeNetModule.new(config.grenade)
	error = service.register_module(grenade_net)
	if error != OK:
		grenade_net.free()
		return error
	# P2-T2: drop intent + replication of inventory changes (items put down
	# in the world, items leaving an inventory).
	var inventory_net: InventoryNetModule = InventoryNetModule.new(config.inventory_net)
	var inventory_net_error: Error = service.register_module(inventory_net)
	if inventory_net_error != OK:
		inventory_net.free()
		return inventory_net_error
	# P2-T9: character creation intent + replication of names and appearance.
	var character_net: CharacterNetModule = CharacterNetModule.new(config.character, config.appearance, config.trait_rules())
	var character_net_error: Error = service.register_module(character_net)
	if character_net_error != OK:
		character_net.free()
		return character_net_error
	# P2-T11: wanted-posture intent + replication of postures.
	var posture_net: PostureNetModule = PostureNetModule.new(config.posture_net)
	var posture_net_error: Error = service.register_module(posture_net)
	if posture_net_error != OK:
		posture_net.free()
		return posture_net_error
	# P2-T16: trade intents + session states to the two parties. After the
	# inventory module, whose pending save it flushes for a completed trade.
	var trade_net: TradeNetModule = TradeNetModule.new(config.trade_net)
	var trade_net_error: Error = service.register_module(trade_net)
	if trade_net_error != OK:
		trade_net.free()
		return trade_net_error
	# P3-3 (docs/09 §15.3): container intents, containers to the peers that
	# are told about their cell, contents to whoever has one open. After the
	# inventory module, whose pending save it flushes for a take or a put.
	# F-9: the owner's skill levels (owner only, no client -> server RPC).
	var skill_net: SkillNetModule = SkillNetModule.new(config.skills)
	var skill_net_error: Error = service.register_module(skill_net)
	if skill_net_error != OK:
		skill_net.free()
		return skill_net_error
	# Status indicators: the owner's levels (owner only, levels only, no
	# client -> server RPC).
	var status_net: StatusNetModule = StatusNetModule.new()
	var status_net_error: Error = service.register_module(status_net)
	if status_net_error != OK:
		status_net.free()
		return status_net_error
	var container_net: ContainerNetModule = ContainerNetModule.new(config.container_net, config.container_definitions)
	var container_net_error: Error = service.register_module(container_net)
	if container_net_error != OK:
		container_net.free()
		return container_net_error
	# F-8 (docs/09 §14.33): intents to make something + who is making what.
	var crafting_net: CraftingNetModule = CraftingNetModule.new()
	error = service.register_module(crafting_net)
	if error != OK:
		crafting_net.free()
		return error
	return OK
