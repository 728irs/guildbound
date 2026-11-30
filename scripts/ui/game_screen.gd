extends Control
## The first playable loop: pick a party -> run Frontier Village -> pick a
## Wolfsedge Woods lair -> watch a real auto-battle -> back to the village.
## Placeholder visuals throughout (boxes, bars, plain labels) -- see
## DESIGN.md's "Presentation & UI direction" for where this is headed.
## Built entirely in code, same pattern as debug_browser.gd.

enum Mode { PARTY_SETUP, VILLAGE, ZONE_SELECT, BATTLE }

const ZONE_ID := "wolfsedge_woods"

var mode: int = Mode.PARTY_SETUP
var game_state: GameState

var party_setup_panel: Control
var village_panel: Control
var zone_select_panel: Control
var battle_panel: Control

var _class_buttons: Dictionary = {}       # class id -> Button
var _party_setup_status: Label
var _party_continue_button: Button
var _village_refresh_accum := 0.0

var _battle_rng: RandomNumberGenerator
var _battle_engine: CombatEngine
var _battle_party_formation: Formation
var _battle_enemy_formation: Formation
var _battle_active := false
var _battle_results := {"xp": 0, "loot": {}}
var _battle_party_bars: Dictionary = {}   # Combatant -> {bar, hp_label}
var _battle_enemy_bars: Dictionary = {}
var _battle_log: RichTextLabel
var _battle_result_panel: VBoxContainer


func _ready() -> void:
	GameDB.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	game_state = GameState.new()

	party_setup_panel = _build_party_setup_panel()
	add_child(party_setup_panel)
	village_panel = Control.new()
	add_child(village_panel)
	zone_select_panel = Control.new()
	add_child(zone_select_panel)
	battle_panel = Control.new()
	add_child(battle_panel)

	_set_mode(Mode.PARTY_SETUP)


func _process(delta: float) -> void:
	# Wings/Larder keep working in the background regardless of which
	# screen is open -- that's the whole point of an idle economy.
	game_state.tick_village(delta)

	if mode == Mode.VILLAGE:
		_village_refresh_accum += delta
		if _village_refresh_accum >= 1.0:
			_village_refresh_accum = 0.0
			_refresh_village()
	elif mode == Mode.BATTLE and _battle_active:
		_battle_engine.step(delta)
		_update_battle_bars()
		_check_battle_deaths()
		if _battle_engine.is_over():
			_battle_active = false
			_show_battle_result()


## Clears `panel` and gives it a scrollable VBoxContainer for content --
## without this, a screen whose content is taller than the window (the
## Village screen especially) would have no way to reach what's below the
## fold, "Go to Battle" included.
func _rebuild_scrollable(panel: Control) -> VBoxContainer:
	for child in panel.get_children():
		child.queue_free()
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	return vbox


func _set_mode(m: int) -> void:
	mode = m
	party_setup_panel.visible = (m == Mode.PARTY_SETUP)
	village_panel.visible = (m == Mode.VILLAGE)
	zone_select_panel.visible = (m == Mode.ZONE_SELECT)
	battle_panel.visible = (m == Mode.BATTLE)
	if m == Mode.VILLAGE:
		_refresh_village()
	elif m == Mode.ZONE_SELECT:
		_refresh_zone_select()


# ---------------------------------------------------------------- Party setup

func _build_party_setup_panel() -> Control:
	var outer := Control.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)

	var title := Label.new()
	title.text = "Recruit your %d-person party -- one of each class" % game_state.party_slots()
	title.add_theme_font_size_override("font_size", 22)
	panel.add_child(title)

	_party_setup_status = Label.new()
	panel.add_child(_party_setup_status)

	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var ids: Array = GameDB.classes.keys()
	ids.sort()
	for id in ids:
		var c := GameDB.class_def(id)
		var btn := Button.new()
		btn.text = "%s (%s)" % [c["name"], c["line"].capitalize()]
		btn.tooltip_text = c["mechanic"]
		btn.pressed.connect(_on_class_picked.bind(id))
		grid.add_child(btn)
		_class_buttons[id] = btn

	_party_continue_button = Button.new()
	_party_continue_button.text = "Continue to Frontier Village"
	_party_continue_button.disabled = true
	_party_continue_button.pressed.connect(func(): _set_mode(Mode.VILLAGE))
	panel.add_child(_party_continue_button)

	_update_party_setup_status()
	return outer


func _on_class_picked(id: String) -> void:
	if game_state.is_party_full() or game_state.has_class(id):
		return
	game_state.recruit(id)
	_class_buttons[id].disabled = true
	_update_party_setup_status()


func _update_party_setup_status() -> void:
	_party_setup_status.text = "%d / %d picked" % [game_state.party.size(), game_state.party_slots()]
	_party_continue_button.disabled = not game_state.is_party_full()


# --------------------------------------------------------------------- Village

func _refresh_village() -> void:
	var vbox := _rebuild_scrollable(village_panel)

	var header := Label.new()
	header.text = "Frontier Village -- Gold: %d" % game_state.economy.gold
	header.add_theme_font_size_override("font_size", 22)
	vbox.add_child(header)

	var roster_label := Label.new()
	roster_label.text = "Party:"
	vbox.add_child(roster_label)
	for m in game_state.party:
		var l := Label.new()
		l.text = "  %s (Lv %d)  HP %d/%d  XP %d" % [m.display_name, m.level, m.current_hp, m.max_hp(), m.xp]
		vbox.add_child(l)

	var wings_label := Label.new()
	wings_label.text = "\nWings (%d / %d slots staffed):" % [game_state.economy.stations.size(), game_state.party_slots()]
	vbox.add_child(wings_label)
	var wing_ids: Array = GameDB.wings.keys()
	wing_ids.sort()
	for wid in wing_ids:
		var w := GameDB.wing(wid)
		var wing_box := HBoxContainer.new()
		vbox.add_child(wing_box)
		var wname := Label.new()
		wname.text = w["name"]
		wname.custom_minimum_size = Vector2(120, 0)
		wing_box.add_child(wname)
		for r in w["recipes"]:
			var btn := Button.new()
			btn.text = "+ %s" % r["name"]
			var locked: bool = not game_state.progress.can_use_recipe(r["id"])
			var full: bool = game_state.economy.stations.size() >= game_state.party_slots()
			btn.disabled = locked or full
			if locked:
				btn.tooltip_text = "Locked until %s is cleared" % r["requires_zone_clear"]
			btn.pressed.connect(_on_assign_station.bind(wid, r["id"]))
			wing_box.add_child(btn)

	var active_label := Label.new()
	active_label.text = "\nActive stations:"
	vbox.add_child(active_label)
	for s in game_state.economy.stations:
		var row := HBoxContainer.new()
		vbox.add_child(row)
		var lbl := Label.new()
		lbl.text = "  %s: %s" % [GameDB.wing(s.wing_id)["name"], GameDB.recipe(s.recipe_id)["name"]]
		lbl.custom_minimum_size = Vector2(200, 0)
		row.add_child(lbl)
		var stop_btn := Button.new()
		stop_btn.text = "Stop"
		stop_btn.pressed.connect(_on_unassign_station.bind(s))
		row.add_child(stop_btn)

	var stock_label := Label.new()
	stock_label.text = "\nStockpile:"
	vbox.add_child(stock_label)
	var good_ids: Array = game_state.economy.stockpile.keys()
	good_ids.sort()
	for good_id in good_ids:
		var amt: int = game_state.economy.stockpile[good_id]
		if amt > 0:
			var l := Label.new()
			l.text = "  %s x%d" % [GameDB.good(good_id)["name"], amt]
			vbox.add_child(l)

	var larder_label := Label.new()
	larder_label.text = "\nLarder:"
	vbox.add_child(larder_label)
	for i in range(game_state.larder.slot_count):
		var row := HBoxContainer.new()
		vbox.add_child(row)
		var slot: Dictionary = game_state.larder.slots[i]
		var desc := "empty"
		if not slot.is_empty():
			var effect: Dictionary = GameDB.recipe(slot["food_id"]).get("passive_effect", {})
			desc = "%s x%d (+%d%% %s)" % [GameDB.recipe(slot["food_id"])["name"], int(slot["stock"]), int(effect.get("percent", 0)), effect.get("stat", "?")]
		var lbl := Label.new()
		lbl.text = "  Slot %d: %s" % [i + 1, desc]
		lbl.custom_minimum_size = Vector2(260, 0)
		row.add_child(lbl)
		for r in GameDB.wing("tavern")["recipes"]:
			if not r.has("passive_effect"):
				continue
			var have: int = game_state.economy.stockpile.get(r["id"], 0)
			var btn := Button.new()
			btn.text = "Load %s (%d)" % [r["name"], have]
			btn.disabled = have < 10
			btn.pressed.connect(_on_load_larder.bind(i, r["id"]))
			row.add_child(btn)

	var battle_btn := Button.new()
	battle_btn.text = "\nGo to Battle"
	battle_btn.pressed.connect(func(): _set_mode(Mode.ZONE_SELECT))
	vbox.add_child(battle_btn)


func _on_assign_station(wing_id: String, recipe_id: String) -> void:
	if game_state.economy.stations.size() >= game_state.party_slots():
		return
	game_state.economy.assign(wing_id, recipe_id)
	_refresh_village()


func _on_unassign_station(station: ProductionStation) -> void:
	game_state.economy.unassign(station)
	_refresh_village()


func _on_load_larder(slot_index: int, food_id: String) -> void:
	var have: int = game_state.economy.stockpile.get(food_id, 0)
	var amount: int = mini(10, have)
	if amount <= 0:
		return
	game_state.economy.stockpile[food_id] -= amount
	var slot: Dictionary = game_state.larder.slots[slot_index]
	var new_stock: float = float(amount)
	if not slot.is_empty() and slot["food_id"] == food_id:
		new_stock += slot["stock"]
	game_state.larder.set_slot(slot_index, food_id, new_stock)
	_refresh_village()


# ----------------------------------------------------------------- Zone select

func _refresh_zone_select() -> void:
	var vbox := _rebuild_scrollable(zone_select_panel)

	var back_btn := Button.new()
	back_btn.text = "< Back to Village"
	back_btn.pressed.connect(func(): _set_mode(Mode.VILLAGE))
	vbox.add_child(back_btn)

	var z := GameDB.zone(ZONE_ID)
	var title := Label.new()
	title.text = z["name"]
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var cap := GameDB.level_cap()
	for lair in z["lairs"]:
		var species: Array = []
		var max_level := 0
		for e in lair["encounters"]:
			var mdata := GameDB.monster(ZONE_ID, e["monster"])
			species.append(mdata["name"])
			max_level = maxi(max_level, int(mdata["level"]))
		if max_level > cap:
			continue   # exceeds the temporary level cap -- see DESIGN.md's Resolved section
		var btn := Button.new()
		btn.text = "%s -- %s" % [lair["name"], ", ".join(species)]
		btn.pressed.connect(_on_lair_picked.bind(lair["id"]))
		vbox.add_child(btn)


func _on_lair_picked(lair_id: String) -> void:
	_start_battle(ZONE_ID, lair_id)


# ---------------------------------------------------------------------- Battle

func _start_battle(zone_id: String, lair_id: String) -> void:
	_battle_rng = RandomNumberGenerator.new()
	_battle_rng.randomize()

	var data := GameDB.roll_monster(zone_id, lair_id, _battle_rng)
	var pack_size := GameDB.roll_pack_size(data, _battle_rng)
	_battle_enemy_formation = Formation.new()
	for i in range(pack_size):
		_battle_enemy_formation.add(Combatant.from_monster_data(data))

	_battle_party_formation = game_state.build_formation()
	_battle_engine = CombatEngine.new(_battle_party_formation, _battle_enemy_formation, _battle_rng)
	_battle_results = {"xp": 0, "loot": {}}
	_battle_active = true

	_set_mode(Mode.BATTLE)
	_rebuild_battle_panel()


func _rebuild_battle_panel() -> void:
	_battle_party_bars.clear()
	_battle_enemy_bars.clear()
	var vbox := _rebuild_scrollable(battle_panel)

	var columns := HBoxContainer.new()
	vbox.add_child(columns)

	var party_col := VBoxContainer.new()
	party_col.custom_minimum_size = Vector2(260, 0)
	columns.add_child(party_col)
	var party_title := Label.new()
	party_title.text = "Party"
	party_col.add_child(party_title)
	for m in _battle_party_formation.all_members():
		party_col.add_child(_build_combatant_row(m, _battle_party_bars))

	var enemy_col := VBoxContainer.new()
	enemy_col.custom_minimum_size = Vector2(260, 0)
	columns.add_child(enemy_col)
	var enemy_title := Label.new()
	enemy_title.text = "Enemies"
	enemy_col.add_child(enemy_title)
	for m in _battle_enemy_formation.all_members():
		enemy_col.add_child(_build_combatant_row(m, _battle_enemy_bars))

	_battle_log = RichTextLabel.new()
	_battle_log.custom_minimum_size = Vector2(0, 160)
	_battle_log.bbcode_enabled = true
	vbox.add_child(_battle_log)

	_battle_result_panel = VBoxContainer.new()
	vbox.add_child(_battle_result_panel)


func _build_combatant_row(m: Combatant, bars: Dictionary) -> Control:
	var row := VBoxContainer.new()
	var name_label := Label.new()
	name_label.text = "%s (Lv %d)" % [m.display_name, m.level]
	row.add_child(name_label)
	var bar := ProgressBar.new()
	bar.max_value = m.max_hp()
	bar.value = m.current_hp
	bar.show_percentage = false
	row.add_child(bar)
	var hp_label := Label.new()
	hp_label.text = "%d / %d" % [m.current_hp, m.max_hp()]
	row.add_child(hp_label)
	bars[m] = {"bar": bar, "hp_label": hp_label}
	return row


func _update_battle_bars() -> void:
	for m in _battle_party_bars:
		_update_one_bar(m, _battle_party_bars[m])
	for m in _battle_enemy_bars:
		_update_one_bar(m, _battle_enemy_bars[m])
	var lines: Array = _battle_engine.log
	var start: int = maxi(0, lines.size() - 10)
	_battle_log.text = "\n".join(lines.slice(start))


func _update_one_bar(m: Combatant, info: Dictionary) -> void:
	info["bar"].max_value = m.max_hp()
	info["bar"].value = m.current_hp
	info["hp_label"].text = "%d / %d" % [m.current_hp, m.max_hp()]


func _check_battle_deaths() -> void:
	for m in _battle_enemy_formation.all_members():
		if not m.is_alive() and not m.xp_awarded:
			var result := game_state.award_kill(m, _battle_rng)
			if result.is_empty():
				continue
			_battle_results["xp"] += int(result["xp"])
			for good_id in result["loot"]:
				_battle_results["loot"][good_id] = _battle_results["loot"].get(good_id, 0) + result["loot"][good_id]


func _show_battle_result() -> void:
	for child in _battle_result_panel.get_children():
		child.queue_free()
	var victory: bool = not _battle_party_formation.is_wiped()
	var title := Label.new()
	title.text = "Victory!" if victory else "Defeat..."
	title.add_theme_font_size_override("font_size", 22)
	_battle_result_panel.add_child(title)
	if victory:
		var xp_label := Label.new()
		xp_label.text = "XP gained: %d" % int(_battle_results["xp"])
		_battle_result_panel.add_child(xp_label)
		var loot_ids: Array = _battle_results["loot"].keys()
		loot_ids.sort()
		for good_id in loot_ids:
			var l := Label.new()
			l.text = "  %s x%d" % [GameDB.good(good_id)["name"], _battle_results["loot"][good_id]]
			_battle_result_panel.add_child(l)
	var return_btn := Button.new()
	return_btn.text = "Return to Village"
	return_btn.pressed.connect(func():
		game_state.heal_party()
		_set_mode(Mode.VILLAGE)
	)
	_battle_result_panel.add_child(return_btn)
