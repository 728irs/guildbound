class_name CombatBody2D
extends CharacterBody2D
## Shared base for anything that fights in the 2D world: the player,
## companions, and enemies. Holds a Combatant (stats/cooldowns/talents),
## applies gravity, and handles taking/dealing hits via simple hitbox
## overlap -- no animation-driven hit windows yet, just a short timer after
## a skill is used. Placeholder visuals: a flat colored rect + a floating
## HP bar, drawn in _draw() rather than needing real sprites yet.

const GRAVITY := 1200.0
const DEFAULT_BODY_SIZE := Vector2(28, 44)
## Placeholder deceleration (px/sec^2) a knockback impulse coasts to a
## stop at while hitstunned/staggered -- DESIGN.md's knockback distances
## are themselves explicitly illustrative, not tuned, so this is too.
const KNOCKBACK_FRICTION := 900.0

## The one shared DESIGN.md "combat engagement" state (both party members
## share it) -- set once by GameWorld at game start. There's only ever one
## PartyState alive at a time (no multiplayer, no nested worlds), so this
## ambient class-level pointer (same spirit as GameDB's own static-everything
## singleton) avoids threading a reference through every body's constructor.
## Null in any context that never starts a real game (tests), which every
## call site below already guards for.
static var active_party_state: PartyState = null

var combatant: Combatant
var team: String = "party"      # "party" or "enemy" -- hits only land across teams
var body_color: Color = Color.WHITE
var facing: int = 1              # 1 = right, -1 = left

## Per-instance so a player-created character's body_type_id (see
## Combatant/GameDB.body_types()) can actually resize the placeholder rect --
## GameWorld sets this from the combatant before add_child(). Monsters and
## anything else with no body_type_id just keep DEFAULT_BODY_SIZE.
var body_size: Vector2 = DEFAULT_BODY_SIZE


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	combatant.tick_cooldowns(delta)
	combatant.tick_statuses(delta)
	## Stun/Sleep lock out everything, so _update_behavior() (input/AI) is
	## skipped entirely rather than just having its result overridden.
	## Hitstun/stagger from a landed knockback-eligible hit do the same
	## (DESIGN.md's "stagger briefly prevents movement and attacks") but
	## *don't* hard-zero velocity.x -- that would cancel the very knockback
	## impulse (set by a separate attacking body's receive_hit(), possibly
	## this same frame) that caused the hitstun in the first place, so it's
	## instead left to coast to a stop on its own. Root still runs
	## _update_behavior() (so attacks/input work -- "prevents movement
	## only") but then zeroes whatever horizontal movement it produced. A
	## downed (0 HP) fighter checks first and stops acting entirely --
	## DESIGN.md's Death, Saves, and Resurrection -- but gravity above
	## still applies; there's no ragdoll, it just stops moving on its own.
	if not combatant.is_alive():
		velocity.x = 0
	elif combatant.is_controlled("stun") or combatant.is_controlled("sleep"):
		velocity.x = 0
	elif combatant.is_hitstunned() or combatant.is_staggered():
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
	elif combatant.is_controlled("root"):
		_update_behavior(delta)
		velocity.x = 0
	else:
		_update_behavior(delta)
	move_and_slide()
	queue_redraw()


## Overridden by subclasses: input handling (player) or AI (companion/enemy).
func _update_behavior(_delta: float) -> void:
	pass


## Spends the skill's resources, opens `hitbox` briefly (sized/positioned
## to the skill's own range, in the direction `facing`), and resolves it
## against whatever living bodies are caught inside: damage for
## melee/ranged/magic skills against the opposing team, healing for
## heal-kind skills against the same team. Buff-kind skills (Taunt,
## Berserker's Rage, ...) just spend the cost/cooldown for now -- no
## mechanical effect is designed yet, see DESIGN.md's Open Questions. Call
## from a subclass once it's decided a cast is both desired and legal
## (combatant.can_use_skill(skill)).
##
## No-ops (keeping the skill off cooldown so it can still be tried again
## once the control expires) if Stun/Sleep block all actions, Silence
## blocks this skill's magic/heal/buff kind, or Disarm blocks its melee/
## ranged kind -- DESIGN.md's Status effects control table.
func _perform_attack(skill: Dictionary, hitbox: Area2D) -> void:
	if combatant.is_controlled("stun") or combatant.is_controlled("sleep") or combatant.is_hitstunned() or combatant.is_staggered():
		return
	var kind: String = skill.get("kind", "melee")
	if combatant.is_controlled("silence") and kind in ["magic", "heal", "buff"]:
		return
	if combatant.is_controlled("disarm") and kind in ["melee", "ranged"]:
		return
	combatant.spend_mp(int(skill["mp_cost"]))
	combatant.start_cooldown(skill["id"], float(skill["cooldown"]))
	## DESIGN.md's Combat engagement and AI: an actual attack attempt is
	## one of the three ways "combat begins" -- covers both "you attack"
	## (a party member swinging) and "an enemy actively targets you" (an
	## Enemy2D swinging at the party), since both flow through here.
	if kind != "buff" and active_party_state != null:
		active_party_state.on_engagement_trigger()
	if kind == "buff":
		return

	## DESIGN.md's Skins & Visual Identity weapon grips addendum: a weapon
	## category can opt into "projectile" (so far just Wand) instead of
	## the usual instant hitbox below -- see Projectile2D.
	if combatant.weapon_category("main_hand").get("projectile", false):
		_fire_projectile(skill)
		return

	_fit_hitbox_to_skill(hitbox, skill)
	hitbox.monitoring = true
	await get_tree().create_timer(0.08).timeout
	if not is_instance_valid(self):
		return
	for body in hitbox.get_overlapping_bodies():
		if body == self or not (body is CombatBody2D):
			continue
		var target := body as CombatBody2D
		if not target.combatant.is_alive():
			continue
		if kind == "heal":
			if target.team == team:
				var before_hp := target.combatant.current_hp
				CombatMath.resolve_heal(combatant, skill, target.combatant)
				target.queue_redraw()
				var effective_heal := target.combatant.current_hp - before_hp
				credit_heal_threat(effective_heal)
		elif target.team != team:
			target.receive_hit(combatant, skill, self)
	hitbox.monitoring = false


## The "projectile" alternative to the instant hitbox above: spawns a
## Projectile2D that actually travels in `facing` from this body's edge
## and resolves the hit (or heal) the moment it touches a valid target,
## instead of resolving instantly against whatever's already standing in
## the hitbox 0.08s from now. Added as a sibling (get_parent(), same
## spirit as Enemy2D._drop_loot()'s ItemPickup2D) rather than a child of
## this body, so it keeps traveling independently of this body's own
## later movement.
func _fire_projectile(skill: Dictionary) -> void:
	var projectile := Projectile2D.new()
	projectile.skill = skill
	projectile.attacker = combatant
	projectile.attacker_body = self
	projectile.team = team
	projectile.facing = facing
	projectile.global_position = global_position + Vector2(body_size.x / 2.0 * facing, 0.0)
	get_parent().add_child(projectile)


## DESIGN.md's "effective healing generates 50% threat, overheal zero" --
## `effective_heal` is already overheal-free (current_hp's own clamp).
## Threat only exists on Enemy2D (world layer, not Combatant), so this
## credits every living enemy the party is currently fighting; there's no
## broader aggro-group concept yet than "every enemy in the 'enemy' group".
## Public (not `_`-prefixed) because Projectile2D's own delayed heal-kind
## resolution needs to call it back on whichever body fired it, same as
## Enemy2D's own add_heal_threat()/add_threat() are public for the
## opposite direction.
func credit_heal_threat(effective_heal: int) -> void:
	if effective_heal <= 0:
		return
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy2D
		if enemy != null and enemy.combatant.is_alive():
			enemy.add_heal_threat(self, effective_heal)


## Resizes `hitbox`'s (sole) collision shape to the skill's declared
## range and pushes it out from the body's edge in the direction `facing`,
## so e.g. a longer-range skill actually reaches further rather than every
## skill sharing one fixed-size melee box.
func _fit_hitbox_to_skill(hitbox: Area2D, skill: Dictionary) -> void:
	var reach: float = maxf(20.0, float(skill.get("range", 48)))
	var shape := (hitbox.get_child(0) as CollisionShape2D).shape as RectangleShape2D
	shape.size = Vector2(reach, 40)
	hitbox.position.x = (body_size.x / 2.0 + reach / 2.0) * facing


## `attacker_body` is only used to work out a knockback impulse's
## direction (Combatant has no position of its own) -- pass null (the
## default) from anywhere that doesn't have the attacking body handy;
## that hit just can't physically displace this one.
func receive_hit(attacker: Combatant, skill: Dictionary, attacker_body: CombatBody2D = null) -> void:
	var before_hp := combatant.current_hp
	CombatMath.resolve_damage(attacker, skill, combatant)
	_apply_pending_knockback(attacker_body)
	if team == "party" and active_party_state != null:
		## DESIGN.md's "exits automatically 5 seconds after taking a hit" --
		## fires on the attempt landing here at all (dodge/block/parry/
		## invincible or not), since "an enemy actively targets you" is
		## itself one of the three ways combat begins, separate from
		## whether the hit actually connected -- see PartyState.on_hit_taken().
		active_party_state.on_hit_taken()
	elif team == "enemy" and attacker_body != null and self is Enemy2D:
		(self as Enemy2D).add_threat(attacker_body, float(before_hp - combatant.current_hp) * attacker.threat_multiplier())
	queue_redraw()
	if not combatant.is_alive():
		_on_death()


## Reads (and clears) whatever knockback CombatMath.resolve_damage() just
## queued on `combatant` and turns it into an actual velocity impulse away
## from `attacker_body` -- DESIGN.md's Knockback, stagger, and interrupts.
## Distances/speeds are explicitly illustrative placeholders (see
## GameDB.IMPACT_KNOCKBACK_SPEED), not tuned values.
func _apply_pending_knockback(attacker_body: CombatBody2D) -> void:
	var impact := combatant.consume_pending_knockback()
	if impact == "" or attacker_body == null:
		return
	var dir := signf(global_position.x - attacker_body.global_position.x)
	velocity.x = (dir if dir != 0.0 else float(facing)) * float(GameDB.IMPACT_KNOCKBACK_SPEED.get(impact, 0.0))


## Overridden by subclasses -- default just removes the body.
func _on_death() -> void:
	queue_free()


func _draw() -> void:
	var half := body_size / 2.0
	draw_rect(Rect2(-half, body_size), body_color)

	var hp_frac: float = float(combatant.current_hp) / float(maxi(1, combatant.max_hp()))
	var bar_pos := Vector2(-half.x, -half.y - 10)
	var bar_size := Vector2(body_size.x, 5)
	draw_rect(Rect2(bar_pos, bar_size), Color(0.15, 0.15, 0.15))
	draw_rect(Rect2(bar_pos, Vector2(bar_size.x * hp_frac, bar_size.y)), Color(0.2, 0.9, 0.2))

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-half.x, -half.y - 14), combatant.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
