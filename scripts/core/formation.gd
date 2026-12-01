class_name Formation
extends RefCounted
## One side of a battle: a front line and a back line. Up to 6 members
## total (see GameDB.active_party_size()) -- melee can't reach the back line
## while anyone on the front line is still standing (see CombatEngine).

var front: Array = []     # Array[Combatant]
var back: Array = []      # Array[Combatant]


func core_count() -> int:
	return front.size() + back.size()


func add(member: Combatant, to_front: bool) -> void:
	if to_front:
		front.append(member)
	else:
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
