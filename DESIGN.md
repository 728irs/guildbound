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
done and what's left) -- the 5-class/15-path talent schema is now live
in code, but `Combatant`/`CombatBody2D` etc. still reflect the earlier,
simpler placeholder for everything else (3 gear slots, no status
effects, no dual wield).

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
- **Full character creation applies to your own character only.** The
  companion has no creation step -- they're just someone that's already
  in the game, with their own fixed name/identity.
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

**Approved.** Five starting classes, each branching into three named job
paths -- **fifteen paths total**, each with its own promotion at level 40
and level 70, for **45 promoted jobs plus the 5 base classes: 50 named
jobs overall.** Job names below are locked; the individual skills and
talents that actually fill each tier are not designed yet.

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
  exclusive jobs in this reboot.** Those existed in earlier (now
  deprecated) designs; this table is the complete starting roster.
- **Preferred weapons in the "Role / identity" column describe flavor,
  not equipment restriction** -- see Equipment & Appearance's "any class
  can equip anything" rule below. A Cleric in plate with a polearm is
  legal, just off-theme.
- **Base job spans levels 1-9**; the level-10 pick is your first real
  fork and, per path, you stay on it (promotions at 40 and 70 deepen the
  same path rather than branching again) -- there is no further fork
  *within* an archetype in this spec, unlike the earlier draft's
  "specialization is a further split within archetype" framing. See
  "Needs reconciliation with current code" in Open Questions.
- **Full respec, reaching all the way back to the base class itself.** A
  level-60 Fighter can become a level-60 Pyromancer, same gear, full
  rebuild across every tier for the new path. Costs gold, scaling with
  character level and/or points being reallocated -- enough that it's a
  real decision, never a hard wall. Exact formula still TBD (see Open
  Questions); the existing placeholder `GameDB.respec_cost()` is a
  stand-in, not a locked design.
- **Respec only works at select safe locations ("towns"), not mid-
  exploration or mid-combat.** Spending ordinary talent points as you
  level up is unrestricted and works anywhere; it's specifically the full
  rebuild-into-a-new-path respec that's gated to town. A full real-time
  mid-combat class-swap was considered and explicitly dropped -- too much
  added complexity for what it bought.
- **Open/TBD** (per the spec, explicitly not locked yet): level cap,
  respec rules beyond "gated to town," talent-point totals per tier, and
  precise pet/Beast-Tamer mechanics. The current code's level cap of 100
  with 10/30/30/30 points across four tiers (unlocking at 10/40/70,
  matching this spec's own promotion levels almost exactly) is a
  reasonable existing placeholder to keep testing against, not something
  this spec re-confirms as final.

## Equipment & Appearance

**Approved shape, several specifics still open.**

### Slots

| Slot | Count | Visible on sprite |
|---|---:|---|
| Head | 1 | Yes |
| Shoulders | 1 | Yes |
| Chest | 1 | Yes |
| Gloves | 1 | Yes |
| Legs | 1 | Yes |
| Boots | 1 | Yes |
| Back/cape | 1 | Yes |
| Belt | 1 | Yes |
| Main hand | 1 | Yes |
| Off-hand | 1 | Yes |
| Neck | 1 | No |
| Rings | 2 | No |
| Specialty | up to 1 | TBD |

13 standard slots plus up to one specialty slot = 14 potential slots per
character, 28 across the pair. No earrings; no additional accessory slots
currently planned. This is a major expansion over the current
placeholder gear system (`weapon`/`armor`/`accessory`, three slots) --
see Open Questions' reconciliation note.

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

Render visible equipment as modular layers aligned to shared body and
animation frames. Weapon basic-attack animations belong to the *weapon
type*, not the class -- a Warrior and a Rogue both swinging a one-handed
sword reuse the same swing animation, with class-specific skills
overlaying distinct effects on top. Cape/hair/helmet/shoulder/hand/
weapon layer ordering is pose-dependent (what's in front changes with
facing/pose). Exact sprite dimensions, anchor points, animation frame
counts, and hide-helmet/hide-cape options are all still open -- see
Presentation & Art and Open Questions.

## Character Statistics & Movement

Gainable stats: **HP, MP, PATK, MATK, PDEF, MDEF, critical chance,
critical damage, attack speed, HP regeneration, MP regeneration.** No
gainable movement-speed stat, and no global cooldown-reduction stat --
temporary movement slows and ability-specific cooldown changes remain
allowed as effects, just not as a stat you build around.

**Sprint** is a toggleable travel tool, not a combat stat: proposed 160%
of normal movement speed, no resource drain, disengages on attack, same
base movement speed for every class and for the companion (so no one is
ever "the slow one"). Exact sprint multiplier and whether it's fully
unusable mid-combat are still to be tested. No equipment grants movement-
speed bonuses.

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
  passive_DR)`. **K must be positive and level-scaled; the exact function
  is TBD** -- K=500 in any example is illustrative only, not a value to
  build against.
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
(idle/run/jump/attack-per-weapon-type/hurt/death/knockback reactions),
which is a much heavier lift for an image-gen art pipeline than the
static battle portraits the turn-based version would have needed --
frame-to-frame consistency across an animation is the hard part, not any
single image. Dropping from five party members to two (see The Cast)
meaningfully shrinks this lift. Equipment & Appearance's modular-layer
approach (weapon animations belong to weapon *type*, reused across every
class that can wield it) further shrinks it -- the art pipeline needs one
good swing animation per weapon category, not one per class per weapon.
Not a blocker, but worth planning around (simpler/stylized animation, or
more iteration to get usable sheets). Reboot-specific screen resolution
and exact sprite dimensions are still unconfirmed.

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
* **Five base classes, each branching into three named job paths (15
  total), each with its own level-40 and level-70 promotion (50 named
  jobs overall).** Base job spans levels 1-9; archetype pick at level
  10; no further fork within a path afterward -- see Classes &
  Progression's full table. Level cap and exact talent-point totals per
  tier remain open (today's code still runs on the earlier 100-cap,
  10/30/30/30-point placeholder).
* **No guild management.** Themed "Hunter's Guild"-style factions exist
  to join for flavor/story, never to run.
* **Character creation (your own character only) covers name, starting
  class, and four purely-cosmetic appearance picks** -- hair, eyes, a
  single holistic face choice (no separate nose/mouth sliders), and body
  type. No real art exists yet, so only body type has a visible effect
  right now (it resizes the placeholder rect); hair/eyes/face are stored
  choices waiting on art. Shown once, on a fresh game with no save; the
  fixed companion skips it entirely (see The Cast).
* **Any class can equip any weapon/armor type**, with dual wield as the
  sole universal-access exception (only specific Rogue paths qualify).
  13 visible/invisible equipment slots plus up to one class-specific
  specialty slot, 14 per character.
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

## Open questions / not decided yet

* World/zone structure beyond "MapleStory-style maps, no portals": how
  many zones, how they're paced, what traversal actually looks like map
  to map.
* How hair/eyes/face/body-type choices actually render once real art
  exists (right now they're flat colored rects with body type as the only
  one that changes anything visible).
* Exact skills/talents for all 50 named jobs -- only the names and the
  rough thematic status-effect lean per path are set; none of the actual
  abilities are designed.
* Level cap, exact talent-point totals per tier, and the precise respec
  gold-cost formula -- today's 100-cap/10-30-30-30/`respec_gold_per_
  point_per_level` values are an inherited placeholder, not re-confirmed
  by the new spec.
* Specialty-slot branch coverage (is it really every class, what exactly
  "arcane focus" does for Mage) and cross-class ammo validation for
  ranged weapons outside Hunter/Rogue.
* Exact item stats, off-hand focus-item combination rules, and weapon-
  damage attribution for dual wield (avoiding double-counting both
  weapons' attack power).
* The K constant (and its level-scaling function) in the passive-defense
  formula; enemy mitigation cap; crit-damage cap; rounding policy for
  damage.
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
* Reboot-specific screen resolution and exact sprite dimensions/anchor
  points/animation frame counts; hide-helmet/hide-cape toggle.
* Story content itself -- who the companion actually is, their arc and
  motivation, the player character's own arc, the world's plot, named
  NPCs. Deliberately not started.
* Platform/export target and the release/auto-update pipeline
  (`scripts/core/updater.gd`, the GitHub Actions release workflow) are
  assumed to carry over unchanged from before, but haven't been
  explicitly revisited for this pivot.
* Next-phase roadmap items the spec explicitly called out as *not yet
  approved features*, just a list of what comes after this foundation:
  equipment rarity/loot generation, level requirements, stat
  distribution/random attributes, enhancement, possible sockets/
  enchantments/sets, leveling/XP curve itself, individual talent trees,
  full companion AI, character art/animation, environments/enemies/
  bosses, economy/crafting, UI, story. No taxes or fees have been
  designed, and no economy costs should be invented ahead of that work.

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
  min(0.80, defense / (defense + K(attacker_level)))` (K is an explicit
  placeholder per DESIGN.md's own "exact function is TBD"), a crit roll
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
  carry; exact Blind miss chance is a placeholder (50%) like the
  mitigation K; no status icon/duration/stack UI exists; elite/boss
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
