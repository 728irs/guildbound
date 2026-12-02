# Guildbound (working title)

A traditional turn-based JRPG about joining a mercenary guild out of a
capital city and going on missions. Built in **Godot 4.5** (GDScript). See
`DESIGN.md` for the full design (party, classes, combat, the guild) and its
"Open questions" section for what's still undecided.

This is a full redesign of what used to be an idle/auto-battler -- see
`DEPRECATED-IDLE-DESIGN.md` if you want the old design for reference. None
of that is the plan any more; this README only describes what's here now.

This is a separate project from Argos (`728irs/Creature-Collector`) — no
shared code or data.

## Layout
```
data/classes.json         The 12 playable classes (10 common + Hero's/Heroine's own Astral Blade/Dawn Weaver): stats, max_sp, resource (mana or none), their Light/Medium/Heavy skill tiers, and an optional "minion" (only Engineer has one so far).
data/protagonists.json    Hero and Heroine -- the two fixed, premade characters (no character creation), each with a preset starting class.
data/monsters.json        Enemies for test battles: same stat/skill shape as classes, plus level and xp_yield. Small and placeholder -- no mission/encounter system yet.
data/progression.json     Level cap, active_party_size (5), and the front_slots/back_slots (3/3) grid it fits into.
scripts/core/game_db.gd        Loads/validates the JSON above; the XP curve; class_def()/monster()/protagonist() lookups.
scripts/core/combatant.gd      One fighter (recruit, monster, or minion): stats, current/max SP, mana, armor points, skills. from_protagonist() builds Hero/Heroine; from_minion_def() builds a passive minion.
scripts/core/formation.gd      One side's front line / back line (capped at front_slots()/back_slots()) plus a minions side-table; reachable_targets() enforces the front-line-first melee/ranged rule (magic ignores it), living_minion_of() tracks which owners currently have a shield up.
scripts/core/combat_engine.gd  Turn-based combat: Speed-ordered initiative, perform_action() resolves one action immediately and auto-advances once SP hits 0, take_ai_turn() drives simple built-in AI. valid_targets() redirects an attack on a member with a living minion to the minion instead.
scripts/core/game_state.gd     GameState: the full roster (always "with you") + which members are active, full-share XP across the whole roster.
scripts/core/updater.gd        Updater: checks GitHub Releases for a newer build, can download + install it on Windows. Unchanged by the redesign.
scripts/ui/debug_browser.gd    res://scenes/main.tscn -- a dev-tool data browser (Classes/Progression/Updater tabs). Not auto-launched.
scripts/ui/game_screen.gd      res://scenes/game.tscn, the actual game (project.godot's run/main_scene): recruit a party -> a real turn-based battle, driven entirely through UI -> result -> recruit again.
data/version.json         This build's version, e.g. "0.1.0". Read by Updater.current_version(); must match the git tag on release (see "Building & releasing").
installer/guildbound.iss  Inno Setup script for Guildbound-Setup.exe, compiled on a windows-latest CI runner -- see "Building & releasing".
tests/run_tests.gd        Headless tests covering all of the above.
DESIGN.md                 Design doc: pitch, party/classes, combat's SP system, the guild hub, open questions.
DEPRECATED-IDLE-DESIGN.md The old idle/auto-battler design. Superseded; kept for reference only.
```

## Running the tests
```bash
godot --headless --path . --import   # once, after a fresh clone
godot --headless --path . --script res://tests/run_tests.gd
```

## Running it
Press Play in the editor (or `godot --path .` from the command line) opens
the real game, `scenes/game.tscn` (that's `project.godot`'s
`run/main_scene`). The debug browser isn't auto-launched: open
`godot --headless --path . scenes/main.tscn` (or load it directly in the
editor) to get the Classes/Progression/Updater data tables instead.

## Current playable slice

Hero and Heroine are always in the roster (no character-creation step);
fill out the rest of the 5-person active party from the other 8 classes,
respecting the 3-front/3-back slot caps -> a real turn-based battle
against a small fixed monster pack, driven entirely through actual UI:
pick a skill, pick a target if it needs one, repeat until your SP hits 0
(every kit guarantees a free 1-SP Light skill so there's never SP left
over), then the engine fast-forwards through enemy/ally-AI turns until
it's a party member's turn again -> a result screen (win pays full-share
XP to the whole roster) -> recruit again. End to end, for real, not just
headless tests. Engineer's Deploy Turret summons a minion that visibly
takes hits aimed at the Engineer until it falls -- the only class with one
so far.

What this is deliberately **not** yet:
* **No capital city / mission board / crafting / consignment store** --
  the enemy pack is a hardcoded pair of monsters, not a mission system.
  See DESIGN.md's "The Guild & the Capital City" and its Open Questions --
  none of that is designed in detail yet.
* **No persistent roster across runs** -- "Recruit again" starts a fresh
  roster each time rather than letting you reselect from who you already
  have. Full-share XP and a real roster/active-party-selection UI are a
  real feature, just not built yet (see DESIGN.md's "Party & Formation").
* **No story, no named NPCs, no capital city** -- Hero and Heroine are
  placeholder names, and the duplicate-class recruiting rule and
  reclassing are designed in DESIGN.md but not implemented yet.
* **No gear/equipment** -- dropped along with the old idle system's
  crafting; itemization needs the new crafting system designed first.
* **Only one minion-capable class** -- Engineer's Deploy Turret is the
  only one that exists; whether/which other classes get one is open.
* **Placeholder art** -- plain labels and buttons throughout. Real art is
  being produced outside this codebase (ChatGPT-generated); see DESIGN.md's
  "Presentation & UI direction".
* **No save/load** -- `GameState` is runtime-only.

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
Everything under DESIGN.md's "Open questions" (which class the duplicate-
recruit exemption now anchors to, whether more classes get a minion,
enemy AI depth, status effects, mission board/crafting/consignment
specifics, the story itself), plus: a persistent roster/active-party
selection UI, reclassing, gear/equipment, save/load, and offline-progress
or idle systems of any kind (deliberately -- see
`DEPRECATED-IDLE-DESIGN.md`), a verified-on-real-Windows auto-update
install step, and a verified-to-actually-run `installer` CI job (see
"Building & releasing" for both).
