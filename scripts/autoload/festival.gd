extends Node
## The Lantern Festival (plans/ending.md, phase 4): once the great bell hangs in the tower and all eight
## of the town's buildings are mended, the mayor announces it the next morning. Three days of getting
## ready follow: the square changes each morning (FestivalSquare), and there are three small jobs, none
## of them needed: fish for Ollie's grill, wheat for Rosa's bread, logs for the bonfire (FestivalPlace). The
## third day is the festival's own, and it waits for you. Its night (phase 5) starts when you come to the
## square after dark (FestivalNight, FestivalScene): the lanterns, the party, the mayor's speech, and you
## ring the bell. Time stands still from the first lantern till then; sleep through it and it's held the next
## evening instead. The morning after, the square is itself again.
## After that there's a smaller one every EVERY days (plans/ending.md, phase 7): announced the day before, half
## the jobs' asking, and a word from the mayor in place of the speech. Two families move in after the first.
## Old-town maps only. Saved: the day, how far the night has come, what's been given and who has had their say.

signal changed
## A morning of it has come (1, 2, 3).
signal day_came(day: int)
signal given(job: StringName, amount: int)
## The night's gone on a step (Night).
signal night_changed

## How far the festival's night has come: not begun, everyone out on the square, the speech done and the
## rope yours, the bell rung.
enum Night { NONE, PARTY, ROPE, RUNG }

## The hour its night can begin from (VillagerDay.evening_hours), and when everyone's off home; and the
## time of day it stands still at till the bell's rung.
const FROM := 20.4
const TILL := 25.0
const BLUE_HOUR := 0.873

const DAYS := 3
## Every one of these, mended (this tier or better).
const TOWN: Array[StringName] = [&"town_hall", &"tavern", &"baker_cottage", &"home", &"smithy", &"woodcutter", &"fisher", &"prospector_cottage"]
const MENDED := 2

## The later, smaller festivals: this many days from one to the next, and what a job asks then (a share).
const EVERY := 16
const SMALL_SHARE := 0.5
## The families who move in after the first: [how many days after it, their name, the house, the news].
const FAMILIES := [
	[2, "The Marlows", "house_03", "The Marlows have moved in on the square, with a barrel, a cello and far too many boxes."],
	[5, "The Penhales", "house_05", "The Penhales are here, from over the pass. They heard the bell and asked whose it was."],
]

const FISH: Array[StringName] = [&"perch", &"trout", &"grayling", &"pike", &"char", &"salmon"]
const LOGS: Array[StringName] = [&"wood", &"birch", &"pine", &"oak"]
const WHEAT: Array[StringName] = [&"wheat"]
## The jobs: what's taken (the cheapest you have first) and how many, whose they are, and what's said
## of them on the board, asking, with some of it brought, and with all of it.
const JOBS := {
	&"fish": {"items": FISH, "need": 8, "who": &"fisher", "title": "Fish for the grill", "what": "fish", "place": "Ollie's grill",
		"note": "Ollie's grill stands at the south end of the square, by the fountain. Any fish will do.",
		"some": "Keep them coming! There's a lot of hungry folk in this valley.",
		"all": "That's plenty! Nobody goes home hungry, not on my watch.", "done": "Ollie has all the fish he needs. The whole square smells of it."},
	&"wheat": {"items": WHEAT, "need": 12, "who": &"baker_cottage", "title": "Wheat for Rosa's bread", "what": "wheat", "place": "Rosa's bread table",
		"note": "Rosa's table is in front of the bakery. She has seed to spare, and wheat ripens in a day if it's watered.",
		"some": "Lovely. I'll have this milled before supper.",
		"all": "That's every loaf seen to. You'll have the first one, still warm.", "done": "Rosa has flour enough for the whole town."},
	&"logs": {"items": LOGS, "need": 30, "who": &"woodcutter", "title": "Logs for the bonfire", "what": "logs", "place": "The bonfire",
		"note": "The ring of stones on the west side of the square. Any logs will do.",
		"some": "It's growing. Higher than that, though! They should see it from the pass.",
		"all": "Now that's a bonfire. Bram says it's stacked straight, and he never says that.", "done": "The bonfire is stacked as high as a man."},
}

const NEWS := [["The Lantern Festival", "Three days from now the town lights its lanterns again. There's a notice on the board."],
	["Two days to go", "Tables and flags are out on the square."],
	["Festival day", "The stage is up. Come to the square when the sun goes down."]]
const NEWS_SMALL := ["Lanterns tomorrow", "It's festival time again, a small one. The strings are going up on the square."]
const TODAY_SMALL := ["Festival day", "Lanterns tonight. Come to the square when the sun goes down."]
const WAITED := ["They waited for you", "Nobody would light a lantern without you. Come to the square tonight."]
const MORNING_AFTER := ["The morning after", "The square's swept, and somebody is still humming."]
const HELD := "You rang her on the night of the Lantern Festival, and the whole valley heard. She rings at noon and at dusk now."
const NEXT := " The lanterns come out again in %s."
const PAGE_SMALL := ["\"Lanterns tomorrow night! A small one this time. I am told I said that about my speech.\" (Mayor Hartwell)",
	"Tonight! The lanterns are lit when the sun goes down, and somebody has to ring the bell."]
const PAGE := ["\"The bell is home, and so are we. In three days we light the lanterns, as we did when I was a boy. All are welcome. Bring an appetite.\" (Mayor Hartwell)",
	"Two days to go. The strings are up, the tables are out, and the mayor is practising his speech on the pigeons.",
	"Today! Everything's ready. The lanterns are lit when the sun goes down."]

## What each of them says about it, once a day (building -> a line for each day).
const LINES := {
	&"town_hall": ["A festival, traveller! We haven't had one since the road closed. I shall be giving a speech. A short one. Fairly short.",
		"I've cut the speech to eleven pages. My wife's clock says that's still an hour.", "Three sentences. Rosa has my notes, and she won't give them back."],
	&"fisher": ["I'm doing the grill! Eight good fish should do it, any sort. It's down by the fountain, just drop them there.",
		"Everybody wants to tell me how to grill a fish. Everybody!", "Coals are laid. I've not been this nervous since my first boat."],
	&"baker_cottage": ["Bread for the whole valley, in three days! I could do with some wheat, love. Twelve sheaves. My table's just outside.",
		"I've been up since three. I haven't been this happy in years.", "Don't you dare eat before you come tonight."],
	&"woodcutter": ["You can't have a festival without a fire. There's a ring laid on the square. Thirty logs, and I don't mind which.",
		"I'll look at how it's stacked. I won't say anything. I'll just look.", "Dry wood, no wind. It'll burn like a story."],
	&"smithy": ["I've made two hundred hooks for the lanterns. If you find one in your boot, that's where it went.",
		"I keep looking up at her. She hasn't rung yet, not properly. That's for you to do.", "Tonight, then. I'll be the one crying. It'll be the smoke."],
	&"tavern": ["I'm rolling out every barrel I have. And I've found the old fiddle players. Both of them!",
		"Long tables, that's the secret. Nobody can sulk at a long table.", "The fiddles are tuned. More or less."],
	&"prospector_cottage": ["Lanterns on the water, that was the best of it. One each, all the way down under the bridge.",
		"I danced on that square when I was twenty. Mind your toes, I plan to do it again.", "I've put on my good boots. Look! There's hardly any mud on them."],
}
const FOLK := [["Three days! What do I wear?", "Have you seen the lanterns going up?", "My mother told me about the festival. I never thought I'd see one."],
	["You can already smell Rosa's oven from the pass.", "I'm sitting at the end of that table there. I've told everyone.", "They say the mayor's written a speech. Bring a cushion."],
	["Tonight! Have you ever seen so many lanterns?", "The children won't sit still, and neither can I.", "I've got my river lantern ready. It took me three goes."]]

## The later ones: what each says the day before and on the day, and that night; the mayor's few words.
const LINES_SMALL := {
	&"town_hall": ["Lanterns tomorrow! No speech this time. A few words. A very few.", "I've written the few words on my cuff, so nobody can take them off me."],
	&"fisher": ["Grill's coming out again. Four fish would see us right.", "Same grill, same apron. I washed one of them."],
	&"baker_cottage": ["Festival bread again, love! Half a dozen sheaves would do it, if you're passing the field.", "It's in the oven. Follow your nose."],
	&"woodcutter": ["Small festival, small fire. Fifteen logs.", "It's stacked. I looked. It's fine."],
	&"smithy": ["I only had to make six new hooks. We're getting careful.", "I'll stand under the tower again tonight. I like to feel her in my boots."],
	&"tavern": ["The fiddles never went back in their cases, truth be told.", "Save me a dance. Or a game of dice, if your feet hurt."],
	&"prospector_cottage": ["I've folded my lantern already. I'm getting quick at it.", "Good boots, clean socks. I'm ready."],
}
const FOLK_SMALL := [["Tomorrow! I've still got my lantern from last time.", "Is it that time again? Good."],
	["Tonight! We've got our places at the table.", "It's the river I come for. All those little lights."]]
const FEW_WORDS := "My few words, then. Thank you all for coming home. That's all of them. Go on, my friend, ring her!"
const SMALL_NIGHT := {
	&"town_hall": "Look at them all. I used to be able to name everyone on this square. Now I have to ask.",
	&"fisher": "Second helpings tonight! There's always second helpings.",
	&"baker_cottage": "You came! I put a loaf by for you, just in case.",
	&"woodcutter": "Good fire. Sit a while.",
	&"smithy": "She sounds better every time. Bronze settles in, like people do.",
	&"tavern": "Your cup's on the table there. No, that one. The big one.",
	&"prospector_cottage": "I'd have come over the pass on my hands and knees for this. Now it's a short walk. Funny old life.",
}

const NIGHT_FOLK: Array[String] = ["I'd forgotten what this square sounds like full.", "My lantern's got my grandmother's name on it.", "Dance with somebody! It's the rule.",
	"Look up. No, go on, look up.", "I came back for this. I think I'm staying.", "Have you tried the bread? Have you tried the fish? Have you tried them together?"]
const RUNG_FOLK: Array[String] = ["They'll have heard her on the other side of the pass!", "I cried. I'm not ashamed. Everybody cried.", "Mine went under the bridge first. I was watching."]

## What each of them thanks you for on the night: the first of theirs that's true ([what you did, the
## words]; see _did). "%s" is your dog's name.
const THANKS := {
	&"town_hall": [["bell", "You found her, all three pieces of her. I'd looked at that empty belfry for so long I'd stopped seeing it. Thank you, my friend."]],
	&"fisher": [["job:fish", "Every fish on this grill is one of yours! I only turned them over. Thank you."],
		["project:fountain", "I listen to that fountain of yours when I can't sleep. Best sound on dry land."],
		["", "You mended my roof before you'd mended your own. I haven't forgotten."]],
	&"baker_cottage": [["job:wheat", "That's your wheat they're all eating, love. Look at their faces. That was you."],
		["project:terrace", "You built me a terrace, and now I have people to bake for. Thank you, love."],
		["", "This oven was cold for years. You came by with an armful of wood, and look at us now."]],
	&"woodcutter": [["job:logs", "Thirty logs, all of them yours, and it burns like a story. Thank you."],
		["project:benches", "I sat on your bench this morning and did nothing at all. Been years. Thank you."],
		["", "First time you picked up an axe, I looked away. Now half this town stands on what you cut."]],
	&"smithy": [["bell", "You carried her home to me in pieces, and trusted me with the fire. Nobody ever gave me better work."]],
	&"tavern": [["addons:tavern", "You built my tavern up better than it ever was. Your cup's never empty here, you hear me?"],
		["", "I had the key to a ruin. Now there's a queue at my bar. That's your doing."]],
	&"prospector_cottage": [["project:canyon_hut", "That hut you built down in the canyon? I slept there on Tuesday. Slept like a girl. Thank you."],
		["dog", "I've seen you and %s come up that road in all weathers. Made an old woman feel less alone out there."],
		["project:canyon_bridge", "A bridge across the sky! I went over it twice, just because I could. Thank you."],
		["", "Everyone told me the canyon was finished. You went down there and proved them wrong. Thank you."]],
}
## ...and after that.
const AGAIN := {
	&"town_hall": "Tell me when you're ready, and I'll say my few words.",
	&"fisher": "Take one! Mind the bones.", &"baker_cottage": "Eat something, love.", &"woodcutter": "Stand on this side. Smoke's going the other way.",
	&"smithy": "Soon, now. She's waiting for you up there.", &"tavern": "There's dice on the table there, if you fancy your luck.",
	&"prospector_cottage": "I told you I'd dance on this square again. Mind your toes!",
}
const AGAIN_ROPE := {&"town_hall": "Well, go on! The rope's by the tower door. She's yours to ring."}
const AGAIN_RUNG := {&"town_hall": "I had a fourth sentence. I've decided to keep it.", &"smithy": "It was the smoke. I told you it'd be the smoke.",
	&"prospector_cottage": "One each, all the way down under the bridge. Just as it was."}

## 0 till it's announced, then 1 to DAYS; it stays at the last till the festival's been held.
var day := 0
var _given: Dictionary[StringName, int] = {}
var _said: Dictionary[StringName, int] = {}  # building -> the last day they spoke of it
## How far its night has come, and how many festivals there have been.
var night := Night.NONE
var held := 0
## Days since the last one, and how many of FAMILIES have moved in.
var since := 0
var families := 0
var _thanked: Dictionary[StringName, bool] = {}  # who's thanked you tonight
var _news: Array = []  # [title, line] not told yet: you're still in bed


func _ready() -> void:
	SaveGame.register(&"festival", self)
	DayNight.day_broke.connect(_on_day)
	set_process(false)


## It's been announced: the square's being made ready.
func is_on() -> bool:
	return Bell.here() and day > 0


## It's one of the later, smaller ones.
func is_small() -> bool:
	return held > 0


## The day it's announced on: the first has three days of getting ready, the later ones two.
func first_day() -> int:
	return DAYS - 1 if is_small() else 1


## What `job` asks for this time.
func need(job: StringName) -> int:
	return ceili(int(JOBS[job]["need"]) * (SMALL_SHARE if is_small() else 1.0))


## The bell's up and the town's mended: it's announced the next morning.
func can_start() -> bool:
	return Bell.here() and held == 0 and Bell.is_hung() and to_mend().is_empty()


## The buildings still to be mended for it.
func to_mend() -> Array[StringName]:
	return TOWN.filter(func(id: StringName) -> bool: return Village.tier(id) < MENDED)


## What it waits for, for the bell's page on the board ("" once it's on).
func waits_text() -> String:
	if day > 0 or not Bell.is_hung():
		return ""
	if held > 0:
		var left_ := maxi(EVERY - since, 1)
		return HELD + (" Old Rowan is back, and waiting by your door." if RowanWalk.is_on() else NEXT % ("%d days" % left_ if left_ > 1 else "a day"))
	var left := to_mend()
	if left.is_empty():
		return "The mayor has been seen counting lanterns. He'll have news in the morning."
	var names: Array[String] = []
	for id in left:
		names.append("your home" if id == &"home" else "the " + String(Village.get_def(id).display_name).trim_prefix("The ").to_lower())
	return "The mayor wants to hold the Lantern Festival again, as soon as the whole town is mended. Still to mend: %s." % ", ".join(names)


func page_text() -> String:
	if is_small():
		return PAGE_SMALL[clampi(day - first_day(), 0, 1)]
	return PAGE[clampi(day, 1, DAYS) - 1]


# --- the jobs ---------------------------------------------------------------------------------------

func amount(job: StringName) -> int:
	return _given.get(job, 0)


func is_done(job: StringName) -> bool:
	return amount(job) >= need(job)


## How many you have with you that `job` could use.
func have(job: StringName) -> int:
	var n := 0
	for item: StringName in JOBS[job]["items"]:
		n += int(Inventory.items.get(item, 0))
	return n


## Hands over what you have for `job`, up to what it still wants, the plainest first. How many.
func give(job: StringName) -> int:
	if not is_on():
		return 0
	var left := need(job) - amount(job)
	var n := 0
	for item: StringName in JOBS[job]["items"]:
		var k := mini(int(Inventory.items.get(item, 0)), left - n)
		if k > 0 and Inventory.spend({item: k}):
			n += k
	if n > 0:
		_given[job] = amount(job) + n
		SaveGame.mark_dirty()
		given.emit(job, n)
		changed.emit()
		SaveGame.save()
	return n


# --- what they say ----------------------------------------------------------------------------------

## What `building`'s villager says of it today, once ("" for nothing). One whose job is done says so.
func line_for(building: StringName) -> String:
	if not is_on() or is_night() or not LINES.has(building) or _said.get(building, 0) >= day:
		return ""
	_said[building] = day
	SaveGame.mark_dirty()
	return LINES_SMALL[building][clampi(day - first_day(), 0, 1)] if is_small() else LINES[building][day - 1]


## What the townsfolk have to say of it today.
func folk_lines() -> Array[String]:
	var out: Array[String] = []
	if is_night():
		out.assign(RUNG_FOLK if night == Night.RUNG else NIGHT_FOLK)
	elif is_on():
		out.assign(FOLK_SMALL[clampi(day - first_day(), 0, 1)] if is_small() else FOLK[day - 1])
	return out


# --- the days ---------------------------------------------------------------------------------------

func _on_day() -> void:
	if night == Night.RUNG:  # (it's been held: the square is itself again)
		held += 1
		since = 0
		_given.clear()
		_said.clear()
		set_day(0)
		_tell(MORNING_AFTER)
		return
	if night != Night.NONE:  # (slept through: this evening, then)
		set_night(Night.NONE)
		_tell(WAITED)
		return
	if day == 0 and held > 0:
		_another_day()
		return
	if day == 0 and not can_start() or day >= DAYS:
		return
	set_day(day + 1)


## A morning between two festivals: a family moves in, or it's nearly time for the next.
func _another_day() -> void:
	since += 1
	SaveGame.mark_dirty()
	if families < FAMILIES.size() and since >= int(FAMILIES[families][0]):
		families += 1
		_tell(["New neighbours", FAMILIES[families - 1][3]])
	if since >= EVERY - 1:
		set_day(first_day())
	else:
		changed.emit()


func set_day(d: int) -> void:
	day = clampi(d, 0, DAYS)
	set_night(Night.NONE)
	SaveGame.mark_dirty()
	changed.emit()
	if day > 0:
		day_came.emit(day)
		_tell((TODAY_SMALL if day == DAYS else NEWS_SMALL) if is_small() else NEWS[day - 1])


## `news` ([title, line]) for you, once you're up and about.
func _tell(news: Array) -> void:
	_news = news
	set_process(true)


# --- the night --------------------------------------------------------------------------------------

## Its evening has come and it hasn't begun: it does when you come to the square.
func can_begin() -> bool:
	var h := VillagerDay.evening_hours(DayNight.time)
	return is_on() and day == DAYS and night == Night.NONE and h >= FROM and h < TILL


## Everyone's out on the square for it.
func is_night() -> bool:
	if night == Night.NONE or not is_on():
		return false
	var h := VillagerDay.evening_hours(DayNight.time)
	return h >= 18.0 and h < TILL


func set_night(n: Night) -> void:
	if n == night:
		return
	if night == Night.NONE or n == Night.NONE:
		_thanked.clear()
	night = n
	if n in [Night.PARTY, Night.ROPE]:
		DayNight.time = BLUE_HOUR
	DayNight.hold = n in [Night.PARTY, Night.ROPE]
	SaveGame.mark_dirty()
	night_changed.emit()


## What `building`'s villager says to you tonight: their thanks first.
func night_line(building: StringName) -> String:
	if not _thanked.has(building):
		_thanked[building] = true
		SaveGame.mark_dirty()
		if is_small() and SMALL_NIGHT.has(building):
			return SMALL_NIGHT[building]
		for t: Array in THANKS.get(building, []):
			if _did(t[0]):
				return String(t[1]) % Companion.dog_name if String(t[1]).contains("%s") else String(t[1])
	var more: Dictionary = AGAIN_ROPE if night == Night.ROPE else AGAIN_RUNG if night == Night.RUNG else {}
	return more.get(building, AGAIN.get(building, ""))


func has_thanked(building: StringName) -> bool:
	return _thanked.has(building)


## Whether you've done `what` ("" is always so): "bell", "dog", "job:<job>", "project:<id>", "addons:<building>".
func _did(what: String) -> bool:
	var of := StringName(what.get_slice(":", 1)) if what.contains(":") else &""
	match what.get_slice(":", 0):
		"dog":
			return Companion.has_dog and Companion.dog_name != ""
		"job":
			return is_done(of)
		"project":
			return Projects.is_done(of)
		"addons":
			return Village.tier(of) >= 4
	return true


## The morning's news, once you're up and about.
func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var hud := get_tree().get_first_node_in_group("hud")
	if player == null or hud == null or player.get("cutscene"):
		return
	hud.call("announce", _news[0], _news[1], Color("ffd98f"))
	_news = []
	set_process(false)


func to_dict() -> Dictionary:
	var g := {}
	for k in _given:
		g[String(k)] = _given[k]
	var s := {}
	for k in _said:
		s[String(k)] = _said[k]
	return {"day": day, "given": g, "said": s, "night": int(night), "held": held, "since": since, "families": families,
			"thanked": _thanked.keys().map(func(id: StringName) -> String: return String(id))}


func from_dict(d: Dictionary) -> void:
	day = clampi(int(d.get("day", 0)), 0, DAYS)
	_given.clear()
	for k: String in d.get("given", {}):
		if JOBS.has(StringName(k)):
			_given[StringName(k)] = int(d["given"][k])
	_said.clear()
	for k: String in d.get("said", {}):
		_said[StringName(k)] = int(d["said"][k])
	held = int(d.get("held", 0))
	since = int(d.get("since", 0))
	families = clampi(int(d.get("families", 0)), 0, FAMILIES.size())
	night = (clampi(int(d.get("night", 0)), 0, Night.RUNG) if day == DAYS else Night.NONE) as Night
	_thanked.clear()
	for id in d.get("thanked", []):
		_thanked[StringName(id)] = true
	DayNight.hold = night in [Night.PARTY, Night.ROPE]
	_news = []
	set_process(false)
	changed.emit()
	night_changed.emit()
