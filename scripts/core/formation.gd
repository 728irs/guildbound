class_name Formation
extends RefCounted
## One side of a battle: a front line, a back line, and summon slots that sit
## alongside whichever line summoned them. Up to 6 members across front+back;
## summons are extra and don't count against that cap.

var front: Array = []     # Array[Combatant]
var back: Array = []      # Array[Combatant]
var summons: Array = []   # Array[Combatant]


func core_count() -> int:
	return front.size() + back.size()


func add(member: Combatant) -> void:
	if member.line == "front":
		front.append(member)
	else:
		back.append(member)


func add_summon(pet: Combatant) -> void:
	pet.is_pet = true
	summons.append(pet)


func all_members() -> Array:
	return front + back + summons


func living(members: Array) -> Array:
	return members.filter(func(m): return m.is_alive())


func living_front() -> Array:
	return living(front)


func living_back() -> Array:
	return living(back)


func living_summons() -> Array:
	return living(summons)


func living_all() -> Array:
	return living(all_members())


func is_wiped() -> bool:
	return living_all().is_empty()
