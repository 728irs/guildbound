class_name SaveSystem
extends RefCounted
## Persists the player's permanent party (PartyState.members) to disk as
## plain JSON. Guest party members are never written -- see PartyState.

const SAVE_PATH := "user://save.json"


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func save_party(party: PartyState) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(party.to_save_dict()))
	file.close()


static func load_party() -> PartyState:
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return PartyState.from_save_dict(parsed if parsed is Dictionary else {})
