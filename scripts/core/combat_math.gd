class_name CombatMath
extends RefCounted
## Pure damage/heal resolution shared by the player, companions, and
## enemies -- no node/physics dependencies, so it stays headlessly
## testable like the rest of scripts/core/. The actual hit-detection
## (hitboxes, range checks) lives in the 2D body scripts; this just turns
## "attacker used this skill on defender" into a number.

static func resolve_damage(attacker: Combatant, skill: Dictionary, defender: Combatant) -> int:
	var is_magic: bool = skill.get("kind", "") == "magic"
	var atk: int = attacker.stat("mag" if is_magic else "atk")
	var mdf: int = defender.stat("mdf" if is_magic else "def")
	var raw: float = atk * float(skill.get("power", 1.0))
	var mitigated: float = maxf(1.0, raw - mdf * 0.5)
	return defender.take_damage(int(round(mitigated)))


static func resolve_heal(caster: Combatant, skill: Dictionary, target: Combatant) -> int:
	var amount := int(round(caster.stat("mag") * float(skill.get("power", 1.0))))
	target.heal(amount)
	return amount
