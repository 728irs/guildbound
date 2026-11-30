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


## Advances by dt seconds, pulling inputs from and adding output to the shared
## stockpile. Returns how many units it actually produced. If a cycle finishes
## but the inputs it needs aren't in stock, it stalls -- progress is capped at
## one cycle's length rather than piling up while waiting.
func advance(dt: float, stockpile: Dictionary) -> int:
	var recipe := GameDB.recipe(recipe_id)
	var seconds: float = recipe["seconds"]
	progress += dt
	var produced := 0
	while progress >= seconds:
		if not _consume_inputs(recipe, stockpile):
			progress = minf(progress, seconds)
			break
		stockpile[recipe_id] = stockpile.get(recipe_id, 0) + 1
		produced += 1
		progress -= seconds
	return produced


func _consume_inputs(recipe: Dictionary, stockpile: Dictionary) -> bool:
	var inputs: Dictionary = recipe.get("inputs", {})
	for input_id in inputs:
		if stockpile.get(input_id, 0) < int(inputs[input_id]):
			return false
	for input_id in inputs:
		stockpile[input_id] -= int(inputs[input_id])
	return true
