# Environment art standard (ENVIRONMENT-043)

Primary visual reference: native NH_forest/NH_newforest sprites. Ground uses a compatible muted olive green ramp, foliage dark-to-light sampled from original forest sprites (115535, 2B7A48, 4F9756, 74AF62, 91C366, A6D674). These are material reference colors, not a whole-game forced palette. Preserve native species/fruit/flower identity.

## Mandatory intake

1. Search the existing game and compatible online asset/code sources before new work. Prefer one coherent atlas or compatible original art families. Record source paths/URLs, license if known, source and output SHA256, exact crop and operation. Do not claim existing proprietary assets are CC0. Check source art and actual engine screenshots before acceptance.
2. World tile = 32 px. Select sprites with comparable effective world pixel density, viewpoint, outline and light direction. Never upscale a low-detail source and call it a higher-quality sprite; replace incompatible silhouettes with existing better art, or commission/generate a matching set if necessary. Use nearest sampling. Do not enable linear smoothing to hide pixel differences. Continuous individual body and plant dimensions remain real; integer viewport scaling can be considered separately (Godot docs: https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html).
3. Apply explicit per-material palette mappings offline, not a global screen filter. Preserve hue-distinct fruits, species, flowers, water and transparent contours. Keep original art unchanged. Inspect enlarged contact sheet for accidental atlas neighbours, white boxes, misaligned frames, baked background, excessive outlines and artificial stretching.
4. Use original reusable visual layers when appropriate: e.g. fruit inventory bands choose composited native canopy + native fruit icons. No manually drawn placeholder assets. A sprite variant must reflect actual state rather than a second simulation.
5. Sprite foot/root, exact aspect and visible contact points are recorded. Tree branch positions and canopy masks, resource approach endpoints and render geometry must agree. New geometry revision must not change active occupied or reserved structures. Existing saves keep revision1/2 assets, with safe vacancy migration.
6. Run asset hash/alpha/size check, geometry/migration/stock-state check, actual rendered GPU screenshots and representative world movement/food/water/reload tests. Do not accept just because a file imports. A style change that changes a canopy mask is a behavior change and requires a natural-world regression.

## Implementation

tools/prepare_environment043_art.ps1 is reproducible against the native root; creates 29 candidate PNGs and environment043_manifest.json / environment043_masks.json. Only native source art, selected palette substitutions, alpha crops, and actual native berry-icon compositing. No new artist assets or hand-drawn substitutes. Old art files retained for existing saved revision geometry. Godot CanvasItem nearest sampling already present; do not change other scenes' filtering or viewport size without testing. External references reviewed: official Godot CanvasItem texture filter and multiple-resolution docs. No new third-party runtime dependency.

## Limits

This is the first coherent forest palette pass, not universal remaster. Small sprite detail and pixel grid can still differ because original art has different source resolutions and real body scale. Forest distribution, cave entrance appearance, lighting/shadows and water art remain candidates for later visual acceptance. Do not increase entity density as a visual-only operation; it changes real resource supply and navigation.
