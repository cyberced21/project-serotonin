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
## His old hut on the hill is mended, and he lives there: from the morning after the walk.
var home := false
var _said := -1  # the last of his lines he said, and whether he's said one today
var _said_today := false
const HOME_NEWS := ["Smoke on the hill", "Old Rowan has mended his hut up by the lookout. He says the kettle's always on."]
## What he has to say, one a day, round and round.
const HOME_LINES: Array[String] = [
	"I cut myself a new crook. It's not a patch on yours.",
	"Noon and dusk. I don't need a clock any more, and I never had one.",
	"This is the best seat in the valley. I should know, I tried them all.",
	"The sheep went to my cousin over the pass. They write. Well, he does.",
	"I count chimneys of an evening now. It sends me off quicker than sheep ever did.",
	"Kettle's on. It's always on. That's the whole secret of living on a hill.",
	"The roof leaked in one place. I moved the bed. Then I mended the roof.",
	"I thought I'd miss the road. I thought about it for a whole morning.",
	"You can hear the mill from here when the wind's right. Couldn't, before you.",
	"I drew the town again yesterday. I needed a bigger sheet.",
	"Somebody waved at me from the square this morning. I waved back with both arms.",
	"Rosa sends a loaf up with whoever's passing. Nobody's ever just passing.",
	"Sit a while if you like. Nothing up here is in a hurry.",
	"A fox comes by at night. We don't talk, but we get along.",
]
const HOME_DOG := "Bring %s up any time. He's the only one who listens to my sheep stories."
const HOME_LANTERNS := ["Lanterns soon! I'm coming down for it. I've packed twice.", "I've folded a lantern. That's one more than last time."]
const HOME_FIRE := "Mine went in the water at last. I watched it all the way to the bridge."
const HOME_AGAIN: Array[String] = ["Still here. So's the view.", "Mind your step going down.", "Come up again tomorrow."]


func _ready() -> void:
	SaveGame.register(&"rowan_walk", self)
	DayNight.day_broke.connect(_on_day)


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


## The next morning he's in his old hut.
func _on_day() -> void:
	_said_today = false
	if done and not home:
		home = true
		Festival.call("_tell", HOME_NEWS)
		changed.emit()
	SaveGame.mark_dirty()


## What he says at home: something new each day, then a word or two more if you ask again.
func home_line() -> String:
	if Festival.is_night():
		return HOME_FIRE
	if _said_today:
		return HOME_AGAIN.pick_random()
	_said_today = true
	SaveGame.mark_dirty()
	if Festival.is_on():
		return HOME_LANTERNS[clampi(Festival.day - Festival.first_day(), 0, 1)]
	_said += 1
	if _said % 5 == 4 and Companion.has_dog and Companion.dog_name != "":
		return HOME_DOG % Companion.dog_name
	return HOME_LINES[_said % HOME_LINES.size()]


## From the start again (the debug menu).
func again() -> void:
	from_dict({})
	SaveGame.mark_dirty()


func to_dict() -> Dictionary:
	return {"stops": stops, "done": done, "crook": crook_taken, "credits": credits_seen, "home": home, "said": _said, "said_today": _said_today}


func from_dict(d: Dictionary) -> void:
	stops = clampi(int(d.get("stops", 0)), 0, STOPS.size())
	done = bool(d.get("done", false)) or stops >= STOPS.size()
	if done:
		stops = STOPS.size()
	crook_taken = done and bool(d.get("crook", false))
	credits_seen = bool(d.get("credits", false))
	home = done and bool(d.get("home", false))
	_said = int(d.get("said", -1))
	_said_today = bool(d.get("said_today", false))
	changed.emit()
