extends Node2D
## Standalone art-production calibration scene -- NOT part of the real
## game (scenes/game.tscn / game_world.gd are untouched by this). Verifies
## the proposed MapleStory/Octopath-inspired rendering standards (see
## DESIGN.md's Presentation & Art / Rendering, Camera & Sprite Standards)
## before any real character art gets made: character screen-occupancy at
## 64px vs 72px, a 32x32 tile grid for scale calibration, platform/prop/
## enemy/boss relative sizing, and camera-zoom/resolution behavior. Built
## entirely in code, same pattern as scripts/ui/debug_browser.gd -- run it
## directly (F6 in the editor, or `godot --path . scenes/visual_scale_test.tscn`),
## it is not `run/main_scene` and nothing here changes real gameplay data.
##
## Character Art Integration pass: each placeholder character now also
## carries a CharacterVisual (see scripts/world/character_visual.gd),
## which renders the current skin's real frames from assets/characters/
## the moment they exist and draws nothing otherwise -- the flat
## placeholder box below is only drawn while CharacterVisual's current
## skin has no texture yet, so this scene needs no code change at all as
## real art lands. Collision/placeholder-box height stays sized from
## `_char_height` exactly as before -- that's a pure gameplay/overlay
## sizing knob now, independent of CharacterVisual (DESIGN.md's Skins &
## Visual Identity dropped the old 64/72-folder asset-height split; a
## skin's drawn size is whatever its art was drawn at). CharacterVisual's
## frame is always 96x96 regardless -- see the collision overlay (L) for
## that independence made visible.

const TILE := 32.0
const GROUND_Y := 0.0
const GRAVITY := 1200.0
const SPEED := 220.0
const JUMP_VELOCITY := -420.0
## The animation-frame canvas every character sprite sheet is proposed to
## use; see Rendering, Camera & Sprite Standards. Drawn as a translucent
## outline around each placeholder so frame overhead is visible at a
## glance, not just written down. Pulled from CharacterVisual itself so
## the calibration overlay can never drift from what it actually renders.
const FRAME_SIZE := CharacterVisual.FRAME_SIZE
const FRAME_FOOT_MARGIN := CharacterVisual.FRAME_FOOT_MARGIN

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]

var _characters: Array[Node2D] = []
var _character_genders: Array[String] = ["male", "female"]
var _controlled_index := 0
var _char_height := 72.0
var _camera: Camera2D
var _grid: Node2D
var _grid_visible := true
var _frame_overlay_visible := true
var _proportion_overlay_visible := false
var _collision_overlay_visible := false
var _hud: Label
var _res_index := 1
var _attack_timer := 0.0   # seconds left showing _attack_state on the controlled character
var _attack_state := "attack"   # which attack animation group X/Z triggers


func _ready() -> void:
	_build_grid()
	_build_ground_and_platforms()
	_build_props()
	_build_enemies_and_boss()
	_build_characters()
	_build_camera()
	_build_hud()
	# DisplayServer.window_set_size(RESOLUTIONS[_res_index])
	_refresh_hud()


func _physics_process(delta: float) -> void:
	var body := _characters[_controlled_index] as CharacterBody2D
	body.velocity.y += GRAVITY * delta
	var dir := 0.0
	if Input.is_action_pressed("move_left"):
		dir -= 1.0
	if Input.is_action_pressed("move_right"):
		dir += 1.0
	body.velocity.x = dir * SPEED
	if dir != 0.0:
		var visual: Node2D = body.get_node("Visual")
		visual.scale.x = signf(dir)
		var character_visual: CharacterVisual = body.get_node("CharacterVisual")
		character_visual.set_facing(int(signf(dir)))
	if Input.is_action_just_pressed("jump") and body.is_on_floor():
		body.velocity.y = JUMP_VELOCITY
	body.move_and_slide()
	var character_visual_for_state: CharacterVisual = body.get_node("CharacterVisual")
	if _attack_timer > 0.0:
		_attack_timer -= delta
		character_visual_for_state.set_state(_attack_state)
	elif not body.is_on_floor():
		character_visual_for_state.set_state("jump")
	elif dir != 0.0:
		character_visual_for_state.set_state("run")
	else:
		character_visual_for_state.set_state("idle")
	_camera.global_position = _camera.global_position.lerp(body.global_position + Vector2(100, -120), 0.08)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				_controlled_index = (_controlled_index + 1) % _characters.size()
			KEY_H:
				_char_height = 64.0 if _char_height == 72.0 else 72.0
				_apply_character_height()
			KEY_G:
				_grid_visible = not _grid_visible
				_grid.visible = _grid_visible
			KEY_O:
				_frame_overlay_visible = not _frame_overlay_visible
				_redraw_all_characters()
			KEY_K:
				_proportion_overlay_visible = not _proportion_overlay_visible
				_redraw_all_characters()
			KEY_L:
				_collision_overlay_visible = not _collision_overlay_visible
				_redraw_all_characters()
			KEY_M:
				_toggle_controlled_gender()
			KEY_MINUS:
				_camera.zoom = (_camera.zoom - Vector2(0.1, 0.1)).clamp(Vector2(0.2, 0.2), Vector2(4, 4))
			KEY_EQUAL:
				_camera.zoom = (_camera.zoom + Vector2(0.1, 0.1)).clamp(Vector2(0.2, 0.2), Vector2(4, 4))
			KEY_R:
				_camera.zoom = Vector2.ONE
			KEY_1, KEY_2, KEY_3, KEY_4:
				_res_index = event.keycode - KEY_1
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(RESOLUTIONS[_res_index])
			KEY_F:
				var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_B:
				var borderless := DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, not borderless)
			KEY_X, KEY_C, KEY_Z:
				## Weapon alignment grips POC -- plays the controlled
				## character's attack animation once so the placeholder
				## blade (WeaponVisual) can be watched tracking the hand
				## through the whole swing. X plays Fist Weapons' real
				## basic attack via CharacterVisual.trigger_basic_attack()
				## keyed off its approved GameDB attack_group ("fist"),
				## which alternates right punch/left hook each press
				## (mashable, not a strict combo -- see DESIGN.md's
				## weapon-category -> attack animation grouping); C
				## force-plays the left hook specifically regardless of
				## the alternation (manual override for comparing/testing
				## it against the right punch without mashing X); Z plays
				## One-Handed Sword's real basic attack the same way,
				## resolving to the shared one-handed swing
				## ("attack_slash1h", also Dagger/One-Handed Axe/Mace's
				## attack_group).
				var cv: CharacterVisual = _characters[_controlled_index].get_node("CharacterVisual")
				match event.keycode:
					KEY_X: _attack_state = cv.trigger_basic_attack(GameDB.weapon_category_def("fist_weapons").get("attack_group", ""))
					KEY_C: _attack_state = "attack_left"
					_: _attack_state = cv.trigger_basic_attack(GameDB.weapon_category_def("one_handed_sword").get("attack_group", ""))
				var frames := cv.frame_count(_attack_state)
				_attack_timer = (float(frames) / cv.fps) if frames > 0 else 0.0
		_refresh_hud()


## A 32x32 grid across the whole playable span -- DESIGN.md's proposed
## environmental tile size -- so character height can be eyeballed in
## tile units (a 72px character is a hair over 2 tiles tall) without
## needing a ruler on the screenshot.
func _build_grid() -> void:
	_grid = Node2D.new()
	_grid.z_index = -5
	var rect := Rect2(Vector2(-300, -500), Vector2(2600, 700))
	var draw := func(node: Node2D):
		var x := rect.position.x
		while x <= rect.position.x + rect.size.x:
			node.draw_line(Vector2(x, rect.position.y), Vector2(x, rect.position.y + rect.size.y), Color(1, 1, 1, 0.12), 1.0)
			x += TILE
		var y := rect.position.y
		while y <= rect.position.y + rect.size.y:
			node.draw_line(Vector2(rect.position.x, y), Vector2(rect.position.x + rect.size.x, y), Color(1, 1, 1, 0.12), 1.0)
			y += TILE
	_grid.draw.connect(draw.bind(_grid))
	_grid.call_deferred("queue_redraw")
	add_child(_grid)


func _add_tiled_rect(pos: Vector2, size: Vector2, color: Color) -> void:
	var p := StaticBody2D.new()
	p.position = pos
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	p.add_child(collision)
	var visual := Node2D.new()
	var draw := func(node: Node2D):
		node.draw_rect(Rect2(-size / 2.0, size), color)
		node.draw_rect(Rect2(-size / 2.0, size), Color(0, 0, 0, 0.4), false, 2.0)
	visual.draw.connect(draw.bind(visual))
	visual.call_deferred("queue_redraw")
	p.add_child(visual)
	add_child(p)


## Ground strip plus two elevated platforms at different heights, all
## sized in whole 32px tiles so they line up with the grid.
func _build_ground_and_platforms() -> void:
	_add_tiled_rect(Vector2(1050, GROUND_Y + TILE / 2.0), Vector2(2900, TILE), Color(0.3, 0.45, 0.25))
	_add_tiled_rect(Vector2(1300, GROUND_Y - 160), Vector2(320, TILE), Color(0.35, 0.3, 0.25))
	_add_tiled_rect(Vector2(1650, GROUND_Y - 280), Vector2(260, TILE), Color(0.35, 0.3, 0.25))


func _add_prop(pos: Vector2, size: Vector2, color: Color, label: String) -> void:
	var node := Node2D.new()
	node.position = pos
	var draw := func(n: Node2D):
		n.draw_rect(Rect2(Vector2(-size.x / 2.0, -size.y), size), color)
	node.draw.connect(draw.bind(node))
	node.call_deferred("queue_redraw")
	var lbl := Label.new()
	lbl.text = label
	lbl.position = Vector2(-size.x / 2.0, -size.y - 18)
	node.add_child(lbl)
	add_child(node)


## A handful of simple environmental props (tree/rock/sign) for scale
## reference next to the characters/enemies.
func _build_props() -> void:
	_add_prop(Vector2(-150, GROUND_Y), Vector2(48, 96), Color(0.2, 0.5, 0.2), "Tree")
	_add_prop(Vector2(500, GROUND_Y), Vector2(40, 28), Color(0.5, 0.5, 0.5), "Rock")
	_add_prop(Vector2(850, GROUND_Y), Vector2(24, 64), Color(0.55, 0.4, 0.2), "Sign")


func _add_placeholder_body(pos: Vector2, size: Vector2, color: Color, label: String) -> void:
	var node := Node2D.new()
	node.position = pos
	var draw := func(n: Node2D):
		n.draw_rect(Rect2(Vector2(-size.x / 2.0, -size.y), size), color)
		n.draw_rect(Rect2(Vector2(-size.x / 2.0, -size.y), size), Color(0, 0, 0, 0.5), false, 2.0)
	node.draw.connect(draw.bind(node))
	node.call_deferred("queue_redraw")
	var lbl := Label.new()
	lbl.text = "%s\n%dpx" % [label, int(size.y)]
	lbl.position = Vector2(-size.x / 2.0, -size.y - 34)
	node.add_child(lbl)
	add_child(node)


## Several differently sized placeholder enemies plus one large boss, all
## standing on the ground strip -- DESIGN.md's "groups of monsters and
## large boss encounters" readability check.
func _build_enemies_and_boss() -> void:
	_add_placeholder_body(Vector2(0, GROUND_Y), Vector2(28, 40), Color(0.6, 0.2, 0.2), "Weak enemy")
	_add_placeholder_body(Vector2(120, GROUND_Y), Vector2(44, 64), Color(0.7, 0.3, 0.1), "Standard enemy")
	_add_placeholder_body(Vector2(280, GROUND_Y), Vector2(64, 96), Color(0.75, 0.4, 0.1), "Elite enemy")
	_add_placeholder_body(Vector2(650, GROUND_Y), Vector2(140, 220), Color(0.5, 0.1, 0.5), "Boss")


## Frame boundary (O), foot-anchor + proportion guides (K), and the
## actual gameplay collision rect (L) -- each independently toggleable,
## each drawn in local space around one placeholder character.
func _add_overlay(parent: Node2D, height_getter: Callable, collision_size_getter: Callable) -> void:
	var draw := func(n: Node2D):
		var h: float = height_getter.call()
		if _frame_overlay_visible:
			var frame_top := -(FRAME_SIZE.y - FRAME_FOOT_MARGIN)
			n.draw_rect(Rect2(Vector2(-FRAME_SIZE.x / 2.0, frame_top), FRAME_SIZE), Color(1, 1, 0, 0.5), false, 1.0)
			n.draw_circle(Vector2.ZERO, 3.0, Color(1, 0, 1))
		if _proportion_overlay_visible:
			# Character-top guide line (foot anchor is local origin, so
			# the top of a `h`-tall character sits `h` px above it) and
			# the frame's horizontal center -- both read straight off
			# the approved numbers, not invented per-layer coordinates
			# (DESIGN.md: layers composite off the one shared foot
			# anchor, with no per-item offset table).
			n.draw_line(Vector2(-FRAME_SIZE.x / 2.0, -h), Vector2(FRAME_SIZE.x / 2.0, -h), Color(0, 1, 1, 0.8), 1.0)
			n.draw_line(Vector2(0, -FRAME_SIZE.y + FRAME_FOOT_MARGIN), Vector2(0, FRAME_FOOT_MARGIN), Color(0, 1, 1, 0.4), 1.0)
		if _collision_overlay_visible:
			var csize: Vector2 = collision_size_getter.call()
			n.draw_rect(Rect2(Vector2(-csize.x / 2.0, -csize.y), csize), Color(1, 0.3, 0.3, 0.9), false, 2.0)
	parent.draw.connect(draw.bind(parent))
	parent.call_deferred("queue_redraw")


func _redraw_all_characters() -> void:
	for body in _characters:
		(body.get_node("Visual") as Node2D).queue_redraw()


## Male/female placeholder characters, side by side, sharing the same
## foot-anchor-at-origin convention, proportions, and 96x96 frame overlay
## -- "share consistent proportions and attachment points" from the
## rendering standards. Only `_controlled_index` actually moves/jumps;
## the other stands still for a clean side-by-side comparison shot.
func _build_characters() -> void:
	_characters = [
		_make_character(Vector2(-350, GROUND_Y), Color(0.25, 0.4, 0.75), "Male", "male"),
		_make_character(Vector2(-280, GROUND_Y), Color(0.8, 0.35, 0.55), "Female", "female"),
	]


func _make_character(pos: Vector2, color: Color, label: String, gender: String) -> CharacterBody2D:
	var body := CharacterBody2D.new()
	body.position = pos
	var shape := RectangleShape2D.new()
	shape.size = Vector2(roundf(_char_height * 0.5), _char_height)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position.y = -_char_height / 2.0
	body.add_child(collision)

	var character_visual := CharacterVisual.new()
	character_visual.name = "CharacterVisual"
	character_visual.configure(gender)
	body.add_child(character_visual)

	## Weapon alignment grips POC (DESIGN.md's Skins & Visual Identity) --
	## parented under CharacterVisual so set_facing()'s scale.x flip
	## mirrors the weapon for free. No new art needed: draws its own
	## placeholder blade (see weapon_visual.gd) until a real weapon
	## texture is set, and simply hides itself for any frame kael_default/
	## grip.json has no grip entry for yet (e.g. lyra_default, which has
	## none at all).
	var weapon_visual := WeaponVisual.new()
	weapon_visual.name = "WeaponVisual"
	weapon_visual.character_visual = character_visual
	character_visual.add_child(weapon_visual)

	var visual := Node2D.new()
	visual.name = "Visual"
	var draw := func(n: Node2D):
		## Only fall back to the flat placeholder box while the current
		## skin genuinely has no art for the current frame yet -- the
		## moment a real PNG exists this stops drawing on its own, no
		## code change needed.
		if character_visual.texture() == null:
			var h: float = n.get_meta("height")
			var w := roundf(h * 0.5)
			n.draw_rect(Rect2(Vector2(-w / 2.0, -h), Vector2(w, h)), n.get_meta("color"))
			n.draw_rect(Rect2(Vector2(-w / 2.0, -h), Vector2(w, h)), Color(0, 0, 0, 0.6), false, 2.0)
			# Head marker, roughly a fifth of total height, so silhouette
			# reads as a figure rather than a plain box.
			n.draw_circle(Vector2(0, -h + h * 0.09), h * 0.09, n.get_meta("color").lightened(0.2))
	visual.set_meta("height", _char_height)
	visual.set_meta("color", color)
	visual.draw.connect(draw.bind(visual))
	visual.call_deferred("queue_redraw")
	body.add_child(visual)
	_add_overlay(
		visual,
		func(): return visual.get_meta("height"),
		func(): return (body.get_child(0) as CollisionShape2D).shape.size as Vector2,
	)

	var lbl := Label.new()
	lbl.name = "NameLabel"
	lbl.text = "%s (%dpx)" % [label, int(_char_height)]
	lbl.position = Vector2(-30, -_char_height - 22)
	body.add_child(lbl)
	add_child(body)
	return body


## Re-sizes both placeholder characters' collision shape and the flat-box
## placeholder/overlay visuals when H toggles 64<->72, so the comparison
## is live rather than needing a scene reload. Doesn't touch
## CharacterVisual at all anymore -- a skin's drawn size is whatever its
## art was drawn at (DESIGN.md's Skins & Visual Identity dropped the old
## per-height asset-folder split), so this is purely a collision/overlay
## sizing knob now, independent of the renderer.
func _apply_character_height() -> void:
	for i in range(_characters.size()):
		var body: CharacterBody2D = _characters[i]
		var collision: CollisionShape2D = body.get_child(0)
		(collision.shape as RectangleShape2D).size = Vector2(roundf(_char_height * 0.5), _char_height)
		collision.position.y = -_char_height / 2.0
		var visual: Node2D = body.get_node("Visual")
		visual.set_meta("height", _char_height)
		visual.call_deferred("queue_redraw")
		var lbl: Label = body.get_node("NameLabel")
		lbl.text = lbl.text.split(" (")[0] + " (%dpx)" % int(_char_height)
		lbl.position.y = -_char_height - 22


## Swaps the currently-controlled character's gender live (M), proving
## CharacterVisual can re-point at a different gender's default skin
## without the body moving at all.
func _toggle_controlled_gender() -> void:
	var i := _controlled_index
	_character_genders[i] = "female" if _character_genders[i] == "male" else "male"
	var body: CharacterBody2D = _characters[i]
	var character_visual: CharacterVisual = body.get_node("CharacterVisual")
	character_visual.configure(_character_genders[i])
	var lbl: Label = body.get_node("NameLabel")
	lbl.text = "%s (%dpx)" % [_character_genders[i].capitalize(), int(_char_height)]


func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE
	_camera.position = Vector2(-300, -150)
	add_child(_camera)


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_hud = Label.new()
	_hud.position = Vector2(12, 12)
	_hud.add_theme_color_override("font_color", Color.WHITE)
	canvas.add_child(_hud)

	var hp_bar_bg := ColorRect.new()
	hp_bar_bg.color = Color(0.1, 0.1, 0.1, 0.8)
	hp_bar_bg.position = Vector2(12, 220)
	hp_bar_bg.size = Vector2(200, 18)
	canvas.add_child(hp_bar_bg)
	var hp_bar := ColorRect.new()
	hp_bar.color = Color(0.2, 0.8, 0.3)
	hp_bar.position = Vector2(14, 222)
	hp_bar.size = Vector2(196, 14)
	canvas.add_child(hp_bar)
	var hp_label := Label.new()
	hp_label.text = "HP (placeholder HUD)"
	hp_label.position = Vector2(12, 240)
	canvas.add_child(hp_label)


func _refresh_hud() -> void:
	var res := DisplayServer.window_get_size()
	_hud.text = (
		"Guildbound -- visual scale test\n"
		+ "Resolution: %dx%d (keys 1-4 to switch, F fullscreen, B borderless)\n" % [res.x, res.y]
		+ "Camera zoom: %.1fx (-/= to adjust, R to reset)\n" % _camera.zoom.x
		+ "Character height: %dpx (H to toggle 64/72)\n" % int(_char_height)
		+ "Controlling: %s (Tab to switch, arrows/A-D to move, Space to jump, M to swap gender, X punch (alternates L/R), C force left hook, Z sword swing)\n" % _characters[_controlled_index].get_node("NameLabel").text
		+ "Grid: %s (G)   Frame/anchor: %s (O)   Proportions: %s (K)   Collision: %s (L)" % [
			"on" if _grid_visible else "off",
			"on" if _frame_overlay_visible else "off",
			"on" if _proportion_overlay_visible else "off",
			"on" if _collision_overlay_visible else "off",
		]
	)
