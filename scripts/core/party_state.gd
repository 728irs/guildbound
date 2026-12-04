class_name PartyState
extends RefCounted
## The player's roster: exactly two permanent members, player-created
## character plus the one fixed story companion -- see DESIGN.md's Cast
## section. Fixed at two, period; no guest/temporary slots.

var members: Array[Combatant] = []


func to_save_dict() -> Dictionary:
	return {"members": members.map(func(c: Combatant): return c.to_save_dict())}


static func from_save_dict(d: Dictionary) -> PartyState:
	var p := PartyState.new()
	for m in d.get("members", []):
		p.members.append(Combatant.from_save_dict(m))
	return p
