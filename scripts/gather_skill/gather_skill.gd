class_name GatherSkill
## Skill in gathering (plans/fundamentals.md): aim decides *where*, rhythm decides *how hard*.
##
## Rhythm: tap the gather button right as the tool settles back into the ready stance (within
## BEAT_WINDOW either side) and the swing is on the beat. Each on-beat swing in a row on the same
## node counts for BEAT_STEP more (up to BEAT_MAX steps), its hit pitched a little higher; a run
## ending on the felling or breaking hit lands with a big finish. Holding the button still swings
## on its own, plain: mashing works, just slower.
##
## Aim: a weak spot on the node (WeakSpot, shown in one of several styles to compare). A hit on it
## counts SPOT_EXTRA more cuts, throws a big chunk and sounds heavier; then the spot moves.
##
## Both only add: a sloppy swing still works. A prototype, on in the playground only (`on`) until
## a style is picked; the valley plays as before.

static var on := false

const BEAT_WINDOW := 0.18  # s either side of the ready moment
const BEAT_STEP := 0.5
const BEAT_MAX := 3
const BEAT_PITCH := 0.035
const SPOT_EXTRA := 2
const BEAT_COLOR := Color("ffd98a")


## How much more an on-beat swing in a run of `beat` counts (1 = plain).
static func beat_scale(beat: int) -> float:
	return 1.0 + BEAT_STEP * mini(beat, BEAT_MAX) if on else 1.0
