// Terrain shapes (plans/map-editor.md, phase 5): what the terrain generator does to the land on
// top of its own hills, before anything stands on it.
//   flat   the land eased to `height` m inside (a polygon or a circle), over `soft` m round it
//   raise  raised by `height` m (negative: lowered): a dome in a circle, a plateau in a polygon
//   smooth the land inside blurred over `strength` m (bumps and ledges eased), over `soft` m round it
//   pond   dug to `depth` m below the water, a circle or an outline (deepest `shelf` m in from its
//          shore); the bake adds its water (and `fish`: a list of species). The clearing's pond and
//          the lake (ids pond, lake) are ponds here too: deepen, move or reshape them.
//   river  a line: a channel `width` m wide and `depth` m deep under the water, through a vale
//          eased down over `vale` m each side; the bake adds its water (plans/terrain-editing.md)
//   mining the mining half: the diggable (voxel) ground inside its outline, the hand-built world
//          outside it (plans/voxel-world.md). One at most; it doesn't change the land on a bake.
//   road / path   a gravel road or a dirt path (plans/map-maker.md, WorldMap.road_spec): along its
//          line as drawn, or, `route`d, the generator finds a gentle way between its points (its
//          stops); it can start or end on another road (`join`, `join_end`), cut a valley through
//          the hills (`valley`), a pass through the world's edge (`pass`), a notch out of the
//          village's bowl (`spoke`), and light up with the Lamps (`village`). The Road tool draws them.
// Baking with terrain changed regenerates the land (about a minute), redraws the map, then bakes.
"use strict";

(() => {
	const E = Editor;
	const TYPES = {
		flat: { label: "Flat", color: "#d8c890" },
		raise: { label: "Hill / hollow", color: "#c08a5a" },
		smooth: { label: "Smooth", color: "#9fb87a" },
		pond: { label: "Pond", color: "#4f8fc0" },
		river: { label: "River", color: "#3f7fb5" },
		creek: { label: "Creek", color: "#4a8fc8" },  // (Hearthvale's: one at most, its water one level surface)
		road: { label: "Road", color: "#e2ded2" },
		path: { label: "Path", color: "#b0875e" },
		cliff: { label: "Cliff", color: "#8d939c" },  // (cut down to its floor, a sheer wall: plans/frostveil.md)
		mining: { label: "Mining half", color: "#e07a3a" },  // (one at most: the diggable voxel ground, plans/voxel-world.md)
	};
	const HALF = { road: 2.5, path: 1.6 };  // (WorldMap.ROAD_HALF_WIDTH, PATH_HALF_WIDTH)
	const half = (o) => (o.type === "river" ? (o.width ?? 4) / 2 : o.type === "creek" ? 2.4 : HALF[o.type]);
	const isLine = (o) => o.type === "road" || o.type === "path" || o.type === "river" || o.type === "creek";
	const isRoad = (o) => o.type === "road" || o.type === "path";
	/** Where a road was last laid (the map export's line), or null before its first bake. */
	const laid = (o) => ((E.world && E.world.roads) || []).find((r) => r.id === o.id) || null;
	// A river runs smoothed through its points, as the game smooths it (WorldMap.spline: Catmull-Rom).
	const spline = (ctrl) => {
		if (ctrl.length < 3) return ctrl;
		const out = [], m = ctrl.length;
		for (let s = 0; s < m - 1; s++) {
			const p0 = ctrl[Math.max(s - 1, 0)], p1 = ctrl[s], p2 = ctrl[s + 1], p3 = ctrl[Math.min(s + 2, m - 1)];
			const steps = Math.max(1, Math.ceil(E.dist(p1[0], p1[1], p2[0], p2[1]) / 2));
			for (let k = 0; k < steps; k++) {
				const t = k / steps, t2 = t * t, t3 = t2 * t;
				out.push([0, 1].map((j) => 0.5 * (2 * p1[j] + (p2[j] - p0[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
					+ (3 * p1[j] - p0[j] - 3 * p2[j] + p3[j]) * t3)));
			}
		}
		out.push(ctrl[m - 1]);
		return out;
	};
	const isCircle = (o) => o.shape === "circle";

	const describe = (o) => {
		if (o.type === "flat") return `flat at ${o.height} m`;
		if (o.type === "raise") return o.height >= 0 ? `hill +${o.height} m` : `hollow ${o.height} m`;
		if (o.type === "smooth") return `smoothed over ${o.strength ?? 4} m`;
		if (o.type === "pond") return `pond ${o.depth} m deep`;
		if (o.type === "cliff") return `cliff down to ${o.height} m`;
		if (o.type === "mining") {
			const [, , bw, bd] = E.bounds();
			return `mining half, ${Math.round(100 * E.polyArea(o.points) / (bw * bd))}% of the map`;
		}
		if (o.type === "river") return `river ${o.width ?? 4} m wide, ${o.depth ?? 1.6} m deep`;
		if (o.type === "creek") return `the creek, ${(o.pools || []).length} pools`;
		const was = laid(o);
		if (o.route) return `${o.type}, finds its way${was ? `, ${Math.round(E.polyLength(was.pts))} m` : ""}`;
		return `${o.type}, ${Math.round(E.polyLength(was ? was.pts : o.points))} m`;
	};

	E.registerKind("terrain", {
		label: "Terrain shape",
		title: (o) => `${o.name || o.id}  ·  ${describe(o)}`,
		color: (o) => TYPES[o.type].color,
		draw(ctx, o, selected) {
			const col = TYPES[o.type].color;
			if (isRoad(o) && o.route) {  // its stops, joined faintly; where it was laid, when selected
				ctx.lineCap = "round";
				ctx.lineJoin = "round";
				const was = laid(o);
				if (was && selected) {
					E.path(was.pts, false);
					ctx.lineWidth = Math.max(3, half(o) * 2 * E.view.s) + 4;
					ctx.strokeStyle = "rgba(255, 255, 255, 0.85)";
					ctx.stroke();
					ctx.lineWidth = Math.max(2, half(o) * 2 * E.view.s);
					ctx.strokeStyle = col;
					ctx.stroke();
				}
				E.path(o.points, false);
				ctx.setLineDash([6, 5]);
				ctx.lineWidth = selected ? 2.5 : 1.5;
				ctx.strokeStyle = selected ? "#fff" : col;
				ctx.stroke();
				ctx.setLineDash([]);
				for (const [x, z] of o.points) {
					const [sx, sy] = E.toScreen(x, z);
					ctx.beginPath();
					ctx.arc(sx, sy, 4, 0, Math.PI * 2);
					ctx.fillStyle = col;
					ctx.fill();
					ctx.lineWidth = 1;
					ctx.strokeStyle = "rgba(20, 20, 15, 0.8)";
					ctx.stroke();
				}
				return;
			}
			if (isLine(o)) {
				const river = o.type === "river" || o.type === "creek";
				ctx.lineCap = "round";
				ctx.lineJoin = "round";
				if (river) {  // its vale, faintly: where the land is eased down to it
					E.path(spline(o.points), false);
					ctx.lineWidth = (half(o) + (o.vale ?? (o.type === "creek" ? 70 : 30))) * 2 * E.view.s;
					ctx.strokeStyle = "rgba(63, 127, 181, 0.08)";
					ctx.stroke();
				}
				E.path(spline(o.points), false);  // (a road's fixed line is smoothed through its points too)
				ctx.lineWidth = Math.max(3, half(o) * 2 * E.view.s) + (selected ? 4 : 2);
				ctx.strokeStyle = selected ? "#fff" : "rgba(20, 20, 15, 0.7)";
				ctx.stroke();
				ctx.lineWidth = Math.max(2, half(o) * 2 * E.view.s);
				ctx.strokeStyle = col;
				ctx.stroke();
				if (river && selected) {
					const [sx, sy] = E.toScreen(o.points[0][0], o.points[0][1]);
					ctx.font = "11px system-ui, sans-serif";
					ctx.fillStyle = "#fff";
					ctx.fillText(describe(o), sx + 8, sy - 8);
				}
				return;
			}
			if (isCircle(o)) {
				const [sx, sy] = E.toScreen(o.center[0], o.center[1]);
				ctx.beginPath();
				ctx.arc(sx, sy, o.radius * E.view.s, 0, Math.PI * 2);
			} else E.path(o.points, true);
			if (o.type === "mining") {  // (a bold edge: the line between the two halves)
				ctx.fillStyle = "rgba(224, 122, 58, 0.16)";
				ctx.fill();
				ctx.lineWidth = selected ? 4 : 3;
				ctx.strokeStyle = selected ? "#fff" : col;
				ctx.stroke();
				const [x, z] = o.points.reduce((m, q) => (q[0] + q[1] < m[0] + m[1] ? q : m));  // (its top-left corner)
				const [sx, sy] = E.toScreen(x, z);
				ctx.font = "600 13px system-ui, sans-serif";
				ctx.textAlign = "left";
				ctx.lineWidth = 3;
				ctx.strokeStyle = "rgba(15, 15, 10, 0.75)";
				ctx.strokeText(describe(o), sx + 8, sy + 18);
				ctx.fillStyle = "#ffd2b0";
				ctx.fillText(describe(o), sx + 8, sy + 18);
				return;
			}
			ctx.fillStyle = o.type === "pond" ? "rgba(70, 130, 190, 0.55)" : o.type === "smooth" ? "rgba(160, 185, 120, 0.22)" : o.type === "raise"
				? (o.height >= 0 ? "rgba(200, 140, 90, 0.22)" : "rgba(60, 70, 120, 0.25)") : "rgba(230, 215, 150, 0.22)";
			ctx.fill();
			ctx.lineWidth = selected ? 2.5 : 1.5;
			ctx.setLineDash([2, 3]);
			ctx.strokeStyle = selected ? "#fff" : col;
			ctx.stroke();
			// the soft edge
			if (o.type !== "pond" && (o.soft ?? 10) > 0) {
				ctx.setLineDash([1, 5]);
				ctx.lineWidth = 1;
				if (isCircle(o)) {
					const [sx, sy] = E.toScreen(o.center[0], o.center[1]);
					ctx.beginPath();
					ctx.arc(sx, sy, (o.radius + (o.soft ?? 10)) * E.view.s, 0, Math.PI * 2);
					ctx.stroke();
				}
			}
			ctx.setLineDash([]);
			const [x, z] = isCircle(o) ? o.center : o.points.reduce((a, p) => [a[0] + p[0] / o.points.length, a[1] + p[1] / o.points.length], [0, 0]);
			const [sx, sy] = E.toScreen(x, z);
			ctx.font = "11px system-ui, sans-serif";
			ctx.textAlign = "center";
			ctx.lineWidth = 3;
			ctx.strokeStyle = "rgba(15, 15, 10, 0.75)";
			ctx.strokeText(describe(o), sx, sy + 4);
			ctx.fillStyle = "#fff";
			ctx.fillText(describe(o), sx, sy + 4);
		},
		hit(o, x, z, tol) {
			if (isLine(o)) {
				let best = Infinity;
				const lines = [o.points];
				if (isRoad(o) && o.route && laid(o)) lines.push(laid(o).pts);  // (where it was laid, too)
				for (const pts of lines) {
					for (let i = 1; i < pts.length; i++) {
						const a = pts[i - 1], b = pts[i];
						best = Math.min(best, E.segDist(x, z, a[0], a[1], b[0], b[1]));
					}
				}
				return best < tol + half(o) ? best : false;
			}
			if (isCircle(o)) return E.dist(x, z, o.center[0], o.center[1]) <= o.radius + tol ? Math.PI * o.radius * o.radius : false;
			if (o.type === "mining") {  // (by its edge only: the quarry and the rest inside stay clickable)
				let best = Infinity;
				const n = o.points.length;
				for (let i = 0; i < n; i++) {
					const a = o.points[i], b = o.points[(i + 1) % n];
					best = Math.min(best, E.segDist(x, z, a[0], a[1], b[0], b[1]));
				}
				return best < tol ? best : false;
			}
			return E.inPoly(x, z, o.points) ? E.polyArea(o.points) : false;
		},
		handles(o) {
			if (isCircle(o)) {
				return [
					{ x: o.center[0], z: o.center[1], round: true, set: (x, z) => { o.center = [x, z]; } },
					{ x: o.center[0] + o.radius, z: o.center[1], set: (x, z) => { o.radius = Math.max(1, E.dist(x, z, o.center[0], o.center[1])); } },
				];
			}
			const min = isLine(o) ? 2 : 3;
			return o.points.map((p, i) => ({
				x: p[0], z: p[1],
				set: (x, z) => { o.points[i] = [x, z]; },
				remove: o.points.length > min ? () => o.points.splice(i, 1) : null,
			}));
		},
		move(o, dx, dz) {
			if (isCircle(o)) o.center = [o.center[0] + dx, o.center[1] + dz];
			else o.points = o.points.map((p) => [p[0] + dx, p[1] + dz]);
		},
		insertAt(o, x, z, tol) {
			if (isCircle(o)) return false;
			const n = o.points.length, closed = !isLine(o);
			for (let i = 0; i < (closed ? n : n - 1); i++) {
				const a = o.points[i], b = o.points[(i + 1) % n];
				if (E.segDist(x, z, a[0], a[1], b[0], b[1]) < tol) { o.points.splice(i + 1, 0, [E.round(x), E.round(z)]); return true; }
			}
			return false;
		},
		panel(o, box) {
			box.append(E.field("Name", E.input(o, "name")));
			box.append(E.field("Id", E.input(o, "id", "text", { readonly: true })));
			box.append(E.field("What", E.el("span", {}, TYPES[o.type].label)));
			if (o.type === "flat") {
				const here = isCircle(o) ? E.heightAt(o.center[0], o.center[1]) : null;
				box.append(E.field("Height (m)", E.input(o, "height", "number", { step: 0.5, refresh: true })));
				if (here !== null) box.append(E.el("p", { class: "muted" }, `The land there is about ${here.toFixed(1)} m now.`));
			}
			if (o.type === "raise") {
				box.append(E.field("Up / down (m)", E.input(o, "height", "number", { step: 0.5, refresh: true })));
				// a dome's steepest is about 1.5 x height / reach; the generator eases anything over ~24°
				// (on top of whatever slope the land already has), so the land stays walkable
				const reach = isCircle(o) ? o.radius + (o.soft ?? 0) : (o.soft ?? 10);
				const deg = Math.round(Math.atan((Math.abs(o.height) * 1.5) / Math.max(reach, 1)) * 180 / Math.PI);
				box.append(E.el("p", { class: deg > 20 ? "" : "muted", style: deg > 20 ? "color: var(--warn)" : "" },
					`Its sides: about ${deg}°.` + (deg > 20 ? " Steeper than ~24° (with the land's own slope) gets eased down: make it wider or lower." : "")));
			}
			if (o.type === "pond") {
				box.append(E.field("Depth (m)", E.input(o, "depth", "number", { step: 0.05, min: 0.2, refresh: true })));
				// (tools/generate_test_terrain.gd _bed, plans/water.md: the shelf and where swimming starts)
				box.append(E.el("p", { class: "muted" }, o.depth > 0.9
					? `Wadeable ${0.9} m shelf round its shore (up to 5 m wide), then down to ${o.depth} m: swum past ~1.35 m, dived in past ~2 m.`
					: "Wadeable all over (deeper than 1.35 m is swum)."));
				if (!isCircle(o)) box.append(E.field("Shelf (m)", E.input(o, "shelf", "number", { step: 0.5, min: 1, default: 6 })));
				// fish: a list of species (data/fish/), true for perch and trout, false for none
				const names = Array.isArray(o.fish) ? o.fish.join(", ") : o.fish === false ? "" : "perch, perch, trout";
				const fish = E.el("input", { type: "text", value: names, title: "Species from data/fish/ (perch, trout, pike, char, grayling, salmon), a school each; empty: none" });
				fish.onchange = () => {
					const list = fish.value.split(",").map((t) => t.trim().toLowerCase()).filter(Boolean);
					E.commit();
					o.fish = list.length ? list : false;
					E.changed(true);
				};
				box.append(E.field("Fish", fish));
				if (isCircle(o)) {  // (the same pond, its id, fish and water kept: drag its corners to reshape it)
					box.append(E.el("button", { onclick: () => {
						E.commit();
						const [cx, cz] = o.center;
						o.points = Array.from({ length: 12 }, (_, k) => [E.round(cx + Math.cos(k * Math.PI / 6) * o.radius), E.round(cz + Math.sin(k * Math.PI / 6) * o.radius)]);
						o.shape = "polygon";
						o.shelf = Math.round(o.radius * 0.7);
						delete o.center;
						delete o.radius;
						E.changed();
					} }, "Make it an outline"));
				}
				box.append(E.el("p", { class: "muted" }, "Up to about 1.4 m: you wade, you don't swim. Its water is at -0.15 m; dug into higher ground it sits in a hollow (a flat round it looks kinder)."
					+ (isCircle(o) ? "" : " The shelf: how far in from the shore it's at its deepest.")));
			}
			if (o.type === "smooth") {
				box.append(E.field("Strength (m)", E.input(o, "strength", "number", { step: 1, min: 1, default: 4, refresh: true })));
				box.append(E.el("p", { class: "muted" }, "Each spot eased toward the average of the land this far round it: 2-3 m takes off bumps and ledges, 8+ m rounds off whole hills. The land keeps its overall height."));
			}
			if (o.type === "flat" || o.type === "raise" || o.type === "smooth") box.append(E.field("Soft edge (m)", E.input(o, "soft", "number", { step: 1, min: 0, default: 10 })));
			if (isCircle(o)) box.append(E.field("Radius (m)", E.input(o, "radius", "number", { step: 0.5, min: 1 })));
			if (o.type === "river") {
				box.append(E.field("Width (m)", E.input(o, "width", "number", { step: 0.5, min: 1, default: 4, refresh: true })));
				box.append(E.field("Depth (m)", E.input(o, "depth", "number", { step: 0.05, min: 0.2, default: 0.8, refresh: true })));
				box.append(E.field("Vale (m)", E.input(o, "vale", "number", { step: 5, min: 0, default: 30, refresh: true })));
				box.append(E.field("Fish", E.input(o, "fish", "check", { default: true })));
				box.append(E.el("p", { class: "muted" }, "Its water sits at the ponds' level (-0.15 m): where it runs through higher ground the land is eased down to it over the vale, each side. Up to about 1.4 m deep: you wade it. Roads that cross it get a bridge."));
			} else if (isRoad(o)) roadPanel(o, box);
			else if (o.type === "mining") box.append(E.el("p", { class: "muted" }, "Inside the line: the mining half, all diggable (voxel) ground. Outside: the hand-built world. Drag its corners to move the line, double-click its edge for a new corner. It doesn't change the land on a bake; the game's voxel ground is rebuilt to it in a later step (plans/voxel-world.md)."));
			else if (o.type === "creek") box.append(E.el("p", { class: "muted" }, "Its water is one level surface the whole way (the ponds' level); the land is eased down to it over a wide vale, deep pools scoured out at its bends, fords where paths cross it. Drag its points to move it."));
			box.append(E.el("p", { class: "muted" }, "Terrain changes regenerate the land on the next bake (about a minute)."));
		},
	});

	/** A road's or path's settings (WorldMap.road_spec). */
	const roadPanel = (o, box) => {
		const el = E.el;
		box.append(E.field("Kind", E.input(o, "type", "select", { options: [["road", "Gravel road"], ["path", "Dirt path"]], refresh: true })));
		box.append(E.field("Route it", E.input(o, "route", "check", { refresh: true })));
		box.append(el("p", { class: "muted" }, o.route
			? "Its points are stops: the generator finds a gentle way over the hills from the first, through the others, to the last (Save & bake to see it: the solid line)."
			: "It's laid along this line as drawn (smoothed through its points), the land eased under it."));
		const others = [["", "(nowhere)"], ...E.layout.terrain.filter((t) => isRoad(t) && t !== o).map((t) => [t.id, t.name || t.id])];
		box.append(E.field("Starts on", E.input(o, "join", "select", { options: others, default: "" })));
		box.append(E.field("Ends on", E.input(o, "join_end", "select", { options: others, default: "" })));
		box.append(el("p", { class: "muted" }, "On another road: it begins (ends) at that road's point nearest its first (last) point. Only a road laid before it, higher in the list."));
		const flags = el("div", { class: "chips" });
		for (const [k, label, tip] of [["valley", "Valley", "the land eased down along it: a way through the hills"],
			["pass", "Pass", "the world's edge dips to a saddle where it climbs out (the way traders come)"],
			["spoke", "Notch", "a notch through the village's bowl, from the village to its last point"],
			["village", "Lamps", "a stretch the Lamps light, from its village end"],
			["reverse", "From its end", "(lamps) its village end is its last point"]]) {
			const c = E.input(o, k, "check");
			flags.append(el("label", { title: tip }, c, label));
		}
		box.append(E.block("Shapes the land", flags));
		if (o.place) box.append(el("p", { class: "muted" }, `Ends at ${o.place} (in its own frame: it follows the place when the place moves).`));
		const was = laid(o);
		box.append(el("p", { class: "muted" }, was ? `Laid: ${Math.round(E.polyLength(was.pts))} m.` : "Not laid yet: Save & bake."));
	};

	// --- the brush ------------------------------------------------------------------------------------

	const brush = { type: "flat", shape: "polygon", height: 0, depth: 0.9, width: 4, riverDepth: 1.6, strength: 4 };
	let corners = [];
	let pressAt = null;
	let hover = null;

	const add = (o) => {
		E.roundShape("terrain", o);
		E.commit();
		E.layout.terrain.push(o);
		E.select("terrain", o);
		E.changed();
	};
	const make = (extra) => {
		const o = { id: E.uniqueId(brush.type), type: brush.type, ...extra };
		if (brush.type === "flat") { o.height = brush.height; o.soft = 10; }
		if (brush.type === "raise") { o.height = brush.height || 5; o.soft = isCircle(o) ? 0 : 10; }
		if (brush.type === "smooth") { o.strength = brush.strength; o.soft = 6; }
		if (brush.type === "pond") { o.depth = brush.depth; o.fish = true; if (!isCircle(o)) o.shelf = 6; }
		if (brush.type === "river") { o.width = brush.width; o.depth = brush.riverDepth; o.fish = true; }
		return o;
	};
	const shapeFor = () => (isLine(brush) ? "line" : brush.shape);
	const finish = () => {
		const s = shapeFor();
		if (s === "line" && corners.length >= 2) add(make({ name: TYPES[brush.type].label, points: corners }));
		else if (s === "polygon" && corners.length >= 3) add(make({ name: TYPES[brush.type].label, shape: "polygon", points: corners }));
		corners = [];
		E.updateHint();
	};

	E.registerTool({
		id: "terrain",
		label: "Terrain",
		title: "Shape the land: flats, hills and hollows, smoothing, ponds, rivers",
		options(box) {
			const el = E.el;
			const types = el("span", { class: "row" });
			const rebuild = () => { E.setTool(E.tool); };
			for (const t in TYPES) if (!isRoad({ type: t }) && t !== "creek" && t !== "cliff" && t !== "mining") types.append(el("button", { class: t === brush.type ? "on" : "", onclick: () => { brush.type = t; corners = []; rebuild(); } }, TYPES[t].label));
			box.append(types);
			if (brush.type === "flat" || brush.type === "raise") {
				const shapes = el("span", { class: "row" });
				for (const [s, label] of [["polygon", "Polygon"], ["circle", "Circle"]]) {
					shapes.append(el("button", { class: s === brush.shape ? "on" : "", onclick: () => { brush.shape = s; corners = []; rebuild(); } }, label));
				}
				const hgt = el("input", { type: "number", step: "0.5", value: brush.type === "raise" ? (brush.height || 5) : brush.height,
					title: brush.type === "flat" ? "The height it's eased to (m)" : "How far up (negative: down), m" });
				hgt.onchange = () => { brush.height = Number(hgt.value); };
				box.append(shapes, el("span", { class: "muted" }, brush.type === "flat" ? "height (m)" : "up / down (m)"), hgt);
			}
			if (brush.type === "smooth") {
				const shapes = el("span", { class: "row" });
				for (const [s, label] of [["polygon", "Polygon"], ["circle", "Circle"]]) {
					shapes.append(el("button", { class: s === brush.shape ? "on" : "", onclick: () => { brush.shape = s; corners = []; rebuild(); } }, label));
				}
				const st = el("input", { type: "number", step: "1", min: "1", value: brush.strength, title: "How far round each spot it averages (m)" });
				st.onchange = () => { brush.strength = Number(st.value); };
				box.append(shapes, el("span", { class: "muted" }, "strength (m)"), st);
			}
			if (brush.type === "pond") {
				const shapes = el("span", { class: "row" });
				for (const [s, label] of [["polygon", "Outline"], ["circle", "Circle"]]) {
					shapes.append(el("button", { class: s === brush.shape ? "on" : "", onclick: () => { brush.shape = s; corners = []; rebuild(); } }, label));
				}
				box.append(shapes);
				const d = el("input", { type: "number", step: "0.05", min: "0.2", value: brush.depth });
				d.onchange = () => { brush.depth = Number(d.value); };
				box.append(el("span", { class: "muted" }, "depth (m)"), d);
			}
			if (brush.type === "river") {
				const wd = el("input", { type: "number", step: "0.5", min: "1", value: brush.width });
				wd.onchange = () => { brush.width = Number(wd.value); };
				const d = el("input", { type: "number", step: "0.05", min: "0.2", value: brush.riverDepth });
				d.onchange = () => { brush.riverDepth = Number(d.value); };
				box.append(el("span", { class: "muted" }, "width (m)"), wd, el("span", { class: "muted" }, "depth (m)"), d);
			}
		},
		hint() {
			const s = shapeFor();
			if (s === "circle") return "Drag from the middle out to the edge.";
			if (corners.length) return `${corners.length} points: click to add, double-click / Enter to finish, Backspace to take one back, Esc to drop it`;
			if (brush.type === "river") return "Click along where it runs, from its source down to where it ends (in a pond or the lake, say).";
			return s === "line" ? "Click along where it runs (start it on a road or path)." : "Click the corners.";
		},
		down(x, z) {
			if (shapeFor() === "circle") { pressAt = [x, z]; return; }
			if (shapeFor() === "polygon" && corners.length >= 3 && E.dist(x, z, corners[0][0], corners[0][1]) < 8 / E.view.s) { finish(); return; }
			corners.push([x, z]);
			E.updateHint();
		},
		move(x, z) { hover = [x, z]; },
		up(x, z) {
			if (!pressAt) return;
			const r = E.dist(pressAt[0], pressAt[1], x, z);
			if (r >= 1) add(make({ name: TYPES[brush.type].label, shape: "circle", center: pressAt, radius: r }));
			pressAt = null;
		},
		dblclick() {
			const n = corners.length;
			if (n < 2 || E.dist(corners[n - 1][0], corners[n - 1][1], corners[n - 2][0], corners[n - 2][1]) > 6 / E.view.s) return;
			corners.pop();
			finish();
		},
		finish,
		cancel() { corners = []; pressAt = null; E.updateHint(); },
		keydown(ev) {
			if (ev.key === "Backspace" && corners.length) { corners.pop(); E.updateHint(); return true; }
			return false;
		},
		preview(ctx) {
			ctx.strokeStyle = TYPES[brush.type].color;
			ctx.lineWidth = 2;
			ctx.setLineDash([5, 4]);
			if (corners.length) {
				E.path(hover ? [...corners, hover] : corners, false);
				ctx.stroke();
			} else if (pressAt && hover) {
				const [sx, sy] = E.toScreen(pressAt[0], pressAt[1]);
				ctx.beginPath();
				ctx.arc(sx, sy, E.dist(pressAt[0], pressAt[1], hover[0], hover[1]) * E.view.s, 0, Math.PI * 2);
				ctx.stroke();
			}
			ctx.setLineDash([]);
		},
	});

	// --- the road tool (plans/map-maker.md) ----------------------------------------------------------

	const road = { type: "road", route: true };
	let stops = [];
	/** The road nearest (x, z) within a click's reach of its line, drawn or laid: its id, or "". */
	const roadAt = (x, z) => {
		let best = "", near = 8 / E.view.s + 2;
		for (const t of E.layout.terrain) {
			if (!isRoad(t)) continue;
			for (const pts of [t.points, (laid(t) || {}).pts || []]) {
				for (let i = 1; i < pts.length; i++) {
					const d = E.segDist(x, z, pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]);
					if (d < near) { near = d; best = t.id; }
				}
			}
		}
		return best;
	};
	const finishRoad = () => {
		if (stops.length >= 2) {
			const o = { id: E.uniqueId(road.type), type: road.type, name: road.type === "road" ? "A road" : "A path", points: stops };
			if (road.route) o.route = true;
			const from = roadAt(...stops[0]), to = roadAt(...stops[stops.length - 1]);
			if (from) o.join = from;
			if (to && to !== from) o.join_end = to;
			E.roundShape("terrain", o);
			E.commit();
			E.layout.terrain.push(o);
			E.select("terrain", o);
			E.changed();
		}
		stops = [];
		E.updateHint();
	};

	E.registerTool({
		id: "road",
		label: "Road",
		title: "Draw a road or a path: click its stops (it finds its own way between them), or its exact line",
		options(box) {
			const el = E.el;
			const rebuild = () => { E.setTool(E.tool); };
			const kinds = el("span", { class: "row" });
			for (const [t, label] of [["road", "Gravel road"], ["path", "Dirt path"]]) {
				kinds.append(el("button", { class: t === road.type ? "on" : "", onclick: () => { road.type = t; rebuild(); } }, label));
			}
			const how = el("span", { class: "row" });
			for (const [r, label, tip] of [[true, "Find its way", "click its stops: the generator routes a gentle way over the hills between them"],
				[false, "Exact line", "it runs where you click, the land eased under it"]]) {
				how.append(el("button", { class: r === road.route ? "on" : "", title: tip, onclick: () => { road.route = r; rebuild(); } }, label));
			}
			box.append(kinds, how);
		},
		hint() {
			if (stops.length) return `${stops.length} ${road.route ? "stops" : "points"}: click to add, double-click / Enter to finish, Backspace to take one back, Esc to drop it`;
			return road.route ? "Click where it starts (on a road to join it), any stops on the way, then where it ends." : "Click along its line (start it on a road to join it).";
		},
		down(x, z) { stops.push([x, z]); E.updateHint(); },
		move(x, z) { hover = [x, z]; },
		dblclick() {
			const n = stops.length;
			if (n < 2 || E.dist(stops[n - 1][0], stops[n - 1][1], stops[n - 2][0], stops[n - 2][1]) > 6 / E.view.s) return;
			stops.pop();
			finishRoad();
		},
		finish: finishRoad,
		cancel() { stops = []; E.updateHint(); },
		keydown(ev) {
			if (ev.key === "Backspace" && stops.length) { stops.pop(); E.updateHint(); return true; }
			return false;
		},
		preview(ctx) {
			if (!stops.length) {
				if (hover && roadAt(...hover)) {  // (starting here joins that road)
					const [sx, sy] = E.toScreen(hover[0], hover[1]);
					ctx.beginPath();
					ctx.arc(sx, sy, 7, 0, Math.PI * 2);
					ctx.strokeStyle = "#fff";
					ctx.lineWidth = 2;
					ctx.stroke();
				}
				return;
			}
			ctx.strokeStyle = TYPES[road.type].color;
			ctx.lineWidth = 2;
			ctx.setLineDash(road.route ? [6, 5] : []);
			E.path(hover ? [...stops, hover] : stops, false);
			ctx.stroke();
			ctx.setLineDash([]);
		},
	});
})();
