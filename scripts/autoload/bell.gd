extends Node
## The great bell (plans/ending.md): the clock tower's bell, lost when the town emptied. Once the
## town hall is mended the mayor tells of it and the noticeboard has a page for it; its three pieces
## lie out in the valley (BellPiece, put out by BellQuest), and with all three in Greta's hands and
## the Crystal Forge burning it's cast anew, then hung (both noticeboard projects: Projects.SPOTS,
## bell_cast and bell_hang, which wait on need_met). Old-town maps only. Saved: what's found and
## whether the mayor has told of it; cast and hung are the projects'.

signal changed
## A piece picked up, just now.
signal found(piece: StringName)

const CAST := &"bell_cast"
const HANG := &"bell_hang"
## The town hall tier the mayor speaks up at, and Greta's forge that's hot enough for it.
const FROM_HALL := 2
const FORGE := &"smithy"
const FORGE_TIER := 4

## The pieces: [id, name, the clue on the board's page, what it tells once found].
const PIECES := [
	[&"clapper", "The clapper", "An old woodcutters' tale has it ringing in the Pinewood, one windy night, with nobody there to ring it.",
			"Found in the glade at the Pinewood's heart. The last to leave carried it as far as the spring, and set it down where someone might come looking."],
	[&"crown", "The crown", "The loops she hung by went off to the canyon with the last miners. An old page of theirs says: \"left her in the dry, under the middle mesa\".",
			"Found under the mesa. When the road over the pass closed, the miners were paid in bronze. They couldn't bring themselves to melt it."],
	[&"rim", "The rim", "The biggest piece, with the maker's words round it. Something bronze is said to shine in the ice, up where Frostveil falls.",
			"Found in the ice. \"I call them home\", say the maker's words. Nobody broke her in anger: she cracked in the cold, the winter nobody was left to ring her."],
]
## Who knows more of each: [piece, their building, what they say the first time you ask, and the
## plainer clue the board has from then on (or after PLAINER_DAYS)].
const KNOWS := [
	[&"clapper", &"woodcutter", "The bell's clapper? My grandfather heard it, he swore. There's a glade right at the Pinewood's heart, by a spring. No path goes there. Find the little stream and follow it up.",
			"Bram: there's a glade at the forest's heart, by a spring. No path goes there. Follow the little stream up to it."],
	[&"crown", &"prospector_cottage", "The bell's crown! It's in the cave under the middle mesa, at the very end. Part of the roof has come down on it since. Bring a copper pickaxe, or better, and break the rock off it.",
			"Edda: it's at the end of the cave under the middle mesa, with a fallen rock on it. A copper pickaxe will break it."],
	[&"rim", &"fisher", "Bronze, behind the falls. I've seen it wink when the light's right. You can walk in behind the water, along the wet ledge. It's deep in, though, past two walls of ice, and the second wants an iron pickaxe.",
			"Ollie: walk in behind Frostveil's falls, along the wet ledge. It's in the last chamber, past two walls of ice. The second wants an iron pickaxe."],
]
## Days with the page up till a clue gets plainer by itself, and till the map has a ring round the place.
const PLAINER_DAYS := 3
const MAP_DAYS := 6
const RING := 45.0  # (m)
const TOLD := "See the clock tower? Look up: an empty belfry. We had a bell you could hear at the pass, traveller. She's in pieces now, and the pieces are goodness knows where. I've pinned what we know to the noticeboard."
## Greta, the first time you come by with one, two and all three in her yard.
const GRETA := ["That's bell bronze. The town's bell! Leave it by my wall, I'll keep the rain off it. Bring me the rest and we'll see.",
		"Two of three. I've been tapping them when nobody's looking. She still has a voice in there.",
		"All of her. I can cast her whole again, but not in this fire. It wants a Crystal Forge, and good new metal to go with the old."]

## The line you choose for the new bell (great_bell.py's NEW_WORDS, in the same order).
const LINES: Array[String] = ["AND HOME THEY CAME", "NO ROAD IS TOO LONG", "THE LAMPS ARE LIT"]

## The line chosen, by its place in LINES.
var line := 0
## It's on its way up the tower (BellScene): not in the belfry yet, whatever is_hung says.
var going_up := false
var _found: Dictionary[StringName, bool] = {}
## The mayor has spoken of it.
var told := false
## Who you've asked about their piece (by piece), and days the page has been up.
var _asked: Dictionary[StringName, bool] = {}
var days := 0
## The rock's off the crown (it lies free to pick up).
var crown_free := false
var _greta := 0  # how many pieces she's had her say about


func _ready() -> void:
	SaveGame.register(&"bell", self)
	changed.connect(Projects.changed.emit)  # (the casting goes up on the board)
	Projects.changed.connect(_on_projects)
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: changed.emit())
	DayNight.day_broke.connect(_on_day)


## This map has the clock tower, and so a bell to find.
func here() -> bool:
	return Maps.old_town()


## The board has a page for it: the mayor's hall is mended, or you've already found a piece.
func is_open() -> bool:
	return here() and (Village.tier(Village.TOWN_HALL) >= FROM_HALL or not _found.is_empty())


func has_piece(id: StringName) -> bool:
	return _found.has(id)


func pieces_found() -> int:
	return _found.size()


func is_cast() -> bool:
	return Projects.is_done(CAST)


## Up in the tower (always, on a map with no quest for it).
func is_hung() -> bool:
	return not here() or Projects.is_done(HANG)


## Everything's there to cast it but the metal.
func can_cast() -> bool:
	return not is_cast() and need_met(&"bell:cast")


## Hanging in the belfry, to be seen and rung.
func in_tower() -> bool:
	return is_hung() and not going_up


## Pays for the casting, with the line LINES[i] on it. False if it can't be yet.
func cast(i: int) -> bool:
	if not can_cast() or not Projects.can_pay(CAST):
		return false
	line = clampi(i, 0, LINES.size() - 1)
	return Projects.pay(CAST)


func find(id: StringName) -> void:
	if _found.has(id):
		return
	_found[id] = true
	SaveGame.mark_dirty()
	changed.emit()
	found.emit(id)
	SaveGame.save()  # (progress worth keeping right away)


static func piece_name(id: StringName) -> String:
	for p in PIECES:
		if p[0] == id:
			return p[1]
	return ""


## What a piece tells, once found.
static func story(id: StringName) -> String:
	for p in PIECES:
		if p[0] == id:
			return p[3]
	return ""


## A bell project's need (Projects).
func need_met(need: StringName) -> bool:
	match need:
		&"bell:cast":  # what's to be cast: every piece here, and a forge that can melt them
			return here() and _found.size() == PIECES.size() and Village.tier(FORGE) >= FORGE_TIER
		&"bell:hang":
			return here() and is_cast()
	return false


## The board's page: [heading, text, found] per piece, then what comes next.
func page() -> Array[Array]:
	var out: Array[Array] = []
	for p in PIECES:
		var got := _found.has(p[0])
		out.append([p[1], p[3] if got else (_plainer(p[0]) if clue_level(p[0]) > 0 else p[2]), got])
	return out


## What it waits for now, in a line ("" when there's a project to pay, or it's hung).
func next_text() -> String:
	if is_hung():
		return ("She hangs in the clock tower again. " + Festival.waits_text()).strip_edges()
	var left := PIECES.size() - _found.size()
	if left > 0:
		return "The great bell of the clock tower, in three pieces. %s still to find." % ["", "One", "Two", "Three"][left]
	if can_cast():
		return "All three pieces are here, and the mould is ready in Greta's yard. She'll want 40 copper, 10 gold, 4 crystal and 20 coal."
	if not is_cast() and Village.tier(FORGE) < FORGE_TIER:
		return "All three pieces are here. Greta needs her Crystal Forge to melt them down and cast the bell again."
	return ""


## What `building`'s villager has to say about it now, once ("" for nothing).
func line_for(building: StringName) -> String:
	if is_hung() or not is_open():
		return ""
	if building == Village.TOWN_HALL and not told and Village.tier(Village.TOWN_HALL) >= FROM_HALL:
		told = true
		SaveGame.mark_dirty()
		return TOLD
	if building == FORGE and _found.size() > _greta and not is_cast():
		_greta = _found.size()
		SaveGame.mark_dirty()
		if _greta == PIECES.size() and Village.tier(FORGE) >= FORGE_TIER:
			return "All of her, and a fire that can melt her. The mould's out in the yard. Bring the new metal, and have a think about her words."
		return GRETA[_greta - 1]
	for k in KNOWS:
		if k[1] == building and not _found.has(k[0]) and not _asked.has(k[0]):
			_asked[k[0]] = true
			SaveGame.mark_dirty()
			changed.emit()
			return k[2]
	return ""


## How plain a piece's clue is: 0 as first pinned up, 1 what the one who knows says of it (asked, or
## after a few days), 2 with a ring on the map as well.
func clue_level(piece: StringName) -> int:
	if days >= MAP_DAYS:
		return 2
	return 1 if days >= PLAINER_DAYS or _asked.has(piece) else 0


## (Signed by whoever told you; unsigned if it came by itself.)
func _plainer(piece: StringName) -> String:
	for k in KNOWS:
		if k[0] == piece:
			var said: String = k[3]
			if _asked.has(piece):
				return said
			said = said.get_slice(": ", 1)
			return said.left(1).to_upper() + said.substr(1)
	return ""


## Rings for the map round the pieces still out, once their clues are that plain: {pos, radius}. The
## piece is somewhere in the ring, not at its middle.
func map_rings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var quest := get_tree().get_first_node_in_group("bell_quest") as BellQuest
	if quest == null or not is_open():
		return out
	for p in PIECES:
		if not _found.has(p[0]) and clue_level(p[0]) >= 2:
			var at := quest.place_of(p[0])
			if at.is_finite():
				var off := Vector2.from_angle(float(hash(p[0]) % 628) / 100.0) * RING * 0.45
				out.append({"pos": Vector2(at.x, at.z) + off, "radius": RING})
	return out


func _on_day() -> void:
	if is_open() and _found.size() < PIECES.size():
		days += 1
		SaveGame.mark_dirty()
		changed.emit()


func free_crown() -> void:
	crown_free = true
	SaveGame.mark_dirty()
	changed.emit()


var _was := [false, false]


## Cast or hung since (paid for on the board, or ticked in the debug menu).
func _on_projects() -> void:
	var now := [is_cast(), is_hung()]
	if now != _was:
		_was = now
		changed.emit()


func to_dict() -> Dictionary:
	return {"found": _found.keys().map(func(id: StringName) -> String: return String(id)), "told": told,
			"asked": _asked.keys().map(func(id: StringName) -> String: return String(id)), "days": days,
			"crown_free": crown_free, "greta": _greta, "line": line}


func from_dict(d: Dictionary) -> void:
	_found.clear()
	for id in d.get("found", []):
		_found[StringName(id)] = true
	told = bool(d.get("told", false))
	_asked.clear()
	for id in d.get("asked", []):
		_asked[StringName(id)] = true
	days = int(d.get("days", 0))
	crown_free = bool(d.get("crown_free", false))
	_greta = int(d.get("greta", 0))
	line = clampi(int(d.get("line", 0)), 0, LINES.size() - 1)
	going_up = false
	changed.emit()
