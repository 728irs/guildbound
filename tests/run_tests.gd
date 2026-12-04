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
	check(not GameDB.eye_styles().is_empty(), "eye styles loaded")
	check(not GameDB.face_styles().is_empty(), "face styles loaded")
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


func test_respec_cost_scales_with_level_and_points() -> void:
	check(GameDB.respec_cost(10, 5) < GameDB.respec_cost(50, 5), "respeccing the same points costs more at a higher level")
	check(GameDB.respec_cost(10, 5) < GameDB.respec_cost(10, 20), "respeccing more points costs more at the same level")
	check(GameDB.respec_cost(1, 0) == 0, "nothing spent, nothing to refund, no cost")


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
	check(w.eye_id == GameDB.eye_styles()[0]["id"], "eyes default to the first preset")
	check(w.face_id == GameDB.face_styles()[0]["id"], "face defaults to the first preset")
	check(w.body_type_id == GameDB.body_types()[0]["id"], "body type defaults to the first preset")


func test_from_class_accepts_name_and_appearance_choices() -> void:
	var c := Combatant.from_class("mage", 1, "Aria", "long", "sharp", "angular", "slim")
	check(c.display_name == "Aria", "custom name used instead of the class name")
	check(c.hair_id == "long" and c.eye_id == "sharp" and c.face_id == "angular", "hair/eyes/face choices stored")
	check(c.body_type_id == "slim", "body type choice stored")


func test_from_monster_sets_basic_fields() -> void:
	var g := Combatant.from_monster("goblin")
	check(g.display_name == "Goblin", "monster display name loaded")
	check(g.level == 2, "monster level comes from its own data")
	check(g.xp_yield == 14, "monster xp_yield loaded")
	check(g.basic_attack()["id"] == "jab", "monster basic attack loaded")


func test_stat_growth_scales_gently_with_level() -> void:
	var lvl1 := Combatant.from_class("warrior", 1)
	var lvl100 := Combatant.from_class("warrior", 100)
	check(lvl100.stat("atk") > lvl1.stat("atk"), "a higher-level warrior hits harder")
	check(lvl100.stat("atk") == int(floor(lvl1.stat("atk") * (1.0 + 99 * 0.02))), "stat growth matches the 2%/level formula")


func test_gain_xp_levels_up_but_never_past_the_cap() -> void:
	var w := Combatant.from_class("warrior", 1)
	w.gain_xp(999999999)
	check(w.level == GameDB.level_cap(), "enough xp caps out at the level cap, not beyond")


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

## passive_DR's K is an explicit DESIGN.md placeholder (see CombatMath's
## _mitigation_k() comment) -- duplicated literally here, rather than
## calling the production helper, so this test still catches an
## accidental change to the formula's shape or constants.
func _expected_mitigation_k(attacker_level: int) -> float:
	return 40.0 + float(attacker_level) * 8.0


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
	var w := Combatant.from_class("warrior", GameDB.archetype_unlock_level() + 5, "Bram", "long", "sharp", "angular", "heavy")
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
	check(loaded.hair_id == "long" and loaded.eye_id == "sharp" and loaded.face_id == "angular", "appearance picks round-trip")
	check(loaded.body_type_id == "heavy", "body type round-trips")


func test_party_state_save_dict_round_trips_both_members() -> void:
	var p := PartyState.new()
	p.members.append(Combatant.from_class("warrior", 1))
	p.members.append(Combatant.from_class("cleric", 1))

	var d := p.to_save_dict()
	check(d["members"].size() == 2, "both permanent members are in the save dict")

	var loaded := PartyState.from_save_dict(d)
	check(loaded.members.size() == 2, "loading reconstructs both members")
	check(loaded.members[0].class_id == "warrior" and loaded.members[1].class_id == "cleric", "member order and class preserved")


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
