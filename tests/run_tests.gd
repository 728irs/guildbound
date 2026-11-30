extends SceneTree
## Headless tests:  godot --headless --path . --script res://tests/run_tests.gd

var _failures := 0
var _count := 0


func _init() -> void:
	GameDB.ensure_loaded()
	for m in get_method_list():
		if String(m["name"]).begins_with("test_"):
			call(m["name"])
	print("\n%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_count += 1
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _rng(seed_value := 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func test_data_is_consistent() -> void:
	var errors := GameDB.validate()
	for e in errors:
		print("  data: ", e)
	check(errors.is_empty(), "data validation")
	check(GameDB.classes.size() == 10, "ten classes")
	check(GameDB.wings.size() == 6, "six guild wings")
	var fronts := 0
	var backs := 0
	for c in GameDB.classes.values():
		if c["line"] == "front":
			fronts += 1
		else:
			backs += 1
	check(fronts == 5 and backs == 5, "five front-line and five back-line classes")


func test_xp_curve_matches_melvor_shape() -> void:
	check(GameDB.level_cap() == 99, "level cap is 99")
	check(GameDB.xp_to_reach(1) == 0, "level 1 needs 0 xp")
	var early_gap := GameDB.xp_to_reach(2) - GameDB.xp_to_reach(1)
	var late_gap := GameDB.xp_to_reach(99) - GameDB.xp_to_reach(98)
	check(early_gap > 0 and early_gap < 200, "level 2 is reachable almost immediately")
	check(late_gap > early_gap * 1000, "the last level costs orders of magnitude more than the first")
	var prev := -1
	for level in range(1, GameDB.level_cap() + 1):
		var xp := GameDB.xp_to_reach(level)
		check(xp > prev, "xp curve is strictly increasing at level %d" % level)
		prev = xp
	check(GameDB.level_for_xp(0) == 1, "0 xp is level 1")
	check(GameDB.level_for_xp(GameDB.xp_to_reach(50)) == 50, "level_for_xp inverts xp_to_reach at 50")
	check(GameDB.level_for_xp(GameDB.xp_to_reach(50) - 1) == 49, "one xp short of 50 is still 49")


func test_stat_growth_with_level() -> void:
	var lo := Combatant.from_class("warrior", 1)
	var hi := Combatant.from_class("warrior", 50)
	check(hi.max_hp() > lo.max_hp() * 3, "a level 50 Warrior has much more HP than a level 1 Warrior")
	check(lo.current_hp == lo.max_hp(), "a fresh combatant starts at full HP")


func test_formation_targeting_front_before_back() -> void:
	var enemies := Formation.new()
	var front_mob := Combatant.monster("Front Mob", {"hp": 10, "atk": 1, "def": 0, "mag": 0, "mdf": 0, "spe": 1}, 1, "front")
	var back_mob := Combatant.monster("Back Mob", {"hp": 10, "atk": 1, "def": 0, "mag": 0, "mdf": 0, "spe": 1}, 1, "back")
	enemies.add(front_mob)
	enemies.add(back_mob)

	var party := Formation.new()
	var warrior := Combatant.from_class("warrior", 20)
	warrior.gambits = [Gambit.always("slash")]
	party.add(warrior)

	var engine := CombatEngine.new(party, enemies, _rng())
	# One hit's worth of time: the melee Warrior must hit the front mob, never the back one.
	engine.step(warrior.attack_interval())
	check(not front_mob.is_alive() or front_mob.current_hp < front_mob.max_hp(), "front mob was targeted first")
	check(back_mob.current_hp == back_mob.max_hp(), "back mob is untouched while the front line is up")

	front_mob.current_hp = 0
	engine.step(warrior.attack_interval())
	check(back_mob.current_hp < back_mob.max_hp(), "melee reaches the back line once the front line is empty")


func test_gambit_priority_order_top_rule_wins() -> void:
	var party := Formation.new()
	var warrior := Combatant.from_class("warrior", 10)
	warrior.resource_current = warrior.resource_max   # Reckoning is affordable
	warrior.gambits = [
		Gambit.when_resource_at_least(100, "reckoning"),
		Gambit.always("slash"),
	]
	party.add(warrior)
	var enemies := Formation.new()
	var mob := Combatant.monster("Mob", {"hp": 200, "atk": 1, "def": 0, "mag": 0, "mdf": 0, "spe": 1}, 1)
	enemies.add(mob)

	var engine := CombatEngine.new(party, enemies, _rng())
	engine.step(warrior.attack_interval())
	check(warrior.resource_current == 0, "the first matching rule (Reckoning) fired and spent the full Valor bar")

	warrior.resource_current = 0
	engine.step(warrior.attack_interval())
	check(mob.current_hp < mob.max_hp(), "once Reckoning's condition no longer matches, the fallback Slash fires instead")


func test_guardian_taunt_redirects_attack() -> void:
	var party := Formation.new()
	var guardian := Combatant.from_class("guardian", 30)
	var mage := Combatant.from_class("mage", 10)
	guardian.gambits = [Gambit.always("taunt")]
	mage.gambits = [Gambit.always("firebolt")]
	party.add(guardian)
	party.add(mage)

	var enemies := Formation.new()
	# Deliberately slower than the Guardian (spe 0) so it can't act within
	# the same step() call that resolves the Guardian's Taunt.
	var mob := Combatant.monster("Mob", {"hp": 200, "atk": 15, "def": 0, "mag": 0, "mdf": 0, "spe": 0}, 1, "front")
	mob.gambits = [Gambit.always("attack")]
	enemies.add(mob)

	var engine := CombatEngine.new(party, enemies, _rng())
	engine.step(guardian.attack_interval())
	check(mob.taunted_by == guardian, "Taunt marks the enemy to target the Guardian next")

	var hp_before := guardian.current_hp
	engine.step(mob.attack_interval())
	check(guardian.current_hp < hp_before, "the taunted enemy's attack actually landed on the Guardian")


func test_cleric_heal_targets_lowest_hp_ally() -> void:
	var party := Formation.new()
	var cleric := Combatant.from_class("cleric", 20)
	var warrior := Combatant.from_class("warrior", 20)
	var guardian := Combatant.from_class("guardian", 20)
	cleric.gambits = [Gambit.always("mend")]
	party.add(cleric)
	party.add(warrior)
	party.add(guardian)
	warrior.current_hp = 1
	guardian.current_hp = guardian.max_hp() - 1

	var enemies := Formation.new()
	enemies.add(Combatant.monster("Dummy", {"hp": 999, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1}))

	var engine := CombatEngine.new(party, enemies, _rng())
	engine.step(cleric.attack_interval())
	check(warrior.current_hp > 1, "Mend healed the lowest-HP ally (the Warrior), not the Guardian")


func test_cleric_revival_only_targets_the_dead() -> void:
	var party := Formation.new()
	var cleric := Combatant.from_class("cleric", 20)
	var warrior := Combatant.from_class("warrior", 20)
	cleric.gambits = [Gambit.always("revival")]
	cleric.resource_current = cleric.resource_max
	party.add(cleric)
	party.add(warrior)
	warrior.current_hp = 0

	var enemies := Formation.new()
	enemies.add(Combatant.monster("Dummy", {"hp": 999, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1}))

	var engine := CombatEngine.new(party, enemies, _rng())
	engine.step(cleric.attack_interval())
	check(warrior.is_alive(), "Revival brought the dead Warrior back up")


func test_berserker_deals_more_damage_at_low_hp() -> void:
	var full_hp_berserker := Combatant.from_class("berserker", 30)
	full_hp_berserker.gambits = [Gambit.always("cleave")]
	var enemies_a := Formation.new()
	var mob_a := Combatant.monster("Punching Bag", {"hp": 10000, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1})
	enemies_a.add(mob_a)
	var engine_a := CombatEngine.new(_solo_formation(full_hp_berserker), enemies_a, _rng())
	engine_a.step(full_hp_berserker.attack_interval())
	var full_hp_damage := mob_a.max_hp() - mob_a.current_hp

	var low_hp_berserker := Combatant.from_class("berserker", 30)
	low_hp_berserker.current_hp = 1
	low_hp_berserker.gambits = [Gambit.always("cleave")]
	var enemies_b := Formation.new()
	var mob_b := Combatant.monster("Punching Bag", {"hp": 10000, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1})
	enemies_b.add(mob_b)
	var engine_b := CombatEngine.new(_solo_formation(low_hp_berserker), enemies_b, _rng())
	engine_b.step(low_hp_berserker.attack_interval())
	var low_hp_damage := mob_b.max_hp() - mob_b.current_hp

	check(low_hp_damage > full_hp_damage, "a near-dead Berserker hits harder than a full-HP one")


func _solo_formation(member: Combatant) -> Formation:
	var f := Formation.new()
	f.add(member)
	return f


func test_engineer_summon_is_one_per_member() -> void:
	var party := Formation.new()
	var engineer := Combatant.from_class("engineer", 20)
	engineer.gambits = [Gambit.always("deploy_turret")]
	party.add(engineer)
	var enemies := Formation.new()
	enemies.add(Combatant.monster("Dummy", {"hp": 999, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1}))

	var engine := CombatEngine.new(party, enemies, _rng())
	for i in range(5):
		engine.step(engineer.attack_interval())
	check(party.living_summons().size() == 1, "repeated deploy attempts never give one member more than one living pet")

	party.summons[0].current_hp = 0
	engine.step(engineer.attack_interval())
	check(party.living_summons().size() == 1, "once the old pet dies, the Engineer can deploy a fresh one")
	check(party.summons.size() == 2, "the fresh pet is a new instance, not the old one revived")
	check(party.living_summons()[0].owner == engineer, "the new pet is owned by the Engineer that deployed it")


func test_full_party_beats_a_single_weak_monster() -> void:
	var party := Formation.new()
	for class_id in ["warrior", "guardian", "cleric", "mage", "ranger", "monk"]:
		var m := Combatant.from_class(class_id, 15)
		m.gambits = [Gambit.always(GameDB.class_def(class_id)["skills"][0]["id"])]
		party.add(m)

	var enemies := Formation.new()
	enemies.add(Combatant.monster("Weak Slime", {"hp": 20, "atk": 1, "def": 0, "mag": 0, "mdf": 0, "spe": 5}))

	var engine := CombatEngine.new(party, enemies, _rng())
	var seconds := 0.0
	while not engine.is_over() and seconds < 120.0:
		engine.step(1.0)
		seconds += 1.0
	check(engine.is_over(), "the fight actually ends within a reasonable time")
	check(not party.is_wiped(), "a full level-15 party beats a single weak monster")


func test_guild_economy_sells_surplus_for_gold() -> void:
	var econ := GuildEconomy.new()
	econ.assign("farming", "wheat")
	econ.tick(30.0)
	check(econ.gold > 0, "an idle Farming worker on Wheat earns gold over time with nobody watching")
	check(econ.stockpile.get("wheat", 0) == 0, "sold surplus doesn't pile up in the stockpile")


func test_guild_economy_keeps_inputs_needed_downstream() -> void:
	var econ := GuildEconomy.new()
	econ.assign("farming", "wheat")
	econ.assign("farming", "ration")
	econ.tick(60.0)
	check(econ.stockpile.get("wheat", 0) > 0, "surplus wheat feeding Ration is kept in stock rather than sold off")
	check(econ.stockpile.get("ration", 0) == 0, "finished Ration itself still sells rather than piling up")
	check(econ.gold > 0, "Ration sells for gold once wheat feeds it")


func test_goods_registry_merges_recipes_and_loot() -> void:
	check(GameDB.good("wheat")["sell_price"] == 1, "a recipe-produced good resolves through good()")
	check(GameDB.good("wolf_meat")["sell_price"] == 4, "a loot-only good (no producing recipe) also resolves through good()")
	check(not GameDB.recipes.has("wolf_meat"), "wolf_meat really has no production recipe -- it only ever comes from combat loot")


func test_zone_has_a_dungeon_and_clear_reward() -> void:
	var z := GameDB.zone("wolfsedge_woods")
	check(z["level_range"][0] == 1 and z["level_range"][1] == 10, "Wolfsedge Woods is levels 1-10")
	check(z["dungeon"]["boss"]["name"] == "Alpha Wolf", "the zone's dungeon has a named boss")
	var reward: Dictionary = z["clear_reward"]
	check(reward["mine_good"] == "iron_ore", "clearing the dungeon opens an iron ore mine")
	check(reward["farming_plots"] == 1 and reward["herb_plots"] == 1, "clearing the dungeon grants both plot bonuses")


func test_guild_progress_gates_recipes_until_zone_cleared() -> void:
	var progress := GuildProgress.new()
	check(not progress.can_use_recipe("iron_ore"), "Iron Ore is locked before the zone is cleared")
	check(progress.can_use_recipe("wheat"), "an ungated recipe is always usable")
	progress.clear_zone("wolfsedge_woods")
	check(progress.can_use_recipe("iron_ore"), "Iron Ore unlocks once Wolfsedge Woods is cleared")
	check(progress.can_use_recipe("wild_herb"), "Wild Herb unlocks on the same clear")


func test_guild_progress_aggregates_plot_bonuses() -> void:
	var progress := GuildProgress.new()
	check(progress.farming_plots_bonus() == 0 and progress.herb_plots_bonus() == 0, "no bonus plots before any zone is cleared")
	progress.clear_zone("wolfsedge_woods")
	check(progress.farming_plots_bonus() == 1, "clearing Wolfsedge Woods grants +1 farming plot")
	check(progress.herb_plots_bonus() == 1, "clearing Wolfsedge Woods grants +1 herb plot")
	check(progress.unlocked_mines() == ["iron_ore"], "clearing it also lists the iron ore mine as unlocked")


func test_guild_economy_respects_the_zone_gate() -> void:
	var progress := GuildProgress.new()
	var econ := GuildEconomy.new(progress)
	check(econ.assign("blacksmithing", "iron_ore") == null, "assigning a locked recipe is refused")
	check(econ.stations.is_empty(), "no station was created for the locked assignment")
	progress.clear_zone("wolfsedge_woods")
	var station := econ.assign("blacksmithing", "iron_ore")
	check(station != null, "the same assignment succeeds once the zone is cleared")
	check(econ.stations.size() == 1, "the successful assignment actually registered a station")


func test_guild_economy_without_progress_tracker_ignores_the_gate() -> void:
	var econ := GuildEconomy.new()
	check(econ.assign("blacksmithing", "iron_ore") != null, "with no GuildProgress attached, gated recipes are simply unrestricted")


func test_larder_grants_passive_bonus_while_stocked() -> void:
	var warrior := Combatant.from_class("warrior", 50)
	var baseline_def := warrior.stat("def")
	var party := Formation.new()
	party.add(warrior)
	var larder := Larder.new(1)
	larder.set_slot(0, "baked_potato", 100.0)
	larder.apply_to(party)
	check(warrior.stat("def") > baseline_def, "a stocked Baked Potato slot raises every party member's Defense")


func test_feast_bonus_applies_to_every_stat() -> void:
	var mage := Combatant.from_class("mage", 50)
	var baseline_mag := mage.stat("mag")
	var baseline_spe := mage.stat("spe")
	var party := Formation.new()
	party.add(mage)
	var larder := Larder.new(1)
	larder.set_slot(0, "feast", 100.0)
	larder.apply_to(party)
	check(mage.stat("mag") > baseline_mag, "Feast's all-stat bonus raises Magic Attack")
	check(mage.stat("spe") > baseline_spe, "Feast's all-stat bonus raises Speed too")


func test_larder_depletes_with_consumption_and_bonus_stops() -> void:
	var larder := Larder.new(1)
	larder.set_slot(0, "bread", 6.0)
	check(not larder.active_bonuses().is_empty(), "a freshly stocked slot grants its bonus")
	larder.tick(3600.0, 6)   # 1 hour, 6-member roster, 1 unit/hour/member => 6 consumed
	check(larder.slots[0].is_empty(), "6 units feeds a 6-member roster for exactly one hour before running dry")
	check(larder.active_bonuses().is_empty(), "an empty slot grants no bonus")


func test_larder_partial_consumption_leaves_remaining_stock() -> void:
	var larder := Larder.new(1)
	larder.set_slot(0, "bread", 10.0)
	larder.tick(3600.0, 2)   # 1 hour, 2 members => 2 units consumed
	check(not larder.slots[0].is_empty(), "stock remains after a partial draw")
	check(absf(larder.slots[0]["stock"] - 8.0) < 0.001, "exactly 2 units were drawn for a 2-member roster over 1 hour")


func test_zone_monster_pool_has_four_weighted_entries() -> void:
	var monsters: Array = GameDB.zone("wolfsedge_woods")["monsters"]
	check(monsters.size() == 4, "Wolfsedge Woods has four regular monster types")
	var total_weight := 0
	var levels: Array = []
	for m in monsters:
		total_weight += int(m["weight"])
		levels.append(int(m["level"]))
	check(total_weight == 100, "weights add up to a clean 100 for easy percentage reasoning")
	check(levels == [1, 3, 6, 9], "monster levels climb across the zone's 1-10 range")


func test_roll_monster_respects_weights() -> void:
	var rng := _rng(7)
	var counts := {}
	var rolls := 4000
	for i in range(rolls):
		var m := GameDB.roll_monster("wolfsedge_woods", rng)
		counts[m["id"]] = counts.get(m["id"], 0) + 1
	# Brush Rat is weight 30/100 -- expect ~30%, allow a generous band since
	# this is a statistical check, not an exact one.
	var brush_rat_share := float(counts.get("brush_rat", 0)) / rolls
	check(brush_rat_share > 0.22 and brush_rat_share < 0.38, "Brush Rat's ~30%% weight shows up roughly in 4000 rolls (got %.2f)" % brush_rat_share)
	check(counts.size() == 4, "all four monster types turned up across 4000 rolls")


func test_roll_pack_size_stays_within_declared_range() -> void:
	var rng := _rng(3)
	var brush_rat: Dictionary = GameDB.zone("wolfsedge_woods")["monsters"][0]
	for i in range(200):
		var pack := GameDB.roll_pack_size(brush_rat, rng)
		check(pack >= 2 and pack <= 4, "Brush Rat's pack size (%d) stays within its declared 2-4 range" % pack)


func test_roll_loot_respects_chance_and_range() -> void:
	var rng := _rng(5)
	var timber_wolf: Dictionary = GameDB.zone("wolfsedge_woods")["monsters"][3]
	var saw_wolf_meat := false
	var saw_no_pelt := false
	for i in range(300):
		var drops := GameDB.roll_loot(timber_wolf, rng)
		if drops.has("wolf_meat"):
			saw_wolf_meat = true
			check(drops["wolf_meat"] >= 2 and drops["wolf_meat"] <= 3, "Wolf Meat quantity stays within its declared 2-3 range")
		if not drops.has("wolf_pelt"):
			saw_no_pelt = true
	check(saw_wolf_meat, "Wolf Meat (70%% chance) dropped at least once in 300 rolls")
	check(saw_no_pelt, "Wolf Pelt (35%% chance) also failed to drop at least once in 300 rolls")


func test_roll_gold_stays_within_declared_range() -> void:
	var rng := _rng(9)
	var wolf: Dictionary = GameDB.zone("wolfsedge_woods")["monsters"][2]
	for i in range(200):
		var gold := GameDB.roll_gold(wolf, rng)
		check(gold >= 4 and gold <= 8, "Wolf's gold bounty (%d) stays within its declared 4-8 range" % gold)


func test_dungeon_boss_has_a_level_and_gold_bounty() -> void:
	var boss: Dictionary = GameDB.zone("wolfsedge_woods")["dungeon"]["boss"]
	check(int(boss["level"]) == 12, "the Alpha Wolf is above the zone's regular level range")
	var rng := _rng(11)
	var gold := GameDB.roll_gold(boss, rng)
	check(gold >= 40 and gold <= 60, "the boss's gold bounty (%d) stays within its declared 40-60 range" % gold)
