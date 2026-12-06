class_name CombatMath
extends RefCounted
## Pure damage/heal resolution shared by the player, companions, and
## enemies -- no node/physics dependencies, so it stays headlessly
## testable like the rest of scripts/core/. The actual hit-detection
## (hitboxes, range checks) lives in the 2D body scripts; this just turns
## "attacker used this skill on defender" into a number.

## Diminishing-returns constant in DESIGN.md's `passive_DR = min(0.80,
## defense / (defense + K(attacker_level)))`. **Approved and locked**
## (2026-12-04 Progression & Balance Handoff V1.1): `K(L) = 30 + 4*L +
## 0.12*L^2`, using the *attacker's* level -- defense equal to `K(L)`
## yields exactly 50% mitigation. Superseded the earlier `40 + 8*level`
## placeholder (and the design doc's own now-obsolete K=500 illustrative
## example). Public (not `_`-prefixed) because EnemyBalanceGenerator's
## "separate generator step, kept apart from the runtime damage
## resolver" also needs it, per DESIGN.md's Enemy balance targets.
static func mitigation_k(attacker_level: int) -> float:
	return 30.0 + float(attacker_level) * 4.0 + 0.12 * float(attacker_level) * float(attacker_level)


## DESIGN.md's Experience and Leveling: the monster-level-vs-party-level
## XP multiplier -- lower-level monsters still grant *some* XP, so
## material-farming low-level areas stays worthwhile.
static func xp_level_multiplier(monster_level: int, party_level: int) -> float:
	var diff := monster_level - party_level
	if diff <= -11:
		return 0.10
	if diff <= -6:
		return 0.50
	if diff <= -3:
		return 0.75
	if diff <= -1:
		return 0.90
	if diff == 0:
		return 1.00
	if diff <= 2:
		return 1.10
	if diff <= 5:
		return 1.25
	return 1.50


## DESIGN.md's Damage, defense, and healing: `raw_damage = relevant_attack
## * coefficient`, then `passive_DR = min(0.80, defense / (defense + K))`,
## `damage_after_defense = raw_damage * (1 - passive_DR)`. A random roll
## against the attacker's crit_chance() (plus the defender's Exposed
## status, if any) can multiply by crit_multiplier(); the defender's
## Vulnerability status and its own stagger-window bonus then scale the
## total up. Minimum 1 damage on any hit that gets this far.
##
## DESIGN.md's "suggested incoming-hit resolution order": immunity, then
## dodge, then parry or shield block, then defense mitigation, then final
## HP damage -- post-hit invincibility is folded in right after immunity,
## since it's the same "fully negate, no further rolls" shape. The
## attacker can also simply miss first if Blinded. A hit that gets past
## all of that starts the defender's own post-hit invincibility window
## and, for a physical hit, rolls knockback/hitstun -- DESIGN.md's
## Knockback, stagger, and interrupts.
##
## `skill["kind"] == "magic"` uses MAG against MDEF; every other kind
## (melee/ranged) uses ATK against PDEF. DESIGN.md's Arcane/Fire/Frost/
## Lightning/Holy/Shadow damage types all map to MDEF with no separate
## per-element defense stat, so lumping every magic skill under MDEF here
## is already correct -- what's still missing is enemy-side per-element
## resistances/weaknesses and a "true damage ignores defense" type, both
## still open (see DESIGN.md's Open Questions). Avoidance (dodge/block/
## parry) and knockback are likewise physical-only here, matching
## DESIGN.md's "magical blocking only applies where a specific ability
## says so" and "magical-attack impact is determined per individual
## skill" -- neither of which any skill opts into yet.
static func resolve_damage(attacker: Combatant, skill: Dictionary, defender: Combatant) -> int:
	if attacker.has_status("blind") and randf() < _blind_miss_chance():
		return 0
	if defender.is_controlled("immunity") or defender.is_invincible():
		return 0
	var is_magic: bool = skill.get("kind", "") == "magic"
	if randf() < defender.passive_dodge_chance():
		return 0
	if not is_magic:
		if defender.has_shield():
			if randf() < defender.passive_block_chance():
				return 0
		elif randf() < defender.passive_parry_chance():
			return 0
	var atk: int = attacker.stat("mag" if is_magic else "atk")
	var defense: int = defender.stat("mdf" if is_magic else "def")
	var raw: float = atk * float(skill.get("power", 1.0))
	var passive_dr: float = minf(0.80, float(defense) / (float(defense) + mitigation_k(attacker.level)))
	var mitigated: float = raw * (1.0 - passive_dr)
	var crit_chance: float = clampf(attacker.crit_chance() + defender.status_magnitude("exposed") / 100.0, 0.0, 1.0)
	if randf() < crit_chance:
		mitigated *= attacker.crit_multiplier()
	mitigated *= 1.0 + defender.status_magnitude("vulnerability") / 100.0
	mitigated *= defender.stagger_damage_multiplier()
	var final_damage: int = maxi(1, int(round(mitigated)))
	var dealt := defender.take_damage(final_damage)
	defender.start_invincibility()
	if not is_magic:
		var impact := _impact_tier(attacker, skill)
		if impact != "":
			defender.receive_knockback(impact)
	return dealt


## The attacking weapon's impact tier for knockback/hitstun purposes
## (DESIGN.md's Impact table): a skill can declare its own "impact"
## directly (no skill does yet -- this is the hook a monster's basic
## attack or a future ability would use), otherwise it falls back to
## whatever's in the attacker's main hand (GameDB.weapon_category_def()'s
## own "impact" field -- magic implements like Wand/Staff have none, nor
## does an unarmed/unequipped attacker, so those simply cause no
## knockback/hitstun at all).
static func _impact_tier(attacker: Combatant, skill: Dictionary) -> String:
	if skill.has("impact"):
		return String(skill["impact"])
	return String(attacker.weapon_category("main_hand").get("impact", ""))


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
	var passive_dr: float = minf(0.80, float(defense) / (float(defense) + mitigation_k(source_level)))
	var mitigated: float = raw * (1.0 - passive_dr)
	var crit_chance: float = clampf(source_crit_chance + defender.status_magnitude("exposed") / 100.0, 0.0, 1.0)
	if randf() < crit_chance:
		mitigated *= source_crit_mult
	mitigated *= 1.0 + defender.status_magnitude("vulnerability") / 100.0
	mitigated *= defender.stagger_damage_multiplier()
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
