# Guildbound (working title)

An idle JRPG auto-battler: run a mercenary guild based out of **Frontier
Village**, recruit a party, write each member's standing orders instead of
controlling them, and send them off to auto-battle while you run the
village's production wings. Built in **Godot 4.5** (GDScript). See
`DESIGN.md` for the full design (classes, combat, gambits, wings, zones,
pacing) and its "Open questions" section for what's still undecided.

This is a separate project from Argos (`728irs/Creature-Collector`) — no
shared code or data.

## Layout
```
data/classes.json         The 10 playable classes: stats, resource, skills, which guild wing feeds them.
data/guild_wings.json     The 7 wings and their recipes (inputs/seconds/sell price/passive_effect) -- Tavern (recruitment + Cooking), Tailoring (light/medium gear) + 5 others.
data/zones.json           Battle zones: a bestiary, escalating lairs (weighted encounters drawn from it), a dungeon (fixed escorts + a boss with its own summons), and the clear_reward the dungeon permanently unlocks.
data/progression.json     Level cap, tick speeds, party/gambit slot limits, Tavern food-slot & plot config.
scripts/core/game_db.gd        Loads/validates the JSON above; the Melvor-shaped XP curve; the merged goods registry; roll_monster/roll_pack_size/roll_loot/roll_gold/dungeon_escorts/roll_boss_summon.
scripts/core/combatant.gd      One fighter (recruit, pet, or monster): stats, resource, skills, food bonuses.
scripts/core/formation.gd      One side's front line / back line / summon slots.
scripts/core/gambit.gd         One standing-orders rule: condition -> target rule -> skill.
scripts/core/combat_engine.gd  Real-time simultaneous auto-battle: ticks, targeting, gambit resolution.
scripts/core/guild_wing.gd     ProductionStation: one worker producing one recipe on its own timer.
scripts/core/guild_economy.gd  GuildEconomy: shared stockpile, gold, auto-sell, and zone-gated recipes.
scripts/core/guild_progress.gd GuildProgress: which zones' dungeons are cleared, and the plot/mine unlocks that grants.
scripts/core/larder.gd         Larder: the Tavern's food slots, hourly consumption, passive roster-wide bonuses.
tests/run_tests.gd        Headless tests covering all of the above.
DESIGN.md                 Design doc: pitch, classes, combat, gambits, wings, the Larder, zones/dungeons, pacing, open questions.
```

## Running the tests
```bash
godot --headless --path . --import   # once, after a fresh clone
godot --headless --path . --script res://tests/run_tests.gd
```

## Not built yet
Any scenes/UI (this is pure data + core logic so far), recruitment/story
content, actually running zone battles and routing their loot into the
guild's stockpile, gear and items, offline-progress fast-resolution, the
Farming/Herb plot *cap* actually being enforced (today's plot bonus numbers
are tracked but nothing limits station count against them), and the "shared
Faith pool" between Cleric and Paladin that DESIGN.md describes (each
currently builds its own Faith independently — see `combat_engine.gd`'s
`_deal_damage`).
