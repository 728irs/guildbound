extends SceneTree
## Headless tests:  godot --headless --path . --script res://tests/run_tests.gd
##
## Covers the new turn-based combat core (Combatant, Formation,
## CombatEngine) and the data that drives it. The old idle/auto-battler
## suite is gone along with the systems it tested -- see DESIGN.md and
## DEPRECATED-IDLE-DESIGN.md for the pivot.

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


# --------------------------------------------------------------------- GameDB

func test_data_is_consistent() -> void:
	var errors := GameDB.validate()
	for e in errors:
		print("DATA ERROR: ", e)
	check(errors.is_empty(), "data/classes.json and data/monsters.json pass validation")


func test_all_classes_are_loaded() -> void:
	check(GameDB.classes.size() == 12, "10 common classes + 2 protagonist-exclusive ones, got %d" % GameDB.classes.size())
	for id in ["warrior", "guardian", "berserker", "monk", "paladin", "mage", "cleric", "ranger", "engineer", "alchemist", "astral_blade", "dawn_weaver"]:
		check(GameDB.classes.has(id), "class %s exists" % id)


## Astral Blade/Dawn Weaver are Hero's/Heroine's own signature classes, not
## shared with the common 10 -- Warrior and Cleric (their old placeholder
## classes) are back to being ordinary, independently-recruitable classes.
func test_protagonist_classes_are_exclusive_to_them() -> void:
	check(GameDB.protagonist("hero")["class_id"] == "astral_blade", "Hero's signature class is Astral Blade")
	check(GameDB.protagonist("heroine")["class_id"] == "dawn_weaver", "Heroine's signature class is Dawn Weaver")
	check(GameDB.classes.has("warrior") and GameDB.classes.has("cleric"), "Warrior and Cleric still exist as ordinary recruitable classes")


func test_every_class_and_monster_has_a_guaranteed_1sp_light_skill() -> void:
	for id in GameDB.classes:
		var c := GameDB.class_def(id)
		var has_it := false
		for s in c["skills"]:
			if s["tier"] == "light" and int(s["sp_cost"]) == 1 and int(s.get("mana_cost", 0)) == 0:
				has_it = true
		check(has_it, "%s has a free 1-SP light skill" % id)
	for id in GameDB.monsters:
		var m := GameDB.monster(id)
		var has_it := false
		for s in m["skills"]:
			if s["tier"] == "light" and int(s["sp_cost"]) == 1 and int(s.get("mana_cost", 0)) == 0:
				has_it = true
		check(has_it, "monster %s has a free 1-SP light skill" % id)


func test_level_curve_round_trips() -> void:
	for level in [1, 5, 25, GameDB.level_cap()]:
		var xp := GameDB.xp_to_reach(level)
		check(GameDB.level_for_xp(xp) == level, "xp_to_reach/level_for_xp round-trip for level %d" % level)


func test_protagonists_load_with_valid_classes() -> void:
	check(GameDB.protagonists.size() == 2, "hero and heroine both loaded")
	check(GameDB.protagonist("hero")["gender"] == "male", "hero is male")
	check(GameDB.protagonist("heroine")["gender"] == "female", "heroine is female")
	for id in GameDB.protagonists:
		var class_id: String = GameDB.protagonist(id)["class_id"]
		check(GameDB.classes.has(class_id), "%s's class_id %s is a real class" % [id, class_id])


func test_active_party_size_fits_the_slot_grid() -> void:
	check(GameDB.active_party_size() == 5, "active party is 5")
	check(GameDB.front_slots() == 3 and GameDB.back_slots() == 3, "a 3-front/3-back slot grid")
	check(GameDB.active_party_size() <= GameDB.front_slots() + GameDB.back_slots(), "5 people fit in 6 slots, one left empty")


# ------------------------------------------------------------------- Combatant

func test_from_class_sets_basic_fields() -> void:
	var w := Combatant.from_class("warrior", 5)
	check(w.display_name == "Warrior", "display name loaded")
	check(w.level == 5, "level set")
	check(w.line == "front", "warrior is a front-line class")
	check(w.max_sp == 3, "max_sp loaded from data")
	check(w.current_hp == w.max_hp(), "starts at full HP")
	check(w.skills.has("slash") and w.skills.has("power_slash") and w.skills.has("reckoning"), "all three skill tiers loaded")


func test_from_monster_sets_basic_fields() -> void:
	var g := Combatant.from_monster("goblin")
	check(g.display_name == "Goblin", "monster display name loaded")
	check(g.level == 2, "monster level comes from its own data, not a party level")
	check(g.xp_yield == 14, "monster xp_yield loaded")


func test_stat_growth_scales_with_level() -> void:
	var lvl1 := Combatant.from_class("warrior", 1)
	var lvl10 := Combatant.from_class("warrior", 10)
	check(lvl10.stat("atk") > lvl1.stat("atk"), "a higher-level warrior hits harder")
	check(lvl10.stat("atk") == int(floor(lvl1.base_stats["atk"] * (1.0 + 9 * 0.08))), "stat growth matches the 8%/level formula")


func test_start_turn_resets_sp_to_max() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.current_sp = 0
	w.start_turn()
	check(w.current_sp == w.max_sp, "SP fully resets at the start of a turn")


func test_can_afford_checks_both_sp_and_mana() -> void:
	var mage := Combatant.from_class("mage", 1)
	mage.start_turn()
	var meteor: Dictionary = mage.skills["meteor"]
	check(mage.can_afford(meteor), "full SP and mana affords Meteor")
	mage.resource_current = 0
	check(not mage.can_afford(meteor), "no mana means Meteor isn't affordable even with SP available")
	mage.resource_current = mage.resource_max
	mage.current_sp = 0
	check(not mage.can_afford(meteor), "no SP means Meteor isn't affordable even with mana available")


func test_pay_for_spends_sp_and_mana() -> void:
	var mage := Combatant.from_class("mage", 1)
	mage.start_turn()
	var firebolt: Dictionary = mage.skills["firebolt"]
	var mana_before := mage.resource_current
	mage.pay_for(firebolt)
	check(mage.current_sp == mage.max_sp - int(firebolt["sp_cost"]), "SP spent")
	check(mage.resource_current == mana_before - int(firebolt["mana_cost"]), "mana spent")


func test_affordable_skills_narrows_as_resources_are_spent() -> void:
	var mage := Combatant.from_class("mage", 1)
	mage.start_turn()
	check(mage.affordable_skills().size() == 3, "all three tiers affordable at full SP/mana")
	mage.pay_for(mage.skills["meteor"])
	check(mage.affordable_skills().is_empty(), "spending the whole SP budget leaves nothing affordable")


func test_armor_point_halves_one_hit_then_breaks() -> void:
	var g := Combatant.from_class("guardian", 1)
	g.gain_armor_point()
	check(g.armor_points == 1, "one armor point stacked")
	var hp_before := g.current_hp
	var dealt := g.take_damage(20)
	check(dealt == 10, "an armor point halves the hit it absorbs")
	check(g.current_hp == hp_before - 10, "only the mitigated amount actually lands")
	check(g.armor_points == 0, "the armor point breaks after absorbing one hit")
	var dealt2 := g.take_damage(20)
	check(dealt2 == 20, "with no armor points left, the next hit lands in full")


func test_defend_can_stack_multiple_armor_points() -> void:
	var g := Combatant.from_class("guardian", 1)
	g.gain_armor_point()
	g.gain_armor_point()
	g.gain_armor_point()
	check(g.armor_points == 3, "three armor points can stack from spending a whole SP budget on Defend")


func test_heal_revives_a_dead_combatant() -> void:
	var c := Combatant.from_class("cleric", 1)
	c.current_hp = 0
	check(not c.is_alive(), "0 HP is dead")
	c.heal(10)
	check(c.is_alive(), "healing a dead combatant from 0 HP revives it -- no separate revive effect needed")


func test_heal_never_overshoots_max_hp() -> void:
	var c := Combatant.from_class("cleric", 1)
	c.heal(99999)
	check(c.current_hp == c.max_hp(), "healing clamps at max HP")


func test_gain_xp_levels_up() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.gain_xp(GameDB.xp_to_reach(10))
	check(w.level == 10, "enough xp actually levels a character up")


func test_from_protagonist_uses_the_preset_name_and_class() -> void:
	var hero := Combatant.from_protagonist("hero", 5)
	check(hero.display_name == "Hero", "protagonist's own name is used, not the class name")
	check(hero.protagonist_id == "hero", "protagonist_id is set")
	check(hero.class_id == GameDB.protagonist("hero")["class_id"], "mechanically just that preset class")


func test_from_minion_def_builds_a_passive_shield() -> void:
	var turret_def: Dictionary = GameDB.class_def("engineer")["minion"]
	var turret := Combatant.from_minion_def(turret_def)
	check(turret.display_name == "Turret", "minion name loaded")
	check(turret.max_hp() == int(turret_def["hp"]), "minion HP loaded, with no level scaling")
	check(turret.max_sp == 0, "a minion has no turn of its own in this pass")
	check(turret.is_alive(), "starts alive")


# -------------------------------------------------------------------- Formation

func test_formation_add_splits_front_and_back() -> void:
	var f := Formation.new()
	f.add(Combatant.from_class("warrior", 1), true)
	f.add(Combatant.from_class("mage", 1), false)
	check(f.front.size() == 1 and f.back.size() == 1, "add() respects the to_front flag")
	check(f.core_count() == 2, "core_count sums both lines")


func test_formation_reachable_targets_is_front_first() -> void:
	var f := Formation.new()
	var front := Combatant.from_class("warrior", 1)
	var back := Combatant.from_class("mage", 1)
	f.add(front, true)
	f.add(back, false)
	check(f.reachable_targets() == [front], "front line is the only reachable target while it's alive")
	front.current_hp = 0
	check(f.reachable_targets() == [back], "back line opens up once the front line is wiped")


func test_formation_is_wiped_when_everyone_is_dead() -> void:
	var f := Formation.new()
	var a := Combatant.from_class("warrior", 1)
	f.add(a, true)
	check(not f.is_wiped(), "a living formation isn't wiped")
	a.current_hp = 0
	check(f.is_wiped(), "a formation with no living members is wiped")


## add() asserts past the cap rather than failing gracefully (see its
## docstring) -- asserts abort the call and aren't catchable in GDScript, so
## this only checks that filling exactly to the cap works, not the overflow
## itself.
func test_formation_add_fills_up_to_the_slot_cap() -> void:
	var f := Formation.new()
	for i in GameDB.front_slots():
		f.add(Combatant.from_class("warrior", 1), true)
	check(f.front.size() == GameDB.front_slots(), "front line filled to its cap (%d)" % GameDB.front_slots())


func test_living_minion_of_reflects_minion_state() -> void:
	var f := Formation.new()
	var owner := Combatant.from_class("engineer", 1)
	f.add(owner, false)
	check(f.living_minion_of(owner) == null, "no minion summoned yet")
	var turret := Combatant.from_minion_def(owner.minion_def)
	f.set_minion(owner, turret)
	check(f.living_minion_of(owner) == turret, "a living minion is returned")
	turret.current_hp = 0
	check(f.living_minion_of(owner) == null, "a dead minion no longer shields its owner")


# ------------------------------------------------------------------ CombatEngine

func _solo_formation(c: Combatant, front := true) -> Formation:
	var f := Formation.new()
	f.add(c, front)
	return f


func test_turn_order_goes_fastest_first() -> void:
	var fast := Combatant.from_class("ranger", 1)    # spe 11
	var slow := Combatant.from_class("guardian", 1)  # spe 6
	var party := _solo_formation(fast)
	var enemy_formation := Formation.new()
	enemy_formation.add(slow, true)
	var engine := CombatEngine.new(party, enemy_formation, _rng())
	check(engine.current_actor == fast, "the faster combatant acts first")


func test_magic_ignores_front_back_reach_but_melee_does_not() -> void:
	var caster := Combatant.from_class("mage", 1)
	var attacker := Combatant.from_class("warrior", 1)
	var party := Formation.new()
	party.add(attacker, true)
	party.add(caster, false)
	var enemy_front := Combatant.from_class("warrior", 1)
	var enemy_back := Combatant.from_class("mage", 1)
	var enemies := Formation.new()
	enemies.add(enemy_front, true)
	enemies.add(enemy_back, false)
	var engine := CombatEngine.new(party, enemies, _rng())
	var melee_targets := engine.valid_targets(attacker, attacker.skills["slash"])
	check(melee_targets == [enemy_front], "melee can only reach the front line while it's alive")
	var magic_targets := engine.valid_targets(caster, caster.skills["firebolt"])
	check(magic_targets.size() == 2, "magic reaches the whole enemy side regardless of front/back")


func test_perform_action_resolves_damage_and_advances_the_actor_at_0_sp() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var target := Combatant.from_class("guardian", 1)
	target.base_stats["hp"] = 500   # survive the hit below without touching level (which would also raise speed)
	target.current_hp = target.max_hp()
	var party := _solo_formation(attacker)
	var enemies := _solo_formation(target)
	var engine := CombatEngine.new(party, enemies, _rng())
	var hp_before := target.current_hp
	engine.perform_action("reckoning", target)   # 3 SP -- the whole budget in one hit
	check(target.current_hp < hp_before, "a performed attack actually deals damage")
	check(engine.current_actor == target, "spending the whole SP budget advances to the next actor")


func test_perform_action_keeps_the_same_actor_until_sp_hits_0() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var target := Combatant.from_class("guardian", 1)
	var engine := CombatEngine.new(_solo_formation(attacker), _solo_formation(target), _rng())
	engine.perform_action("slash", target)   # 1 SP of 3
	check(engine.current_actor == attacker, "the actor keeps acting while SP remains")
	check(attacker.current_sp == 2, "SP was actually spent")


func test_perform_action_damage_matches_the_power_and_mitigation_formula() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var target := Combatant.from_class("guardian", 10)
	var engine := CombatEngine.new(_solo_formation(attacker), _solo_formation(target), _rng())
	var skill: Dictionary = attacker.skills["slash"]
	var expected := int(round(maxf(1.0, attacker.stat("atk") * float(skill["power"]) - target.stat("def") * 0.5)))
	var hp_before := target.current_hp
	engine.perform_action("slash", target)
	check(hp_before - target.current_hp == expected, "damage matches atk*power, mitigated by half the target's def")


func test_defend_action_costs_one_sp_and_grants_an_armor_point() -> void:
	var g := Combatant.from_class("guardian", 1)
	var dummy := Combatant.from_class("warrior", 1)
	var engine := CombatEngine.new(_solo_formation(g), _solo_formation(dummy), _rng())
	var defender := engine.current_actor   # whoever's faster goes first; don't assume it's g
	engine.perform_action(CombatEngine.DEFEND_SKILL_ID)
	engine.perform_action(CombatEngine.DEFEND_SKILL_ID)
	engine.perform_action(CombatEngine.DEFEND_SKILL_ID)
	check(defender.armor_points == 3, "spending the whole SP budget on Defend grants that many armor points")
	check(defender.current_sp == 0, "Defend actually spends SP like any other action")


func test_heal_skill_targets_and_heals_the_chosen_ally() -> void:
	var healer := Combatant.from_class("cleric", 10)
	var hurt_ally := Combatant.from_class("warrior", 1)
	hurt_ally.current_hp = 1
	var party := Formation.new()
	party.add(healer, false)
	party.add(hurt_ally, true)
	var enemy := Combatant.from_class("guardian", 1)
	var engine := CombatEngine.new(party, _solo_formation(enemy), _rng())
	# Force the cleric to act first regardless of speed, for a deterministic test.
	while engine.current_actor != healer and not engine.is_over():
		engine.take_ai_turn()
	engine.perform_action("mend", hurt_ally)
	check(hurt_ally.current_hp > 1, "Mend actually healed the targeted ally")


func test_ai_turn_always_spends_the_full_sp_budget() -> void:
	var monster := Combatant.from_monster("goblin_brute")
	var dummy := Combatant.from_class("warrior", 1)
	var engine := CombatEngine.new(_solo_formation(dummy), _solo_formation(monster), _rng(7))
	while engine.current_actor != monster and not engine.is_over():
		engine.take_ai_turn()
	engine.take_ai_turn()
	check(monster.current_sp == 0, "the built-in AI always spends every point of its SP budget")


func test_engine_detects_party_win() -> void:
	var hero := Combatant.from_class("warrior", 20)
	var weak_enemy := Combatant.from_monster("slime")
	var engine := CombatEngine.new(_solo_formation(hero), _solo_formation(weak_enemy), _rng())
	var guard := 0
	while not engine.is_over() and guard < 200:
		if engine.is_party_turn():
			engine.perform_action("reckoning", weak_enemy)
		else:
			engine.take_ai_turn()
		guard += 1
	check(engine.is_over(), "the battle actually ends within a bounded number of turns")
	check(engine.party_won(), "a level 20 warrior beats a level 1 slime")


func test_engine_detects_party_loss() -> void:
	var weak_hero := Combatant.from_class("alchemist", 1)
	var strong_enemy := Combatant.from_monster("goblin_brute")
	strong_enemy.base_stats["atk"] = 500   # force a quick, deterministic loss
	var engine := CombatEngine.new(_solo_formation(weak_hero), _solo_formation(strong_enemy), _rng())
	var guard := 0
	while not engine.is_over() and guard < 200:
		if engine.is_party_turn():
			engine.perform_action("reagent_toss", strong_enemy)
		else:
			engine.take_ai_turn()
		guard += 1
	check(engine.is_over(), "the battle ends")
	check(not engine.party_won(), "an overwhelming enemy actually wins")


## A level-1 Engineer is squishy enough that a level-1 Warrior's heaviest
## hit would one-shot it before it ever got a turn -- using a weak, slow
## monster as the lone "enemy" here avoids that (and the guard also stops
## the loop outright if some other change makes that true again, instead of
## spinning forever calling take_ai_turn() on a null current_actor).
func test_deploy_turret_summons_a_minion_and_costs_sp() -> void:
	var engineer := Combatant.from_class("engineer", 1)
	var dummy := Combatant.from_monster("slime")
	var engine := CombatEngine.new(_solo_formation(engineer), _solo_formation(dummy), _rng())
	var guard := 0
	while engine.current_actor != engineer and not engine.is_over() and guard < 20:
		engine.take_ai_turn()
		guard += 1
	check(engine.current_actor == engineer, "the Engineer actually got a turn")
	engine.perform_action("deploy_turret")
	check(engine.party.living_minion_of(engineer) != null, "Deploy Turret actually summons a living minion")
	check(engine.party.living_minion_of(engineer).display_name == "Turret", "it's the Engineer's own minion")
	check(engineer.current_sp == engineer.max_sp - 2, "Deploy Turret spent its 2 SP")


func test_deploy_turret_is_a_noop_while_one_is_already_active() -> void:
	var engineer := Combatant.from_class("engineer", 1)
	var dummy := Combatant.from_monster("slime")
	var engine := CombatEngine.new(_solo_formation(engineer), _solo_formation(dummy), _rng())
	var guard := 0
	while engine.current_actor != engineer and not engine.is_over() and guard < 20:
		engine.take_ai_turn()
		guard += 1
	check(engine.current_actor == engineer, "the Engineer actually got a turn")
	engine.perform_action("deploy_turret")
	var first_turret := engine.party.living_minion_of(engineer)
	engineer.current_sp = engineer.max_sp   # pretend a fresh turn for this check
	engine.perform_action("deploy_turret")
	check(engine.party.living_minion_of(engineer) == first_turret, "a second Deploy Turret doesn't replace a living minion")


func test_valid_targets_redirects_enemy_attacks_to_a_living_minion() -> void:
	var engineer := Combatant.from_class("engineer", 1)
	var attacker := Combatant.from_class("warrior", 1)
	var party := _solo_formation(engineer)
	var enemies := _solo_formation(attacker)
	var engine := CombatEngine.new(party, enemies, _rng())
	var turret := Combatant.from_minion_def(engineer.minion_def)
	party.set_minion(engineer, turret)
	var targets := engine.valid_targets(attacker, attacker.skills["slash"])
	check(targets == [turret], "the minion is targeted in place of its owner, melee included")
	var mage := Combatant.from_class("mage", 1)
	var magic_targets := engine.valid_targets(mage, mage.skills["firebolt"])
	check(magic_targets == [turret], "magic is redirected to a living minion too, not just melee/ranged")


func test_minion_breaking_falls_back_to_targeting_its_owner() -> void:
	var engineer := Combatant.from_class("engineer", 1)
	var attacker := Combatant.from_class("warrior", 1)
	var party := _solo_formation(engineer)
	var enemies := _solo_formation(attacker)
	var engine := CombatEngine.new(party, enemies, _rng())
	var turret := Combatant.from_minion_def(engineer.minion_def)
	party.set_minion(engineer, turret)
	turret.current_hp = 0
	var targets := engine.valid_targets(attacker, attacker.skills["slash"])
	check(targets == [engineer], "once the minion falls, its owner is directly targetable again")


func test_minion_actually_absorbs_the_hit_instead_of_its_owner() -> void:
	var engineer := Combatant.from_class("engineer", 10)
	var attacker := Combatant.from_class("warrior", 10)
	var party := _solo_formation(engineer)
	var enemies := _solo_formation(attacker)
	var engine := CombatEngine.new(party, enemies, _rng())
	var turret := Combatant.from_minion_def(engineer.minion_def)
	party.set_minion(engineer, turret)
	var engineer_hp_before := engineer.current_hp
	engine.perform_action("reckoning", turret)   # the UI would only ever offer turret as the target, see valid_targets
	check(turret.current_hp < turret.max_hp(), "the minion actually took the damage")
	check(engineer.current_hp == engineer_hp_before, "its owner took none of it")
