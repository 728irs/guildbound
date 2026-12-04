class_name PartyState
extends RefCounted
## The player's roster: `members` is the permanent party (what gets
## saved), `guests` are temporary additions for story-driven encounters --
## additive, never saved, and don't disrupt the real party. See DESIGN.md's
## Cast/Factions section.

var members: Array[Combatant] = []
var guests: Array[Combatant] = []


func add_guest(c: Combatant) -> void:
	guests.append(c)


func clear_guests() -> void:
	guests.clear()


func to_save_dict() -> Dictionary:
	return {"members": members.map(func(c: Combatant): return c.to_save_dict())}


static func from_save_dict(d: Dictionary) -> PartyState:
	var p := PartyState.new()
	for m in d.get("members", []):
		p.members.append(Combatant.from_save_dict(m))
	return p
