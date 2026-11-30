class_name Larder
extends RefCounted
## The Tavern's food slots -- see DESIGN.md's "The Larder". Each slot holds a
## cooked dish and a stock count; while a slot has stock, every party member
## gets that dish's passive_effect. The whole roster draws from each
## occupied slot at once: `food_consumed_per_hour_per_member` units per
## member per hour (data/progression.json), independently per slot.

var slot_count: int
var slots: Array = []   # Array[Dictionary]; {} means empty, else {"food_id": String, "stock": float}


func _init(p_slot_count: int = -1) -> void:
	GameDB.ensure_loaded()
	slot_count = p_slot_count if p_slot_count > 0 else int(GameDB.progression["tavern"]["food_slots_base"])
	slots.resize(slot_count)
	for i in range(slot_count):
		slots[i] = {}


func set_slot(index: int, food_id: String, stock: float) -> void:
	assert(index >= 0 and index < slot_count, "Larder: slot index out of range")
	assert(GameDB.recipes.has(food_id), "Larder: %s isn't a cooked dish" % food_id)
	slots[index] = {"food_id": food_id, "stock": stock}


func clear_slot(index: int) -> void:
	slots[index] = {}


## Advances by dt_seconds of game time, draining each occupied slot by
## `food_consumed_per_hour_per_member * member_count` units per hour. A slot
## that runs dry empties itself immediately (its bonus stops that instant,
## not at the next tick).
func tick(dt_seconds: float, member_count: int) -> void:
	var per_hour: float = GameDB.progression["tavern"]["food_consumed_per_hour_per_member"]
	var consumed := per_hour * member_count * (dt_seconds / 3600.0)
	for i in range(slot_count):
		if slots[i].is_empty():
			continue
		slots[i]["stock"] -= consumed
		if slots[i]["stock"] <= 0:
			slots[i] = {}


## Every occupied slot's passive_effect, summed into one bonus table (stat
## id, or "all", -> total percent) -- see Combatant.stat().
func active_bonuses() -> Dictionary:
	var totals := {}
	for slot in slots:
		if slot.is_empty():
			continue
		var effect: Dictionary = GameDB.recipe(slot["food_id"]).get("passive_effect", {})
		if effect.is_empty():
			continue
		var stat_key: String = effect["stat"]
		totals[stat_key] = totals.get(stat_key, 0.0) + float(effect["percent"])
	return totals


## Pushes the current bonus table onto every living member of a formation.
## Call this once whenever the Larder's contents change (a slot filled,
## emptied, or drained by tick()) so Combatant.stat() stays in sync.
func apply_to(formation: Formation) -> void:
	var bonuses := active_bonuses()
	for member in formation.living_all():
		member.food_bonus_pct = bonuses
