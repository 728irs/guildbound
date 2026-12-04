class_name CombatMath
extends RefCounted
## Pure damage/heal resolution shared by the player, companions, and
## enemies -- no node/physics dependencies, so it stays headlessly
## testable like the rest of scripts/core/. The actual hit-detection
## (hitboxes, range checks) lives in the 2D body scripts; this just turns
## "attacker used this skill on defender" into a number.

## Diminishing-returns constant in DESIGN.md's `passive_DR = min(0.80,
## defense / (defense + K(attacker_level)))` -- the design doc is explicit
## that "K must be positive and level-scaled; the exact function is TBD"
## (its own K=500 example is illustrative only, not a value to build
## against). This linear-in-level placeholder just keeps mitigation sane
## at both low and high levels until real balancing replaces it.
static func _mitigation_k(attacker_level: int) -> float:
	return 40.0 + float(attacker_level) * 8.0


## DESIGN.md's Damage, defense, and healing: `raw_damage = relevant_attack
## * coefficient`, then `passive_DR = min(0.80, defense / (defense + K))`,
## `damage_after_defense = raw_damage * (1 - passive_DR)`. A random roll
## against the attacker's crit_chance() (plus the defender's Exposed
## status, if any) can multiply by crit_multiplier(); the defender's
## Vulnerability status then scales the total up. Minimum 1 damage on any
## hit this is even called for (avoidance -- block/dodge/parry -- isn't
## implemented yet, so every call here is already a "successful hit" per
## DESIGN.md's wording) unless the attacker is Blinded, which can miss
## entirely first.
##
## `skill["kind"] == "magic"` uses MAG against MDEF; every other kind
## (melee/ranged) uses ATK against PDEF. DESIGN.md's Arcane/Fire/Frost/
## Lightning/Holy/Shadow damage types all map to MDEF with no separate
## per-element defense stat, so lumping every magic skill under MDEF here
## is already correct -- what's still missing is enemy-side per-element
## resistances/weaknesses and a "true damage ignores defense" type, both
## still open (see DESIGN.md's Open Questions).
static func resolve_damage(attacker: Combatant, skill: Dictionary, defender: Combatant) -> int:
	if attacker.has_status("blind") and randf() < _blind_miss_chance():
		return 0
	var is_magic: bool = skill.get("kind", "") == "magic"
	var atk: int = attacker.stat("mag" if is_magic else "atk")
	var defense: int = defender.stat("mdf" if is_magic else "def")
	var raw: float = atk * float(skill.get("power", 1.0))
	var passive_dr: float = minf(0.80, float(defense) / (float(defense) + _mitigation_k(attacker.level)))
	var mitigated: float = raw * (1.0 - passive_dr)
	var crit_chance: float = clampf(attacker.crit_chance() + defender.status_magnitude("exposed") / 100.0, 0.0, 1.0)
	if randf() < crit_chance:
		mitigated *= attacker.crit_multiplier()
	mitigated *= 1.0 + defender.status_magnitude("vulnerability") / 100.0
	var final_damage: int = maxi(1, int(round(mitigated)))
	return defender.take_damage(final_damage)


## DESIGN.md's Status effects table lists Blind as a control effect but
## leaves its exact mechanical strength TBD like the mitigation K -- a
## flat 50% miss chance while blinded is a placeholder, not a tuned value.
static func _blind_miss_chance() -> float:
	return 0.50


## A single DoT (or Poison/Disease/Curse/Shock -- same mechanic, different
## cosmetic id) tick: same mitigation math as resolve_damage(), but
## against the source's *snapshotted* stats (taken when the effect was
## applied -- see Combatant._statuses) rather than a live Combatant, since
## the source may be long gone by the time a later tick fires. Called only
## from Combatant.tick_statuses(), never through CombatBody2D's hit-
## reaction pipeline, so it can never trigger knockback or invincibility --
## DESIGN.md's "DoT ticks ... never trigger knockback or invincibility".
static func resolve_dot_tick(source_atk: int, source_mag: int, source_level: int, source_crit_chance: float, source_crit_mult: float, power: float, is_magical: bool, defender: Combatant) -> int:
	var atk: int = source_mag if is_magical else source_atk
	var defense: int = defender.stat("mdf" if is_magical else "def")
	var raw: float = atk * power
	var passive_dr: float = minf(0.80, float(defense) / (float(defense) + _mitigation_k(source_level)))
	var mitigated: float = raw * (1.0 - passive_dr)
	var crit_chance: float = clampf(source_crit_chance + defender.status_magnitude("exposed") / 100.0, 0.0, 1.0)
	if randf() < crit_chance:
		mitigated *= source_crit_mult
	mitigated *= 1.0 + defender.status_magnitude("vulnerability") / 100.0
	var final_damage: int = maxi(1, int(round(mitigated)))
	return defender.take_damage(final_damage)


## DESIGN.md's Damage, defense, and healing: `healing = MATK *
## healing_coefficient`; target defense never reduces incoming healing,
## and there's no separate healing-power stat, so this is just MAG *
## power with no crit roll (critical-healing policy is TBD) -- except the
## target's Mortal Wound status, which scales the total down.
static func resolve_heal(caster: Combatant, skill: Dictionary, target: Combatant) -> int:
	var amount := int(round(caster.stat("mag") * float(skill.get("power", 1.0)) * (1.0 - target.status_magnitude("mortal_wound") / 100.0)))
	target.heal(amount)
	return amount
