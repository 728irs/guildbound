# Guildbound (working title)

**This is a full redesign -- again.** Guildbound started as an idle/
auto-battler, then pivoted to a turn-based, menu-driven JRPG (see
`DEPRECATED-IDLE-DESIGN.md` and `DEPRECATED-JRPG-DESIGN.md`). Both are
retired. This document describes the current scope: a real-time,
MapleStory-style 2D side-scrolling platformer with a 5-person party --
one character directly controlled, the rest autonomous.

Built in **Godot 4.5** (GDScript), same as before -- nothing about the
engine choice changed, and 2D platforming is one of Godot's core
strengths, arguably a better fit for this than the previous menu-driven
builds were.

## Pitch

A large, explorable 2D side-scrolling world in the MapleStory mold --
maps full of monsters to fight and things to find, strung together
without portals. You find and recruit a fixed cast of five people over
the course of exploring; there's no single main character, everyone has
their own story contributing to the world. You directly control one
party member at a time (swappable outside combat) while the other four
fight alongside you on their own, well-behaved but not micromanaged
unless you want to. Classes run deep -- a MapleStory-job-flavored, but
much more flexible, four-tier talent system -- and full respec means
no choice is ever really permanent.

## The World & Traversal

- **No portals.** Zones connect at their edges -- walk off the side of a
  map, you're in the next one. "Featured" transitions (a cave mouth, a
  door) drop you into an interior map and can have multiple entrances/
  exits scattered across the outdoor area, so a cave might be reachable
  from more than one place above ground. Diegetic transitions, not
  glowing pads.
- **Death zones exist** (pits, hazards) and **the player character can
  die to one** -- falling isn't just an inconvenience. Companions are
  exempt (see below).
- World structure beyond "MapleStory-style maps, no portals" -- how many
  zones, how they're paced, what a map actually looks like -- isn't
  designed yet. See Open Questions.

## The Cast

- **Exactly five playable characters, total.** Not a recruit pool you
  pick five out of -- the entire game's cast is five specific people,
  found over the course of exploring the world. Once you have all five,
  that's the whole roster, permanently.
- **No main protagonist.** Ensemble cast; every one of the five has their
  own story/motivation contributing to the world, none of them is "you"
  specifically. (This replaces the old Hero/Heroine protagonist-duo
  concept entirely -- see `DEPRECATED-JRPG-DESIGN.md` for what that used
  to be.)
- **Full freedom over each character's base class.** The five aren't
  pre-assigned a class tied to their identity -- you decide who plays
  what, and (per full respec, see Progression) can change your mind
  completely later, gear and level intact.
- **Guest party slots.** Story-driven encounters can temporarily add a
  sixth, NPC-controlled party member for that encounter only -- additive,
  not swapping one of your five out, so a scripted fight can demand a
  specific character without disrupting anyone's build.

## Combat

**Real-time, classic-MapleStory feel** -- not turn-based, no menus, no
separate battle screen. Combat happens directly in the same 2D space as
exploration/platforming.

- **Basic attack is mashable** -- low/no cooldown, no resource cost.
- **Skills sit on real cooldowns and cost MP.** Positioning and timing
  matter far less than in a combo-driven action game; it's closer to
  "walk up, mash attack, pop a skill when it's up" than a fighting game.
- **You directly control one party member; the other four fight on
  their own.** Which one you're piloting is freely swappable **outside
  combat only** -- once a fight starts, you're locked into whoever you
  walked in as. This is also how you get to actually play every class:
  nobody's locked out of any of the five characters.

## Companions

Companions need to feel competent without requiring the player to
micromanage them, and without needing genuinely hard pathfinding/AI:

- **Combat decisions**: a sensible built-in decision tree drives each
  companion by default (attack what you're fighting, heal/support as
  needed, use skills about as well as a careful player would) -- no setup
  required. On top of that, an **optional tactic editor** lets players
  who want to fine-tune behavior do so, without it ever being mandatory.
  This is the real-time descendant of the old turn-based tactic/gambit
  idea from the very first (idle) version of this project.
- **Traversal**: companions try to platform/navigate normally, but if
  they fall too far behind, they simply **teleport to the player's
  location** to keep up. No real pathfinding is required to handle hard
  platforming sections.
- **Death zones don't kill companions.** If a companion would fall into
  one, it's teleported to the player instead of dying. Only the player
  character can actually die to a fall.
- **Reduced AoE damage for AI-controlled party members**, as a balancing
  fallback against imperfect positioning -- intentionally a crutch, not a
  design pillar: the plan is to make companion positioning AI good enough
  that this matters less over time, but if it doesn't fully get there,
  the padding stays rather than punishing the player for AI limitations
  outside their control.

## Classes & Progression

**Five base classes to start:** Warrior, Hunter, Rogue, Mage, Cleric.
Simple on purpose; more may be added later. Any of the five cast members
can be any base class, freely (and freely re-chosen later -- see Full
respec below).

**A four-tier talent system per class, WoW-talent-tree-flavored**
(simple, legible trees -- not a sprawling Path-of-Exile-style web; more
complex trees were tried and balancing them was a real struggle, hence
the deliberately simpler shape):

1. **Base tree** (10 points) -- unlocked at character creation/class
   pick. A small toolbox shared by everyone who plays that class
   regardless of where they specialize later (e.g. every Warrior has
   access to a taunt and a basic striking style here). Not a branching
   choice -- just flexible building blocks.
2. **Archetype tree** (level 10, 30 points) -- the first real fork (e.g.
   Warrior splits into Berserker / Tank / other). This is the closest
   thing to a MapleStory "job advancement" moment, except it's never
   permanent.
3. **Specialization tree** (30 points) -- a further fork within whatever
   archetype you picked. Doesn't redefine the kit so much as flavor how
   you play it (e.g. a Berserker's weapon-style split: polearm vs.
   two-handed sword vs. two-handed axe, mostly reach/speed/themed skills
   rather than a wholesale identity change).
4. **Mastery tree** (30 points) -- the capstone. Probably not a branching
   choice, just a final tree that hands out big new skills and buffs.

**10 + 30 + 30 + 30 = 100 points, exactly matching the level cap (100).**
One point per level; no second currency. (Skill points -- a separate,
usage-based currency for upgrading individual skills' numbers -- were
considered and explicitly dropped. All power comes from these four
trees.)

- **The first point spent in any tree always does something concrete**,
  not just unlock the tier: your very first point (base tree) grants a
  signature skill; the first point in each subsequent tree both unlocks
  it and grants an immediate passive/skill from that pick. A milestone
  always feels like something, never an abstract gate.
- **Full respec, reaching all the way up to the base class itself.** A
  level-60 Warrior can become a level-60 Mage, same gear, full rebuild
  across all four trees for the new class. Costs gold, scaling with
  character level and/or points being reallocated -- enough that it's a
  real decision, never a hard wall. This is a deliberate stance: players
  overwhelmingly prefer being able to say "let me try this differently"
  over having their early choices matter forever.

## Factions ("Hunter's Guilds")

Themed guild-like factions exist in the world to join for flavor, story,
and (presumably) perks -- but **the player never runs one**. This
replaces the earlier idea of eventually inheriting/managing a guild,
which is fully dropped along with the rest of the old JRPG design.
Specifics (how many factions, what joining actually grants, whether
they're mutually exclusive) aren't designed yet.

## Presentation & Art

Carried over from the prior designs: actual art is produced outside this
codebase (ChatGPT-generated); engineering work stays in placeholder
shapes/boxes with clear drop-in points for real art later. The one new
wrinkle this pivot introduces: a side-scroller needs full **animation
sets** per character (idle/run/jump/attack-per-skill/hurt/death) for five
party members plus every enemy type, which is a much heavier lift for an
image-gen art pipeline than the static battle portraits the turn-based
version would have needed -- frame-to-frame consistency across an
animation is the hard part, not any single image. Not a blocker, but
worth planning around (simpler/stylized animation, or more iteration to
get usable sheets).

## Resolved

* **Scope pivot: real-time MapleStory-style side-scrolling platformer.**
  Both the idle/auto-battler and the turn-based JRPG designs are fully
  retired. See the top of this document.
* **Combat is real-time**, not turn-based: mashable basic attack, skills
  on cooldown + MP, no battle-screen separation from exploration.
* **No portals** -- zones connect at map edges, plus diegetic feature
  transitions (caves, doors) with potentially multiple entrances/exits.
* **The cast is a fixed five, found through exploration, with no main
  protagonist** -- not a larger recruit pool. Guest party slots cover
  story encounters that need a specific extra character temporarily.
* **Any character can be any class, freely and freely re-chosen later**
  (see full respec).
* **You control one party member at a time, swappable outside combat
  only, locked for the duration of a fight.**
* **Companions**: a smart default decision tree (optionally player-
  tunable via a tactic editor) for combat, a distance-based teleport
  leash plus death-zone immunity for traversal, and reduced AoE damage as
  an explicitly-temporary balancing crutch.
* **Five base classes to start** (Warrior, Hunter, Rogue, Mage, Cleric),
  each with a four-tier talent system (10/30/30/30 points, matching the
  level-100 cap 1-for-1), WoW-style simple trees, no separate skill-point
  currency, every tier's first point granting something concrete, and
  full respec reaching all the way up to the base class choice, gated by
  a gold cost that scales with level/points reallocated.
* **No guild management.** Themed "Hunter's Guild"-style factions exist
  to join for flavor/story, never to run.

## Open questions / not decided yet

* World/zone structure beyond "MapleStory-style maps, no portals": how
  many zones, how they're paced, what traversal actually looks like map
  to map.
* Exact archetype/specialization options for each of the five classes
  beyond the Warrior example (Berserker/Tank/other, then a weapon-style
  fork) -- Hunter/Rogue/Mage/Cleric's equivalent branches aren't designed.
* Mastery tree specifics (is it ever a branching choice, or always a
  single payoff tree) for any class.
* Exact respec gold-cost formula.
* Default companion AI depth/quality, and how deep the optional tactic
  editor goes (full condition/priority authoring like the old gambit
  system, or something lighter).
* Companion traversal specifics: how far is "too far" before the
  teleport-leash kicks in, and how aggressively companions attempt real
  platforming before giving up and waiting to teleport.
* How much AoE damage reduction AI party members get, and whether/how it
  tapers as companion AI improves.
* Faction ("Hunter's Guild") specifics: how many, what joining grants,
  exclusivity.
* Story content itself -- the five characters' individual arcs, the
  world's plot, named NPCs. Deliberately not started.
* Platform/export target and the release/auto-update pipeline
  (`scripts/core/updater.gd`, the GitHub Actions release workflow) are
  assumed to carry over unchanged from before, but haven't been
  explicitly revisited for this pivot.
* How much of the existing turn-based-era code is salvageable vs. needs
  a clean rewrite -- not evaluated yet; see README.md once that
  assessment happens.
