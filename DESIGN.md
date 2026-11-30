# Guildbound (working title)

An idle JRPG auto-battler. Built in **Godot 4.5** (GDScript). Separate project/repo
from Argos — nothing here depends on that codebase.

**Reference points:** Melvor Idle's pacing (slow exponential level curve, offline
progress, passive production skills) + Octopath Traveler's presentation (named
job classes, each with one unique mechanic) + Final Fantasy XII's gambit system
(ordered condition → target → action rules instead of manual input) for combat.

## Pitch

You run a mercenary guild. You recruit named members through story quests, slot
them into a 6-person party split across a front and back line, write each of
them a standing-orders list (a gambit) instead of controlling them turn by turn,
and send the party off to auto-battle zones — on screen or while you're away.
Between missions you run the guild itself: five production wings turn raw goods
into sellable gear and consumables, and the gold funds upgrades, recruiting, and
gear for the party.

The two loops (send the party out; run the guild at home) feed each other: the
guild's wings gear the party, the party's loot and bounty gold funds the guild.

## Party & Formation

* **6 party slots**, split into a **front line** and **back line** (not
  necessarily 3/3 — formation is editable, each line holds 1–5 members as long
  as the two lines sum to the party's current cap).
* **Summon/pet slots are separate from the 6.** Engineer gadgets, conjured
  allies, etc. occupy their own extra slots (starts at 0, unlocked via guild
  progression / class unlocks), appended to whichever line their source member
  is standing in. They don't take a recruit's seat.
* Formation determines **targeting**, not turn order (see Combat below).
* Swapping formation is free and instant, done between pulls, not a resource.

## Classes

Ten classes at launch, five front-line, five back-line. Each has one resource
and one mechanic that's actually distinct — not just reskinned damage — and
each leans on a specific guild wing, so gearing the party and running the guild
are the same decision.

| Class | Line | Resource | Mechanic | Leans on |
|---|---|---|---|---|
| Warrior | Front | Valor (builds on taking a hit) | Spend Valor for a big single-target hit | Blacksmithing |
| Guardian | Front | — | Can taunt: redirect one enemy's next attack from an ally to itself | Blacksmithing |
| Berserker | Front | — | Damage scales up as its own HP drops | Blacksmithing |
| Monk | Front | — | Attacks heal a small flat amount to a random ally | Farming |
| Paladin | Front | Faith (shared pool w/ Cleric) | Can spend Faith to shield an ally | Crystalology |
| Mage | Back | Mana | Elemental nukes; stronger with Crystalology catalysts equipped | Crystalology |
| Cleric | Back | Faith (builds as allies take damage) | Spend Faith on a big heal or a revive | Farming |
| Ranger | Back | Ammo (consumed per shot) | Needs Fletching-made arrows in inventory to act at full power; falls back to a weak unarmed shot at 0 ammo | Fletching |
| Engineer | Back | — | Deploys a turret/drone pet into an open summon slot; it acts on its own gambit | Engineering |
| Alchemist | Back | — | Throws single-use bombs/potions crafted by Crystalology/Farming for burst or debuffs | Crystalology, Farming |

(Paladin added as the 5th front-line class so front and back are symmetric;
open to cutting to make room for a bard/support-only 10th slot instead — not
locked in.)

## Combat — real-time ticks, not strict turns

Combat is simultaneous and continuous, like Melvor's, not FF's alternating
turn order:

* Every combatant (party and monster) has an **attack timer** seeded from its
  Speed stat (`base_interval / (1 + speed_bonus)`, baseline interval ~3s,
  matching Melvor's combat cadence).
* When a unit's timer fills, it **acts immediately** — the game isn't paused
  waiting for input. Multiple units can act in the same tick.
* **Targeting respects formation:** melee/physical actions can only hit the
  enemy **front line** while it has a living member; only once the enemy front
  line is empty can melee reach the back line. Ranged and magic actions can
  target either line directly. This is what makes formation a real decision
  and not just flavor.
* Combat resolves the same way whether you're watching it or it's running
  offline — see Progression & Pacing.

## Gambits — the FFXII-style priority list

Each party member has an **ordered list of rules**, evaluated top-to-bottom
every time their attack timer fills. First matching rule fires; if nothing
matches, they fall back to a default basic attack on the standard target.

A rule is **condition → target rule → action**:

* **Conditions:** self HP% below/above X, an ally's HP% below X, a specific
  status present/absent on self/ally/target, resource (Mana/Valor/Ammo/Faith)
  at/above a threshold, enemy count above X, "always" (the catch-all last
  rule).
* **Target rules:** weakest enemy (lowest current HP), strongest enemy,
  nearest (first alive in targetable line), random, self, lowest-HP ally,
  an ally with a named status.
* **Actions:** basic attack, a specific class skill (spends its resource),
  use a consumable from the shared party inventory.

You start with **3 gambit slots per character** and unlock more through guild
hall upgrades (a "Tactics Board" wing upgrade) and character bond/level
milestones — this is one of the main things gold buys early, since it's pure
quality-of-life for the idle loop and not a power stat.

## Recruitment

Core members are **named characters recruited through story quests** at the
guild hall, Octopath-style — each with a short recruitment vignette, a fixed
starting class, and their own small personal side-quest line, not a random
unlock. Later-game, the guild can also take on **generic mercenaries** (unnamed,
randomized stats within their class) purely as grinding/wing-staffing bodies
once the 6 real party slots are full — these are guild assets, not party
members, and can staff production wings instead of fighting.

## The Guild & its wings

The guild hall is the hub screen. Five production wings, each a Melvor-style
passive skill: assign idle guild members (off-duty party members or hired
mercenaries, not whoever's out on a mission) to a wing, pick a recipe, and it
produces on its own timer whether you're watching or not.

| Wing | Makes | Feeds |
|---|---|---|
| Farming | Food, herbs | Cleric/Monk/Alchemist consumables |
| Fletching | Arrows, bolts, bows | Ranger ammo & weapons |
| Blacksmithing | Armor, melee weapons | Warrior/Guardian/Berserker/Paladin gear |
| Crystalology | Catalysts, gems, enchantments | Mage/Paladin/Alchemist power |
| Engineering | Gadgets, turret/drone pets | Engineer pets, utility items |

Wing output is split: some auto-consumed to gear/supply the active party,
the rest **sold automatically for gold** (a standing "sell surplus" setting
per good, Melvor-shop-style). Gold is the single currency spent on: wing
station upgrades (speed/yield/new recipes), new wings/stations, recruiting,
and buying gear outright instead of crafting it.

## Progression & pacing

* **Level cap 99**, one shared curve for party members and wings alike,
  reusing the same shape Melvor/RuneScape use: `xp(level)` grows roughly
  exponentially, so early levels pass in seconds/minutes and the tail levels
  take many hours of cumulative play. Exact formula in `data/progression.json`
  and implemented in `game_db.gd` — see that file before changing numbers.
* **Idle/offline progress:** a mission or wing job keeps simulating while the
  app is closed, capped at a maximum offline duration (placeholder 24h,
  tunable) and then fast-resolved on return rather than replayed tick-by-tick.
* Combat tick baseline (~3s) and wing production tick baseline are the same
  order of magnitude on purpose, so "go fight" and "go produce" feel like
  comparable time investments.

## Zones / missions

Idle battle **zones** (not hand-authored dungeons) unlock via guild reputation
and story quests. Each zone defines a monster pool, a level range, and loot
table; sending the party to a zone starts continuous auto-battle against that
pool until recalled. Harder/rarer zones require guild rep thresholds the same
way routes in Argos gate on tournament wins — i.e. progression is guild-wide,
not just party-level.

## Open questions / not decided yet

* Exact base stats and skill lists per class.
* Whether mercenaries (generic recruits) can ever enter the 6-person combat
  party, or are strictly wing labor.
* How big the summon-slot cap gets and whether it's per-class or guild-wide.
* Full zone list / story beats for recruiting each named character.
* Whether Paladin stays as the 5th front-line class or the roster becomes
  front-heavy/back-heavy by design.
