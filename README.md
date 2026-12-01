# Guildbound (working title)

An idle JRPG auto-battler: run a mercenary guild based out of **Frontier
Village**, recruit a party, write each member's standing orders instead of
controlling them, and send them off to auto-battle while you run the
village's production wings. Built in **Godot 4.5** (GDScript). See
`DESIGN.md` for the full design (classes, combat, tactics, wings, zones,
pacing) and its "Open questions" section for what's still undecided.

This is a separate project from Argos (`728irs/Creature-Collector`) — no
shared code or data.

## Layout
```
data/classes.json         The 10 playable classes: stats, resource, skills, which guild wing feeds them.
data/guild_wings.json     The 7 wings and their recipes (inputs/gold_cost/seconds/sell price/passive_effect) -- Tavern (recruitment + Cooking), Tailoring (light/medium gear) + 5 others.
data/zones.json           Battle zones: a bestiary, escalating lairs (weighted encounters drawn from it), a dungeon (fixed escorts + a boss with its own summons), and the clear_reward the dungeon permanently unlocks.
data/progression.json     Level cap, tick speeds, party/tactic slot limits, Tavern food-slot & plot config.
scripts/core/game_db.gd        Loads/validates the JSON above; the Melvor-shaped XP curve; the merged goods registry; roll_monster/roll_pack_size/roll_loot/roll_gold/dungeon_escorts/roll_boss_summon.
scripts/core/combatant.gd      One fighter (recruit, pet, or monster): stats, resource, skills, food bonuses, equipped gear.
scripts/core/formation.gd      One side's front line / back line / summon slots.
scripts/core/tactic.gd         One standing-orders rule: condition -> target rule -> skill.
scripts/core/combat_engine.gd  Real-time simultaneous auto-battle: ticks, targeting, tactic resolution.
scripts/core/guild_wing.gd     ProductionStation: one worker producing one recipe on its own timer.
scripts/core/guild_economy.gd  GuildEconomy: shared stockpile, gold, auto-sell, and zone-gated recipes.
scripts/core/guild_progress.gd GuildProgress: which zones' dungeons are cleared, and the plot/mine unlocks that grants.
scripts/core/larder.gd         Larder: the Tavern's food slots, hourly consumption, passive roster-wide bonuses.
scripts/core/updater.gd        Updater: checks GitHub Releases for a newer build, can download + install it on Windows.
scripts/ui/debug_browser.gd    res://scenes/main.tscn -- a Melvor-style debug browser (Classes/Wings/Zones/Progression/Updater tabs) over the real data. Dev tool, not auto-launched.
scripts/ui/game_screen.gd      res://scenes/game.tscn, the actual game (and project.godot's run/main_scene): party setup -> Frontier Village -> zone select -> a real battle -> back to the village. Frontier Village is a Melvor-style sidebar nav (Roster/Gear/Combat Class Skills/one item per wing/Stockpile/Larder) over a single content pane, not one long scrolling page.
scripts/core/game_state.gd     GameState: the roster + GuildEconomy + GuildProgress + Larder for one play session (runtime only, no save/load yet), plus the mission-boundary glue (heal_party, award_kill, equip_item/unequip_item).
data/version.json         This build's version, e.g. "0.1.0". Read by Updater.current_version(); must match the git tag on release (see "Building & releasing").
installer/guildbound.iss  Inno Setup script for Guildbound-Setup.exe, compiled on a windows-latest CI runner -- see "Building & releasing".
tests/run_tests.gd        Headless tests covering all of the above.
DESIGN.md                 Design doc: pitch, classes, combat, tactics, wings, the Larder, zones/dungeons, pacing, open questions.
```

## Running the tests
```bash
godot --headless --path . --import   # once, after a fresh clone
godot --headless --path . --script res://tests/run_tests.gd
```

## Running it
Press Play in the editor (or `godot --path .` from the command line) opens
the real game, `scenes/game.tscn` (that's `project.godot`'s
`run/main_scene` now). The old debug browser still exists but isn't
auto-launched any more: open `godot --headless --path . scenes/main.tscn`
(or load it directly in the editor) to get the Classes/Wings/Zones/
Progression/Updater data tables instead.

## First playable build

Party setup (recruit all 10 classes, one each -- party slots now equal the
class count, so there's no subset to pick) -> Frontier Village (staff
wings, stock the Larder, watch gold/production tick in the background even
on other screens) -> pick a Wolfsedge Woods lair -> a real, running
`CombatEngine` battle (HP bars, a live combat log) -> loot and XP paid out
through `GameState.award_kill` -> back to the village. End to end, for
real, not just data.

What this build deliberately isn't yet:
* **Placeholder art, real layout** -- the battle screen shows actual
  formation (both sides' front lines facing off, back lines behind),
  color-coded HP bars, and dimmed/defeated units, but every portrait is a
  solid ColorRect keyed off class/species, not the Octopath-style art
  `DESIGN.md` describes (real sprites are expected to come from outside
  this session -- see the portrait color logic in `game_screen.gd` for
  where a texture would drop in instead).
* **Level cap 10, Lair 1-2 only** -- see `data/progression.json` and
  DESIGN.md's Resolved section. Lair 3 and the dungeon are hidden in zone
  select until the cap goes back up.
* **No tactics editor** -- every class fights on its `classes.json`
  default_tactics; there's no UI yet to write your own standing orders.
  Frontier Village's Combat Class Skills page shows every class's skills
  and tactics now, but it's read-only.
* **No manual reformation** -- front/back is whatever each class's own
  `line` is; you can't drag anyone between rows.
* **No save/load** -- `GameState` is runtime-only. Closing the game loses
  the run.
* **No offline catch-up** -- the village only ticks while the app is open
  (in `_process`), not while it's closed.

## Building & releasing
`export_presets.cfg` defines a **Windows Desktop** export (the only
platform targeted right now); exporting needs the matching Godot 4.5
export templates installed locally (`godot --export-release
"Windows Desktop" build/windows/Guildbound.exe`), which is why this isn't
exercised by the test workflow and only happens in CI/when actually
releasing.

**To ship a release:**
1. Bump the version in `data/version.json` and push it to `master`.
2. `.github/workflows/autotag.yml` fires on that push, and if `vX.Y.Z`
   (matching the file) doesn't exist yet, creates and pushes it itself --
   using the `AUTOTAG_PAT` repo secret (a fine-grained PAT with Contents
   read/write), not the default `GITHUB_TOKEN`, since pushes from the
   default token can't trigger other workflows and Claude's own GitHub
   App here isn't allowed to push a ref that triggers Actions at all. No
   manual tag-and-push step needed any more.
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
Recruitment/story content (party setup is just recruiting all 10 classes,
no quests), a tactics editor and manual reformation
(see "First playable build"), save/load and offline-progress fast-
resolution, the Farming/Herb plot *cap* actually being enforced (today's
plot bonus numbers are tracked but nothing limits station count against
them), the "shared Faith pool" between Cleric and Paladin that DESIGN.md
describes (each currently builds its own Faith independently — see
`combat_engine.gd`'s `_deal_damage`), a verified-on-real-Windows
auto-update install step, and a verified-to-actually-run `installer` CI
job (see "Building & releasing" for both).
