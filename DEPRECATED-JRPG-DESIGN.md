> **Superseded.** This was the turn-based, menu-driven JRPG design (the
> second iteration of this project, after the original idle/auto-battler).
> The project has pivoted again, to a real-time MapleStory-style
> side-scrolling platformer -- see `DESIGN.md` for the current design.
> Kept here only for historical reference.

# Guildbound (working title) -- OLD turn-based JRPG design

**This is a full redesign.** Guildbound started as an idle/auto-battler
(Melvor-style wings, real-time production, tactic-driven auto-combat). That
whole direction is being scrapped. This document describes the new scope:
a traditional, turn-based JRPG about joining a mercenary guild out of a
capital city and going on missions. Nothing below is idle. Nothing ticks
while the game isn't open.

See `DEPRECATED-IDLE-DESIGN.md` for the old design, kept for reference only
-- none of it is the plan anymore.

## Pitch

You and your childhood friend set out from home to make your way as
adventurers. You end up joining a mercenary guild based out of the capital
city -- taking missions, earning a name, building a roster of allies met
along the way. The story is heavily scripted. Inheriting the guild
yourself is one possible direction the story could end up going, not a
guaranteed endpoint -- see "Story & Progression" below.

The guild is the game's spine: it's where the story gets dispatched to you
(main-quest missions alongside a standing pool of untimed side missions),
and it's meant to be a genuine source of replayability -- the goal is a
game you can lose hours in just doing whatever, not just a corridor to the
next cutscene. Combat is classic turn-based JRPG, built around a per-turn
Stamina Point system that rewards planning out a whole turn at once, not
just picking one move.

## Party & Formation

- **Active combat party: 5.** Formation is a **3-front/3-back slot grid**
  (6 slots) -- a 5-person party always leaves exactly one slot empty,
  which slot is a real tactical choice rather than everyone always
  standing shoulder to shoulder.
- **Every party slot has a paired minion slot.** Not every class can fill
  it -- only specific classes summon a minion at all (Engineer's Deploy
  Turret is the first; more may follow) -- but when a class can, its
  minion stands in that paired slot and **takes any hit aimed at its
  owner first**, regardless of attack type, until the minion itself falls.
  It's a personal shield a character brings with them, independent of the
  front/back reach rule.
- **The full roster travels with you at all times.** There's no "left
  behind in storage" party member who needs an awkward cutscene excuse to
  show back up -- everyone you've recruited is narratively present. You
  pick which 5 are in the active combat party from a party menu, any time,
  outside of battle.
- **Full-share XP.** Every battle's XP goes to the entire roster, not just
  the 5 who fought. The classic JRPG problem of a bench character being
  hopelessly underleveled by the time you need them doesn't happen here --
  deliberately. Fielding someone is a tactical choice, never a leveling
  requirement.

## Classes

- **No character creation.** There's no player-built avatar -- Hero and
  Heroine are two fixed, premade characters (a childhood-friend duo, one
  male, one female). "Hero" and "Heroine" are placeholder names; real
  names come whenever story content does.
- **Hero and Heroine each get their own signature class**, exclusive to
  them -- no recruit can ever be one. **Astral Blade** (Hero): a lunar/
  astral-themed front-line blade user whose attacks escalate from a plain
  physical strike into astral-infused magic damage. **Dawn Weaver**
  (Heroine): a solar-themed, heavy-hitting back-line mage whose signature
  move is a big heal/support spell on top of otherwise pure offense.
  Warrior and Cleric, their old placeholder classes, are ordinary
  recruitable classes again now that Hero/Heroine have their own.
- **Every recruited character (everyone except Hero/Heroine) has one
  fixed class for life.** What you see is what you get; there's no
  multiclass system for the general roster.
- **Hero and Heroine can reclass freely**, at a guild NPC in the capital,
  any time you're in town (not mid-battle) -- into any of the 10 common
  classes, presumably, though whether they can reclass *into each other's*
  signature class, or whether Astral Blade/Dawn Weaver are always
  available to switch back to, isn't decided. There's **one universal
  character level**, not a per-job level -- your level is your level
  regardless of which class it's currently plugged into, so reclassing
  never means re-grinding from scratch.
- **Duplicate-class rule, now unanchored.** This used to exempt "whichever
  class the player picked for their protagonist" from the one-copy-only
  rule. With Hero and Heroine now on classes no recruit can ever take,
  there's no natural class left to exempt -- either the rule is dropped
  (every one of the 10 common classes, Warrior/Cleric included, is a
  single named character to recruit) or it needs a new reason to exist.
  Not decided -- see Open Questions.

## Combat -- turn-based with a Stamina Point economy

Classic turn-based: initiative order, each character gets a turn, pick
actions, resolve, repeat. The twist is **Stamina Points (SP)**:

- Every character has an SP pool that **fully resets to max at the start
  of their turn** and **must be fully spent** that turn -- no banking
  leftover SP for later (the opposite of an Octopath-style Boost Point:
  you're never saving up, only ever fully committing each turn).
- Max SP is a stat like HP/ATK -- it varies by class and (eventually)
  gear/level, not a universal hardcoded number. (3 is the working
  placeholder value for early design/prototyping.)
- Attacks cost SP scaled to their weight: **Light = 1, Medium = 2,
  Heavy = 3** (exact numbers tunable; the shape -- light is cheap, heavy
  eats the whole turn -- is the point). A turn's actions must sum to
  exactly the character's current max SP, e.g. one Heavy, or Medium +
  Light, or three Lights.
- **Every character always has a Light attack (1 SP)**, guaranteed,
  regardless of class. This is what keeps the "spend it all exactly"
  constraint from ever producing an unspendable remainder -- there's
  always a 1-cost option to round out a turn.
- **Magic works the same SP-wise**, but heavy spells also carry a real
  mana cost on top of their SP cost -- a big spell costs both a full
  turn's SP *and* a large chunk of mana, so going nova is expensive on two
  resources at once, not just one.
- **Defend costs 1 SP and grants one stacking "armor point."** An armor
  point blunts the damage of the next hit the character takes, then
  breaks. Spending all 3 SP on Defend buys three armor points, mitigating
  up to three incoming hits that turn (at the cost of doing zero damage
  yourself). This makes Defend a real SP-spending choice, not a separate
  "half-turn" action bolted on the side -- it's exactly as filling-the-SP-
  bar as attacking is.

Enemy AI, status effects, elemental/weakness systems, and the exact
Light/Medium/Heavy damage curve are all still to be designed -- see Open
Questions.

## The Guild & the Capital City

No wings, no production stations, no idle ticking. The guild is a hub,
not an economy sim:

- **Mission board.** Story missions (heavily scripted, drive the plot)
  plus a pool of **random, untimed side missions** for gold/materials --
  pick one up when you want, no pressure, no expiry.
- **Guild crafters.** An NPC area where you hand over the specific
  materials a piece of gear needs, pay a (smaller) gold fee, and they
  craft it for you on the spot -- no real-time production timers, no
  stockpile/auto-sell economy behind it. A recipe is materials + gold in,
  item out.
- **Guild consignment store.** You can list items for the guild to sell
  on your behalf, for more than a vendor would pay outright -- a limited
  number of listing slots at a time, with more slots unlocked as you
  progress. Exact mechanics (how long a listing takes to sell, whether it
  can fail to sell, the guild's cut) are still open.
- **Vendors.** Plain, instant, lower-value sell-for-gold, same as any
  JRPG shop -- the simple option when you don't want to wait on a
  consignment listing.
- **Possible guildmaster endgame.** *If* the story ends up going that
  direction (not committed -- see "Story & Progression"), some lighter
  version of guild-management systems might return for an endgame. Not
  designed, not assumed, and explicitly *not* a return to the old
  idle-production loop.

## Story & Progression

Heavily scripted campaign: capital-city hub, named NPCs, a plot that
carries you from new recruit onward through the guild. **Becoming
guildmaster is a possible story direction, not a committed ending** -- it
depends on how the story actually develops during production, and nothing
should be built that assumes it's locked in. Actual story content -- the
plot itself, specific missions, named characters beyond "you and your
friend" -- is intentionally not designed yet; that comes later. This
document only needs to lock down the systems the story will run on top
of.

## Presentation & UI direction

Carried over in spirit from the old design: Octopath Traveler-style
presentation for the battle screen itself (real sprites eventually; boxes/
bars as placeholder in the meantime) is still the visual target for
combat. The old "Melvor-style dense menu" direction was specifically for
an idle economy's wall of numbers and doesn't really apply anymore -- the
capital city's guild services (mission board, crafters, consignment,
vendor) call for ordinary JRPG town-hub menus instead. Exact look is open.
Actual art (portraits, backgrounds, UI skinning) is being produced outside
this codebase (ChatGPT-generated); engineering work here stays in
placeholder boxes/labels/ColorRects with clear drop-in points for real art
later, same approach as before.

## Resolved

* **Hero and Heroine each have their own exclusive signature class**:
  Astral Blade (Hero, lunar/astral-themed front-line blade user, physical
  Light escalating into astral magic damage) and Dawn Weaver (Heroine,
  solar-themed back-line mage, strong offense with a signature heal/
  support Heavy spell). Warrior and Cleric -- their old placeholder
  classes -- are ordinary recruitable classes again. See "Classes" above.
* **Scope pivot: traditional turn-based JRPG, idle/auto-battle design
  fully retired.** See the top of this document.
* **Combat is turn-based with a must-spend-fully, resets-every-turn SP
  economy** (Light/Medium/Heavy costs, universal Light as a remainder-
  filler, Defend-as-stacking-armor-points, magic's extra mana cost on
  heavy spells). See "Combat" above.
* **Active party is 5, in a 3-front/3-back slot grid (one slot always
  empty); full roster travels with you and gets full-share XP regardless
  of who's actively fielded.** See "Party & Formation" above.
* **Every party slot has a paired minion slot**; only specific classes
  (Engineer's Deploy Turret, for now) can summon one, and a living minion
  takes any hit meant for its owner, any attack type, until it falls. See
  "Party & Formation" above.
* **No character creation -- Hero and Heroine are premade.** A fixed
  childhood-friend duo (one male, one female, placeholder names) with
  preset starting classes, replacing the earlier "player picks their own
  class" plan entirely.
* **Every character has one fixed class except Hero and Heroine**, who
  share one universal level and can reclass freely at a town NPC (never
  mid-battle). See "Classes" above. The duplicate-class rule (previously
  tied to "whichever class the player picked for themselves") needs a new
  anchor now that there's no player pick -- see Open Questions.
* **The guild is a capital-city hub, not a production sim**: mission
  board (story + untimed random side missions), pay-materials-and-gold
  crafters, a slot-limited consignment store, and plain vendor sale. No
  wings, no real-time ticking, no auto-sell. See "The Guild & the Capital
  City" above.

## Open questions / not decided yet

* Whether the duplicate-recruit exemption still exists at all now that
  Hero and Heroine are on their own exclusive classes (Astral Blade/Dawn
  Weaver) with no overlap into the common 10 -- dropped, so every common
  class (Warrior/Cleric included) is a single named recruit? Or does it
  need a new reason to exist?
* Whether Hero/Heroine can reclass into each other's signature class, and
  whether Astral Blade/Dawn Weaver stay available to switch back into
  once reclassed away.
* Whether more classes beyond Engineer get a minion, and what summoning
  one actually costs beyond SP long-term (a one-time resource? a cooldown?
  unlimited redeploys, like now?).
* Exact Light/Medium/Heavy SP costs and max-SP values per class (3 is a
  placeholder); how gear/level affect max SP.
* Enemy AI design for turn-based combat (replaces the old player-facing
  Tactic/gambit system, which was specifically for unattended auto-battle
  and doesn't fit manual combat the same way -- enemies still need some
  decision logic, just not one the player authors).
* Status effects, elemental/weakness systems, and whether Octopath-style
  "Break" is part of this at all (explicitly not adopting Boost Points,
  per the SP design above, but Break wasn't ruled in or out).
* Mission board specifics: mission types, how "random" missions are
  generated/rotated, reward curve.
* Crafting specifics: is every recipe available from the start, or
  gated/unlocked by story progress? Recipe discovery?
* Consignment store mechanics: listing duration, success/fail chance, the
  guild's cut, how slot count scales with progress.
* Story content itself -- plot, named NPCs and missions, and whether it
  actually heads toward a guildmaster ending or somewhere else entirely.
  Deliberately not started.
* Whether any guildmaster-endgame management layer returns, and in what
  form -- explicitly deferred, not idle production.
* Art direction, platform/export target, and the release/auto-update
  pipeline (`scripts/core/updater.gd`, the GitHub Actions release
  workflow) are assumed to carry over unchanged, but haven't been
  explicitly revisited for this pivot.
