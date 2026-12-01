extends Control
## Placeholder front door: a dense debug browser over the real data
## (classes, progression) plus the updater -- a dev tool, not the actual
## game (see scripts/ui/game_screen.gd for that). Built entirely in code,
## no .tscn content, same pattern as Argos's scripts/ui/data_browser.gd.

var _version_label: RichTextLabel
var _update_status: RichTextLabel
var _update_button: Button
var _install_button: Button
var _updater: Updater
var _pending_download_url := ""


func _ready() -> void:
	GameDB.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var title := Label.new()
	title.text = "Guildbound"
	title.add_theme_font_size_override("font_size", 28)
	root.add_child(title)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	tabs.add_child(_build_classes_tab())
	tabs.add_child(_build_progression_tab())
	tabs.add_child(_build_updater_tab())

	var errors := GameDB.validate()
	if not errors.is_empty():
		push_warning("Data problems:\n" + "\n".join(errors))


func _build_classes_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "Classes"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(220, 0)
	split.add_child(list)
	var detail := RichTextLabel.new()
	detail.bbcode_enabled = true
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(detail)
	var ids: Array = GameDB.classes.keys()
	ids.sort()
	for id in ids:
		list.add_item(GameDB.classes[id]["name"])
	list.item_selected.connect(func(i): detail.text = _class_text(ids[i]))
	list.select(0)
	detail.text = _class_text(ids[0])
	return split


func _class_text(id: String) -> String:
	var c := GameDB.class_def(id)
	var s := "[font_size=24][b]%s[/b][/font_size]   %s line\n\n" % [c["name"], c["line"].capitalize()]
	s += "[b]Base stats[/b]\n"
	for k in GameDB.STAT_KEYS:
		s += "[code]%-4s %3d[/code]\n" % [k.to_upper(), int(c["base_stats"][k])]
	s += "\n[b]Max SP:[/b] %d\n" % int(c["max_sp"])
	s += "[b]Resource:[/b] %s\n\n" % (c["resource"] if c.get("resource") != null else "—")
	s += "[b]Skills[/b]\n"
	for sk in c["skills"]:
		s += "[code]%-16s[/code] %s tier, %s, power %.1f, %d SP" % [sk["name"], sk["tier"], sk["kind"], float(sk.get("power", 0.0)), int(sk["sp_cost"])]
		if sk.get("mana_cost", 0) > 0:
			s += ", %d mana" % int(sk["mana_cost"])
		s += "\n"
	return s


func _build_progression_tab() -> Control:
	var panel := RichTextLabel.new()
	panel.name = "Progression"
	panel.bbcode_enabled = true
	var cap := GameDB.level_cap()
	var s := "[b]Level cap:[/b] %d\n\n[b]XP curve[/b]\n" % cap
	for lvl in range(1, cap + 1):
		s += "[code]Lv%3d  %12d xp[/code]\n" % [lvl, GameDB.xp_to_reach(lvl)]
	panel.text = s
	return panel


func _build_updater_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Updater"
	_updater = Updater.new()
	_version_label = RichTextLabel.new()
	_version_label.bbcode_enabled = true
	_version_label.custom_minimum_size = Vector2(0, 40)
	_version_label.text = "[b]Current version:[/b] %s" % Updater.current_version()
	box.add_child(_version_label)
	_update_button = Button.new()
	_update_button.text = "Check for updates"
	_update_button.pressed.connect(_on_check_pressed)
	box.add_child(_update_button)
	_install_button = Button.new()
	_install_button.text = "Download && install update"
	_install_button.visible = false
	_install_button.pressed.connect(_on_install_pressed)
	box.add_child(_install_button)
	_update_status = RichTextLabel.new()
	_update_status.bbcode_enabled = true
	_update_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_update_status)
	add_child(_updater)
	return box


func _on_check_pressed() -> void:
	_update_status.text = "Checking %s ..." % Updater.RELEASES_API_URL
	_update_button.disabled = true
	_install_button.visible = false
	_updater.check_for_update(_on_update_checked)


func _on_update_checked(result: Dictionary) -> void:
	_update_button.disabled = false
	if result.has("error"):
		_update_status.text = "[color=red]%s[/color]" % result["error"]
		return
	if result["is_newer"]:
		_pending_download_url = result["download_url"]
		_install_button.visible = true
		_update_status.text = "[color=green]Update available: %s -> %s[/color]\n%s" % [Updater.current_version(), result["version"], result["download_url"]]
	else:
		_update_status.text = "Already on the latest version (%s)." % Updater.current_version()


func _on_install_pressed() -> void:
	_install_button.disabled = true
	_update_status.text = "Downloading update ..."
	_updater.download_and_install(_pending_download_url, _on_install_result)


func _on_install_result(result: Dictionary) -> void:
	if result.has("error"):
		_install_button.disabled = false
		_update_status.text = "[color=red]%s[/color]" % result["error"]
	# On success the game quits itself (see Updater._install_windows_update)
	# before this would ever run.
