# Guildbound (working title)

**This is a full redesign -- again.** Guildbound started as an idle/
auto-battler, then pivoted to a turn-based, menu-driven JRPG (see
`DEPRECATED-IDLE-DESIGN.md` and `DEPRECATED-JRPG-DESIGN.md`). Both are
retired. This document describes the current scope: a real-time,
MapleStory-style 2D side-scrolling platformer with a two-person party --
your own created character plus one fixed companion, one of the two
directly controlled at a time, the other fighting alongside on their own.
An earlier draft of this pivot had a five-person ensemble cast plus
temporary "guest" party slots; that's been dropped entirely in favor of a
narrower, simpler scope (see The Cast).

Built in **Godot 4.5** (GDScript), same as before -- nothing about the
engine choice changed, and 2D platforming is one of Godot's core
strengths, arguably a better fit for this than the previous menu-driven
builds were.

**2026-12-04 consolidation.** This document now incorporates
`Guild Bound — Game Design & Godot Implementation Specification v1.0`, a
detailed baseline the project owner handed off for the combat/class/
equipment side of this same real-time pivot -- it doesn't change
direction, it fills in nearly everything that section used to say "not
designed yet." Where that spec marks a rule **approved**, this document
treats it as locked; where it marks a number **proposed/initial/TBD**,
this document keeps that framing rather than pretending it's final. See
each section below, and especially Open Questions, for what's still
genuinely undecided. **Implementation is in progress, phase by phase**
(see Open Questions' "Needs reconciliation with current code" for what's
done and what's left) -- by the end of that v1.0 spec's 8-phase rework,
combat/classes/equipment/status effects/death-and-resurrection all
matched the doc in code.

**2026-12-04 Progression & Balance Handoff V1.1.** A second, incremental
handoff followed the same day, covering what v1.0 had deliberately left
for later: progression terminology, the XP/leveling curve, natural stat
growth, equipment rarity/enhancement/numerical budgets, crafting and
capital services, and enemy TTK/defense targets. It explicitly
supersedes any conflicting *older* decision but otherwise leaves the
existing combat foundation and class roster in force, and it is
explicit that its own numbers are *initial tuning targets, not tested
balance*. Two parts of it are deliberately **not** carried into this
document: a further armor/accessory/off-hand numbers proposal (recorded
as pending review, not approved) and detailed survival-arena design
(approved as a concept, then explicitly deferred) -- see Equipment
Economy, Rarity, and Crafting for exactly where those are called out.
Implementation of this second handoff is likewise phase by phase; see
"Needs reconciliation with current code" for status.

**2026-12-04 Rendering, Camera & Sprite Standards.** A third handoff the
same day, scoped narrowly to the art-production pipeline rather than
gameplay: native resolution/viewport/camera settings, visible equipment
layers, and the exact sprite canvas/frame/foot-anchor numbers the art
generator (ChatGPT) needs to produce compatible character art. Per the
handoff's own framing, these are **initial testing standards, pending
approval of the actual visual results** -- not locked numbers. It changes
no approved combat/class/equipment mechanic and does not retroactively
resize or re-zoom anything already in `scenes/game.tscn` /
`game_world.gd`; see Rendering, Camera & Sprite Standards for the new
project settings, the standalone calibration scene that tests them, and
the conflicts found against existing code (left as-is, flagged for a
later decision).

## Pitch

A large, explorable 2D side-scrolling world in the MapleStory mold --
maps full of monsters to fight and things to find, strung together
without portals. You create your own character and set out alongside one
companion -- a specific, already-written person the story is actually
about; you're along for the ride as much as they are. You directly
control one of the two at a time (swappable outside combat) while the
other fights alongside you on their own, well-behaved but not
micromanaged unless you want to. Classes run deep -- fifteen distinct job
paths across five starting classes -- and full respec (at select safe
locations, not everywhere) means no choice is ever really permanent.

## The World & Traversal

- **No portals.** Zones connect at their edges -- walk off the side of a
  map, you're in the next one. "Featured" transitions (a cave mouth, a
  door) drop you into an interior map and can have multiple entrances/
  exits scattered across the outdoor area, so a cave might be reachable
  from more than one place above ground. Diegetic transitions, not
  glowing pads.
- **Death zones exist** (pits, hazards) and **the player character can
  die to one** -- falling isn't just an inconvenience. Companions are
  exempt (see Companions).
- World structure beyond "MapleStory-style maps, no portals" -- how many
  zones, how they're paced, what a map actually looks like -- isn't
  designed yet. See Open Questions.

## The Cast

- **Exactly two playable characters, permanently: your own, and one fixed
  companion.** You create your own character; the companion is a
  specific, already-written person who the story is actually about, not
  someone you design. You're helping them along, even though mechanically
  you can pilot either one. No recruit pool, no third slot, ever.
- **Your own character is now one of two fixed presets, not a free-form
  creation.** Picked via `CharacterSelectScreen` (Phase 21, replacing the
  old `CharacterCreationScreen`): Kael (male) or Lyra (female), each with
  a preset name and fixed appearance -- no name field, no hair/eyes/face/
  body-type picks. You still freely choose a starting class for whichever
  preset you pick. The companion still has no selection step at all --
  they're just someone that's already in the game, with their own fixed
  name/identity, unaffected by this change.
- **Both characters get full class/build customization.** Class choice,
  the talent/promotion system, equipment, and full respec all apply
  equally to your own character and the companion -- their build is
  yours to decide and freely re-decide, same as your own. It's only the
  companion's *identity* (name, who they are) that's fixed, not their
  build.
- **No guest party slots.** An earlier draft had story encounters
  temporarily add a third, NPC-controlled party member for that encounter
  only. Dropped entirely -- two is the whole party, permanently, for the
  whole game. See Follower below for the one other thing that tags along.

## Follower

A single cosmetic/utility pet, MapleStory-pickup-pet style: it hovers
near whichever character you're piloting and automatically collects
dropped loot for you, no walking over it yourself required. It never
fights, never takes a party slot, and isn't a build choice -- just a
convenience (and, later, possibly a cosmetic one to unlock/choose
between). This is the replacement for the old guest-party-slot concept,
not a combat participant in any sense.

## Classes & Progression

**Approved.** Five starting classes, each branching into three named
specialization paths -- **fifteen paths total**, each with its own
ascended specialization at level 40 and level 70, for **45 ascended
specializations plus the 5 base classes: 50 named specializations/talent
trees overall.** The player-facing umbrella term for what earlier drafts
of this document called a "job" is **Specialization** as of the
2026-12-04 Progression & Balance Handoff V1.1 -- a pure rename, not a
mechanical change; it doesn't touch any stored save ID or internal field
name (`archetype_id` etc. stay as they are). Specialization names below
are locked; the individual skills and talents that actually fill each
tier are not designed yet.

| Base | Archetype (Lv 10) | Specialization (Lv 40) | Mastery (Lv 70) | Role / identity |
|---|---|---|---|---|
| Warrior | Fighter | Weaponmaster | Battlemaster | Two-handed physical DPS |
| Warrior | Knight | Shield Master | Sentinel | Dedicated tank, shield defense, companion protection |
| Warrior | Paladin | Templar | Crusader | Holy damage/tanking, limited self-sustain; not a dedicated healer |
| Hunter | Archer | Marksman | Sharpshooter | Precision ranged DPS, boss damage |
| Hunter | Beast Tamer | Beastmaster | Wildlord | Animal companion/pet combat |
| Hunter | Trapper | Ambusher | Predator | Traps, AoE and control |
| Rogue | Ninja | Assassin | Shadowblade | Close quarters and throwing weapons, burst, poison, mobility; no dual wield |
| Rogue | Duelist | Fencer | Blade Dancer | Sustained precision melee, evasion, parrying, dual wield |
| Rogue | Mercenary | Outlaw | Havoc | AoE, explosives, disruption, dual wield |
| Mage | Pyromancer | Infernomancer | Flame Sovereign | Fire AoE and burning |
| Mage | Arcanist | Spellweaver | Archmage | Arcane burst |
| Mage | Cryomancer | Winter Lord | Frost Sovereign | Ice damage and control |
| Cleric | Priest | Bishop | Saint | Dedicated healing |
| Cleric | Oracle | Dawnbringer | Hierophant | Hybrid healing and damage |
| Cleric | Exorcist | Inquisitor | Divine Arbiter | Holy DPS, minimal healing |

- **No separate Barbarian, dark-magic branch, or former-protagonist-
  exclusive specializations in this reboot.** Those existed in earlier
  (now deprecated) designs; this table is the complete starting roster.
- **Preferred weapons in the "Role / identity" column describe flavor,
  not equipment restriction** -- see Equipment & Appearance's "any class
  can equip anything" rule below. A Cleric in plate with a polearm is
  legal, just off-theme.
- **Base class spans levels 1-9**; the level-10 pick is your first real
  fork and, per path, you stay on it (promotions at 40 and 70 deepen the
  same path rather than branching again) -- there is no further fork
  *within* a path in this spec, unlike the earlier draft's
  "specialization is a further split within archetype" framing. See
  "Needs reconciliation with current code" in Open Questions.
- **Level cap is 100, locked.** Ability Points (**renamed from "Talent
  Points" 2026-12-12** -- pure terminology change, same mechanic, no
  stored-field rename required beyond the UI label): 1 per level
  including level 1, split 10 base (levels 1-10) / 30 first promotion
  (11-40) / 30 second promotion (41-70) / 30 final promotion (71-100),
  100 total per character -- **approved and locked** by the V1.1
  handoff, matching what the code already runs on
  (`data/progression.json`); this is no longer a placeholder
  re-confirmed by coincidence, it's the real design. Points earned
  during a stage belong only to that stage's tier; unspent points remain
  in their original tier rather than bleeding into the next one. Exact
  milestone point *timing* beyond the stage boundaries was proposed, not
  separately confirmed, so keep it data-driven rather than hardcoding
  per-level point counts. Each base tier teaches fundamentals; the first
  promotion establishes identity; the second builds synergies; the
  final (71-100) tier must deliver exceptionally powerful, meaningful
  rewards across that whole long stretch -- an immediate signature
  ability right at level 70 was proposed but is not itself locked.
- **Ability design model (2026-12-12, approved): flat MapleStory-style
  AP spending, not branching talent trees.** Each of the 50 named
  specializations is still its own progression path, but it is **not**
  50 separate skill trees designed from scratch -- per path, a small,
  fixed roster of ability *slots* (a signature ability plus a handful of
  core abilities) carries forward and **evolves** at each promotion
  instead of piling on new, unrelated skills tier over tier. Example
  (Warrior -> Knight -> Shield Master -> Sentinel): the base signature
  "Heroic Strike" becomes "Shield Slam" at Shield Master and "Aegis
  Slam" at Sentinel -- same slot, same core identity (still your bread-
  and-butter damage button), reskinned/upgraded in place rather than
  sitting alongside three separate never-retired abilities. This is the
  explicit fix for talent-tree bloat/design workload, not just a UI
  simplification.
  - **Spending UI is a flat menu, not a tree diagram.** One screen lists
    every ability and passive the character currently has unlocked, each
    with a `+` to drop an Ability Point in -- no branch lines, no
    node-gating visuals to build. ("Talent tree" as a *player-facing
    shape* is retired; the term may still appear informally for the
    overall per-path progression, but it does not imply a branching
    graph UI.)
  - **Passive stat sinks exist alongside active-ability upgrades** --
    e.g. an Assassin passive that drops points in for incremental crit
    chance. Both active-ability ranks and these flat passive lines draw
    from the same per-tier AP pool.
  - **Per-rank effects are mostly, not purely, "+damage."** Damage-up is
    the one consistent baseline every ability-rank point gives; beyond
    that, individual ranks can also add or change other effects (added
    status application, reduced cooldown, extra hits, utility, etc.) --
    the exact per-ability, per-rank effect lists are deliberately not
    designed yet ("we'll flesh the abilities out" -- open work, not a
    system decision).
  - **Whether a later tier's evolved ability requires maxing the
    previous tier's ranks first, or whether invested points/ranks simply
    carry forward into the new form, is explicitly still open** -- the
    user flagged this as unresolved ("we'll figure out... other
    aspects"), so don't hardcode a max-rank gate assumption either way.
  - This supersedes the "none of the actual abilities are designed"
    framing below only as to *shape* (flat AP + evolving slots, not
    branching trees) -- the actual per-specialization ability kits
    (names beyond the one Warrior/Shield Master/Sentinel example above,
    numeric effects, passive lines) remain undesigned content work. Code
    impact not yet assessed: `TalentScreen`, `data/classes.json`'s tree
    shape, and anywhere else "talent"/"talent tree" appears will need a
    terminology and data-shape pass to match (see "Needs reconciliation
    with current code").
- **Full respec, reaching all the way back to the base class itself.** A
  level-60 Fighter can become a level-60 Pyromancer, same gear, full
  rebuild across every tier for the new path. **The gold switching fee
  formula is now approved and locked** (replacing the old
  `respec_gold_per_point_per_level` placeholder): for integer character
  level `L`,
  ```
  raw = 100 + 100*max(0,min(L,40)-10)
            + 1000*max(0,min(L,70)-40)
            + 10000*max(0,L-70)
  fee = min(100000, raw)
  ```
  e.g. level 1-10 = 100 gold, level 40 = 3,100, level 70 = 33,100, level
  76 = 93,100, level 77-100 = the 100,000 cap. Normal ascension (hitting
  40/70 along your current path) stays free -- this fee is specifically
  for *changing* path/rebuilding, not advancing it. The same fee also
  gates a full talent-point reset and activating a different saved
  loadout (see below); it does not increase for repeated use. Gold
  income itself is a separate, still-open economy question (see
  Equipment Economy, Rarity, and Crafting) -- the fee existing doesn't
  mean a way to earn that gold has been designed yet.
- **Respec, talent resets, and loadout activation only work at select
  safe locations ("towns"), specifically at a dedicated NPC** (proposed
  name: Specialization Advisor, near the capital's Bazaar) **while
  outside combat/bosses, never mid-fight.** Spending ordinary talent
  points as you level up is unrestricted and works anywhere; it's
  specifically the full rebuild/reset/loadout-switch that's gated this
  way. A full real-time mid-combat class-swap was considered and
  explicitly dropped -- too much added complexity for what it bought.
- **15 named, saved talent loadouts per character (30 for the party).**
  Each stores a full build (path choice plus every tier's point
  allocation) under a player-chosen name; search is case-insensitive.
  View/save/rename/duplicate/overwrite/delete are all free and available
  anywhere -- it's specifically *activating* a different loadout (making
  it the live build) that costs the switching fee above and requires the
  NPC. No cooldown reset, resource refill, or item duplication happens
  through switching loadouts; a switch must still validate point budgets
  and prerequisites like any other respec. Whether base-class permanence
  and equipment/hotbar/AI-tactic linking carry per-loadout, and whether
  loadouts can be manually reordered, remain open.
- **Precise pet/Beast-Tamer mechanics remain open/TBD.**

## Equipment & Appearance

**Approved shape, several specifics still open.**

### Slots

| Slot | Count |
|---|---:|
| Head | 1 |
| Shoulders | 1 |
| Chest | 1 |
| Gloves | 1 |
| Legs | 1 |
| Boots | 1 |
| Back/cape | 1 |
| Belt | 1 |
| Main hand | 1 |
| Off-hand | 1 |
| Neck | 1 |
| Rings | 2 |
| Specialty | up to 1 |

13 standard slots plus up to one specialty slot = 14 potential slots per
character, 28 across the pair. No earrings; no additional accessory slots
currently planned. This is a major expansion over the current
placeholder gear system (`weapon`/`armor`/`accessory`, three slots) --
see Open Questions' reconciliation note.

**2026-12-11: no slot is visible on the sprite anymore** (this table used
to have a "Visible on sprite" column, all "Yes" except Neck/Rings/
Specialty) -- equipping something in any slot still changes stats
exactly as everything below describes, it just never changes how the
character looks. See Skins & Visual Identity for what *does* control
appearance now, and for why the modular-layer rendering approach this
table originally assumed was dropped.

**Specialty slots** (exact branch coverage still to confirm): Warrior --
relic; Hunter -- ammunition; Rogue -- ammunition; Cleric/Priest -- sacred
relic; Mage -- arcane focus (proposed, not locked). Ammunition is a
reusable *equipped item*, never a consumable stack -- no reloading
inventory, no replenishment requirement. Ammo type should match the
weapon (arrows, bolts, bullets, stars, kunai, knives); exact validation
for cross-class ranged users is still open, since primary-weapon access
is universal but ammo slots were assigned only to Hunter/Rogue.

### Restrictions

- **Any class can equip any primary weapon type and any armor type.** No
  weapon/armor proficiency restrictions or hidden penalties.
- **Mix armor pieces freely.** Stats and talents determine optimal
  builds, not slot-by-slot class gates.
- Abilities can require compatible equipment (e.g. Shield Bash requires a
  shield).
- **Two-handed weapons occupy both hands**; no two-handed dual wield.
  Separate off-hand *focus* items exist instead of treating a full
  two-handed staff as a second full-power weapon.
- **Dual wield is the one exception to universal access**: only eligible
  specializations can equip a second weapon. Eligible: Rogue
  Duelist/Fencer/Blade Dancer and Mercenary/Outlaw/Havoc. Not eligible:
  Rogue Ninja/Assassin/Shadowblade. Every other path's eligibility (and
  firearm dual-wield combinations) is not yet finalized.
- Fencer abilities may require a small off-hand (e.g. a dagger) without
  necessarily forbidding larger off-hands for everything else; Outlaw
  favors two normal one-handed weapons.

### Armor categories

| Type | Physical defense | Magical defense | Physical damage tendency | Magical damage tendency |
|---|---|---|---|---|
| Cloth/light | Low | High | Low | High |
| Medium | Moderate | Moderate | Moderate | Moderate |
| Heavy | High | Low | High | Low |

These are **tendencies, not hard stat limits** -- a Cleric can wear heavy
armor, it's just not the thematically "optimal" pick. Knockback
resistance is class-dependent, not armor-dependent (see Active Defense).

### Weapons and approved initial attack intervals

24 primary weapon categories (throwing weapons counted separately, guns
split pistol/rifle, scepter/cane kept separate). Time is seconds per
basic attack, before any attack-speed bonus -- see Combat's Basic Attacks
section for how bonuses apply.

| Weapon | Hands | Base interval (s) |
|---|---:|---:|
| Dagger | 1 | 0.50 |
| Claws | 1 | 0.50 |
| Fist weapons | 1 | 0.50 |
| Throwing stars | 1 | 0.55 |
| Kunai | 1 | 0.55 |
| Throwing knives | 1 | 0.55 |
| Rapier | 1 | 0.60 |
| Wand | 1 | 0.65 |
| One-handed sword | 1 | 0.75 |
| Quarterstaff | 2 | 0.75 |
| Pistol | 1 | 0.80 |
| Whip | 1 | 0.80 |
| Scepter | 1 | 0.80 |
| Magical cane | 1 | 0.80 |
| One-handed axe | 1 | 0.85 |
| Mace | 1 | 0.90 |
| Bow | 2 | 0.90 |
| Polearm | 2 | 1.00 |
| Mage staff | 2 | 1.00 |
| Two-handed sword | 2 | 1.10 |
| Crossbow | 2 | 1.10 |
| Rifle | 2 | 1.20 |
| Two-handed axe | 2 | 1.25 |
| Warhammer | 2 | 1.40 |

All approved attack speeds are in this table -- nothing else is locked
elsewhere. Scythes are cosmetic/stylized polearms for now (no separate
scythe mechanics yet); no chakrams. Quarterstaff is a physical weapon,
mage staff is magical, despite both being two-handed with the same base
interval. Off-hand options: shields, bucklers, spellbooks, sacred tomes,
magical orbs, focus canes, focus staffs, and compatible secondary
weapons -- off-hand focus items provide support stats rather than full
weapon damage. Exact item stats and combination validation are pending.

### Art integration

**Superseded 2026-12-11 -- see Skins & Visual Identity.** This
subsection originally called for rendering visible equipment as modular
layers aligned to shared body and animation frames (weapon basic-attack
animations belonging to the weapon *type* rather than the class, cape/
hair/helmet/shoulder/hand/weapon layer ordering being pose-dependent,
etc.) -- kept here only as a record of what was tried. It's abandoned:
equipment no longer renders on the character at all, in any slot.
Appearance is now driven entirely by Skins, independent of what's
equipped.

## Skins & Visual Identity

**2026-12-11, approved, replacing the modular equipment-layer rendering
approach above.** The project spent real effort on two different
attempts at rendering equipped gear on the character (a `CharacterVisual`
body/hair_front/hair_back/clothing_default + 10-equipment-layer sprite
compositor, then an isolated `Skeleton2D`/`Bone2D` rig POC as an
alternative to it) and hit the same wall both times: independently
art-generated layers don't cohere ("every time we do character creation
right now, it ends up looking like Frankenstein"), and the problem gets
*worse*, not better, the more independently-produced pieces a character
is assembled from at runtime. Combined with wanting a wide variety of
monsters/creatures that were never going to share a rig or an equipment
system anyway (see the skeletal POC's rejection note below this
section, preserved for the record), modular visual equipment is no
longer worth being the odd system out. **This section is about
appearance only** -- nothing here changes equipment's stat/rarity/
enhancement/crafting/slot rules one bit (see Equipment & Appearance and
Equipment Economy, Rarity, and Crafting, both still fully in force);
equipping gear simply stops being something the player ever sees on the
character.

**How it works:**

* Each of the two fixed characters (Kael/Lyra) has its own roster of
  **skins** -- a skin is one complete, fully flattened sprite set (every
  required animation state: idle/run/jump/attack/hurt/death/knockback),
  produced as a single art job rather than assembled from separately-
  generated body/hair/clothing/equipment layers. No layering, no shared
  foot-anchor compositing table to keep multiple independently-drawn
  pieces aligned -- one finished image per frame.
* Exactly one skin is **active** per character at a time, player-
  selectable from whichever skins that character has unlocked. Switching
  skins is purely cosmetic -- no stat change, no restriction on when you
  can do it (open question: exact UI/location, see Open Questions).
* **Unlock sources**: quest completion, achievements (not yet designed --
  "maybe in-game achievements or unlock situations", open-ended for
  now), and reaching a specialization-progression milestone (the level-
  10 archetype pick / level-40 specialization / level-70 mastery tiers --
  **not called "job promotions"**, that phrasing is MapleStory's own
  branding; this project's equivalent term is still TBD, "Specialization"
  already covers the mechanical side per Classes & Progression). Exact
  skin-to-milestone/quest/achievement mapping is content work, not
  designed yet -- don't invent specific unlocks ahead of that pass.
* A character always has at least one skin unlocked from the start (its
  default look) so there's never a state with nothing to render.
* **Art production note** (from the decision conversation, worth keeping
  since it'll shape the production process): image-gen tools are
  considered *better*, not worse, at frame-by-frame character animation
  than at keeping many independently-generated pieces visually
  consistent with each other -- the Frankenstein problem was a layering/
  consistency problem, not a frame-by-frame-animation problem. The
  production plan going forward is to keep a locked reference image (or
  small reference set) per skin and hand it back to the art tool on every
  subsequent frame/state request for that skin, rather than generating
  each frame independently -- the same fix discussed earlier in this
  project for the pre-skins Frankenstein problem, now simpler to apply
  since there's only one flattened image per frame to keep consistent,
  not four-to-fourteen.
* See `assets/characters/README.md` for the on-disk convention
  (`assets/characters/<gender>/skins/<skin_id>/<state>_<frame>.png`) and
  `CharacterVisual` for the renderer -- both already updated to this
  model; equipment layers and the old per-layer folder structure are
  gone.

**2026-12-11 addendum, standing height raised to 176px, superseding the
72px/64px row in Rendering, Camera & Sprite Standards below.** Testing
with real art (ChatGPT-generated, smooth-illustration style) showed 72px
throws away most of the source detail no matter how good the downscale
filter is -- a 72-pixel-tall image can only ever hold 72 pixels' worth of
information. Side-by-side bakes at 72/96/128/144px confirmed detail
recovery scales directly with target height, and at the real playable
camera zoom (`game_world.gd`'s `Camera2D.zoom = Vector2(1.3, 1.3)`, not
the table's 1x default) even 176px only costs ~135px on a 1080p screen,
~12.5% of vertical height -- cheap, given the party is just 2 characters
plus a fixed companion and pet, not a crowd scene. This is a pure
rendering/asset convention change: `CombatBody2D.DEFAULT_BODY_SIZE`
(28x44) and all real collision/physics are untouched and were already
decoupled from the sprite-height number (see `CharacterVisual`'s doc
comment). New canvas: **240x240** (was 96x96), foot anchor **(120,
220)** (was (48, 88)) -- horizontally centered, 20px up from the bottom
edge, same proportions as before just scaled up. `assets/characters/
README.md` has the full updated convention. Baking from higher-
resolution source art: Lanczos resize to the target content height, then
a mild sharpen pass (`UnsharpMask`, radius 0.8, percent 60, threshold 2)
to recover edge crispness the resize softens -- confirmed better than
either a stronger sharpen (introduces color-fringing halos) or color
quantization (destroys color fidelity the source art already has, e.g.
muddying gold trim; rejected after a direct test). Existing `kael_default`
/`lyra_default` art still needs re-baking to the new canvas once a higher-
resolution source is available for both.

**2026-12-12 addendum, weapon alignment grips (POC complete, validated).**
Skins don't include weapons baked into the art -- that would recreate the
exact per-skin-per-frame Frankenstein-of-one problem Skins exists to
avoid (every skin, times every weapon it can hold, times every frame).
Instead, a weapon is one reusable flat image, positioned and rotated
onto the character's hand each frame by a small per-skin manifest:

* `grip.json` sits alongside a skin's frame PNGs
  (`assets/characters/<gender>/skins/<skin_id>/grip.json`), keyed by the
  same `"<state>_<NN>"` name the frame files themselves use, e.g.
  `"attack_02": {"main_hand": {"x": 163, "y": 118, "angle_deg": -70}}` --
  a hand pixel position and a swing angle in that skin's own 240x240
  canvas space, hand-measured off the real frame once per frame (not
  per-weapon; the same grip point serves every weapon a character can
  hold in that hand).
* `WeaponVisual` (`scripts/world/weapon_visual.gd`) is parented directly
  under the `CharacterVisual` it tracks, so `CharacterVisual.set_facing()`
  flipping `scale.x` mirrors the weapon for free. Each frame it reads
  `CharacterVisual.current_frame_name()`, looks that key up in the loaded
  `grip.json`, and positions/rotates itself to match -- or hides itself,
  not an error, for any frame/skin with no grip entry yet (same graceful-
  absence philosophy as `CharacterVisual` itself for missing art).
* Validated against the real, already-approved `kael_default` idle/
  attack frames (hand-measured grip points, no new art): a placeholder
  blade visibly tracks the hand from rest through the whole wind-up/
  swing/recovery, and correctly disappears during "run" (no grip data
  for that state yet). Proves the mechanism; `lyra_default` and the
  other states (run/jump/hurt/death/knockback) still need their own
  `grip.json` entries once weapons are actually equippable in real
  gameplay, and this isn't wired into `CombatBody2D`/real combat yet --
  calibration-scene-only POC, same stage `CharacterVisual` itself was at
  before the art-integration pass.
* Open question, not decided yet: off-hand/dual-wield needs a second
  grip point (`"off_hand"` alongside `"main_hand"` in the same entry) --
  the data shape already supports it, just not authored for any skin
  yet.

## Equipment Economy, Rarity, and Crafting

**2026-12-04 addendum.** This section incorporates `Guild Bound --
Progression & Balance Handoff V1.1`, which fills in the "equipment
rarity/loot generation... enhancement... economy/crafting" items the
V1.0 consolidation above had explicitly deferred as next-phase roadmap.
Per that handoff's own precedence note: approved numerical values here
are *initial tuning targets, not tested balance*, and its own section 9
(a further armor/accessory/off-hand numbers proposal) and section 10
(survival arenas) are explicitly **not yet approved / deferred** -- both
excluded from this document on purpose; don't implement either from
anything written here.

### Rarity and sets (approved)

Five rarities only -- **Mythic is explicitly removed**, not a lower tier
to reintroduce later.

| Rarity | Color | Random bonus attributes | Special |
|---|---|---:|---|
| Common | Gray | 0 | Base stats |
| Uncommon | Green | 1 | |
| Rare | Blue | 2 | |
| Epic | Purple | 3 | Eligible for rare set bonuses |
| Legendary | Orange | 4 | Unique ability; eligible for sets |

No attribute rerolls, no sockets/gems in current scope (may revisit
later); no separate enchantments (awaiting explicit confirmation, so
don't add them speculatively). Equipment has a required level at every
multiple of 5 from 1 to 100, with exceptions allowed for special items.
No ordinary armor/weapon class restrictions beyond the existing dual-
wield/ability/specialty rules.

Conditional rarity distribution when equipment actually drops (not kill
drop chance), preserved from the handoff for reference and revision as
Mythic is removed from it:

| Source | Common | Uncommon | Rare | Epic | Legendary |
|---|---:|---:|---:|---:|---:|
| Normal | 70 | 25 | 4.8 | 0.19 | 0.01 |
| Elite | 25 | 45 | 25 | 4.8 | 0.2 |
| Mini-boss | 0 | 25 | 50 | 23 | 2 |
| Dungeon boss | 0 | 0 | 55 | 35 | 10 |
| Endgame boss | 0 | 0 | 0 | 70 | 28 (+2 held in reserve for a future endgame-only tier, not Mythic) |

Separate gold/material/gear/recipe rolls per kill/boss are recommended;
repeatable boss farming is intended but precise reset rules are still
open. Most best-in-slot gear comes from combat/boss drops; the general
source hierarchy is vendor < ordinary drop < crafted < elite/boss, though
rarity and level can override it.

**Sets** are a rare feature of Epic/Legendary items, not every item. Only
six core armor slots count toward a set: head, shoulders, chest, gloves,
legs, boots. Thresholds are 2/4/6 pieces, cumulative, with no 3/5/7/8
bonuses. Rings have their own, separate two-piece set track. Cape, belt,
neck, weapons, off-hands, and specialty items never contribute to a set.
Mixing sets (e.g. 2 pieces of one, 4 of another) is allowed. Individual
set bonus effects themselves are **TBD** -- don't invent them.

### Enhancement (approved)

+1 through +10, **guaranteed success** -- no failure, downgrade, or
destruction risk during enhancement itself. Each level adds 5% of the
item's original guaranteed base stats, additively, not compounded (so
+10 = x1.50 on those guaranteed stats). Randomized bonus attributes, set
bonuses, and legendary unique effects are unaffected by enhancement
level. Costs scale with item level and rarity, paid in gold plus monster
materials, and require the crafter rank that supports the item's level:
+1-3 common materials, +4-6 uncommon, +7-9 rare, +10 rare boss components
plus significant gold (starting design, exact amounts TBD).
**Dismantling** destroys the item on purpose and returns 50% of the
materials that were invested in its enhancement (rounding TBD), no gold
back, and no base-item salvage value defined yet. No enhancement-transfer
mechanic exists.

### Equipment numerical budgets (approved)

Source quality factors multiply into every item's guaranteed stats:

| Source | Factor |
|---|---:|
| Vendor | 0.80 |
| Regular monster | 1.00 |
| Crafted | 1.15 |
| Elite | 1.20 |
| Boss | 1.35 |
| Crafted Legendary | 1.40 |
| Boss Legendary | 1.50 |

Reference weapon power `P` by level (the baseline every weapon's
guaranteed attack is built from):

| Level | P | Level | P | Level | P | Level | P |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 30 | 115 | 55 | 315 | 80 | 730 |
| 5 | 20 | 35 | 145 | 60 | 375 | 85 | 855 |
| 10 | 35 | 40 | 180 | 65 | 445 | 90 | 1000 |
| 15 | 50 | 45 | 220 | 70 | 525 | 95 | 1165 |
| 20 | 70 | 50 | 265 | 75 | 620 | 100 | 1350 |
| 25 | 90 | | | | | | |

Each weapon category's **power factor** (its share of `P`) sits
alongside the base-interval table already approved in Weapons and
approved initial attack intervals above -- see that table for both
columns together. Weapon guaranteed attack = `P * weapon_power_factor *
source_factor * (1 + 0.05*enhancement)`, applied to whichever of
PATK/MATK the weapon actually uses. Two-handed weapons get this as
compensation for the lost off-hand slot. Existing dual-wield rules are
unchanged (alternating swings, +25% speed, 75% off-hand damage, full
secondary stats on both) -- **do not** sum both weapons' power into a
single strike; normalizing actual basic-attack/ability damage against a
character's own PATK/MATK (so fast weapons don't disproportionately
benefit) is still unresolved and needs design review before locking.

Armor slot shares of the full armor budget, and each armor type's
attack/defense factors (unchanged from the original spec, reaffirmed
here):

| Slot | Share |
|---|---:|
| Chest | 25% |
| Legs | 20% |
| Head | 15% |
| Shoulders | 10% |
| Gloves | 10% |
| Boots | 10% |
| Cape | 5% |
| Belt | 5% |

| Stat | Cloth | Medium | Heavy |
|---|---:|---:|---:|
| PDEF | 0.50 | 1.00 | 1.50 |
| MDEF | 1.50 | 1.00 | 0.50 |
| PATK | 0.25 | 0.75 | 1.00 |
| MATK | 1.00 | 0.75 | 0.25 |

Secondary-stat roll ranges (percentage points) scale with gear level, for
weapons/accessories/offensive specialties primarily -- ordinary armor
stays focused on defense/resource stats instead:

| Gear level | Crit chance | Crit damage | ASPD |
|---|---|---|---|
| 1-10 | 1-2 | 2-5 | 1-3 |
| 15-20 | 1-3 | 4-7 | 2-4 |
| 25-30 | 2-4 | 5-9 | 3-5 |
| 35-40 | 2-4 | 6-12 | 3-6 |
| 45-50 | 3-5 | 8-14 | 4-7 |
| 55-60 | 3-6 | 10-16 | 4-8 |
| 65-70 | 4-7 | 12-18 | 5-9 |
| 75-80 | 4-8 | 14-22 | 6-10 |
| 85-90 | 5-9 | 16-25 | 7-12 |
| 95-100 | 6-10 | 18-30 | 8-15 |

Exact flat attribute ranges (as opposed to percentage-point ranges),
per-slot weighting, the duplicate-roll rule, and any aggregate
attack-speed cap are all still **TBD**. Section 9's further armor/
accessory/off-hand *value* proposal (full armor HP/MP/PATK/MATK/PDEF/
MDEF reference budget, off-hand guaranteed stats, accessory budgets,
specialty-item stats, randomized-attribute-pool-by-slot-type table) is
explicitly **not yet approved** -- it exists in the handoff for review
only; this document deliberately does not carry it forward as design.

### Crafting and capital services (approved)

Four NPC crafters (consolidated down from an earlier eight):

| Crafter | Scope |
|---|---|
| Blacksmith | Melee weapons, heavy armor, shields/bucklers |
| Outfitter | Cloth/medium armor, capes, belts, whips |
| Weapons Engineer | Bows, crossbows, guns, throwing weapons, ammunition |
| Artificer | Magical weapons/off-hands, relics, rings, necklaces |

Precise crossover assignment between crafters is still TBD. All four,
plus basic weapon/armor/accessory/general merchants, live in the capital
**Bazaar** -- no separate crafting district. Each crafter progresses
independently through nine material-collection quests (not profession XP
or gold thresholds); unlocks are shared permanently for the whole party
once earned. All four crafters share the same ten rank titles, each
unlocking that crafter's next two five-level recipe tiers:

| Rank | Title | Recipe equipment levels |
|---:|---|---|
| 1 | Apprentice | 1-10 |
| 2 | Journeyman | 11-20 |
| 3 | Adept | 21-30 |
| 4 | Expert | 31-40 |
| 5 | Artisan | 41-50 |
| 6 | Master | 51-60 |
| 7 | Grandmaster | 61-70 |
| 8 | Master Artisan | 71-80 |
| 9 | Highmaster | 81-90 |
| 10 | Legendary | 91-100 |

36 total rank-up quests if all four crafters are maxed. Legendary recipes
are discovered separately and handed to the relevant crafter, requiring
both the appropriate rank and difficult materials (including unique boss
components) -- they can rival top boss-drop gear and must offer
genuinely build-changing unique abilities, not incremental stat bumps.
Recipe collection is shared across the whole party; crafting can be done
for either member, but there is no *player*-equipment crafting (crafting
only ever produces gear for the two party members).

**No alchemy** (this explicitly supersedes an earlier player-alchemy
idea from before this handoff) -- no alchemists, no alchemy recipes, no
stat flasks/elixirs. **No mining, woodcutting, or herb/vegetation
gathering**, and no gathering-skill levels of any kind; core crafting
materials come from monster drops instead. **No fishing** in current
scope either (an optional relaxed bite/reel mode plus an active-bar
minigame with better rewards was discussed but is explicitly deferred,
same status as survival arenas below). General stores sell health/mana
potions and resurrection items (existing cooldowns/restrictions apply);
capital equipment vendors scale their inventory with level (regions
outside the capital stay fixed), proposed to refresh every five levels.
Ammo is purchased/crafted/looted once as a permanent equipped type, never
consumed. Multiple fast-travel destinations (including the Bazaar) exist,
free once discovered, usable outside combat only, both party members
traveling together -- exact unlock/cost rules are still open.

### Survival arenas -- explicitly deferred

Major-town arenas with successive waves (regional arenas plus a capital
endless arena) were discussed as a concept and approved in spirit, but
then explicitly deferred for detailed design. **Do not implement this
now.** Wave scaling, elite/boss wave cadence, records, rewards,
preparation periods, resource carryover, and defeat handling were only
ever suggestions, never approved formulas.

## Experience and Leveling

**Approved (2026-12-04 handoff).** A single shared party XP pool with no
splitting: whenever XP is earned, *both* party members gain the full
amount, even if one is currently KO'd or temporarily separated by story --
switching which one you control has no effect on this. The two party
members are therefore always the same level. Primary XP sources are
questing and monster kills; grinding is a fully viable path. No death XP
penalty (checkpoint/reload rules from Death, Saves, and Resurrection
still apply on a wipe), no rested XP, no daily caps or mandatory dailies,
no XP-boost consumables, and no scaling of *ordinary* enemy level to the
party in current design. Overflow XP carries over and multiple level-ups
from a single kill/quest are possible.

Target leveling pace -- roughly 150-200 hours of normal play to 100,
excluding completionism/endgame farming; the first 40 levels should feel
comfortable, 50-60 noticeably slower, and past 70 much slower still.
Ordinary-monster time-to-kill must **not** be inflated just to stretch
leveling time -- that pacing should come from the XP curve itself, never
from tankier trash mobs:

| Level reached | Cumulative target hours |
|---:|---:|
| 10 | 1.5 |
| 20 | 4.8 |
| 30 | 9.8 |
| 40 | 17.3 |
| 50 | 27.3 |
| 60 | 42.3 |
| 70 | 62.3 |
| 80 | 92.3 |
| 90 | 132.3 |
| 100 | 182.3 |

Approved XP-to-next-level milestones (intermediate levels aren't
individually specified -- the handoff itself proposes linear
interpolation between these as a provisional implementation, not a final
curve shape):

| Level | XP to next | Level | XP to next |
|---:|---:|---:|---:|
| 1 | 100 | 50 | 150,000 |
| 5 | 500 | 55 | 225,000 |
| 10 | 2,000 | 60 | 350,000 |
| 15 | 4,000 | 65 | 500,000 |
| 20 | 8,000 | 70 | 750,000 |
| 25 | 15,000 | 75 | 1,100,000 |
| 30 | 25,000 | 80 | 1,600,000 |
| 35 | 40,000 | 85 | 2,300,000 |
| 40 | 60,000 | 90 | 3,200,000 |
| 45 | 90,000 | 95 | 4,500,000 |
| | | 99 | 6,000,000 |
| | | 100 | (level cap, no next level) |

Actual monster/quest XP *rewards* must be tuned to hit the hour targets
above -- the milestone table alone doesn't guarantee that pacing. Other
XP sources beyond plain kills (elites, bosses, first dungeon clear,
side/repeatable/crafter quests, exploration) remain open to design later.

Monster-level-vs-party-level XP multiplier (lower-level monsters still
grant *some* XP, so material-farming low-level areas stays worthwhile):

| Monster level minus party level | XP multiplier |
|---|---:|
| <= -11 | 0.10 |
| -10 to -6 | 0.50 |
| -5 to -3 | 0.75 |
| -2 to -1 | 0.90 |
| 0 | 1.00 |
| +1 to +2 | 1.10 |
| +3 to +5 | 1.25 |
| >= +6 | 1.50 |

## Character Statistics & Movement

Gainable stats: **HP, MP, PATK, MATK, PDEF, MDEF, critical chance,
critical damage, attack speed, HP regeneration, MP regeneration.** No
gainable movement-speed stat, and no global cooldown-reduction stat --
temporary movement slows and ability-specific cooldown changes remain
allowed as effects, just not as a stat you build around.

### Natural stat growth (approved)

Only the six primary stats (HP, MP, PATK, MATK, PDEF, MDEF) grow with
level at all; every class grows all six, just with different emphasis
per base class and per path. Crit chance (5%), crit multiplier (150%),
and ASPD bonus (0%) are universal constants before gear/talents, with
**no natural growth** for any of the three -- they only move via gear,
talents, and temporary effects. HP/MP regeneration percentages (0.5%/5%
HP, 1%/10% MP, combat/out-of-combat) are likewise unchanged by level;
regen simply rises indirectly because it's a percentage of a growing
maximum pool.

Base-class starting values at level 1, and flat per-level growth before
any path or stage multiplier:

| Base | HP | MP | PATK | MATK | PDEF | MDEF |
|---|---:|---:|---:|---:|---:|---:|
| Warrior | 150 | 60 | 15 | 5 | 15 | 6 |
| Hunter | 120 | 80 | 13 | 6 | 10 | 8 |
| Rogue | 110 | 80 | 14 | 5 | 8 | 7 |
| Mage | 90 | 150 | 6 | 16 | 5 | 12 |
| Cleric | 120 | 150 | 7 | 13 | 8 | 15 |

| Base growth/level | HP | MP | PATK | MATK | PDEF | MDEF |
|---|---:|---:|---:|---:|---:|---:|
| Warrior | 15 | 5 | 3 | 0.8 | 3 | 1.2 |
| Hunter | 12 | 7 | 2.8 | 1 | 2 | 1.6 |
| Rogue | 10 | 7 | 3 | 0.8 | 1.6 | 1.4 |
| Mage | 8 | 15 | 0.8 | 3.2 | 1 | 2.5 |
| Cleric | 11 | 14 | 1 | 2.8 | 1.6 | 3 |

Path growth modifiers (multiplicative, apply to all of a path's
promotions -- e.g. Fighter's modifiers also apply once promoted to
Weaponmaster/Battlemaster):

| Path | HP | MP | PATK | MATK | PDEF | MDEF |
|---|---:|---:|---:|---:|---:|---:|
| Fighter | 1.2 | 1 | 1.5 | 1 | 1.1 | 1 |
| Knight | 1.5 | 1 | 1 | 1 | 1.6 | 1.2 |
| Paladin | 1.3 | 1.2 | 1.25 | 1.5 | 1.2 | 1.5 |
| Archer | 1 | 1.1 | 1.5 | 1 | 1 | 1 |
| Beast Tamer | 1.3 | 1.1 | 1.3 | 1 | 1.2 | 1 |
| Trapper | 1 | 1.4 | 1.3 | 1.2 | 1 | 1 |
| Ninja | 1 | 1.2 | 1.4 | 1 | 1 | 1 |
| Duelist | 1.15 | 1 | 1.35 | 1 | 1.25 | 1 |
| Mercenary | 1.3 | 1.1 | 1.5 | 1 | 1.15 | 1 |
| Pyromancer | 1 | 1.3 | 1 | 1.5 | 1 | 1.1 |
| Arcanist | 1 | 1.4 | 1 | 1.5 | 1 | 1.1 |
| Cryomancer | 1.1 | 1.3 | 1 | 1.35 | 1.2 | 1.2 |
| Priest | 1.1 | 1.5 | 1 | 1.4 | 1 | 1.3 |
| Oracle | 1.15 | 1.35 | 1 | 1.4 | 1.1 | 1.2 |
| Exorcist | 1.1 | 1.2 | 1.2 | 1.5 | 1.1 | 1.1 |

Growth multiplier by earned level: x1 for levels 2-10, x1.25 for 11-40,
x1.75 for 41-70, x2.5 for 71-100. For each stat with starting value `B`,
base growth `G`, and path modifier `M`:

```
F = clamp(L-10,0,30)*1.25 + clamp(L-40,0,30)*1.75 + max(0,L-70)*2.5
natural = B + G*(min(L-1,9) + M*F)
```

Recalculated fresh from the character's *current* path and level every
time -- changing path recalculates natural stats immediately, with no
leftover bonus from the old path. Example acceptance check: a level 100
Battlemaster (Fighter line) natural PATK = `15 + 3*(9 + 1.5*165) =
784.5`. Equipment, talents, and temporary effects stack on top
separately; there is no automatic secondary-stat (crit/ASPD/regen)
growth table.

**Sprint** is a toggleable travel tool, not a combat stat: proposed 160%
of normal movement speed, no resource drain, disengages on attack, same
base movement speed for every class and for the companion (so no one is
ever "the slow one"). Exact sprint multiplier and whether it's fully
unusable mid-combat are still to be tested. No equipment grants movement-
speed bonuses.

**Slide** (proposed, not yet implemented): a quick low ground move,
**mobility only -- explicitly no invulnerability frames**. You can still
be hit by anything that connects while sliding; its only defensive value
is literal repositioning (dodging an attack's actual hitbox placement),
never a mechanical dodge window. Planned as a 3-frame animation
(`slide_00` drop-in, `slide_01` held low pose, `slide_02` recovery) --
art is in production (2026-12-11 ChatGPT test passed visual review) but
not yet landed as real frames or added to `CharacterVisual.STATES`.
Whether/how much the collision height shrinks during the held-low frame
is still undecided. Originally floated partly as a way to clear optional
low-level map gaps, but per standing instruction those gaps are not to
be added to any map/level generation without explicit future sign-off --
slide's build here is purely the movement mechanic itself.

## Combat

**Real-time, classic-MapleStory feel** -- not turn-based, no menus, no
separate battle screen. Combat happens directly in the same 2D space as
exploration/platforming. **You directly control one of your two party
members; the other fights on their own** (see The Cast/Companions);
which one is freely swappable outside combat only.

### Basic attacks and dual wield

- **Basic attacks cost no mana**, for every class and both single- and
  dual-wield setups.
- `attack_interval = base_interval / (1 + attack_speed_bonus)`, where
  bonuses are decimal fractions (25% = 0.25). Compatible physical skills
  may benefit from attack speed; magic skills have independent cast
  timing instead; ability *cooldowns* are never shortened by attack
  speed. Individual items may vary slightly within a weapon category.
  Attack-speed cap is still TBD.
- **Slower weapons compensate with more per-hit damage, reach, area, or
  impact** -- equivalent-quality weapons should have roughly comparable
  basic-attack DPS at baseline. Illustrative only (not locked numbers):
  at 100 normalized DPS, a dagger might hit 50 damage/0.5s, a sword
  75/0.75s, a warhammer 140/1.4s.
- **Dual wield** (only for the eligible specializations listed under
  Equipment & Appearance): alternates main-hand and off-hand attacks
  using each weapon's own interval, with **+25% innate attack speed**,
  main strikes at 100% weapon damage, off-hand strikes at 75%. Both
  weapons contribute their full secondary stats; crit and any status
  rolls are independent per strike. Some abilities may strike with both
  weapons simultaneously.
  ```
  speed_multiplier = 1 + equipment_and_talent_attack_speed_bonus + 0.25
  main_interval = main_base_interval / speed_multiplier
  off_interval = off_base_interval / speed_multiplier
  cycle = main_interval + off_interval
  attacks_per_second = 2 / cycle
  ```
  Example: sword (0.75s base) + dagger (0.50s base) at the dual-wield
  baseline -> 0.60s + 0.40s = a 1.00s cycle, 2 attacks/sec. Sword + sword
  -> a 1.20s cycle. Exact weapon-damage attribution (so dual wielding
  doesn't silently double-count attack power from both weapons) is still
  pending.

### Damage, defense, and healing

- Ability damage uses attack-stat coefficients; physical and magical
  components are calculated separately against their matching defense,
  then combined. Basic attacks scale with the relevant attack stat too.
  `raw_damage = relevant_attack * coefficient` (example: a 250% PATK
  skill with 200 PATK deals 500 raw damage -- coefficients themselves
  aren't finalized).
- `passive_DR = min(0.80, defense / (defense + K(attacker_level)))` for
  both players and companions; `damage_after_defense = raw_damage * (1 -
  passive_DR)`. **K is now approved and locked** (2026-12-04 Progression
  & Balance Handoff V1.1): `K(L) = 30 + 4*L + 0.12*L*L`, using the
  *attacker's* level -- superseding the earlier `40 + 8*level`
  placeholder (and the design doc's own now-obsolete K=500 illustrative
  example). Defense equal to `K(L)` yields exactly 50% mitigation. See
  Enemy balance targets below for reference values and how enemy
  defense itself should be derived from a target mitigation percentage.
- **80% is the cap on passive physical/magical mitigation.** Explicit
  temporary effects (including full immunity) can exceed it. Stacking
  multiple temporary mitigation effects multiplicatively is recommended;
  exact ordering is still pending. Enemy mitigation cap is separately
  TBD.
- **Base crit chance 5%, base crit multiplier 1.50x.** Crit chance caps
  at 100%; crit-damage cap is TBD. Both physical and magical damage can
  crit. No random damage variance initially (no "all hits are the stated
  number ± noise").
- **Minimum 1 damage** on any successful, non-immune damaging hit;
  avoided or immune attacks deal zero. Rounding policy is TBD.
- **Damage-type/defense mapping**: Physical uses PDEF. Arcane, Fire,
  Frost, Lightning, Holy, and Shadow all use MDEF. Poison/Disease use
  whatever defense the individual ability specifies. True damage ignores
  defense entirely. Enemies can have type-specific resistances/
  weaknesses; players do **not** get a separate elemental-defense stat
  per type, only the one PDEF/MDEF split.
- **Healing**: `healing = MATK * healing_coefficient`; target defense
  never reduces incoming healing. No separate healing-power stat exists.
  Critical-healing policy is TBD.

### Enemy balance targets (approved, 2026-12-04 handoff)

MapleStory-inspired quick mob clearing: weak monsters die in 1-2 basic
hits, ordinary monsters in 2-4 basic hits or 1-2 offensive abilities, and
a well-geared character may one-shot a weak monster outright. Enemy
stats are authored fixed per region/encounter, **never** scaled
dynamically to the player -- balance against a *reasonably equipped,
level-appropriate* party, not a maximally optimized build.

| Category | Target TTK | Normal hit (% ref. HP) | Powerful hit (% ref. HP) | Typical attack interval |
|---|---|---:|---:|---|
| Weak | 1-2 hits, ~<2s | 1-3% | 5% | 3-5s |
| Standard | 1-3s | 3-5% | 8% | 2-4s |
| Strong | 3-8s | 5-8% | 12% | 2-3s |
| Elite | 15-30s | 8-12% | 20% | 1.5-3s |
| Mini-boss | 30-90s | 10-15% | 25% | ability-dependent |
| Standard boss | 2-4min | 12-18% | 35% | encounter-specific |
| Major story boss | 4-7min | 15-20% | 45% | encounter-specific |
| Endgame boss | 5-10min | 15-25% | 60% | encounter-specific |

Health reference = expected post-mitigation party DPS x target TTK
(using combined effective party DPS for bosses). Weak-hit *counts* take
priority over the approximate seconds (a slow weapon can legitimately
take longer than the second range suggests). 3-8 ordinary enemies per
group is a starting guideline, with frequent respawns in grinding spots
and AoE clearing expected; exact spawn timers/density per map are still
open. No universal contact damage. Longer leveling must come from the
XP curve (Experience and Leveling), never from inflating ordinary mob
TTK.

The percentages above are **design-time targets for generating a fixed
enemy attack stat**, not a live percentage-of-current-HP attack. Given
reference HP `H`, target hit fraction `f`, reference mitigation `r`, and
ability coefficient `c`: calibrate the raw hit to `H*f/(1-r)`, then back
out the enemy's attack stat as `raw/c`. Feed that fixed stat through the
same damage resolver every other attacker uses -- never dynamically
rescale enemy damage to the current target's HP. Account for attack
frequency, multiple simultaneous foes, potion/healing throughput, and
post-hit invincibility when tuning; telegraph powerful attacks.
Boss patterns may mix basic/heavy attacks, area attacks, tank-buster
hits, party-wide attacks, DoTs, hazards, and enrages, but **no mandatory
healer checks or unavoidable one-shots** are intended for main-story
content -- a reasonable party composition should be viable through
equipment, potions, positioning, and active defenses alone, with the
hardest encounters generally optional.

Reference `K(L)` values and the defense needed for 50%/80% mitigation at
that attacker level:

| Attacker level | K | Defense for 80% |
|---:|---:|---:|
| 1 | 34.12 | 136.48 |
| 10 | 82 | 328 |
| 20 | 158 | 632 |
| 30 | 258 | 1032 |
| 40 | 382 | 1528 |
| 50 | 530 | 2120 |
| 60 | 702 | 2808 |
| 70 | 898 | 3592 |
| 80 | 1118 | 4472 |
| 90 | 1362 | 5448 |
| 100 | 1630 | 6520 |

At *equal* attacker and enemy level, generate an enemy's fixed defense
from a target mitigation `r` via `D = K(enemy_level) * r / (1 - r)`:

| Enemy category | Typical mitigation | D/K |
|---|---|---:|
| Weak | 0-5% | 0-0.0526 |
| Standard | 10% | 0.1111 |
| Strong | 15% | 0.1765 |
| Elite | 20% | 0.25 |
| Mini-boss | 25% | 0.3333 |
| Standard boss | 30% | 0.4286 |
| Major story boss | 35% | 0.5385 |
| Endgame boss | 40% | 0.6667 |

Enemy defenses stay modest overall -- HP, not defense, supplies most of
an enemy's durability. Different physical/magical resistance archetypes
are allowed (e.g. an armored enemy at 40% physical/10% magic, or the
reverse for an elemental creature); ordinary enemies generally should
not be wholly immune to either damage type. Specific per-enemy
exceptions, an enemy mitigation ceiling, and armor-penetration rules all
remain open. Author enemy stats from these reference targets as a
**separate generator step, kept apart from the runtime damage
resolver** -- `CombatMath` itself should only ever consume whatever
fixed stats the generator (or hand-authored data) produced, never derive
them live from a TTK target.

### Resources, potions, and abilities

Universal mana for every class -- **no separate rage/energy/stamina
systems.** Each ability has a fixed MP cost (no resource-scarcity
puzzle); each party member has their own separate pool.

| Resource | In combat | Outside combat |
|---|---:|---:|
| HP | 0.5% max HP/sec | 5% max HP/sec |
| MP | 1% max MP/sec | 10% max MP/sec |

Gear/talents/abilities can grant bonus regeneration on top of the above.
Regeneration continues while attacking, moving, or sprinting. Dead
characters never regenerate back to life on their own. Illustrative
fixed ability costs with a 100 MP pool: minor 5, standard 10, powerful
15-20, major 25-35, ultimate 40-50 -- not actual tuned values.
Channeled/toggled abilities can instead charge per second.

**Health and mana potions**: instant recovery, usable in or out of
combat, independent 10-second cooldowns each (initial tuning), with
configurable AI use for the companion. Restoration amounts, item costs
and tiers are TBD. A dedicated healer is beneficial, never mandatory.
**Companion mana-use settings**: aggressive (no reserve), balanced (keep
25% in reserve), conservative (keep 50% in reserve); an emergency-
survival override can bypass whichever setting is active.

**No global cooldown** -- every ability has its own individual cooldown,
with ability-specific reduction/reset/charge support. Mage and Cleric
branches each get one mana-cost offensive filler ability with *no*
cooldown but real cast/action time, meant to be clearly weaker than
their real cooldown abilities. **No spammable heal** -- every healing
spell has a cooldown, including the short ones. Illustrative cooldown
bands, not mandatory limits: quick offense 2-4s, standard 5-8s, powerful
10-20s, minor heal 3-5s, major heal 8-15s, control 10-25s, major defense
30-60s, ultimate 60-120s.

### Active defense, avoidance, and hit reactions

- **Active blocking requires an equipped shield**; passive blocking also
  requires a shield. Passive block chance caps at **30%** (supersedes an
  earlier 50% draft); initial base passive block suggestion is 10%.
  Eligible physical hits are fully negated on a successful passive
  block; magical blocking only applies where a specific ability says so.
- **Active dodge is universal** for anyone; passive dodge comes from
  talents/eligible stats, also capped at **30%**.
- **Parrying is exclusive to Duelist/Fencer/Blade Dancer**, and behaves
  like blocking (a passive chance check) rather than a precision-timing
  minigame. Passive parry caps at 30% initially; shield block and parry
  never both roll on the same incoming attack.
- **Post-hit invincibility**: both party members get roughly 1 second of
  invincibility after being hit, during which they can still move and
  attack; explicit boss attacks may be exceptions. Periodic (DoT) damage
  never triggers this window.
- **Knockback resistance is class-dependent, not armor-dependent** -- a
  flat chance to resist displacement entirely. Initial per-path values
  (progression/talents may modify later):

  | Path (Lv 10 name) | Knockback resistance |
  |---|---:|
  | Fighter | 60% |
  | Knight | 80% |
  | Paladin | 70% |
  | Archer | 20% |
  | Beast Tamer | 30% |
  | Trapper | 20% |
  | Ninja | 20% |
  | Duelist | 40% |
  | Mercenary | 40% |
  | Pyromancer | 10% |
  | Arcanist | 10% |
  | Cryomancer | 10% |
  | Priest | 20% |
  | Oracle | 20% |
  | Exorcist | 30% |

  Base-job (levels 1-9, before any archetype pick) resistance values
  aren't decided yet. Active-block damage reduction, dodge duration/
  cooldown, input bindings, the parry-compatible weapon list, and how
  multiple avoidance rolls combine are all still pending. **Suggested
  incoming-hit resolution order**: immunity, then dodge, then parry or
  shield block, then defense mitigation, then final HP damage. Complete
  avoidance (dodge/block/parry) is a separate system from the 80%
  passive-mitigation cap above, not a part of it.

### Knockback, stagger, and interrupts

**Approved.** Knockback displaces a target; stagger briefly prevents
movement and attacks; knockdown forces a target to the ground; interrupt
cancels an eligible cast; launch lifts a target airborne; pull drags a
target toward the attacker. Not every attack applies any of these.

| Impact | Weapons | Initial hitstun |
|---|---|---:|
| Light | Daggers, claws, fist weapons, rapiers, throwing weapons, bows, pistols | 0.10s |
| Medium | 1h swords, 1h axes, maces, quarterstaffs, crossbows, rifles, whips | 0.20s |
| Heavy | 2h swords, 2h axes, warhammers, polearms | 0.35s |

Magical-attack impact is determined per individual skill, not by weapon
table. Knockback *distances* are tuning parameters, not fixed world-unit
requirements (an earlier visual reference used illustrative relative
distances of 14/32/65).

| Enemy tier | Knockback | Stagger | Knockdown | Launch |
|---|---|---|---|---|
| Small/standard | Normal | Yes | Yes | Yes |
| Large | Reduced | Yes | Reduced | No |
| Elite | Heavily reduced | Limited | Limited | No |
| Mini-boss | Usually immune | Conditional | No | No |
| Boss | Immune | Conditional | No | No |

Boss/eligible-elite **stagger meter** runs 0-100%; heavier impacts and
appropriate abilities contribute more buildup. Initial targets (not
locked): at 100% the target staggers for 5 seconds and takes +20% damage
during that window, the meter resets to zero afterward, then the target
gets 15 seconds of stagger immunity. Control abilities can feed the
meter instead of directly disabling a boss outright. Ordinary damage
never cancels a cast on its own; a successful knockback or stun does.
Block/parry/dodge all prevent the normal hit reaction they'd otherwise
cause; post-hit invincibility prevents a normal repeat hit reaction too.
Explicit uninterruptible skills are supported. The system must prevent
permanent stun-locking, unlimited duration-stacking, and repeated boss
interrupt spam. Same rules apply to the companion as to the player.

### Status effects

Data-driven effects: category, source, target, duration, magnitude, tick
interval, damage type, stack behavior, stack cap, cleanse eligibility,
target resistance, and a visual/icon hook.

| Category | Effect | Behavior |
|---|---|---|
| DoT | Bleeding | Physical periodic damage |
| DoT | Burning | Magical periodic damage |
| DoT | Poison / Disease | Ability-defined physical or magical periodic damage; mechanically identical to each other |
| DoT | Curse | Magical periodic damage; extra effects only when a specific ability says so |
| DoT | Shock | Magical periodic damage; extra effects only when a specific ability says so |
| Control | Freeze / Stun | Prevent movement and actions |
| Control | Root | Prevent movement only |
| Control | Slow | Temporarily reduce movement |
| Control | Silence | Prevent magical abilities |
| Control | Disarm | Prevent weapon attacks and weapon-dependent skills |
| Control | Fear | Force movement away from the source |
| Control | Blind | Eligible attacks can miss |
| Control | Taunt | Force eligible enemy targeting |
| Control | Sleep | Prevent actions until damaged or expired |
| Debuff | Armor Break / Magic Break | Reduce the corresponding defense |
| Debuff | Weaken / Suppression | Reduce physical / magical attack respectively |
| Debuff | Vulnerability | Increase damage received |
| Debuff | Fatigue | Reduce attack speed |
| Debuff | Mortal Wound | Reduce healing received |
| Debuff | Exhaustion | Reduce mana regeneration |
| Debuff | Exposed | Increase chance of receiving crits |
| Buff | Might / Empowerment | Increase physical / magical attack respectively |
| Buff | Fortify / Ward | Increase physical / magical defense respectively |
| Buff | Haste | Increase attack speed |
| Buff | Precision / Ferocity | Increase crit chance / crit damage respectively |
| Buff | Regeneration / Replenishment | Restore HP / MP over time |
| Buff | Barrier | Absorb incoming damage |
| Buff | Evasion | Increase passive dodge |
| Buff | Stability | Increase knockback resistance |
| Buff | Immunity | Prevent specified damage or effects outright |
| Cleanse | Purification | Remove eligible negative effects |

Default DoT tick interval is 1 second; ticks scale from the relevant
attack stat and apply the matching defense, can crit, and never trigger
post-hit invincibility or knockback. Separate sources of the same effect
are tracked independently. Default reapply refreshes duration only;
*intensity* stacking only happens where an ability explicitly allows it,
with its own explicit cap. Non-stacking duplicates just use whichever
instance is currently strongest. Poison and Disease share the exact same
implementation, stacking rules, and cleansing rules -- they differ only
thematically; Disease specifically has no inherent spread, stat penalty,
or healing penalty beyond what its own ability defines. Cleansing works
through items/skills that specifically grant it. Existing passive caps
(80% mitigation, 30% block/dodge/parry) still apply to anything a status
effect modifies, unless an effect explicitly overrides them. The UI
should show icons, remaining duration, and stack count.

Normal enemies are generally susceptible to all of the above; elites get
reduced CC duration; bosses are generally immune to root/freeze/stun/
fear/sleep and usually immune to slow/silence too, with taunt immunity
decided per-encounter. DoTs and offensive debuffs generally still work on
bosses even when hard CC doesn't. Hard CC that doesn't land may still
feed the stagger meter. Specific immunity lists and any diminishing-
returns formula are still TBD.

**Suggested thematic focus per path** (not exclusive, just a starting
lean): Fighter bleed/armor break; Knight taunt/fortify/stability; Paladin
ward/barrier/cleanse; Archer precision/exposed; Beast Tamer pet buffs/
bleed; Trapper root/slow/poison; Ninja poison/blind; Duelist evasion/
bleed/precision; Mercenary armor break/stun/burn; Pyromancer burn/
vulnerability; Arcanist empowerment/magic break; Cryomancer freeze/root/
slow; Priest regeneration/barrier/cleanse; Oracle buffs/vulnerability;
Exorcist silence/curse/suppression.

### Combat engagement and AI

**Latest approved rule supersedes an earlier draft requirement to defeat
or escape every enemy encountered: regular combat exits automatically
after 5 seconds without taking a hit.** Combat begins on engagement
(you attack, you take a hit, or an enemy actively targets you). **Boss
fights lock the party in combat for the entire active encounter
regardless of that 5-second timer** -- no accelerated regen and no
battle-res refresh mid-boss. Both party members share one combat state.
The recommended implementation tracks the timer off either member being
hit; exact semantics for DoT ticks, avoided/blocked hits, and
continuous attacking without ever landing or taking a hit still need
confirming. (Do not quietly swap this rule for a simpler "N seconds since
your last attack" timer -- the approved rule is specifically about
*taking* a hit, not dealing one.)

**Enemy behaviors**: passive (only retaliates), aggressive (detects
nearby players and engages first), protective (defends nearby allies),
territorial (aggressive only within an area). Initial threat values:
damage generates 100% threat, effective healing 50%, overheal generates
zero; a tank-path's damage generates 300% threat relative to normal;
taunt forces targeting where the target is eligible for it. Proposed
target-switch threshold is 15% more threat than the current target.
Which paths count as "tank" for the 300% multiplier is a specialization
property, not an armor property.

Regular (non-boss) enemies have pursuit ranges/leashes, return to their
territory and restore health/reset threat on disengaging. Retreating
mid-fight is allowed in regular encounters; whether a boss can be
escaped is encounter-dependent. **No universal contact damage** --
creatures need an explicit damaging aura/body-hazard flag to hurt you
just by touching them. Enemies should use real attack animations and
hitboxes, not instant/invisible damage triggers.

**Companion commands**: Engage (attack a selected enemy), Assist (attack
whatever the player is currently targeting), Defend (prioritize
protecting the party), Recall (disengage and follow), Hold Position. The
detailed AI decision tree, how you issue these commands, how wide the
companion's own threat/targeting scope is, and retreat/pathfinding
behavior are all still TBD -- see Companions below for the pre-existing
teleport-leash/death-zone-immunity behavior this layers on top of.

## Companions

Whichever of the two party members isn't currently piloted needs to feel
competent without requiring the player to micromanage them, and without
needing genuinely hard pathfinding/AI:

- **Combat decisions**: a sensible built-in decision tree drives the
  AI-controlled one by default (attack what you're fighting, heal/support
  as needed, use skills about as well as a careful player would) -- no
  setup required. On top of that, an **optional tactic editor** lets
  players who want to fine-tune behavior do so, without it ever being
  mandatory. This is the real-time descendant of the old turn-based
  tactic/gambit idea from the very first (idle) version of this project.
  The approved **companion commands** above (Engage/Assist/Defend/
  Recall/Hold Position) are the simple, always-available layer underneath
  that optional tactic editor -- the editor, when used, refines *how*
  the AI pursues whichever of those modes is active, not a replacement
  for them.
- **Traversal**: the AI-controlled member tries to platform/navigate
  normally, but if it falls too far behind, it simply **teleports to the
  controlled character's location** to keep up. No real pathfinding is
  required to handle hard platforming sections.
- **Death zones don't kill the AI-controlled member.** If it would fall
  into one, it's teleported to the controlled character instead of dying.
  Only the directly-controlled character can actually die to a fall.
- **Reduced AoE damage while AI-controlled**, as a balancing fallback
  against imperfect positioning -- intentionally a crutch, not a design
  pillar: the plan is to make the companion AI's positioning good enough
  that this matters less over time, but if it doesn't fully get there,
  the padding stays rather than punishing the player for AI limitations
  outside their control. This interacts with the newer 80% passive-
  mitigation cap above -- whether "reduced AoE damage" is itself capped
  by that 80%, or is a separate multiplier applied after it, isn't
  reconciled yet.
- **When the controlled character dies, control automatically passes to
  the surviving party member**, and the AI takes over whoever you were
  just piloting. If both are dead, the run reloads the last checkpoint
  (see Death, Saves & Resurrection).

## Death, Saves, and Resurrection

**Latest approved rules.**

- **Autosave on every zone transition.** A sanctuary room with its own
  save point sits before boss fights. If both party members are
  defeated, the game reloads the last save/checkpoint and you retry.
  There's no planned corpse run and no XP-loss death penalty. Full HP/MP
  restoration at a sanctuary is proposed, not locked yet.
- **You may switch which living party member you're controlling at any
  time** (outside combat, per Classes & Progression's respec-location
  rule analog -- note combat specifically *locks* the swap per Combat
  above). **When your controlled member dies, control automatically
  passes to the surviving member**, and the AI takes over the one that
  just died. If both die, you reload.

| Method | Who | Usable in combat? | Limit / cost |
|---|---|---|---|
| Resurrection item | Any class | No | Consumes the item; no cooldown |
| Standard resurrection spell | Cleric | No | Costs mana, no cooldown, no item needed |
| Battle Resurrection | Cleric-exclusive | Yes, including boss fights | Once per combat encounter; locked until out of combat |

Battle Resurrection is an **encounter-use flag**, not a timed cooldown --
no normal cooldown-reset effect can refresh it, and the boss combat-lock
specifically prevents it refreshing mid-encounter. Standard resurrection
is strictly out-of-combat (this supersedes an earlier draft that
proposed a 60-second cooldown and in-combat use). Restoration amounts,
spell mana costs, cast times, what happens if the cast gets interrupted,
and exactly which Cleric promotions unlock which resurrection option are
all still TBD. If both party members happen to be Clerics, whether
Battle Resurrection's one-per-encounter charge is party-wide or
per-caster needs an explicit answer -- don't assume a second charge
exists until that's decided.

## Factions ("Hunter's Guilds")

Themed guild-like factions exist in the world to join for flavor, story,
and (presumably) perks -- but **the player never runs one**. This
replaces the earlier idea of eventually inheriting/managing a guild,
which is fully dropped along with the rest of the old JRPG design.
Specifics (how many factions, what joining actually grants, whether
they're mutually exclusive) aren't designed yet.

## Presentation & Art

Carried over from the prior designs: actual art is produced outside this
codebase (ChatGPT-generated, now aiming for a **semi-chibi style between
MapleStory proportions and Octopath-style detail**); engineering work
stays in placeholder shapes/boxes with clear drop-in points for real art
later. A side-scroller needs full **animation sets** per character
(idle/run/jump/attack/hurt/death/knockback reactions), which is a much
heavier lift for an image-gen art pipeline than the static battle
portraits the turn-based version would have needed -- frame-to-frame
consistency across an animation is the hard part, not any single image.
Dropping from five party members to two (see The Cast) meaningfully
shrinks this lift, and **2026-12-11's move to Skins (see Skins & Visual
Identity) shrinks it further still**: a skin is one complete, flattened
sprite set per character, produced and kept consistent as a single art
job rather than assembled at runtime from independently-generated
body/hair/clothing/equipment layers -- see that section for why the
layered approach was dropped. Not a blocker, but worth planning around
(simpler/stylized animation, consistent reference images handed back to
the art tool so it doesn't drift between generations, or more iteration
to get usable sheets). Reboot-specific screen resolution and exact
sprite dimensions are still unconfirmed.

## Rendering, Camera & Sprite Standards (2026-12-04 handoff, initial testing standards)

Scoped to the art pipeline only -- **Claude is responsible for Godot
implementation; ChatGPT handles character artwork, equipment sprites,
environments and other visual assets.** Nothing here is final until the
project owner approves actual rendered results; treat every number below
as a testing default, not a locked spec. Nothing here changes an already-
approved gameplay mechanic.

**Proposed standards (initial testing defaults):**

| Setting | Value |
|---|---|
| Engine | Godot 4.5 |
| Native viewport / default display resolution | 1920x1080, 16:9 |
| Standing character height | 72px (64px alternative for testing) -- **superseded 2026-12-11, now 176px, see Skins & Visual Identity** |
| Character width | ~32-42px (scales with height; not re-measured at 176px) |
| Standard body animation frame canvas | 96x96 -- **superseded 2026-12-11, now 240x240** |
| Environmental tile size | 32x32 |
| Default camera zoom | 1x |
| Target game frame rate | 60 FPS |
| Default sprite animation rate | 12-15 FPS |
| Texture filtering | Nearest-neighbor (no smoothing) |
| Sprite transparency | RGBA |
| UI scaling | Independent of world rendering |

A community-reported (unverified) MapleStory character measurement of
~39x64px was given as a loose comparison point for the 64px alternative,
not a locked value.

**Resolution/camera requirements:** support windowed/borderless/
fullscreen; support 1280x720, 1920x1080, 2560x1440, and 3840x2160;
preserve crisp pixel art (no unintended smoothing); prefer integer
scaling where practical; prevent subpixel rendering artifacts/camera
jitter; keep UI scaling separate from world scaling; avoid auto-enlarging
characters at higher resolutions; camera must accommodate both party
members and large combat encounters; keep zoom configurable for testing.

**Godot project settings now in place** (`project.godot`'s `[display]`
section): `window/size/viewport_width` / `viewport_height` = 1920x1080;
`window/stretch/mode` = `canvas_items` (scales UI+world together rather
than only the viewport, keeping crisp pixel art at non-native window
sizes); `window/stretch/aspect` = `keep` (letterbox rather than distort
at a mismatched aspect ratio); `window/stretch/scale_mode` = `integer`
(snaps scaling to whole multiples, avoiding subpixel shimmer); `rendering/
textures/canvas_textures/default_texture_filter` = 0 (Nearest -- this was
already correct before this handoff). These satisfy the resolution/camera
requirements above without needing per-scene camera code to handle
resizing.

**Visible equipment layers (10, draw order):** Head, Shoulders, Chest,
Gloves, Legs, Boots, Cape, Belt, Main-hand weapon, Off-hand equipment.
Rings and necklaces explicitly do **not** appear on the character sprite
(matches the existing "ring/neck never change the sprite" acceptance
test under Suggested Godot Implementation).

**Audit of existing code against these standards (conflicts found, left
unchanged pending a decision):**
* `game_world.gd`'s real playable camera is `Camera2D.zoom = Vector2(1.3,
  1.3)`, parented to the controlled player body -- not the new 1x
  default. Not changed; this is live, previously-approved gameplay
  camera behavior, not a bug.
* Existing character/enemy body sizes (`CombatBody2D.DEFAULT_BODY_SIZE`
  = 28x44, and `data/appearance.json`'s three body types: slim 22x40,
  athletic 28x44, heavy 34x48) are noticeably smaller than the new 32-
  42px-wide / 64-72px-tall standard. Not resized; these are the
  currently-approved placeholder proportions.
* `game_world.gd`'s hand-placed platforms (widths 400/600/700, at height
  32) aren't exact multiples of the 32px tile size on the horizontal
  axis, so they don't land flush on tile-grid boundaries. Cosmetic only
  -- collision/gameplay is unaffected -- but worth aligning to 32px
  multiples whenever platform layout is next touched.

None of the above were changed in this pass; resizing real gameplay
bodies or re-zooming the real camera to match these new standards is a
separate decision for whenever actual character art is ready to drop in.

**Visual scale test scene** (`scenes/visual_scale_test.tscn` /
`scripts/world/visual_scale_test.gd`): a standalone calibration scene,
not `run/main_scene` and not wired into real gameplay -- run it directly
via `godot --path . scenes/visual_scale_test.tscn` (or F6 in the editor).
Built entirely in code, same pattern as `debug_browser.gd`. Contains:
male/female placeholder characters sharing one foot-anchor-at-origin
convention; live H-key toggle between 64px and 72px with no scene
reload; a 32x32 tile grid across the whole playable span for scale
calibration; a ground strip plus two elevated platforms at different
heights, all sized in whole tiles; three environmental props (tree/rock/
sign) at differing scales; four placeholder enemies from "weak" (28x40)
up through a large boss (140x220); movement, gravity, and jumping on the
controlled character (Tab switches control between the two); a
translucent 96x96 frame outline + foot-anchor marker drawn over each
character, showing the proposed animation-frame overhead at a glance;
configurable camera zoom (-/= adjust, R reset); resolution switching
(keys 1-4 cycle 1280x720/1920x1080/2560x1440/3840x2160) plus F
(fullscreen) and B (borderless); and a basic placeholder HUD (resolution/
zoom/height/control readout, a static HP bar) on its own `CanvasLayer`.

**64px vs 72px comparison screenshots** were captured at both 1280x720
and 1920x1080 confirming: both heights render crisply with nearest-
neighbor filtering at both resolutions (no smoothing/shimmer); a 72px
character reads as a hair over two 32px tiles tall, 64px as almost
exactly two tiles; the width formula `round(height * 0.5)` keeps both
within the proposed 32-42px width band (36px at 72px height, 32px at
64px height).

**Sprite/animation spec for the art pipeline (ChatGPT handoff):**
* **Canvas:** every animation frame is drawn on a 96x96 transparent
  (RGBA) tile, regardless of character height (72px or 64px) -- the
  extra margin is overhead for weapon swings, capes, and vertical
  motion so frames never clip.
* **Foot anchor:** the character's feet sit 8px up from the bottom edge
  of the 96x96 frame (`FRAME_FOOT_MARGIN` in the test scene), leaving an
  8px margin below the feet for a shadow or ground-overlap. The
  anchor point itself (where the sprite's origin/pivot should be) is
  horizontally centered in the frame, at that 8px-above-bottom line.
* **Character proportions:** ~32-42px wide, 64px or 72px tall, at the
  canvas's native pixel scale (no scaling-to-fit expected from the art
  itself -- the engine applies camera zoom, not the sprite).
* **Equipment attachment:** 10 visible layers drawn in the order listed
  above (Head through Off-hand equipment); each equipped layer should
  align to the same 96x96 frame and foot anchor as the base body so
  layers composite without per-item offset tables. Rings/necklaces are
  never drawn.
* **Animation sheets:** one sheet per animation state per weapon-type
  family (per Suggested Godot Implementation's modular-layer approach --
  weapon swing animations belong to the weapon *type*, reused across
  every class that can wield it, not duplicated per class). Default
  playback rate 12-15 FPS. Required states per the existing animation-
  set note under Presentation & Art: idle, run, jump, attack (per weapon
  type), hurt, death, knockback reaction.
* **Transparency/filtering:** RGBA with a fully transparent background;
  art should be produced at native pixel resolution with hard pixel
  edges (no anti-aliased edges) since the engine applies nearest-
  neighbor filtering -- soft/AA edges from the art generator will look
  blurred rather than crisp once scaled.

**Technical concerns before finalizing the asset production pipeline:**
* The three conflicts in the audit above (camera zoom, body sizes,
  platform tile alignment) are unresolved by design -- they need an
  explicit decision (migrate existing gameplay to the new standard, or
  keep the new standard test-scene-only) before real character art
  actually gets dropped into `game_world.gd`, not before this handoff's
  own deliverables are satisfied.
* `canvas_items` stretch mode with `integer` scale mode means the window
  can only scale to whole-number multiples of some base presentation;
  at unusual window sizes this can letterbox more aggressively than
  `fractional` scaling would. Worth revisiting once real art makes
  letterboxing behavior visible rather than just placeholder rectangles.
* The 96x96 frame overhead (vs. a 64-72px character) means roughly a
  third to half of every frame's canvas is transparent padding -- fine
  for consistency and avoiding clipping, but worth the art generator
  knowing up front so it doesn't try to fill the whole canvas with the
  character.
* This handoff's own resolution/sprite numbers are explicitly provisional
  ("initial testing standards until we approve the visual results") --
  the real validation step is generating one actual ChatGPT character
  sheet against this spec and checking it against the test scene's
  frame/foot-anchor overlay before committing to a full asset pipeline.

**2026-12-06 Base Character Art Integration (preparation only -- no real
gameplay changed).** ChatGPT has begun production of male and female
character sprites. This pass prepares the project to receive that art;
it does **not** touch `game_world.gd`'s real camera zoom, `CombatBody2D`
collision sizing, `data/appearance.json`, or any combat mechanic --
those three conflicts from the 2026-12-04 audit above remain open and
unchanged pending explicit approval of rendered character tests, per
the project owner's instruction.

* **Asset convention** (`assets/characters/README.md`): base layers
  (body, face, eyes, hair_front, hair_back, clothing_default) live under
  `assets/characters/<male|female>/<64|72>/<layer>/<variant>/`, defaulting
  to a `default` variant folder. Equipment layers live under
  `assets/characters/equipment/<slot>/<item_id_or_weapon_category>/<height>/`
  and are shared across genders by default (one art pass, not a 2x
  gendered duplicate), with an optional `_female`/`_male` suffix folder
  as a precedence override when a slot genuinely needs gendered art.
  Weapon slots (`main_hand`/`off_hand`) are keyed by weapon *category*,
  matching the existing "swing animations belong to the weapon type, not
  the class" rule above. Frames are named `<state>_<NN>.png` (states:
  idle/run/jump/attack/hurt/death/knockback), with an optional
  `<state>_<NN>_facing_left.png` for equipment that can't be mirrored
  cleanly (see below). Placeholder directories for every combination
  already exist in the repo (empty, `.gitkeep`-only) so ChatGPT's output
  has an exact drop-in location per layer/gender/height.
* **`CharacterVisual` component** (`scripts/world/character_visual.gd`,
  `class_name CharacterVisual`, extends `Node2D`): a standalone,
  reusable modular renderer -- one `Sprite2D` child per layer in the
  locked draw order (hair_back, body, clothing_default, face, eyes, then
  the 10 equipment layers, then hair_front on top), each offset so the
  shared foot anchor lands at the approved (48, 88) point in the 96x96
  frame (horizontally centered, 8px up from the bottom). `configure()`
  takes gender, height (64/72), a per-base-layer variant dictionary, and
  a per-equipment-slot visual-id dictionary, and can be called any time
  (e.g. on gender/height toggle) without recreating the node. A single
  shared elapsed-time clock drives every layer's frame index, so cross-
  layer desync (one layer animating out of step with another) is
  structurally impossible rather than something to avoid by convention.
  `set_facing()` mirrors the whole node via `scale.x` by default; the two
  asymmetric layers (`main_hand`, `off_hand`) instead check for a
  dedicated `_facing_left` frame first and, if present, cancel the
  parent mirror just for that layer so pre-drawn left-facing weapon art
  isn't double-flipped. With no art on disk yet, every layer simply
  renders nothing (null texture, zero frame count) rather than erroring
  -- the component is safe to wire in immediately, before any real PNGs
  exist. Frames are loaded via `Image.load()` + `ImageTexture.
  create_from_image()` rather than `load()`/`ResourceLoader`, since raw
  PNGs dropped into `res://` at runtime have no `.import` sidecar yet;
  this means ChatGPT's output is picked up the moment it's saved into
  the right folder, with no manual editor import step required.
* **Visual calibration scene updated** (`scripts/world/
  visual_scale_test.gd`): both placeholder characters now own a
  `CharacterVisual` child, configured for male/female and the current
  64/72 height toggle; the old flat-color placeholder box automatically
  stops drawing the instant a real `body` texture is found, so no code
  change will be needed when art actually lands. Three independently
  toggleable debug overlays were added: **O** = 96x96 frame outline +
  foot-anchor dot (previously always-on, now toggleable); **K** =
  proportion/attachment guide (character-top line derived from the
  approved height + foot-margin numbers, plus a vertical center line --
  deliberately *not* inventing a per-item attachment-offset table, since
  the spec above is explicit that layers share one foot anchor with no
  per-item offsets); **L** = the real `CombatBody2D`-style collision
  rect, drawn from the same size formula used in `game_world.gd`,
  demonstrating that visual frame size and collision size are already
  independent values in this component (collision is visibly smaller
  than and decoupled from the 96x96 frame) without changing real
  gameplay's current coupling of the two. **M** toggles the controlled
  character's gender live. Resolution switching (keys 1-4, unchanged)
  was re-verified at 720p and 1080p with the new overlays and
  `CharacterVisual` wired in.
* **Headless tests** (`tests/run_tests.gd`): new `CharacterVisual`
  coverage -- draw order matches the approved layer list; every layer
  renders nothing gracefully with zero art on disk; a real frame loads
  once written; equipment correctly prefers a gendered override folder
  over the shared one when both exist; asymmetric layers fall back to
  geometric mirroring with no dedicated left art, and correctly switch
  to dedicated left-facing art (cancelling the mirror) when it exists.
  Full suite: 498 checks, 0 failed.
* **Still open, deliberately deferred:** the 2026-12-04 audit's three
  conflicts (real camera zoom 1.3x vs. the 1x standard; `CombatBody2D`/
  `data/appearance.json` body sizes smaller than 64-72px; platform tile
  alignment) are untouched. `CharacterVisual` is not yet wired into
  `game_world.gd`'s real combat bodies -- that integration, and any
  resulting resize of real collision/camera values, is a separate,
  explicitly-gated decision for once rendered character art has been
  reviewed and approved.

**2026-12-09 First real sprite art landed (preparation only -- still not
wired into real gameplay).** ChatGPT delivered Kael and Lyra's base
layers at `male/72` and `female/72`: `body` (skin/face/eyes, wearing a
basic default outfit baked in rather than bare skin -- see below),
`hair_front`, `hair_back`, `clothing_default`, one `idle_00.png` frame
each (no run/jump/attack/etc. yet, and no 2-4 frame idle loop yet --
every layer is a single static pose for now). Composited in the approved
draw order (hair_back, body, clothing_default, hair_front) outside the
engine to verify alignment before committing to folder placement, since
the files arrived unlabeled (no "male, hair_front, idle_00"-style names
as the production prompt asked for) -- hair_front/hair_back identity per
gender was inferred by trial composition, not read off a filename.
Confirmed correct: both composites read as a single coherent character
at the right foot anchor, with hair layering (front strand over the
forehead, back mass/ponytail behind) looking right. Two spec deviations,
neither blocking: (1) `body` actually has the default outfit painted
directly onto it rather than being bare skin with `clothing_default`
entirely independent -- `clothing_default` was still delivered as a
genuinely separate cutout of the same outfit, so draw order still works
today (the two copies of the outfit occupy the same pixels), but a
future armor layer replacing `clothing_default` would need to also fully
cover `body`'s baked-in version rather than there being nothing
underneath to begin with; (2) only one frame per layer, not the
requested idle loop, so there's no animation yet, just a static pose.
Placed at `assets/characters/<male|female>/72/<layer>/default/idle_00.png`
per the existing convention; the `eyes`/`face` placeholder folders left
over from before Phase 22's layer merge were deleted (stale, no longer
part of `BASE_LAYERS`). **Still not wired into `game_world.gd`'s real
combat bodies** -- that integration remains the explicitly-gated decision
noted above, pending the project owner actually seeing this in the
calibration scene/game and approving it.

**2026-12-09 Skeletal animation proof-of-concept (isolated, unreviewed --
NOT adopted, NOT wired into anything above).** Evaluating a second,
parallel character-rendering approach: Godot's native `Skeleton2D`/
`Bone2D`/`Sprite2D`/`AnimationPlayer`/`AnimationTree`, as an alternative
to `CharacterVisual`'s per-frame sprite-sheet compositing above. The
pitch: one static image per body part instead of per-frame art for every
piece of equipment in every state -- rotating a bone is the animation.
Built entirely under `scripts/experimental/` and `scenes/skeletal_poc.tscn`,
touching nothing else -- `CharacterVisual`, `CombatBody2D`, and
`game_world.gd` are completely untouched, per explicit instruction not to
replace the real renderer before this is reviewed.

`SkeletalCharacterPOC` (`scripts/experimental/skeletal_character_poc.gd`):
a 17-bone humanoid rig (hip root; spine->chest->neck->head; front/back
leg chains hip->upper_leg->lower_leg->foot; front/back arm chains
chest->upper_arm->lower_arm->hand), bones named by front/back (nearer/
farther from camera in this side view) rather than left/right so draw
order falls out of the name and survives mirroring for free. Bone
lengths sum to the project's established 72px character height, and the
root's origin is the foot/ground-contact point -- matching
`CharacterVisual`'s foot-anchor convention, not `CombatBody2D`'s own
collision-centered origin (those differ today; wiring this onto a real
`CombatBody2D` later would need the same offset `CharacterVisual` itself
would). Flat-color placeholder textures stand in for real art (none
exists for this pipeline yet). Equipment: `equip_weapon()`/
`equip_armor()` attach sprites to the right bones with z_index-driven
draw order (back limbs behind the torso, front limbs in front, main-hand
weapon frontmost); two-handed weapons clear the off-hand exactly like
`Combatant.equip()` already does (mirrored, not imported, to keep the
POC isolated); two one-handed weapons at once is dual wielding.
`set_facing()` mirrors the whole rig via `scale.x`, matching
`CharacterVisual`'s convention (and its same caveat: an asymmetric
weapon can look wrong geometrically mirrored). `AnimationPlayer` holds
idle/walk/run clips (hip bob, chest lean, leg/arm swing -- arms swing at
much smaller amplitude than legs, per "restrained" arm movement), blended
by an `AnimationTree` `AnimationNodeBlendSpace1D` on a single 0-2 speed
parameter. `scripts/experimental/skeletal_poc_demo.gd` +
`scenes/skeletal_poc.tscn` is an interactive demo (two rigs tinted to
stand in for Kael/Lyra, side by side, sharing the identical rig --
proving "one shared skeleton for both characters" directly): auto-cycles
idle->walk->run on its own, or A/D + Shift to walk/run manually, Tab to
switch which rig you're driving, number keys to toggle main-hand/off-hand/
two-handed weapons and chest/head armor on the controlled rig.

Verification done from this session: `tests/run_tests.gd` has non-visual
logic tests (bone hierarchy and lengths, equip/two-handed/dual-wield
rules, front/back z-ordering, facing mirror, speed clamping, animations
existing with real tracks) -- 696 checks, 0 failed. The demo scene was
also booted headlessly end to end (`godot --headless --path .
scenes/skeletal_poc.tscn --quit`) and exits cleanly. **What could not be
verified here: how it actually looks or animates.** This container has
no GPU/display, so no screenshot of this exists from this session --
unlike the static sprite-art integration above, which could be checked
with an off-engine Python/PIL composite, bone-driven animation is runtime
engine behavior that can't be faked that way. The project owner needs to
open `scenes/skeletal_poc.tscn` in the real editor (F6) to judge it.
One piece of headless-only noise, explained rather than hidden: running
under `--headless` prints repeated `ERROR: Condition "det == 0" is
true." (affine_invert)` once `Skeleton2D` nodes exist, reproduced down to
a two-line, art-free `Skeleton2D` + one `Bone2D` with nothing else in the
scene -- it's a known limitation of Godot's headless/no-GPU rendering
driver trying to allocate `Skeleton2D`'s internal bone-transform texture,
not a bug in this rig's construction or logic (the scene still builds,
runs a full frame, and exits 0; `scenes/game.tscn` and
`scenes/visual_scale_test.tscn`, which have no `Skeleton2D`, print none of
this). Expected to not appear under the real editor's GPU-backed
rendering driver, but that too is for the project owner to confirm.

A detailed art asset spec for this pipeline (10 static parts per
character instead of per-frame art, pixel dimensions, pivot coordinates,
overlap-at-joints requirements, equipment attachment points, and a
`assets/characters_skeletal/` folder structure kept separate from the
existing sprite-sheet convention) was written for ChatGPT but is **not
requested yet** -- no art should be commissioned for this until the
prototype itself is reviewed and approved.

**2026-12-11 Skeletal rig POC evaluated and rejected -- staying with
`CharacterVisual`'s frame-by-frame sprite-sheet pipeline (MapleStory-
style) for everyone.** A first real part delivery came back against the
prototype above (10 parts per character, correctly labeled and sized
this time) but assembled badly -- broken proportions, parts not actually
aligned to each other, and the same broken-face problem as before; the
delivery's own README admitted its pivots were nominal/unvalidated, not
measured off the art. While investigating that delivery, a genuine bug
in the prototype's own bone-chain math was also found and fixed (each
joint offset was using its own segment's length instead of its parent's,
putting the shoulder near the stomach and the knee one joint off) --
fixed and tested, but moot now given the decision below.

The deciding factor wasn't the art-quality problems above (those were
diagnosed as fixable with better pivots/extraction, not a dead end on
their own) -- it's that the project wants a wide variety of monsters and
creatures (slimes, wolves, boars, chickens, and more), and none of those
share the humanoid skeleton this POC built; each would need its own
rig built from scratch, with no equipment-slot problem to justify the
effort, since monsters don't equip gear. NPCs don't equip gear either,
so they were always going to be plain frames regardless. The one thing
skeletal rigging actually bought -- cutting down equipment-frame art for
Kael/Lyra's 14-slot/rarity/dual-wield gear system -- wasn't judged worth
being the odd rendering approach out among everything else in the game.
**Decision: frame-by-frame for every character, playable and NPC/monster
alike.** `scripts/experimental/skeletal_character_poc.gd`,
`skeletal_poc_demo.gd`, and `scenes/skeletal_poc.tscn` have been deleted,
along with their tests; `CharacterVisual` (see Art integration above)
remains the one and only character-rendering approach going forward.

**2026-12-18 Second mesh-rig POC round (isolated `claude/mesh-rig-poc`
branch, never merged) also evaluated and rejected -- frame-by-frame
reconfirmed as production approach.** A separate, more thorough attempt
than the one above: a full Bone2D skeleton driving weighted `Polygon2D`
meshes per body part, built on a real (not placeholder) mannequin art
kit, covering both a profile view and the actual gameplay three-quarter
view with all 8 real gameplay animations (idle/walk/run/jump/slide/
punch/one- and two-handed slash). Two real art skins were tested against
it (a segmented per-joint kit and, after diagnosing a double-outline
seam problem at every joint as inherent to segmented per-part art, a
second continuous-mesh kit skinning a single piece of art across two
bones at once), the latter reaching genuinely seamless deformation with
no tearing or pinching even at extreme poses. Despite that quality bar
being met on this test branch, the decision after this round of testing
is the same as 2026-12-11: **frame-by-frame remains the production
approach**, judged the most effective for the game. The
`claude/mesh-rig-poc` branch is left as-is (isolated, unmerged,
untouched production code) rather than deleted, in case it's useful
reference later; nothing on it affects `CharacterVisual` or any other
production system.

## Suggested Godot Implementation (handoff notes, not new design)

These are the incoming spec's own suggestions for how this should
eventually be structured in Godot -- useful context for whenever code
work on this scope actually starts, but **nothing below has been built,
and none of it should be treated as a commitment until that work begins
and the existing code is inspected against it.** Use data-driven
`Resource`s (or an equivalent) for all of the below, so balance changes
don't require rewriting systems.

| Suggested component | Responsibility |
|---|---|
| JobDefinition | Base class, archetype/specialization/mastery path, promotion levels, passives, dual-wield permission, talent references |
| ItemDefinition / Equipment | Slot, handedness, armor/weapon type, stats, visual layer, ammo compatibility |
| CharacterStats | Aggregates base + equipment + talent + status modifiers and caps |
| AbilityDefinition | Cost, cooldown, charges, cast timing, coefficients, equipment requirements, effects |
| CombatResolver | Damage, crit, defense, avoidance, immunity, healing, hit reactions |
| AttackController | Weapon timers, main/off-hand sequencing, animation events |
| StatusController | Duration, source tracking, ticking, stack modes, immunity, cleanse |
| EncounterController | Shared combat state, incoming-hit timeout, boss lock, battle-res availability |
| ThreatController | Per-enemy targeting, threat, taunt, leash/reset |
| PartyController | Two members, active-control switching, AI commands, KO/revival |
| SaveManager | Zone autosave, sanctuary checkpoints, reload |
| SpriteEquipmentRenderer | Modular visual equipment, pose-dependent layers, weapon animation families |

Suggested build order, whenever this starts: data schema + stats/
equipment validation first; then core damage and attack scheduling;
then abilities/resources/defenses/statuses; then enemy and party
behavior; then boss state and save/revival; UI and art hooks last. Keep
every still-undecided number configurable rather than hardcoding a
guess.

**Minimum acceptance tests to design code against, once this is built:**
1. Cleric can equip a polearm and heavy armor; Knight can equip cloth and
   a rifle. Shield Bash is disabled without a shield. Ring/neck never
   change the sprite; belt does.
2. Fencer/Outlaw can dual wield; Ninja cannot. A two-handed weapon blocks
   equipping a second weapon. A Fencer dagger-dependent skill is disabled
   with an incompatible off-hand.
3. A dagger at +25% attack speed attacks every 0.4s. A sword+dagger
   dual-wield cycle is 1s, with independent crits and 75% off-hand
   damage.
4. Passive mitigation never exceeds 80%; explicit immunity yields zero
   damage. Passive block/dodge each cap at 30%. Avoided hits never invoke
   the minimum-1-damage rule.
5. Mana regenerates at the approved rates; basic attacks are always free;
   the offensive filler ability has no cooldown but real cast/mana
   restrictions; no heal exists with zero cooldown. Potions use
   independent 10-second timers.
6. DoT refresh/stack behavior is correct; poison and disease are
   mechanically identical; ticks never trigger invincibility. Boss hard
   CC still contributes to the stagger meter where configured.
7. Regular engagement exits after 5 seconds without a hit taken; an
   active boss fight stays combat-locked even through extended avoidance.
   No fast regen or battle-res refresh mid-boss.
8. A KO switches control to the living member; standard resurrection is
   unavailable in combat; Cleric Battle Resurrection is usable once per
   encounter. Both party members down reloads the latest checkpoint. Zone
   transitions autosave.

## Resolved

* **One-handed slash animation group approved and wired; Wand given a
  projectile basic attack (2026-12-18), ahead of the still-unreceived
  weapon-category reorganization doc flagged 2026-12-15 below -- explicit
  user direction to wire these five now rather than keep holding off.**
  `attack_slash1h` (drawn and grip-calibrated for both skins already) is
  now a second approved `attack_group`, `"slash1h"`: `data/weapons.json`'s
  `dagger`, `one_handed_sword`, `one_handed_axe`, and `mace` entries all
  carry `"attack_group": "slash1h"`, and `CharacterVisual.
  trigger_basic_attack("slash1h")` resolves to the new
  `trigger_slash1h_attack()` (a single swing, no left/right alternation
  like Fist Weapons since only one grip-calibrated animation exists).
  Wand took a different path instead of a new animation group -- no cast-
  pose art exists for it yet, and "releases a projectile" is a gameplay
  mechanic, not just a sprite swap: its weapon-category entry instead
  carries a new boolean field, `"projectile": true`. `CombatBody2D.
  _perform_attack()` checks the attacker's main-hand weapon category for
  it and, when set, spawns a `Projectile2D` (new world script) instead of
  the usual instant hitbox -- a small placeholder-drawn Area2D that
  actually travels in `facing` at a fixed speed and resolves the hit (or
  heal) the moment it touches a valid target, through the same
  `CombatMath`/`CombatBody2D.receive_hit()` entry points the instant
  hitbox uses, then frees itself (single target, no pierce/AoE); it also
  frees itself after travelling the skill's own range so it can never
  outlive the attack. This generalizes to any future weapon category that
  wants the same traveling-bolt treatment, not just Wand. Still not wired
  to real combat for the *character sprite* side -- `CharacterVisual`
  itself remains unreachable from `Combatant`/`CombatBody2D` in actual
  gameplay (only the calibration scene calls `trigger_basic_attack()`),
  though `_perform_attack()`'s own hit-resolution (the mechanical half)
  has used weapon-category basic attacks for a long time already. 17
  categories remain with no animation group and no special mechanic.
* **Fist Weapons' basic attack alternates right punch and left hook; its
  weapon category now carries the first approved
  `attack_group` (2026-12-14).** The left hook delivery landed as
  `attack_left` (same art/grip/test pipeline as every other animation
  group) alongside the existing punch (`attack`); `CharacterVisual.
  trigger_fist_attack()` alternates the two on each call (mashable, not
  a strict combo), and `data/weapons.json`'s `fist_weapons` entry now
  carries `"attack_group": "fist"` -- the first entry in the "Weapon-
  category -> attack animation grouping" plan below to actually get
  recorded, since it's the first (and so far only) animation group to be
  produced and approved. `CharacterVisual.trigger_basic_attack(
  attack_group)` is the real lookup target: it resolves `"fist"` to
  `trigger_fist_attack()` and is a no-op for every other value, since no
  other category has an approved group yet. Still not wired to real
  combat -- `CombatBody2D`/`Enemy2D` still render flat placeholder rects,
  and nothing in `Combatant` calls `trigger_basic_attack()` yet; see the
  open question below for the rest of the 24 categories.
* **Talent Points renamed Ability Points; ability design moves to flat
  MapleStory-style spending with evolving signature/core abilities
  instead of 50 bespoke branching trees (2026-12-12).** See Classes &
  Progression for the full writeup (slot evolution example: Warrior's
  "Heroic Strike" -> Shield Master's "Shield Slam" -> Sentinel's "Aegis
  Slam"), passive stat-point sinks, and the flat `+`-button spend-menu
  UI replacing any branching tree diagram. Per-ability/per-rank content
  is still undesigned; whether evolving an ability requires maxing the
  previous tier first is still open. `TalentScreen` and
  `data/classes.json` predate this and haven't been touched yet.
* **Scope pivot: real-time MapleStory-style side-scrolling platformer.**
  Both the idle/auto-battler and the turn-based JRPG designs are fully
  retired. See the top of this document.
* **Combat is real-time**, not turn-based: mashable basic attack, skills
  on cooldown + MP, no battle-screen separation from exploration.
* **No portals** -- zones connect at map edges, plus diegetic feature
  transitions (caves, doors) with potentially multiple entrances/exits.
* **The cast is exactly two, permanently: a player-created character plus
  one fixed story companion** -- not a recruit pool, not an ensemble of
  five, no main-protagonist ambiguity (the companion is explicitly who
  the story is about). No guest party slots either; two is the whole
  party for the whole game. A single non-combat loot-collecting follower
  pet exists instead (MapleStory pickup-pet style) -- see Follower.
* **Either character can be any class/path, freely and freely re-chosen
  later** (see full respec) -- the companion's identity is fixed, their
  build isn't.
* **You control one of your two party members at a time, swappable
  outside combat only, locked for the duration of a fight;** when your
  controlled member dies, control automatically passes to the survivor.
* **Companions**: a smart default decision tree (optionally player-
  tunable via a tactic editor, with Engage/Assist/Defend/Recall/Hold
  Position as the always-available simple layer underneath it) for
  combat, a distance-based teleport leash plus death-zone immunity for
  traversal, and reduced AoE damage as an explicitly-temporary balancing
  crutch.
* **Respec is gated to select safe locations ("towns")**, not usable
  mid-exploration or mid-combat; ordinary talent-point spending as you
  level up remains unrestricted. A mid-combat class-swap idea was
  considered and dropped as unneeded complexity.
* **Five base classes, each branching into three named specialization
  paths (15 total), each with its own level-40 and level-70 ascended
  specialization (50 named specializations overall).** Base class spans
  levels 1-9; path pick at level 10; no further fork within a path
  afterward -- see Classes & Progression's full table. "Job" is now
  called "Specialization" in player-facing text (V1.1 handoff, pure
  rename).
* **Level cap 100, talent points 10/30/30/30 across four tiers
  (unlocking at 10/40/70), and the gold switching-fee formula are all
  now approved and locked** (V1.1 handoff) -- not just a placeholder the
  code happened to already match. 15 named/saved talent loadouts per
  character exist as a concept; activating one costs the same switching
  fee as a full respec and requires the same town NPC.
* **No guild management.** Themed "Hunter's Guild"-style factions exist
  to join for flavor/story, never to run.
* **No more character creation.** Your own character is one of two fixed
  presets (Kael/male, Lyra/female -- `CharacterSelectScreen`, Phase 21),
  each with a preset name and fixed hair/body-type appearance; you still
  freely choose a starting class. No real art exists yet, so only body
  type has a visible effect right now (it resizes the placeholder rect);
  hair is a stored choice waiting on art. Eye/face appearance was removed
  entirely (Phase 22) once `CharacterVisual` merged them into one `body`
  render layer -- nothing ever varied them independently once appearance
  stopped being customizable. Shown once, on a fresh game with no save;
  the fixed companion skips it entirely (see The Cast).
* **Any class can equip any weapon/armor type**, with dual wield as the
  sole universal-access exception (only specific Rogue paths qualify).
  13 equipment slots plus up to one class-specific specialty slot, 14
  per character -- all stat-only now (see Skins & Visual Identity):
  equipping something never changes how the character looks.
* **Appearance is driven entirely by Skins** (2026-12-11), not equipped
  gear -- one complete flattened sprite set per skin, unlocked via
  quests/achievements/specialization milestones, player-selected
  independent of stats. Replaces the modular equipment-layer rendering
  approach and the skeletal-rig POC, both abandoned. See Skins & Visual
  Identity.
* **Basic attacks are always free**, scale off weapon base interval and
  attack-speed bonus, and dual wield has an explicit interval/damage-
  split formula (+25% innate speed, 100%/75% main/off-hand damage).
* **Damage/defense/healing use explicit formulas**: attack-stat
  coefficients for raw damage, a diminishing-returns defense formula
  capped at 80% passive mitigation, a flat 5%/1.50x base crit, minimum 1
  damage on a successful hit, and healing that scales off MATK and
  ignores target defense.
* **Regular combat auto-exits 5 seconds after your last hit taken**
  (supersedes an earlier "must defeat or escape everyone" rule); boss
  fights stay combat-locked for the whole encounter regardless.
* **Death/save rules**: autosave on zone transition, a sanctuary save
  point before bosses, reload-on-full-party-wipe, three resurrection
  methods (item/standard spell/Cleric-exclusive once-per-encounter battle
  res) with no corpse run or XP-loss penalty.
* **Active defense caps**: passive block/dodge/parry each cap at 30%
  independently; ~1 second of post-hit invincibility; knockback
  resistance is a class property, not an armor one.
* **Status effects are fully data-driven** across DoT/Control/Debuff/
  Buff/Cleanse categories, with a shared stacking/duration/cleanse model
  (see Status Effects' full table).
* **Shared party XP pool** (both members always gain the same amount,
  never split), an approved XP-milestone-to-100 curve plus a monster-
  level-vs-party-level XP multiplier table, and an approved six-stat
  natural growth formula with per-class and per-path modifiers --
  replacing the earlier flat-linear/+2%-per-level placeholders. See
  Experience and Leveling and Character Statistics & Movement.
* **Equipment rarity (five tiers, Mythic explicitly removed), armor sets
  (2/4/6 thresholds on six core slots plus an independent ring set), a
  guaranteed-success +1-+10 enhancement system, and the weapon-power/
  armor-share numerical budgets are all approved**, as is the four-
  crafter capital-services structure (shared rank titles, independent
  per-crafter progress, no alchemy/mining/fishing/gathering). See
  Equipment Economy, Rarity, and Crafting. A further armor/accessory/
  off-hand numbers proposal and detailed survival-arena design are
  explicitly *not* part of this -- see that section's own callouts.
* **Enemy balance has approved TTK/hit-percentage targets per enemy
  category and a locked defense formula** `K(L) = 30 + 4*L + 0.12*L*L`
  (attacker level), replacing the old `40 + 8*level` placeholder in
  `CombatMath`. Enemy stats stay fixed to region/encounter, never
  dynamically rescaled to the player. See Combat's new "Enemy balance
  targets" subsection.
* **Skeleton/shared-rig animation reuse was tried a second time (2026-
  12-12) and rejected again, now with direct evidence, not just the
  earlier Skeleton2D POC's abstract "Frankenstein" complaint.** The
  actual approved Kael/Lyra idle_00 art was cut into 6 rigid parts
  (head+hair, torso, two arms, two legs) and driven by one shared pivot
  rig + one procedural idle/walk motion, on an isolated `claude/
  skeleton-rig-poc` branch (never merged). Result: clean at small
  rotations (idle sway, a normal walk cycle), but visibly seamed/gapped
  at the joints under larger rotations, because a flattened single-pose
  frame never drew the art that would sit *behind* a limb once it moves
  away from its original position -- there's nothing to reveal but
  transparency. Decision: keep the flat-per-skin-per-frame Skins system;
  the mitigation is production process, not engine architecture --
  getting fast/effective at generating full frame sets directly (the
  user's own art pipeline, informally "ChatGPT"/"Chad"), not an in-
  engine rig. Palette-swap recolors (zero new frames) remain a valid
  separate lever for skins that are pure color variants of existing art.

## December 12, 2026 design update (handoff notes -- not yet implemented)

Received as a Word doc from the user ("Claude implementation handoff --
Design consolidation"), covering ChatGPT/project-owner story and
gameplay-rules decisions made outside this repo. Per the user: **record
this as notes only; do not build any of it yet.** Nothing below has been
touched in code or data. Treat this as a consolidation of decisions, not
a replacement for the rest of this document -- where it conflicts with
an already-**Resolved** item above, this is the newer call; where it's
silent, the existing document still stands.

Division of responsibilities per the handoff: ChatGPT and the project
owner own narrative, quest chains, story progression, intended
difficulty, worldbuilding, gameplay rules, and equipment design. Claude
owns Godot implementation, technical architecture, enemy proposals, and
numerical enemy balance/testing. Map layout and art production are
separate workstreams.

### 1. Story and world foundations

**Protagonists.** Fixed character selection only: male Rengar or female
Serena, both called "Ren" in dialogue -- no custom naming or appearance
creation. Eliara ("Ellie") is the female companion, initially a Priest.
The main story primarily follows her journey; Ren accompanies and
protects her.

**Opening premise.** Ren is a guild adventurer on a *temporary contract*
sent to Littlewood to resolve local requests -- not an inherited
guardian/permanent town-protector. Ren wakes at the inn after character
select, descends, and takes local jobs from the mayor and merchants.
Once the contract's complete, Ren is free to leave.

**Eliara and the Calamity.** Centuries ago a catastrophic chain of
natural disasters devastated civilization; humanity is only now
approaching pre-Calamity development levels. Major historical sites
leave impressions Eliara experiences as visions (not limited to ruins).
The first ruin overwhelms her and knocks her unconscious. Open: the
Calamity's underlying cause, exact vision mechanics, her personal
history.

Ren first meets Eliara in Littlewood; she claims to be on pilgrimage to
nearby ruins -- reserved, not obviously deceptive. Later Ren finds her
unconscious, brings her to the clinic, and eventually takes a paid
escort contract to the capital. Through several capital missions she
watches Ren help people, builds trust, and asks Ren to stay with her for
the rest of the journey. At the second historical site she starts
explaining her visions.

**Narrative expansion.** Anime-style story arcs alongside the central
plot; local/regional arcs can have fully independent conflicts,
characters, and resolutions -- not everything has to tie back to the
Calamity. New arcs can continue after the main story ends. Regions may
draw on real-world cultures/mythology without rigid biome-based naming
or fixed world boundaries.

**Wolf pup.** At the first ruin, a mysterious baby wolf/dog guards
unconscious Eliara, growling when Ren approaches; Eliara doesn't know
where it came from. Origin and protective instinct are future story
mysteries. It becomes the **first gathering pet** (auto-collects drops
for convenience) -- it is explicitly not a combat party member. Open:
exact unlock moment, collection radius, skin/interface. Gathering pets
stay a separate concept from Beast Tamer combat companions.

### 2. Littlewood quest implementation

Littlewood is a small starter-island settlement, not a major hub:
inn/tavern, clinic, general merchant (basic HP/MP potions), storage, and
a possible return fast-travel. No alchemist, specialized crafters,
enhancement, class trainers, or arena. Encounter order: Slimes ->
Spitting Toads -> Young Wild Boars -> a separate ruins load zone.

**Local assignments -- 10 quest concepts:**

| ID / giver | Objective | Prerequisite |
|---|---|---|
| LW-001 Mayor | Kill Slimes | Opening mayor dialogue |
| LW-002 Merchant | Collect Slime Balls | Opening |
| LW-003 Clinic | Collect Slime Balls | Opening |
| LW-004 Clinic | Buy potions with own gold; deliver | LW-003; see note below |
| LW-005 Mayor | Kill Spitting Toads | LW-001 |
| LW-006 Clinic | Collect Toad Eyes | LW-004 |
| LW-007 Merchant | Collect 1 Water Pearl | LW-002 |
| LW-008 Merchant | Collect Leather | LW-007 |
| LW-009 Merchant | Collect Boar Tusks | LW-007 or LW-008; TBD |
| LW-010 Mayor | Kill Young Wild Boars; check on Eliara | LW-005 |

Individual NPC chains unlock immediately when their predecessor is
turned in; the mayor can offer the toad quest while clinic potion
delivery is still pending. An earlier suggestion required all three
slime quests before potion delivery unlocked -- the latest
independent-chain direction suggests clinic-predecessor-alone is enough,
but this needs verifying before enforcing either way. Boar collection
quests may unlock together; exact order undecided. Quantities other than
"1 Water Pearl" are unapproved.

**Potion purchase tutorial.** The player actually buys the requested
potions from the merchant (not a special order token or free handout).
Clinic reimburses the purchase price plus 10% and awards small XP.
Ensure earlier quest rewards cover the purchase. Open: potion
type/quantity, rounding, and how pre-owned potions are handled.

**Story quest concepts -- 5:** opening assignment; meet the visiting
pilgrim; rescue Eliara and bring her to the clinic; accept escort and
travel to the capital; report to the guild. Working total roster: 15
concepts (10 local + 5 story) -- no fixed 20-quest requirement. More
recovery quests may be added, but current local assignments happen
*before* the recovery phase in the intended progression.

### 3. Quest state and enemy behavior

**Rescue and sequencing.** The mayor asks Ren to check on the visiting
Priest out of curiosity, as part of the final boar assignment -- not a
general "go investigate the ruins" prompt. The earlier natural-discovery
route still works too: exploring past the boars after meeting Eliara in
town can trigger the rescue before that assignment finishes. Implement a
single rescue event and skip the redundant "check on Eliara" objective if
she's already been rescued -- don't auto-complete other outstanding jobs.
Open: exact gating of early discovery vs. requiring all local jobs first.

After Eliara wakes up she's still recovering; extra recovery-phase
quests aren't designed yet. The escort request follows recovery. Ren
turns in the Littlewood contract at capital guild HQ. Do **not** require
level 10 before leaving the island -- the guild turn-in itself is the
intended milestone.

**Enemy roster and drops (Littlewood -- only these three):**

| Enemy | Attack / defense | Primary / secondary loot |
|---|---|---|
| Slime | Jumping tackle; physical / DEF | Slime Ball; chance of basic health potion |
| Spitting Toad | Water Ball projectile; magical / MDEF | Toad Eye (alchemy); Water Pearl (valuable sale + jewelry) |
| Young Wild Boar | Charge; physical / DEF | Leather; Boar Tusk (vendor-only) |

Toad stays low with small hops, easy to melee. Slimes and toads are very
easy; boars introduce charge attacks. No Slime Residue or Toad
Secretion. Primary and secondary drops can coexist; exact rates/
quantities are balancing work. Keep Leather generic. No universal
contact damage -- classify damage by the actual attack.

**Loot and economy.** Every enemy drops gold based on *enemy* level, not
player level; early mobs drop very little, scaling up with enemy level.
The earlier illustrative formula `max(1, floor(0.1 x level^1.8))` is
**not approved**. Balance alongside shop/crafting/enhancement costs.
Vendor-only items exist; gems and pearls should be valuable to sell
while also being useful for (including high-end) jewelry crafting.

**Quest implementation tests (for whenever this gets built):** verify
separate item turn-ins consume correct quantities with no double-credit
from one stack; decide whether pre-owned materials count toward a
collection quest (recommended: yes); test early rescue, late rescue,
re-entry/save-load, simultaneous quest progress, potion reimbursement,
and the minimum-XP path. Avoid RNG making required rare-drop quests
tedious -- exact mitigation still open.

### 4. XP, advancement, and hub systems

**Quest-driven leveling.** Target at least 80% of required
progression XP from quests (85/15 is an illustrative baseline, not a
fixed rule). Significant kill/collection quests award substantial XP;
simple conversations and short local delivery/purchase quests award
little; major milestones award much more. Grinding stays optional --
extra kills give additional XP on top.

Formally: let `T` = cumulative XP required to reach level 10, `K` =
guaranteed XP from the *minimum required* extermination kills, `Q` = sum
of required quest XP. Design so `Q + K >= T` and `Q / (Q + K) >= 0.80`.
Extra collection kills, optional quests, and grinding don't count toward
`K`. Tune the baseline path to hit level 10 right at the guild turn-in,
with pre-turn-in XP below `T`. If `K` runs too high, adjust enemy XP or
kill counts. (Existing XP table needs to be pulled from the live
implementation before assigning real numbers -- none are available in
this handoff.)

Previously approved approximate cumulative pacing: level 10 = 1.5h; 40 =
17.3h; 70 = 62.3h; 100 = 182.3h. Party XP is shared even during story
separation. Jungle region target is roughly level 20 without mandatory
grinding.

**Class advancement.** At the capital, visit a class upgrader to learn
the first specialization and talent tree. Levels/XP keep accruing if the
player exceeds the advancement threshold first -- bank talent points
until the upgrade, never lose points or XP. Existing stage-specific
trees and point restrictions at 10/40/70 remain; reconcile the old
automatic-ascension rule against this new trainer-gated requirement
(later-trainer behavior isn't specified yet). Whether base-tree points
can be spent before the upgrade needs confirming.

**Capital and ongoing content.** First main capital is Roman-inspired
with original fictional architecture (not replicas of real protected
monuments): guild HQ, specialized crafting services, class trainers,
arena, storage, travel services. Modular districts and reserved
connections support future expansion; more hub capitals are possible.
Guild continuously generates optional quests scaled to player level and
unlocked/visited regions, potentially with special crafting materials.

Survival arena available early at the capital, always scaled to current
player level -- replayable waves for casual combat, not mandatory story
progression. Wave scaling, reward rules, entry restrictions all open.
Fast travel is meant to be convenient; discovery-based activation is
proposed but not finalized.

### 5. Equipment and crafting revision

**Equipment direction.** Remove the mechanical light/medium/heavy armor
categories in favor of interchangeable slot-based gear. Cloth/leather/
plate become visual/material themes only -- all classes can equip any
armor. Preserve weapon-specific ability requirements and the existing
dual-wield exceptions. No STR/DEX/INT intermediary attributes in this
simplified direction.

| Stat | Purpose |
|---|---|
| HP / MP | Maximum health / mana |
| Attack / Defense | Physical offense / mitigation |
| Magic Attack / Magic Defense | Magical offense (healing scaling TBD) / mitigation |
| Crit | Flat numerical stat, converted to crit chance |
| Haste | Flat numerical stat, converted to attack speed (tentative) |
| Cooldown | Flat numerical stat, converted to cooldown reduction |

No ordinary gear rolls for crit damage, evasion, block chance, casting
speed, or direct percentage Crit/Haste/Cooldown -- those percentage
boosts stay class/talent-only. HP/MP regen gear stats undecided; don't
touch existing passive regen yet. Keep gear interesting through flat
stats, randomized bonuses, sets, enhancement, unique effects, and
appearance.

**Revised NPC responsibilities:**

| NPC | Scope |
|---|---|
| Outfitter | All wearable gear except weapons; confirm jewelry ownership explicitly |
| Blacksmith | All melee weapons and shields |
| Fletcher | All ranged weapons incl. bows/firearms; ammo equipment where applicable |
| Alchemist | Potions and consumables |

No mining, herbalism, or fatigue system -- materials come from combat
and quests. Retain independent NPC advancement via material-collection
quests, ten ranks, each unlocking a ten-level recipe band: Apprentice,
Journeyman, Adept, Expert, Artisan, Master, Grandmaster, Master Artisan,
Highmaster, Legendary.

Retain Common/Uncommon/Rare/Epic/Legendary. Sets on Epic/Legendary, six
core armor slots with 2/4/6 bonuses; optional two-ring sets. Handcrafted
templates with randomized attributes, no rerolling or sockets.
Enhancement +1 to +10, 100% success, +5% additive base stats per level,
gold/material costs scaled to crafter rank. Dismantle returns 50%
enhancement materials, not gold. Unique effects unchanged. Best gear
primarily from combat; Legendary recipes unlock at NPCs using rare boss
materials.

### 6. Combat stat conversion

**Approved Crit behavior.** Universal 5% base critical chance, no
innate class-specific bonus -- specializations gain extra chance only
through selected talents. Equipment grants flat Crit only. Character
level must never reduce effective Crit. Diminishing returns apply solely
to the total numerical Crit stat; direct percentage talent bonuses are
separate and must not bend the rating curve. The first +5% should be
easy; exceeding 40% total from base + gear should be very hard. No hard
cap chosen yet.

`Effective Crit chance = 5% + f(total numerical Crit) + direct talent
percentage bonuses`. Flat Crit from any permitted source feeds `f`;
percentage talent bonuses don't. Final probability must stay in
[0,100%]; the gameplay cap and base crit-damage multiplier are pending.

**Proposed tuning curve -- not finalized:**

| Total Crit | Converted bonus | Base + gear |
|---|---|---|
| 0 | 0% | 5% |
| 25 | 5% | 10% |
| 75 | 10% | 15% |
| 175 | 15% | 20% |
| 375 | 20% | 25% |
| 775 | 25% | 30% |
| 1575 | 30% | 35% |
| 3175 | 35% | 40% |
| 6375 | 40% | 45% |
| 12775 | 45% | 50% |

Candidate piecewise curve: the first 5 percentage points cost 5 Crit per
point, doubling the marginal cost every additional 5 points. Example: at
375 Crit the converted bonus is 20%; adding 100 more gives +1.25
percentage points, regardless of whether a talent separately adds 15%
flat. Treat this whole curve as a configurable proposal, not a locked
balance contract.

**UI and tests (for whenever this gets built).** Equipment labels show
Crit/Haste/Cooldown as numerical values; the character sheet shows
effective percentages and explains diminishing returns with no
level-based degradation. Test identical rating-conversion math across
levels and across characters with different direct talent bonuses.
Haste and Cooldown may use independent curves; attack-speed limits,
cooldown floor, and talent interactions all remain undecided. Do not
introduce casting-speed or critical-damage affixes.

### 7. Jungle reference and pending decisions

The separately-uploaded `guildbound_jungle_biome_creatures.txt`
(December 11 discussion) is an explicitly **provisional** creature/biome
reference, not an approved implementation spec. Region/area names are
not a priority. This is the first major region after the capital,
roughly levels 10-20.

| Working area | Reference content (unapproved) |
|---|---|
| Farmland Fringe | Safe farmland transition |
| Thornback Brush | Boars, piglets, young tiger and cheetah |
| Greenhollow Outpost | Frontier settlement; local quests |
| The Thicker Green | Alpha Boars, Pit Vipers, Dart Frogs |
| Optional cave | Bats, Golems; ore from monsters |
| Mossgate Checkpoint | Basic vendor and fast travel |
| Canopy Deep | Adult cats and gorillas |
| Kongara's Hollow | Gorilla King boss dungeon |
| Tidewatch | Fishing/port village; possible future dinosaur island |

Review naming/material consistency against "Young Wild Boar" and generic
"Leather" before adopting anything here -- none of these area names are
automatically locked in just because they're in the reference. Quest
design and narrative motivation for this region are still missing. Don't
require extra grinding to reach the regional target, and don't make
ordinary enemies excessively durable just because they're in a deeper
area.

**Open items before any of this gets final-implemented:**

* Retrieve the actual cumulative XP and enemy XP tables; tune quest
  quantities, rewards, and the gold curve.
* Resolve independent-chain prerequisites, rare-drop quest behavior, and
  early-rescue gating.
* Write final dialogue, recovery quests, the capital trust arc, and the
  second vision.
* Finalize rating formulas, equipment budgets, the crit multiplier,
  Haste/Cooldown caps, and regeneration.
* Confirm jewelry ownership, trainer behavior at later thresholds, and
  the full weapon-category changes against the rest of this document.
* Review the jungle roster, levels, materials, quests, and boss
  independently before approving any of it.

Per the handoff's own notes: this does not verify the live repository,
prior delivery history, exact XP thresholds, or the current
implementation -- proposed IDs/titles are organizational placeholders
only, and nothing here overwrites already-**Resolved** work above just
because it isn't repeated in this section.

## Open questions / not decided yet

* World/zone structure beyond "MapleStory-style maps, no portals": how
  many zones, how they're paced, what traversal actually looks like map
  to map.
* How hair/body-type choices actually render once real art exists (right
  now they're flat colored rects with body type as the only one that
  changes anything visible).
* Exact abilities for all 50 named specializations -- only the names,
  the rough thematic status-effect lean per path, and (as of 2026-12-12)
  the overall *shape* of how they're spent/evolved are set (see Classes
  & Progression's ability design model and the Resolved log); the actual
  per-path ability kits, their per-rank effects beyond "+damage," and the
  passive stat-sink lines are not designed yet.
* Specialty-slot branch coverage (is it really every class, what exactly
  "arcane focus" does for Mage) and cross-class ammo validation for
  ranged weapons outside Hunter/Rogue.
* Exact flat affix/attribute ranges (as opposed to the approved
  percentage-point secondary-stat ranges), per-slot roll weighting, the
  duplicate-roll rule, aggregate attack-speed cap, off-hand focus-item
  combination rules, and weapon-damage attribution for dual wield
  (avoiding double-counting both weapons' attack power into one strike)
  -- see Equipment Economy, Rarity, and Crafting.
* Enemy mitigation cap; crit-damage cap; rounding policy for damage (the
  K constant itself is now locked -- see Combat's Damage, defense, and
  healing).
* Attack-speed cap; active-block damage reduction amount; dodge
  duration/cooldown; input bindings for dodge/block/parry; the full
  parry-compatible weapon list; how multiple avoidance rolls combine when
  more than one is available on the same hit.
* Base-job (pre-level-10) knockback-resistance values.
* Exact stagger-meter buildup values and any per-encounter exceptions;
  specific CC-immunity lists per boss; any diminishing-returns formula
  for repeated CC.
* Detailed companion AI decision tree beyond the five named commands; how
  deep the optional tactic editor goes (full condition/priority authoring
  like the old gambit system, or something lighter); companion threat/
  targeting scope and retreat/pathfinding behavior; how "reduced AoE
  damage while AI-controlled" interacts with the 80% passive-mitigation
  cap.
* Companion traversal specifics: how far is "too far" before the
  teleport-leash kicks in, and how aggressively the companion attempts
  real platforming before giving up and waiting to teleport.
* Resurrection restoration amounts, spell mana costs, cast times,
  interrupted-cast handling, which Cleric promotions unlock which
  resurrection method, and whether Battle Resurrection's charge is
  party-wide or per-caster with two Clerics. Full HP/MP restore at a
  sanctuary is proposed, not locked.
* Faction ("Hunter's Guild") specifics: how many, what joining grants,
  exclusivity.
* **Weapon-category -> attack animation grouping** (2026-12-12, raised
  testing the weapon grips POC): the existing `attack_00-04` frames are
  specifically a punch -- fine for Fist Weapons, wrong for anything
  bladed/pole/ranged. Different weapon categories need visibly different
  swing/stab/draw animations, but many categories can plausibly *share*
  one (e.g. Crossbow/Rifle as one aim-and-shoot animation; Polearm/Two-
  Handed Axe/Warhammer as one long-handle two-handed swing), which keeps
  this from being 24 separate animations. Plan: produce and approve one
  test animation at a time (reusing the locked-reference production
  process from Skins & Visual Identity, hand not drawn holding a visible
  weapon -- WeaponVisual supplies that separately), decide which of the
  24 `data/weapons.json` categories classify into that animation's group
  as each one lands, and record the mapping as a new field on each
  `weapon_categories` entry once the first group is approved. No engine
  work blocks this -- `CharacterVisual`/`WeaponVisual` already key off
  whatever state name is active, so a new animation group is just a new
  state name (`attack_<group>`) plus its own `grip.json` entries; the one
  real code gap is the lookup from an equipped weapon's category to which
  `attack_<group>` state to play, not yet wired to anything.
  **Ranged resolved (2026-12-12), kept deliberately simple**: no second
  grip/muzzle point needed. Bow: ammo just appears in the hand on the
  draw-back frame, at the same single grip point the bow itself uses --
  not a real nocked-arrow-released-as-a-projectile-from-a-separate-point
  simulation. Gun: a quick two-beat hand-raise "reload" flourish, same
  single-grip-point approach, no separate muzzle point either.
  **Fist Weapons resolved (2026-12-14/15), first group recorded**: see
  Resolved above -- `fist_weapons` and `claws` both carry
  `"attack_group": "fist"` in `data/weapons.json` (claws confirmed
  2026-12-15 as sharing it rather than getting its own animation), and
  `CharacterVisual.trigger_basic_attack(attack_group)` is the lookup
  function the plan above called for, resolving `"fist"` to
  `trigger_fist_attack()`'s alternating right punch/left hook.
  **One-handed slash resolved (2026-12-18)**: see Resolved above --
  `dagger`/`one_handed_sword`/`one_handed_axe`/`mace` now share
  `"attack_group": "slash1h"`, and Wand instead got a `"projectile": true`
  flag plus a real `Projectile2D` mechanic rather than an animation
  group, since no cast-pose art exists for it. Still open: the remaining
  17 categories' animation/grouping decisions (and whether any of them
  also want the projectile treatment instead), and the actual equipped-
  weapon -> `trigger_basic_attack()` call site, since `Combatant`/
  `CombatBody2D` still aren't wired to `CharacterVisual` in real gameplay
  (`_perform_attack()`'s own *mechanical* hit resolution, including the
  new projectile path, is separate from this and already weapon-category-
  driven). **2026-12-15: a broader weapon-category reorganization/
  condensation doc is incoming** (still not received as of 2026-12-18) --
  the 24-category list above may not survive it unchanged; the five
  categories resolved today were an explicit exception made on direct
  user request, not a reversal of this caution -- continue holding off
  assigning further animation groups to today's remaining category ids
  until that doc lands.
* Reboot-specific screen resolution and exact sprite dimensions/anchor
  points/animation frame counts. (Hide-helmet/hide-cape is moot now --
  equipment never renders at all, see Skins & Visual Identity.)
* Skins: exact skin-to-quest/achievement/specialization-milestone
  mapping (content work, not started); what the in-game progression-tier
  term actually is (explicitly not "job promotions" -- MapleStory's own
  branding -- but no replacement name chosen yet); achievement system
  design itself (doesn't exist in any form yet); where/how the player
  switches their active skin in the UI.
* Story content itself -- who the companion actually is, their arc and
  motivation, the player character's own arc, the world's plot, named
  NPCs. Deliberately not started.
* Platform/export target and the release/auto-update pipeline
  (`scripts/core/updater.gd`, the GitHub Actions release workflow) are
  assumed to carry over unchanged from before, but haven't been
  explicitly revisited for this pivot.
* Remaining roadmap items from the original v1.0 spec that the V1.1
  handoff didn't cover: individual talent trees' actual abilities, full
  companion AI, character art/animation, environments/enemies/bosses as
  real content, UI, and story.
* From the V1.1 handoff's own "Open decisions / next work" (its section
  12), still genuinely unresolved: confirming the deferred armor/
  accessory/off-hand numbers proposal; attack normalization so fast
  weapons don't disproportionately benefit, and full-build tests against
  enemy scaling (the "40-50% gear contribution" framing is a broad
  target, not guaranteed by the approved tables alone); the full XP
  table's intermediate-level values (today's interpolation is explicitly
  provisional) and actual per-monster/quest XP reward tuning; talent
  point boundary timing beyond the stage milestones; exact loot
  distribution without Mythic and actual drop chances; boss-repeat
  rules; precise recipes/quest materials and crafter crossover
  assignment; merchant consumable scaling and fast-travel unlock/cost
  details. No taxes or fees beyond the switching-fee formula have been
  designed, and no further economy costs should be invented ahead of
  that work.

### Needs reconciliation with current code

The game currently running (`data/classes.json`, `Combatant`,
`CombatBody2D`, `tests/run_tests.gd`) still reflects the pre-spec
placeholder design, not what's written above. None of this is meant to
be fixed by editing the design doc alone -- it's listed here so the next
coding pass on this area knows exactly what to reconcile first, rather
than assuming the doc and code already agree:

* ~~Job/tree shape differs.~~ **Done.** `data/classes.json` now has
  exactly 3 linear paths per class (archetype at 10 -> that same path's
  own specialization at 40 -> mastery at 70, never a further branch);
  `GameDB.path_ids()`/`path_def()` and `Combatant`'s `archetype_id` +
  `_tree_for()` match it, and `TalentScreen` only offers the one
  archetype-tier choice.
* **New, not started.** Ability Point rename + evolving-ability spend
  model (2026-12-12, see Classes & Progression and the Resolved log):
  `TalentScreen`'s UI, `data/classes.json`'s per-tier skill entries, and
  any "talent"/"talent point" naming in code/UI strings still reflect
  the old independent-per-tier-skills framing, not the new flat-menu
  AP spend with signature/core abilities evolving in place across tiers.
  No per-specialization ability kit content exists yet to reconcile
  against either way.
* ~~Gear is a 3-slot placeholder.~~ **Slot system done, itemization
  still minimal.** `GameDB.EQUIP_SLOTS`/`ITEM_SLOT_TYPES` and
  `Combatant.equip()` now model the full 13+1 slot table (rings resolve
  to whichever of the two physical ring slots is free). Still open:
  `data/items.json` only has a handful of items so far, and there's no
  visible-layer rendering yet.
* ~~No dual wield, no attack-speed stat, no weapon-category interval
  table.~~ **Done.** `data/weapons.json` has all 24 approved weapon
  categories (hands/base_interval); `Combatant.attack_interval()` derives
  the basic-attack cooldown from whatever's equipped (falling back to the
  class's flat value when nothing with a `weapon_category` is equipped),
  `"atk_speed"` is a real gainable stat, and `equip()` enforces two-handed
  weapons occupying both hands plus dual-wield eligibility (only Rogue
  Duelist/Mercenary paths, per Restrictions). Dual wielding alternates
  main/off-hand swings (each hand's own interval, +25% innate speed,
  off-hand at 75% power) via `basic_attack()`/`start_cooldown()`.
* ~~The raw-damage/defense-mitigation formula is still the old flat
  `power` coefficient.~~ **Done.** `CombatMath.resolve_damage()` now
  implements `raw_damage = relevant_attack * coefficient`, `passive_DR =
  min(0.80, defense / (defense + K(attacker_level)))` (K(L) is now the
  approved, locked `30 + 4*L + 0.12*L^2` -- see Phase 18 below), a crit roll
  against `Combatant.crit_chance()` (base 5% + gear/talent bonus) that
  multiplies by `crit_multiplier()` (base 1.50x + bonus), and a minimum
  of 1 damage. `resolve_heal()` is `MATK * healing_coefficient` with no
  defense reduction, per DESIGN.md. Melee/ranged skills still use
  ATK/PDEF and magic skills MAG/MDEF, which already matches DESIGN.md's
  mapping (every magic school -- Arcane/Fire/Frost/Lightning/Holy/Shadow
  -- uses MDEF, with no separate per-element defense stat). Still open:
  no per-skill damage *type* tag (so no enemy elemental resistances/
  weaknesses yet) and no "true damage ignores defense" type; both need
  real itemization/monster data, not just the formula shape.
* ~~No status-effect system~~ **Done.** `data/status_effects.json` has
  all ~39 named effects from the Status effects table (DoT/Control/
  Debuff/Buff/Cleanse), each as a static shape (category, damage_type/
  tick_interval for a DoT, which control verb a Control effect enforces,
  which stat a Debuff/Buff moves and its sign, stacking mode,
  cleanse_eligible). `Combatant.apply_status()`/`has_status()`/
  `status_magnitude()`/`remove_status()`/`cleanse()`/`is_controlled()`/
  `tick_statuses()` implement per-source independent tracking (default
  "refresh" stacking replaces magnitude and resets duration per source;
  "intensity" stacking, currently just Barrier, pools across every
  source up to its `stack_cap`; a non-stacking duplicate's effective
  value is whichever active instance is strongest). DoT ticks
  (`CombatMath.resolve_dot_tick()`) scale from the *source's stats
  snapshotted at apply time*, go through the same mitigation/crit math
  as a normal hit, and never trigger knockback/invincibility (they don't
  go through `CombatBody2D`'s hit-reaction pipeline at all).
  Stat-affecting Debuffs/Buffs fold into `_stat_bonus()` alongside gear/
  talents; Vulnerability/Mortal Wound/Exposed/Blind are wired into
  `CombatMath.resolve_damage()`/`resolve_heal()`; Barrier absorbs in
  `take_damage()` before HP loss, which also breaks Sleep on any hit
  that reaches HP. `CombatBody2D` ticks statuses every frame and gates
  on the control verbs that exist today (Stun/Sleep block all actions,
  Root blocks movement only, Silence blocks magic/heal/buff skills,
  Disarm blocks melee/ranged skills). Still open, and deliberately not
  built yet since nothing in `data/classes.json` grants a status effect
  (assigning which skill applies which effect at what magnitude/
  duration is content/balance work, not a code decision): Taunt forcing
  enemy AI targeting toward the taunter and Fear forcing movement away
  from the source both need a combat body to expose itself as a
  status's source, which the current source-key/snapshot design doesn't
  carry; exact Blind miss chance is still a placeholder (50%, unlike
  the mitigation K, which is now locked -- see Phase 18 below); no
  status icon/duration/stack UI exists; elite/boss
  resistance and immunity lists plus any diminishing-returns formula are
  still TBD per the table's own notes.
* ~~No knockback/stagger, no block/dodge/parry~~ **Done, with real
  scope limits.** `CombatMath.resolve_damage()` now follows DESIGN.md's
  "suggested incoming-hit resolution order": Immunity and post-hit
  invincibility fully negate first, then a passive dodge roll
  (`Combatant.passive_dodge_chance()`, capped 30%), then shield block or
  Duelist-only parry for a non-magic hit (`has_shield()`/`can_parry()`/
  `passive_block_chance()`/`passive_parry_chance()`, each capped 30%,
  block taking priority when both a shield and parry eligibility are
  present -- DESIGN.md doesn't say which wins, so that's this pass's own
  placeholder choice), then the existing mitigation/crit/Vulnerability
  math plus a +20% stagger-window multiplier, then
  `take_damage()`/`start_invincibility()` (~1s placeholder, exact length
  TBD per DESIGN.md). A landed physical hit also rolls knockback/hitstun
  from its weapon's `data/weapons.json` "impact" tier (light/medium/
  heavy, tagged straight from the Impact table) against
  `Combatant.knockback_resistance()` (the Lv10/archetype table in
  `data/knockback_resistance.json`, plus a monster's Enemy-tier bracket
  via `GameDB.monster_tier()`/`data/monsters.json`'s optional "tier"
  field); `CombatBody2D` turns a landed knockback into an actual velocity
  impulse (`GameDB.IMPACT_KNOCKBACK_SPEED`, explicitly illustrative like
  DESIGN.md's own 14/32/65 reference) and gates movement/actions on
  hitstun/stagger the same way as Stun. Boss/mini-boss tiers are immune
  to hard CC (`GameDB.BOSS_IMMUNE_CONTROLS`) with the blocked application
  instead feeding a stagger meter (`Combatant.add_stagger()`/
  `is_staggered()`) that staggers at 100% for 5s (+20% damage) then
  grants 15s of further-stagger immunity, per DESIGN.md's own "initial
  targets (not locked)"; elites get halved CC duration and halved meter
  gain instead of immunity, both this pass's own placeholder factors.
  Deliberately **not** built this pass, and left open: active (player-
  input) dodge -- only the passive roll exists, since dodge's own
  duration/cooldown/input binding are explicitly undecided; distinct
  Knockdown/Launch states (only knockback+hitstun exist, since those two
  need dedicated animation/physics states this prototype doesn't have);
  cast-interrupt (no skill in this engine has a cast time/windup at all
  -- every skill is instant+cooldown -- so there is nothing yet for a
  successful knockback/stun to interrupt); enemy basic attacks carrying
  their own impact tier (monster data has no weapon items, so only
  player/companion hits currently cause knockback -- a monster's
  `basic_attack` skill dict *can* declare its own `"impact"` field to opt
  in, but assigning one is a content decision this pass didn't make); and
  any diminishing-returns formula for repeated CC on the same target
  (still explicitly TBD per DESIGN.md itself).
* ~~No threat system, no "5 seconds without a hit" combat-state
  tracker~~ **Done, with real scope limits.** `PartyState` now holds the
  shared DESIGN.md combat-engagement state (`on_engagement_trigger()`/
  `on_hit_taken()`/`is_in_combat()`/`tick_combat_state()`): an attack
  attempt or a landed-on-you hit attempt (both flow through
  `CombatBody2D._perform_attack()`/`receive_hit()`, covering all three
  of "you attack, you take a hit, an enemy actively targets you") starts
  combat and arms a 5-second window; only actually *taking* a hit
  re-arms it, exactly matching DESIGN.md's explicit warning not to let
  continued attacking alone keep it open. `GameWorld` ticks this every
  frame and the character-swap lock now reads `is_in_combat()` instead
  of the old raw-distance check it used before this pass.
  `PartyState.set_boss_locked()` exists for the "boss fights lock
  combat regardless of the timer" rule, but nothing calls it yet (no
  boss encounters exist). Threat lives on `Enemy2D` (not `Combatant` --
  threat is keyed by attacker *body* identity, which the core layer
  deliberately has no concept of): damage credits 100% threat via
  `receive_hit()`'s own hook, effective healing credits 50%
  (`add_heal_threat()`, called wherever `_perform_attack()` resolves a
  heal), overheal generates none (healing is already clamped by
  `current_hp` before the credited amount is read), and
  `Combatant.threat_multiplier()` is the tank-path 300% hook --
  `GameDB.TANK_PATHS` is deliberately left empty, since which paths
  count as "tank" is a content/specialization decision DESIGN.md itself
  leaves open, not a coding one. `Enemy2D._select_target()` implements
  the proposed 15%-margin switch threshold, falling back to nearest-in-
  range before any threat exists; also new this pass (not specifically
  asked for by the engagement/threat text, but needed for threat to mean
  anything): a leash range that abandons the chase, clears threat, and
  heals to full when wandered too far from spawn ("return to their
  territory and restore health/reset threat on disengaging"). Companion
  commands (`PartyMember2D.set_command()`, bound to keys 6-0 in
  `GameWorld`) are the five named ones (Engage/Assist/Defend/Recall/Hold
  Position), each applied to every party member so whichever one is
  AI-controlled after a later swap uses the latest command rather than
  a stale per-body one; absent any target-selection UI, "Engage"
  degrades to this member's own nearest-enemy default, "Assist" copies
  the controlled player's own target, and "Defend" prioritizes healing
  the player (if this member knows a heal skill) before fighting and
  keeps a tighter leash -- all pragmatic stand-ins DESIGN.md itself
  flags as still TBD, not real decisions. Deliberately **not** built
  this pass: Taunt forcing enemy targeting and Fear forcing movement
  (no skill grants either status yet, and building the body-identity
  plumbing they'd need with no real caller would be speculative); the
  passive/aggressive/protective/territorial enemy-behavior-type
  distinction (every monster is unconditionally aggressive still --
  assigning behavior types per monster is a content decision, and no
  monster would use the other three yet); and a boss's own "locked
  regardless of the timer" encounter start/end trigger (the hook exists,
  nothing calls it).
* ~~No resurrection system, no sanctuary/checkpoint save points, no
  zone-transition autosave~~ **Done, with real scope limits.** A party
  member at 0 HP now actually stays down (`CombatBody2D._physics_process()`
  gates everything on `combatant.is_alive()`, so a downed body stops
  acting but still falls under gravity) instead of the old placeholder's
  instant full-heal-and-respawn-in-place. `PartyMember2D.died` fires once
  on that transition; `GameWorld` reacts exactly per DESIGN.md: if the
  controlled member went down, control passes to the survivor
  (`_make_controlled()`, also now used by the manual swap, which refuses
  to swap onto a downed member); if both are down, it reloads the last
  save (`_reload_from_last_save()`). Falling into a `DeathZone` is a
  guaranteed KO through this same path, not a separate instant
  teleport-back -- "falling isn't just an inconvenience" (World &
  Traversal). `GameWorld` now autosaves on every `ZoneTransition2D`
  crossing (its own `crossed` signal) and once at session start
  (guaranteeing `has_save()` is never undefined for a wipe before the
  first transition); `SanctuaryZone2D` is a new placeholder zone --
  tops off every living member's HP/MP and autosaves -- standing in for
  "a sanctuary room... before boss fights" since no boss fight exists
  yet (placed before Zone Two's regular fights instead, same spirit as
  RespecZone2D standing in for a real town); full restoration there is
  DESIGN.md's own "proposed, not locked" default, not a final number.
  `PartyState` gained the three resurrection methods
  (`use_resurrection_item()`/`use_standard_resurrection_spell()`/
  `use_battle_resurrection()`) and `Combatant.revive()` -- the locked
  parts of DESIGN.md's table (class restriction, in-combat-or-not,
  once-per-encounter charge that recharges off the same engagement timer
  Phase 7 built) are enforced, but **no item or skill in the game's data
  calls any of them yet**: which Cleric promotions unlock which option,
  restoration amounts, mana costs, and cast times are all explicitly TBD
  per DESIGN.md, so (consistent with the status-effect engine before any
  skill granted one) these exist for content to wire up once that's
  decided, verified directly via headless tests instead. Still
  deliberately not built: world-state save/load beyond party stats/
  talents/gear (position, current zone, which enemies are alive, loot
  lying around) -- DESIGN.md's own "Not built yet" list already keeps
  that separate from this section's save-rework scope, so reloading
  always restarts both test zones from their fixed layout; any no-corpse-
  run/XP-loss confirmation beyond "there isn't one" (nothing currently
  could cause either).

The 2026-12-04 Progression & Balance Handoff V1.1 is consolidated into
the sections above, but **none of it is implemented in code yet** as of
this writing -- each item below is its own planned phase:

* ~~"Job" terminology, switching fee, gold wallet.~~ **Done (Phase 12).**
  "Job" no longer appears anywhere in player-facing strings (cleaned up
  in Phase 9). `GameDB.respec_cost(level)` now implements the approved
  switching-fee formula exactly (no more `respec_gold_per_point_per_level`
  placeholder, no more dependency on points spent -- the fee is flat per
  character level). `PartyState.gold` is a single shared wallet, not
  per-character, matching the shared-XP-pool "no splitting" precedent;
  `add_gold()`/`spend_gold()` manage it and it round-trips through saves.
  `TalentScreen` actually charges the fee against the party wallet now
  (and disables the Respec button when it can't be afforded), rather
  than saying "not charged yet." Gold *income* remains undesigned --
  nothing in the game currently awards any -- so this is purely the
  spending side of the economy.
* ~~15 named, saved talent loadouts per character.~~ **Done (Phase 13).**
  `Combatant.loadouts` holds up to `MAX_LOADOUTS` (15) saved builds
  (class/path/full allocation), with save_loadout()/rename_loadout()/
  duplicate_loadout()/delete_loadout()/find_loadout_index() (case-
  insensitive, per the handoff) all free and unrestricted, matching
  respec() itself. `activate_loadout()` replays every stored point
  through the normal spend_point() path rather than writing `allocated`
  directly, so it "must still validate point budgets and prerequisites
  like any other respec" instead of bypassing that validation; any point
  that's no longer legally spendable (e.g. the data changed since the
  save) is simply left unspent. `TalentScreen`'s new Loadouts tab gates
  *activating* one behind the same town/gold-switching-fee check as a
  full respec, exactly as specified; everything else works anywhere.
* ~~XP/leveling curve.~~ **Done (Phase 10).** `Combatant._xp_to_reach()`
  now implements the approved milestone table (`_XP_MILESTONES`), with
  `_xp_to_next()` linearly interpolating between milestones for levels
  not explicitly listed, same as the handoff's own suggested provisional
  approach. `Enemy2D._on_death()` now awards XP to every node in the
  `party_member` group (both party members), not just whichever one
  landed the kill, and scales the base `xp_yield` by
  `CombatMath.xp_level_multiplier()` -- the monster-level-vs-party-level
  table, using either member's level as "party level" since the two are
  always kept in sync.
* ~~Natural stat growth.~~ **Done (Phase 11).** `data/classes.json` now
  carries the approved per-class `base_stats`/`growth` tables and a
  `growth_modifiers` table per path. `Combatant.stat()` still uses the
  old flat `base * (1 + (level-1)*0.02)` formula for monsters (no
  `class_id`), but class-based Combatants now go through
  `_natural_class_stat()`, which implements this section's exact
  `B + G * (min(level-1, 9) + M * F)` formula (`M` = 1.0 with no path
  chosen), recalculating immediately on path switch since nothing is
  cached.
* ~~Equipment rarity, armor/ring sets.~~ **Done (Phase 14).** Every
  `data/items.json` item now has a `rarity` (one of the five approved
  tiers, `GameDB.RARITY_IDS` -- Mythic stays removed) and a `level`
  (1 or a multiple of 5, validated); `Combatant.equip()` refuses an
  item above the character's level, and `ItemPickup2D` only consumes a
  dropped item on a successful equip rather than discarding an
  under-level drop for nothing. New `data/sets.json` (currently empty --
  see below) holds armor sets (the six core slots, 2/4/6 cumulative
  thresholds) and ring sets (their own separate two-piece track, per
  DESIGN.md), both restricted to Epic/Legendary members by
  `GameDB.validate()`. `Combatant.active_set_progress()` reports which
  thresholds are currently met per set -- detection only, since
  "individual set bonus effects themselves are TBD" and nothing here
  invents one. **Not done:** `random_bonus_attributes` is stored per
  rarity (0-4, per the table) but nothing actually rolls one yet -- there's
  no item-instance/inventory system at all (items are still static
  templates referenced by id, "swapping gear just discards the old one"),
  and flat attribute roll ranges are explicitly TBD in DESIGN.md itself,
  so there's nothing concrete to roll from yet regardless. `data/sets.json`
  has no real sets in it either, since no Epic/Legendary items exist yet
  to put in one -- itemization content, not a systems gap (tested via
  synthetic fixtures instead). Enhancement and the numerical-budget
  stat-derivation formulas are their own next phases (see below).
* ~~Equipment enhancement.~~ **Done (Phase 15).** `+1` through `+10`,
  guaranteed success, tracked per equipped slot via
  `Combatant.equipment_enhancement` (slot -> level) rather than per item
  instance -- there's still no item-instance/inventory system (Phase 14),
  so a slot's level is simply discarded, same as the old item itself,
  whenever `equip()`/`unequip()` changes what's in it (including the
  implicit off-hand clear from equipping a two-hander). `enhance(slot)`
  is guaranteed-success with no failure/downgrade/destruction path, per
  DESIGN.md. `_stat_bonus()` now scales each equipped item's `bonuses`
  entry by `1 + 0.05 * level` -- additive per level, not compounded, so
  `+10` is exactly `x1.50` -- which is correct to apply to 100% of
  `bonuses` since (per Phase 14) nothing has rolled a random bonus
  attribute to separate out yet, and set/legendary-unique effects are
  never routed through `_stat_bonus()` at all. **Not done:** no gold or
  monster-material cost is charged anywhere for enhancing -- the exact
  amounts are explicitly "starting design, TBD" in this doc, and the
  monster-material currency itself doesn't exist yet (that's crafting,
  Phase 17), so there's nothing concrete to charge yet. Dismantling
  (destroy-for-50%-materials-back) is equally un-charged/un-implemented
  for the same reason, plus its own rounding is separately TBD.
* ~~Equipment numerical budgets (weapon/armor).~~ **Partially done
  (Phase 16) -- blocked on a real gap in this document, not a choice.**
  `GameDB` now has every piece of this section's math that's actually
  fully specified here: the 21-entry `WEAPON_POWER_BY_LEVEL` reference
  table (`weapon_power(level)`), the seven `SOURCE_QUALITY_FACTORS`
  (`source_quality_factor(id)`), the 8-slot `ARMOR_SLOT_SHARES` (sums to
  1.0, checked in `validate()`), and the cloth/medium/heavy
  `ARMOR_TYPE_FACTORS` for PDEF/MDEF/PATK/MATK. `weapon_guaranteed_attack()`
  and `armor_slot_stat_budget()` implement the two approved formulas in
  full. **Not done, and not invented:** actually replacing any item's
  flat numbers needs two more multipliers this document references as
  if already defined but never actually states a value for --
  (1) each weapon category's own **power factor** (its "share of `P`"):
  the doc says it "sits alongside the base-interval table already
  approved," but that table (`data/weapons.json` / the Weapons section)
  only ever carries hands/base_interval/impact, no power-factor column,
  for any of the 24 categories; (2) armor's "**full armor budget**" by
  level -- the slot-share/type-factor tables are given, but the single
  number they're a percentage *of* (armor's equivalent of weapon `P`) is
  never defined anywhere in this document, just referred to as if it
  were. Both formula functions above take these as caller-supplied
  parameters instead of guessing at either table, so they're ready to
  use the moment the real numbers are supplied. Until then, items keep
  their Phase 14 hand-picked flat `bonuses`.
* ~~Crafting and capital services (data model).~~ **Partially done
  (Phase 17).** `data/crafters.json` has the four approved crafters
  (name/scope, `GameDB.CRAFTER_IDS`); `GameDB.CRAFTER_RANK_TITLES` has
  the ten shared rank titles, and `crafter_rank_for_level()` maps a
  recipe's equipment level to the rank that unlocks it (the 1-10/
  11-20/.../91-100 tiers). `data/recipes.json` holds the recipe schema
  (crafter/output item/equipment level/optional `legendary` flag),
  validated by `GameDB.validate()`. `PartyState` tracks each crafter's
  rank and which legendary recipes have been discovered (both shared
  across the party, per DESIGN.md), with `rank_up_crafter()`/
  `can_craft()`/`craft()` (craft() equips the output straight onto a
  target, same as any other equip() -- still no gear inventory to hand
  it to instead). **Not done, and not all of it invent-able:**
  `data/recipes.json` has no real recipes in it, same as `sets.json` in
  Phase 14 -- itemization content, not a systems gap. `rank_up_crafter()`
  is a bare mechanism call standing in for "completed one of the nine
  material-collection quests" -- there is no quest system of any kind
  in this codebase to actually track quest progress, objectives, or
  turn-ins, and building one is its own (unscoped) feature, not part of
  a crafting *data model*. (A basic quest system now exists -- see Phase
  19 below -- but `rank_up_crafter()` isn't wired to it yet: that needs
  nine real material-collection quests authored, which still waits on
  the material-currency/inventory gap two sentences down.) Recipe gold/material costs are entirely
  unimplemented, and unlike enhancement's "TBD exact amounts" this is a
  harder gap: there's no monster-material currency/inventory of any kind
  to even assign a TBD cost to (no mining/gathering, and the old
  Tailoring-era goods registry was fully removed in the platformer
  pivot). There is still no Bazaar location of any kind, not even a
  placeholder zone -- deliberately not added this phase since nothing
  in-game would gate on it yet (no crafting screen exists, unlike how
  RespecZone2D was built alongside TalentScreen's actual gating); build
  it alongside whichever phase adds a real crafting UI.
* ~~Enemy balance (defense formula + TTK reference).~~ **Partially done
  (Phase 18).** `CombatMath.mitigation_k()` (promoted from the private
  `_mitigation_k()` -- it's no longer purely internal, see below) now
  uses the approved, locked `K(L) = 30 + 4*L + 0.12*L^2`, replacing the
  old `40 + 8*level` placeholder; both runtime call sites and the test
  suite's own independent formula check were updated with it. A new
  `EnemyBalanceGenerator` is the "separate generator step, kept apart
  from the runtime damage resolver" DESIGN.md calls for --
  `defense_for_category()`/`defense_for_target_mitigation()` implement
  `D = K(enemy_level) * r / (1 - r)` exactly against the approved
  category D/K table, and `raw_hit_for_fraction()`/
  `attack_stat_for_raw_hit()` implement the `H*f/(1-r)` then `raw/c`
  attack-stat derivation. **Not done:** actually (re)generating or
  checking `data/monsters.json`'s hand-authored stats against these
  targets -- the health-reference `H` ("expected post-mitigation party
  DPS x target TTK") needs a real player weapon/armor-derived DPS
  figure, and that's exactly what Phase 16 documented as blocked (the
  missing per-weapon-category power factor and armor's "full budget"
  magnitude). Existing monster defense values weren't touched, but note
  their *effective* mitigation percentage has implicitly shifted now
  that `mitigation_k()`'s formula changed underneath them -- that's the
  intended effect of locking in the new approved curve, not a
  regression to chase per-monster; re-deriving them properly waits on
  Phase 16's own gap.
* **Quest system, v1 (Phase 19).** `data/quests.json` (schema: id/name/
  description/`level_min`/`requires` (prerequisite quest ids)/
  `objective`/`rewards`), validated by `GameDB.validate()` (an
  objective's `monster_id` must be real, `requires` must point at real,
  non-self quest ids). `QuestState` (party-shared, same spirit as
  `PartyState.crafter_ranks`) tracks `active` (quest id -> kill-count
  progress) and `completed`; `is_unlocked()` checks `level_min` and every
  prerequisite's completion, `start()`/`turn_in()` move a quest between
  active and completed, and `turn_in()` hands back the quest's reward
  dict rather than applying it itself (same division of labor as
  `PartyState.craft()`). `Enemy2D._on_death()` credits a kill against
  every active quest with a matching `objective.monster_id`, the same
  ambient `CombatBody2D.active_party_state` pointer
  `on_engagement_trigger()`/`on_hit_taken()` already use. Three example
  quests are seeded in `data/quests.json` (a 3-kill, a 2-kill gated
  behind it, and a reach-level-5 capstone gated behind that) proving the
  unlock-chain/kill-tracking/turn-in loop end to end -- they're
  placeholder content against the existing `goblin`/`forest_wolf`
  monsters, not the jungle-region roster discussed separately, and
  `PartyState.to_save_dict()`/`from_save_dict()` now carry `QuestState`
  along. **v1 objective types are `kill` and `reach_level` only -- there
  is deliberately no `collect` (gather N of an item) type yet**: at the
  time this landed there was still no inventory/materials system of any
  kind (`ItemPickup2D` still just auto-equipped gear on contact), so a
  collected item would have had nowhere to live -- see Phase 20
  immediately below, which closes that gap, though `collect` objectives
  themselves are still a future addition, not retrofitted here. No
  quest-log UI exists either -- this phase is the tracking mechanism
  only, same "mechanics before UI" order as the talent system before
  `TalentScreen`.

* **Materials/inventory/bank system, v1 (Phase 20).** Monster drops are
  "drop-based materials... nothing will be on a gathering node" (no
  MapleStory-style gathering nodes, ever): `data/materials.json` is a new,
  deliberately minimal registry (id/name only -- materials have no stats,
  unlike `data/items.json`'s equipment) for crafting-material drops like
  `iron_ore`/`boar_hide`. `GameDB.is_stack_id(id)` (`items.has(id) or
  materials.has(id)`) lets a loot table -- and `GameDB._validate_loot()` --
  treat equipment and materials identically as "things that can drop",
  without merging their incompatible schemas into one file.
  `InventoryState` (party-shared, same "no splitting" spirit as
  `PartyState.gold`/`crafter_ranks`/`QuestState`) holds a carried `bag`
  and a `bank` of player-named tabs (always starts with one "General"
  tab; `create_bank_tab()`/`rename_bank_tab()` are uncapped, so a player
  can freely split "caster gear" into one tab and "hunter/rogue gear"
  into another, however they see fit). Both bag and each bank tab store
  the same shape, stack id -> count, and "capacity" for both means
  *distinct stack count*, not a fixed grid position -- there's no
  inventory/bank UI yet to grid-position against (same "mechanics before
  UI" order as Phase 19), and it's the simplest rule that still makes a
  capacity upgrade a real, testable lever: restocking an already-present
  stack never costs a slot, only a genuinely new stack id does.
  Equipment has no per-instance uniqueness yet (no rolled bonus
  attributes implemented anywhere -- see `rarities.json`'s own
  `random_bonus_attributes` note), so two drops of the same item_id are
  indistinguishable and stacking them loses no real information.
  "Base bags should be pretty large... maybe upgrade bag size over time
  through quest rewards or through purchasing upgrades... to feel more
  like a progression type deal": `InventoryState.BAG_BASE_CAPACITY` is a
  generous 24 distinct stacks by default, and
  `InventoryState.upgrade_bag_capacity()` is the single lever behind both
  `PartyState.purchase_bag_upgrade(extra_slots, cost)` (gold-gated; pricing
  is caller-supplied, not invented here) and a quest's own
  `rewards.bag_slots` field, applied by `PartyState.turn_in_quest()`
  alongside the existing `xp`/`gold` reward handling (`prove_your_strength`
  now seeds a `bag_slots: 4` reward as a worked example). `ItemPickup2D`
  no longer auto-equips on contact -- ground drops now call
  `PartyState.inventory.add_to_bag()` (via the same ambient
  `CombatBody2D.active_party_state` pointer the quest kill-hook uses) and
  only disappear once the bag actually accepts them, so a full bag now
  leaves loot sitting on the ground rather than silently discarding it.
  `PartyState.equip_from_bag()` is the new deliberate counterpart --
  consumes one item from the bag and equips it onto a chosen target,
  refunding the bag if `Combatant.equip()` itself refuses (e.g. below the
  item's level requirement) -- while `craft()` deliberately keeps its
  existing direct-equip behavior unchanged: crafting already targets one
  specific party member by choice, unlike an anonymous ground pickup that
  doesn't know who (if anyone) should wear it. No bag/bank UI exists yet,
  same "mechanics before UI" order as everything else this phase.
  `PartyState.to_save_dict()`/`from_save_dict()` now carry `InventoryState`
  along too.

* **Static character presets, v1 (Phase 21).** Free-form character
  creation is gone (see The Cast). `CharacterSelectScreen` replaces
  `CharacterCreationScreen`: instead of a name field plus four appearance
  pickers, there are exactly two hardcoded presets (`PRESETS` -- Kael,
  male, and Lyra, female), each with a fixed name and a fixed hair/eye/
  face/body_type combination drawn from the same `data/appearance.json`
  pools the old screen picked from. The player picks one of the two
  presets (radio-button-style toggle buttons) and still freely picks a
  starting class exactly as before -- that part of the flow is
  unchanged, only the name/appearance side was removed. Confirming still
  just calls `Combatant.from_class()` with the preset's fixed values
  instead of player-typed ones, so nothing downstream (save/load,
  `GameWorld._on_character_created()`, the fixed companion) needed to
  change at all. The two preset names/appearance combos are a content
  decision, not an engine one -- swapping either is a one-line edit to
  `PRESETS`, not a code change elsewhere.

* **CharacterVisual layer simplification (Phase 22).** Once Phase 21 made
  appearance fully fixed per preset, the `body`/`face`/`eyes` three-way
  split in `CharacterVisual`'s base layers (and in `assets/characters/
  README.md`'s on-disk convention) no longer served any purpose -- nothing
  ever swapped face or eyes independently of the rest of the body, not
  even across the two presets, so compositing them as three separate
  sprites was pure overhead with no remaining payoff. Merged into a
  single `body` layer; `CharacterVisual.BASE_LAYERS` is now just `body`/
  `hair_front`/`hair_back`/`clothing_default`. Hair stays split front/back
  regardless -- that split exists for equipment z-ordering (a helmet
  needs to draw between the two, with hair_back/a ponytail still visible
  behind or below it), which is an equipment concern, not a customization
  one, so it's unaffected by this simplification. `eye_id`/`face_id` are
  gone from `Combatant` and `eye_styles()`/`face_styles()` are gone from
  `GameDB`/`data/appearance.json` entirely, since nothing reads them once
  there's no separate layer for them to select -- only `hair_id` and
  `body_type_id` remain. This also means a bit less for ChatGPT to
  produce per character: four layers (body/hair_front/hair_back/
  clothing_default) instead of six, each still only needed once per
  gender since the two presets are the only two looks that will ever
  exist. The one capability knowingly given up: independently-timed eye-
  blink animation (decoupled from the body's breathing-idle timing) would
  have wanted eyes as their own layer -- not a currently-requested
  feature, so not a reason to keep the extra layers around.

The 2026-12-04 Rendering, Camera & Sprite Standards handoff is
consolidated above (see Rendering, Camera & Sprite Standards) and its own
pipeline deliverables (project settings, calibration scene, screenshots,
sprite spec) are done, but it is **not** reconciled against real
gameplay: `game_world.gd`'s camera is still `zoom = Vector2(1.3, 1.3)`
(not the new 1x default), and real character/enemy body sizes
(`CombatBody2D.DEFAULT_BODY_SIZE` and `data/appearance.json`'s body
types) are still smaller than the new 32-42px/64-72px standard. Neither
is a bug -- both are deliberately left alone until real character art
exists and the project owner decides whether to migrate existing
gameplay to the new standard or keep it test-scene-only.
