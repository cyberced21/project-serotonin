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
	[&"clapper", "The clapper", "Bram's grandfather swore he heard it ring in the Pinewood, one windy night. There's a glade at the forest's heart, he said. Follow the little stream up.",
			"Found in the glade. The last to leave carried it as far as the spring, and set it down where someone might come looking."],
	[&"crown", "The crown", "The loop she hung by went to the canyon with the last miners. Edda has an old page of theirs: \"left her under the middle mesa, dry and safe\".",
			"Found under the mesa. When the road over the pass closed, the miners were paid in bronze. They couldn't bring themselves to melt it."],
	[&"rim", "The rim", "The biggest piece, with the maker's words round it. Ollie says something bronze shines in the ice behind the falls, past where anyone digs.",
			"Found in the ice. \"I call them home\", say the maker's words. Nobody broke her in anger: she cracked in the cold, the winter nobody was left to ring her."],
]
const TOLD := "See the clock tower? Look up: an empty belfry. We had a bell you could hear at the pass, traveller. She's in pieces now, and the pieces are goodness knows where. I've pinned what we know to the noticeboard."

var _found: Dictionary[StringName, bool] = {}
## The mayor has spoken of it.
var told := false


func _ready() -> void:
	SaveGame.register(&"bell", self)
	changed.connect(Projects.changed.emit)  # (the casting goes up on the board)
	Projects.changed.connect(_on_projects)
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: changed.emit())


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
		out.append([p[1], p[3] if got else p[2], got])
	return out


## What it waits for now, in a line ("" when there's a project to pay, or it's hung).
func next_text() -> String:
	if is_hung():
		return "She hangs in the clock tower again."
	var left := PIECES.size() - _found.size()
	if left > 0:
		return "The great bell of the clock tower, in three pieces. %s still to find." % ["", "One", "Two", "Three"][left]
	if not is_cast() and Village.tier(FORGE) < FORGE_TIER:
		return "All three pieces are here. Greta needs her Crystal Forge to melt them down and cast the bell again."
	return ""


## What `building`'s villager has to say about it now, once ("" for nothing).
func line_for(building: StringName) -> String:
	if building != Village.TOWN_HALL or told or is_hung() or not is_open() or Village.tier(Village.TOWN_HALL) < FROM_HALL:
		return ""
	told = true
	SaveGame.mark_dirty()
	return TOLD


var _was := [false, false]


## Cast or hung since (paid for on the board, or ticked in the debug menu).
func _on_projects() -> void:
	var now := [is_cast(), is_hung()]
	if now != _was:
		_was = now
		changed.emit()


func to_dict() -> Dictionary:
	return {"found": _found.keys().map(func(id: StringName) -> String: return String(id)), "told": told}


func from_dict(d: Dictionary) -> void:
	_found.clear()
	for id in d.get("found", []):
		_found[StringName(id)] = true
	told = bool(d.get("told", false))
	changed.emit()
