class_name NpcBondRules
extends RefCounted
## Pure F-32 recruitment and hostility scores.

static func recruit_score(view: NpcReactionRules.View, social: NpcSocialSettings, settings: NpcBondSettings, needs: float, gifts: int, companions: int) -> float:
	var nature: float = 0.30 * view.trait_of("agreeableness") + 0.20 * view.trait_of("extraversion")
	nature += 0.20 * (1.0 - view.trait_of("self_interest")) + 0.15 * view.trait_of("risk_tolerance") + 0.15 * (1.0 - view.trait_of("neuroticism"))
	var relationship: RelationshipState = view.relationship
	var trust: float = NpcReactionRules.trust(view, social)
	var bond: float = 0.65 * trust
	if relationship != null:
		bond += 0.20 * relationship.liking + 0.15 * relationship.dependence - 0.5 * relationship.resentment
	bond -= NpcReactionRules.fear(view, social)
	var score: float = lerpf(clampf(bond, 0.0, 1.0), nature, settings.recruit_personality_weight)
	score += settings.recruit_need_bonus * clampf(needs, 0.0, 1.0)
	score += settings.recruit_gift_bonus * float(clampi(gifts, 0, settings.recruit_gifts_counted)) / float(settings.recruit_gifts_counted)
	if view.armed:
		score -= settings.recruit_armed_penalty * (1.0 - view.trait_of("courage"))
	score -= settings.recruit_harmed_penalty * float(view.harmed_count) + settings.recruit_killer_penalty * float(view.kills_seen)
	score -= settings.recruit_crowd_penalty * float(companions)
	return clampf(score, 0.0, 1.0)


static func aggression(view: NpcReactionRules.View) -> float:
	return 0.35 * (1.0 - view.trait_of("agreeableness")) + 0.25 * view.trait_of("impulsivity") + 0.20 * view.trait_of("self_interest") + 0.20 * view.trait_of("courage")


static func retaliation(view: NpcReactionRules.View) -> float:
	return 0.5 * aggression(view) + 0.5 * view.trait_of("courage") + 0.2


static func obedience(view: NpcReactionRules.View, social: NpcSocialSettings) -> float:
	return 0.4 * NpcReactionRules.trust(view, social) + 0.35 * view.trait_of("agreeableness") + 0.25 * (1.0 - view.trait_of("self_interest"))
