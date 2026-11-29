class_name NpcBondSettings
extends Resource
## Tuning of F-32 (docs/09 §17.17): when an NPC joins a player, how a
## companion lives and follows, when it leaves, and when an NPC attacks a
## player. Defaults in `res://data/tuning/npc_bond_settings.tres`. Every
## value is PROVISIONAL (docs/15 §29, F32-001 ...). Times are action seconds
## (the scheduler's clock) unless the name says "world".

const DEFAULT_PATH: String = "res://data/tuning/npc_bond_settings.tres"

@export_group("Joining (the score of NpcBondRules.recruit_score, 0..1)")
## The personality counts this much of the score, the relationship the
## rest (FD-10: personality weighs heavily).
@export_range(0.0, 1.0, 0.01) var recruit_personality_weight: float = 0.6
## It joins at or above this score.
@export_range(0.0, 2.0, 0.01) var recruit_accept_score: float = 0.55
## Less than this below the accept score it says "not yet" instead of "no".
@export_range(0.0, 1.0, 0.01) var recruit_later_margin: float = 0.1
## Below this trust it does not go with somebody, whatever the score.
@export_range(0.0, 1.0, 0.01) var recruit_min_trust: float = 0.3
## At or above this fear (NpcReactionRules.fear) it does not either.
@export_range(0.0, 2.0, 0.01) var recruit_refuse_fear: float = 0.45
## A hungry or thirsty NPC (per need category above normal, half each) and
## a hurt one lean towards help: at most this much.
@export_range(0.0, 1.0, 0.01) var recruit_need_bonus: float = 0.15
## Gifts it got from the player: this much when it got `recruit_gifts_counted`.
@export_range(0.0, 1.0, 0.01) var recruit_gift_bonus: float = 0.15
@export_range(1, 100) var recruit_gifts_counted: int = 4
## An armed player: off the score, less for a brave NPC (x (1 - courage)).
@export_range(0.0, 1.0, 0.01) var recruit_armed_penalty: float = 0.1
## Per time the player hurt it / per NPC it saw the player kill.
@export_range(0.0, 1.0, 0.01) var recruit_harmed_penalty: float = 0.3
@export_range(0.0, 1.0, 0.01) var recruit_killer_penalty: float = 0.25
## Per companion the player already has.
@export_range(0.0, 1.0, 0.01) var recruit_crowd_penalty: float = 0.08
## Companions one player can have at a time.
@export_range(1, 64) var max_companions: int = 3
## A companion that left does not join that player again for this long.
@export_range(0.0, 100000000.0, 60.0, "suffix:s") var rejoin_after_world_sec: float = 172800.0
## What joining does to what it thinks of the player.
@export_range(0.0, 1.0, 0.005) var recruit_trust: float = 0.1
@export_range(0.0, 1.0, 0.005) var recruit_liking: float = 0.05

@export_group("Orders (the score of NpcBondRules.obedience, 0..1)")
## It does what it is asked ("follow me") at or above this score.
@export_range(0.0, 1.0, 0.01) var command_obey_score: float = 0.3

@export_group("Following and waiting")
## How near a follower keeps to its player.
@export_range(0.5, 20.0, 0.1, "suffix:m") var follow_distance_m: float = 2.5
## It starts walking when the player is farther than this, and runs when
## the player is farther than `follow_run_beyond_m`.
@export_range(0.5, 50.0, 0.1, "suffix:m") var follow_start_m: float = 4.0
@export_range(0.5, 100.0, 0.5, "suffix:m") var follow_run_beyond_m: float = 7.0
## A walk is planned again when the player is this far from where it leads.
@export_range(0.5, 50.0, 0.5, "suffix:m") var follow_retarget_m: float = 3.0
## How often a follower (or an attacker) looks where its target is.
@export_range(0.05, 10.0, 0.05, "suffix:s") var chase_check_period_sec: float = 0.5
## A player farther than this is not followed: it stands until the player
## is nearer again.
@export_range(5.0, 500.0, 1.0, "suffix:m") var follow_lost_m: float = 50.0
## A waiting companion walks back when it is farther than this from where
## it was told to wait.
@export_range(0.5, 50.0, 0.5, "suffix:m") var wait_slack_m: float = 2.0
## A companion that goes home is there when it is this near its home tile.
@export_range(0.5, 50.0, 0.5, "suffix:m") var home_arrive_m: float = 3.0
## Legs of the way home (one bounded path search each; below the
## navigation search radius).
@export_range(5.0, 55.0, 1.0, "suffix:m") var home_leg_m: float = 40.0
## A follower stands by its player against a zombie it sees as long as its
## health is above this share (x (1.5 - courage)); below it flees like
## anybody. It fights a zombie that is within `defend_range_m`.
@export_range(0.0, 1.0, 0.01) var defend_min_health_fraction: float = 0.4
@export_range(0.5, 30.0, 0.5, "suffix:m") var defend_range_m: float = 6.0

@export_group("Leaving")
## How often the companions are looked at (do they still want to stay).
@export_range(0.5, 600.0, 0.5, "suffix:s") var bond_check_period_sec: float = 5.0
## It leaves when its own player hurt it this often,
@export_range(1, 100) var leave_after_owner_hits: int = 2
## or when what it thinks of the player is at or beyond one of these,
@export_range(0.0, 1.0, 0.01) var leave_fear: float = 0.6
@export_range(0.0, 1.0, 0.01) var leave_resentment: float = 0.55
## or when its hunger or thirst was in danger for this long without a break.
@export_range(0.0, 100000000.0, 60.0, "suffix:s") var leave_starving_world_sec: float = 21600.0

@export_group("Hostility (the scores of NpcBondRules, 0..1)")
## A violent nature (NpcBondRules.aggression at or above this) attacks an
## armed stranger it notices within `territorial_range_m`.
@export_range(0.0, 2.0, 0.01) var territorial_aggression: float = 0.7
@export_range(0.5, 100.0, 0.5, "suffix:m") var territorial_range_m: float = 10.0
## Trust at or above which a player is no stranger for that.
@export_range(0.0, 1.0, 0.01) var territorial_max_trust: float = 0.3
## An NPC that runs from a player and has that player within
## `cornered_range_m` after `cornered_after_fleeing_sec` of running turns
## on it, at or above this aggression.
@export_range(0.0, 2.0, 0.01) var cornered_aggression: float = 0.45
@export_range(0.5, 20.0, 0.1, "suffix:m") var cornered_range_m: float = 2.5
@export_range(0.0, 600.0, 0.5, "suffix:s") var cornered_after_fleeing_sec: float = 4.0
## A conversation that went badly: aggression + the reason's weight +
## `bad_talk_repeat_bonus` per earlier bad talk (at most
## `bad_talk_repeats_counted`) at or above `provoked_attack_score` is an
## attack.
@export_range(0.0, 2.0, 0.01) var provoked_attack_score: float = 0.68
@export_range(0.0, 1.0, 0.01) var provoked_by_threat: float = 0.15
@export_range(0.0, 1.0, 0.01) var provoked_by_waking: float = 0.08
@export_range(0.0, 1.0, 0.01) var provoked_by_pestering: float = 0.03
@export_range(0.0, 1.0, 0.01) var bad_talk_repeat_bonus: float = 0.05
@export_range(0, 100) var bad_talk_repeats_counted: int = 3
## Hurt by a player: NpcBondRules.retaliation at or above this hits back.
@export_range(0.0, 2.0, 0.01) var retaliate_score: float = 0.52
## A hit within this distance of its home makes an NPC that lives alone
## want to move away (NpcRelocation.note_attacked).
@export_range(0.0, 1000.0, 1.0, "suffix:m") var attacked_at_home_radius_m: float = 30.0
## A grudge fades this long after it was last fed.
@export_range(60.0, 100000000.0, 60.0, "suffix:s") var grudge_world_sec: float = 259200.0
## An NPC whose health is at or below this share (x (1.5 - courage)) is
## losing: it runs, and does not attack that player for
## `retreat_world_sec`.
@export_range(0.0, 1.0, 0.01) var losing_health_fraction: float = 0.45
@export_range(0.0, 100000000.0, 60.0, "suffix:s") var retreat_world_sec: float = 7200.0
## An interrupted chase retains its starting point for this long after the
## last sighting. The NPC gives up beyond `chase_max_m` from that point.
@export_range(0.5, 600.0, 0.5, "suffix:s") var chase_lost_sec: float = 6.0
@export_range(5.0, 500.0, 1.0, "suffix:m") var chase_max_m: float = 40.0
## How long it stands before its first swing.
@export_range(0.0, 10.0, 0.05, "suffix:s") var attack_windup_sec: float = 0.5
## The parts of a player an NPC's swing lands on (one is drawn per hit).
@export var attack_body_parts: PackedStringArray = ["torso", "left_arm", "right_arm"]

@export_group("Events")
## Events kept for the network layer at most (the oldest are dropped).
@export_range(1, 4096) var max_pending_events: int = 256


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for name: String in ["follow_distance_m", "follow_start_m", "follow_run_beyond_m", "follow_retarget_m", "chase_check_period_sec", "follow_lost_m", "wait_slack_m", "home_arrive_m", "home_leg_m", "bond_check_period_sec", "territorial_range_m", "cornered_range_m", "grudge_world_sec", "chase_lost_sec", "chase_max_m", "defend_range_m"]:
		var value: float = float(get(name))
		if not is_finite(value) or value <= 0.0:
			errors.append("npc bond %s must be finite and > 0" % name)
	for name: String in ["rejoin_after_world_sec", "leave_starving_world_sec", "retreat_world_sec", "attack_windup_sec", "cornered_after_fleeing_sec", "attacked_at_home_radius_m"]:
		var value: float = float(get(name))
		if not is_finite(value) or value < 0.0:
			errors.append("npc bond %s must be finite and >= 0" % name)
	if follow_start_m < follow_distance_m:
		errors.append("npc bond follow_start_m must be >= follow_distance_m")
	if follow_run_beyond_m < follow_start_m:
		errors.append("npc bond follow_run_beyond_m must be >= follow_start_m")
	if max_companions < 1 or leave_after_owner_hits < 1 or recruit_gifts_counted < 1 or max_pending_events < 1:
		errors.append("npc bond max_companions, leave_after_owner_hits, recruit_gifts_counted and max_pending_events must be >= 1")
	if attack_body_parts.is_empty():
		errors.append("npc bond attack_body_parts must name at least one body part")
	for part_name: String in attack_body_parts:
		if BodyPart.from_name(part_name) < 0:
			errors.append("npc bond attack_body_parts: unknown body part '%s'" % part_name)
	return errors


## The path searches of the way home must fit the navigation search radius.
func validate_against(navigation: NavigationSettings) -> PackedStringArray:
	var errors: PackedStringArray = []
	if navigation != null and home_leg_m > navigation.max_search_radius_m:
		errors.append("npc bond home_leg_m must be <= the navigation max_search_radius_m")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> NpcBondSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is NpcBondSettings:
		return loaded as NpcBondSettings
	GameLogger.warning("config", "npc bond settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return NpcBondSettings.new()
