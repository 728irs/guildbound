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
	check(GameDB.wings.size() == 7, "seven guild wings")
	var fronts := 0
	var backs := 0
	for c in GameDB.classes.values():
		if c["line"] == "front":
			fronts += 1
		else:
			backs += 1
	check(fronts == 5 and backs == 5, "five front-line and five back-line classes")


func test_xp_curve_matches_melvor_shape() -> void:
	# Level cap is capped at 10 for now -- see DESIGN.md's Resolved section
	# ("playable build, levels 1-10"). These checks are written relative to
	# the cap rather than hardcoding 99/50/etc, so they keep working if/when
	# it's raised again.
	var cap := GameDB.level_cap()
	check(cap == 10, "level cap is 10 for this playable build")
	check(GameDB.xp_to_reach(1) == 0, "level 1 needs 0 xp")
	var early_gap := GameDB.xp_to_reach(2) - GameDB.xp_to_reach(1)
	var late_gap := GameDB.xp_to_reach(cap) - GameDB.xp_to_reach(cap - 1)
	check(early_gap > 0 and early_gap < 200, "level 2 is reachable almost immediately")
	# The curve's real "orders of magnitude" steepness only shows up well
	# past level 10 (see data/progression.json's level_cap note) -- at this
	# temporary cap it's just checking the cost keeps climbing.
	check(late_gap > early_gap, "the last level costs more than the first")
	var prev := -1
	for level in range(1, cap + 1):
		var xp := GameDB.xp_to_reach(level)
		check(xp > prev, "xp curve is strictly increasing at level %d" % level)
		prev = xp
	var mid := cap / 2
	check(GameDB.level_for_xp(0) == 1, "0 xp is level 1")
	check(GameDB.level_for_xp(GameDB.xp_to_reach(mid)) == mid, "level_for_xp inverts xp_to_reach at the midpoint level")
	check(GameDB.level_for_xp(GameDB.xp_to_reach(mid) - 1) == mid - 1, "one xp short of the midpoint level is still one below it")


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
	warrior.tactics = [Tactic.always("slash")]
	party.add(warrior)

	var engine := CombatEngine.new(party, enemies, _rng())
	# One hit's worth of time: the melee Warrior must hit the front mob, never the back one.
	engine.step(warrior.attack_interval())
	check(not front_mob.is_alive() or front_mob.current_hp < front_mob.max_hp(), "front mob was targeted first")
	check(back_mob.current_hp == back_mob.max_hp(), "back mob is untouched while the front line is up")

	front_mob.current_hp = 0
	engine.step(warrior.attack_interval())
	check(back_mob.current_hp < back_mob.max_hp(), "melee reaches the back line once the front line is empty")


func test_tactic_priority_order_top_rule_wins() -> void:
	var party := Formation.new()
	var warrior := Combatant.from_class("warrior", 10)
	warrior.resource_current = warrior.resource_max   # Reckoning is affordable
	warrior.tactics = [
		Tactic.when_resource_at_least(100, "reckoning"),
		Tactic.always("slash"),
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
	guardian.tactics = [Tactic.always("taunt")]
	mage.tactics = [Tactic.always("firebolt")]
	party.add(guardian)
	party.add(mage)

	var enemies := Formation.new()
	# Deliberately slower than the Guardian (spe 0) so it can't act within
	# the same step() call that resolves the Guardian's Taunt.
	var mob := Combatant.monster("Mob", {"hp": 200, "atk": 15, "def": 0, "mag": 0, "mdf": 0, "spe": 0}, 1, "front")
	mob.tactics = [Tactic.always("attack")]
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
	cleric.tactics = [Tactic.always("mend")]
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
	cleric.tactics = [Tactic.always("revival")]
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
	full_hp_berserker.tactics = [Tactic.always("cleave")]
	var enemies_a := Formation.new()
	var mob_a := Combatant.monster("Punching Bag", {"hp": 10000, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1})
	enemies_a.add(mob_a)
	var engine_a := CombatEngine.new(_solo_formation(full_hp_berserker), enemies_a, _rng())
	engine_a.step(full_hp_berserker.attack_interval())
	var full_hp_damage := mob_a.max_hp() - mob_a.current_hp

	var low_hp_berserker := Combatant.from_class("berserker", 30)
	low_hp_berserker.current_hp = 1
	low_hp_berserker.tactics = [Tactic.always("cleave")]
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
	engineer.tactics = [Tactic.always("deploy_turret")]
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
		m.tactics = [Tactic.always(GameDB.class_def(class_id)["skills"][0]["id"])]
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
	check(z["level_range"][0] == 2 and z["level_range"][1] == 15, "Wolfsedge Woods is levels 2-15")
	check(z["dungeon"]["boss"]["name"] == "Alpha Werewolf", "the zone's dungeon has a named boss")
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


func test_zone_bestiary_has_four_species_with_climbing_levels() -> void:
	var bestiary: Dictionary = GameDB.zone("wolfsedge_woods")["bestiary"]
	check(bestiary.size() == 4, "Wolfsedge Woods has four bestiary entries (Brush Rat is cut)")
	var levels: Array = []
	for id in ["wolf", "alpha_wolf", "bear", "werewolf"]:
		check(bestiary.has(id), "%s is in the bestiary" % id)
		levels.append(int(bestiary[id]["level"]))
	check(levels == [2, 5, 8, 11], "species levels climb Wolf < Alpha Wolf < Bear < Werewolf")


func test_lairs_escalate_and_drop_plain_wolf_by_the_last() -> void:
	var z := GameDB.zone("wolfsedge_woods")
	check(z["lairs"].size() == 3, "Wolfsedge Woods has three lairs")
	var lair1_species := _encounter_species(z["lairs"][0])
	var lair2_species := _encounter_species(z["lairs"][1])
	var lair3_species := _encounter_species(z["lairs"][2])
	check(lair1_species == ["wolf", "alpha_wolf"], "Lair 1 is Wolf + Alpha Wolf only")
	check(lair2_species == ["wolf", "alpha_wolf", "bear"], "Lair 2 adds Bear on top of Lair 1's mix")
	check(lair3_species == ["alpha_wolf", "bear", "werewolf"], "Lair 3 adds Werewolf and drops plain Wolf")


func _encounter_species(lair: Dictionary) -> Array:
	var ids: Array = []
	for e in lair["encounters"]:
		ids.append(e["monster"])
	return ids


func test_roll_monster_respects_weights_within_a_lair() -> void:
	var rng := _rng(7)
	var counts := {}
	var rolls := 4000
	for i in range(rolls):
		var m := GameDB.roll_monster("wolfsedge_woods", "lair_1", rng)
		counts[m["id"]] = counts.get(m["id"], 0) + 1
	check(counts.size() == 2, "Lair 1's roll only ever produces its own two species")
	# Wolf is weight 65/100 in lair_1 -- expect ~65%, generous band for a statistical check.
	var wolf_share := float(counts.get("wolf", 0)) / rolls
	check(wolf_share > 0.55 and wolf_share < 0.75, "Wolf's ~65%% weight shows up roughly in 4000 rolls (got %.2f)" % wolf_share)


func test_roll_monster_resolves_full_stats_and_pack() -> void:
	var rng := _rng(21)
	var m := GameDB.roll_monster("wolfsedge_woods", "lair_2", rng)
	check(m.has("stats") and m.has("loot") and m.has("level"), "a rolled encounter carries its full bestiary entry")
	check(m.has("pack"), "a rolled encounter also carries that lair's pack range for this species")


func test_roll_pack_size_stays_within_declared_range() -> void:
	var rng := _rng(3)
	var m := GameDB.roll_monster("wolfsedge_woods", "lair_1", rng)
	for i in range(200):
		var pack := GameDB.roll_pack_size(m, rng)
		var expected: Dictionary = m["pack"]
		check(pack >= int(expected["min"]) and pack <= int(expected["max"]), "pack size (%d) stays within its declared range" % pack)


func test_roll_loot_respects_chance_and_range() -> void:
	var rng := _rng(5)
	var bear := GameDB.monster("wolfsedge_woods", "bear")
	var saw_hide := false
	var saw_no_hide := false
	for i in range(300):
		var drops := GameDB.roll_loot(bear, rng)
		check(drops["bear_meat"] >= 1 and drops["bear_meat"] <= 2, "guaranteed Bear Meat quantity stays within its declared 1-2 range")
		if drops.has("thick_hide"):
			saw_hide = true
		else:
			saw_no_hide = true
	check(saw_hide, "Thick Hide (50%% chance) dropped at least once in 300 rolls")
	check(saw_no_hide, "Thick Hide (50%% chance) also failed to drop at least once in 300 rolls")


func test_each_species_guarantees_its_meat_drop_every_time() -> void:
	var rng := _rng(13)
	for id in ["wolf", "alpha_wolf", "werewolf"]:
		var m := GameDB.monster("wolfsedge_woods", id)
		for i in range(50):
			check(GameDB.roll_loot(m, rng).has("wolf_meat"), "%s's 100%% meat chance means every single roll drops some" % m["name"])
	var bear := GameDB.monster("wolfsedge_woods", "bear")
	for i in range(50):
		check(GameDB.roll_loot(bear, rng).has("bear_meat"), "Bear's 100%% meat chance means every single roll drops some")


func test_no_animal_in_wolfsedge_woods_drops_gold() -> void:
	var z := GameDB.zone("wolfsedge_woods")
	var rng := _rng(17)
	for id in z["bestiary"]:
		var m: Dictionary = z["bestiary"][id]
		check(not m.has("gold"), "%s doesn't declare a gold drop -- animals' value is in loot, not bounty" % m["name"])
		check(GameDB.roll_gold(m, rng) == 0, "roll_gold() on a gold-less monster safely defaults to 0")
	check(not z["dungeon"]["boss"].has("gold"), "the Alpha Werewolf doesn't declare a gold drop either")


func test_dungeon_has_escorts_and_a_boss_with_guaranteed_loot() -> void:
	var escorts := GameDB.dungeon_escorts("wolfsedge_woods")
	check(escorts.size() == 2, "the dungeon seats two escort groups")
	var escort_species := {}
	for e in escorts:
		escort_species[e["monster"]["id"]] = e["count"]
	check(escort_species.get("bear") == 2 and escort_species.get("werewolf") == 2, "2 Bears and 2 Werewolves escort the boss")

	var boss: Dictionary = GameDB.zone("wolfsedge_woods")["dungeon"]["boss"]
	check(int(boss["level"]) == 15, "the Alpha Werewolf is above every lair's level range")
	var rng := _rng(11)
	for i in range(20):
		var drops := GameDB.roll_loot(boss, rng)
		check(drops.has("wolf_meat") and drops.has("heavy_pelt") and drops.has("thick_hide"), "the boss's loot table is all guaranteed (100%% chance) drops")


func test_boss_summons_only_bestiary_species() -> void:
	var rng := _rng(23)
	var seen := {}
	for i in range(100):
		var summon := GameDB.roll_boss_summon("wolfsedge_woods", rng)
		check(summon["id"] == "wolf" or summon["id"] == "werewolf", "the Alpha Werewolf only ever summons Wolves or Werewolves")
		seen[summon["id"]] = true
	check(seen.size() == 2, "both summon species turned up across 100 rolls")


func test_tailoring_produces_light_gear_from_farmed_flax() -> void:
	var econ := GuildEconomy.new()
	econ.gold = 100   # Padded Vest has a gold_cost on top of its materials
	econ.assign("farming", "flax")
	econ.assign("tailoring", "cloth")
	econ.assign("tailoring", "padded_vest")
	econ.tick(120.0)
	# Padded Vest is equippable gear, so it defaults to NOT auto-selling (see
	# GuildEconomy._init) -- it piles up in stock waiting to be worn, unlike
	# a plain sellable good.
	check(econ.stockpile.get("padded_vest", 0) > 0, "flax -> cloth -> Padded Vest actually gets crafted")
	check(econ.gold < 100, "its gold_cost was actually spent, not just its materials")


func test_tailoring_turns_looted_leather_into_a_jerkin() -> void:
	var econ := GuildEconomy.new()
	econ.gold = 100   # Leather Jerkin has a gold_cost on top of its materials
	econ.stockpile["light_leather"] = 8   # standing in for combat-looted leather, not yet wired to missions
	econ.assign("tailoring", "leather_jerkin")
	econ.tick(24.0)
	check(econ.stockpile.get("light_leather", 0) < 8, "the Leather Jerkin station actually consumed looted leather")
	check(econ.stockpile.get("leather_jerkin", 0) > 0, "a finished Leather Jerkin is sitting in stock, not sold off")
	check(econ.gold < 100, "its gold_cost was actually spent, not just its materials")


func test_production_station_stalls_when_gold_runs_out() -> void:
	var econ := GuildEconomy.new()
	econ.gold = 5   # Padded Vest costs 8g -- not enough for even one
	econ.stockpile["cloth"] = 100
	econ.assign("tailoring", "padded_vest")
	econ.tick(60.0)
	check(econ.stockpile.get("padded_vest", 0) == 0, "can't afford the gold_cost, so nothing gets crafted even with materials in stock")
	check(econ.gold == 5, "a stalled station never actually spends the gold it couldn't afford")
	check(econ.stockpile["cloth"] == 100, "a stalled station never consumes materials it can't pay the gold_cost for either")


func test_updater_current_version_reads_data_file() -> void:
	check(Updater.current_version() == "0.3.0", "version.json's version is read correctly")


func test_updater_is_newer_handles_v_prefix_and_padding() -> void:
	check(Updater.is_newer("0.1.0", "v0.2.0"), "0.2.0 is newer than 0.1.0, v-prefix and all")
	check(not Updater.is_newer("0.2.0", "v0.1.0"), "0.1.0 is not newer than 0.2.0")
	check(not Updater.is_newer("1.0.0", "1.0.0"), "identical versions aren't newer")
	check(Updater.is_newer("1.0", "1.0.1"), "a missing patch component defaults to 0")
	check(Updater.is_newer("0.9.9", "1.0.0"), "a major version bump beats a higher patch elsewhere")


func test_updater_parses_a_well_formed_release_response() -> void:
	var body := JSON.stringify({
		"tag_name": "v0.2.0",
		"assets": [
			{"name": "Guildbound-linux.tar.gz", "browser_download_url": "https://example.invalid/linux.tar.gz"},
			{"name": "Guildbound-windows.zip", "browser_download_url": "https://example.invalid/windows.zip"},
		],
	})
	var result := Updater.parse_release_response(body)
	check(result.get("version") == "0.2.0", "tag_name's leading v is stripped")
	check(result.get("download_url") == "https://example.invalid/windows.zip", "the Windows-named asset is picked out, not the Linux one")


func test_updater_flags_a_release_with_no_matching_asset() -> void:
	var body := JSON.stringify({"tag_name": "v0.2.0", "assets": [{"name": "Guildbound-linux.tar.gz", "browser_download_url": "x"}]})
	check(Updater.parse_release_response(body).has("error"), "a release with no Windows asset reports an error, not a bad download_url")


func test_updater_flags_malformed_release_responses() -> void:
	check(Updater.parse_release_response("not json").has("error"), "unparsable JSON reports an error")
	check(Updater.parse_release_response("{}").has("error"), "valid JSON missing tag_name reports an error")


func test_updater_refuses_to_install_on_non_windows() -> void:
	# This test suite runs on Linux -- confirms the safety check actually
	# fires rather than silently no-opping or trying anyway. GDScript
	# lambdas capture outer locals by value, so the callback mutates this
	# Dictionary's contents (captured.merge) rather than reassigning it.
	var updater := Updater.new()
	var captured := {}
	updater.download_and_install("https://example.invalid/update.zip", func(r): captured.merge(r, true))
	check(captured.get("error", "").find("Windows") != -1, "download_and_install refuses cleanly on a non-Windows OS")
	updater.free()


func test_from_class_loads_sensible_default_tactics() -> void:
	var warrior := Combatant.from_class("warrior", 10)
	check(warrior.tactics.size() == 2, "Warrior's default_tactics has two rules")
	warrior.resource_current = 100
	var party := Formation.new()
	party.add(warrior)
	var enemies := Formation.new()
	var mob := Combatant.monster("Mob", {"hp": 500, "atk": 0, "def": 0, "mag": 0, "mdf": 0, "spe": 1})
	enemies.add(mob)
	var engine := CombatEngine.new(party, enemies, _rng())
	engine.step(warrior.attack_interval())
	check(warrior.resource_current == 0, "a freshly-recruited Warrior's default tactics actually fire (Reckoning, spending Valor)")


func test_from_class_loads_default_tactics_for_every_class() -> void:
	for id in GameDB.classes:
		var c := Combatant.from_class(id, 5)
		check(not c.tactics.is_empty(), "%s gets at least one default tactic" % id)


func test_bare_monster_has_no_default_tactics() -> void:
	var mob := Combatant.monster("Mob", {"hp": 10, "atk": 1, "def": 0, "mag": 0, "mdf": 0, "spe": 1})
	check(mob.tactics.is_empty(), "Combatant.monster() stays an inert punching bag unless something sets its tactics")


func test_from_monster_data_carries_xp_and_loot_and_attacks() -> void:
	var rng := _rng(31)
	var data := GameDB.roll_monster("wolfsedge_woods", "lair_1", rng)
	var mob := Combatant.from_monster_data(data)
	check(mob.xp_yield > 0, "from_monster_data carries over xp_yield")
	check(not mob.loot_table.is_empty(), "from_monster_data carries over the loot table")
	check(mob.tactics.size() == 1, "from_monster_data gives it a real always-attack tactic")

	var party := Formation.new()
	var warrior := Combatant.from_class("warrior", 5)
	warrior.tactics = []   # isolate: only the monster acts this test
	party.add(warrior)
	var enemies := Formation.new()
	enemies.add(mob)
	var engine := CombatEngine.new(party, enemies, rng)
	engine.step(mob.attack_interval())
	check(warrior.current_hp < warrior.max_hp(), "a from_monster_data enemy actually attacks, unlike a bare monster()")


func test_gain_xp_levels_up_and_respects_the_cap() -> void:
	var c := Combatant.from_class("warrior", 1)
	check(c.level == 1, "starts at level 1")
	c.gain_xp(GameDB.xp_to_reach(5))
	check(c.level == 5, "gaining exactly level 5's xp requirement reaches level 5")
	c.gain_xp(1000000)
	check(c.level == GameDB.level_cap(), "gaining a huge amount of xp caps out at the level cap, never overshoots it")


func test_game_state_recruit_builds_a_full_party() -> void:
	var gs := GameState.new()
	check(gs.party_slots() == 10, "party slots match the 10 classes, one each")
	var ids: Array = GameDB.classes.keys()
	ids.sort()
	for i in range(ids.size()):
		check(not gs.is_party_full(), "party isn't full before the last recruit")
		gs.recruit(ids[i])
	check(gs.is_party_full(), "party is full after recruiting one of every class")
	check(gs.has_class("warrior") and gs.has_class("alchemist"), "has_class reflects who's actually in -- everyone, since slots == class count")


func test_game_state_build_formation_matches_party() -> void:
	var gs := GameState.new()
	gs.recruit("warrior")   # front
	gs.recruit("mage")      # back
	var f := gs.build_formation()
	check(f.front.size() == 1 and f.back.size() == 1, "formation splits the recruited party by each class's line")


func test_game_state_tick_village_produces_gold_and_applies_food_bonus() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	var baseline_hp := warrior.stat("hp")
	gs.economy.assign("farming", "wheat")
	gs.larder.set_slot(0, "hearty_stew", 100.0)   # +6% HP, big enough on a level-1 Warrior to clear the floor() rounding
	gs.tick_village(60.0)
	check(gs.economy.gold > 0, "an idle Farming worker earned gold over a minute of village time")
	check(warrior.stat("hp") > baseline_hp, "the Larder's bonus reached the party through tick_village's apply_to")


func test_game_state_heal_party_revives_and_resets() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	warrior.current_hp = 0
	warrior.resource_current = 50
	warrior.shield = 10
	warrior.taunted_by = warrior
	gs.heal_party()
	check(warrior.is_alive() and warrior.current_hp == warrior.max_hp(), "heal_party revives and fully heals")
	check(warrior.resource_current == 0 and warrior.shield == 0 and warrior.taunted_by == null, "heal_party clears resource/shield/taunt for a clean slate")


func test_game_state_award_kill_pays_out_once() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	var rng := _rng(41)
	var mob := Combatant.from_monster_data(GameDB.roll_monster("wolfsedge_woods", "lair_1", rng))
	var result := gs.award_kill(mob, rng)
	check(result["xp"] == mob.xp_yield, "award_kill reports the xp it paid out")
	check(warrior.xp == mob.xp_yield, "the living party member actually received it")
	var stockpile_total := 0
	for good_id in gs.economy.stockpile:
		stockpile_total += gs.economy.stockpile[good_id]
	check(stockpile_total > 0, "award_kill rolled at least some loot into the stockpile (Wolf Meat is a guaranteed drop either way)")

	var second := gs.award_kill(mob, rng)
	check(second.is_empty(), "calling award_kill again for the same (already-awarded) kill is a no-op")
	check(warrior.xp == mob.xp_yield, "xp wasn't paid out twice")


func test_game_state_scales_enemy_count_with_party_size() -> void:
	var gs := GameState.new()
	check(gs.party_slots() == 10, "sanity check: 10 slots")
	check(gs.scaled_enemy_count(3) == 1, "an empty roster still guarantees at least 1 enemy, not 0")

	for id in ["warrior", "mage", "cleric", "guardian", "monk"]:
		gs.recruit(id)
	check(gs.party.size() == 5, "sanity check: half the roster recruited")
	check(gs.scaled_enemy_count(4) == 2, "half a roster roughly halves the lair's declared pack size")

	for id in ["paladin", "ranger", "engineer", "alchemist", "berserker"]:
		gs.recruit(id)
	check(gs.party.size() == 10, "sanity check: full roster recruited")
	check(gs.scaled_enemy_count(4) == 4, "a full roster faces the lair's declared pack size unscaled")


func test_start_battle_splits_the_pack_across_front_and_back() -> void:
	var screen: Control = load("res://scripts/ui/game_screen.gd").new()
	screen._ready()
	for id in GameDB.classes.keys():
		screen._on_class_picked(id)
	screen._start_battle("wolfsedge_woods", "lair_2")
	var front_n: int = screen._battle_enemy_formation.front.size()
	var back_n: int = screen._battle_enemy_formation.back.size()
	var total := front_n + back_n
	check(total >= 1, "at least one enemy spawned")
	check(front_n == int(ceil(total / 2.0)), "front line gets the ceiling half of the pack")
	check(back_n == total - front_n, "back line gets the remainder, however big the roll was")
	screen.queue_free()


## Drives the actual GameScreen through the whole playable loop -- party
## setup, assigning a wing, picking a lair, resolving a real battle, and
## returning to the village -- by calling its handlers directly (the same
## way a real button press would), instead of a passive boot check. This
## is the strongest check this suite has that the UI glue code actually
## works end to end.
func test_game_screen_full_playthrough_smoke() -> void:
	var screen: Control = load("res://scripts/ui/game_screen.gd").new()
	screen._ready()   # called directly: this harness quits before the engine would ever fire NOTIFICATION_READY on its own
	check(screen.mode == screen.Mode.PARTY_SETUP, "starts in party setup")

	for id in GameDB.classes.keys():
		screen._on_class_picked(id)
	check(screen.game_state.is_party_full(), "party filled via simulated class picks (one of each, now all 10)")

	screen._set_mode(screen.Mode.VILLAGE)
	check(screen.mode == screen.Mode.VILLAGE, "moved to the village")
	screen._on_assign_station("farming", "wheat")
	check(screen.game_state.economy.stations.size() == 1, "assigning a station via the village UI actually creates one")
	screen._process(10.0)
	check(screen.game_state.economy.gold >= 0, "ticking the village doesn't crash")

	screen._set_mode(screen.Mode.ZONE_SELECT)
	check(screen.mode == screen.Mode.ZONE_SELECT, "moved to zone select")
	screen._on_lair_picked("lair_1")
	check(screen.mode == screen.Mode.BATTLE, "picking a lair starts a battle")

	var guard := 0
	while screen._battle_active and guard < 2000:
		screen._process(0.5)
		guard += 1
	check(not screen._battle_active, "the battle actually resolves within a bounded number of ticks")
	check(screen._battle_result_panel.get_child_count() > 0, "a result panel was shown")

	var return_btn: Button = screen._battle_result_panel.get_children().back()
	return_btn.pressed.emit()
	check(screen.mode == screen.Mode.VILLAGE, "pressing Return to Village actually returns to the village")

	screen.queue_free()


func test_equip_bonus_adds_a_flat_amount_on_top_of_stats() -> void:
	var warrior := Combatant.from_class("warrior", 10)
	var baseline_atk := warrior.stat("atk")
	warrior.equipped["weapon"] = "longsword"
	check(warrior.stat("atk") == baseline_atk + 5, "Longsword's +5 atk is added flat on top of the usual stat calc")
	check(warrior.equip_bonus("def") == 0, "a weapon slot item with no def bonus contributes nothing to def")


func test_equip_bonus_sums_multiple_slots() -> void:
	var paladin := Combatant.from_class("paladin", 10)
	paladin.equipped["armor"] = "plate_armor"
	paladin.equipped["accessory"] = "catalyst"
	check(paladin.equip_bonus("def") == 6, "Plate Armor's +6 def shows up")
	check(paladin.equip_bonus("mag") == 5, "Catalyst's +5 mag shows up too, independently")


func test_game_state_equip_item_pulls_from_stock_and_bonus_applies() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	check(not gs.equip_item(warrior, "longsword"), "equipping fails when there's none in stock")
	gs.economy.stockpile["longsword"] = 1
	var baseline_atk := warrior.stat("atk")
	check(gs.equip_item(warrior, "longsword"), "equipping succeeds once there's stock")
	check(gs.economy.stockpile["longsword"] == 0, "the equipped copy was removed from the stockpile")
	check(warrior.stat("atk") == baseline_atk + 5, "the equipped Longsword's bonus actually applies")


func test_game_state_equip_item_swaps_and_returns_the_old_item() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	gs.economy.stockpile["longsword"] = 1
	gs.economy.stockpile["plate_armor"] = 1
	gs.equip_item(warrior, "longsword")
	gs.equip_item(warrior, "plate_armor")
	check(warrior.equipped.get("weapon") == "longsword" and warrior.equipped.get("armor") == "plate_armor", "different slots don't interfere with each other")

	gs.economy.stockpile["iron_ore"] = 0   # unrelated good, sanity baseline
	check(gs.equip_item(warrior, "longsword"), "re-equipping the same weapon is a harmless no-op success")
	check(gs.economy.stockpile.get("longsword", 0) == 0, "no duplicate was pulled from stock for the no-op re-equip")


func test_game_state_unequip_item_returns_it_to_stock() -> void:
	var gs := GameState.new()
	var warrior := gs.recruit("warrior")
	var baseline_atk := warrior.stat("atk")
	gs.economy.stockpile["longsword"] = 1
	gs.equip_item(warrior, "longsword")
	check(warrior.stat("atk") == baseline_atk + 5, "equipped bonus is active")
	gs.unequip_item(warrior, "weapon")
	check(not warrior.equipped.has("weapon"), "the slot is empty again")
	check(gs.economy.stockpile["longsword"] == 1, "the Longsword went back to the stockpile, not lost")
	check(warrior.stat("atk") == baseline_atk, "unequipping actually dropped the bonus")


func test_game_state_available_gear_for_slot_reflects_stock() -> void:
	var gs := GameState.new()
	check(gs.available_gear_for_slot("weapon").is_empty(), "nothing available with an empty stockpile")
	gs.economy.stockpile["longsword"] = 2
	gs.economy.stockpile["longbow"] = 1
	gs.economy.stockpile["plate_armor"] = 1
	var weapons := gs.available_gear_for_slot("weapon")
	check(weapons.size() == 2 and weapons.has("longsword") and weapons.has("longbow"), "both in-stock weapons show up, armor doesn't")


## Regression test: the stockpile also holds loot-only goods (combat drops like
## light_leather or wolf_meat) that were never a crafting recipe, so they don't
## exist in GameDB.recipes. available_gear_for_slot() used to call
## GameDB.recipe() unconditionally on every stockpile key, which crashed the
## instant any battle loot sat in stock next to a weapon.
func test_game_state_available_gear_for_slot_ignores_loot_only_goods() -> void:
	var gs := GameState.new()
	gs.economy.stockpile["light_leather"] = 5
	gs.economy.stockpile["wolf_meat"] = 3
	gs.economy.stockpile["longsword"] = 1
	var weapons := gs.available_gear_for_slot("weapon")
	check(weapons.size() == 1 and weapons.has("longsword"), "loot-only goods in stock don't crash or show up as gear")
