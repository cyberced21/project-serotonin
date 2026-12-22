# Fishing sound sources

Picked by ear on the fishing page (plans/cozy-sound.md, phase 6). **CC0** Freesound recordings
(128 kbps previews) written over the synthesized clips in place, each matched to the loudness of
the clip it replaced, so the `*.tres` randomizers and the mix are unchanged.

| Files | Sound | Recording | Author | Source |
|-------|-------|-----------|--------|--------|
| cast_whip_01-04.wav | the cast | Casting Fishing Rod for Game Fishing SFX | el_boss | https://freesound.org/people/el_boss/sounds/853287/ |
| plip/plop/splosh_01-04.wav | the float landing (perfect: smaller, bad: bigger) | Water drop / Splash | bxyorna | https://freesound.org/people/bxyorna/sounds/410335/ |
| nibble_01-04.wav, tap_01-04.wav | nibbles, then firmer taps (a touch lower) | Water Drops | ReiyaManor | https://freesound.org/people/ReiyaManor/sounds/351623/ |
| flop_01-04.wav | the fish flopping on the bank | fish slap ground or snow writhing wet | kyles | https://freesound.org/people/kyles/sounds/450830/ |
| bloop_01-04.wav, hooked_01-04.wav | the take (float pulled under), and the strike moment (a touch lower) | Pebbles into a pond | HenKonen | https://freesound.org/people/HenKonen/sounds/682165/ |
| yank_01-04.wav | the yank that lands the fish | Medium Splash 1 | timgormly | https://freesound.org/people/timgormly/sounds/148317/ |
| spook_01-04.wav | a fish bolting | Stick Splashing Water Around | jc144940 | https://freesound.org/people/jc144940/sounds/178730/ |
| spear_hit_01-04.wav | the spear into the water | Splash 1 | lurpsis | https://freesound.org/people/lurpsis/sounds/444017/ |
| creak_01-04.wav, jerk_01-04.wav | the rod loading up, and its tip jerking (a touch higher) | Wood Creak Single V10 | Rudmer_Rotteveel | https://freesound.org/people/Rudmer_Rotteveel/sounds/506665/ |
| snap_01-04.wav | the line breaking | Rubber Band Snap | baidonovan | https://freesound.org/people/baidonovan/sounds/187354/ |

The thrown spear's (plans/spear.md), picked by ear on its own page, 2026-12-22; also **CC0**:

| Files | Sound | Recording | Author | Source |
|-------|-------|-----------|--------|--------|
| spear_draw_01.wav | drawing the spear back | Stretch - Short | NearTheAtmoshphere | https://freesound.org/s/676988/ |
| spear_throw_01.wav | the throw | Woosh (stick swung in the air) | Dalesome | https://freesound.org/s/352719/ |
| spear_cord_01.wav | the cord snapping tight | Rubber Band Snap | baidonovan | https://freesound.org/s/187354/ |
| spear_haul_01-04.wav | each pull on the cord | Fly Reel Fish Pulling Saricione | paulprit | https://freesound.org/s/563556/ |
| spear_thrash_01-04.wav | the fish fighting | Fish Jumping Splash 2 | paulprit | https://freesound.org/s/507091/ |
| spear_bed_01-04.wav | a miss, stuck in the bed | Mud Footsteps | Ultra-Edward | https://freesound.org/s/840086/ |
| spear_lift_01.wav | lifting the fish out | Splash 4 | lurpsis | https://freesound.org/s/444018/ |

The rod's talents (plans/levels.md, the Angler), picked by ear on their own page, 2026-12-22; also **CC0**:

| Files | Sound | Recording | Author | Source |
|-------|-------|-----------|--------|--------|
| rod_shiver_01.wav | Feel the take: the rod trembling before a real bite | nylon rope string fishing line handling tying tie tense friction | kyles | https://freesound.org/s/637732/ |
| rod_again_01.wav | Second strike: the fish grabs the hook again | Tiny Splash | dslrguide | https://freesound.org/s/321490/ |
| rod_wind_up_01.wav | Power cast: the long back-cast | Leather Stress 1 (Short) | Crinkem | https://freesound.org/s/501015/ |
| rod_far_cast_01.wav | Power cast: the line flying out | Fishing Rod Cast - Swoosh | mwchristian95 | https://freesound.org/s/725426/ |

Every fishing sound in use is now a recording. The unused clips from the old fight (reel, hiss,
bulge, strain, thrash, hoist, jump) are still synthesized; nothing plays them. Don't re-run
`tools/synth_fishing.py`: it would write over the recordings.
