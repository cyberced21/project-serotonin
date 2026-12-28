extends Node
## The Lantern Festival (plans/ending.md, phase 4): once the great bell hangs in the tower and all eight
## of the town's buildings are mended, the mayor announces it the next morning. Three days of getting
## ready follow: the square changes each morning (FestivalSquare), and there are three small jobs, none
## of them needed: fish for Ollie's grill, wheat for Rosa's bread, logs for the bonfire (FestivalPlace). The
## third day is the festival's own, and it waits for you. Old-town maps only. Saved: the day, what's been given
## and who has had their say.

signal changed
## A morning of it has come (1, 2, 3).
signal day_came(day: int)
signal given(job: StringName, amount: int)

const DAYS := 3
## Every one of these, mended (this tier or better).
const TOWN: Array[StringName] = [&"town_hall", &"tavern", &"baker_cottage", &"home", &"smithy", &"woodcutter", &"fisher", &"prospector_cottage"]
const MENDED := 2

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

## 0 till it's announced, then 1 to DAYS; it stays at the last till the festival's been held.
var day := 0
var _given: Dictionary[StringName, int] = {}
var _said: Dictionary[StringName, int] = {}  # building -> the last day they spoke of it
var _news := 0  # a morning's news not told yet: you're still in bed


func _ready() -> void:
	SaveGame.register(&"festival", self)
	DayNight.day_broke.connect(_on_day)
	set_process(false)


## It's been announced: the square's being made ready.
func is_on() -> bool:
	return Bell.here() and day > 0


## The bell's up and the town's mended: it's announced the next morning.
func can_start() -> bool:
	return Bell.here() and Bell.is_hung() and to_mend().is_empty()


## The buildings still to be mended for it.
func to_mend() -> Array[StringName]:
	return TOWN.filter(func(id: StringName) -> bool: return Village.tier(id) < MENDED)


## What it waits for, for the bell's page on the board ("" once it's on).
func waits_text() -> String:
	if day > 0 or not Bell.is_hung():
		return ""
	var left := to_mend()
	if left.is_empty():
		return "The mayor has been seen counting lanterns. He'll have news in the morning."
	var names: Array[String] = []
	for id in left:
		names.append("your home" if id == &"home" else "the " + String(Village.get_def(id).display_name).trim_prefix("The ").to_lower())
	return "The mayor wants to hold the Lantern Festival again, as soon as the whole town is mended. Still to mend: %s." % ", ".join(names)


func page_text() -> String:
	return PAGE[clampi(day, 1, DAYS) - 1]


# --- the jobs ---------------------------------------------------------------------------------------

func amount(job: StringName) -> int:
	return _given.get(job, 0)


func is_done(job: StringName) -> bool:
	return amount(job) >= int(JOBS[job]["need"])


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
	var left := int(JOBS[job]["need"]) - amount(job)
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
	if not is_on() or not LINES.has(building) or _said.get(building, 0) >= day:
		return ""
	_said[building] = day
	SaveGame.mark_dirty()
	return LINES[building][day - 1]


## What the townsfolk have to say of it today.
func folk_lines() -> Array[String]:
	var out: Array[String] = []
	if is_on():
		out.assign(FOLK[day - 1])
	return out


# --- the days ---------------------------------------------------------------------------------------

func _on_day() -> void:
	if day == 0 and not can_start() or day >= DAYS:
		return
	set_day(day + 1)


func set_day(d: int) -> void:
	day = clampi(d, 0, DAYS)
	SaveGame.mark_dirty()
	changed.emit()
	if day > 0:
		day_came.emit(day)
		_news = day
		set_process(true)


## The morning's news, once you're up and about.
func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var hud := get_tree().get_first_node_in_group("hud")
	if player == null or hud == null or player.get("cutscene"):
		return
	hud.call("announce", NEWS[_news - 1][0], NEWS[_news - 1][1], Color("ffd98f"))
	_news = 0
	set_process(false)


func to_dict() -> Dictionary:
	var g := {}
	for k in _given:
		g[String(k)] = _given[k]
	var s := {}
	for k in _said:
		s[String(k)] = _said[k]
	return {"day": day, "given": g, "said": s}


func from_dict(d: Dictionary) -> void:
	day = clampi(int(d.get("day", 0)), 0, DAYS)
	_given.clear()
	for k: String in d.get("given", {}):
		if JOBS.has(StringName(k)):
			_given[StringName(k)] = int(d["given"][k])
	_said.clear()
	for k: String in d.get("said", {}):
		_said[StringName(k)] = int(d["said"][k])
	_news = 0
	set_process(false)
	changed.emit()
