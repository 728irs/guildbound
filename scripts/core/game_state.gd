class_name GameState
extends RefCounted
## One play session: the full roster (everyone recruited, always narratively
## "with you" -- see DESIGN.md's "Party & Formation") plus which members are
## currently fielded for combat. No save/load yet -- runtime only. No guild
## economy here any more; that system is gone along with the idle design.

var roster: Array = []        # Array[Combatant] -- everyone recruited, ever
var active_indices: Array = []   # indices into roster currently fielded (size <= GameDB.active_party_size())


func add_to_roster(c: Combatant) -> void:
	roster.append(c)


## Picks which roster members are in the active combat party. Doesn't touch
## anyone's stats -- full-share XP means bench strength never depends on this.
func set_active(indices: Array) -> void:
	assert(indices.size() <= GameDB.active_party_size(), "active party can't exceed GameDB.active_party_size()")
	for i in indices:
		assert(i >= 0 and i < roster.size(), "active index %s out of range" % i)
	active_indices = indices.duplicate()


func active_party() -> Array:
	return active_indices.map(func(i): return roster[i])


## Builds a Formation from the active party, placing each member by their
## own class's line (front/back) -- see data/classes.json.
func build_formation() -> Formation:
	var f := Formation.new()
	for c in active_party():
		f.add(c, c.line == "front")
	return f


## Full-share XP: every roster member gets the same XP from a battle,
## whether they fought or not -- deliberately, so the bench never falls
## behind. See DESIGN.md's "Party & Formation".
func award_xp_to_roster(amount: int) -> void:
	for c in roster:
		c.gain_xp(amount)
