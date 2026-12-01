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
var _gear_option_buttons: Array = []      # OptionButton[], rebuilt each _refresh_village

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
	# Each of these needs its own FULL_RECT anchoring, not just the root's --
	# anchors aren't inherited, and a bare Control defaults to zero size.
	# A VBoxContainer placed directly inside one is "rescued" by its
	# content-driven minimum size, which is how this went unnoticed until a
	# ScrollContainer (near-zero minimum size, no such rescue) was added.
	village_panel = Control.new()
	village_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(village_panel)
	zone_select_panel = Control.new()
	zone_select_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(zone_select_panel)
	battle_panel = Control.new()
	battle_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(battle_panel)

	_set_mode(Mode.PARTY_SETUP)


func _process(delta: float) -> void:
	# Wings/Larder keep working in the background regardless of which
	# screen is open -- that's the whole point of an idle economy.
	game_state.tick_village(delta)

	if mode == Mode.VILLAGE:
		_village_refresh_accum += delta
		# Skip the rebuild while a gear dropdown is open -- _refresh_village()
		# frees and recreates the whole panel, which would yank the popup out
		# from under a click before it ever reaches the option the player
		# meant to pick. Accum just keeps growing until the popup closes.
		if _village_refresh_accum >= 1.0 and not _any_gear_popup_open():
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

func _any_gear_popup_open() -> bool:
	for ob in _gear_option_buttons:
		if is_instance_valid(ob) and ob.get_popup().visible:
			return true
	return false


const VILLAGE_TOP_SECTIONS := [
	{"id": "roster", "label": "Roster"},
	{"id": "gear", "label": "Gear"},
	{"id": "combat_skills", "label": "Combat Class Skills"},
]
const VILLAGE_BOTTOM_SECTIONS := [
	{"id": "stockpile", "label": "Stockpile"},
	{"id": "larder", "label": "Larder"},
]
var _village_section: String = "roster"


## Melvor-style layout: a persistent header (gold) and footer (Go to Battle)
## around a nav rail + single content pane, instead of one giant scrolling
## dump of the whole village. _village_section picks what's in the pane;
## clicking a sidebar button just changes it and re-refreshes.
func _refresh_village() -> void:
	_gear_option_buttons.clear()
	for child in village_panel.get_children():
		child.queue_free()

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	village_panel.add_child(root)

	var header := Label.new()
	header.text = "Frontier Village -- Gold: %d" % game_state.economy.gold
	header.add_theme_font_size_override("font_size", 22)
	root.add_child(header)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_build_village_sidebar())

	var content_scroll := ScrollContainer.new()
	content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(content_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_scroll.add_child(content)
	_build_village_section(content)

	var battle_btn := Button.new()
	battle_btn.text = "Go to Battle"
	battle_btn.pressed.connect(func(): _set_mode(Mode.ZONE_SELECT))
	root.add_child(battle_btn)


## Roster/Gear/Combat Class Skills, one item per production wing, then
## Stockpile/Larder -- Melvor's skill-icon rail, in text form.
func _build_village_sidebar() -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(180, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := VBoxContainer.new()
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sb)

	for sec in VILLAGE_TOP_SECTIONS:
		sb.add_child(_build_sidebar_button(sec["id"], sec["label"]))

	var wings_header := Label.new()
	wings_header.text = "\nWings"
	sb.add_child(wings_header)
	var wing_ids: Array = GameDB.wings.keys()
	wing_ids.sort()
	for wid in wing_ids:
		sb.add_child(_build_sidebar_button(wid, GameDB.wing(wid)["name"]))

	var village_header := Label.new()
	village_header.text = "\nVillage"
	sb.add_child(village_header)
	for sec in VILLAGE_BOTTOM_SECTIONS:
		sb.add_child(_build_sidebar_button(sec["id"], sec["label"]))

	return scroll


func _build_sidebar_button(section_id: String, label: String) -> Button:
	var btn := Button.new()
	var selected: bool = _village_section == section_id
	btn.text = ("> " if selected else "  ") + label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.disabled = selected   # doubles as the "current tab" highlight
	btn.pressed.connect(_on_village_section_selected.bind(section_id))
	return btn


func _on_village_section_selected(section_id: String) -> void:
	_village_section = section_id
	_refresh_village()


func _build_village_section(content: VBoxContainer) -> void:
	match _village_section:
		"roster":
			_build_roster_section(content)
		"gear":
			_build_gear_section(content)
		"combat_skills":
			_build_combat_skills_section(content)
		"stockpile":
			_build_stockpile_section(content)
		"larder":
			_build_larder_section(content)
		_:
			if GameDB.wings.has(_village_section):
				_build_wing_section(content, _village_section)


func _build_roster_section(content: VBoxContainer) -> void:
	var label := Label.new()
	label.text = "Party:"
	content.add_child(label)
	for m in game_state.party:
		var l := Label.new()
		l.text = "  %s (Lv %d)  HP %d/%d  XP %d%s" % [m.display_name, m.level, m.current_hp, m.max_hp(), m.xp, _equipped_summary(m)]
		content.add_child(l)


func _build_gear_section(content: VBoxContainer) -> void:
	for m in game_state.party:
		content.add_child(_build_gear_row(m))


func _build_wing_section(content: VBoxContainer, wid: String) -> void:
	var w := GameDB.wing(wid)
	var header := Label.new()
	header.text = "%s (%d / %d guild slots staffed overall)" % [w["name"], game_state.economy.stations.size(), game_state.party_slots()]
	header.add_theme_font_size_override("font_size", 18)
	content.add_child(header)
	for r in w["recipes"]:
		content.add_child(_build_recipe_row(wid, r))

	var active: Array = game_state.economy.stations.filter(func(s): return s.wing_id == wid)
	if active.is_empty():
		return
	var active_label := Label.new()
	active_label.text = "\nActive in this wing:"
	content.add_child(active_label)
	for s in active:
		var row := HBoxContainer.new()
		content.add_child(row)
		var lbl := Label.new()
		lbl.text = "  %s" % GameDB.recipe(s.recipe_id)["name"]
		lbl.custom_minimum_size = Vector2(200, 0)
		row.add_child(lbl)
		var stop_btn := Button.new()
		stop_btn.text = "Stop"
		stop_btn.pressed.connect(_on_unassign_station.bind(s))
		row.add_child(stop_btn)


func _build_stockpile_section(content: VBoxContainer) -> void:
	var good_ids: Array = game_state.economy.stockpile.keys()
	good_ids.sort()
	var any_stock := false
	for good_id in good_ids:
		var amt: int = game_state.economy.stockpile[good_id]
		if amt > 0:
			any_stock = true
			var l := Label.new()
			l.text = "  %s x%d" % [GameDB.good(good_id)["name"], amt]
			content.add_child(l)
	if not any_stock:
		var l := Label.new()
		l.text = "  (empty)"
		content.add_child(l)


func _build_larder_section(content: VBoxContainer) -> void:
	for i in range(game_state.larder.slot_count):
		var row := HBoxContainer.new()
		content.add_child(row)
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


## Read-only view of each class's abilities and default standing orders
## (FFXII-style tactics). Stands in for Melvor's "Combat" nav item, but ours
## is organized per class rather than per combat stat (Attack/Strength/...)
## since there's no single leveled "combat skill" here -- the skill IS the
## class. A real tactics editor (letting the player rewrite these) is still
## an open question in DESIGN.md; this page is read-only for now.
func _build_combat_skills_section(content: VBoxContainer) -> void:
	var class_ids: Array = GameDB.classes.keys()
	class_ids.sort()
	for cid in class_ids:
		var c := GameDB.class_def(cid)
		var resource_id: String = String(c.get("resource", "") if c.get("resource") != null else "")
		var resource_suffix := ", %s" % resource_id.capitalize() if resource_id != "" else ""
		var header := Label.new()
		header.text = "\n%s (%s line%s)" % [c["name"], String(c["line"]).capitalize(), resource_suffix]
		header.add_theme_font_size_override("font_size", 16)
		content.add_child(header)

		for s in c["skills"]:
			var cost_text := ""
			if int(s.get("cost", 0)) > 0:
				cost_text = " -- costs %d %s" % [int(s["cost"]), String(s.get("cost_resource", "")).capitalize()]
			var l := Label.new()
			l.text = "  %s (%s, power %.1f)%s" % [s["name"], s["kind"], float(s["power"]), cost_text]
			content.add_child(l)

		var tactics_label := Label.new()
		tactics_label.text = "  Tactics (in priority order):"
		content.add_child(tactics_label)
		var i := 1
		for t in c["default_tactics"]:
			var skill_name := String(t["skill"])
			for s in c["skills"]:
				if s["id"] == t["skill"]:
					skill_name = s["name"]
			var l := Label.new()
			l.text = "    %d. If %s -> %s" % [i, _tactic_condition_text(t), skill_name]
			content.add_child(l)
			i += 1


func _tactic_condition_text(t: Dictionary) -> String:
	match String(t["condition"]):
		"always":
			return "always"
		"self_hp_below":
			return "self HP < %d%%" % int(float(t["value"]) * 100)
		"ally_hp_below":
			return "an ally's HP < %d%%" % int(float(t["value"]) * 100)
		"resource_at_least":
			return "resource >= %d" % int(t["value"])
		"enemy_count_at_least":
			return "enemy count >= %d" % int(t["value"])
		_:
			return String(t["condition"])


## "4x Iron Ingot, 1x Wolf Meat + 10g" -- or "no cost" for a gathered raw good
## with no gold_cost either.
func _recipe_cost_text(r: Dictionary) -> String:
	var inputs: Dictionary = r.get("inputs", {})
	var gold_cost: int = int(r.get("gold_cost", 0))
	var parts: Array = []
	for good_id in inputs:
		parts.append("%dx %s" % [int(inputs[good_id]), GameDB.good(good_id)["name"]])
	if gold_cost > 0:
		parts.append("%dg" % gold_cost)
	if parts.is_empty():
		return "no cost"
	return " + ".join(parts)


## One recipe's full line in the Crafting list: an assign/full/locked button,
## its material cost, craft time, sell price, and whatever it's actually for
## (an equip bonus, or a Larder passive effect) -- everything needed to
## decide whether it's worth staffing, with no tooltip required.
func _build_recipe_row(wid: String, r: Dictionary) -> Control:
	var row := HBoxContainer.new()

	var btn := Button.new()
	btn.text = "+ %s" % r["name"]
	btn.custom_minimum_size = Vector2(170, 0)
	var locked: bool = not game_state.progress.can_use_recipe(r["id"])
	var full: bool = game_state.economy.stations.size() >= game_state.party_slots()
	btn.disabled = locked or full
	if locked:
		btn.tooltip_text = "Locked until %s is cleared" % r["requires_zone_clear"]
	btn.pressed.connect(_on_assign_station.bind(wid, r["id"]))
	row.add_child(btn)

	var cost_label := Label.new()
	cost_label.text = "Cost: %s" % _recipe_cost_text(r)
	cost_label.custom_minimum_size = Vector2(270, 0)
	row.add_child(cost_label)

	var time_label := Label.new()
	time_label.text = "%ss" % int(r["seconds"])
	time_label.custom_minimum_size = Vector2(45, 0)
	row.add_child(time_label)

	var sell_label := Label.new()
	sell_label.text = "Sells %dg" % int(r["sell_price"])
	sell_label.custom_minimum_size = Vector2(80, 0)
	row.add_child(sell_label)

	var extra_label := Label.new()
	if r.has("equip"):
		var eq: Dictionary = r["equip"]
		extra_label.text = "[%s +%d %s]" % [String(eq["slot"]).capitalize(), int(eq["amount"]), String(eq["stat"]).to_upper()]
	elif r.has("passive_effect"):
		var eff: Dictionary = r["passive_effect"]
		extra_label.text = "[Larder +%d%% %s]" % [int(eff.get("percent", 0)), String(eff.get("stat", "?")).to_upper()]
	row.add_child(extra_label)

	return row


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


const GEAR_SLOTS := ["weapon", "armor", "accessory"]


func _equipped_summary(m: Combatant) -> String:
	var parts: Array = []
	for slot in GEAR_SLOTS:
		if m.equipped.has(slot):
			parts.append(GameDB.recipe(m.equipped[slot])["name"])
	if parts.is_empty():
		return ""
	return "  [%s]" % ", ".join(parts)


func _build_gear_row(m: Combatant) -> Control:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = m.display_name
	name_label.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_label)
	for slot in GEAR_SLOTS:
		row.add_child(_build_gear_option(m, slot))
	return row


## One slot's dropdown for one member: "Empty" plus every copy of matching
## gear currently in stock, plus whatever's already equipped there even if
## stock has since run out (so it stays visible/selectable, e.g. to swap
## back out). Each item spells out its own slot, so the dropdown reads fine
## without a separate header label.
func _build_gear_option(m: Combatant, slot: String) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(190, 0)
	var options: Array = [""]
	for good_id in game_state.available_gear_for_slot(slot):
		options.append(good_id)
	var equipped_id: String = m.equipped.get(slot, "")
	if equipped_id != "" and not options.has(equipped_id):
		options.append(equipped_id)
	for good_id in options:
		var item_name: String = "Empty" if good_id == "" else GameDB.recipe(good_id)["name"]
		opt.add_item("%s: %s" % [slot.capitalize(), item_name])
	opt.selected = maxi(options.find(equipped_id), 0)
	opt.item_selected.connect(_on_gear_selected.bind(m, slot, options))
	_gear_option_buttons.append(opt)
	return opt


func _on_gear_selected(index: int, m: Combatant, slot: String, options: Array) -> void:
	var good_id: String = options[index]
	if good_id == "":
		game_state.unequip_item(m, slot)
	else:
		game_state.equip_item(m, good_id)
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
	var pack_size := game_state.scaled_enemy_count(GameDB.roll_pack_size(data, _battle_rng))
	_battle_enemy_formation = Formation.new()
	# Split the pack across both enemy lines instead of dumping everyone in
	# front -- front line's first half also matters mechanically now: melee
	# can't reach the back half while any front-liner is still standing.
	var front_count := int(ceil(pack_size / 2.0))
	for i in range(pack_size):
		var line := "front" if i < front_count else "back"
		_battle_enemy_formation.add(Combatant.from_monster_data(data, line))

	_battle_party_formation = game_state.build_formation()
	_battle_engine = CombatEngine.new(_battle_party_formation, _battle_enemy_formation, _battle_rng)
	_battle_results = {"xp": 0, "loot": {}}
	_battle_active = true

	_set_mode(Mode.BATTLE)
	_rebuild_battle_panel()


## Octopath-ish arrangement: both sides' front lines face each other across
## the middle of the screen, back lines arrayed further out -- a flat list
## (the old layout) didn't show formation at all, which matters here since
## front/back determines who melee can even reach. Portraits are plain
## ColorRects sized and positioned for art to drop into later (see
## DESIGN.md's "Presentation & UI direction") -- no texture system exists
## yet, so a solid color stands in, keyed off class/species so it's at
## least a consistent visual identity per unit type.
const PORTRAIT_SIZE := Vector2(64, 64)
const CARD_WIDTH := 96.0

func _rebuild_battle_panel() -> void:
	_battle_party_bars.clear()
	_battle_enemy_bars.clear()
	for child in battle_panel.get_children():
		child.queue_free()

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.09, 0.09, 0.14)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	battle_panel.add_child(backdrop)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	battle_panel.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	vbox.add_child(_build_formation_grid(_battle_enemy_formation.back, _battle_enemy_formation.front + _battle_enemy_formation.summons, _battle_enemy_bars))

	var vs_label := Label.new()
	vs_label.text = "VS"
	vs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(vs_label)

	vbox.add_child(_build_formation_grid(_battle_party_formation.front + _battle_party_formation.summons, _battle_party_formation.back, _battle_party_bars))

	_battle_log = RichTextLabel.new()
	_battle_log.custom_minimum_size = Vector2(0, 160)
	_battle_log.bbcode_enabled = true
	vbox.add_child(_battle_log)

	_battle_result_panel = VBoxContainer.new()
	vbox.add_child(_battle_result_panel)


## Lays `top_row` and `bottom_row` out as a column-paired grid: position i in
## each row shares a column, so (say) a front-liner and their back-line
## "lane partner" read as a pair instead of two disconnected rows. Rows of
## different lengths are padded with blank spacer cells (always on the
## right) so columns still line up; the whole grid is centered horizontally.
func _build_formation_grid(top_row: Array, bottom_row: Array, bars: Dictionary) -> Control:
	var columns := maxi(maxi(top_row.size(), bottom_row.size()), 1)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	for m in _pad_row(top_row, columns):
		grid.add_child(_build_grid_cell(m, bars))
	for m in _pad_row(bottom_row, columns):
		grid.add_child(_build_grid_cell(m, bars))
	var center := CenterContainer.new()
	center.add_child(grid)
	return center


func _pad_row(members: Array, columns: int) -> Array:
	var padded: Array = members.duplicate()
	while padded.size() < columns:
		padded.append(null)
	return padded


func _build_grid_cell(m: Variant, bars: Dictionary) -> Control:
	if m == null:
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(CARD_WIDTH, 1)
		return spacer
	return _build_combatant_card(m, bars)


func _build_combatant_card(m: Combatant, bars: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	card.alignment = BoxContainer.ALIGNMENT_CENTER

	var portrait := ColorRect.new()
	portrait.custom_minimum_size = PORTRAIT_SIZE
	portrait.color = _portrait_color(m)
	var portrait_wrap := CenterContainer.new()
	portrait_wrap.add_child(portrait)
	card.add_child(portrait_wrap)

	var name_label := Label.new()
	name_label.text = "%s\nLv %d" % [m.display_name, m.level]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(name_label)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(CARD_WIDTH - 10, 14)
	bar.max_value = m.max_hp()
	bar.value = m.current_hp
	bar.show_percentage = false
	card.add_child(bar)

	var hp_label := Label.new()
	hp_label.text = "%d / %d" % [m.current_hp, m.max_hp()]
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(hp_label)

	bars[m] = {"card": card, "bar": bar, "hp_label": hp_label}
	return card


## Deterministic placeholder color per class (party) or species (monster) --
## not random, so the same class/species always reads the same until real
## art replaces it.
func _portrait_color(m: Combatant) -> Color:
	var seed_text: String = m.class_id if m.class_id != "" else m.display_name
	var hue := float(hash(seed_text) % 360) / 360.0
	return Color.from_hsv(hue, 0.55, 0.85)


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
	var frac: float = float(m.current_hp) / float(m.max_hp())
	var bar_color: Color
	if frac > 0.6:
		bar_color = Color(0.32, 0.72, 0.32)
	elif frac > 0.3:
		bar_color = Color(0.85, 0.74, 0.22)
	else:
		bar_color = Color(0.78, 0.26, 0.26)
	var fill := StyleBoxFlat.new()
	fill.bg_color = bar_color
	info["bar"].add_theme_stylebox_override("fill", fill)
	info["card"].modulate = Color(1, 1, 1, 1) if m.is_alive() else Color(0.45, 0.45, 0.45, 0.6)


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
