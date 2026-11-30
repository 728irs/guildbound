# Guildbound (working title)

An idle JRPG auto-battler. Built in **Godot 4.5** (GDScript). Separate project/repo
from Argos — nothing here depends on that codebase.

**Reference points:** Melvor Idle's pacing (slow exponential level curve, offline
progress, passive production skills) + Octopath Traveler's presentation (named
job classes, each with one unique mechanic) + Final Fantasy XII's gambit system
(ordered condition → target → action rules instead of manual input) for combat.

## Pitch

You run a mercenary guild based out of **Frontier Village**, your home base.
You recruit named members through story quests, slot them into a 6-person
party split across a front and back line, write each of them a
standing-orders list (a gambit) instead of controlling them turn by turn,
and send the party off to auto-battle zones — on screen or while you're away.
Between missions you run Frontier Village itself: six wings — one of them the
Tavern, where you recruit and cook, the rest turning raw goods into sellable
gear and consumables — and the gold funds upgrades, recruiting, and gear for
the party.

The two loops (send the party out; run the guild at home) feed each other: the
guild's wings gear the party, the party's loot and bounty gold funds the guild.

## Party & Formation

* **6 party slots**, split into a **front line** and **back line** (not
  necessarily 3/3 — formation is editable, each line holds 1–5 members as long
  as the two lines sum to the party's current cap).
* **Summon/pet slots are separate from the 6.** Engineer gadgets, conjured
  allies, etc. occupy their own extra slots, appended to whichever line their
  source member is standing in. They don't take a recruit's seat.
* **One active summon per summoning member.** Each party member who can
  summon (Engineer today) can only ever have a single pet of their own alive
  at once — deploying again while theirs is still up does nothing; once it
  dies, their gambit can redeploy. This is a flat rule, not a formation-wide
  pool shared across the party.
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

Paladin is confirmed as the 5th front-line class — the roster stays a clean
5 front / 5 back split.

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

You start with **3 gambit slots per character** and unlock more through
Frontier Village upgrades (a "Tactics Board" wing upgrade) and character
bond/level milestones — this is one of the main things gold buys early, since
it's pure quality-of-life for the idle loop and not a power stat.

## Recruitment

You start the game as the guildmaster of Frontier Village, with an empty
roster. **Everyone who joins the guild — named cast and generic mercenaries
alike — comes in through the Tavern** (see below), the guild's recruitment
wing:

* **Named party members** arrive through story quests run out of the Tavern,
  Octopath-style — each with a short recruitment vignette, a fixed starting
  class, and their own small personal side-quest line, not a random unlock.
  These are the only ones who ever fill the 6 combat slots.
* **Generic mercenaries** (unnamed, randomized stats within a class) can be
  hired at the Tavern for gold once it's upgraded enough. They're guild
  assets, not party members — they staff the other four production wings
  instead of fighting, freeing named party members from wing duty when
  they're not out on a mission.

## Frontier Village & its wings

Frontier Village is the hub screen — your home base. Six wings, each a
Melvor-style passive skill: assign an idle guild member (an off-duty party
member or a hired mercenary, never whoever's out on a mission) to a wing,
pick a recipe, and it produces on its own timer whether you're watching or
not.

| Wing | Makes | Feeds |
|---|---|---|
| Tavern | Recruitment (named quests + hired mercenaries), Cooking (dishes) | The whole roster; Cooking turns Farming goods into party consumables |
| Farming | Food, herbs | Cleric/Monk/Alchemist consumables, Cooking's raw ingredients |
| Fletching | Arrows, bolts, bows | Ranger ammo & weapons |
| Blacksmithing | Armor, melee weapons | Warrior/Guardian/Berserker/Paladin gear |
| Crystalology | Catalysts, gems, enchantments | Mage/Paladin/Alchemist power |
| Engineering | Gadgets, turret/drone pets | Engineer pets, utility items |

The Tavern is a little different from the other five: instead of a single
recipe list, it's split into **Recruitment** (spend gold/reputation to bring
in a mercenary, or trigger the next named-recruit quest once its
requirements are met) and **Cooking**, a normal production skill like the
other wings — it just draws its raw ingredients from Farming's output
(wheat, herbs, potatoes) and from combat loot (wolf meat) instead of
mining/growing its own.

Wing output elsewhere is split: some auto-consumed to gear/supply the active
party, the rest **sold automatically for gold** (a standing "sell surplus"
setting per good, Melvor-shop-style). Gold is the single currency spent on:
wing station upgrades (speed/yield/new recipes), new wings/stations,
recruiting, and buying gear outright instead of crafting it.

## The Larder — food slots and passive bonuses

Cooking's whole point is the **Larder**: a handful of food slots (starts at
1, upgradable) at Frontier Village. Drop a cooked dish into a slot and, as
long as it has stock, the **entire roster** gets that dish's passive stat
bonus — not just whoever's out fighting. Multiple occupied slots stack.

The roster eats through it passively: **1 unit of food consumed per hour,
per guild member**, drawn from each occupied slot independently (so a
6-member roster burns 6 units/hour out of each stocked slot). Once a slot's
stock hits zero it goes inert — no bonus, no further consumption — until
restocked from Cooking's output.

| Dish | Needs | Bonus |
|---|---|---|
| Bread | Wheat | +2% Magic Defense |
| Baked Potato | Potato (Farming) | +4% Defense |
| Wolf Meat Roast | Wolf Meat (zone loot) | +4% Attack |
| Hearty Stew | Ration + Herb Bundle | +6% HP |
| Feast | 2x Hearty Stew | +5% to every stat |

Implemented in `scripts/core/larder.gd` (`Larder`) and `Combatant.food_bonus_pct`.
Numbers above are a first pass, not balanced.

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

## Zones, dungeons & gathering

Idle battle **zones** unlock via guild reputation and story quests, the same
way routes in Argos gate on tournament wins — i.e. progression is guild-wide,
not just party-level. Each zone defines a monster pool, a level range, and a
loot table; sending the party to a zone starts continuous auto-battle against
that pool until recalled.

**Every zone ends in a dungeon** — a capstone encounter, tougher than the
zone's regular pool. Clearing it is a one-time, permanent unlock (not
repeatable loot) that opens up gathering **at that zone**, feeding the wings
back at Frontier Village:

* A **mine** — ore from that zone, for Blacksmithing (and eventually
  Crystalology/Engineering).
* **Herbalist gathering** — the Herbalist can pull wild herbs straight from
  the zone, a second herb source alongside Farming's grown herb bundles.
* **+1 general Farming plot** and **+1 dedicated Herb Farming plot** —
  more simultaneous Farming stations, with the herb plot usable only for
  herb-tagged recipes (wild herbs, herb bundles), on top of the general
  plots that run any Farming recipe.

First zone: **Wolfsedge Woods**, levels 1–10 — a placeholder name, easy to
rename. Its regular encounter table is a weighted pool of four monsters,
each with its own level, pack size, gold bounty, and loot chances:

| Monster | Level | Weight | Pack | Gold | Loot |
|---|---|---|---|---|---|
| Brush Rat | 1 | 30 | 2–4 | 1–3 | — |
| Wolf Pup | 3 | 25 | 1–3 | 2–5 | Wolf Meat (30%) |
| Wolf | 6 | 30 | 1–2 | 4–8 | Wolf Meat (60%) |
| Timber Wolf | 9 | 15 | 1 | 8–14 | Wolf Meat (70%), Wolf Pelt (35%) |

`GameDB.roll_monster()`/`roll_pack_size()`/`roll_loot()`/`roll_gold()` do the
weighted picks; nothing drives them from an actual mission loop yet (see
"Not built yet" below). Its dungeon and clear reward (an iron ore mine + a
wild-herb patch + the two plot bonuses above) are sketched in
`data/zones.json`; see `scripts/core/guild_progress.gd` for the
unlock-tracking and recipe-gating this enables — `requires_zone_clear` on a
recipe blocks `GuildEconomy.assign()` until that zone's dungeon is down.

**Not yet wired up:** the plot *cap itself*. Today `GuildEconomy.assign()`
lets you staff as many Farming stations as you have idle workers for;
`GuildProgress`'s plot-bonus numbers are tracked and tested, but nothing
yet enforces a plot limit against them. That's the next increment once
there's a reason to (i.e. once hiring/staffing has real scarcity).

## Resolved

* **Mercenaries are wing labor only** — never a combat party slot.
* **One summon per summoning member** (not a shared formation-wide pool).
* **Paladin stays** as the 5th front-line class; roster is a clean 5/5.
* **Home base is named Frontier Village.**
* **Cooking feeds the Larder**, not a gambit-usable consumable: dishes sit
  in food slots and grant the whole roster a passive stat bonus for as long
  as they're stocked, draining at 1 unit/hour/member (see "The Larder").
* **Zones end in a dungeon**; clearing it permanently unlocks that zone's
  mine, herbalist gathering, and +1 general/+1 herb Farming plot (see
  "Zones, dungeons & gathering"). First zone is Wolfsedge Woods, 1–10.

## Open questions / not decided yet

* Exact base stats and skill lists per class.
* Full zone list / story beats for recruiting each named character, and
  Wolfsedge Woods's actual dungeon boss (currently a placeholder Wolf pack).
* **The Farming/Herb plot cap** isn't enforced yet (see the note under
  "Zones, dungeons & gathering") — needs real staffing scarcity to matter.
* **Mercenary hiring cost/unlock curve** at the Tavern, and whether
  reputation (not just gold) gates which mercenaries or recruit quests are
  available yet.
* Whether named recruit quests are strictly linear/story-gated or whether
  some can be triggered early by Tavern reputation alone.
* Whether ore ever replaces Blacksmithing's current free `iron_ingot` input
  (today ore unlocks as its own gated good, but the ingot chain hasn't been
  re-plumbed to actually require it yet).
