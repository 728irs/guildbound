class_name GuildProgress
extends RefCounted
## Tracks which zones' dungeons the guild has cleared, and what that's
## permanently unlocked -- see DESIGN.md's "Zones, dungeons & gathering".
## A clear is one-time: re-running a cleared zone's dungeon doesn't re-grant
## its reward.

var cleared_zones: Dictionary = {}   # zone id -> true


func has_cleared(zone_id: String) -> bool:
	return cleared_zones.has(zone_id)


## Marks a zone's dungeon as cleared. Safe to call more than once; the
## reward is only ever counted once per zone (see the plot/mine bonuses
## below, which sum over cleared_zones rather than incrementing here).
func clear_zone(zone_id: String) -> void:
	cleared_zones[zone_id] = true


## True if this recipe is currently allowed to run -- i.e. it has no
## requires_zone_clear tag, or the zone it names has been cleared.
func can_use_recipe(recipe_id: String) -> bool:
	var r := GameDB.recipe(recipe_id)
	if not r.has("requires_zone_clear"):
		return true
	return has_cleared(r["requires_zone_clear"])


## Sum of every cleared zone's clear_reward.farming_plots.
func farming_plots_bonus() -> int:
	return _sum_clear_reward_field("farming_plots")


## Sum of every cleared zone's clear_reward.herb_plots.
func herb_plots_bonus() -> int:
	return _sum_clear_reward_field("herb_plots")


## The mine goods (ore ids) opened up by cleared zones, in clear order.
func unlocked_mines() -> Array:
	var mines: Array = []
	for zone_id in cleared_zones:
		var reward: Dictionary = GameDB.zone(zone_id).get("clear_reward", {})
		if reward.has("mine_good"):
			mines.append(reward["mine_good"])
	return mines


func _sum_clear_reward_field(field: String) -> int:
	var total := 0
	for zone_id in cleared_zones:
		var reward: Dictionary = GameDB.zone(zone_id).get("clear_reward", {})
		total += int(reward.get(field, 0))
	return total
