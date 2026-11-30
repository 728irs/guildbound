# Guildbound (working title)

An idle JRPG auto-battler: run a mercenary guild, recruit a party, write each
member's standing orders instead of controlling them, and send them off to
auto-battle while you run the guild's production wings. Built in **Godot 4.5**
(GDScript). See `DESIGN.md` for the full design (classes, combat, gambits,
guild wings, pacing) and its "Open questions" section for what's still
undecided.

This is a separate project from Argos (`728irs/Creature-Collector`) — no
shared code or data.

## Layout
```
data/classes.json         The 10 playable classes: stats, resource, skills, which guild wing feeds them.
data/guild_wings.json     The 6 wings and their recipes (inputs/seconds/sell price) -- Tavern (recruitment + Cooking) plus 5 production wings.
data/progression.json     Level cap, combat/wing tick speed, party & gambit slot limits.
scripts/core/game_db.gd        Loads/validates the JSON above; the Melvor-shaped XP curve.
scripts/core/combatant.gd      One fighter (recruit, pet, or monster): stats, resource, skills.
scripts/core/formation.gd      One side's front line / back line / summon slots.
scripts/core/gambit.gd         One standing-orders rule: condition -> target rule -> skill.
scripts/core/combat_engine.gd  Real-time simultaneous auto-battle: ticks, targeting, gambit resolution.
scripts/core/guild_wing.gd     ProductionStation: one worker producing one recipe on its own timer.
scripts/core/guild_economy.gd  GuildEconomy: the shared stockpile, gold, and auto-sell of surplus goods.
tests/run_tests.gd        Headless tests covering all of the above.
DESIGN.md                 Design doc: pitch, classes, combat, gambits, guild wings, pacing, open questions.
```

## Running the tests
```bash
godot --headless --path . --import   # once, after a fresh clone
godot --headless --path . --script res://tests/run_tests.gd
```

## Not built yet
Any scenes/UI (this is pure data + core logic so far), recruitment/story
content, actual zones/monster pools, gear and items, offline-progress
fast-resolution, and the "shared Faith pool" between Cleric and Paladin that
DESIGN.md describes (each currently builds its own Faith independently —
see `combat_engine.gd`'s `_deal_damage`).
