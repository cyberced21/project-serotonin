# New tool models

Brand-new 3D models for every tier of every forged tool, replacing the palette-swapped ones
`make_models.py tool_tiers` built (same shapes, metal recoloured per tier).

## Every tool and tier (scripts/autoload/tools.gd LADDER)

| Tool | Tier 0 | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|---|
| pickaxe | Stone pick | Copper pick | Iron pick | Crystal pick |
| axe | Stone axe | Copper axe | Iron axe | Crystal axe |
| sickle | Stone sickle | Copper sickle | | |
| spear | Sharpened stick | Copper spear | Iron spear | Crystal spear |
| rod | Willow pole | Copper-reel rod | Iron-reel rod | Crystal rod |

18 models, `models/tools/<tool>_<tier>.glb`, plus their Forge-tab icons `art/icons/tool_<tool>_<tier>.png`
(`tools/blender/render_icons.py`). The old un-tiered `models/pickaxe.glb`, `axe.glb`, `spear.glb`,
`rod.glb` are only fallbacks (`Player.tool_model`, `RodFishing`) and stay as they are.

## What the game expects of a model (so they drop in with no code change)

- **Pick, axe, sickle**: grip at the origin, handle along Blender +Z (Godot +Y), the head's working
  end toward +Y (Godot -Z, forward). Head about 0.42 m (pick), 0.5 m (axe) up the handle. The
  block hand (`Hand*`, `block_hand`) at 0.16 m (0.12 m sickle).
- **Spear**: along Blender +Y from the grip, shaft from -0.27 m, point at ~1.2-1.35 m, hand at 0.42 m.
- **Rod**: along +Y; sections named `Butt`, `Mid`, `Tip`, each with its origin at its own base
  (`_section`), Tip 0.45 m long (`RodFishing.ROD_TIP_LENGTH`), line guides named `Guide*`.
- Coloured by palette swatch per face (UVs onto `art/palette.png`); the game draws them with
  `materials/node_palette.tres` as a material override, so no materials of their own.

## Steps

1. Style candidates for the pickaxe, all four tiers, on a page; the user picks.
2. All 18 in the picked style (`tools/blender/make_tools.py`), icons re-rendered.
3. Check headless + tests (fishing, swim, logging, ore_wall), stills of every tool in hand on a page.
