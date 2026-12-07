class_name QuestState
extends RefCounted
## Phase 19: tracks the party's quest progress (party-shared, same "no
## splitting" spirit as PartyState.gold/crafter_ranks -- there's only one
## party, not one quest log per member). See GameDB.quest_def() for the
## data schema and GameDB._validate_quest() for what's enforced on it.
##
## v1 objective types are "kill" and "reach_level" only -- see
## GameDB.quests' own doc comment for why "collect" isn't here yet.

## quest_id -> int progress so far (kill count; unused/0 for reach_level,
## which has nothing to accumulate -- it's just checked directly against
## party_level whenever asked).
var active: Dictionary = {}
var completed: Array[String] = []


func is_active(quest_id: String) -> bool:
	return active.has(quest_id)


func is_completed(quest_id: String) -> bool:
	return completed.has(quest_id)


## Not yet started, not already completed, meets the level floor, and
## every prerequisite is itself completed.
func is_unlocked(quest_id: String, party_level: int) -> bool:
	if is_active(quest_id) or is_completed(quest_id):
		return false
	var q: Dictionary = GameDB.quest_def(quest_id)
	if party_level < int(q.get("level_min", 1)):
		return false
	for req in q.get("requires", []):
		if not is_completed(String(req)):
			return false
	return true


func start(quest_id: String) -> void:
	active[quest_id] = 0


## Credits a kill against every active quest whose objective is a matching
## "kill" -- in principle more than one active quest can share a
## monster_id, so this doesn't stop at the first match. No-ops for any
## quest not currently active (including completed/not-yet-started ones),
## so progress can never accumulate on a quest you haven't picked up.
func record_kill(monster_id: String) -> void:
	for quest_id in active.keys():
		var objective: Dictionary = GameDB.quest_def(quest_id).get("objective", {})
		if String(objective.get("type", "")) == "kill" and String(objective.get("monster_id", "")) == monster_id:
			active[quest_id] = int(active[quest_id]) + 1


func progress(quest_id: String) -> int:
	return int(active.get(quest_id, 0))


## `party_level` only matters for a reach_level objective -- pass
## whatever's convenient (e.g. -1) when checking a kill-objective quest.
func is_objective_complete(quest_id: String, party_level: int = -1) -> bool:
	if not is_active(quest_id):
		return false
	var objective: Dictionary = GameDB.quest_def(quest_id).get("objective", {})
	match String(objective.get("type", "")):
		"kill":
			return progress(quest_id) >= int(objective["count"])
		"reach_level":
			return party_level >= int(objective["level"])
		_:
			return false


## Moves a finished quest from active to completed and hands back its
## rewards dict ({"xp"?, "gold"?}) for the caller to actually apply --
## same division of labor as PartyState.craft() handing back a bool and
## leaving the actual equip() to itself, not this class reaching into
## Combatant/PartyState state it doesn't own. Returns {} (and no state
## change) if the objective isn't actually complete yet.
func turn_in(quest_id: String, party_level: int = -1) -> Dictionary:
	if not is_objective_complete(quest_id, party_level):
		return {}
	active.erase(quest_id)
	completed.append(quest_id)
	return GameDB.quest_def(quest_id).get("rewards", {})


func to_save_dict() -> Dictionary:
	return {"active": active, "completed": completed}


static func from_save_dict(d: Dictionary) -> QuestState:
	var q := QuestState.new()
	q.active = d.get("active", {})
	q.completed.assign(d.get("completed", []))
	return q
