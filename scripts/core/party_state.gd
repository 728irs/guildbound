class_name PartyState
extends RefCounted
## The player's roster: exactly two permanent members, player-created
## character plus the one fixed story companion -- see DESIGN.md's Cast
## section. Fixed at two, period; no guest/temporary slots.

var members: Array[Combatant] = []

## DESIGN.md's Combat engagement and AI: "both party members share one
## combat state". Not persisted (fresh "out of combat" on every load, same
## as cooldowns) -- see on_engagement_trigger()/on_hit_taken()/tick_combat_state().
var _in_combat: bool = false
var _time_since_hit_taken: float = 0.0
var _boss_locked: bool = false


## One of DESIGN.md's three ways "combat begins" (you attack, you take a
## hit, or an enemy actively targets you) that ISN'T already "you take a
## hit" (see on_hit_taken(), which covers that one and always re-arms the
## window). Only starts the window if it wasn't already running --
## deliberately a no-op once already in combat, so continuing to attack
## (or being targeted) without ever landing or taking a hit can't keep
## extending it on its own ("do not quietly swap this rule for a simpler
## N seconds since your last attack timer").
func on_engagement_trigger() -> void:
	if not _in_combat:
		_in_combat = true
		_time_since_hit_taken = 0.0


## DESIGN.md's "exits automatically 5 seconds after taking a hit" -- the
## only thing that both starts combat and keeps it going.
func on_hit_taken() -> void:
	_in_combat = true
	_time_since_hit_taken = 0.0


## Boss fights "lock the party in combat for the entire active encounter
## regardless of that 5-second timer" -- nothing calls this yet (no boss
## monsters/encounters exist), but the hook is here for whatever eventually
## starts/ends one. See DESIGN.md's Needs reconciliation.
func set_boss_locked(value: bool) -> void:
	_boss_locked = value
	if value:
		_in_combat = true


func is_in_combat() -> bool:
	return _in_combat


## Call every frame/tick with however much time passed.
func tick_combat_state(delta: float) -> void:
	if not _in_combat or _boss_locked:
		return
	_time_since_hit_taken += delta
	if _time_since_hit_taken >= 5.0:
		_in_combat = false


func to_save_dict() -> Dictionary:
	return {"members": members.map(func(c: Combatant): return c.to_save_dict())}


static func from_save_dict(d: Dictionary) -> PartyState:
	var p := PartyState.new()
	for m in d.get("members", []):
		p.members.append(Combatant.from_save_dict(m))
	return p
