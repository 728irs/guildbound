class_name GuildEconomy
extends RefCounted
## The guild's shared production floor: a stockpile of goods, a gold
## balance, and the stations currently staffed across all five wings.
## Party loot aside, this is the other half of the game's income --
## see DESIGN.md's "The Guild & its wings".

var stockpile: Dictionary = {}       # good id -> count
var gold: int = 0
var stations: Array = []             # Array[ProductionStation]
var sell_enabled: Dictionary = {}    # good id -> bool, default true (sell surplus)
var progress: GuildProgress = null   # optional; when set, gates requires_zone_clear recipes


func _init(p_progress: GuildProgress = null) -> void:
	progress = p_progress
	# Equippable gear defaults to NOT auto-selling -- the whole point of
	# crafting a Longsword is to wear it, not liquidate it the instant it's
	# finished. Anything else (raw materials, food, ammo) keeps auto-selling.
	GameDB.ensure_loaded()
	for id in GameDB.recipes:
		if GameDB.recipe(id).has("equip"):
			sell_enabled[id] = false


## Returns null (no station created) if the recipe is locked behind a zone
## clear that hasn't happened yet -- see GuildProgress.can_use_recipe(). With
## no progress tracker attached, nothing is gated.
func assign(wing_id: String, recipe_id: String) -> ProductionStation:
	if progress and not progress.can_use_recipe(recipe_id):
		return null
	var s := ProductionStation.new(wing_id, recipe_id)
	stations.append(s)
	return s


func unassign(station: ProductionStation) -> void:
	stations.erase(station)


func tick(dt: float) -> void:
	for s in stations:
		s.advance(dt, stockpile)
	_auto_sell()


## Sells everything in stock that no currently-assigned station needs as an
## input -- goods that feed a running recipe are kept, everything else is
## surplus and converts straight to gold. A real "reserve N for myself"
## setting can replace this heuristic once there's a crafting UI.
func _auto_sell() -> void:
	var needed_as_input: Dictionary = {}
	for s in stations:
		for input_id in GameDB.recipe(s.recipe_id).get("inputs", {}):
			needed_as_input[input_id] = true
	for good_id in stockpile.keys().duplicate():
		if needed_as_input.has(good_id) or not sell_enabled.get(good_id, true):
			continue
		var amount: int = stockpile[good_id]
		if amount <= 0:
			continue
		gold += amount * int(GameDB.good(good_id)["sell_price"])
		stockpile[good_id] = 0
