> **Superseded.** This was the original idle/auto-battler design. The
> project has pivoted to a traditional turn-based JRPG -- see `DESIGN.md`
> for the current design. Kept here only for historical reference; none of
> this reflects where the game is actually headed.

# Guildbound (working title) -- OLD idle/auto-battler design

An idle JRPG auto-battler. Built in **Godot 4.5** (GDScript). Separate project/repo
from Argos — nothing here depends on that codebase.

**Reference points:** Melvor Idle's pacing (slow exponential level curve, offline
progress, passive production skills) + Octopath Traveler's presentation (named
job classes, each with one unique mechanic) + Final Fantasy XII's tactic system
(ordered condition → target → action rules instead of manual input) for combat.

## Pitch

You run a mercenary guild based out of **Frontier Village**, your home base.
You recruit named members through story quests, slot them into a 10-person
party split across a front and back line, write each of them a
standing-orders list (a tactic) instead of controlling them turn by turn,
and send the party off to auto-battle zones — on screen or while you're away.
Between missions you run Frontier Village itself: seven wings — one of them
the Tavern, where you recruit and cook, the rest turning raw goods into
sellable gear and consumables — and the gold funds upgrades, recruiting, and
gear for the party.

The two loops (send the party out; run the guild at home) feed each other: the
guild's wings gear the party, the party's loot and bounty gold funds the guild.

## Party & Formation

* **10 party slots**, one per class (one Warrior, one Mage, and so on —
  see Classes below) — not a pick, since there are exactly 10 classes, 5
  front-line and 5 back-line, matching the slot split one-for-one. Formation
  is still editable within that: not necessarily 5/5, each line holds
  1–9 members as long as the two lines sum to 10.
* **Summon/pet slots are separate from the 10.** Engineer gadgets, conjured
  allies, etc. occupy their own extra slots, appended to whichever line their
  source member is standing in. They don't take a recruit's seat.
* **One active summon per summoning member.** Each party member who can
  summon (Engineer today) can only ever have a single pet of their own alive
  at once — deploying again while theirs is still up does nothing; once it
  dies, their tactic can redeploy. This is a flat rule, not a formation-wide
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
| Engineer | Back | — | Deploys a turret/drone pet into an open summon slot; it acts on its own tactic | Engineering |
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

## Presentation & UI direction

Two different visual languages for two different screens — nothing below is
implemented yet (see "Not built yet"), this is the target to build toward:

* **Frontier Village and every management screen (wings, Tavern, Larder,
  recruitment, inventory) follow Melvor Idle's menu conventions:** a
  sidebar/tab-driven layout, dense information-first tables and numbers,
  clean flat icons, minimal animation. The point is legibility and speed —
  you're scanning production queues and stock counts, not admiring art.
* **The combat screen looks and plays like Octopath Traveler** — painterly/
  HD-2D-style backdrops, the party lined up in a row with distinct sprite
  art per character and per monster, battle UI chrome (HP/MP bars, turn
  order, floating damage numbers) in that chibi-pixel JRPG style. It's
  still a pure auto-battler under that skin: no manual command input mid-
  fight, the tactics from the Tactics section are what's actually "playing"
  the battle. The Octopath look is for watching the fight, not controlling it.
* These two languages never mix: nothing in Frontier Village tries to look
  like a JRPG battle screen, and nothing in combat tries to look like a
  Melvor skill page.

## Tactics — the FFXII-style priority list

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

You start with **3 tactic slots per character** and unlock more through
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
  These are the only ones who ever fill the 10 combat slots (one per class).
* **Generic mercenaries** (unnamed, randomized stats within a class) can be
  hired at the Tavern for gold once it's upgraded enough. They're guild
  assets, not party members — they staff the other four production wings
  instead of fighting, freeing named party members from wing duty when
  they're not out on a mission.

## Frontier Village & its wings

Frontier Village is the hub screen — your home base. Seven wings, each a
Melvor-style passive skill: assign an idle guild member (an off-duty party
member or a hired mercenary, never whoever's out on a mission) to a wing,
pick a recipe, and it produces on its own timer whether you're watching or
not.

| Wing | Makes | Feeds |
|---|---|---|
| Tavern | Recruitment (named quests + hired mercenaries), Cooking (dishes) | The whole roster; Cooking turns Farming goods into party consumables |
| Farming | Food, herbs, flax | Cleric/Monk/Alchemist consumables, Cooking's and Tailoring's raw ingredients |
| Fletching | Arrows, bolts, bows | Ranger ammo & weapons |
| Blacksmithing | **Heavy armor and melee weapons only** | Warrior/Guardian/Berserker/Paladin gear |
| Tailoring | **Light/medium armor (cloth + leather) and gear enhancements** | Mage/Cleric/Ranger/Engineer/Alchemist/Monk gear |
| Crystalology | Catalysts, gems, enchantments | Mage/Paladin/Alchemist power |
| Engineering | Gadgets, turret/drone pets | Engineer pets, utility items |

Blacksmithing and Tailoring split gear by weight, not by class list overlap
— Paladin, for instance, is heavy enough to be Blacksmithing-fed like the
other front-liners, while every back-line class plus Monk (unarmored,
front-line but light) goes through Tailoring instead. Tailoring also makes
**enhancements** (Trim Kits today) — upgrades applied to existing gear
rather than new base items; what exactly an enhancement does to a piece of
gear isn't designed yet (see Open Questions).

The Tavern is a little different from the other six production wings:
instead of a single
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
10-member roster burns 10 units/hour out of each stocked slot). Once a slot's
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

* **Level cap 99** is the intended design, one shared curve for party
  members and wings alike, reusing the same shape Melvor/RuneScape use:
  `xp(level)` grows roughly exponentially, so early levels pass in
  seconds/minutes and the tail levels take many hours of cumulative play.
  Exact formula in `data/progression.json` and implemented in `game_db.gd`
  — see that file before changing numbers. **Temporarily capped at 10**
  for the first playable build (see Resolved) — the real steep-lategame
  shape of the curve doesn't show up until well past level 10, so don't
  read the current in-game numbers as representative yet.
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

First zone: **Wolfsedge Woods**, levels 2–15 — a placeholder name, easy to
rename. **Animals don't drop gold.** Their value comes from what they're
made of: a guaranteed cut of meat (for Cooking) plus a chance at a hide
(for Tailoring — see below). `roll_gold()` still exists in `GameDB` for a
later zone with actual bounty-paying targets (bandits, say), it's just
unused by anything here.

**A zone is a bestiary plus a sequence of lairs, capped by a dungeon.** The
bestiary is the zone's full species list (level/stats/loot, once each);
each lair is its own weighted encounter table drawn from that bestiary, and
lairs escalate — later lairs drop weak early species and add tougher ones,
so the zone reads as a journey rather than one flat pool:

| Lair | Encounter mix |
|---|---|
| 1. Wolfsedge Outskirts | Wolf (lvl 2), Alpha Wolf (lvl 5) |
| 2. Wolfsedge Hollow | Wolf, Alpha Wolf, **+ Bear** (lvl 8) |
| 3. Wolfsedge Depths | Alpha Wolf, Bear, **+ Werewolf** (lvl 11) — plain Wolf drops out |

Each bestiary entry's loot is its own value source (no gold anywhere):
Wolf/Alpha Wolf drop Wolf Meat (guaranteed) and a leather chance (Light
Leather, rarely Wolf Pelt on the Alpha); Bear drops Bear Meat (guaranteed)
and a chance at Thick Hide; Werewolf drops Wolf Meat (guaranteed, more of
it) and a chance at Heavy Pelt — Tailoring's higher material tiers.

**The dungeon isn't just a solo boss fight.** `data/zones.json`'s
`dungeon.escorts` seats 2 Bears and 2 Werewolves alongside the named boss,
**Alpha Werewolf** (level 15); the boss's own `summons` list (Wolf,
Werewolf) is reinforcements it can call in mid-fight. `GameDB.roll_boss_summon()`
picks which. None of this is wired into an actual running fight yet (see
"Not built yet") — it's the data and the roll helpers
(`roll_monster(zone_id, lair_id, rng)`, `roll_pack_size()`, `roll_loot()`,
`dungeon_escorts()`, `roll_boss_summon()`), ready for whatever eventually
drives a mission.

Clearing the dungeon is a one-time, permanent unlock (not repeatable loot)
that opens up gathering **at that zone**, feeding the wings back at
Frontier Village: an iron ore mine (Blacksmithing), Herbalist gathering
(wild herbs), **+1 general Farming plot**, and **+1 dedicated Herb Farming
plot** (herb-tagged recipes only, on top of the general plots). Sketched in
`data/zones.json`'s `clear_reward`; see `scripts/core/guild_progress.gd` for
the unlock-tracking and recipe-gating this enables — `requires_zone_clear`
on a recipe blocks `GuildEconomy.assign()` until the dungeon is down.

**Not yet wired up:** the plot *cap itself*. Today `GuildEconomy.assign()`
lets you staff as many Farming stations as you have idle workers for;
`GuildProgress`'s plot-bonus numbers are tracked and tested, but nothing
yet enforces a plot limit against them. That's the next increment once
there's a reason to (i.e. once hiring/staffing has real scarcity).

## Resolved

* **Frontier Village is a Melvor-style sidebar, not one long scroll.** A nav
  rail (Roster, Gear, Combat Class Skills, one item per production wing,
  Stockpile, Larder) picks what shows in a single content pane, mirroring
  Melvor Idle's skill-sidebar-plus-one-page structure instead of dumping
  the whole village into a single giant scrolling column. There's no
  single leveled "combat skill" here the way Melvor has Attack/Strength/
  Defence, so **Combat Class Skills replaces that nav slot**: a read-only
  page listing every class's abilities and default standing orders
  (FFXII-style tactics), organized per class since the skill IS the class.
  A real tactics editor (letting the player rewrite these) is still an
  open question.
* **Recipes can carry a gold_cost on top of their material inputs** —
  `ProductionStation.advance()` now spends gold from `GuildEconomy` the same
  way it consumes stockpiled materials: both are checked before a cycle
  completes, and if either is short, the station stalls (progress capped,
  nothing consumed) rather than going into debt. Applied to the finished
  gear recipes (Longbow, Plate Armor, Longsword, Padded Vest, Leather
  Jerkin, Catalyst) and Engineering's pet-tier items (Turret Frame, Drone
  Core) as a crafting fee on top of materials — raw gathering and
  intermediate goods stay free. The crafting list shows it inline, e.g.
  "Cost: 4x Iron Ingot + 10g".
* **Gear is a flat stat bonus, equipped from the shared stockpile** — no
  separate inventory system. A recipe tagged `equip: {slot, stat, amount}`
  (weapon/armor/accessory) adds a flat bonus to that stat once worn, applied
  on top of level growth and the Larder's food percentage (so food and gear
  are two independent multiplier-then-flat layers, neither scaling off the
  other). Equippable gear defaults to **not** auto-selling — the point of
  crafting a Longsword is to wear it — while everything else keeps the
  existing sell-surplus behavior. Each party member has three slots
  (weapon/armor/accessory); equipping swaps the old piece back into stock
  instead of discarding it. Frontier Village's Gear section gives every
  member three dropdowns, one per slot, listing whatever's currently in
  stock for it.
* **Enemy pack size scales with party size** (`GameState.scaled_enemy_count`):
  a lair's declared pack range assumes a full 10-person roster, and scales
  down proportionally for a smaller one (never below 1). Lair pack ranges
  were also rebalanced upward for the new 10-person party — a lone wolf
  was never a real fight for a full roster. Spawned packs split across the
  enemy front/back lines (first half front, rest back) instead of
  everyone piling into front, so melee's "can't reach the back line while
  the front is up" rule actually matters against wild encounters too.
* **Battle formation renders as column-paired lanes**, not two
  disconnected rows: front[i] and back[i] share a column on both sides,
  padded with blank spacers when the two rows differ in length.
* **Party size is 10, one of each class** (5 front-line, 5 back-line) —
  not a 6-of-10 pick. Since slots now equal the class count exactly,
  "recruiting" is really just "recruit everyone"; the real choice left is
  formation (who's in front vs back), not who makes the cut.
* **First playable build**: level cap temporarily dropped to 10
  (`data/progression.json`), and only Wolfsedge Woods' Lair 1 and Lair 2
  are selectable for now — Lair 3 (Werewolf, lvl 11) and the dungeon
  (Alpha Werewolf, lvl 15) both exceed the temporary cap, so they're
  hidden from the zone-select screen until the cap goes back up. The
  loop itself (pick a party, fight, loot, manage the village) is real;
  the visuals are placeholder boxes/bars, not the Octopath-style art
  described under "Presentation & UI direction" — that comes later.
* **Mercenaries are wing labor only** — never a combat party slot.
* **One summon per summoning member** (not a shared formation-wide pool).
* **Paladin stays** as the 5th front-line class; roster is a clean 5/5.
* **Home base is named Frontier Village.**
* **Cooking feeds the Larder**, not a tactic-usable consumable: dishes sit
  in food slots and grant the whole roster a passive stat bonus for as long
  as they're stocked, draining at 1 unit/hour/member (see "The Larder").
* **Zones end in a dungeon**; clearing it permanently unlocks that zone's
  mine, herbalist gathering, and +1 general/+1 herb Farming plot (see
  "Zones, dungeons & gathering"). First zone is Wolfsedge Woods, 2–15.
* **Animals never drop gold** — their value is in a guaranteed meat drop
  plus a chance at leather, both sellable/craftable, not a bounty.
* **Zones are a bestiary + a sequence of escalating lairs**, not one flat
  monster pool. Wolfsedge Woods: Lair 1 (Wolf, Alpha Wolf) → Lair 2 (+Bear)
  → Lair 3 (Alpha Wolf, Bear, Werewolf — plain Wolf drops out). Its dungeon
  seats Bear/Werewolf escorts alongside the boss, Alpha Werewolf, who
  summons Wolves/Werewolves mid-fight.
* **Tailoring is its own (7th) wing**: cloth and leather make light/medium
  gear and gear enhancements; Blacksmithing stays heavy gear and melee
  weapons only (see "Frontier Village & its wings").
* **UI direction**: Melvor-style dense menus for Frontier Village/management
  screens, Octopath Traveler-style JRPG presentation for the combat screen
  itself — both as pure visual language, combat stays a tactic-driven
  auto-battler with no manual input (see "Presentation & UI direction").
* **Ship as a Windows executable with GitHub-Releases-based auto-update**
  (not a storefront like Steam/itch) — see the README's "Building &
  releasing". There's now a real debug-browser scene to export (Melvor-
  style tabs over the live data) while actual game UI doesn't exist yet.

## Open questions / not decided yet

* Exact base stats and skill lists per class.
* Full zone list / story beats for recruiting each named character, and
  Wolfsedge Woods's actual story/flavor for the Alpha Werewolf fight.
* **The Farming/Herb plot cap** isn't enforced yet (see the note under
  "Zones, dungeons & gathering") — needs real staffing scarcity to matter.
* **Mercenary hiring cost/unlock curve** at the Tavern, and whether
  reputation (not just gold) gates which mercenaries or recruit quests are
  available yet.
* Whether named recruit quests are strictly linear/story-gated or whether
  some can be triggered early by Tavern reputation alone.
* **What a Tailoring enhancement (Trim Kit) actually does** to a piece of
  gear — a flat stat bump, a socket/slot system, something tied to the
  Larder's percent-bonus math, or its own thing entirely.
* Whether ore ever replaces Blacksmithing's current free `iron_ingot` input
  (today ore unlocks as its own gated good, but the ingot chain hasn't been
  re-plumbed to actually require it yet).
