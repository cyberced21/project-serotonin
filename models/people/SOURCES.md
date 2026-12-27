# Where the village people come from

Everything here may ship with the game: it is CC0 (public domain) or our own.

- **Bodies, faces, skins, eyes, brows, lashes:** MakeHuman's base mesh and system assets, through
  MPFB 2 (CC0). `tools/blender/people_kit.py` stops if an asset's file says anything but CC0.
- **Hair:** MakeHuman `ponytail01`, `short02`, `short04`, `braid01` (CC0). The buns, beards
  and Hartwell's moustache are ours, and so are the hats.
- **Shoes:** `culturalibre_male_boots`, `toigo_mj_cloth_shoes`, `toigo_ankle_boots_male` (CC0, MakeHuman community).
- **Clothes:** ours, tailored on the body's own shape by the same script.
- **Movements** (`clips.glb`): idle, talk, walk, stroll, brisk, sit, sit_talk, dance, fold_arms, carry
  and gather come from Quaternius' Universal Animation Library 1 and 2 (CC0), turned onto our
  skeleton. The rest (the trades, drinking, the fiddle, sleeping, cheering) are ours, and so are the
  tools: `tools/blender/people_clips.py`.

Not used on purpose: community hair and hats under AGPL or CC BY, and anything from Mixamo.

Remake them (Blender 5.2, MPFB 2): `people_kit.py -- greta` (or rosa, bram, hartwell, ollie, edda,
maud, rowan, trader, keeper, carter, or town_lucia and the other seven townsfolk), then
`people_clips.py`. `people_sheet.py` pictures a person in any clip. Check with `tools/test_people.gd`.
