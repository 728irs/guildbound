extends SceneTree
## Headless tests:  godot --headless --path . --script res://tests/run_tests.gd
##
## Covers the data-driven core of the new real-time platformer design
## (GameDB validation, Combatant stats/cooldowns/talent trees/respec). The
## actual 2D physics/input/AI layer isn't covered here -- see the visual
## Xvfb verification notes in README.md for that. The old turn-based
## combat suite is gone along with the systems it tested -- see DESIGN.md
## and DEPRECATED-JRPG-DESIGN.md for the pivot.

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


# --------------------------------------------------------------------- GameDB

func test_data_is_consistent() -> void:
	var errors := GameDB.validate()
	for e in errors:
		print("DATA ERROR: ", e)
	check(errors.is_empty(), "data/classes.json, data/monsters.json, data/progression.json pass validation")


func test_appearance_presets_are_loaded() -> void:
	check(not GameDB.hair_styles().is_empty(), "hair styles loaded")
	check(not GameDB.body_types().is_empty(), "body types loaded")
	var slim := GameDB.body_type_def("slim")
	check(slim["size"][0] == 22 and slim["size"][1] == 40, "body_type_def returns the right preset")


func test_all_five_classes_are_loaded() -> void:
	check(GameDB.classes.size() == 5, "5 base classes loaded, got %d" % GameDB.classes.size())
	for id in ["warrior", "hunter", "rogue", "mage", "cleric"]:
		check(GameDB.classes.has(id), "class %s exists" % id)


func test_every_path_sums_to_the_level_cap() -> void:
	for cid in GameDB.classes:
		check(GameDB.path_ids(cid).size() == 3, "%s has exactly 3 paths" % cid)
		for pid in GameDB.path_ids(cid):
			var p := GameDB.path_def(cid, pid)
			var total: int = GameDB.tree_points("base") + p["archetype"]["points"] + p["specialization"]["points"] + p["mastery"]["points"]
			check(total == GameDB.level_cap(), "%s/%s totals %d points, should match the level cap" % [cid, pid, total])


func test_unlock_levels_strictly_increase() -> void:
	check(GameDB.archetype_unlock_level() < GameDB.specialization_unlock_level(), "archetype unlocks before specialization")
	check(GameDB.specialization_unlock_level() < GameDB.mastery_unlock_level(), "specialization unlocks before mastery")
	check(GameDB.mastery_unlock_level() < GameDB.level_cap(), "mastery unlocks before the level cap")


func test_respec_cost_matches_the_approved_switching_fee_formula() -> void:
	check(GameDB.respec_cost(1) == 100, "level 1-10 costs the flat 100 gold floor")
	check(GameDB.respec_cost(10) == 100, "level 10 is still the floor")
	check(GameDB.respec_cost(40) == 3100, "level 40 matches the handoff's example")
	check(GameDB.respec_cost(70) == 33100, "level 70 matches the handoff's example")
	check(GameDB.respec_cost(76) == 93100, "level 76 matches the handoff's example")
	check(GameDB.respec_cost(77) == 100000, "level 77 already hits the 100,000 cap")
	check(GameDB.respec_cost(100) == 100000, "level 100 stays at the cap")


# ------------------------------------------------------------------- Combatant

func test_from_class_sets_basic_fields() -> void:
	var w := Combatant.from_class("warrior", 5)
	check(w.display_name == "Warrior", "display name loaded")
	check(w.level == 5, "level set")
	check(w.current_hp == w.max_hp(), "starts at full HP")
	check(w.current_mp == w.max_mp(), "starts at full MP")
	check(w.basic_attack()["id"] == "strike", "basic attack loaded from class data")


func test_from_class_defaults_appearance_when_omitted() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(w.hair_id == GameDB.hair_styles()[0]["id"], "hair defaults to the first preset")
	check(w.body_type_id == GameDB.body_types()[0]["id"], "body type defaults to the first preset")


func test_from_class_accepts_name_and_appearance_choices() -> void:
	var c := Combatant.from_class("mage", 1, "Aria", "long", "slim")
	check(c.display_name == "Aria", "custom name used instead of the class name")
	check(c.hair_id == "long", "hair choice stored")
	check(c.body_type_id == "slim", "body type choice stored")


func test_from_monster_sets_basic_fields() -> void:
	var g := Combatant.from_monster("goblin")
	check(g.display_name == "Goblin", "monster display name loaded")
	check(g.level == 2, "monster level comes from its own data")
	check(g.xp_yield == 14, "monster xp_yield loaded")
	check(g.basic_attack()["id"] == "jab", "monster basic attack loaded")


func test_natural_stat_growth_matches_the_approved_formula() -> void:
	# DESIGN.md's Natural stat growth acceptance check: a level 100
	# Battlemaster (Fighter line) natural PATK = 15 + 3*(9 + 1.5*165) = 784.5.
	var w := Combatant.from_class("warrior", 100)
	w.archetype_id = "fighter"
	check(w.stat("atk") == 784, "level 100 Fighter-line warrior PATK matches the approved F/natural formula")

	var lvl1 := Combatant.from_class("warrior", 1)
	var lvl100_no_path := Combatant.from_class("warrior", 100)
	check(lvl100_no_path.stat("atk") > lvl1.stat("atk"), "a higher-level warrior hits harder even with no path chosen (M=1.0)")


func test_natural_stat_growth_recalculates_immediately_on_path_switch() -> void:
	# "Recalculated fresh from the character's current path and level every
	# time -- changing path recalculates natural stats immediately, with no
	# leftover bonus from the old path."
	var w := Combatant.from_class("warrior", 100)
	w.archetype_id = "fighter"
	var fighter_atk := w.stat("atk")
	w.archetype_id = "knight"
	var knight_atk := w.stat("atk")
	check(fighter_atk != knight_atk, "switching path changes natural stats immediately (different growth modifiers)")
	w.archetype_id = "fighter"
	check(w.stat("atk") == fighter_atk, "switching back restores the exact same value -- no leftover bonus either way")


func test_monster_stat_growth_is_unaffected_by_the_class_rework() -> void:
	# Monsters have no base-class/path growth tables (Phase 18/enemy balance
	# is separate, unfinished work) -- still the flat +2%/level approximation.
	var g := Combatant.from_monster("goblin")
	check(g.stat("atk") == int(floor(8.0 * (1.0 + (g.level - 1) * 0.02))), "monster stat growth still uses the flat +2%/level formula")


func test_gain_xp_levels_up_but_never_past_the_cap() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.gain_xp(999999999)
	check(w.level == GameDB.level_cap(), "enough xp caps out at the level cap, not beyond")


func test_xp_milestones_interpolate_linearly_between_approved_points() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.gain_xp(99)
	check(w.level == 1, "99 xp falls just short of the approved level-1 milestone (100)")
	w.gain_xp(1)
	check(w.level == 2, "the 100th xp exactly hits the level-1 milestone")

	# Levels 2-4 aren't approved milestones -- they're linearly interpolated
	# between level 1 (100) and level 5 (500): 200, 300, 400. Cumulative xp
	# to reach level 6 is therefore 100+200+300+400+500 = 1500.
	w = Combatant.from_class("warrior", 1)
	w.gain_xp(1499)
	check(w.level == 5, "1499 xp is one short of the interpolated levels 1-5 cumulative total")
	w.gain_xp(1)
	check(w.level == 6, "the 1500th xp exactly hits the interpolated cumulative total")


func test_xp_level_multiplier_rewards_farming_lower_level_areas() -> void:
	check(CombatMath.xp_level_multiplier(10, 10) == 1.0, "same level as the party is full XP")
	check(CombatMath.xp_level_multiplier(9, 10) == 0.90, "1 level below is the -1 to -2 band")
	check(CombatMath.xp_level_multiplier(5, 20) == 0.10, "15+ levels below floors at 0.10, never zero")
	check(CombatMath.xp_level_multiplier(12, 10) == 1.10, "a couple levels above is the +1/+2 band")
	check(CombatMath.xp_level_multiplier(13, 10) == 1.25, "3-5 levels above is the +3/+5 band")
	check(CombatMath.xp_level_multiplier(20, 10) == 1.50, "6+ levels above caps at 1.50")


# ----------------------------------------------------------------- Cooldowns

func test_cooldowns_start_ready_and_tick_down() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(w.is_ready("strike"), "an untouched skill starts ready")
	w.start_cooldown("strike", 2.0)
	check(not w.is_ready("strike"), "starting a cooldown makes it unready")
	w.tick_cooldowns(1.5)
	check(w.cooldown_remaining("strike") == 0.5, "ticking reduces remaining cooldown")
	w.tick_cooldowns(1.0)
	check(w.is_ready("strike"), "cooldown never goes negative, and the skill becomes ready again")


func test_spend_mp_respects_the_current_pool() -> void:
	var w := Combatant.from_class("warrior", 1)
	var mp_before := w.current_mp
	check(w.spend_mp(mp_before) == true, "can spend exactly the full pool")
	check(w.current_mp == 0, "pool actually drained")
	check(w.spend_mp(1) == false, "can't spend more than what's left")


func test_can_use_skill_checks_both_cooldown_and_mp() -> void:
	var w := Combatant.from_class("warrior", 1)
	var skill := {"id": "test_skill", "mp_cost": 10}
	check(w.can_use_skill(skill), "affordable and off cooldown")
	w.current_mp = 0
	check(not w.can_use_skill(skill), "not enough mp")
	w.current_mp = 999
	w.start_cooldown("test_skill", 5.0)
	check(not w.can_use_skill(skill), "on cooldown")


# ------------------------------------------------------------------- Talents

func test_base_tree_points_available_match_the_archetype_unlock_level() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(w.available_points("base") == 1, "1 point available at level 1")
	w.level = GameDB.archetype_unlock_level()
	check(w.available_points("base") == GameDB.tree_points("base"), "base tree fully available right at the archetype unlock level")
	check(w.available_points("archetype") == 0, "no archetype points yet exactly at the unlock level")
	w.level = GameDB.archetype_unlock_level() + 1
	check(w.available_points("archetype") == 1, "archetype points start accruing the level after unlock")


func test_spend_point_on_base_tree_entry_grants_its_skill() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(w.learned_skills().size() == 1, "only the basic attack known before spending anything")
	check(w.spend_point("base", "vanguard_strike") == true, "can spend the entry node immediately")
	check(w.learned_skills().has("vanguard_strike"), "spending the entry node actually grants its skill")


func test_spend_point_respects_thresholds_within_a_tree() -> void:
	var w := Combatant.from_class("warrior", GameDB.archetype_unlock_level())   # enough points to spend 5 in the base tree
	check(w.spend_point("base", "taunt") == false, "Taunt is gated behind a threshold, can't be taken as the very first point")
	w.spend_point("base", "vanguard_strike")
	check(w.spend_point("base", "taunt") == false, "still not enough points spent in the tree yet")
	w.spend_point("base", "hardened_plating")
	w.spend_point("base", "hardened_plating")
	w.spend_point("base", "hardened_plating")
	w.spend_point("base", "hardened_plating")
	check(w.spend_point("base", "taunt") == true, "threshold met, Taunt is now spendable")


func test_spend_point_respects_available_points_and_max_rank() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(w.spend_point("base", "hardened_plating") == true, "1 point available at level 1, spend succeeds")
	check(w.spend_point("base", "robust_frame") == false, "no points left to spend this level")
	w.level = 10
	for i in 10:
		w.spend_point("base", "hardened_plating")
	check(w.node_rank("base", "hardened_plating") == 4, "a node never exceeds its own max_rank even with points to spare")


func test_archetype_point_requires_and_sets_a_branch_choice() -> void:
	var w := Combatant.from_class("warrior", GameDB.archetype_unlock_level() + 1)
	check(w.spend_point("archetype", "weapon_flurry") == false, "spending an archetype point with no branch_id fails")
	check(w.spend_point("archetype", "weapon_flurry", "fighter") == true, "providing a valid branch_id (path) both unlocks the tree and spends the point")
	check(w.archetype_id == "fighter", "the path choice is recorded")
	check(w.learned_skills().has("weapon_flurry"), "its entry skill is learned")


func test_cannot_spend_specialization_without_an_archetype_first() -> void:
	var w := Combatant.from_class("warrior", GameDB.specialization_unlock_level() + 1)
	check(w.spend_point("specialization", "weaponmasters_edge") == false, "no path chosen yet, specialization spend fails")


func test_full_chain_from_base_to_mastery() -> void:
	var w := Combatant.from_class("warrior", GameDB.level_cap())
	check(w.spend_point("base", "vanguard_strike"), "base entry")
	check(w.spend_point("archetype", "weapon_flurry", "fighter"), "archetype entry picks the Fighter path")
	check(w.spend_point("specialization", "weaponmasters_edge"), "specialization entry -- same path, no branch_id needed")
	check(w.learned_skills().has("weaponmasters_edge"), "specialization skill learned")
	check(w.spend_point("mastery", "battlemasters_reckoning"), "mastery entry -- same path, no branch_id needed")
	check(w.learned_skills().has("battlemasters_reckoning"), "mastery skill learned")


func test_respec_clears_everything_and_can_change_class() -> void:
	var w := Combatant.from_class("warrior", GameDB.level_cap())
	w.spend_point("base", "vanguard_strike")
	w.spend_point("archetype", "weapon_flurry", "fighter")
	check(w.total_points_spent() == 2, "two points spent so far")
	check(w.respec_cost() > 0, "respeccing spent points costs something")
	w.respec("mage")
	check(w.class_id == "mage", "respec can change the base class entirely")
	check(w.archetype_id == "", "path choice cleared")
	check(w.total_points_spent() == 0, "all points refunded")
	check(w.level == GameDB.level_cap(), "level is untouched by a respec")


func test_loadout_save_and_activate_round_trips_the_full_build() -> void:
	var w := Combatant.from_class("warrior", GameDB.level_cap())
	w.spend_point("base", "vanguard_strike")
	w.spend_point("archetype", "weapon_flurry", "fighter")
	w.spend_point("specialization", "weaponmasters_edge")
	w.spend_point("mastery", "battlemasters_reckoning")
	check(w.save_loadout("Fighter Build"), "a fresh name saves fine")
	check(not w.save_loadout("Fighter Build"), "saving the same name again without overwrite fails")
	check(w.save_loadout("fighter build", true), "case-insensitive match lets overwrite succeed")

	w.respec("mage")
	check(w.class_id == "mage", "respec moved us off warrior entirely")

	check(w.activate_loadout("FIGHTER BUILD"), "activation finds the loadout case-insensitively")
	check(w.class_id == "warrior" and w.archetype_id == "fighter", "activation restores class and path")
	check(w.node_rank("base", "vanguard_strike") == 1, "base tier rank restored")
	check(w.node_rank("archetype", "weapon_flurry") == 1, "archetype tier rank restored")
	check(w.learned_skills().has("weaponmasters_edge"), "specialization skill restored")
	check(w.learned_skills().has("battlemasters_reckoning"), "mastery skill restored")


func test_loadout_management_rename_duplicate_delete() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.save_loadout("Alpha")
	check(not w.rename_loadout("Alpha", ""), "can't rename to a blank name")
	check(w.rename_loadout("Alpha", "Beta"), "rename succeeds")
	check(w.find_loadout_index("alpha") == -1, "old name is gone (case-insensitive check)")
	check(w.find_loadout_index("BETA") != -1, "new name is found case-insensitively")

	check(w.duplicate_loadout("Beta", "Gamma"), "duplicate succeeds under a new name")
	check(not w.duplicate_loadout("Beta", "gamma"), "duplicate refuses a case-insensitive clash")
	check(w.loadouts.size() == 2, "two distinct loadouts now exist")

	check(w.delete_loadout("GAMMA"), "delete is case-insensitive too")
	check(w.loadouts.size() == 1, "one loadout remains")
	check(not w.delete_loadout("nope"), "deleting a name that doesn't exist fails")


func test_loadout_cap_is_fifteen_per_character() -> void:
	var w := Combatant.from_class("warrior", 1)
	for i in Combatant.MAX_LOADOUTS:
		check(w.save_loadout("Build %d" % i), "loadout %d saves under the cap" % i)
	check(not w.save_loadout("One Too Many"), "the 16th distinct loadout is refused")
	check(w.save_loadout("Build 0", true), "overwriting an existing one at the cap still works")


func test_loadout_activation_leaves_now_illegal_points_unspent() -> void:
	var w := Combatant.from_class("warrior", GameDB.level_cap())
	w.spend_point("base", "vanguard_strike")
	w.spend_point("archetype", "weapon_flurry", "fighter")
	w.spend_point("specialization", "weaponmasters_edge")
	w.save_loadout("High Level Build")
	w.respec()
	w.level = GameDB.archetype_unlock_level() - 1   # now too low to ever have picked a path
	check(w.activate_loadout("High Level Build"), "activation still succeeds overall")
	check(w.archetype_id == "", "the archetype pick couldn't legally be replayed at this level, so it's simply skipped")
	check(w.node_rank("base", "vanguard_strike") == 1, "the base-tier point, still legal at this level, was restored")


func test_party_loadouts_round_trip_through_save_dict() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.save_loadout("Saved Build")
	var loaded := Combatant.from_save_dict(w.to_save_dict())
	check(loaded.loadouts.size() == 1, "the saved loadout survives the round trip")
	check(loaded.find_loadout_index("saved build") != -1, "its name is found case-insensitively after loading")


func test_stat_bonus_nodes_actually_affect_derived_stats() -> void:
	var w := Combatant.from_class("warrior", 1)
	var def_before := w.stat("def")
	w.spend_point("base", "hardened_plating")
	check(w.stat("def") == def_before + 1, "Hardened Plating's rank 1 adds +1 def")


func test_max_hp_bonus_node_adds_on_top_of_leveled_hp() -> void:
	var w := Combatant.from_class("warrior", 1)
	var hp_before := w.max_hp()
	w.spend_point("base", "robust_frame")
	check(w.max_hp() == hp_before + 5, "Robust Frame's rank 1 adds +5 max HP on top of the leveled base")


# ---------------------------------------------------------------- CombatMath

## passive_DR's K is now approved and locked (see CombatMath's
## mitigation_k() comment) -- duplicated literally here, rather than
## calling the production helper, so this test still catches an
## accidental change to the formula's shape or constants.
func _expected_mitigation_k(attacker_level: int) -> float:
	return 30.0 + float(attacker_level) * 4.0 + 0.12 * float(attacker_level) * float(attacker_level)


func test_resolve_damage_matches_the_power_and_defense_mitigation_formula() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var defender := Combatant.from_class("warrior", 10)
	var skill := attacker.basic_attack()
	var raw: float = attacker.stat("atk") * float(skill["power"])
	var defense: float = defender.stat("def")
	var passive_dr: float = minf(0.80, defense / (defense + _expected_mitigation_k(attacker.level)))
	var base_expected := maxi(1, int(round(raw * (1.0 - passive_dr))))
	var crit_expected := maxi(1, int(round(raw * (1.0 - passive_dr) * attacker.crit_multiplier())))
	var hp_before := defender.current_hp
	CombatMath.resolve_damage(attacker, skill, defender)
	var dealt := hp_before - defender.current_hp
	check(dealt == base_expected or dealt == crit_expected, "damage matches atk*power*(1-passive_DR), with or without a crit (5%% chance)")


func test_resolve_damage_uses_magic_stats_for_magic_skills() -> void:
	var mage := Combatant.from_class("mage", 10)
	var target := Combatant.from_class("mage", 10)
	var skill := mage.basic_attack()
	check(skill["kind"] == "magic", "sanity check: Mage's basic attack is a magic-kind skill")
	var raw: float = mage.stat("mag") * float(skill["power"])
	var defense: float = target.stat("mdf")
	var passive_dr: float = minf(0.80, defense / (defense + _expected_mitigation_k(mage.level)))
	var base_expected := maxi(1, int(round(raw * (1.0 - passive_dr))))
	var crit_expected := maxi(1, int(round(raw * (1.0 - passive_dr) * mage.crit_multiplier())))
	CombatMath.resolve_damage(mage, skill, target)
	var dealt := target.max_hp() - target.current_hp
	check(dealt == base_expected or dealt == crit_expected, "magic damage uses mag/mdf, not atk/def")


## No item/talent exists yet that can push a Combatant's own def/mdf high
## enough to actually hit the 80% cap through resolve_damage() end to end
## (see DESIGN.md's "80% is the cap on passive... mitigation"), so this
## just confirms the cap formula itself behaves correctly in isolation --
## a real end-to-end test can follow once gear/talents can push defense
## that high.
func test_passive_mitigation_formula_caps_at_80_percent() -> void:
	var enormous_defense := 1_000_000_000.0
	var passive_dr: float = minf(0.80, enormous_defense / (enormous_defense + _expected_mitigation_k(50)))
	check(is_equal_approx(passive_dr, 0.80), "an absurdly high defense still only mitigates 80%, never more")


func test_mitigation_k_matches_the_approved_locked_formula() -> void:
	check(is_equal_approx(CombatMath.mitigation_k(1), 34.12), "K(1) = 30 + 4 + 0.12 = 34.12")
	check(is_equal_approx(CombatMath.mitigation_k(10), 82.0), "K(10) = 30 + 40 + 12 = 82")
	check(is_equal_approx(CombatMath.mitigation_k(50), 530.0), "K(50) = 30 + 200 + 300 = 530")
	check(is_equal_approx(CombatMath.mitigation_k(100), 1630.0), "K(100) = 30 + 400 + 1200 = 1630, matching the approved reference table")
	var k := CombatMath.mitigation_k(30)
	check(is_equal_approx(k / (k + k), 0.5), "defense exactly equal to K(L) always yields exactly 50% mitigation")


# ------------------------------------------------------- EnemyBalanceGenerator

func test_enemy_balance_generator_defense_for_target_mitigation() -> void:
	var k := CombatMath.mitigation_k(40)
	check(is_equal_approx(EnemyBalanceGenerator.defense_for_target_mitigation(40, 0.5), k), "50% mitigation needs defense exactly equal to K(L)")
	check(is_equal_approx(EnemyBalanceGenerator.defense_for_target_mitigation(40, 0.8), k * 4.0), "80% mitigation needs defense = K(L) x 4, matching the approved reference table's 'Defense for 80%' column")


func test_enemy_balance_generator_defense_for_category_matches_the_approved_d_over_k_table() -> void:
	var k := CombatMath.mitigation_k(60)
	check(is_equal_approx(EnemyBalanceGenerator.defense_for_category("elite", 60), k * 0.25), "Elite's D/K is exactly 0.25 per the approved table")
	check(is_equal_approx(EnemyBalanceGenerator.defense_for_category("standard_boss", 60), k * 0.4286), "Standard boss's D/K is 0.4286")
	check(EnemyBalanceGenerator.defense_for_category("weak", 1) < EnemyBalanceGenerator.defense_for_category("endgame_boss", 1), "a weak enemy's defense sits far below an endgame boss's at the same level")


func test_enemy_balance_generator_derives_an_attack_stat_from_a_ttk_hit_fraction() -> void:
	# DESIGN.md's worked shape: raw = H*f/(1-r), attack_stat = raw/c.
	var raw := EnemyBalanceGenerator.raw_hit_for_fraction(1000.0, 0.05, 0.0)
	check(is_equal_approx(raw, 50.0), "a 5% hit on 1000 reference HP with no mitigation in the way is a flat 50 raw damage")
	var raw_mitigated := EnemyBalanceGenerator.raw_hit_for_fraction(1000.0, 0.05, 0.5)
	check(is_equal_approx(raw_mitigated, 100.0), "the same 5% target hit needs double the raw damage once 50% mitigation is accounted for")
	check(is_equal_approx(EnemyBalanceGenerator.attack_stat_for_raw_hit(100.0, 2.0), 50.0), "a 200% coefficient ability needs only half its raw target as the enemy's attack stat")


func test_crit_chance_and_multiplier_read_base_values_plus_stat_bonus() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(is_equal_approx(w.crit_chance(), 0.05), "base crit chance is 5%%")
	check(is_equal_approx(w.crit_multiplier(), 1.50), "base crit multiplier is 1.50x")
	w.equip("sharp_gloves")   # +10 crit_chance, +20 crit_damage
	check(is_equal_approx(w.crit_chance(), 0.15), "gear crit_chance bonus adds on top of the 5%% base")
	check(is_equal_approx(w.crit_multiplier(), 1.70), "gear crit_damage bonus adds on top of the 1.50x base")


func test_resolve_heal_restores_hp_scaled_by_magic() -> void:
	var healer := Combatant.from_class("cleric", 10)
	var ally := Combatant.from_class("cleric", 10)
	ally.current_hp = 1
	var skill := {"power": 1.0}
	var expected := int(round(healer.stat("mag") * 1.0))
	CombatMath.resolve_heal(healer, skill, ally)
	check(ally.current_hp == mini(1 + expected, ally.max_hp()), "heal restores mag*power HP, clamped to max")


# --------------------------------------------------------- Save/load & party

func test_combatant_save_dict_round_trips_through_json() -> void:
	var w := Combatant.from_class("warrior", GameDB.archetype_unlock_level() + 5, "Bram", "long", "heavy")
	w.spend_point("base", "vanguard_strike")
	w.spend_point("archetype", "weapon_flurry", "fighter")
	w.current_hp = 7
	w.current_mp = 3

	# Through JSON, not just the dict, since that's how SaveSystem actually
	# persists it (and JSON turns int ranks into floats, which from_save_dict
	# needs to tolerate).
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(w.to_save_dict()))
	var loaded := Combatant.from_save_dict(parsed)

	check(loaded.display_name == w.display_name, "display_name round-trips")
	check(loaded.class_id == "warrior", "class_id round-trips")
	check(loaded.level == w.level, "level round-trips")
	check(loaded.archetype_id == "fighter", "path choice round-trips")
	check(loaded.current_hp == 7 and loaded.current_mp == 3, "current resources round-trip")
	check(loaded.node_rank("base", "vanguard_strike") == 1, "spent talent points round-trip")
	check(loaded.learned_skills().has("weapon_flurry"), "learned skills survive the round trip")
	check(loaded.hair_id == "long", "appearance pick round-trips")
	check(loaded.body_type_id == "heavy", "body type round-trips")


func test_party_state_save_dict_round_trips_both_members() -> void:
	var p := PartyState.new()
	p.members.append(Combatant.from_class("warrior", 1))
	p.members.append(Combatant.from_class("cleric", 1))
	p.gold = 4200

	var d := p.to_save_dict()
	check(d["members"].size() == 2, "both permanent members are in the save dict")

	var loaded := PartyState.from_save_dict(d)
	check(loaded.members.size() == 2, "loading reconstructs both members")
	check(loaded.members[0].class_id == "warrior" and loaded.members[1].class_id == "cleric", "member order and class preserved")
	check(loaded.gold == 4200, "the shared party gold wallet round-trips too")


func test_party_gold_is_a_single_shared_wallet_not_per_character() -> void:
	var p := PartyState.new()
	check(p.gold == 0, "a fresh party starts with no gold -- income is still an open design question")
	p.add_gold(500)
	check(p.gold == 500, "add_gold credits the shared wallet")
	check(not p.spend_gold(600), "can't spend more than the wallet holds")
	check(p.gold == 500, "a failed spend leaves the wallet untouched")
	check(p.spend_gold(500), "spending exactly what's available succeeds")
	check(p.gold == 0, "the wallet is drained")


func test_crafter_rank_starts_at_apprentice_and_ranks_up_one_at_a_time() -> void:
	var p := PartyState.new()
	check(p.crafter_rank("blacksmith") == 1, "a fresh party starts every crafter at rank 1 (Apprentice)")
	check(GameDB.crafter_rank_title(p.crafter_rank("blacksmith")) == "Apprentice", "rank 1's title is Apprentice")
	for i in range(9):
		check(p.rank_up_crafter("blacksmith"), "rank-up %d of 9 succeeds -- nine quests reach the rank-10 cap" % (i + 1))
	check(p.crafter_rank("blacksmith") == 10, "nine rank-ups from 1 reach the cap of 10")
	check(GameDB.crafter_rank_title(10) == "Legendary", "rank 10's title is Legendary")
	check(not p.rank_up_crafter("blacksmith"), "can't rank up past the cap")
	check(p.crafter_rank("outfitter") == 1, "crafters rank up independently of each other")


func test_crafter_rank_for_level_matches_the_ten_five_level_tiers() -> void:
	check(GameDB.crafter_rank_for_level(1) == 1, "level 1 needs only rank 1 (1-10)")
	check(GameDB.crafter_rank_for_level(10) == 1, "level 10 is still within rank 1's range")
	check(GameDB.crafter_rank_for_level(11) == 2, "level 11 needs rank 2 (11-20)")
	check(GameDB.crafter_rank_for_level(91) == 10, "level 91 needs the rank-10 cap (91-100)")
	check(GameDB.crafter_rank_for_level(100) == 10, "level 100 also needs rank 10")


func test_can_craft_gates_on_crafter_rank_and_legendary_discovery() -> void:
	GameDB.items["_test_craft_output"] = {"id": "_test_craft_output", "name": "Test Blade", "rarity": "common", "level": 15, "slot": "main_hand", "weapon_category": "one_handed_sword", "bonuses": {"atk": 5}}
	GameDB.recipes["_test_recipe"] = {"id": "_test_recipe", "crafter_id": "blacksmith", "output_item_id": "_test_craft_output", "equipment_level": 15}
	GameDB.recipes["_test_legendary_recipe"] = {"id": "_test_legendary_recipe", "crafter_id": "blacksmith", "output_item_id": "_test_craft_output", "equipment_level": 15, "legendary": true}

	var p := PartyState.new()
	var w := Combatant.from_class("warrior", 15)
	check(not p.can_craft("_test_recipe"), "rank 1 (1-10) doesn't cover a level-15 recipe yet")
	check(not p.craft("_test_recipe", w), "craft() fails the same way can_craft() does")
	p.rank_up_crafter("blacksmith")
	check(p.can_craft("_test_recipe"), "rank 2 (11-20) now covers it")
	check(p.craft("_test_recipe", w), "crafting succeeds once gated open")
	check(w.equipped_item("main_hand") == "_test_craft_output", "craft() equips the output straight onto the target")

	check(not p.can_craft("_test_legendary_recipe"), "a legendary recipe still needs discovering even at the right rank")
	check(not p.learn_legendary_recipe("_test_recipe"), "learn_legendary_recipe refuses a non-legendary recipe")
	check(p.learn_legendary_recipe("_test_legendary_recipe"), "learning the legendary recipe succeeds")
	check(p.can_craft("_test_legendary_recipe"), "now it's craftable too")

	GameDB.recipes.erase("_test_recipe")
	GameDB.recipes.erase("_test_legendary_recipe")
	GameDB.items.erase("_test_craft_output")


func test_crafting_state_round_trips_through_save_dict() -> void:
	var p := PartyState.new()
	p.rank_up_crafter("outfitter")
	p.rank_up_crafter("outfitter")
	GameDB.recipes["_test_legendary_save"] = {"id": "_test_legendary_save", "crafter_id": "artificer", "output_item_id": "iron_sword", "equipment_level": 50, "legendary": true}
	p.learn_legendary_recipe("_test_legendary_save")

	var loaded := PartyState.from_save_dict(p.to_save_dict())
	check(loaded.crafter_rank("outfitter") == 3, "crafter rank survives a save/load round trip")
	check(loaded.knows_legendary_recipe("_test_legendary_save"), "known legendary recipes survive a save/load round trip")
	GameDB.recipes.erase("_test_legendary_save")


func test_save_system_writes_and_reads_a_real_file() -> void:
	var p := PartyState.new()
	var w := Combatant.from_class("mage", 12)
	w.spend_point("base", "arcane_missile")
	p.members.append(w)
	p.members.append(Combatant.from_class("cleric", 1))

	SaveSystem.save_party(p)
	check(SaveSystem.has_save(), "a save file now exists on disk")

	var loaded := SaveSystem.load_party()
	check(loaded.members.size() == 2, "both members loaded back from disk")
	check(loaded.members[0].class_id == "mage" and loaded.members[0].level == 12, "the saved character's class/level survive a real file round trip")
	check(loaded.members[0].node_rank("base", "arcane_missile") == 1, "spent talent points survive a real file round trip")


# -------------------------------------------------------------- Gear/equipment

func test_equipping_an_item_adds_its_stat_bonuses() -> void:
	var w := Combatant.from_class("warrior", 1)
	var before := w.stat("atk")
	w.equip("iron_sword")
	check(w.stat("atk") == before + 4, "Iron Sword's +4 atk is reflected in stat()")
	check(w.equipped_item("main_hand") == "iron_sword", "equipped_item reports what's in the main_hand slot")


func test_equipping_a_second_weapon_replaces_the_first() -> void:
	var w := Combatant.from_class("warrior", 1)
	var base_atk := w.stat("atk")
	w.equip("iron_sword")      # +4 atk
	w.equip("oak_staff")       # +4 mag, no atk bonus -- should replace, not stack
	check(w.equipped_item("main_hand") == "oak_staff", "the second weapon replaces the first in the same slot")
	check(w.stat("atk") == base_atk, "the first weapon's bonus is gone once replaced")


func test_different_slots_stack_independently() -> void:
	var w := Combatant.from_class("warrior", 1)
	var base_atk := w.stat("atk")
	var base_def := w.stat("def")
	w.equip("iron_sword")      # main_hand: +4 atk
	w.equip("goblin_hide_armor")  # chest: +5 def, +2 mdf
	check(w.stat("atk") == base_atk + 4, "weapon bonus still applies alongside armor")
	check(w.stat("def") == base_def + 5, "armor bonus applies in its own slot")


func test_unequip_removes_the_bonus() -> void:
	var w := Combatant.from_class("warrior", 1)
	var base_atk := w.stat("atk")
	w.equip("iron_sword")
	w.unequip("main_hand")
	check(w.stat("atk") == base_atk, "unequipping removes the stat bonus")
	check(w.equipped_item("main_hand") == "", "the slot is empty again")


func test_equipped_gear_round_trips_through_save_load() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("iron_sword")
	w.equip("traveler_charm")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(w.to_save_dict()))
	var loaded := Combatant.from_save_dict(parsed)
	check(loaded.equipped_item("main_hand") == "iron_sword", "main_hand slot survives a save/load round trip")
	check(loaded.equipped_item("neck") == "traveler_charm", "neck slot survives a save/load round trip")


func test_ring_items_fill_both_ring_slots_before_replacing() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("brute_fang_pendant")
	check(w.equipped_item("ring_1") == "brute_fang_pendant", "first ring goes into ring_1")
	w.equip("brute_fang_pendant")
	check(w.equipped_item("ring_2") == "brute_fang_pendant", "second ring goes into ring_2, not replacing ring_1")
	w.equip("brute_fang_pendant")
	check(w.equipped_item("ring_1") == "brute_fang_pendant" and w.equipped_item("ring_2") == "brute_fang_pendant", "a third ring replaces ring_1 once both are full")


func test_equip_is_gated_on_the_items_required_level() -> void:
	GameDB.items["_test_high_level_sword"] = {
		"id": "_test_high_level_sword", "name": "Test Sword", "rarity": "common", "level": 20,
		"slot": "main_hand", "weapon_category": "one_handed_sword", "bonuses": {"atk": 100},
	}
	var low := Combatant.from_class("warrior", 19)
	check(not low.equip("_test_high_level_sword"), "equip() refuses an item above the character's level")
	check(low.equipped_item("main_hand") == "", "a refused equip changes nothing")
	var high := Combatant.from_class("warrior", 20)
	check(high.equip("_test_high_level_sword"), "the same item succeeds right at its required level")
	GameDB.items.erase("_test_high_level_sword")


func test_rarity_table_has_the_five_approved_tiers_no_mythic() -> void:
	check(GameDB.RARITY_IDS.size() == 5, "exactly five rarities -- Mythic is explicitly removed")
	check(not GameDB.RARITY_IDS.has("mythic"), "Mythic specifically must not be present")
	check(GameDB.rarity_index("common") < GameDB.rarity_index("legendary"), "rarity_index orders low to high")
	for id in GameDB.RARITY_IDS:
		var r := GameDB.rarity_def(id)
		check(String(r["name"]) != "" and String(r["color"]) != "", "%s has a name and a color" % id)


func test_crafter_table_has_the_four_approved_crafters() -> void:
	check(GameDB.CRAFTER_IDS.size() == 4, "exactly four crafters -- consolidated down from an earlier eight")
	for id in GameDB.CRAFTER_IDS:
		var c := GameDB.crafter_def(id)
		check(String(c["name"]) != "" and String(c["scope"]) != "", "%s has a name and a scope" % id)


func test_weapon_power_by_level_matches_the_approved_reference_table() -> void:
	check(GameDB.weapon_power(1) == 10, "level 1 P = 10")
	check(GameDB.weapon_power(50) == 265, "level 50 P = 265")
	check(GameDB.weapon_power(100) == 1350, "level 100 P = 1350")
	check(GameDB.WEAPON_POWER_BY_LEVEL.size() == 21, "21 entries -- 1, then every multiple of 5 up to 100")


func test_source_quality_factors_match_the_approved_table() -> void:
	check(is_equal_approx(GameDB.source_quality_factor("vendor"), 0.80), "vendor = 0.80")
	check(is_equal_approx(GameDB.source_quality_factor("regular_monster"), 1.00), "regular monster = 1.00")
	check(is_equal_approx(GameDB.source_quality_factor("boss_legendary"), 1.50), "boss legendary = 1.50, the highest factor")


func test_weapon_guaranteed_attack_applies_power_source_and_enhancement() -> void:
	var base := GameDB.weapon_guaranteed_attack(100, 1.0, "regular_monster")
	check(base == 1350, "P(100) x 1.0 power factor x 1.00 source x +0 enhancement = 1350")
	var enhanced := GameDB.weapon_guaranteed_attack(100, 1.0, "regular_monster", 10)
	check(enhanced == 2025, "+10 enhancement is x1.50, matching Combatant's own enhancement math (1350 x 1.5 = 2025)")
	var boss := GameDB.weapon_guaranteed_attack(100, 1.0, "boss")
	check(boss == 1823, "a boss source's 1.35 factor is applied on top of P (1350 x 1.35 = 1822.5, rounds to 1823)")


func test_armor_slot_shares_sum_to_the_full_budget() -> void:
	var total := 0.0
	for slot in GameDB.ARMOR_SLOT_SHARES:
		total += float(GameDB.ARMOR_SLOT_SHARES[slot])
	check(is_equal_approx(total, 1.0), "chest/legs/head/shoulders/gloves/boots/back/belt shares sum to the full 100% budget")


func test_armor_slot_stat_budget_applies_share_and_type_factor() -> void:
	check(is_equal_approx(GameDB.armor_slot_stat_budget(1000.0, "chest", "heavy", "pdef"), 375.0), "1000 x 25% chest share x 1.50 heavy pdef factor = 375")
	check(is_equal_approx(GameDB.armor_slot_stat_budget(1000.0, "chest", "cloth", "matk"), 250.0), "1000 x 25% chest share x 1.00 cloth matk factor = 250")
	check(is_equal_approx(GameDB.armor_slot_stat_budget(1000.0, "legs", "medium", "patk"), 150.0), "1000 x 20% legs share x 0.75 medium patk factor = 150")


func test_armor_set_progress_tracks_equipped_pieces_and_cumulative_thresholds() -> void:
	GameDB.items["_test_set_chest"] = {"id": "_test_set_chest", "name": "Test Chest", "rarity": "epic", "level": 1, "slot": "chest", "bonuses": {}}
	GameDB.items["_test_set_legs"] = {"id": "_test_set_legs", "name": "Test Legs", "rarity": "epic", "level": 1, "slot": "legs", "bonuses": {}}
	GameDB.items["_test_set_boots"] = {"id": "_test_set_boots", "name": "Test Boots", "rarity": "legendary", "level": 1, "slot": "boots", "bonuses": {}}
	GameDB.sets["_test_armor_set"] = {
		"id": "_test_armor_set", "name": "Test Set", "slot_type": "armor",
		"items": {"chest": "_test_set_chest", "legs": "_test_set_legs", "boots": "_test_set_boots"},
	}

	var w := Combatant.from_class("warrior", 1)
	check(w.active_set_progress().is_empty(), "no pieces equipped yet -- nothing to report")
	w.equip("_test_set_chest")
	var progress: Dictionary = w.active_set_progress()
	check(progress["_test_armor_set"]["equipped"] == 1, "one piece equipped so far")
	check(progress["_test_armor_set"]["thresholds_met"].is_empty(), "1 piece doesn't reach the 2-piece threshold")
	w.equip("_test_set_legs")
	check(w.active_set_progress()["_test_armor_set"]["thresholds_met"] == [2], "2 pieces hits the first cumulative threshold")
	w.equip("_test_set_boots")
	check(w.active_set_progress()["_test_armor_set"]["thresholds_met"] == [2], "3 pieces still only meets the 2-piece threshold, not 4")

	GameDB.sets.erase("_test_armor_set")
	GameDB.items.erase("_test_set_chest")
	GameDB.items.erase("_test_set_legs")
	GameDB.items.erase("_test_set_boots")


func test_ring_set_progress_uses_its_own_two_piece_track() -> void:
	GameDB.items["_test_ring_a"] = {"id": "_test_ring_a", "name": "Test Ring A", "rarity": "epic", "level": 1, "slot": "ring", "bonuses": {}}
	GameDB.items["_test_ring_b"] = {"id": "_test_ring_b", "name": "Test Ring B", "rarity": "epic", "level": 1, "slot": "ring", "bonuses": {}}
	GameDB.sets["_test_ring_set"] = {"id": "_test_ring_set", "name": "Test Ring Set", "slot_type": "ring", "items": ["_test_ring_a", "_test_ring_b"]}

	var w := Combatant.from_class("warrior", 1)
	w.equip("_test_ring_a")
	check(w.active_set_progress()["_test_ring_set"]["thresholds_met"].is_empty(), "one ring isn't the pair yet")
	w.equip("_test_ring_b")
	check(w.active_set_progress()["_test_ring_set"]["thresholds_met"] == [2], "both rings equipped (either slot) completes the two-piece track")

	GameDB.sets.erase("_test_ring_set")
	GameDB.items.erase("_test_ring_a")
	GameDB.items.erase("_test_ring_b")


func test_enhance_raises_level_one_at_a_time_up_to_the_plus_10_cap() -> void:
	var w := Combatant.from_class("warrior", 1)
	check(not w.enhance("main_hand"), "can't enhance an empty slot")
	w.equip("iron_sword")
	check(w.enhancement_level("main_hand") == 0, "a freshly equipped item starts at +0")
	for i in range(10):
		check(w.enhance("main_hand"), "+%d succeeds -- guaranteed success per DESIGN.md" % (i + 1))
	check(w.enhancement_level("main_hand") == 10, "ten successful enhances reach the +10 cap")
	check(not w.enhance("main_hand"), "can't enhance past +10")


func test_enhancement_scales_guaranteed_base_stats_additively_not_compounded() -> void:
	GameDB.items["_test_enhance_sword"] = {
		"id": "_test_enhance_sword", "name": "Test Sword", "rarity": "common", "level": 1,
		"slot": "main_hand", "weapon_category": "one_handed_sword", "bonuses": {"atk": 100},
	}
	var w := Combatant.from_class("warrior", 1)
	var base_atk := w.stat("atk")
	w.equip("_test_enhance_sword")
	check(w.stat("atk") == base_atk + 100, "+0 grants the flat 100 atk with no scaling yet")
	for i in range(3):
		w.enhance("main_hand")
	check(w.stat("atk") == base_atk + 115, "+3 adds 3 x 5%% = 15%% additively (115), not compounded")
	for i in range(7):
		w.enhance("main_hand")
	check(w.stat("atk") == base_atk + 150, "+10 is exactly x1.50 on the guaranteed base stat")
	GameDB.items.erase("_test_enhance_sword")


func test_enhancement_level_is_discarded_with_the_item_on_unequip_or_replace() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("iron_sword")
	w.enhance("main_hand")
	w.enhance("main_hand")
	check(w.enhancement_level("main_hand") == 2, "two enhances landed")
	w.unequip("main_hand")
	check(w.enhancement_level("main_hand") == 0, "unequipping discards the enhancement level along with the item")
	w.equip("iron_sword")
	check(w.enhancement_level("main_hand") == 0, "re-equipping (even the same item id) starts fresh at +0 -- there's no inventory to remember the old copy's level")


func test_enhancement_does_not_affect_other_slots_or_two_handed_offhand_clear() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("wooden_buckler")
	w.enhance("off_hand")
	check(w.enhancement_level("off_hand") == 1, "off_hand enhanced independently")
	w.equip("iron_sword")
	check(w.enhancement_level("off_hand") == 1, "a one-handed main_hand equip leaves off_hand's enhancement untouched")
	w.equip("oak_staff")   # two-handed -- clears off_hand entirely
	check(w.enhancement_level("off_hand") == 0, "equipping a two-hander clears off_hand's enhancement along with the slot itself")


func test_enhancement_round_trips_through_save_and_load() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("iron_sword")
	w.enhance("main_hand")
	w.enhance("main_hand")
	var loaded := Combatant.from_save_dict(w.to_save_dict())
	check(loaded.enhancement_level("main_hand") == 2, "enhancement level survives a save/load round trip")


func test_attack_interval_comes_from_the_equipped_weapon_category() -> void:
	var w := Combatant.from_class("warrior", 1)
	var unarmed := w.attack_interval("main_hand")
	check(is_equal_approx(unarmed, float(w.basic_attack()["cooldown"])), "unarmed falls back to the class's flat basic_attack cooldown")
	w.equip("iron_sword")      # one_handed_sword: 0.75s base
	check(is_equal_approx(w.attack_interval("main_hand"), 0.75), "the weapon's own base_interval replaces the flat cooldown")
	check(is_equal_approx(w.basic_attack()["cooldown"], 0.75), "basic_attack() reports the same interval")


func test_attack_speed_bonus_shortens_the_interval() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("iron_sword")
	check(w.attack_speed_bonus() == 0.0, "no atk_speed stat granted yet, no bonus")
	w.equip("swift_boots")     # +20 atk_speed -- a 0.20 fractional bonus
	check(is_equal_approx(w.attack_speed_bonus(), 0.20), "attack_speed_bonus reads the equipped atk_speed stat as a fraction")
	check(is_equal_approx(w.attack_interval("main_hand"), 0.75 / 1.20), "attack_interval = base_interval / (1 + attack_speed_bonus)")


func test_two_handed_weapon_clears_the_off_hand() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.equip("wooden_buckler")
	check(w.equipped_item("off_hand") == "wooden_buckler", "buckler equips fine with nothing in main_hand")
	w.equip("oak_staff")       # mage_staff: 2-handed
	check(w.equipped_item("main_hand") == "oak_staff", "the two-hander equips into main_hand")
	check(w.equipped_item("off_hand") == "", "equipping a two-hander clears whatever was in off_hand")
	w.equip("wooden_buckler")
	check(w.equipped_item("off_hand") == "", "equipping into off_hand while main_hand is two-handed is a no-op")


func test_dual_wield_requires_an_eligible_rogue_path() -> void:
	var r := Combatant.from_class("rogue", GameDB.archetype_unlock_level() + 1)
	r.equip("iron_sword")
	r.equip("rusty_dagger", "off_hand")
	check(r.equipped_item("off_hand") == "", "no path chosen yet, a second weapon can't go in off_hand")
	check(not r.is_dual_wielding(), "not dual wielding without an eligible path")

	r.spend_point("archetype", "riposte", "duelist")
	r.equip("rusty_dagger", "off_hand")
	check(r.equipped_item("off_hand") == "rusty_dagger", "Duelist is dual-wield eligible, so the second weapon equips")
	check(r.is_dual_wielding(), "both hands hold a weapon and the path is eligible")

	var w := Combatant.from_class("warrior", 1)
	w.equip("iron_sword")
	w.equip("rusty_dagger", "off_hand")
	check(w.equipped_item("off_hand") == "", "Warrior is never dual-wield eligible")


func test_two_handed_weapon_can_never_go_in_off_hand_even_explicitly() -> void:
	var r := Combatant.from_class("rogue", GameDB.archetype_unlock_level() + 1)
	r.spend_point("archetype", "riposte", "duelist")
	r.equip("oak_staff", "off_hand")   # mage_staff is 2-handed
	check(r.equipped_item("off_hand") == "", "an explicit off_hand target still can't hold a two-handed weapon")


func test_dual_wield_alternates_hands_with_their_own_interval_and_power() -> void:
	var r := Combatant.from_class("rogue", GameDB.archetype_unlock_level() + 1)
	r.spend_point("archetype", "riposte", "duelist")
	r.equip("iron_sword")      # main_hand, one_handed_sword 0.75s
	r.equip("rusty_dagger", "off_hand")    # dagger 0.50s
	check(r.is_dual_wielding(), "both hands hold a weapon on an eligible path")

	var raw_power: float = float(r.basic_attack()["power"])
	var first := r.basic_attack()
	check(is_equal_approx(float(first["cooldown"]), 0.75 / 1.25), "first swing uses main_hand's interval with the +25% dual-wield bonus")
	check(is_equal_approx(float(first["power"]), raw_power), "the main-hand swing deals full power")
	r.start_cooldown(first["id"], float(first["cooldown"]))

	var second := r.basic_attack()
	check(is_equal_approx(float(second["cooldown"]), 0.50 / 1.25), "second swing alternates to off_hand's own interval")
	check(is_equal_approx(float(second["power"]), raw_power * 0.75), "the off-hand swing deals 75% power")
	r.start_cooldown(second["id"], float(second["cooldown"]))

	var third := r.basic_attack()
	check(is_equal_approx(float(third["cooldown"]), 0.75 / 1.25), "third swing alternates back to main_hand")


func test_roll_loot_respects_chance_edges() -> void:
	var certain: Array[String] = GameDB.roll_loot("slime")
	# slime's only loot entry is 0.2 chance; can't assert on a random roll
	# directly, so instead check the deterministic 0%/100% edges below.
	check(true, "sanity: roll_loot runs without error (%s)" % [certain])

	var always := {"id": "_test_always", "loot": [{"item_id": "iron_sword", "chance": 1.0}]}
	GameDB.monsters["_test_always"] = always
	check(GameDB.roll_loot("_test_always") == ["iron_sword"], "a 100%% chance loot entry always drops")

	var never := {"id": "_test_never", "loot": [{"item_id": "iron_sword", "chance": 0.0}]}
	GameDB.monsters["_test_never"] = never
	check(GameDB.roll_loot("_test_never").is_empty(), "a 0%% chance loot entry never drops")
	GameDB.monsters.erase("_test_always")
	GameDB.monsters.erase("_test_never")


# ---------------------------------------------------------- Status effects

func test_status_effect_def_and_validation_cover_the_whole_taxonomy() -> void:
	check(GameDB.status_effects.size() == 39, "39 status effects loaded, got %d" % GameDB.status_effects.size())
	check(GameDB.status_effect_def("bleeding")["category"] == "dot", "status_effect_def returns the right shape")


func test_apply_status_sets_has_status_and_magnitude() -> void:
	var c := Combatant.from_class("warrior", 1)
	check(not c.has_status("might"), "no status before applying")
	c.apply_status("might", 5.0, 10.0, "caster_a")
	check(c.has_status("might"), "has_status true once applied")
	check(c.status_magnitude("might") == 10.0, "status_magnitude reads the applied magnitude")
	check(not c.has_status("fortify"), "an unrelated effect is unaffected")


func test_reapplying_from_the_same_source_refreshes_rather_than_stacks() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("weaken", 2.0, 5.0, "caster_a")
	c.apply_status("weaken", 9.0, 5.0, "caster_a")
	check(c.status_magnitude("weaken") == 5.0, "same source replaces, doesn't add, magnitude")
	c.tick_statuses(5.0)
	check(c.has_status("weaken"), "refreshed duration (9s) survives a 5s tick that would've expired the original 2s")


func test_different_sources_are_tracked_independently_and_report_the_strongest() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("weaken", 10.0, 5.0, "caster_a")
	c.apply_status("weaken", 1.0, 20.0, "caster_b")
	check(c.status_magnitude("weaken") == 20.0, "non-stacking duplicates report whichever instance is strongest")
	c.tick_statuses(1.5)
	check(c.status_magnitude("weaken") == 5.0, "caster_b's short instance expired; caster_a's independent instance remains")


func test_intensity_stacking_accumulates_and_caps() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("barrier", 10.0, 30.0)
	c.apply_status("barrier", 10.0, 30.0, "other_source")
	check(c.status_magnitude("barrier") == 60.0, "intensity stacking adds across applications regardless of source")
	var def := GameDB.status_effect_def("barrier")
	c.apply_status("barrier", 10.0, float(def["stack_cap"]))
	check(c.status_magnitude("barrier") == float(def["stack_cap"]), "intensity stacking caps at stack_cap")


func test_tick_statuses_expires_effects_whose_duration_runs_out() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("stun", 1.0, 0.0, "a")
	c.tick_statuses(0.5)
	check(c.has_status("stun"), "still active before duration elapses")
	c.tick_statuses(0.6)
	check(not c.has_status("stun"), "expired once duration elapses")


func test_is_controlled_checks_the_control_verb_not_the_status_id() -> void:
	var c := Combatant.from_class("warrior", 1)
	check(not c.is_controlled("stun"), "not stunned initially")
	c.apply_status("freeze", 1.0, 0.0, "a")
	check(c.is_controlled("stun"), "Freeze and Stun are different ids that both enforce the \"stun\" control verb")
	c.remove_status("freeze")
	c.apply_status("stun", 1.0, 0.0, "a")
	check(c.is_controlled("stun"), "Stun itself also enforces \"stun\"")


func test_stat_affecting_buffs_and_debuffs_fold_into_stat_bonus() -> void:
	var c := Combatant.from_class("warrior", 1)
	var base_atk := c.stat("atk")
	c.apply_status("might", 5.0, 15.0, "a")
	check(c.stat("atk") == base_atk + 15, "Might's +sign adds to atk")
	c.apply_status("weaken", 5.0, 4.0, "b")
	check(c.stat("atk") == base_atk + 15 - 4, "Weaken's -sign subtracts, independent of Might's +sign on the same stat")


func test_cleanse_removes_only_cleanse_eligible_effects() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("bleeding", 5.0, 0.1, "a")   # cleanse_eligible: true
	c.apply_status("might", 5.0, 10.0, "a")     # cleanse_eligible: false
	c.cleanse()
	check(not c.has_status("bleeding"), "cleanse strips a cleanse_eligible dot")
	check(c.has_status("might"), "cleanse leaves a non-cleanse_eligible buff alone")


func test_barrier_absorbs_damage_before_hp_loss() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("barrier", 10.0, 50.0, "a")
	var hp_before := c.current_hp
	var dealt := c.take_damage(30)
	check(dealt == 0, "fully absorbed hit deals no HP damage")
	check(c.current_hp == hp_before, "HP untouched while the barrier covers the hit")
	check(c.status_magnitude("barrier") == 20.0, "barrier's pool shrinks by the absorbed amount")
	dealt = c.take_damage(50)
	check(dealt == 30, "only the overflow past the remaining 20-point barrier reaches HP")
	check(not c.has_status("barrier"), "barrier is consumed once its pool hits 0")


func test_taking_damage_breaks_sleep() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("sleep", 5.0, 0.0, "a")
	check(c.is_controlled("sleep"), "asleep before taking damage")
	c.take_damage(5)
	check(not c.is_controlled("sleep"), "any damage that reaches HP breaks sleep")


func test_regeneration_and_replenishment_tick_flat_amounts() -> void:
	var c := Combatant.from_class("cleric", 5)
	c.take_damage(c.max_hp() - 1)
	c.current_mp = 0
	c.apply_status("regeneration", 10.0, 7.0, "a")
	c.apply_status("replenishment", 10.0, 3.0, "a")
	c.tick_statuses(1.0)
	check(c.current_hp == 8, "Regeneration ticks its flat magnitude onto HP every tick_interval")
	check(c.current_mp == 3, "Replenishment ticks its flat magnitude onto MP every tick_interval")


func test_dot_tick_damages_the_target_using_the_snapshotted_source() -> void:
	var attacker := Combatant.from_class("mage", 10)
	var defender := Combatant.from_class("warrior", 10)
	defender.apply_status("burning", 10.0, 0.5, "mage", attacker)
	var hp_before := defender.current_hp
	defender.tick_statuses(1.0)
	check(defender.current_hp < hp_before, "a dot tick dealt damage on its tick_interval")


func test_vulnerability_increases_damage_taken() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var plain := Combatant.from_class("warrior", 10)
	var vulnerable := Combatant.from_class("warrior", 10)
	vulnerable.apply_status("vulnerability", 5.0, 50.0, "a")
	var skill: Dictionary = attacker.basic_attack()
	# Both targets start with identical stats/HP, so any damage difference
	# can only come from the Vulnerability multiplier -- crit is still
	# randomized on both sides, so this compares totals across many swings
	# rather than asserting on a single roll (avoids ~5% flakiness).
	var plain_total := 0
	var vulnerable_total := 0
	for i in 40:
		plain.current_hp = plain.max_hp()
		vulnerable.current_hp = vulnerable.max_hp()
		# Post-hit invincibility (Phase 6) would otherwise make every swing
		# after the first whiff regardless of Vulnerability, since neither
		# target ever gets a chance to tick it back down between iterations.
		plain._invincible_remaining = 0.0
		vulnerable._invincible_remaining = 0.0
		plain_total += CombatMath.resolve_damage(attacker, skill, plain)
		vulnerable_total += CombatMath.resolve_damage(attacker, skill, vulnerable)
	check(vulnerable_total > plain_total, "Vulnerability's damage_taken bonus increases total damage dealt")


func test_exposed_raises_the_defenders_effective_crit_chance() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var defender := Combatant.from_class("warrior", 10)
	defender.apply_status("exposed", 5.0, 10000.0, "a")   # pushes the roll past 100%, guaranteeing a crit
	var skill: Dictionary = attacker.basic_attack()
	var atk: int = attacker.stat("atk")
	var defense: int = defender.stat("def")
	var raw: float = atk * float(skill.get("power", 1.0))
	var passive_dr: float = minf(0.80, defense / (defense + _expected_mitigation_k(attacker.level)))
	var expected := maxi(1, int(round(raw * (1.0 - passive_dr) * attacker.crit_multiplier())))
	check(CombatMath.resolve_damage(attacker, skill, defender) == expected, "Exposed's crit_chance_taken guarantees the crit roll")


func test_mortal_wound_reduces_healing_received() -> void:
	var caster := Combatant.from_class("cleric", 10)
	var target := Combatant.from_class("warrior", 10)
	target.apply_status("mortal_wound", 5.0, 50.0, "a")
	target.current_hp = 1
	var skill := {"kind": "heal", "power": 1.0}
	var healed := CombatMath.resolve_heal(caster, skill, target)
	var expected := int(round(caster.stat("mag") * 1.0 * 0.5))
	check(healed == expected, "Mortal Wound's healing_received penalty halves the heal at magnitude 50")


func test_blind_sometimes_causes_the_attacker_to_miss_entirely() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var defender := Combatant.from_class("warrior", 10)
	attacker.apply_status("blind", 30.0, 0.0, "a")
	var skill: Dictionary = attacker.basic_attack()
	var saw_a_miss := false
	var saw_a_hit := false
	for i in 200:
		defender.current_hp = defender.max_hp()
		defender._invincible_remaining = 0.0   # see the Vulnerability test above
		if CombatMath.resolve_damage(attacker, skill, defender) == 0:
			saw_a_miss = true
		else:
			saw_a_hit = true
	check(saw_a_miss and saw_a_hit, "Blind causes some but not all attacks to miss entirely")


func test_stun_and_disarm_block_attacks_but_root_does_not() -> void:
	var c := Combatant.from_class("warrior", 1)
	check(not c.is_controlled("stun") and not c.is_controlled("disarm") and not c.is_controlled("root"), "unaffected by default")
	c.apply_status("root", 5.0, 0.0, "a")
	check(not c.is_controlled("stun") and not c.is_controlled("disarm"), "Root alone doesn't block attacks (only movement, enforced at the CombatBody2D level)")
	c.apply_status("stun", 5.0, 0.0, "a")
	check(c.is_controlled("stun"), "Stun blocks actions")


# ---------------------------------------------------- Active defense (Phase 6)

func test_shield_grants_passive_block_chance() -> void:
	var c := Combatant.from_class("warrior", 1)
	check(not c.has_shield(), "no off_hand item at all -- no shield")
	check(c.passive_block_chance() == 0.0, "no block chance without a shield")
	c.equip("wooden_buckler")
	check(c.has_shield(), "wooden_buckler is tagged kind=shield")
	check(is_equal_approx(c.passive_block_chance(), 0.10), "base passive block is 10% with a shield equipped, per DESIGN.md's suggestion")


func test_parry_is_exclusive_to_the_duelist_path() -> void:
	var rogue := Combatant.from_class("rogue", 10)
	check(not rogue.can_parry(), "no archetype picked yet")
	rogue.archetype_id = "duelist"
	check(rogue.can_parry(), "duelist can parry")
	rogue.archetype_id = "mercenary"
	check(not rogue.can_parry(), "mercenary (also dual-wield eligible) still cannot parry -- parry is duelist-only")
	check(rogue.passive_parry_chance() == 0.0, "no parry chance once ineligible")


func test_dodge_block_parry_cap_at_30_percent() -> void:
	var c := Combatant.from_class("warrior", 1)
	c.apply_status("evasion", 5.0, 10000.0, "a")
	check(is_equal_approx(c.passive_dodge_chance(), 0.30), "passive dodge caps at 30% even with a huge Evasion bonus")


func test_passive_dodge_sometimes_avoids_the_hit_entirely() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var skill: Dictionary = attacker.basic_attack()
	var saw_a_miss := false
	var saw_a_hit := false
	# A fresh defender each iteration sidesteps post-hit invincibility
	# entirely, isolating the dodge roll itself.
	for i in 200:
		var defender := Combatant.from_class("warrior", 10)
		defender.apply_status("evasion", 5.0, 10000.0, "a")
		if CombatMath.resolve_damage(attacker, skill, defender) == 0:
			saw_a_miss = true
		else:
			saw_a_hit = true
	check(saw_a_miss and saw_a_hit, "passive dodge (capped at 30%) sometimes avoids the hit, sometimes doesn't")


func test_passive_block_fully_negates_an_eligible_physical_hit() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var saw_a_miss := false
	var saw_a_hit := false
	for i in 200:
		var defender := Combatant.from_class("warrior", 10)
		defender.equip("wooden_buckler")
		var skill: Dictionary = attacker.basic_attack()
		if CombatMath.resolve_damage(attacker, skill, defender) == 0:
			saw_a_miss = true
		else:
			saw_a_hit = true
	check(saw_a_miss and saw_a_hit, "a shield's passive block (10%) sometimes fully negates the hit")


func test_immunity_and_invincibility_fully_negate_damage() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	var defender := Combatant.from_class("warrior", 10)
	defender.apply_status("immunity", 5.0, 0.0, "a")
	var skill: Dictionary = attacker.basic_attack()
	check(CombatMath.resolve_damage(attacker, skill, defender) == 0, "Immunity fully negates damage")
	defender.remove_status("immunity")
	check(CombatMath.resolve_damage(attacker, skill, defender) > 0, "immunity gone, the next hit lands and starts invincibility")
	check(defender.is_invincible(), "post-hit invincibility is now active")
	check(CombatMath.resolve_damage(attacker, skill, defender) == 0, "a second hit within the invincibility window is fully negated")
	defender.tick_statuses(1.1)
	check(not defender.is_invincible(), "invincibility window (~1s) has elapsed")
	check(CombatMath.resolve_damage(attacker, skill, defender) > 0, "hits land normally again once invincibility expires")


# --------------------------------------------- Knockback & stagger (Phase 6)

func test_landing_a_physical_hit_applies_hitstun_and_rolls_knockback() -> void:
	var attacker := Combatant.from_class("warrior", 10)
	attacker.equip("iron_sword")   # one_handed_sword -> "medium" impact
	var defender := Combatant.from_class("mage", 10)   # archetype_id "" -> 0% knockback_resistance
	check(not defender.is_hitstunned(), "no hitstun before being hit")
	var skill: Dictionary = attacker.basic_attack()
	CombatMath.resolve_damage(attacker, skill, defender)
	check(defender.is_hitstunned(), "a landed medium-impact hit applies hitstun")
	check(defender.consume_pending_knockback() == "medium", "0%% knockback_resistance means the hit always also queues an actual knockback")
	check(defender.consume_pending_knockback() == "", "consuming the pending knockback clears it")


func test_magic_skills_never_cause_knockback() -> void:
	var attacker := Combatant.from_class("mage", 10)
	attacker.equip("oak_staff")   # mage_staff has no impact tier at all
	var defender := Combatant.from_class("mage", 10)
	var skill: Dictionary = {"id": "bolt", "kind": "magic", "power": 1.0}
	CombatMath.resolve_damage(attacker, skill, defender)
	check(not defender.is_hitstunned(), "a magic skill never applies hitstun/knockback")
	check(defender.consume_pending_knockback() == "", "no pending knockback from a magic hit")


func test_monster_tier_drives_knockback_resistance_and_elite_stagger_gain() -> void:
	var boss_def := {
		"id": "_test_boss", "name": "Test Boss", "level": 10, "tier": "boss",
		"base_stats": {"hp": 500, "mp": 0, "atk": 20, "def": 20, "mag": 1, "mdf": 1},
		"xp_yield": 0,
		"basic_attack": {"id": "smash", "name": "Smash", "kind": "melee", "power": 1.0, "mp_cost": 0, "cooldown": 1.0, "range": 40},
	}
	GameDB.monsters["_test_boss"] = boss_def
	var boss := Combatant.from_monster("_test_boss")
	check(boss.knockback_resistance() == 1.0, "a boss-tier monster is immune to knockback displacement")
	boss.receive_knockback("heavy")
	check(boss.is_hitstunned(), "hitstun still applies even when the knockback roll itself is resisted")
	check(boss.consume_pending_knockback() == "", "a boss never actually queues a physical displacement")
	GameDB.monsters.erase("_test_boss")


func _make_elite(id: String) -> Combatant:
	var def := {
		"id": id, "name": "Test Elite", "level": 10, "tier": "elite",
		"base_stats": {"hp": 500, "mp": 0, "atk": 20, "def": 5, "mag": 1, "mdf": 1},
		"xp_yield": 0,
		"basic_attack": {"id": "smash", "name": "Smash", "kind": "melee", "power": 1.0, "mp_cost": 0, "cooldown": 1.0, "range": 40},
	}
	GameDB.monsters[id] = def
	return Combatant.from_monster(id)


func test_stagger_meter_builds_and_triggers_bonus_damage_then_immunity() -> void:
	var boss_def := {
		"id": "_test_boss_stagger", "name": "Test Boss", "level": 10, "tier": "boss",
		"base_stats": {"hp": 500, "mp": 0, "atk": 20, "def": 20, "mag": 1, "mdf": 1},
		"xp_yield": 0,
		"basic_attack": {"id": "smash", "name": "Smash", "kind": "melee", "power": 1.0, "mp_cost": 0, "cooldown": 1.0, "range": 40},
	}
	GameDB.monsters["_test_boss_stagger"] = boss_def
	var boss := Combatant.from_monster("_test_boss_stagger")
	check(not boss.is_staggered(), "not staggered to start")
	boss.add_stagger(50.0)
	check(not boss.is_staggered(), "50 stagger alone doesn't trigger the 100%% threshold")
	boss.add_stagger(50.0)
	check(boss.is_staggered(), "reaching 100%% triggers the staggered window")
	check(boss.stagger_damage_multiplier() == 1.20, "staggered targets take +20%% damage")
	boss.tick_statuses(5.1)
	check(not boss.is_staggered(), "the 5-second staggered window has elapsed")
	boss.add_stagger(100.0)
	check(not boss.is_staggered(), "stagger gains are ignored during the post-stagger immunity window")
	GameDB.monsters.erase("_test_boss_stagger")


func test_elite_stagger_gain_is_halved() -> void:
	var elite := _make_elite("_test_elite_half")
	elite.add_stagger(100.0)
	check(not elite.is_staggered(), "elites only gain half of a normal stagger contribution, so 100 isn't enough by itself")
	elite.add_stagger(100.0)
	check(elite.is_staggered(), "two 100-magnitude contributions (50 effective each) do reach the 100%% threshold")
	GameDB.monsters.erase("_test_elite_half")


func test_bosses_are_immune_to_hard_cc_but_it_feeds_the_stagger_meter() -> void:
	var boss_def := {
		"id": "_test_boss_cc", "name": "Test Boss", "level": 10, "tier": "boss",
		"base_stats": {"hp": 500, "mp": 0, "atk": 20, "def": 20, "mag": 1, "mdf": 1},
		"xp_yield": 0,
		"basic_attack": {"id": "smash", "name": "Smash", "kind": "melee", "power": 1.0, "mp_cost": 0, "cooldown": 1.0, "range": 40},
	}
	GameDB.monsters["_test_boss_cc"] = boss_def
	var boss := Combatant.from_monster("_test_boss_cc")
	boss.apply_status("stun", 5.0, 0.0, "a")
	check(not boss.is_controlled("stun"), "a boss is immune to Stun (a hard-CC control verb)")
	boss.apply_status("root", 5.0, 0.0, "a")
	check(not boss.is_controlled("root"), "a boss is immune to Root too")
	for i in 8:
		boss.apply_status("fear", 5.0, 0.0, "a")
	check(boss.is_staggered(), "enough blocked hard-CC applications (10 stagger each) feed the meter to 100%%")
	GameDB.monsters.erase("_test_boss_cc")


func test_elite_gets_halved_cc_duration_instead_of_immunity() -> void:
	var elite := _make_elite("_test_elite_cc")
	elite.apply_status("root", 10.0, 0.0, "a")
	check(elite.is_controlled("root"), "elites aren't immune to hard CC, just reduced duration")
	elite.tick_statuses(5.5)
	check(not elite.is_controlled("root"), "a 10s Root is halved to 5s on an elite, so it's expired by 5.5s")
	GameDB.monsters.erase("_test_elite_cc")


# --------------------------------------------------- Combat engagement (Phase 7)

func test_engagement_trigger_starts_combat_and_arms_the_grace_window() -> void:
	var p := PartyState.new()
	check(not p.is_in_combat(), "a fresh PartyState starts out of combat")
	p.on_engagement_trigger()
	check(p.is_in_combat(), "an engagement trigger (attack/hit/targeted) starts combat")


func test_only_taking_a_hit_keeps_combat_going_not_attacking_again() -> void:
	var p := PartyState.new()
	p.on_engagement_trigger()
	p.tick_combat_state(4.9)
	check(p.is_in_combat(), "still inside the 5-second grace window")
	# Attacking again (or being targeted again) must NOT re-arm the window --
	# DESIGN.md explicitly warns against a "seconds since your last attack"
	# timer. Simulate 4.9s elapsing twice in a row with only engagement
	# triggers (never a taken hit) in between.
	p.on_engagement_trigger()
	p.tick_combat_state(4.9)
	check(not p.is_in_combat(), "repeated attacks alone can't keep extending the window past 5s total")


func test_taking_a_hit_resets_the_five_second_window() -> void:
	var p := PartyState.new()
	p.on_engagement_trigger()
	p.tick_combat_state(4.9)
	p.on_hit_taken()
	p.tick_combat_state(4.9)
	check(p.is_in_combat(), "taking a hit resets the countdown, unlike attacking again")
	p.tick_combat_state(0.2)
	check(not p.is_in_combat(), "combat finally exits 5s after that last taken hit")


func test_boss_lock_keeps_combat_active_regardless_of_the_timer() -> void:
	var p := PartyState.new()
	p.on_hit_taken()
	p.set_boss_locked(true)
	p.tick_combat_state(100.0)
	check(p.is_in_combat(), "a boss lock overrides the 5-second no-hit-taken exit")
	p.set_boss_locked(false)
	p.tick_combat_state(100.0)
	check(not p.is_in_combat(), "unlocking lets the timer resume and expire normally")


func test_threat_multiplier_is_neutral_until_a_tank_path_is_designated() -> void:
	var c := Combatant.from_class("warrior", 10)
	c.archetype_id = "fighter"
	check(c.threat_multiplier() == 1.0, "GameDB.TANK_PATHS is empty, so no path gets the 300%% multiplier yet")


# --------------------------------------------- Death and resurrection (Phase 8)

func test_revive_restores_hp_and_mp_from_zero() -> void:
	var c := Combatant.from_class("cleric", 10)
	c.current_hp = 0
	c.current_mp = 0
	check(not c.is_alive(), "0 HP is down")
	c.revive()
	check(c.is_alive() and c.current_hp > 0, "revive() brings HP back above zero")
	check(c.current_mp == c.max_mp(), "revive() also restores MP to full")


func test_resurrection_item_only_works_out_of_combat_on_a_downed_target() -> void:
	var p := PartyState.new()
	var target := Combatant.from_class("warrior", 10)
	target.current_hp = 0
	check(not p.use_resurrection_item(Combatant.from_class("warrior", 10)), "can't resurrect someone who isn't down")
	p.on_hit_taken()
	check(not p.use_resurrection_item(target), "resurrection item is unusable in combat")
	p.tick_combat_state(5.1)
	check(p.use_resurrection_item(target), "usable again once combat ends, on a downed target")
	check(target.is_alive(), "the item actually revived them")


func test_standard_resurrection_spell_is_cleric_only_and_out_of_combat() -> void:
	var p := PartyState.new()
	var cleric := Combatant.from_class("cleric", 10)
	var warrior_caster := Combatant.from_class("warrior", 10)
	var target := Combatant.from_class("warrior", 10)
	target.current_hp = 0
	check(not p.use_standard_resurrection_spell(warrior_caster, target, 10), "only a Cleric can cast it")
	p.on_hit_taken()
	check(not p.use_standard_resurrection_spell(cleric, target, 10), "unusable in combat")
	p.tick_combat_state(5.1)
	check(p.use_standard_resurrection_spell(cleric, target, 10), "a Cleric can cast it out of combat")
	check(target.is_alive(), "the target was actually revived")


func test_standard_resurrection_spell_requires_enough_mana() -> void:
	var p := PartyState.new()
	var cleric := Combatant.from_class("cleric", 10)
	cleric.current_mp = 0
	var target := Combatant.from_class("warrior", 10)
	target.current_hp = 0
	check(not p.use_standard_resurrection_spell(cleric, target, 10), "not enough mana refuses the cast")
	check(not target.is_alive(), "and the target stays down")


func test_battle_resurrection_works_in_combat_once_per_encounter() -> void:
	var p := PartyState.new()
	var cleric := Combatant.from_class("cleric", 10)
	var target_a := Combatant.from_class("warrior", 10)
	var target_b := Combatant.from_class("warrior", 10)
	target_a.current_hp = 0
	target_b.current_hp = 0
	p.on_hit_taken()
	check(p.use_battle_resurrection(cleric, target_a), "Battle Resurrection works in combat, unlike the other two methods")
	check(target_a.is_alive(), "it actually revived the target")
	check(not p.use_battle_resurrection(cleric, target_b), "the one-per-encounter charge is already spent")
	p.tick_combat_state(5.1)
	check(p.can_use_battle_resurrection(), "the charge recharges once combat actually ends")
	check(p.use_battle_resurrection(cleric, target_b), "and can be used again in the next encounter")


func test_battle_resurrection_is_cleric_exclusive() -> void:
	var p := PartyState.new()
	var warrior_caster := Combatant.from_class("warrior", 10)
	var target := Combatant.from_class("warrior", 10)
	target.current_hp = 0
	check(not p.use_battle_resurrection(warrior_caster, target), "only a Cleric can cast Battle Resurrection")


# ----------------------------------------------------------- CharacterVisual

## Writes a throwaway 1x1 transparent PNG at a res:// path, creating any
## missing parent directories -- stands in for a real art asset so
## CharacterVisual's frame-discovery/loading path can be exercised end
## to end without needing real character art yet.
func _write_test_frame(res_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(res_path.get_base_dir())
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.save_png(res_path)


## Recursively deletes everything under `res_dir` (inclusive) -- cleans
## up the throwaway directories _write_test_frame() created, same spirit
## as the GameDB.items/.erase() synthetic-fixture pattern elsewhere in
## this file, just on disk instead of in a Dictionary.
func _rm_rf(res_dir: String) -> void:
	var dir := DirAccess.open(res_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var child := res_dir + "/" + entry
		if dir.current_is_dir():
			_rm_rf(child)
		else:
			DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(res_dir)


func test_character_visual_builds_every_layer_in_the_approved_draw_order() -> void:
	var cv := CharacterVisual.new()
	cv.configure("male", 72, {}, {})
	check(cv.get_child_count() == CharacterVisual.LAYER_ORDER.size(), "one Sprite2D per layer, nothing extra")
	for i in range(CharacterVisual.LAYER_ORDER.size()):
		check(cv.get_child(i).name != "", "layer %d has a sprite" % i)
	# Sibling order is draw order -- off_hand (index -2) must draw after
	# body (near the start), matching DESIGN.md's equipment layer order.
	var body_index := CharacterVisual.LAYER_ORDER.find("body")
	var off_hand_index := CharacterVisual.LAYER_ORDER.find("off_hand")
	check(off_hand_index > body_index, "off_hand draws on top of body, per the approved layer order")
	cv.free()


func test_character_visual_gracefully_draws_nothing_with_no_art_yet() -> void:
	var cv := CharacterVisual.new()
	cv.configure("female", 64, {}, {"main_hand": "_test_nonexistent_weapon"})
	for layer in CharacterVisual.LAYER_ORDER:
		check(cv.layer_texture(layer) == null, "%s has no texture when no PNG exists yet -- not an error" % layer)
		check(cv.frame_count(layer, "idle") == 0, "%s discovers zero idle frames with nothing on disk" % layer)
	cv.free()


func test_character_visual_loads_a_real_frame_once_one_exists() -> void:
	var frame_path := "res://assets/characters/male/72/body/_test_variant/idle_00.png"
	_write_test_frame(frame_path)
	var cv := CharacterVisual.new()
	cv.configure("male", 72, {"body": "_test_variant"}, {})
	check(cv.frame_count("body", "idle") == 1, "exactly one idle frame was discovered")
	check(cv.layer_texture("body") != null, "the body layer now actually has a texture")
	check(cv.layer_texture("head") == null, "an unrelated layer (nothing equipped in that slot) is still untouched")
	cv.free()
	_rm_rf("res://assets/characters/male/72/body/_test_variant")


func test_character_visual_equipment_prefers_a_gendered_override_when_present() -> void:
	var shared_path := "res://assets/characters/equipment/chest/_test_armor/64/idle_00.png"
	var gendered_path := "res://assets/characters/equipment/chest/_test_armor_female/64/idle_00.png"
	_write_test_frame(shared_path)
	var shared_cv := CharacterVisual.new()
	shared_cv.configure("female", 64, {}, {"chest": "_test_armor"})
	check(shared_cv.layer_texture("chest") != null, "falls back to the shared (non-gendered) folder when no override exists")
	shared_cv.free()

	_write_test_frame(gendered_path)
	var gendered_cv := CharacterVisual.new()
	gendered_cv.configure("female", 64, {}, {"chest": "_test_armor"})
	check(gendered_cv.layer_texture("chest") != null, "a _female override folder is picked up once it exists")
	gendered_cv.free()

	_rm_rf("res://assets/characters/equipment/chest/_test_armor")
	_rm_rf("res://assets/characters/equipment/chest/_test_armor_female")


func test_character_visual_mirrors_asymmetric_layers_only_with_dedicated_art() -> void:
	var right_path := "res://assets/characters/equipment/main_hand/_test_sword/72/idle_00.png"
	var left_path := "res://assets/characters/equipment/main_hand/_test_sword/72/idle_00_facing_left.png"
	_write_test_frame(right_path)

	var cv := CharacterVisual.new()
	cv.configure("male", 72, {}, {"main_hand": "_test_sword"})
	check(cv.frame_count("main_hand", "idle") == 1, "the dedicated left variant isn't double-counted as a second frame")
	cv.set_facing(-1)
	cv._process(0.0)
	check(cv.layer_scale_x("main_hand") == 1.0, "no dedicated left art yet, so it just inherits the whole node's geometric mirror")

	_write_test_frame(left_path)
	cv._process(0.0)
	check(cv.layer_scale_x("main_hand") == -1.0, "once dedicated left art exists, this layer cancels the parent mirror instead of flipping the art itself")
	check(cv.layer_texture("main_hand") != null, "the dedicated left-facing texture is actually loaded")

	cv.set_facing(1)
	cv._process(0.0)
	check(cv.layer_scale_x("main_hand") == 1.0, "facing right again, the dedicated left art is no longer used")

	cv.free()
	_rm_rf("res://assets/characters/equipment/main_hand/_test_sword")


# --------------------------------------------------------------------- QuestState

func test_quest_is_unlocked_respects_level_floor_and_prerequisites() -> void:
	var q := QuestState.new()
	check(q.is_unlocked("goblin_cleanup", 1), "no prerequisites and level_min 1 -- unlocked from the start")
	check(not q.is_unlocked("wolf_pack", 1), "wolf_pack requires goblin_cleanup, which isn't completed yet")
	q.completed.append("goblin_cleanup")
	check(q.is_unlocked("wolf_pack", 1), "once its prerequisite is completed, it unlocks")


func test_quest_already_active_or_completed_is_never_unlocked_again() -> void:
	var q := QuestState.new()
	q.start("goblin_cleanup")
	check(not q.is_unlocked("goblin_cleanup", 1), "already active -- not re-offered")
	q.active.erase("goblin_cleanup")
	q.completed.append("goblin_cleanup")
	check(not q.is_unlocked("goblin_cleanup", 1), "already completed -- not re-offered")


func test_record_kill_only_credits_active_quests_with_a_matching_monster_id() -> void:
	var q := QuestState.new()
	q.record_kill("goblin")
	check(q.progress("goblin_cleanup") == 0, "not started yet -- a kill before start() is never credited")

	q.start("goblin_cleanup")
	q.record_kill("forest_wolf")
	check(q.progress("goblin_cleanup") == 0, "a kill of the wrong monster_id doesn't credit this quest")
	q.record_kill("goblin")
	q.record_kill("goblin")
	check(q.progress("goblin_cleanup") == 2, "two matching kills credited")


func test_is_objective_complete_covers_both_v1_objective_types() -> void:
	var q := QuestState.new()
	q.start("goblin_cleanup")
	for i in 2:
		q.record_kill("goblin")
	check(not q.is_objective_complete("goblin_cleanup"), "2 of 3 required kills -- not complete yet")
	q.record_kill("goblin")
	check(q.is_objective_complete("goblin_cleanup"), "3rd kill clears the kill-count objective")

	q.start("prove_your_strength")
	check(not q.is_objective_complete("prove_your_strength", 4), "below the required level")
	check(q.is_objective_complete("prove_your_strength", 5), "reach_level objective needs no kill tracking at all")


func test_turn_in_moves_the_quest_to_completed_and_returns_its_rewards() -> void:
	var q := QuestState.new()
	q.start("goblin_cleanup")
	check(q.turn_in("goblin_cleanup").is_empty(), "can't turn in before the objective is actually complete")
	check(q.is_active("goblin_cleanup"), "still active -- the failed turn_in didn't change anything")

	for i in 3:
		q.record_kill("goblin")
	var rewards := q.turn_in("goblin_cleanup")
	check(rewards.get("xp") == 40 and rewards.get("gold") == 15, "turn_in hands back this quest's own reward dict")
	check(not q.is_active("goblin_cleanup") and q.is_completed("goblin_cleanup"), "moved from active to completed")


func test_quest_state_save_round_trips_active_and_completed_progress() -> void:
	var q := QuestState.new()
	q.start("goblin_cleanup")
	q.record_kill("goblin")
	q.completed.append("prove_your_strength")

	var restored := QuestState.from_save_dict(q.to_save_dict())
	check(restored.progress("goblin_cleanup") == 1, "in-progress kill count survives a save/load round trip")
	check(restored.is_completed("prove_your_strength"), "completed quests survive a save/load round trip")


func test_party_state_save_round_trips_its_quest_state_too() -> void:
	var p := PartyState.new()
	p.quests.start("goblin_cleanup")
	p.quests.record_kill("goblin")

	var restored := PartyState.from_save_dict(p.to_save_dict())
	check(restored.quests.progress("goblin_cleanup") == 1, "PartyState.to_save_dict()/from_save_dict() carries quest progress along with gold/crafter_ranks")


# ----------------------------------------------------------------- InventoryState

func test_add_to_bag_stacks_without_spending_a_new_slot() -> void:
	var inv := InventoryState.new()
	check(inv.add_to_bag("iron_ore", 3), "first add of a new stack succeeds")
	check(inv.bag_count("iron_ore") == 3, "quantity recorded")
	check(inv.add_to_bag("iron_ore", 2), "adding more of an already-present stack succeeds")
	check(inv.bag_count("iron_ore") == 5, "quantity accumulates")
	check(inv.bag_distinct_count() == 1, "restocking an existing stack never grows the distinct-stack count")


func test_add_to_bag_rejects_a_new_stack_once_at_capacity() -> void:
	var inv := InventoryState.new()
	inv.bag_capacity = 1
	check(inv.add_to_bag("iron_ore", 1), "first stack fits under a capacity of 1")
	check(not inv.add_to_bag("boar_hide", 1), "a second, brand-new stack id is refused at capacity")
	check(inv.bag_count("boar_hide") == 0, "the refused add made no change at all")
	check(inv.add_to_bag("iron_ore", 1), "restocking the existing stack is never blocked by capacity")
	check(inv.bag_count("iron_ore") == 2, "restock actually applied")


func test_remove_from_bag_requires_enough_and_erases_empty_stacks() -> void:
	var inv := InventoryState.new()
	inv.add_to_bag("iron_ore", 2)
	check(not inv.remove_from_bag("iron_ore", 3), "can't remove more than is carried")
	check(inv.bag_count("iron_ore") == 2, "the failed removal changed nothing")
	check(inv.remove_from_bag("iron_ore", 2), "removing exactly what's carried succeeds")
	check(inv.bag_count("iron_ore") == 0 and inv.bag_distinct_count() == 0, "an emptied stack is erased outright, not left sitting at 0")


func test_upgrade_bag_capacity_raises_the_distinct_stack_ceiling() -> void:
	var inv := InventoryState.new()
	inv.bag_capacity = 1
	inv.add_to_bag("iron_ore", 1)
	check(not inv.add_to_bag("boar_hide", 1), "a second stack is refused before upgrading")
	inv.upgrade_bag_capacity(1)
	check(inv.add_to_bag("boar_hide", 1), "the same add succeeds once capacity is raised")


func test_bank_starts_with_one_general_tab_and_supports_adding_and_renaming() -> void:
	var inv := InventoryState.new()
	check(inv.bank_tab_names() == ["General"], "starts with exactly one tab named General")
	inv.create_bank_tab("Caster Gear")
	check(inv.bank_tab_names() == ["General", "Caster Gear"], "a new tab is appended, no cap on tab count")
	check(inv.rename_bank_tab(1, "Hunter Gear"), "renaming an existing tab index succeeds")
	check(inv.bank_tab_names() == ["General", "Hunter Gear"], "the rename actually took")
	check(not inv.rename_bank_tab(5, "Nope"), "an out-of-range tab index is refused")


func test_deposit_and_withdraw_move_stock_between_bag_and_bank() -> void:
	var inv := InventoryState.new()
	inv.add_to_bag("iron_ore", 5)
	check(inv.deposit(0, "iron_ore", 3), "deposit moves stock into the tab")
	check(inv.bag_count("iron_ore") == 2, "bag side debited")
	check(inv.bank_tab_count(0, "iron_ore") == 3, "tab side credited")

	check(inv.withdraw(0, "iron_ore", 3), "withdraw moves it back")
	check(inv.bag_count("iron_ore") == 5, "bag side restored")
	check(inv.bank_tab_count(0, "iron_ore") == 0, "tab side fully drained, back to carrying none of it")


func test_deposit_fails_without_enough_in_the_bag_leaving_both_sides_untouched() -> void:
	var inv := InventoryState.new()
	inv.add_to_bag("iron_ore", 1)
	check(not inv.deposit(0, "iron_ore", 2), "can't deposit more than the bag actually carries")
	check(inv.bag_count("iron_ore") == 1, "bag side unchanged by the failed deposit")
	check(inv.bank_tab_count(0, "iron_ore") == 0, "tab side unchanged by the failed deposit")


func test_withdraw_fails_without_enough_in_the_tab_or_room_in_the_bag() -> void:
	var inv := InventoryState.new()
	check(not inv.withdraw(0, "iron_ore", 1), "can't withdraw what the tab doesn't actually have")

	inv.bag_capacity = 1
	inv.add_to_bag("iron_ore", 1)
	check(inv.deposit(0, "iron_ore", 1), "deposit the only stack, freeing the bag's single slot")
	inv.add_to_bag("boar_hide", 1)   # the bag's one slot is now occupied by something else
	check(not inv.withdraw(0, "iron_ore", 1), "withdrawing a brand-new stack back is refused if the bag has no room for it")
	check(inv.bank_tab_count(0, "iron_ore") == 1, "the refused withdraw left the tab untouched")


func test_deposit_respects_bank_tab_capacity_for_a_brand_new_stack() -> void:
	var inv := InventoryState.new()
	inv.bag_capacity = InventoryState.BANK_TAB_CAPACITY + 1   # the bag itself should never be what blocks this test
	for i in InventoryState.BANK_TAB_CAPACITY:
		var id := "material_%d" % i
		inv.add_to_bag(id, 1)
		check(inv.deposit(0, id, 1), "tab accepts stacks up to its own capacity")
	inv.add_to_bag("one_too_many", 1)
	check(not inv.deposit(0, "one_too_many", 1), "a brand-new stack beyond the tab's capacity is refused")
	check(inv.bag_count("one_too_many") == 1, "the refused deposit left the bag untouched")


func test_inventory_state_save_round_trips_bag_bank_and_capacity() -> void:
	var inv := InventoryState.new()
	inv.add_to_bag("iron_ore", 3)
	inv.upgrade_bag_capacity(5)
	inv.create_bank_tab("Caster Gear")
	inv.deposit(0, "iron_ore", 1)

	var restored := InventoryState.from_save_dict(inv.to_save_dict())
	check(restored.bag_count("iron_ore") == 2, "bag contents survive a save/load round trip")
	check(restored.bag_capacity == InventoryState.BAG_BASE_CAPACITY + 5, "the upgraded capacity survives too")
	check(restored.bank_tab_names() == ["General", "Caster Gear"], "bank tabs, including a player-created one, survive")
	check(restored.bank_tab_count(0, "iron_ore") == 1, "deposited stock in a tab survives")


# ----------------------------------------------------- PartyState + InventoryState

func test_equip_from_bag_consumes_on_success_and_refunds_on_equip_failure() -> void:
	var p := PartyState.new()
	var w := Combatant.from_class("warrior", 1)
	p.members.append(w)

	p.inventory.add_to_bag("iron_sword", 1)
	check(p.equip_from_bag(w, "iron_sword"), "equipping something the bag actually has succeeds")
	check(w.equipped_item("main_hand") == "iron_sword", "the item actually ends up equipped")
	check(p.inventory.bag_count("iron_sword") == 0, "the bag is debited by exactly one")

	check(not p.equip_from_bag(w, "iron_sword"), "can't equip from a bag that no longer has it")

	GameDB.items["_test_high_level_sword"] = {
		"id": "_test_high_level_sword", "name": "Test Sword", "rarity": "common", "level": 20,
		"slot": "main_hand", "weapon_category": "one_handed_sword", "bonuses": {"atk": 100},
	}
	p.inventory.add_to_bag("_test_high_level_sword", 1)
	check(not p.equip_from_bag(w, "_test_high_level_sword"), "the level-1 character can't actually equip a level-20 item")
	check(p.inventory.bag_count("_test_high_level_sword") == 1, "a refused equip() refunds the bag -- the item isn't lost")
	check(w.equipped_item("main_hand") == "iron_sword", "the earlier successful equip is untouched by the failed attempt")
	GameDB.items.erase("_test_high_level_sword")


func test_purchase_bag_upgrade_is_gated_on_gold() -> void:
	var p := PartyState.new()
	check(not p.purchase_bag_upgrade(4, 100), "can't afford it with no gold")
	check(p.inventory.bag_capacity == InventoryState.BAG_BASE_CAPACITY, "the failed purchase changed nothing")

	p.add_gold(100)
	check(p.purchase_bag_upgrade(4, 100), "affordable purchase succeeds")
	check(p.gold == 0, "gold actually spent")
	check(p.inventory.bag_capacity == InventoryState.BAG_BASE_CAPACITY + 4, "bag capacity actually increased")


func test_turn_in_quest_applies_xp_gold_and_bag_slot_rewards() -> void:
	var p := PartyState.new()
	var w := Combatant.from_class("warrior", 1)
	var c := Combatant.from_class("cleric", 1)
	p.members.append(w)
	p.members.append(c)

	check(not p.turn_in_quest("goblin_cleanup"), "can't turn in a quest that was never started")

	p.quests.start("goblin_cleanup")
	p.quests.record_kill("goblin")
	p.quests.record_kill("goblin")
	check(not p.turn_in_quest("goblin_cleanup"), "2 of 3 required kills isn't complete yet")

	p.quests.record_kill("goblin")
	check(p.turn_in_quest("goblin_cleanup"), "3rd kill clears it -- turn-in succeeds")
	check(w.xp == 40 and c.xp == 40, "xp reward applied to every party member, same shared-pool spirit as gold")
	check(p.gold == 15, "gold reward applied to the party wallet")
	check(p.quests.is_completed("goblin_cleanup"), "the quest itself is marked completed")

	p.quests.start("prove_your_strength")
	w.level = 5
	c.level = 5
	check(p.turn_in_quest("prove_your_strength"), "reach_level objective met via the party's shared level -- turn-in succeeds")
	check(p.gold == 15 + 50, "a second quest's gold reward stacks onto the wallet")
	check(p.inventory.bag_capacity == InventoryState.BAG_BASE_CAPACITY + 4, "bag_slots reward applies via the same upgrade_bag_capacity() lever a purchase uses")


# ------------------------------------------------------- SkeletalCharacterPOC
# Experimental, isolated 2D skeletal-rig POC (scripts/experimental/). Not
# wired into CombatBody2D/CharacterVisual/real gameplay -- see DESIGN.md's
# dated POC entry. These cover the non-visual logic only (bone hierarchy,
# equip/two-handed/dual-wield rules, facing); nothing here can verify how
# it actually renders or animates -- this container has no GPU/display,
# so that's left for the project owner to judge in the editor themselves.

func test_skeletal_poc_builds_a_complete_front_back_bone_hierarchy() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	var expected := [
		"hip", "spine", "chest", "neck", "head",
		"upper_leg_front", "lower_leg_front", "foot_front",
		"upper_leg_back", "lower_leg_back", "foot_back",
		"upper_arm_front", "lower_arm_front", "hand_front",
		"upper_arm_back", "lower_arm_back", "hand_back",
	]
	for bone_name in expected:
		check(rig.bones.has(bone_name), "bone %s exists" % bone_name)
	check(rig.bones.size() == expected.size(), "no extra bones snuck in, got %d" % rig.bones.size())
	check(rig.skeleton is Skeleton2D, "the rig root is an actual Skeleton2D")
	for bone_name in rig.bones:
		check(rig.bones[bone_name] is Bone2D, "%s is a real Bone2D, not a plain Node2D" % bone_name)
	rig.free()


func test_skeletal_poc_bone_lengths_sum_to_the_established_character_height() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	var leg_height: float = SkeletalCharacterPOC.LEG_UPPER + SkeletalCharacterPOC.LEG_LOWER + SkeletalCharacterPOC.FOOT_LEN
	var torso_height: float = SkeletalCharacterPOC.SPINE_LEN + SkeletalCharacterPOC.CHEST_LEN + SkeletalCharacterPOC.NECK_LEN
	var total: float = leg_height + torso_height + SkeletalCharacterPOC.HEAD_LEN
	check(is_equal_approx(total, SkeletalCharacterPOC.HEIGHT), "bone chain totals the project's established 72px character height, got %.1f" % total)
	check(is_equal_approx(rig.bones["hip"].position.y, -leg_height), "hip sits exactly leg-height above the foot/ground origin")

	# Cumulative world Y along each chain -- catches the class of bug where
	# an offset attaches a child using the WRONG bone's own length (e.g.
	# the shoulder ending up near the stomach because upper_arm used its
	# own length instead of chest's to reach the shoulder line). Pure
	# translation, no rotation at rest, so this is just summing local Y
	# along the known parent chain.
	var world_y := func(path: Array) -> float:
		var y := 0.0
		for bone_name in path:
			y += (rig.bones[bone_name] as Bone2D).position.y
		return y

	check(is_equal_approx(world_y.call(["hip", "spine", "chest", "neck", "head"]), -(leg_height + torso_height)), "head's pivot (neck attachment) sits at hip-height plus the full spine/chest/neck span")
	check(is_equal_approx(world_y.call(["hip", "spine", "chest", "upper_arm_front"]), world_y.call(["hip", "spine", "chest", "neck"])), "the shoulder sits at the same height as the neck -- not partway down the chest")
	check(is_equal_approx(world_y.call(["hip", "upper_leg_front", "lower_leg_front", "foot_front"]) + SkeletalCharacterPOC.FOOT_LEN, 0.0), "the ankle plus the foot's own ground-ward reach lands exactly on the ground")
	check(is_equal_approx(world_y.call(["hip", "upper_leg_front", "lower_leg_front"]), world_y.call(["hip"]) + SkeletalCharacterPOC.LEG_UPPER), "the knee sits exactly one upper-leg-length below the hip, not one lower-leg-length")
	check(is_equal_approx(world_y.call(["hip", "spine", "chest", "upper_arm_front", "lower_arm_front"]), world_y.call(["hip", "spine", "chest", "upper_arm_front"]) + SkeletalCharacterPOC.ARM_UPPER), "the elbow sits exactly one upper-arm-length below the shoulder")
	rig.free()


func test_skeletal_poc_equip_weapon_two_handed_clears_off_hand() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	rig.equip_weapon("main_hand", Color.RED)
	rig.equip_weapon("off_hand", Color.BLUE)
	check(rig.is_dual_wielding(), "two one-handed weapons at once counts as dual wielding")

	rig.equip_weapon("main_hand", Color.GREEN, true)
	check(rig.is_two_handed(), "equipping a two-handed weapon marks the rig as two-handed")
	check(not rig.is_dual_wielding(), "equipping a two-handed main-hand weapon clears off_hand -- same rule as Combatant.equip()")
	check(not rig._weapon_sprites.has("off_hand"), "off_hand's weapon sprite is actually gone, not just logically ignored")
	rig.free()


func test_skeletal_poc_unequip_weapon_removes_it() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	rig.equip_weapon("main_hand", Color.RED)
	check(rig._weapon_sprites.has("main_hand"), "weapon sprite tracked after equip")
	rig.unequip_weapon("main_hand")
	check(not rig._weapon_sprites.has("main_hand"), "weapon sprite untracked after unequip")
	check(rig.main_hand_socket.get_child_count() == 0, "the socket itself is actually empty, not just untracked")
	rig.free()


## Bone2D children mix sprites with the next bone down the chain (e.g.
## upper_leg_front's children are both lower_leg_front *and* its own body
## sprite), so these count Sprite2D children specifically rather than
## get_child_count(), which would also count the nested child bone.
func _sprite_child_count(bone: Bone2D) -> int:
	var n := 0
	for c in bone.get_children():
		if c is Sprite2D:
			n += 1
	return n


func test_skeletal_poc_equip_armor_covers_every_bone_the_slot_lists() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	rig.equip_armor("legs", Color.GRAY)
	for bone_name in ["upper_leg_front", "lower_leg_front", "upper_leg_back", "lower_leg_back"]:
		var bone: Bone2D = rig.bones[bone_name]
		check(_sprite_child_count(bone) == 2, "%s has both its base body sprite and the legs-armor overlay" % bone_name)
	rig.unequip_armor("legs")
	for bone_name in ["upper_leg_front", "lower_leg_front", "upper_leg_back", "lower_leg_back"]:
		var bone: Bone2D = rig.bones[bone_name]
		check(_sprite_child_count(bone) == 1, "%s is back to just its base body sprite after unequip" % bone_name)
	rig.free()


func test_skeletal_poc_front_limbs_draw_above_torso_and_back_limbs_below() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	var torso_z: int = (rig.body_sprites["chest"] as Sprite2D).z_index
	check((rig.body_sprites["upper_leg_front"] as Sprite2D).z_index > torso_z, "front leg draws above the torso")
	check((rig.body_sprites["upper_arm_front"] as Sprite2D).z_index > torso_z, "front arm draws above the torso")
	check((rig.body_sprites["upper_leg_back"] as Sprite2D).z_index < torso_z, "back leg draws below the torso")
	check((rig.body_sprites["upper_arm_back"] as Sprite2D).z_index < torso_z, "back arm draws below the torso")
	rig.free()


func test_skeletal_poc_default_facing_is_right_and_mirrors_cleanly() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	check(rig.scale.x > 0, "default orientation is right-facing (positive scale.x)")
	rig.set_facing(false)
	check(rig.scale.x < 0, "set_facing(false) mirrors to left-facing")
	rig.set_facing(true)
	check(rig.scale.x > 0, "set_facing(true) mirrors back to right-facing")
	rig.free()


func test_skeletal_poc_set_speed_clamps_and_feeds_the_animation_tree() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	rig.set_speed(5.0)
	check(is_equal_approx(rig.anim_tree.get("parameters/blend_position"), 2.0), "speed is clamped to the blend space's max (run)")
	rig.set_speed(-3.0)
	check(is_equal_approx(rig.anim_tree.get("parameters/blend_position"), 0.0), "speed is clamped to the blend space's min (idle)")
	rig.free()


func test_skeletal_poc_animations_exist_for_idle_walk_and_run() -> void:
	var rig := SkeletalCharacterPOC.new()
	rig.build()
	var lib: AnimationLibrary = rig.anim_player.get_animation_library("")
	for anim_name in ["idle", "walk", "run"]:
		check(lib.has_animation(anim_name), "%s animation exists" % anim_name)
		check(lib.get_animation(anim_name).get_track_count() > 0, "%s animation actually has keyframed tracks" % anim_name)
	rig.free()
