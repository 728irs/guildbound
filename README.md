# Guildbound (working title)

A real-time, MapleStory-style 2D side-scrolling platformer with a
two-person party -- your own created character plus one fixed story
companion, you directly control one of the two and the other fights and
follows autonomously. Built in **Godot 4.5** (GDScript). See `DESIGN.md`
for the full design (world/traversal, combat, companions, the four-tier
talent trees, factions) and its "Open Questions" section for what's still
undecided.

This is a full redesign of what used to be a turn-based, menu-driven JRPG
-- see `DEPRECATED-JRPG-DESIGN.md` for that design, and
`DEPRECATED-IDLE-DESIGN.md` for the idle/auto-battler design before that.
Neither is the plan any more; this README only describes what's here now.

This is a separate project from Argos (`728irs/Creature-Collector`) — no
shared code or data.

## Layout
```
data/classes.json         The 5 base classes (Warrior, Hunter, Rogue, Mage, Cleric): base_stats, basic_attack, and each class's 4-tier talent trees (base -> archetype -> specialization -> mastery).
data/monsters.json        Enemies for the test level: base_stats, basic_attack, xp_yield, move_speed, an optional loot table. Small and placeholder -- no real zone/encounter system yet.
data/items.json           A handful of items with flat stat bonuses, each tagged with one of GameDB.ITEM_SLOT_TYPES' 13 slot types (DESIGN.md's 14-slot Equipment & Appearance table); weapon items also carry a weapon_category -- minimal gear system, see GameDB.item_def()/roll_loot().
data/weapons.json          DESIGN.md's 24 approved weapon categories (hands, base_interval, and an "impact" light/medium/heavy tier for knockback/hitstun on the 20 physical ones -- magic implements like Wand/Mage Staff have none) -- see GameDB.weapon_category_def()/Combatant.attack_interval()/CombatMath's knockback hook.
data/status_effects.json  DESIGN.md's full Status effects table (~39 DoT/Control/Debuff/Buff/Cleanse effects) as static shapes (category, damage_type/tick_interval, control verb, stat+sign, stacking mode, cleanse_eligible) -- see GameDB.status_effect_def()/Combatant.apply_status(). No skill in classes.json grants one yet (which skill applies what, at what magnitude/duration, is content/balance work, not code).
data/knockback_resistance.json DESIGN.md's Active defense Lv10/archetype-path knockback-resistance table (e.g. "knight" -> 0.80) -- see GameDB.knockback_resistance_for()/Combatant.knockback_resistance().
data/progression.json     Level cap (100), points-per-tier (10/30/30/30), the levels each tier unlocks at, respec gold cost, and companion leash/teleport distances.
data/appearance.json      Preset hair/body-type option pools that CharacterSelectScreen's two fixed presets pick their values from (Phase 21 -- no longer player-chosen; eye/face styles removed in Phase 22, see below) -- body types also carry a `size` that resizes CombatBody2D's placeholder rect; hair is stored-only, no visual effect yet (no real art).
scripts/core/game_db.gd        Loads/validates the JSON above; the XP curve; class_def()/path_ids()/path_def()/monster() lookups; hair_styles()/body_types()/body_type_def(); validate() checks tree point-sum invariants, exactly-one-entry-node per tree, and appearance-preset consistency.
scripts/core/combatant.gd      One fighter's stats/talents/resources, pure data (RefCounted, no physics/input) -- used by the player, companions, and monsters alike. Real-time: skills sit on cooldowns and cost MP, not the old turn-based SP economy. spend_point()/respec() drive the talent trees; a monster (class_id == "") just skips them. Also carries hair_id/body_type_id, the two remaining appearance values fixed per CharacterSelectScreen preset (empty for monsters, defaulted for anything built without going through it; eye_id/face_id were dropped in Phase 22 once CharacterVisual merged face/eyes into one `body` render layer). apply_status()/has_status()/status_magnitude()/remove_status()/cleanse()/is_controlled()/tick_statuses() are the status-effect engine -- per-source independent tracking, refresh vs. intensity stacking, DoT/Regeneration/Replenishment ticks, folded into _stat_bonus()/take_damage() where an effect moves a stat or absorbs/breaks on a hit. has_shield()/can_parry()/passive_dodge_chance()/passive_block_chance()/passive_parry_chance()/knockback_resistance()/is_invincible()/is_hitstunned()/is_staggered()/add_stagger() are the active-defense/knockback/stagger system (DESIGN.md's Active defense and Knockback/stagger sections); tier() reports a monster's Enemy-tier bracket, which also gates boss/mini-boss hard-CC immunity in apply_status(). None of this -- cooldowns included -- persists through save/load (combat-only).
scripts/core/combat_math.gd    Pure damage/heal resolution (CombatMath.resolve_damage()/resolve_heal()/resolve_dot_tick()), shared by every CombatBody2D -- DESIGN.md's raw_damage*passive_DR/crit/min-1-damage formula, folding in Vulnerability/Exposed/Blind/Mortal Wound/stagger's +20% where the target/attacker has them active, plus DESIGN.md's "suggested incoming-hit resolution order" (immunity/invincibility, then dodge, then shield block or parry, then mitigation) and a knockback/hitstun roll on a landed physical hit.
scripts/world/combat_body_2d.gd Shared CharacterBody2D base for party members and enemies: gravity, cooldown/status-effect ticking, melee hitbox attacks (gated by Stun/Sleep/Silence/Disarm/hitstun/stagger), placeholder _draw() visuals (colored rect sized to the instance's own `body_size` + HP bar + name). A downed (0 HP) body stops acting entirely but still falls under gravity -- checked first, before Stun/Sleep zero movement outright, Root still allows attacks but zeroes movement, and hitstun/stagger instead let a knockback impulse coast to a stop (_apply_pending_knockback() turns Combatant's resisted-or-not knockback roll into an actual velocity impulse, since Combatant itself has no position). Also owns `active_party_state` (the one shared PartyState, set by GameWorld) and fires its combat-engagement hooks: any attack attempt (_perform_attack()) and any party member actually taking a hit (receive_hit()) -- see DESIGN.md's Combat engagement and AI; an enemy taking a hit instead credits threat to the attacker's body on its own Enemy2D.
scripts/world/character_select_screen.gd CharacterSelectScreen: the one-time "new game" hero picker (Phase 21 -- replaces free-form character creation). Exactly two static presets, each with a fixed name and fixed appearance; the only real choices are which preset to play as and which of the 5 classes to start as. Built entirely in code, same pattern as TalentScreen. Confirming emits a Combatant that GameWorld hands straight to _start_game(); has no purpose once a save exists, since the fixed companion skips it too.
scripts/world/party_member_2d.gd One toggleable party-member body: `controlled` picks between reading player input (movement/jump/mashable basic attack/1-4 skill slots) and autonomous AI governed by one of DESIGN.md's five companion commands (`command`, set via `set_command()`): Engage/Hold Position both degrade to this member's own nearest-enemy default (no target-selection UI exists to pick a specific one), Assist copies the controlled player's own target, Defend prioritizes healing the player over fighting (if a heal skill is known) and keeps a tighter leash, Recall just follows -- plus the pre-existing teleport-if-too-far-behind. Only AI-controlled members take reduced AoE damage (temporary balancing crutch) and revive in place instead of dying. GameWorld toggles `controlled` to swap which member you're piloting. Exactly two of these ever exist (DESIGN.md's Cast).
scripts/world/enemy_2d.gd      Chase-and-attack monster AI, now threat-based (DESIGN.md's Combat engagement and AI): picks a target by accumulated threat (15%-margin switch threshold), falling back to nearest-in-range before any threat exists; leashed to its own spawn point -- wandering too far abandons the chase, clears threat, and heals to full ("return to territory"). Awards XP and rolls/drops loot (GameDB.roll_loot()) on death.
scripts/world/item_pickup_2d.gd A dropped item lying in the world; any party member who walks into it, or the follower pet drifting over it (`collect_for()`), equips it immediately.
scripts/world/loot_pet_2d.gd   LootPet2D: the non-combat MapleStory-style follower pet -- hovers near whichever party member is controlled and auto-collects any ItemPickup2D it drifts over, no walking over loot yourself required. DESIGN.md's Follower section; replaces the old guest-party-slot concept.
scripts/world/respec_zone_2d.gd A placeholder "town": a marked safe zone TalentScreen checks before allowing a full class respec (DESIGN.md's "respec only at select locations"). No real settlement content yet, just one zone near the Zone One spawn.
scripts/world/sanctuary_zone_2d.gd A placeholder "sanctuary room... before boss fights" (DESIGN.md's Death, Saves, and Resurrection) -- no boss fight exists yet, so this sits before Zone Two's regular fights instead. Tops off every living party member's HP/MP and autosaves whenever the controlled member steps inside; never revives a downed member.
scripts/world/platform.gd      Placeholder colored-rect StaticBody2D.
scripts/world/death_zone.gd    Falling in is a guaranteed KO for the controlled party member (zeroes HP, then the same `_on_death()`/down-state path as a combat death); an AI-controlled one that falls in teleports to the player instead.
scripts/world/zone_transition_2d.gd A diegetic "walk off the edge of the map" trigger (DESIGN.md's "no portals"): teleports the controlled party member to `destination` and disables itself briefly afterward, so landing next to an AI-controlled member's own catch-up teleport can't immediately bounce the player back. Emits `crossed` afterward so GameWorld can autosave (DESIGN.md's "autosave on every zone transition").
scripts/world/game_world.gd    res://scenes/game.tscn's script: on a fresh game (no save yet) shows CharacterCreationScreen first and only builds the world once it confirms; otherwise loads straight from the save. Builds two small test zones in code (Zone One's two platforms with a jumpable gap/death zone/RespecZone2D, Zone Two's single platform reachable only via a ZoneTransition2D/SanctuaryZone2D), the fixed two-person party (one PartyMember2D per member, one of them `controlled`, each sized from its own Combatant.body_type_id), the follower pet, and a handful of enemies; owns the character-swap action (cycles `controlled`, moves the camera, re-points the talent screen, via the same `_make_controlled()` helper the death handoff below uses), now locked by PartyState.is_in_combat() (DESIGN.md's engagement rule) and refusing to swap onto a downed member, and ticks the engagement timer every frame. Binds each of the five companion commands to its own input action (keys 6-0) and applies it to every party member. Listens for every PartyMember2D's `died` signal: hands control to the survivor if the controlled one went down, or reloads the last save if both did (DESIGN.md's Death, Saves, and Resurrection) -- autosaving on every zone-transition crossing and once at session start so a save always exists to reload.
scripts/world/talent_screen.gd  In-game screen (toggle with T) for spending the controlled character's talent points: per-tier point totals, archetype/specialization branch choices, node spend buttons gated by threshold/rank/level, and a respec control gated to standing in one of `town_zones`. Pauses the game while open.
scripts/core/party_state.gd    PartyState: `members`, the permanent, saved, fixed-at-two roster (your character + the one companion). Also holds the shared, unsaved DESIGN.md combat-engagement state (on_engagement_trigger()/on_hit_taken()/is_in_combat()/tick_combat_state()/set_boss_locked()) -- "both party members share one combat state", 5s after the last taken hit by default, locked indefinitely once a boss fight sets the flag (nothing does yet) -- and DESIGN.md's Death, Saves, and Resurrection table: use_resurrection_item()/use_standard_resurrection_spell()/use_battle_resurrection() enforce the locked class/in-combat/once-per-encounter rules (the Battle Resurrection charge recharges off the same engagement timer), calling Combatant.revive() on success. No item or skill references any of the three yet.
scripts/core/save_system.gd    SaveSystem: writes/reads PartyState.members as JSON to user://save.json.
scripts/core/updater.gd        Updater: checks GitHub Releases for a newer build, can download + install it on Windows. Unchanged by the redesign.
scripts/ui/debug_browser.gd    res://scenes/main.tscn -- a dev-tool data browser (Classes/Progression/Updater tabs). Not auto-launched.
data/version.json         This build's version, e.g. "0.1.0". Read by Updater.current_version(); must match the git tag on release (see "Building & releasing").
installer/guildbound.iss  Inno Setup script for Guildbound-Setup.exe, compiled on a windows-latest CI runner -- see "Building & releasing".
tests/run_tests.gd        Headless tests covering all of the above.
DESIGN.md                 Design doc: pitch, world/traversal, combat, companions, classes & progression (4-tier talent trees), factions, open questions.
DEPRECATED-JRPG-DESIGN.md The turn-based JRPG design that came before this. Superseded; kept for reference only.
DEPRECATED-IDLE-DESIGN.md The original idle/auto-battler design, superseded before that. Kept for reference only.
```

## Running the tests
```bash
godot --headless --path . --import   # once, after a fresh clone
godot --headless --path . --script res://tests/run_tests.gd
```

## Running it
Press Play in the editor (or `godot --path .` from the command line) opens
the real game, `scenes/game.tscn` (that's `project.godot`'s
`run/main_scene`). On a fresh game (no `user://save.json` yet) this opens
straight into `CharacterSelectScreen` -- pick one of two static presets
(fixed name and appearance) and a starting class, then "Begin" builds the
world from those choices.
With an existing save, it loads straight in. Move with A/D or the Left/Right
arrows, Space to jump, J
to attack, 1-4 to cast talent-granted skills in the stable order
`Combatant.learned_skills()` returns them (empty slots just do nothing), T
to open/close the talent-spending screen (pauses the game while open; full
respec only works while standing in the one marked town/safe zone -- see
below), C to swap which of your two party members you're directly
controlling (refused while a living enemy is close enough to count as "in
combat"), F5 to save, F9 to reload from the last save. The debug browser isn't
auto-launched: open
`godot --headless --path . scenes/main.tscn` (or load it directly in the
editor) to get the Classes/Progression/Updater data tables instead.

## Current playable slice

Two small hardcoded test zones: Zone One (two platforms with a jumpable
gap and a death zone beneath it, a Goblin and a Goblin Brute to fight, and
a marked safe zone over the spawn platform standing in for "town") and
Zone Two (a single platform further out, reached only by walking off Zone
One's right edge, with a couple of Forest Wolves to fight) -- you directly
control whichever preset you picked (name/appearance fixed, class chosen
via `CharacterSelectScreen` on a fresh game), a fixed level-1
Cleric companion follows and fights on its own; these two are the whole
party, permanently (DESIGN.md's Cast -- no recruiting, no third slot).
Real-time movement/jumping, a mashable melee basic attack
with a short hitbox window, gravity and `move_and_slide()` physics, camera
follow, and the AI party member's full priority chain (teleport back if
it falls too far behind, fight the nearest enemy in range, catch up on
foot inside the leash distance, otherwise idle) are all wired up and
running, not just covered by headless tests. Falling into the death zone
respawns the controlled party member at the start; an AI-controlled one
that falls in teleports to the player instead of dying.

Hero selection (`CharacterSelectScreen`, Phase 21) runs once, before the
world is built, whenever there's no save yet: pick one of exactly two
static presets -- Kael (male) or Lyra (female), each with a fixed name
and two fixed, purely-cosmetic appearance values (hair and body type) --
then a starting class. Of those two, only body type has a visible effect
right now -- it resizes the placeholder rect via `GameDB.body_type_def()`'s
`size`, so a preset with an Athletic body is visibly different from a
Slim one even with no real art; hair is just stored on the `Combatant`
(`hair_id`) and saved, waiting on real art. There is no longer a
free-form name field or any appearance customization -- see DESIGN.md's
Phase 21 note for why. There's also no separate eye/face choice at all
anymore (Phase 22): `CharacterVisual` merges face and eyes into one
`body` render layer, since nothing ever varied them independently once
appearance was fixed per preset. The fixed companion skips selection
entirely and gets a hardcoded class/appearance instead (DESIGN.md's
Cast).

A non-combat follower pet (`LootPet2D`, drawn as a small orange circle)
hovers just above whichever character you're piloting and automatically
collects any dropped gear that drifts into its pickup radius -- no
walking over loot yourself required, MapleStory-pickup-pet style.

Press C to swap which of the two party members you're directly
controlling: the swap moves the camera and the talent screen over to the
newly-controlled member and recolors both bodies (blue for controlled,
green for AI), and is refused outright while a living enemy is within
range of the currently-controlled member -- DESIGN.md's "swap freely
outside combat, locked once a fight starts".

Both characters' class/talent builds are fully customizable via the
talent screen (T), including a full respec into a different base
class -- but the respec control is only enabled while the controlled
character is standing inside the one marked `RespecZone2D` over Zone
One's spawn platform ("town"); outside it the control greys out with an
explanatory label. Spending ordinary talent points as you level up is
unrestricted everywhere.

Walking off the right edge of Zone One's raised platform teleports you
into Zone Two, and walking off Zone Two's left edge teleports you back --
DESIGN.md's "no portals, zones connect at their edges", via
`ZoneTransition2D`. No scene change or loading screen: it's one
continuous world with a big unreachable gap between the two zones'
platforms, only crossed through the transition triggers.

The party (your created character + the fixed Cleric companion) persists
for real: F5 writes their level/XP/class/talents/respec/appearance state to
`user://save.json`, F9 reloads the level fresh from that file -- confirmed
across a full process restart, not just a scene reload. An existing save
skips character creation entirely and loads straight into the world.

Killing a Goblin or a Goblin Brute has a chance to drop a piece of gear
(a flat `ItemPickup2D` lying where it died); walking into it, or the
follower pet drifting over it on your behalf, equips it immediately onto
whichever character it's collected for, adding its stat bonuses via
`Combatant.stat()` -- equipped gear round-trips through save/load along
with everything else.

What this is deliberately **not** yet:
* **Only two tiny test zones, no real world** -- real edge-of-map zone
  transitions exist (see above) but there's no cave-entrance-style
  featured transition yet, and nothing like actual MapleStory-style map
  content/pacing. See DESIGN.md's "The World & Traversal".
* **No real story** -- character creation covers name/class/appearance for
  your own character (see below), but the companion's actual
  identity/story (who they are, their arc) is still just DESIGN.md, same
  as the joinable Hunter's Guild factions.
* **The "town" is one placeholder marked zone, not real settlement
  content** -- `RespecZone2D` just gates the respec control; there's no
  actual town to walk around, no NPCs, nothing else to do there yet.
* **Talent-granted skills are castable, but with no real distinct effects
  per kind yet** -- the 1-4 keys cast whatever's learned, in
  `learned_skills()`'s stable tier order, sharing the basic attack's
  hitbox-overlap resolution (sized to each skill's own `range`) rather
  than real projectiles/AoE/animations; `heal`-kind skills heal the same
  team and `buff`-kind skills spend cost/cooldown with no mechanical
  effect yet (undesigned -- see DESIGN.md's Open Questions).
* **Gear/equipment is minimal but uses the real 14-slot system** --
  `GameDB.EQUIP_SLOTS` is DESIGN.md's head/shoulders/chest/gloves/legs/
  boots/back/belt/main_hand/off_hand/neck/ring_1/ring_2/specialty, and
  `data/items.json` only has a handful of items so far (tagged with one
  of the 13 `ITEM_SLOT_TYPES`, "ring" resolving to whichever ring slot is
  free). Goblins and slimes can drop one on death (`GameDB.roll_loot()`),
  and any party member who walks into the dropped `ItemPickup2D` equips
  it immediately into its slot. No inventory, no unequip-to-ground, no UI
  to browse/compare gear. Any class can equip any weapon/armor type by
  design (DESIGN.md's Equipment & Appearance) -- a Mage wearing plate gear
  meant for a Warrior is intentional, not a bug. Basic-attack cadence now
  comes from the equipped weapon's `data/weapons.json` category (falling
  back to the class's flat cooldown when nothing's equipped), attack
  speed is a real stat, two-handed weapons occupy both hands, and Rogue's
  Duelist/Mercenary paths can dual wield (alternating main/off-hand
  swings, off-hand at 75% power) -- see `Combatant.attack_interval()`/
  `is_dual_wielding()`. `equip(item_id, slot)`'s optional second argument
  is how a one-handed weapon goes into `off_hand` instead of its default
  `main_hand`; `ItemPickup2D` doesn't use it yet (no gear UI to offer the
  choice), so field pickups never auto-equip a second weapon.
* **Placeholder everything visually** -- flat colored rects for every
  body, no sprites or animation. Real art is being produced outside this
  codebase (ChatGPT-generated); see DESIGN.md's "Presentation & Art".
* **Save/load only covers the permanent party's stats/talents** -- not
  world state, position, or which enemies are still alive; reloading
  always rebuilds the same hardcoded test level from scratch.

## Building & releasing
`export_presets.cfg` defines a **Windows Desktop** export (the only
platform targeted right now); exporting needs the matching Godot 4.5
export templates installed locally (`godot --export-release
"Windows Desktop" build/windows/Guildbound.exe`), which is why this isn't
exercised by the test workflow and only happens in CI/when actually
releasing. None of this changed in the redesign.

**To ship a release:**
1. Bump the version in `data/version.json` and push it to `master`.
2. `.github/workflows/autotag.yml` fires on that push, and if `vX.Y.Z`
   (matching the file) doesn't exist yet, creates and pushes it itself --
   using the `AUTOTAG_PAT` repo secret (a fine-grained PAT with Contents
   read/write), not the default `GITHUB_TOKEN`, since pushes from the
   default token can't trigger other workflows and Claude's own GitHub
   App here isn't allowed to push a ref that triggers Actions at all.
3. `.github/workflows/release.yml` picks that tag up, as two jobs:
   - `release` (Linux): runs the tests, exports the Windows build, zips it
     as `Guildbound-windows.zip`, uploads it as a build artifact, and
     publishes a new GitHub Release for the tag with that zip attached.
     If the tag and `data/version.json` don't match, it fails before
     wasting an export.
   - `installer` (Windows, runs after `release`): downloads that same
     build artifact and compiles `installer/guildbound.iss` with Inno
     Setup (preinstalled on GitHub's `windows-latest` runners) into
     `Guildbound-Setup.exe` — Program Files install, Start Menu +
     optional desktop shortcut, a real uninstaller — then uploads it to
     the same release. **This job has never actually run** (it needs a
     real Windows runner, which this dev container isn't); verify the
     first real tag push before assuming it works.
4. `.github/workflows/tests.yml` separately runs the headless suite on
   every push/PR, tag or not.

The installer and the auto-update zip serve different purposes and are
named so `Updater.gd`'s "windows" substring match can't confuse them:
`Guildbound-windows.zip` is what the in-game updater downloads and
self-installs over an existing copy; `Guildbound-Setup.exe` (no "windows"
in the name) is for a person's first install, from the Releases page.

**In-game updates** (`scripts/core/updater.gd`, surfaced in the debug
browser's Updater tab): on request, it hits
`api.github.com/repos/728irs/guildbound/releases/latest`, compares its
`tag_name` against `data/version.json`, and if newer, can download the
`Guildbound-windows.zip` asset and install over itself (writes a `.bat`
that waits for the game to exit, `Expand-Archive`s the zip over the
install directory, relaunches, and deletes itself). The version-compare and
GitHub-response-parsing logic is headlessly tested; **the actual download
and Windows self-install has not been run for real** — this container has
no Windows to verify it on. Try it for real before trusting it in a release.

## Not built yet
Everything under DESIGN.md's "Open Questions" (how hair/eyes/face/body
type actually render once real art exists, who the companion actually
is/their story, a real skill-picking UI for the 4 number-key slots,
companion tactic customization UI, real world content/pacing beyond two
tiny test zones), plus: real per-kind skill effects (heal/buff skills exist in data but
have no real mechanical effect yet, ranged/magic skills reuse the same
melee-style hitbox instead of projectiles), Taunt forcing enemy targeting
and Fear forcing movement (no skill grants either status yet), the
passive/aggressive/protective/territorial enemy-behavior-type distinction
(every enemy is unconditionally aggressive), a real town (one
placeholder marked zone gates respec; no actual settlement content), a
real inventory/gear UI (gear auto-equips on pickup with no way to browse,
compare, or unequip to the ground, and nothing stops a Mage wearing
Warrior gear), real zones/dungeons with actual content/pacing beyond two
tiny test zones, world-state save/load (position, which zone you're in,
which enemies are alive and what loot is lying around, etc. -- only the
party's stats/talents/equipped gear persist),
and offline-progress or idle systems of any kind (deliberately -- see
`DEPRECATED-IDLE-DESIGN.md`), a verified-on-real-Windows auto-update
install step, and a verified-to-actually-run `installer` CI job (see
"Building & releasing" for both).
