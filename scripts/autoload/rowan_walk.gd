extends Node
## Rowan's walk (plans/ending.md, phase 6): from the morning after the Lantern Festival Old Rowan is
## at your door, and walks you round the places of the first day once more, up to the bench on the
## lookout. This keeps how far you've come (saved); RowanPlace puts him out, RowanWalker is the man.
## Nothing's missed: say "later", wander off or go to bed, and he's at your door again with the next
## place still to come.

signal changed

## The places, in order: [id, what he says there (one after the other), a drawing of it back then].
## A loop from one end of the valley to the other, so nobody walks back the way they came.
const STOPS := [
	[&"grove", ["Everything you mended started as one of these."], ""],
	[&"rocks", ["And as a bit of this. The day you came, that canyon hadn't heard a pickaxe in years."], ""],
	[&"smithy", ["Here. I drew this before I left you to it.", "Cold as a well, it was. Now listen to it."], "smithy"],
	[&"board", ["Not one notice on it. Nobody to ask, and nobody to ask it of."], "board"],
	[&"market", ["And this was where the market used to stand."], "market"],
	[&"river", ["Your lantern went under this bridge. Mine's still in my pack. Next time."], ""],
	[&"bench", ["I kept sheep up here for forty years. I never saw so many chimneys smoking.",
		"I came back to see if you needed a hand.", "You don't. The valley's in good hands.",
		"Take my crook. I've nothing left to go looking for."], ""],
]
## The market's place while the stall still isn't built.
const NO_MARKET := "I drew this so I'd remember where the market stood. Still grass. There's time."
const HELLO := "There you are! I heard her on the far side of the pass."
const ASK := "I heard the bell, so I turned round. Walk with me? I'd like to see it all again."
const ASK_ON := "Shall we go on? There's more I want to see."
const ASK_WALKING := "Tired? We can finish another day. I'll be by your door."
const LATER := "No hurry. I kept sheep. I'm good at waiting."
const COME := "Come on, then."
const WAITS := "Take your time."
const CLIMB := ["One more. It's up the hill, so take it slowly.", "Nearly there. Don't turn round yet."]
const SIT := "Sit down with me."
const STAY := "Go on, I'll sit a while."

## How many places you've been to with him.
var stops := 0
## You've sat with him on the bench, and the crook's yours.
var done := false
## ...and picked up. Till then it leans on the bench.
var crook_taken := false
## The credits have been all the way through, once.
var credits_seen := false


func _ready() -> void:
	SaveGame.register(&"rowan_walk", self)


## He's back, and there's still some of the walk to go.
func is_on() -> bool:
	return Bell.here() and Festival.held > 0 and not done


func next_stop() -> StringName:
	return STOPS[stops][0] if stops < STOPS.size() else &""


func lines(stop: StringName) -> Array:
	for s in STOPS:
		if s[0] == stop:
			return [NO_MARKET] if stop == &"market" and get_tree().get_first_node_in_group("market_stall") == null else s[1]
	return []


func drawing(stop: StringName) -> String:
	for s in STOPS:
		if s[0] == stop:
			return s[2]
	return ""


func seen(stop: StringName) -> void:
	if stop != next_stop():
		return
	stops += 1
	done = stops >= STOPS.size()
	SaveGame.mark_dirty()
	changed.emit()


func take_crook(at: Vector3) -> void:
	if crook_taken or not done:
		return
	crook_taken = true
	Trophies.found(&"crook", at)["where"] = "the lookout"
	SaveGame.mark_dirty()
	changed.emit()


func credits_done() -> void:
	credits_seen = true
	SaveGame.mark_dirty()


## From the start again (the debug menu).
func again() -> void:
	from_dict({})
	SaveGame.mark_dirty()


func to_dict() -> Dictionary:
	return {"stops": stops, "done": done, "crook": crook_taken, "credits": credits_seen}


func from_dict(d: Dictionary) -> void:
	stops = clampi(int(d.get("stops", 0)), 0, STOPS.size())
	done = bool(d.get("done", false)) or stops >= STOPS.size()
	if done:
		stops = STOPS.size()
	crook_taken = done and bool(d.get("crook", false))
	credits_seen = bool(d.get("credits", false))
	changed.emit()
