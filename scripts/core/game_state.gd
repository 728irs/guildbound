class_name GameState
extends RefCounted
## Everything a play session needs: the roster, the guild's economy/
## progress/larder, and the mission-boundary helpers (heal_party,
## award_kill) that stitch battle results back into guild state. Runtime
## only -- there's no save/load yet, so this doesn't survive closing the
## game (see README's "Not built yet").

var party: Array = []          # Array[Combatant], up to party_slots()
var economy: GuildEconomy
var progress: GuildProgress
var larder: Larder
var on_mission := false        # true while the whole party is away fighting


func _init() -> void:
	progress = GuildProgress.new()
	economy = GuildEconomy.new(progress)
	larder = Larder.new()


func party_slots() -> int:
	return int(GameDB.progression["party"]["core_slots"])


func is_party_full() -> bool:
	return party.size() >= party_slots()


func has_class(class_id: String) -> bool:
	for m in party:
		if m.class_id == class_id:
			return true
	return false


## One of each class, by design (DESIGN.md's Classes section) -- there's no
## recruitment story yet, so party setup just lets the player add classes
## one at a time; since party_slots() equals the class count, that always
## ends with the whole roster recruited.
func recruit(class_id: String) -> Combatant:
	assert(not is_party_full(), "GameState.recruit: party is already full")
	assert(not has_class(class_id), "GameState.recruit: already have a %s" % class_id)
	var m := Combatant.from_class(class_id, 1)
	party.append(m)
	return m


func build_formation() -> Formation:
	var f := Formation.new()
	for m in party:
		f.add(m)
	return f


## Ticks the village's passive systems by dt seconds -- call this once a
## frame while the player is on the Village screen (not mid-mission).
func tick_village(dt: float) -> void:
	economy.tick(dt)
	larder.tick(dt, party.size())
	larder.apply_to(build_formation())


## Full reset between missions -- there's no persistent injury/recovery
## economy yet (see DESIGN.md's Open Questions), and without this a wipe
## would leave no way to field a working party again. Revives the dead too.
func heal_party() -> void:
	for m in party:
		if not m.is_alive():
			m.revive(1.0)
		m.current_hp = m.max_hp()
		m.resource_current = 0
		m.shield = 0
		m.taunted_by = null


## Scales a lair encounter's rolled pack size to how many party members
## you've actually got, so a half-recruited roster doesn't get buried by a
## pack sized for the full 10 (and, if the roster ever shrinks below 10 for
## some other reason later -- injury, desertion, whatever -- fights scale
## down with it too). Zone data's own pack ranges are tuned assuming a full
## roster; this is a multiplier on top of that, not a replacement for it.
## Always at least 1, even with an empty roster.
func scaled_enemy_count(base_pack_size: int) -> int:
	var scaled := int(round(float(base_pack_size) * float(party.size()) / float(party_slots())))
	return maxi(1, scaled)


## Every good in the stockpile that fits `slot` (weapon/armor/accessory)
## and has at least 1 unit available to equip right now. For UI population --
## doesn't account for a specific member's own currently-equipped item (the
## caller adds that back in if it's not already in this list).
func available_gear_for_slot(slot: String) -> Array:
	var ids: Array = []
	for good_id in economy.stockpile:
		if economy.stockpile[good_id] <= 0:
			continue
		if not GameDB.recipes.has(good_id):
			continue
		if GameDB.recipe(good_id).get("equip", {}).get("slot", "") == slot:
			ids.append(good_id)
	return ids


## Equips `good_id` into whichever slot it belongs to, pulling it from the
## stockpile (returning whatever was already in that slot there first, if
## anything). Fails -- stockpile and equipment both untouched -- if the
## good isn't equippable or there's none in stock. Equipping something
## that's already equipped there is a harmless no-op.
func equip_item(member: Combatant, good_id: String) -> bool:
	var eq: Dictionary = GameDB.recipe(good_id).get("equip", {})
	var slot: String = eq.get("slot", "")
	if slot == "":
		return false
	if member.equipped.get(slot, "") == good_id:
		return true
	if economy.stockpile.get(good_id, 0) < 1:
		return false
	unequip_item(member, slot)
	economy.stockpile[good_id] -= 1
	member.equipped[slot] = good_id
	return true


## Clears `slot` and returns whatever was equipped there to the stockpile.
## A no-op if the slot was already empty.
func unequip_item(member: Combatant, slot: String) -> void:
	if not member.equipped.has(slot):
		return
	var old_id: String = member.equipped[slot]
	economy.stockpile[old_id] = economy.stockpile.get(old_id, 0) + 1
	member.equipped.erase(slot)


## Pays out one defeated enemy's xp (to every living party member) and
## rolls its loot into the guild stockpile. Idempotent -- safe to call more
## than once for the same enemy, it only ever pays out the first time.
func award_kill(enemy: Combatant, rng: RandomNumberGenerator) -> Dictionary:
	if enemy.xp_awarded:
		return {}
	enemy.xp_awarded = true
	for m in party:
		if m.is_alive():
			m.gain_xp(enemy.xp_yield)
	var loot := GameDB.roll_loot({"loot": enemy.loot_table}, rng)
	for good_id in loot:
		economy.stockpile[good_id] = economy.stockpile.get(good_id, 0) + loot[good_id]
	return {"xp": enemy.xp_yield, "loot": loot}
