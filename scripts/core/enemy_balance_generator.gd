class_name EnemyBalanceGenerator
extends RefCounted
## DESIGN.md's Enemy balance targets: "Author enemy stats from these
## reference targets as a **separate generator step, kept apart from
## the runtime damage resolver** -- CombatMath itself should only ever
## consume whatever fixed stats the generator (or hand-authored data)
## produced, never derive them live from a TTK target." This is that
## generator step -- a content-authoring tool, never called from
## CombatMath/Combatant/the runtime damage path itself.
##
## None of this can run end-to-end to actually (re)produce
## data/monsters.json's numbers yet: the health-reference formula below
## needs "expected post-mitigation party DPS", and that in turn needs
## real player weapon/armor guaranteed-stat numbers, which Phase 16
## documented as blocked on two values this document references but
## never actually states (each weapon category's own power factor, and
## armor's "full budget" magnitude by level). See DESIGN.md's
## reconciliation notes for both phases.

## DESIGN.md's enemy-category D/K table (the ratio of enemy defense to
## CombatMath.mitigation_k(enemy_level) that yields each category's
## typical mitigation) -- taken directly from the table rather than
## re-deriving `r/(1-r)` locally, so this can never drift from it.
## "Weak" uses the table's 5% upper bound; weak enemies as low as 0%
## mitigation (0 defense) are also within the approved range.
const CATEGORY_DEFENSE_OVER_K: Dictionary = {
	"weak": 0.0526, "standard": 0.1111, "strong": 0.1765, "elite": 0.25,
	"mini_boss": 0.3333, "standard_boss": 0.4286, "major_story_boss": 0.5385,
	"endgame_boss": 0.6667,
}


## DESIGN.md's "At *equal* attacker and enemy level, generate an
## enemy's fixed defense from a target mitigation `r` via `D =
## K(enemy_level) * r / (1 - r)`" -- the general form, for any `r`.
static func defense_for_target_mitigation(enemy_level: int, target_mitigation: float) -> float:
	return CombatMath.mitigation_k(enemy_level) * target_mitigation / (1.0 - target_mitigation)


## The same formula, using one of DESIGN.md's eight approved enemy
## categories' own D/K ratio instead of an arbitrary mitigation value.
static func defense_for_category(category: String, enemy_level: int) -> float:
	assert(CATEGORY_DEFENSE_OVER_K.has(category), "Unknown enemy balance category: " + category)
	return CombatMath.mitigation_k(enemy_level) * float(CATEGORY_DEFENSE_OVER_K[category])


## DESIGN.md's "calibrate the raw hit to `H*f/(1-r)`" -- `health_reference`
## (`H`) is the target's effective HP pool the hit is a percentage of,
## `hit_fraction` (`f`) is one of the TTK table's Normal/Powerful hit
## percentages, and `mitigation` (`r`) is the defender's passive_DR
## against this attack.
static func raw_hit_for_fraction(health_reference: float, hit_fraction: float, mitigation: float) -> float:
	return health_reference * hit_fraction / (1.0 - mitigation)


## DESIGN.md's "back out the enemy's attack stat as `raw/c`" -- `coefficient`
## (`c`) is the ability/basic-attack's own power coefficient (see
## CombatMath's `raw_damage = relevant_attack * coefficient`).
static func attack_stat_for_raw_hit(raw_hit: float, coefficient: float) -> float:
	return raw_hit / coefficient
