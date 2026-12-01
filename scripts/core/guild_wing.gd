class_name ProductionStation
extends RefCounted
## One worker assigned to one wing recipe. Melvor-style passive skilling:
## it produces on its own timer whether anyone's watching or not.

var wing_id: String
var recipe_id: String
var progress: float = 0.0


func _init(p_wing_id: String, p_recipe_id: String) -> void:
	wing_id = p_wing_id
	recipe_id = p_recipe_id


## Advances by dt seconds, pulling inputs (and, if the recipe has a gold_cost,
## gold) from the economy and adding output to its stockpile. Returns how many
## units it actually produced. If a cycle finishes but the inputs or gold it
## needs aren't available, it stalls -- progress is capped at one cycle's
## length rather than piling up while waiting.
func advance(dt: float, economy: GuildEconomy) -> int:
	var recipe := GameDB.recipe(recipe_id)
	var seconds: float = recipe["seconds"]
	progress += dt
	var produced := 0
	while progress >= seconds:
		if not _consume_cost(recipe, economy):
			progress = minf(progress, seconds)
			break
		economy.stockpile[recipe_id] = economy.stockpile.get(recipe_id, 0) + 1
		produced += 1
		progress -= seconds
	return produced


func _consume_cost(recipe: Dictionary, economy: GuildEconomy) -> bool:
	var inputs: Dictionary = recipe.get("inputs", {})
	var gold_cost: int = int(recipe.get("gold_cost", 0))
	if economy.gold < gold_cost:
		return false
	for input_id in inputs:
		if economy.stockpile.get(input_id, 0) < int(inputs[input_id]):
			return false
	economy.gold -= gold_cost
	for input_id in inputs:
		economy.stockpile[input_id] -= int(inputs[input_id])
	return true
