class_name Items
## Every item in the game. Icons are found by id at art/icons/<id>.png: the satchel's engraved
## field-guide icons (plans/satchel.md), built and rendered by tools/blender/render_icons_hd.py and
## finished by tools/icon_looks.py (look "engraved").
## To add an item: add a row here (with its satchel facts) and a builder in render_icons_hd.py.
##
## Each row: name; kind (the satchel shelf, KINDS); looks and where (the satchel's two description
## lines: what it looks like, then where it's found and with what); hint (what an unfound item's
## silhouette says); and `secret` for a rare find that shows no silhouette until found.

## The satchel's shelves, in order: id -> title.
const KINDS := {
	&"logs": "Logs",
	&"stone": "Stone & ore",
	&"crops": "Crops & seed",
	&"fish": "Fish",
	&"rare": "Rare finds",
}

const DEFS := {
	&"wood": {"name": "Logs", "kind": &"logs",
		"looks": "Plain brown logs, rough-barked, smelling of sap.",
		"where": "The old trees west of the town square, and by the lake. Any axe will do.",
		"hint": "Old trees just west of the square."},
	&"birch": {"name": "Birch logs", "kind": &"logs",
		"looks": "Pale, papery bark that peels in curls, flecked with black.",
		"where": "Birches stand in nearly every grove of the valley. Any axe will do.",
		"hint": "White trunks, in almost every grove."},
	&"oak": {"name": "Oak logs", "kind": &"logs",
		"looks": "Deep-furrowed grey bark around heavy, honey-brown wood.",
		"where": "Oaks in the groves and alone along the river. A copper axe or better.",
		"hint": "Broad trees along the river. A better axe."},
	&"pine": {"name": "Pine logs", "kind": &"logs",
		"looks": "Red-brown bark in plates, and resin you can smell on your hands.",
		"where": "The Pinewood up on the east ridge, and the ridge grove. An iron axe or better.",
		"hint": "Up on the east ridge. A strong axe."},
	&"stone": {"name": "Stone", "kind": &"stone",
		"looks": "Grey, honest stone with a little lichen on it.",
		"where": "Chips off any rock you mine, and digging in the canyon. Any pickaxe.",
		"hint": "Comes off any rock."},
	&"ore": {"name": "Copper ore", "kind": &"stone",
		"looks": "Brown rock threaded with bright copper and a green bloom of patina.",
		"where": "The rocky outcrops round the valley. Any pickaxe.",
		"hint": "Green-streaked rocks on the outcrops."},
	&"coal": {"name": "Coal", "kind": &"stone",
		"looks": "Black, glossy lumps that leave soot on your fingers.",
		"where": "The outcrops on the ridge and east of the town, and seams by the canyon's gap. A copper pickaxe or better.",
		"hint": "Dark rock on the ridge, and east of the town."},
	&"iron": {"name": "Iron ore", "kind": &"stone",
		"looks": "Heavy grey stone with rust-red veins.",
		"where": "By the river's bend south of the town, down by the pass, and seams further out in the canyon. A copper pickaxe or better.",
		"hint": "South, by the river's bend."},
	&"gold": {"name": "Gold ore", "kind": &"stone",
		"looks": "Pale quartz with thin gold threads that catch the light.",
		"where": "The far ends of the canyon. An iron pickaxe or better.",
		"hint": "The canyon's far ends. A strong pickaxe."},
	&"crystal": {"name": "Crystal", "kind": &"stone",
		"looks": "Cold violet points, clear as meltwater, growing from a bed of rock.",
		"where": "Rare seams in the canyon's deepest walls. An iron pickaxe or better.",
		"hint": "Something glints deep in the canyon."},
	# Goldmeadow's farm (plans/goldmeadow-farm.md): the crops, the vegetables and every crop's seed
	&"wheat": {"name": "Wheat", "kind": &"crops",
		"looks": "Golden ears, plump and whiskerless, tied in a sheaf.",
		"where": "Grown from wheat seed on the Goldmeadow farm. Cut with a sickle.",
		"hint": "Grows on the farm, from seed."},
	&"barley": {"name": "Barley", "kind": &"crops",
		"looks": "Paler ears with long, soft whiskers that nod in the wind.",
		"where": "Grown from barley seed on the farm. Cut with a copper sickle.",
		"hint": "Grows on the farm. A better sickle."},
	&"carrot": {"name": "Carrots", "kind": &"crops",
		"looks": "Bright orange roots under a feathery green top.",
		"where": "Grown from carrot seed on the farm. Dig them up with the hoe.",
		"hint": "Grows on the farm, under the soil."},
	&"potato": {"name": "Potatoes", "kind": &"crops",
		"looks": "Knobbly, earth-brown and pleasingly heavy.",
		"where": "Grown from seed potatoes on the farm, slowly. Dig them up with the hoe.",
		"hint": "Grows slowly on the farm, under the soil."},
	&"wheat_seed": {"name": "Wheat seed", "kind": &"crops",
		"looks": "A small sack of golden grains for sowing.",
		"where": "Rosa's starter bag, the market, and a little back from every harvest.",
		"hint": "Rosa's basket at the farm."},
	&"barley_seed": {"name": "Barley seed", "kind": &"crops",
		"looks": "A sack of pale, husky grains.",
		"where": "Traded at the market, and a little back from every barley harvest.",
		"hint": "Traded at the market."},
	&"carrot_seed": {"name": "Carrot seed", "kind": &"crops",
		"looks": "Tiny dark seeds in a cloth sack; mind you don't spill them.",
		"where": "Rosa's starter bag, the market, and a little back from every harvest.",
		"hint": "Rosa's basket at the farm."},
	&"seed_potato": {"name": "Seed potatoes", "kind": &"crops",
		"looks": "Potatoes kept back to sprout, pale shoots reaching out.",
		"where": "Traded at the market, and a little back from every potato harvest.",
		"hint": "Traded at the market."},
	&"perch": {"name": "Perch", "kind": &"fish",
		"looks": "Green with dark bars down its sides and bright orange fins.",
		"where": "The river by the town, Stillwater and the Mere. A sharpened stick or willow pole will do.",
		"hint": "The river by the town."},
	&"trout": {"name": "Trout", "kind": &"fish",
		"looks": "Silver-green and freckled, with a rosy stripe along its side.",
		"where": "Stillwater, the Mere and the cold tarns. A better spear or rod.",
		"hint": "Lakes and cold tarns. A better spear or rod."},
	&"grayling": {"name": "Grayling", "kind": &"fish",
		"looks": "Silver-grey, with a tall violet sail of a back fin.",
		"where": "The river, and the pool under the Frostveil falls. A better spear or rod.",
		"hint": "Running water. A better spear or rod."},
	&"char": {"name": "Arctic char", "kind": &"fish",
		"looks": "Dark back, pale spots and a belly red as a winter sunset.",
		"where": "Deep in Stillwater and in Snowcup Tarn. A fine spear or rod.",
		"hint": "The deepest, coldest water. A fine spear or rod."},
	&"pike": {"name": "Pike", "kind": &"fish",
		"looks": "Long and green, spotted pale, with a grin full of teeth.",
		"where": "Hearthvale's weedy lake. A fine spear or rod.",
		"hint": "A weedy lake far from here."},
	&"salmon": {"name": "Salmon", "kind": &"fish",
		"looks": "Bright silver, blue-backed, spotted black, strong as a rope.",
		"where": "The river's deep pools. The best spear or rod.",
		"hint": "The river's deepest pools. The best gear."},
	# rare finds (plans/levels.md): never needed for progress
	&"heartwood": {"name": "Heartwood", "kind": &"rare",
		"looks": "Dark red wood from a tree's very centre, dense and close-ringed.",
		"where": "Now and then from a felled tree, once the woodcutting talent allows it.",
		"hint": "The heart of a tree, for a skilled woodcutter.", "secret": true},
	&"trophy_log": {"name": "Trophy log", "kind": &"rare",
		"looks": "A golden log from a giant of a tree: a keepsake, not firewood.",
		"where": "From the old giants. Today they go on the trophy wall.",
		"hint": "A giant's log.", "secret": true},
}

## A row's field, or `fallback`.
static func fact(id: StringName, field: String, fallback: Variant = "") -> Variant:
	return DEFS.get(id, {}).get(field, fallback)


static func kind(id: StringName) -> StringName:
	return fact(id, "kind", &"rare")


## The items on one shelf, in DEFS order.
static func of_kind(k: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in DEFS:
		if DEFS[id].get("kind") == k:
			out.append(id)
	return out

static var _icons: Dictionary[StringName, Texture2D] = {}


static func display_name(id: StringName) -> String:
	return DEFS.get(id, {}).get("name", String(id).capitalize())


static func icon(id: StringName) -> Texture2D:
	if not _icons.has(id):
		var path := "res://art/icons/%s.png" % id
		_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[id]


static var _models: Dictionary[StringName, PackedScene] = {}

## The item's little 3D model for drops: models/items/<id>.glb, or models/fish/<id>.glb for
## fish. Null if there's none (the drop shows the icon instead).
static func model(id: StringName) -> PackedScene:
	if not _models.has(id):
		_models[id] = null
		for path in ["res://models/items/%s.glb" % id, "res://models/fish/%s.glb" % id]:
			if ResourceLoader.exists(path):
				_models[id] = load(path)
				break
	return _models[id]


## Sort key, so the HUD lists items in a stable order (the order of DEFS).
static func order(id: StringName) -> int:
	var i := DEFS.keys().find(id)
	return i if i >= 0 else DEFS.size()
