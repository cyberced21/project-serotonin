class_name TownCrowd
extends Node3D
## The old town's townsfolk (plans/old-town.md, phase 8): a handful while it's faded, more with each
## building bettered, most on market day (the days the trader's in). By day they come out of the
## rows' houses to the stalls, stand talking, sit at the café or on a bench, stroll the square and go
## home; each open stall has its keeper from morning to evening. TownLife makes it. Near ones move
## every frame, far ones a few times a second, and with nobody near the town they aren't moved at all.

## How many are about at midday: at first, for each betterment (MarketRows.mended(), up to 16), and
## the same again on market day.
const FEW := 6.0
const EACH := 0.75
const MARKET_FEW := 3.0
const MARKET_EACH := 0.25
## The share of them that's out by the hour (hour, share).
const HOURS := [Vector2(6.4, 0.0), Vector2(8.0, 0.7), Vector2(9.5, 1.0), Vector2(12.5, 1.0), Vector2(14.0, 0.65), Vector2(16.0, 0.85),
	Vector2(18.0, 1.0), Vector2(19.6, 0.7), Vector2(21.0, 0.25), Vector2(22.4, 0.0)]
const OPENS := 7.2
const SHUTS := 19.0
## How far their homes are from the square's middle, at most.
const HOMES := 48.0
## Within these of you (m) they move every frame, 30 and 15 times a second; else FAR. Past ASLEEP the
## whole crowd stands still, unseen, and is about its day again when you're back.
const NEAR := 18.0
const MID := 35.0
const EDGE := 65.0
const FAR := 0.16
const ASLEEP := 150.0
const THINKS := 0.4
## A jump in the day's time this big (a night slept through) and everyone's just where they'd be.
const JUMP := 0.02
## Spots of its own on the green (offsets, metres): pairs who stand talking, and things to look at
## [offset, what's looked at].
const CHATS: Array[Vector2] = [Vector2(-11.6, 9.0), Vector2(12.2, -5.6), Vector2(7.2, 8.4), Vector2(-7.4, -8.2), Vector2(13.4, 6.4), Vector2(-14.6, -2.2), Vector2(2.4, -8.6), Vector2(-3.0, 8.3)]
const SIGHTS := [[Vector2(-13.9, -10.9), &"noticeboard"], [Vector2(13.0, 9.0), &"fountain/0"], [Vector2(-12.9, 7.4), &"well/0"], [Vector2(-9.2, -8.4), &""]]
## The festival's night (Festival): this many out, whoever's stall it is; couples who dance before the stage
## (the middle of each, offsets) and places round the bonfire (how many, how far out).
const FESTIVE := 34
const FESTIVE_SMALL := 27
## Each family that's moved in since (Festival.families): this many more about.
const FAMILY := 2.0
const DANCES: Array[Vector2] = [Vector2(-5.0, -6.9), Vector2(-2.6, -6.2), Vector2(-0.3, -7.3), Vector2(4.6, -6.3), Vector2(6.8, -7.2)]
const DANCE_APART := 0.55
const FIRESIDE := 7
const FIRE_OUT := 2.3
const NIGHT_LIKES := {&"shop": 0.7, &"chat": 1.0, &"cafe": 1.2, &"bench": 0.2, &"look": 0.3, &"stroll": 0.4, &"dance": 7.0, &"fire": 1.1}
const STAY := {&"dance": Vector2(45, 110), &"fire": Vector2(25, 70), &"shop": Vector2(12, 28), &"chat": Vector2(35, 80), &"cafe": Vector2(60, 140), &"bench": Vector2(50, 110), &"look": Vector2(8, 20), &"stroll": Vector2(0.2, 3.0), &"post": Vector2(1e9, 1e9)}
## How likely each is, by day, and in the evening once the stalls are shut.
const LIKES := {&"shop": 1.2, &"chat": 1.0, &"cafe": 1.0, &"bench": 0.4, &"look": 0.25, &"stroll": 0.7}
const EVENING := {&"shop": 0.0, &"chat": 1.0, &"cafe": 1.0, &"bench": 0.2, &"look": 0.15, &"stroll": 1.4}
## The villagers have the benches at dusk, from this hour.
const BENCHES_TILL := 17.8

const LINES: Array[String] = ["Morning! Mind the pigeons.", "Lovely light on the walls today.", "I only came out for bread. That was an hour ago.",
	"You're the one putting the town right, aren't you?", "My grandmother was born on this square.", "Good to see a new face about."]
const EVENING_LINES: Array[String] = ["Evening! Best part of the day, this.", "One more turn of the square, then supper.", "Hear the crickets starting?"]
const MARKET_LINES: Array[String] = ["Market day! You can't move for baskets.", "The trader's in. Have you seen what she's brought?", "I tell myself I'll just look. I never just look."]
## Said once a building's been bettered to a tier: [building, tier, line].
const NEWS := [[&"baker_cottage", 2, "Have you smelled Rosa's oven since you mended it? I follow my nose now."], [&"baker_cottage", 3, "There's a queue at Rosa's by eight these days."],
	[&"tavern", 2, "Maud's lit the tavern fire again. We'd nearly forgotten how."], [&"tavern", 3, "Fiddle music till all hours at Maud's. I'm not complaining."],
	[&"town_hall", 2, "The mayor's stopped apologising for the town hall roof."], [&"town_hall", 3, "Hartwell shows the town hall to everyone. Twice."],
	[&"smithy", 2, "You can hear Greta's hammer from the square again."], [&"fisher", 2, "Ollie's fish are so fresh they look surprised."],
	[&"woodcutter", 2, "Bram's timber is in half these roofs now."], [&"prospector_cottage", 2, "Edda told me a story about a gold vein. It took all afternoon."],
	[&"home", 2, "Your place is looking handsome, neighbour."], [&"home", 3, "We point out your house to visitors, you know."]]
## Said once the first festival's been held, and by (and of) each family that's moved in since.
const AFTER_LINES: Array[String] = ["That's her! Noon already?", "I set my supper by the bell now.", "I found a lantern caught in the reeds this morning. I let it go again."]
const FAMILY_LINES := [["We're the Marlows, just moved in. Is it always this friendly?", "Have you heard the Marlows' cello? Whoever's playing it is getting better."],
	["We're new here. We heard a bell from the far side of the pass and came to see.", "The Penhales asked me where the bell came from. I said, sit down, it's a good story."]]
const FADED_LINES: Array[String] = ["It was a proper town once. Look at that plaster.", "There used to be a market under that roof, you know.", "My shutters fell off in spring. Nobody left to mend them."]

var paths: VillagePaths
var spots: Array[Dictionary] = []
## For tests and pictures: this many out, whatever the hour (-1: as the day goes).
var forced := -1

var _folk: Array[Townsperson] = []
var _homes: Array[Vector3] = []
var _keepers := {}  # post's name -> Townsperson
var _dirty := true
## The festival's speech and river (FestivalScene) have them: nobody goes about their own evening.
var _staged := false
var _asleep := true
var _think_in := 0.0
var _last_time := -1.0
var _terrain: Terrain3D
var _hall: TownHouse
var _wants: Array[Townsperson] = []  # waiting for a physics tick to find their way
var _ring := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _said_last := ""


func _ready() -> void:
	add_to_group("town_crowd")
	_rng.randomize()
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: _dirty = true)
	Projects.changed.connect(func() -> void: _dirty = true)


static func market_day(tree: SceneTree) -> bool:
	var trader := tree.get_first_node_in_group("trader")
	return trader != null and bool(trader.call("visiting"))


## How many there are at midday.
func size() -> int:
	if Festival.is_night():
		return festive()
	var m := float(MarketRows.mended())
	var n := FEW + EACH * m + ((MARKET_FEW + MARKET_EACH * m) if market_day(get_tree()) else 0.0)
	return roundi(n + FAMILY * Festival.families)


## How many are out on the festival's night.
func festive() -> int:
	return (FESTIVE_SMALL if Festival.is_small() else FESTIVE) + roundi(FAMILY * Festival.families)


## The share of them that's out at hour `h`.
static func share(h: float) -> float:
	for i in range(1, HOURS.size()):
		if h < HOURS[i].x:
			return 0.0 if h < HOURS[0].x else remap(h, HOURS[i - 1].x, HOURS[i].x, HOURS[i - 1].y, HOURS[i].y)
	return 0.0


func out() -> Array[Townsperson]:
	return _folk.filter(func(p: Townsperson) -> bool: return p.is_out())


## How busy the square is, 0..1 (Ambience: the market's hum).
func bustle() -> float:
	return clampf(out().size() / 22.0, 0.0, 1.0)


## Everyone out stands where a scene wants them: `places` are [at, facing (yaw), clip]. Those without one stay
## where they are. Till `release`.
func gather(places: Array) -> void:
	_staged = true
	_wants.clear()
	var free := _folk.filter(func(p: Townsperson) -> bool: return not p.is_player())
	while free.size() < places.size():
		var p := _new_face()
		if p == null:
			break
		free.append(p)
	for i in mini(places.size(), free.size()):
		var s := {"kind": &"scene", "at": places[i][0], "yaw": places[i][1], "clip": places[i][2], "seat": null, "by": null, "with": [], "stay": Vector2(1e6, 1e6), "id": ""}
		(free[i] as Townsperson).put(s)
		(free[i] as Townsperson).left = 1e6


## Those a scene has, to a clip of its own.
func staged_play(clip: StringName) -> void:
	for p in _folk:
		if p.is_out() and p.spot.get("kind") == &"scene":
			p.spot["clip"] = clip
			p.set("_clip_in", _rng.randf_range(0.0, 0.5))


## Back to their evening: at once (`now`: behind a black screen), or walking there.
func release(now := false) -> void:
	_staged = false
	for p in _folk:
		if p.is_out() and p.spot.get("kind") == &"scene":
			p.left = 0.0
			if p.keeper and not now:
				_wants.append(p)
	if now:
		_dirty = true
		_last_time = -1.0


## The floor under `p`: the ground, a footbridge, the market hall's paving.
func floor_at(p: Vector3) -> float:
	var deck := Footbridge.deck_over(get_tree(), p)
	if not is_nan(deck):
		return deck
	var h: float = _terrain.data.get_height(p) if _terrain and _terrain.data else NAN
	if is_nan(h):
		return p.y
	if _hall and _hall.covers(Vector2(p.x, p.z), -0.1):
		h += MarketRows.HALL_FLOOR
	return h


func seat_free(seat: Node3D, who: Townsperson) -> bool:
	if not seat.is_visible_in_tree():
		return false
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("seat") == seat:
		return false
	var by: Variant = seat.get_meta(&"taken_by") if seat.has_meta(&"taken_by") else null
	return not is_instance_valid(by) or by == who


func line_for(p: Townsperson) -> String:
	var h := VillagerDay.hours(DayNight.time)
	var pool: Array[String] = []
	if p.keeper:
		pool = ["Take your time, have a look round.", "All fresh this morning.", "For you? A fair price, always."]
	elif h > SHUTS or h < 5.0:
		pool = EVENING_LINES.duplicate()
	else:
		pool = LINES.duplicate()
		if market_day(get_tree()):
			pool.append_array(MARKET_LINES)
	if Festival.is_night():
		pool = Festival.folk_lines()
		pool.erase(_said_last)
		_said_last = pool[_rng.randi() % pool.size()]
		return _said_last
	if not p.keeper:
		var mended := false
		for n in NEWS:
			if Village.tier(n[0]) >= int(n[1]):
				mended = true
				if Village.tier(n[0]) == int(n[1]):  # (it's news till the next one)
					pool.append(n[2])
		if not mended:
			pool.append_array(FADED_LINES)
		if Festival.held > 0:
			pool.append_array(AFTER_LINES)
		for i in Festival.families:
			pool.append_array(FAMILY_LINES[i])
	if Festival.is_on():  # (it's all anyone talks about)
		pool = Festival.folk_lines()
	pool.erase(_said_last)
	_said_last = pool[_rng.randi() % pool.size()]
	return _said_last


# --- moving them ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if spots.is_empty() or _asleep:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else (player.global_position if player else global_position)
	for p in _folk:
		if not p.is_out():
			continue
		p.owed += delta
		var d := p.global_position.distance_to(eye)
		var every := 0.0 if d < NEAR else 1.0 / 30.0 if d < MID else 1.0 / 15.0 if d < EDGE else FAR
		if d > 5.0 and cam and cam.is_position_behind(p.global_position):
			every = FAR
		if p.owed >= every:
			var owed := minf(p.owed, 0.5)
			p.owed = 0.0
			p.step(owed, player, d < NEAR)


func _physics_process(delta: float) -> void:
	if paths == null:
		paths = get_tree().get_first_node_in_group("village_paths") as VillagePaths
		_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
		if paths == null:
			return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var middle := WorldMap.village_center()
	var far := player == null or Vector2(player.global_position.x, player.global_position.z).distance_to(middle) > ASLEEP
	if far != _asleep:
		_asleep = far
		for p in _folk:
			p.put_home()
		_wants.clear()
		_last_time = -1.0
	if far:
		return
	if _dirty:
		_dirty = false
		_find_spots()
		return  # (their own tick: the rest next time)
	if _staged:
		_last_time = DayNight.time
		return
	var t := DayNight.time
	var jumped := _last_time < 0.0 or absf(fposmod(t - _last_time + 0.5, 1.0) - 0.5) > JUMP
	_last_time = t
	if jumped:
		_settle()
		return
	if not _wants.is_empty():
		_send(_wants.pop_front())
	_think_in -= delta
	if _think_in <= 0.0:
		_think_in = THINKS
		_think()


## Who's wanted out now, besides the stalls' keepers.
func _wanted_out() -> int:
	if forced >= 0:
		return forced
	if Festival.is_night():
		return festive() - _posts().size()
	var h := VillagerDay.hours(DayNight.time)
	return roundi(maxf(size() - _posts().size(), FEW) * share(h)) if h > 5.0 else 0


func _posts() -> Array[Dictionary]:
	return spots.filter(func(s: Dictionary) -> bool: return s["kind"] == &"post")


func _open() -> bool:
	if Festival.is_night():
		return true
	var h := VillagerDay.hours(DayNight.time)
	return h >= OPENS and h < SHUTS


## One more out or one home, and whoever's done here on to the next thing.
func _think() -> void:
	var n := 0
	for p in _folk:
		if p.keeper or not p.is_out():
			continue
		if not p.spot.is_empty() or p in _wants:
			n += 1
	var want := _wanted_out()
	for p in _folk:
		if p in _wants or not p.is_out() or p.keeper:
			continue
		if p.state == Townsperson.State.STAY and p.left <= 0.0:
			if n > want:
				n -= 1
				p.set_meta(&"home", true)
			_wants.append(p)
	if n < want and _wants.size() < 3:
		var p := _someone()
		if p:
			_wants.append(p)
	_keep_posts()


## Someone who's in (a new face while there are fewer than the town could have).
func _someone() -> Townsperson:
	for p in _folk:
		if not p.is_out() and not p.keeper and not p in _wants:
			return p
	return _new_face()


func _new_face() -> Townsperson:
	if _homes.is_empty():
		return null
	var p := Townsperson.make(_folk.size())
	p.crowd = self
	p.doorstep = _homes[(_folk.size() * 5) % _homes.size()]
	add_child(p)
	_folk.append(p)
	return p


func _keep_posts() -> void:
	var open := _open()
	for post in _posts():
		var name_: String = post["id"]
		if not _keepers.has(name_):
			var p := _new_face()
			if p == null:
				return
			p.keeper = true
			_keepers[name_] = p
		var k: Townsperson = _keepers[name_]
		if k in _wants:
			continue
		if open and not k.is_out():
			_wants.append(k)
		elif not open and k.is_out() and k.state == Townsperson.State.STAY:
			k.set_meta(&"home", true)
			_wants.append(k)


func _post_of(p: Townsperson) -> Dictionary:
	for post in _posts():
		if _keepers.get(post["id"]) == p:
			return post
	return {}


## `p` on their way (needs a physics tick).
func _send(p: Townsperson) -> void:
	var from := p.global_position if p.is_out() else p.doorstep
	if p.has_meta(&"home"):
		p.remove_meta(&"home")
		p.go_home(paths.route(from, p.doorstep))
		return
	var s := _post_of(p) if p.keeper else _choose(p, from)
	if s.is_empty():
		if p.is_out():
			p.go_home(paths.route(from, p.doorstep))
		return
	p.strolling = s["kind"] == &"stroll"
	p.go(s, paths.route(from, s["at"]))


## Something to do next: by what they like at this hour, the nearer the likelier, and for company.
func _choose(p: Townsperson, from: Vector3) -> Dictionary:
	var h := VillagerDay.hours(DayNight.time)
	var likes := NIGHT_LIKES if Festival.is_night() else LIKES if _open() else EVENING
	var total := 0.0
	var odds := PackedFloat32Array()
	var n := {}
	for s in spots:
		n[s["kind"]] = n.get(s["kind"], 0) + 1
	for s in spots:
		var w := 0.0
		var kind: StringName = s["kind"]
		if s["by"] == null and likes.get(kind, 0.0) > 0.0 and s != p.spot and not (kind == &"bench" and h > BENCHES_TILL):
			if s["seat"] == null or seat_free(s["seat"], p):
				w = likes[kind] / float(n[kind]) / (1.0 + from.distance_to(s["at"]) / 25.0)
				if (s["with"] as Array).any(func(o: Dictionary) -> bool: return o["by"] != null and not (o["by"] as Townsperson).keeper):
					w *= 4.0
		odds.append(w)
		total += w
	var r := _rng.randf() * total
	for i in spots.size():
		r -= odds[i]
		if r <= 0.0 and odds[i] > 0.0:
			return spots[i]
	return {}


## Everyone where they'd be at this hour, with no walking there.
func _settle() -> void:
	_wants.clear()
	for p in _folk:
		p.put_home()
	_keep_posts()
	_wants.clear()
	if _open():
		for post in _posts():
			(_keepers[post["id"]] as Townsperson).put(post)
	for i in _wanted_out():
		var p := _someone()
		if p == null:
			return
		var s := _choose(p, p.doorstep)
		if s.is_empty():
			return
		p.strolling = s["kind"] == &"stroll"
		p.put(s)


# --- where there is to be ---------------------------------------------------------------------------

func _add(kind: StringName, at: Vector3, yaw: float, seat: Node3D = null) -> Dictionary:
	var s := {"kind": kind, "at": at, "yaw": yaw, "seat": seat, "by": null, "with": [], "stay": STAY[kind], "id": ""}
	spots.append(s)
	return s


## Every spot afresh (a stall opened, a building bettered): whoever was at one goes on from there.
func _find_spots() -> void:
	var decor := get_tree().get_first_node_in_group("village_decor") as VillageDecor
	var was := {}
	for p in _folk:
		if p.is_out() and not p.spot.is_empty():
			was[p] = p.spot
	spots.clear()
	_hall = null
	_homes.clear()
	var mid := Vector3(decor.center.x, 0.0, decor.center.y)
	for h: TownHouse in get_tree().get_nodes_in_group("town_house"):
		if h.eaves <= 0.0:
			_hall = h
			continue
		var step_: Variant = h.doorstep()
		if step_ != null and Vector2(step_.x - mid.x, step_.z - mid.z).length() < HOMES:
			_homes.append(step_)
	# the stalls: a keeper behind each, two in front
	var rows := decor.get_node_or_null("MarketRows") as MarketRows
	for stall: Prop in rows.stalls() if rows else ([] as Array[Prop]):
		var t := Transform3D(stall.global_basis.orthonormalized(), stall.global_position)
		var yaw := t.basis.get_euler().y
		var post := _add(&"post", t * Vector3(0.15, 0.0, -0.72), yaw)
		post["id"] = String(stall.name)
		post["front"] = _pair(&"shop", t * Vector3(-0.42, 0.0, 1.2), t * Vector3(0.42, 0.0, 1.2), yaw + PI, yaw + PI)
	var main := get_tree().get_first_node_in_group("market_stall") as Node3D
	if main:  # (room left for you)
		var t := main.global_transform
		_open_spot(&"shop", t * Vector3(0.95, 0.0, 1.25), t.basis.get_euler().y + PI)
	for i in CHATS.size():
		var c := VillageDecor.spot("chats/%d" % i, [CHATS[i], 0.6 + i * 1.3])
		var t := decor.frame(c[0], c[1])
		var yaw: float = t.basis.get_euler().y
		_pair(&"chat", t * Vector3(0, 0, -0.52), t * Vector3(0, 0, 0.52), yaw, yaw + PI)
	for s in SIGHTS:
		var t := decor.frame(s[0], 0.0)
		var to: Vector2 = VillageDecor.spot(String(s[1]), [Vector2.ZERO, 0.0])[0] if s[1] != &"" else Vector2.ZERO
		var at := decor.frame(to, 0.0).origin
		_open_spot(&"look", t.origin, atan2(at.x - t.origin.x, at.z - t.origin.z))
	for m: Node3D in get_tree().get_nodes_in_group("look_spot"):  # (the festival's sights)
		_open_spot(&"look", m.global_position, m.global_rotation.y)
	if Festival.is_night():
		_festive(decor)
	var tables := {}
	for m: Node in get_tree().get_nodes_in_group("seat"):
		var seat := m as Marker3D
		if seat == null or not seat.is_visible_in_tree() or not seat.get_meta(&"kind", &"") in [&"cafe", &"bench"]:
			continue
		if Vector2(seat.global_position.x - mid.x, seat.global_position.z - mid.z).length() > HOMES:
			continue
		var kind: StringName = seat.get_meta(&"kind")
		var s := _add(kind, seat.global_position, seat.global_rotation.y, seat)
		if kind == &"cafe":
			var table: StringName = seat.get_meta(&"table", &"")
			s["with"] = tables.get(table, [])
			for o: Dictionary in s["with"]:
				(o["with"] as Array).append(s)
			s["with"] = (s["with"] as Array).duplicate()
			tables.get_or_add(table, []).append(s)
	_ring = paths.ring()
	for i in _ring.size():
		var to := _ring[(i + 1) % _ring.size()] - _ring[i]
		_add(&"stroll", _ring[i], atan2(to.x, to.z))
	for p: Townsperson in was:  # the same spot again, or on to another
		var old: Dictionary = was[p]
		p.spot = {}
		for s in spots:
			if s["kind"] == old["kind"] and s["by"] == null and (s["at"] as Vector3).distance_to(old["at"]) < 0.3 and s["seat"] == old["seat"]:
				s["by"] = p
				p.spot = s
				break
		if p.spot.is_empty():
			old["by"] = p
			p.spot = old
			p.left = 0.0


## The night's own places: the fiddlers on the stage, the couples before it, the ring round the fire.
func _festive(decor: VillageDecor) -> void:
	var night := FestivalNight.here(get_tree())
	if night == null:
		return
	for i in 2:
		var at := night.fiddler(i)
		if at != Transform3D():
			var s := _add(&"post", at.origin, at.basis.get_euler().y)
			s["id"] = "Fiddle%d" % (i + 1)
			s["clip"] = &"fiddle"
			s["exact"] = true
	for i in DANCES.size():
		var t := decor.frame(DANCES[i], 0.6 * i)
		var yaw := t.basis.get_euler().y
		var two := _pair(&"dance", t * Vector3(0, 0, -DANCE_APART), t * Vector3(0, 0, DANCE_APART), yaw, yaw + PI)
		for s: Dictionary in two:
			s["mid"] = Vector3(t.origin.x, floor_at(t.origin), t.origin.z)
		if two.size() == 2:
			two[0]["with"] = [two[1]]
			two[1]["with"] = [two[0]]
	var fire := night.fire_at()
	if fire.is_finite():
		for i in FIRESIDE:
			var a := TAU * i / FIRESIDE + 0.3
			var at := fire + Vector3(sin(a), 0.0, cos(a)) * FIRE_OUT
			if night.villagers().all(func(v: Villager) -> bool: return at.distance_to(night.post_of(v.building.def.id).global_position) > 1.0):
				_open_spot(&"fire", at, a + PI)


func _pair(kind: StringName, a: Vector3, b: Vector3, yaw_a: float, yaw_b: float) -> Array:
	var out_ := []
	for q: Array in [[a, yaw_a], [b, yaw_b]]:
		var s := _open_spot(kind, q[0], q[1])
		if not s.is_empty():
			out_.append(s)
	if out_.size() == 2 and kind == &"chat":
		out_[0]["with"] = [out_[1]]
		out_[1]["with"] = [out_[0]]
	return out_


## A spot with room to stand there, or {}.
func _open_spot(kind: StringName, at: Vector3, yaw: float) -> Dictionary:
	at.y = floor_at(at)
	if not has_room(at):
		return {}
	return _add(kind, at, yaw)


func has_room(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.24
	body.height = 1.3
	q.shape = body
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0)
	q.collision_mask = VillagePaths.WORLD_LAYER
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
