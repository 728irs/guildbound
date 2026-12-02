extends Control
## The first playable slice of the new turn-based design: pick a party,
## fight one real turn-based battle end to end, see the result, go again.
## Proves CombatEngine/Combatant/Formation work through actual UI, not just
## headless tests. No capital city / mission board / crafting yet -- those
## are still undesigned (see DESIGN.md's Open Questions). Placeholder
## visuals throughout (plain labels/buttons); real art drops in later.
##
## Hero and Heroine (see data/protagonists.json) are always in the roster --
## there's no character-creation step any more. The player fills out the
## rest of the active party (up to GameDB.active_party_size(), 5) from the
## other classes, respecting the front/back slot caps (3 each).

enum Mode { PARTY_SETUP, BATTLE }

const ENEMY_PACK := ["goblin", "goblin_brute"]
const RECRUIT_LEVEL := 5
const PROTAGONIST_IDS := ["hero", "heroine"]

var mode: int = Mode.PARTY_SETUP
var game_state: GameState

var party_setup_panel: Control
var battle_panel: Control

var _picked_classes: Array = []     # String[] -- class ids chosen this setup pass
var _class_buttons: Dictionary = {} # class id -> Button
var _setup_status: Label
var _start_button: Button

var _engine: CombatEngine
var _battle_log: RichTextLabel
var _status_box: VBoxContainer
var _action_box: VBoxContainer
var _result_panel: VBoxContainer


func _ready() -> void:
	GameDB.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	game_state = GameState.new()

	party_setup_panel = _build_party_setup_panel()
	add_child(party_setup_panel)
	battle_panel = Control.new()
	battle_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(battle_panel)

	_set_mode(Mode.PARTY_SETUP)


func _set_mode(m: int) -> void:
	mode = m
	party_setup_panel.visible = (m == Mode.PARTY_SETUP)
	battle_panel.visible = (m == Mode.BATTLE)
	if m == Mode.PARTY_SETUP:
		_refresh_party_setup()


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


# ----------------------------------------------------------------- Party setup

func _build_party_setup_panel() -> Control:
	var panel := Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	return panel


func _refresh_party_setup() -> void:
	_picked_classes.clear()
	_class_buttons.clear()
	var vbox := _rebuild_scrollable(party_setup_panel)

	var header := Label.new()
	header.text = "Your party"
	header.add_theme_font_size_override("font_size", 22)
	vbox.add_child(header)

	var fixed_label := Label.new()
	fixed_label.text = "Always with you:"
	vbox.add_child(fixed_label)
	for pid in PROTAGONIST_IDS:
		var p := GameDB.protagonist(pid)
		var c := GameDB.class_def(p["class_id"])
		var l := Label.new()
		l.text = "  %s -- %s (%s)" % [p["name"], c["name"], String(c["line"]).capitalize()]
		vbox.add_child(l)

	var pick_label := Label.new()
	pick_label.text = "\nFill out the rest of the party (up to %d more):" % (GameDB.active_party_size() - PROTAGONIST_IDS.size())
	vbox.add_child(pick_label)

	_setup_status = Label.new()
	vbox.add_child(_setup_status)

	var grid := GridContainer.new()
	grid.columns = 2
	vbox.add_child(grid)
	var class_ids: Array = GameDB.classes.keys()
	class_ids.sort()
	var protagonist_classes: Array = PROTAGONIST_IDS.map(func(pid): return GameDB.protagonist(pid)["class_id"])
	for cid in class_ids:
		if protagonist_classes.has(cid):
			continue   # Hero/Heroine already bring this class -- not a separate pick
		var c := GameDB.class_def(cid)
		var btn := Button.new()
		btn.text = "%s (%s)" % [c["name"], String(c["line"]).capitalize()]
		btn.toggle_mode = true
		btn.pressed.connect(_on_class_toggled.bind(cid, btn))
		grid.add_child(btn)
		_class_buttons[cid] = btn

	_start_button = Button.new()
	_start_button.text = "\nStart Battle"
	_start_button.pressed.connect(_on_start_battle)
	vbox.add_child(_start_button)

	_update_setup_status()


## Hero (front, Warrior) and Heroine (back, Cleric) already occupy one
## front and one back slot -- picks that would overflow whichever line
## they'd default into get disabled rather than silently failing at
## Formation.add() time.
func _front_back_counts_so_far() -> Dictionary:
	var front := 0
	var back := 0
	for pid in PROTAGONIST_IDS:
		var line: String = GameDB.class_def(GameDB.protagonist(pid)["class_id"])["line"]
		if line == "front":
			front += 1
		else:
			back += 1
	for cid in _picked_classes:
		if GameDB.class_def(cid)["line"] == "front":
			front += 1
		else:
			back += 1
	return {"front": front, "back": back}


func _on_class_toggled(cid: String, btn: Button) -> void:
	if btn.button_pressed:
		var max_picks: int = GameDB.active_party_size() - PROTAGONIST_IDS.size()
		var counts := _front_back_counts_so_far()
		var line: String = GameDB.class_def(cid)["line"]
		var line_cap: int = GameDB.front_slots() if line == "front" else GameDB.back_slots()
		if _picked_classes.size() >= max_picks or counts[line] >= line_cap:
			btn.button_pressed = false
			return
		_picked_classes.append(cid)
	else:
		_picked_classes.erase(cid)
	_update_setup_status()


func _update_setup_status() -> void:
	var max_picks: int = GameDB.active_party_size() - PROTAGONIST_IDS.size()
	_setup_status.text = "%d / %d picked" % [_picked_classes.size(), max_picks]
	_start_button.disabled = false   # Hero + Heroine alone are a valid (if small) party


func _on_start_battle() -> void:
	game_state.roster.clear()
	for pid in PROTAGONIST_IDS:
		game_state.add_to_roster(Combatant.from_protagonist(pid, RECRUIT_LEVEL))
	for cid in _picked_classes:
		game_state.add_to_roster(Combatant.from_class(cid, RECRUIT_LEVEL))
	game_state.set_active(range(game_state.roster.size()))
	_start_battle()
	_set_mode(Mode.BATTLE)


# --------------------------------------------------------------------- Battle

func _start_battle() -> void:
	var party := game_state.build_formation()
	var enemy_formation := Formation.new()
	for mid in ENEMY_PACK:
		enemy_formation.add(Combatant.from_monster(mid), true)
	_engine = CombatEngine.new(party, enemy_formation)
	_refresh_battle()


func _refresh_battle() -> void:
	var vbox := _rebuild_scrollable(battle_panel)

	var header := Label.new()
	header.text = "Round %d" % _engine.round_number
	header.add_theme_font_size_override("font_size", 22)
	vbox.add_child(header)

	_status_box = VBoxContainer.new()
	vbox.add_child(_status_box)
	_render_status()

	var log_label := Label.new()
	log_label.text = "\nBattle log:"
	vbox.add_child(log_label)
	_battle_log = RichTextLabel.new()
	_battle_log.custom_minimum_size = Vector2(0, 220)
	_battle_log.bbcode_enabled = false
	_battle_log.text = "\n".join(_engine.log)
	vbox.add_child(_battle_log)

	_action_box = VBoxContainer.new()
	vbox.add_child(_action_box)
	_render_actions()


func _render_status() -> void:
	for child in _status_box.get_children():
		child.queue_free()
	var party_label := Label.new()
	party_label.text = "Party:"
	_status_box.add_child(party_label)
	for m in _engine.party.all_members():
		_status_box.add_child(_combatant_status_label(m, true))
		var minion: Combatant = _engine.party.minions.get(m)
		if minion != null:
			_status_box.add_child(_minion_status_label(minion))
	var enemy_label := Label.new()
	enemy_label.text = "\nEnemies:"
	_status_box.add_child(enemy_label)
	for m in _engine.enemies.all_members():
		_status_box.add_child(_combatant_status_label(m, false))
		var enemy_minion: Combatant = _engine.enemies.minions.get(m)
		if enemy_minion != null:
			_status_box.add_child(_minion_status_label(enemy_minion))


func _combatant_status_label(m: Combatant, show_sp: bool) -> Label:
	var l := Label.new()
	var dead_tag := "  [DOWN]" if not m.is_alive() else ""
	var sp_tag := "  SP %d/%d" % [m.current_sp, m.max_sp] if show_sp else ""
	var mana_tag := "  Mana %d/%d" % [m.resource_current, m.resource_max] if m.resource_name == "mana" else ""
	var armor_tag := "  Armor x%d" % m.armor_points if m.armor_points > 0 else ""
	l.text = "  %s  HP %d/%d%s%s%s%s" % [m.display_name, m.current_hp, m.max_hp(), sp_tag, mana_tag, armor_tag, dead_tag]
	return l


func _minion_status_label(minion: Combatant) -> Label:
	var l := Label.new()
	var dead_tag := "  [DESTROYED]" if not minion.is_alive() else ""
	l.text = "      guarded by %s  HP %d/%d%s" % [minion.display_name, minion.current_hp, minion.max_hp(), dead_tag]
	return l


## Shows the current actor's choices if it's a party member's turn, fast-
## forwards through any run of enemy/ally-AI turns otherwise, and shows the
## result panel once the battle's over. This is the engine's whole "driving
## loop" -- there's no real-time ticking, each call just resolves however
## far it can go before needing player input again.
func _render_actions() -> void:
	for child in _action_box.get_children():
		child.queue_free()

	while not _engine.is_over() and not _engine.is_party_turn():
		_engine.take_ai_turn()
		_refresh_battle()
		return   # _refresh_battle() just re-entered this function; stop here

	if _engine.is_over():
		_show_battle_result()
		return

	var actor := _engine.current_actor
	var turn_label := Label.new()
	turn_label.text = "\n%s's turn -- %d SP to spend" % [actor.display_name, actor.current_sp]
	_action_box.add_child(turn_label)

	for skill in actor.affordable_skills():
		var btn := Button.new()
		btn.text = "%s (%d SP%s)" % [skill["name"], int(skill["sp_cost"]), ", %d mana" % int(skill["mana_cost"]) if skill.has("mana_cost") else ""]
		btn.pressed.connect(_on_skill_chosen.bind(skill))
		_action_box.add_child(btn)

	if actor.current_sp >= CombatEngine.DEFEND_SP_COST:
		var defend_btn := Button.new()
		defend_btn.text = "Defend (1 SP, +1 armor point)"
		defend_btn.pressed.connect(_on_defend_chosen)
		_action_box.add_child(defend_btn)


func _on_skill_chosen(skill: Dictionary) -> void:
	if skill["pool"] == "self":
		_perform_and_refresh(skill["id"], _engine.current_actor)
		return
	for child in _action_box.get_children():
		child.queue_free()
	var prompt := Label.new()
	prompt.text = "Choose a target for %s:" % skill["name"]
	_action_box.add_child(prompt)
	for target in _engine.valid_targets(_engine.current_actor, skill):
		var btn := Button.new()
		btn.text = "%s (HP %d/%d)" % [_target_label(target), target.current_hp, target.max_hp()]
		btn.pressed.connect(_perform_and_refresh.bind(skill["id"], target))
		_action_box.add_child(btn)


## "Turret (guarding Engineer)" when `target` is a minion shielding someone
## -- valid_targets() already redirected the attack to it, so this just
## makes the button's wording match what's actually about to get hit.
func _target_label(target: Combatant) -> String:
	for owner in _engine.party.minions:
		if _engine.party.minions[owner] == target:
			return "%s (guarding %s)" % [target.display_name, owner.display_name]
	for owner in _engine.enemies.minions:
		if _engine.enemies.minions[owner] == target:
			return "%s (guarding %s)" % [target.display_name, owner.display_name]
	return target.display_name


func _on_defend_chosen() -> void:
	_perform_and_refresh(CombatEngine.DEFEND_SKILL_ID, null)


func _perform_and_refresh(skill_id: String, target: Variant) -> void:
	_engine.perform_action(skill_id, target)
	_refresh_battle()


func _show_battle_result() -> void:
	for child in _action_box.get_children():
		child.queue_free()
	_result_panel = VBoxContainer.new()
	_action_box.add_child(_result_panel)

	var result_label := Label.new()
	if _engine.party_won():
		var xp: int = 0
		for m in _engine.enemies.all_members():
			xp += m.xp_yield
		game_state.award_xp_to_roster(xp)
		result_label.text = "\nVictory! +%d XP to the whole roster (full share)." % xp
	else:
		result_label.text = "\nDefeat..."
	_result_panel.add_child(result_label)

	var return_btn := Button.new()
	return_btn.text = "Recruit again"
	return_btn.pressed.connect(func(): _set_mode(Mode.PARTY_SETUP))
	_result_panel.add_child(return_btn)
