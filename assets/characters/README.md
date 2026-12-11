# Character art asset convention

Directory structure and file naming for the male/female character sprite
sheets. See DESIGN.md's **Skins & Visual Identity** section for the full
decision this convention implements: appearance is driven entirely by
**skins** -- one complete, flattened sprite set per skin, independent of
equipped gear (equipping something changes stats only, never how the
character looks -- see Equipment & Appearance / Equipment Economy, Rarity,
and Crafting for the stat side, which this doesn't touch at all).

## Canvas, foot anchor, filtering

Every frame is a 240x240 transparent (RGBA) PNG. The character's foot
anchor sits at pixel **(120, 220)** in that frame: horizontally centered,
20px up from the bottom edge (a 20px margin below the feet for a
shadow/ground-overlap). This is the standing-height-176px convention
(2026-12-11, supersedes the old 96x96/72px canvas -- same proportions,
scaled up; see DESIGN.md's Skins & Visual Identity for why). Draw with
hard pixel edges, no anti-aliasing --
the project's texture filter is nearest-neighbor
(`rendering/textures/canvas_textures/default_texture_filter = 0` in
`project.godot`), so soft edges from the art generator will look
blurred rather than crisp once rendered. Since a skin is one flattened
image rather than several layers composited at runtime, the foot anchor
is no longer there to keep independently-drawn pieces aligned to each
other -- it's just a consistent placement convention across skins/states/
frames, so switching skins or advancing frames doesn't make the
character jump around on screen.

## Directory layout

```
assets/characters/
  male/
    skins/
      <skin_id>/
        <state>_<frame>.png
  female/
    skins/
      <skin_id>/ ...
```

Each `<skin_id>` is one complete, independently-produced character
look -- every required state's frames live under it. There is no
body/hair/clothing/equipment layering and no `64`/`72` height split
anymore (that was the old modular-equipment-layer convention; see
DESIGN.md's Skins & Visual Identity for why it was dropped). A given
character (Kael or Lyra) only ever has one gender's worth of skins --
`CharacterVisual` doesn't mix genders -- but the skin roster itself can
still grow over time as more are unlocked/produced.

## `<state>` and `<frame>`

One sub-folder's worth of frames per animation state, per DESIGN.md's
required set: `idle`, `run`, `jump`, `attack`, `hurt`, `death`,
`knockback`.

Frame files: `<state>_<NN>.png`, zero-padded two-digit index starting at
`00` (`idle_00.png`, `idle_01.png`, `run_00.png`, ...). Frame *count* per
state isn't fixed by DESIGN.md -- use however many the animation needs;
`CharacterVisual` discovers frames by counting sequential files rather
than expecting an exact number. Default playback rate is 12-15 FPS per
the approved spec.

## Production notes (from DESIGN.md's Skins & Visual Identity)

* **Keep a locked reference image per skin** and hand it back to the art
  tool on every subsequent frame/state request for that same skin,
  rather than generating each frame independently -- image generation is
  good at frame-by-frame animation but drifts (line weight, palette,
  proportions) across independent generations without a reference to
  anchor to. This is the fix for the "Frankenstein" problem the old
  layered approach had, simplified here since there's only one flattened
  image per frame to keep consistent now, not several.
* A skin needs its full animation set to be actually usable in game, but
  nothing requires producing every state before anything can be tested --
  `idle` first (a handful of frames) is enough to validate a new skin end
  to end, same as the old pipeline's "what to actually draw first"
  guidance.
* **Baking down from higher-resolution source art:** generate at
  whatever size the art tool is comfortable with, then Lanczos-resize to
  176px content height, then apply a mild sharpen (`UnsharpMask`, radius
  0.8, percent 60, threshold 2) to recover crispness the resize softens.
  Don't go further than that -- a stronger sharpen introduces color-
  fringing halos, and color quantization/posterizing destroys color
  fidelity the source art already has rather than improving it. Flat,
  deliberately simplified/less-shaded art styles (chunky cel-shading,
  bold outlines) hold up noticeably better at this size than smooth,
  gradient-heavy illustration styles, since there's less fine detail
  being thrown away in the first place -- worth asking the art tool for
  directly rather than only fixing it in post.
