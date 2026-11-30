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
