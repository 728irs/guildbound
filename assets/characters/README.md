# Character art asset convention

Directory structure and file naming for the male/female character sprite
sheets. This is a **preparation pass only** -- see DESIGN.md's Presentation
& Art / Rendering, Camera & Sprite Standards sections for the full spec
this convention implements. Nothing in `game_world.gd` or `CombatBody2D`
reads from this tree yet; `CharacterVisual` (see
`scripts/world/character_visual.gd`) and the updated
`scenes/visual_scale_test.tscn` calibration scene are the only consumers
so far, by design -- real gameplay stays untouched until the rendered
character tests are approved.

## Canvas, foot anchor, filtering

Every frame is a 96x96 transparent (RGBA) PNG. The character's foot
anchor -- the point every layer aligns to, so layers composite with no
per-item offset table -- sits at pixel **(48, 88)** in that frame:
horizontally centered, 8px up from the bottom edge (an 8px margin below
the feet for a shadow/ground-overlap). Draw with hard pixel edges, no
anti-aliasing -- the project's texture filter is nearest-neighbor
(`rendering/textures/canvas_textures/default_texture_filter = 0` in
`project.godot`), so soft edges from the art generator will look
blurred rather than crisp once rendered.

## Directory layout

```
assets/characters/
  male/
    64/                         <- 64px-tall character variant
      body/<variant>/<state>_<frame>.png       (includes face/eyes -- see note below)
      hair_front/<variant>/<state>_<frame>.png
      hair_back/<variant>/<state>_<frame>.png
      clothing_default/<variant>/<state>_<frame>.png
    72/                         <- 72px-tall character variant (same layout)
  female/
    64/ ...
    72/ ...
  equipment/
    head/<item_id>/<height>/<state>_<frame>.png
    shoulders/<item_id>/<height>/<state>_<frame>.png
    chest/<item_id>/<height>/<state>_<frame>.png
    gloves/<item_id>/<height>/<state>_<frame>.png
    legs/<item_id>/<height>/<state>_<frame>.png
    boots/<item_id>/<height>/<state>_<frame>.png
    cape/<item_id>/<height>/<state>_<frame>.png
    belt/<item_id>/<height>/<state>_<frame>.png
    main_hand/<weapon_category_id>/<height>/<state>_<frame>.png
    off_hand/<weapon_category_id_or_item_id>/<height>/<state>_<frame>.png
```

Rings and necklaces are never drawn on the sprite (DESIGN.md: "ring/neck
never change the sprite"), so `ring_1`/`ring_2`/`neck`/`specialty` have
no folders here at all.

**64/72 are two full, separately-drawn art sets, not one scaled to the
other** -- DESIGN.md's standards keep both as genuine alternatives, not
a resize.

**Equipment is shared across genders by default**, keyed by item (or
weapon category), one set per height -- producing a full gendered art
set per equipped item would be a large multiplier on art volume for no
approved design reason yet. If a specific item ever needs gender-
specific art, add a `_female`/`_male` suffix to its folder
(`chest/goblin_hide_armor_female/64/...`) -- `CharacterVisual` checks
for that suffix before falling back to the shared one.

**Weapon slots are keyed by weapon *category*, not item id** -- matches
DESIGN.md's "weapon swing animations belong to the weapon type... reused
across every class that can wield it, not duplicated per class."
Category ids match `data/weapons.json` exactly (`one_handed_sword`,
`bow`, `mage_staff`, ...). A non-weapon off-hand item (shield, buckler,
focus) is keyed by its own item id instead, matching `data/items.json`.

**Armor slots are keyed by item id**, matching `data/items.json` exactly
(`head`/`shoulders`/`chest`/`gloves`/`legs`/`boots`/`cape`/`belt`).

**`body` includes face and eyes, drawn as one layer, not three.** There's
no appearance customization anymore (character creation was replaced by
two fixed presets, Kael and Lyra -- DESIGN.md's Phase 21/22): nothing
ever swaps face or eyes independently of the rest of the body, so there's
no reason to composite them separately. Only hair stays split
(`hair_front`/`hair_back`), and that's for equipment z-ordering (a
helmet needs to render between the two, with hair_back/a ponytail still
visible behind/below it), not customization.

## `<variant>`

Body/hair/clothing each support style variants (hair has short/long/
ponytail/bald in `data/appearance.json`, for example), but **this first
pass only needs one variant per layer**: use the literal folder name
`default`. Since there are only two fixed presets now, `body`'s variant
in practice is just "whatever Kael/Lyra look like" per gender folder --
there's no remaining reason to ever add a second `body` variant, unlike
`hair_front`/`hair_back`, which could still gain real style ids later
(`hair_front/short/`, `hair_front/long/`, ...) without any renderer
change if that's ever wanted.

## `<state>` and `<frame>`

One sub-folder's worth of frames per animation state, per DESIGN.md's
required set: `idle`, `run`, `jump`, `attack`, `hurt`, `death`,
`knockback`. (The weapon-type-specific part of "attack" is already
captured by which `main_hand`/`off_hand` weapon-category folder it's
in -- no need to repeat the category in the filename.)

Frame files: `<state>_<NN>.png`, zero-padded two-digit index starting at
`00` (`idle_00.png`, `idle_01.png`, `run_00.png`, ...). Frame *count* per
state isn't fixed by DESIGN.md -- use however many the animation needs;
`CharacterVisual` discovers frames by counting sequential files rather
than expecting an exact number. Default playback rate is 12-15 FPS per
the approved spec.

## What to actually draw first

Not every permutation above needs art before anything is useful to test:
1. `male/72/` and `female/72/` body + hair_front + hair_back +
   clothing_default, `default` variant, `idle` state only (a handful of
   frames) -- enough to validate the foot anchor/frame/mirroring pipeline
   end to end in the calibration scene.
2. Add `run`/`jump`/`hurt`/`death`/`knockback` once idle checks out.
3. `64/` heights and equipment layers are a separate pass after that.

See the ChatGPT asset-production handoff doc for the full production
spec (mirroring convention for asymmetric equipment, etc.).
