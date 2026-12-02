class_name Formation
extends RefCounted
## One side of a battle: a front line and a back line, each capped at
## GameDB.front_slots()/back_slots() (3 and 3 by default -- a 6-slot grid
## that a 5-person party doesn't fully fill, see DESIGN.md's "Party &
## Formation"). Melee can't reach the back line while anyone on the front
## line is still standing (see CombatEngine). Each member can additionally
## have a minion (see set_minion/living_minion_of) that takes hits meant
## for it until the minion itself falls.

var front: Array = []     # Array[Combatant]
var back: Array = []      # Array[Combatant]
var minions: Dictionary = {}   # owner Combatant -> minion Combatant


func core_count() -> int:
	return front.size() + back.size()


func add(member: Combatant, to_front: bool) -> void:
	if to_front:
		assert(front.size() < GameDB.front_slots(), "front line is full (%d slots)" % GameDB.front_slots())
		front.append(member)
	else:
		assert(back.size() < GameDB.back_slots(), "back line is full (%d slots)" % GameDB.back_slots())
		back.append(member)


func all_members() -> Array:
	return front + back


func living(members: Array) -> Array:
	return members.filter(func(m): return m.is_alive())


func living_front() -> Array:
	return living(front)


func living_back() -> Array:
	return living(back)


func living_all() -> Array:
	return living(all_members())


func is_wiped() -> bool:
	return living_all().is_empty()


## Valid melee/ranged-physical targets on this side from an attacker's
## perspective: the front line while anyone's still up there, otherwise
## whoever's left in back. Magic ignores this (see CombatEngine).
func reachable_targets() -> Array:
	var f := living_front()
	return f if not f.is_empty() else living_back()


## Assigns (or replaces) `owner`'s minion. Only one at a time -- summoning
## a new one while the old one's still up isn't exposed by CombatEngine.
func set_minion(owner: Combatant, minion: Combatant) -> void:
	minions[owner] = minion


## `owner`'s minion if it's still alive, else null -- a dead minion no
## longer shields its owner, but stays in `minions` as a harmless leftover
## (it's never targetable again once its owner can't be targeted either).
func living_minion_of(owner: Combatant) -> Combatant:
	var m: Combatant = minions.get(owner)
	return m if m != null and m.is_alive() else null
