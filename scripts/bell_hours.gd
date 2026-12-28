class_name BellHours
extends Node
## The great bell's daily round (plans/ending.md, phase 7): once you've rung her at the first Lantern
## Festival she rings by herself, at noon and as the sun goes down. Not when the hour's slept through or
## skipped, nor on a festival's evening: that one's yours to ring. Made by VillageDecor.

## [clock hour, strokes]
const HOURS := [[12.0, 5], [20.0, 3]]
## Under her festival voice (dB).
const DB := -5.0
## More of a day than this at once isn't time going by.
const JUMP := 0.01

var _last := -1.0


func _process(_delta: float) -> void:
	var now := DayNight.time
	var was := _last
	_last = now
	if was < 0.0 or Festival.held == 0 or not Bell.in_tower() or now < was or now - was > JUMP:
		return
	for h: Array in HOURS:
		var at := VillagerDay.time_at(h[0])
		if was < at and now >= at and not (h[0] > 12.0 and Festival.day == Festival.DAYS):
			ring(h[1])


func ring(strokes: int) -> void:
	for f: Fixture in get_tree().get_nodes_in_group("fixture"):
		if f.great_bell and not f.great_bell.is_ringing():
			f.great_bell.ring(strokes, DB)
