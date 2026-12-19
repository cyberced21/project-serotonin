// The map editor (plans/map-editor.md): the map, the view, selection, undo, the panels, saving
// and baking. What can be placed lives in its own file (patches.js, lines_points.js, terrain.js,
// buildings.js),
// each registering its kind of shape (how it draws, is hit, moves, and its properties) and its
// drawing tools.
"use strict";

const Editor = (() => {
	const E = {
		layout: null, catalog: null, world: null, baked: null,
		kinds: {},            // collection name -> spec
		tools: [],            // drawing tools, in toolbar order
		tool: null,
		sel: [],              // [{kind, obj}]
		view: { cx: 128, cz: 128, s: 1.2 },
		show: { map: true, overlays: true, labels: true, areas: true, terrain: true, patches: true, plots: true, anchors: true, lines: true, points: true, baked: true, warnings: true },
		dirty: false,
		bakedStale: false,
		// the map open (plans/map-maker.md: ?map=<id>; Hearthvale without it) and the list of them
		mapId: new URLSearchParams(location.search).get("map") || "hearthvale",
		maps: { active: "hearthvale", maps: [] },
		// town mode (plans/town-designer.md): the village's own tools, its things only (?town=1)
		town: new URLSearchParams(location.search).get("town") === "1",
	};
	/** `url` asking for the open map's file. */
	E.q = (url) => url + (url.includes("?") ? "&" : "?") + "map=" + encodeURIComponent(E.mapId);
	E.mapInfo = () => E.maps.maps.find((m) => m.id === E.mapId) || { id: E.mapId, name: E.mapId, size: [768, 768], origin: [-256, -256], made: true };
	/** The map's edges: [x0, z0, width, depth] (m). */
	E.bounds = () => {
		const w = (E.layout && E.layout.world) || {};
		const size = w.size || E.mapInfo().size || [768, 768], origin = w.origin || E.mapInfo().origin || [-256, -256];
		return [origin[0], origin[1], size[0], size[1]];
	};
	const undo = [];
	const redo = [];
	let canvas, ctx, mapImg;
	let W = 0, H = 0;
	const mouse = { x: 0, y: 0, wx: 0, wz: 0 };
	E.mouse = mouse;
	let drag = null;   // {type: 'pan'|'move'|'handle'|'box', ...}

	// --- geometry -------------------------------------------------------------------------------

	E.toScreen = (x, z) => [(x - E.view.cx) * E.view.s + W / 2, (z - E.view.cz) * E.view.s + H / 2];
	E.toWorld = (sx, sy) => [(sx - W / 2) / E.view.s + E.view.cx, (sy - H / 2) / E.view.s + E.view.cz];
	E.round = (v) => Math.round(v * 10) / 10;
	E.dist = (ax, az, bx, bz) => Math.hypot(ax - bx, az - bz);
	E.segDist = (px, pz, ax, az, bx, bz) => {
		const dx = bx - ax, dz = bz - az;
		const l = dx * dx + dz * dz;
		const t = l ? Math.max(0, Math.min(1, ((px - ax) * dx + (pz - az) * dz) / l)) : 0;
		return Math.hypot(px - (ax + t * dx), pz - (az + t * dz));
	};
	E.inPoly = (x, z, pts) => {
		let inside = false;
		for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
			const [xi, zi] = pts[i], [xj, zj] = pts[j];
			if ((zi > z) !== (zj > z) && x < ((xj - xi) * (z - zi)) / (zj - zi) + xi) inside = !inside;
		}
		return inside;
	};
	E.polyArea = (pts) => {
		let a = 0;
		for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) a += (pts[j][0] + pts[i][0]) * (pts[j][1] - pts[i][1]);
		return Math.abs(a / 2);
	};
	E.polyLength = (pts) => {
		let s = 0;
		for (let i = 1; i < pts.length; i++) s += E.dist(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]);
		return s;
	};
	/** Ground height at world (x, z), from the exported grid (m). */
	E.heightAt = (x, z) => {
		const w = E.world;
		if (!w || !w.heights) return 0;
		const step = w.height_step, nx = Math.ceil((w.width || w.size) / step), nz = Math.ceil((w.depth || w.size) / step);
		const gx = (x - w.origin[0]) / step, gz = (z - w.origin[1]) / step;
		const ix = Math.max(0, Math.min(nx - 2, Math.floor(gx))), iz = Math.max(0, Math.min(nz - 2, Math.floor(gz)));
		const fx = Math.max(0, Math.min(1, gx - ix)), fz = Math.max(0, Math.min(1, gz - iz));
		const h = (i, k) => w.heights[k * nx + i];
		return (h(ix, iz) * (1 - fx) + h(ix + 1, iz) * fx) * (1 - fz) + (h(ix, iz + 1) * (1 - fx) + h(ix + 1, iz + 1) * fx) * fz;
	};
	/** Rise per metre at (x, z). */
	E.slopeAt = (x, z) => {
		const d = 2;
		return Math.hypot(E.heightAt(x + d, z) - E.heightAt(x - d, z), E.heightAt(x, z + d) - E.heightAt(x, z - d)) / (2 * d);
	};

	// --- registry ------------------------------------------------------------------------------

	/** spec: {label, title(o), color(o), draw(ctx, o, selected), hit(o, x, z, tol), handles(o), move(o, dx, dz), panel(o, el), group(o)} */
	E.registerKind = (name, spec) => { E.kinds[name] = spec; };
	/** spec: {id, label, title, options(el), down(x, z, ev), move(x, z, ev), up(x, z, ev), dblclick(x, z), keydown(ev) -> handled, finish(), cancel(), preview(ctx), hint()}; its shortcut digit goes in `key`. */
	E.registerTool = (spec) => { E.tools.push(spec); };

	E.uniqueId = (prefix) => {
		const taken = new Set();
		for (const k in E.kinds) for (const o of E.layout[k] || []) taken.add(o.id);
		let i = 1;
		while (taken.has(`${prefix}_${i}`)) i++;
		return `${prefix}_${i}`;
	};

	// --- undo, change ---------------------------------------------------------------------------

	const snapshot = () => JSON.stringify(E.layout);
	/** Call before changing the layout. */
	E.commit = () => {
		undo.push(snapshot());
		if (undo.length > 200) undo.shift();
		redo.length = 0;
	};
	/** Call after changing the layout. */
	E.changed = (keepPanel) => {
		E.dirty = true;
		E.bakedStale = true;
		refreshList();
		if (!keepPanel) refreshProps();
		updateButtons();
		E.draw();
	};
	const restore = (json) => {
		const ids = E.sel.map((s) => [s.kind, s.obj.id]);
		E.layout = JSON.parse(json);
		E.sel = [];
		for (const [k, id] of ids) {
			const o = (E.layout[k] || []).find((x) => x.id === id);
			if (o) E.sel.push({ kind: k, obj: o });
		}
		E.changed();
	};
	E.undo = () => { if (undo.length) { redo.push(snapshot()); restore(undo.pop()); } };
	E.redo = () => { if (redo.length) { undo.push(snapshot()); restore(redo.pop()); } };

	// --- selection -------------------------------------------------------------------------------

	E.select = (kind, obj, add) => {
		if (!add) E.sel = [];
		if (obj && !E.sel.some((s) => s.obj === obj)) E.sel.push({ kind, obj });
		refreshList();
		refreshProps();
		E.draw();
	};
	/** Whether `obj` is one of a kind (it moves, it can't be deleted or copied): a kind's `fixed`, true or a test. */
	E.isFixed = (kind, obj) => { const f = E.kinds[kind].fixed; return typeof f === "function" ? f(obj) : !!f; };
	E.isSelected = (obj) => E.sel.some((s) => s.obj === obj);
	E.deleteSelected = () => {
		if (!E.sel.length || E.sel.every((s) => E.isFixed(s.kind, s.obj))) return;
		E.commit();
		for (const { kind, obj } of E.sel) {
			if (E.isFixed(kind, obj)) continue;  // (one of a kind: it can move, not go)
			if (E.kinds[kind].removed) E.kinds[kind].removed(obj);
			const list = E.layout[kind];
			const i = list.indexOf(obj);
			if (i >= 0) list.splice(i, 1);
		}
		E.sel = [];
		E.changed();
	};
	E.duplicateSelected = () => {
		if (!E.sel.length) return;
		E.commit();
		const made = [];
		for (const { kind, obj } of E.sel) {
			if (E.isFixed(kind, obj)) continue;
			const copy = JSON.parse(JSON.stringify(obj));
			copy.id = E.uniqueId(obj.id.replace(/_\d+$/, ""));
			delete copy.save_id;
			if (copy.name) copy.name += " (copy)";
			if (copy.seed !== undefined) copy.seed = Math.floor(Math.random() * 1e9);
			E.kinds[kind].move(copy, 8, 8);
			E.layout[kind].push(copy);
			made.push({ kind, obj: copy });
		}
		E.sel = made;
		E.changed();
	};
	E.centerOn = (x, z) => { E.view.cx = x; E.view.cz = z; E.draw(); };
	E.centerOnShape = (kind, obj) => {
		const hs = E.kinds[kind].handles(obj);
		if (!hs.length) return;
		let x = 0, z = 0;
		for (const h of hs) { x += h.x; z += h.z; }
		E.centerOn(x / hs.length, z / hs.length);
	};

	/** The topmost shape under world (x, z): names, points, lines, buildings, terrain, patches, then the
	 * areas under them all; smaller ones first. */
	const pick = (x, z) => {
		const tol = 7 / E.view.s;
		const order = ["labels", "points", "lines", "plots", "anchors", "terrain", "patches", "areas"];
		for (const kind of order) {
			if (E.town && kind === "areas") continue;  // (in town, empty ground is empty: the village isn't picked)
			const spec = E.kinds[kind];
			if (!spec || !E.show[kind === "labels" ? "labels" : kind]) continue;
			let best = null, bestScore = Infinity;
			for (const o of E.layout[kind] || []) {
				const score = spec.hit(o, x, z, tol);
				if (score !== false && score !== null && score < bestScore) { best = o; bestScore = score; }
			}
			if (best) return { kind, obj: best };
		}
		return null;
	};
	const pickHandle = (x, z) => {
		const tol = 8 / E.view.s;
		for (const s of E.sel) {
			for (const h of E.kinds[s.kind].handles(s.obj)) {
				if (h.set && E.dist(x, z, h.x, h.z) < tol) return { sel: s, handle: h };
			}
		}
		return null;
	};

	// --- drawing ---------------------------------------------------------------------------------

	E.draw = () => {
		if (!ctx) return;
		ctx.setTransform(1, 0, 0, 1, 0, 0);
		ctx.fillStyle = "#14160f";
		ctx.fillRect(0, 0, W, H);
		const w = E.world;
		const [bx, bz, bw, bd] = E.bounds();
		if (w && mapImg && mapImg.naturalWidth && E.show.map) {
			const [sx, sy] = E.toScreen(w.origin[0], w.origin[1]);
			ctx.imageSmoothingEnabled = E.view.s < 2;
			ctx.drawImage(mapImg, sx, sy, (w.width || w.size) * E.view.s, (w.depth || w.size) * E.view.s);
		} else {  // (a map whose land isn't made yet: its ground, plain)
			const [sx, sy] = E.toScreen(bx, bz);
			ctx.fillStyle = "#3d4f31";
			ctx.fillRect(sx, sy, bw * E.view.s, bd * E.view.s);
		}
		{  // the map's edges, and a grid of its 256 m tiles
			const [sx, sy] = E.toScreen(bx, bz);
			ctx.lineWidth = 1;
			ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
			ctx.beginPath();
			for (let x = 256; x < bw; x += 256) { const [gx] = E.toScreen(bx + x, bz); ctx.moveTo(gx, sy); ctx.lineTo(gx, sy + bd * E.view.s); }
			for (let z = 256; z < bd; z += 256) { const [, gz] = E.toScreen(bx, bz + z); ctx.moveTo(sx, gz); ctx.lineTo(sx + bw * E.view.s, gz); }
			ctx.stroke();
			ctx.strokeStyle = "rgba(243, 234, 210, 0.55)";
			ctx.strokeRect(sx, sy, bw * E.view.s, bd * E.view.s);
		}
		if (w && E.show.overlays) drawOverlays();
		for (const kind of ["areas", "terrain", "patches", "plots", "anchors", "lines", "points", "labels"]) {
			const spec = E.kinds[kind];
			if (!spec || !E.show[kind]) continue;
			for (const o of E.layout[kind] || []) spec.draw(ctx, o, E.isSelected(o));
		}
		if (E.town && E.townShade) E.townShade(ctx);
		if (E.show.baked && E.baked && E.baked.nodes) drawBaked();
		if (E.show.warnings) drawWarnings();
		if (w && E.show.labels) drawLabels();
		drawHandles();
		if (E.tool && E.tool.preview) E.tool.preview(ctx);
		if (drag && drag.type === "box") drawBox();
	};

	const drawOverlays = () => {
		ctx.lineWidth = 1;
		for (const t of E.world.things) {
			const [sx, sy] = E.toScreen(t[0], t[1]);
			ctx.beginPath();
			ctx.arc(sx, sy, Math.max(2, t[2] * E.view.s), 0, Math.PI * 2);
			ctx.fillStyle = t[3] === "building" ? "rgba(120, 72, 52, 0.75)" : t[3] === "fixture" ? "rgba(140, 100, 70, 0.6)" : "rgba(90, 80, 70, 0.45)";
			ctx.fill();
			ctx.strokeStyle = "rgba(30, 20, 15, 0.7)";
			ctx.stroke();
		}
	};

	const drawLabels = () => {
		ctx.font = "600 13px system-ui, sans-serif";
		ctx.textAlign = "center";
		// (the areas and the names draw their own, where they are now: these are the places')
		const own = new Set([...(E.layout.areas || []).map((a) => a.name || (E.areaTypes[a.type] || {}).label), ...(E.layout.labels || []).map((l) => l.name)]);
		for (const [x, z, name] of E.world.labels) {
			if (own.has(name) || [...own].some((n) => n && n.startsWith(name))) continue;
			const [sx, sy] = E.toScreen(x, z);
			ctx.lineWidth = 3;
			ctx.strokeStyle = "rgba(20, 20, 15, 0.8)";
			ctx.strokeText(name, sx, sy);
			ctx.fillStyle = "#f3ead2";
			ctx.fillText(name, sx, sy);
		}
		if (E.view.s > 3) {  // building names, close up
			ctx.font = "11px system-ui, sans-serif";
			for (const t of E.world.things) {
				if (t[3] === "prop") continue;
				const [sx, sy] = E.toScreen(t[0], t[1]);
				ctx.fillStyle = "rgba(243, 234, 210, 0.85)";
				ctx.fillText(t[4], sx, sy - t[2] * E.view.s - 3);
			}
		}
	};

	E.gatherableColor = (id) => (E.catalog.gatherables[id] || {}).color || "#ff00ff";

	const drawBaked = () => {
		const r = Math.max(1.5, Math.min(4, E.view.s * 0.8));
		ctx.globalAlpha = E.bakedStale ? 0.45 : 0.95;
		for (const [x, z, id] of E.baked.nodes) {
			const [sx, sy] = E.toScreen(x, z);
			if (sx < -5 || sy < -5 || sx > W + 5 || sy > H + 5) continue;
			ctx.beginPath();
			ctx.arc(sx, sy, r, 0, Math.PI * 2);
			ctx.fillStyle = E.gatherableColor(id);
			ctx.fill();
			ctx.lineWidth = 1;
			ctx.strokeStyle = "rgba(0, 0, 0, 0.6)";
			ctx.stroke();
		}
		ctx.globalAlpha = 1;
	};

	const drawWarnings = () => {
		ctx.font = "bold 13px system-ui, sans-serif";
		ctx.textAlign = "center";
		for (const w of E.allWarnings()) {
			const [sx, sy] = E.toScreen(w.at[0], w.at[1]);
			ctx.beginPath();
			ctx.moveTo(sx, sy - 9); ctx.lineTo(sx + 8, sy + 6); ctx.lineTo(sx - 8, sy + 6); ctx.closePath();
			ctx.fillStyle = "#e0795a";
			ctx.fill();
			ctx.fillStyle = "#1d1f1c";
			ctx.fillText("!", sx, sy + 4);
		}
	};

	const drawHandles = () => {
		for (const s of E.sel) {
			for (const h of E.kinds[s.kind].handles(s.obj)) {
				if (!h.set) continue;
				const [sx, sy] = E.toScreen(h.x, h.z);
				ctx.beginPath();
				if (h.round) ctx.arc(sx, sy, 5, 0, Math.PI * 2);
				else ctx.rect(sx - 4, sy - 4, 8, 8);
				ctx.fillStyle = "#fff";
				ctx.fill();
				ctx.lineWidth = 1.5;
				ctx.strokeStyle = "#1d1f1c";
				ctx.stroke();
			}
		}
	};

	const drawBox = () => {
		const [ax, ay] = E.toScreen(drag.x0, drag.z0);
		ctx.strokeStyle = "#fff";
		ctx.setLineDash([4, 3]);
		ctx.lineWidth = 1;
		ctx.strokeRect(ax, ay, mouse.x - ax, mouse.y - ay);
		ctx.setLineDash([]);
	};

	/** Draws a polyline (world points) in screen space. */
	E.path = (pts, closed) => {
		ctx.beginPath();
		pts.forEach(([x, z], i) => {
			const [sx, sy] = E.toScreen(x, z);
			if (i === 0) ctx.moveTo(sx, sy); else ctx.lineTo(sx, sy);
		});
		if (closed) ctx.closePath();
	};
	E.ctx = () => ctx;

	// --- the panels ----------------------------------------------------------------------------

	const el = (tag, attrs = {}, ...kids) => {
		const n = document.createElement(tag);
		for (const k in attrs) {
			if (k.startsWith("on")) n.addEventListener(k.slice(2), attrs[k]);
			else if (k === "class") n.className = attrs[k];
			else if (k in n && typeof attrs[k] !== "string") n[k] = attrs[k];
			else n.setAttribute(k, attrs[k]);
		}
		for (const kid of kids) if (kid !== null && kid !== undefined) n.append(kid);
		return n;
	};
	E.el = el;

	/** A labelled row in the properties panel. */
	E.field = (label, input) => el("div", { class: "field" }, el("label", {}, label), input);
	/** A full-width block in the properties panel, its label above. */
	E.block = (label, input) => el("div", { class: "block" }, el("label", {}, label), input);
	/** An input bound to obj[key]: type text | number | check | select (options: [[value, label]]). */
	E.input = (obj, key, type = "text", opts = {}) => {
		const set = (v) => {
			if (obj[key] === v) return;
			E.commit();
			obj[key] = v;
			if (opts.after) opts.after(v);
			E.changed(true);
			if (opts.refresh) refreshProps();
		};
		if (type === "select") {
			const s = el("select", { onchange: () => set(opts.number ? Number(s.value) : s.value) });
			for (const [v, label] of opts.options) s.append(el("option", { value: v }, label));
			s.value = obj[key] ?? opts.default ?? "";
			return s;
		}
		if (type === "check") {
			const c = el("input", { type: "checkbox", onchange: () => set(c.checked) });
			c.checked = obj[key] ?? opts.default ?? false;
			return c;
		}
		const i = el("input", { type, step: opts.step || "any", onchange: () => set(type === "number" ? Number(i.value) : i.value) });
		if (opts.min !== undefined) i.min = opts.min;
		i.value = obj[key] ?? opts.default ?? "";
		if (opts.readonly) i.readOnly = true;
		return i;
	};

	const refreshProps = () => {
		const box = document.getElementById("props");
		box.textContent = "";
		if (!E.sel.length) {
			box.append(el("p", { class: "muted" }, "Click a shape to see it here."));
			return;
		}
		if (E.sel.length > 1) {
			box.append(el("h3", {}, `${E.sel.length} shapes`), el("p", { class: "muted" }, "Drag to move them together, Del to delete, Ctrl+D to duplicate."));
			return;
		}
		const { kind, obj } = E.sel[0];
		const spec = E.kinds[kind];
		box.append(el("h3", {}, spec.label));
		spec.panel(obj, box);
	};
	E.refreshProps = refreshProps;

	const refreshList = () => {
		const box = document.getElementById("list");
		const q = document.getElementById("filter").value.trim().toLowerCase();
		box.textContent = "";
		const match = (kind, o) => !q || E.kinds[kind].title(o).toLowerCase().includes(q) || (o.id || "").includes(q);
		// [[heading, [[kind, obj]...]]]: every kind's in its own group, or the village's, grouped (town mode)
		const groups = E.town && E.townGroups ? E.townGroups()
			: ["areas", "labels", "anchors", "terrain", "patches", "plots", "lines", "points"].filter((k) => E.kinds[k])
				.map((k) => [`${E.kinds[k].label}s`, (E.layout[k] || []).map((o) => [k, o])]);
		for (const [heading, all] of groups) {
			const items = all.filter(([k, o]) => match(k, o));
			if (!items.length) continue;
			box.append(el("div", { class: "group" }, `${heading} (${items.length})`));
			for (const [kind, o] of items) {
				const spec = E.kinds[kind];
				box.append(el("div", {
					class: "item" + (E.isSelected(o) ? " sel" : ""),
					title: o.id,
					onclick: (ev) => { E.select(kind, o, ev.shiftKey); E.centerOnShape(kind, o); },
				}, el("span", { class: "swatch", style: `background:${spec.color(o)}` }), spec.title(o)));
			}
		}
	};

	const refreshLayers = () => {
		const box = document.getElementById("layers");
		box.textContent = "";
		const names = { map: "Land", areas: "Areas", anchors: "Buildings", overlays: "Other things", labels: "Names", terrain: "Terrain", patches: "Patches", plots: "Plots", lines: "Lines", points: "Points", baked: "Baked nodes", warnings: "Warnings" };
		for (const k in names) {
			const c = el("input", { type: "checkbox", onchange: () => { E.show[k] = c.checked; E.draw(); } });
			c.checked = E.show[k];
			box.append(el("label", {}, c, names[k]));
		}
	};

	/** Every warning to show: the last bake's, the last terrain run's, and the buildings' own (live). */
	E.allWarnings = () => [...((E.baked || {}).warnings || []),
		...((E.terrainReport || {}).warnings || []).filter((w) => w && typeof w === "object"),
		...(E.liveWarnings ? E.liveWarnings() : [])];
	E.refreshWarnings = () => refreshWarnings();
	const refreshWarnings = () => {
		const box = document.getElementById("warnings");
		box.textContent = "";
		const b = E.baked || {};
		document.getElementById("bakeinfo").textContent = b.baked ? `${b.baked.replace("T", " ")}, ${(b.nodes || []).length} nodes` : "none yet";
		const ws = E.allWarnings();
		if (!ws.length) { box.append(el("p", { class: "muted" }, b.baked ? "No warnings." : "")); return; }
		for (const w of ws) {
			box.append(el("div", {
				class: "w",
				onclick: () => {
					E.centerOn(w.at[0], w.at[1]);
					for (const k in E.kinds) {
						const o = (E.layout[k] || []).find((x) => x.id === w.ref);
						if (o) { E.select(k, o); break; }
					}
				},
			}, "! " + w.msg));
		}
	};

	const updateButtons = () => {
		document.getElementById("undo").disabled = !undo.length;
		document.getElementById("redo").disabled = !redo.length;
		document.getElementById("save").textContent = E.dirty ? "Save •" : "Save";
	};

	E.status = (text, cls = "") => {
		const s = document.getElementById("status");
		s.textContent = text;
		s.className = cls;
	};

	// --- tools -----------------------------------------------------------------------------------

	const SELECT = { id: "select", label: "Select", key: "1", title: "Select, move and reshape (1)" };

	E.setTool = (t) => {
		if (E.tool && E.tool.cancel) E.tool.cancel();
		E.tool = t === SELECT ? null : t;
		const opts = document.getElementById("toolopts");
		opts.textContent = "";
		if (E.tool && E.tool.options) E.tool.options(opts);
		if (canvas) resize();  // (the options bar may have grown or shrunk the map)
		for (const b of document.querySelectorAll("#tools button")) b.classList.toggle("on", b.dataset.id === (E.tool ? E.tool.id : "select"));
		updateHint();
		E.draw();
	};
	const updateHint = () => {
		const h = document.getElementById("hint");
		h.textContent = E.tool && E.tool.hint ? E.tool.hint() : "";
	};
	E.updateHint = updateHint;

	/** The tools of the mode the editor is in (a tool's `modes`: "map", "town"; the map's alone if it doesn't say). */
	const modeTools = () => [SELECT, ...E.tools.filter((t) => (t.modes || ["map"]).includes(E.town ? "town" : "map"))];
	const buildToolbar = () => {
		const box = document.getElementById("tools");
		box.textContent = "";
		for (const t of E.tools) t.key = null;
		const all = modeTools();
		all.forEach((t, i) => {
			t.key = String(i + 1);
			box.append(el("button", { "data-id": t.id, title: `${t.title || t.label} (${t.key})`, onclick: () => E.setTool(t) }, t.label));
		});
	};

	/** Town mode on or off (plans/town-designer.md): its tools in the toolbar, the village's things in
	 * the list, the view on the village. */
	E.setTown = (on) => {
		E.town = !!on;
		const u = new URL(location.href);
		if (E.town) u.searchParams.set("town", "1"); else u.searchParams.delete("town");
		history.replaceState(null, "", u);
		document.getElementById("town").classList.toggle("on", E.town);
		document.body.classList.toggle("town", E.town);
		buildToolbar();
		E.setTool(SELECT);
		E.sel = [];
		refreshList();
		refreshProps();
		if (E.town && E.townView) E.townView();
		E.draw();
	};

	// --- input ------------------------------------------------------------------------------------

	const onDown = (ev) => {
		canvas.focus();
		const [x, z] = E.toWorld(ev.offsetX, ev.offsetY);
		if (ev.button === 1 || ev.button === 2) {
			drag = { type: "pan", sx: ev.offsetX, sy: ev.offsetY, cx: E.view.cx, cz: E.view.cz };
			return;
		}
		if (E.tool) {
			if (E.tool.down) E.tool.down(x, z, ev);
			E.draw();
			return;
		}
		const h = pickHandle(x, z);
		if (h) {
			if (ev.altKey && h.handle.remove) {
				E.commit();
				h.handle.remove();
				E.changed();
				return;
			}
			E.commit();
			drag = { type: "handle", h, moved: false };
			if (E.kinds[h.sel.kind].beginEdit) E.kinds[h.sel.kind].beginEdit(h.sel.obj);
			return;
		}
		const hit = pick(x, z);
		if (hit) {
			if (!E.isSelected(hit.obj)) E.select(hit.kind, hit.obj, ev.shiftKey);
			else if (ev.shiftKey) { E.sel = E.sel.filter((s) => s.obj !== hit.obj); refreshList(); refreshProps(); E.draw(); return; }
			drag = { type: "move", x, z, moved: false };
			return;
		}
		if (ev.shiftKey) { drag = { type: "box", x0: x, z0: z }; return; }
		if (!ev.shiftKey && E.sel.length) E.select(null, null);
		drag = { type: "pan", sx: ev.offsetX, sy: ev.offsetY, cx: E.view.cx, cz: E.view.cz };
	};

	const onMove = (ev) => {
		mouse.x = ev.offsetX; mouse.y = ev.offsetY;
		const [x, z] = E.toWorld(ev.offsetX, ev.offsetY);
		mouse.wx = x; mouse.wz = z;
		document.getElementById("cursor").textContent =
			`x ${x.toFixed(1)}  z ${z.toFixed(1)}  height ${E.heightAt(x, z).toFixed(1)} m  slope ${Math.round(Math.atan(E.slopeAt(x, z)) * 180 / Math.PI)}°`;
		if (drag && drag.type === "pan") {
			E.view.cx = drag.cx - (ev.offsetX - drag.sx) / E.view.s;
			E.view.cz = drag.cz - (ev.offsetY - drag.sy) / E.view.s;
			E.draw();
			return;
		}
		if (drag && drag.type === "move") {
			if (!drag.moved) { E.commit(); drag.moved = true; for (const s of E.sel) if (E.kinds[s.kind].beginEdit) E.kinds[s.kind].beginEdit(s.obj); }
			const dx = x - drag.x, dz = z - drag.z;
			for (const s of E.sel) E.kinds[s.kind].move(s.obj, dx, dz);
			drag.x = x; drag.z = z;
			E.draw();
			return;
		}
		if (drag && drag.type === "handle") {
			drag.moved = true;
			drag.h.handle.set(x, z, ev);
			E.draw();
			return;
		}
		if (drag && drag.type === "box") { E.draw(); return; }
		if (E.tool && E.tool.move) { E.tool.move(x, z, ev); E.draw(); }
	};

	const onUp = (ev) => {
		const [x, z] = E.toWorld(ev.offsetX, ev.offsetY);
		if (drag && (drag.type === "move" || drag.type === "handle")) {
			if (drag.moved) {
				for (const s of E.sel) {
					for (const o of [s.obj]) if (E.kinds[s.kind].endEdit) E.kinds[s.kind].endEdit(o);
					roundShape(s.kind, s.obj);
				}
				E.changed();
			} else if (drag.type === "handle") undo.pop();
		} else if (drag && drag.type === "box") {
			const x0 = Math.min(drag.x0, x), x1 = Math.max(drag.x0, x), z0 = Math.min(drag.z0, z), z1 = Math.max(drag.z0, z);
			for (const kind in E.kinds) {
				if (!E.show[kind] || (E.town && kind === "areas")) continue;
				for (const o of E.layout[kind] || []) {
					const hs = E.kinds[kind].handles(o);
					if (hs.length && hs.every((h) => h.x >= x0 && h.x <= x1 && h.z >= z0 && h.z <= z1) && !E.isSelected(o)) E.sel.push({ kind, obj: o });
				}
			}
			refreshList(); refreshProps();
		} else if (E.tool && E.tool.up) E.tool.up(x, z, ev);
		drag = null;
		E.draw();
	};

	const onDbl = (ev) => {
		const [x, z] = E.toWorld(ev.offsetX, ev.offsetY);
		if (E.tool) { if (E.tool.dblclick) E.tool.dblclick(x, z); E.draw(); return; }
		// a corner on the edge of the selected line or patch
		for (const s of E.sel) {
			const spec = E.kinds[s.kind];
			if (spec.insertAt) {
				E.commit();
				if (spec.insertAt(s.obj, x, z, 8 / E.view.s)) { E.changed(); return; }
				undo.pop();
			}
		}
	};

	const onWheel = (ev) => {
		ev.preventDefault();
		const [x, z] = E.toWorld(ev.offsetX, ev.offsetY);
		const f = Math.exp(-ev.deltaY * 0.0015);
		E.view.s = Math.max(0.3, Math.min(40, E.view.s * f));
		// keep the point under the cursor still
		E.view.cx = x - (ev.offsetX - W / 2) / E.view.s;
		E.view.cz = z - (ev.offsetY - H / 2) / E.view.s;
		E.draw();
	};

	const onKey = (ev) => {
		if (ev.target.tagName === "INPUT" || ev.target.tagName === "SELECT") {
			if (ev.key === "Escape") ev.target.blur();
			return;
		}
		const k = ev.key.toLowerCase();
		if ((ev.ctrlKey || ev.metaKey) && k === "z" && !ev.shiftKey) { ev.preventDefault(); E.undo(); return; }
		if ((ev.ctrlKey || ev.metaKey) && (k === "y" || (k === "z" && ev.shiftKey))) { ev.preventDefault(); E.redo(); return; }
		if ((ev.ctrlKey || ev.metaKey) && k === "s") { ev.preventDefault(); E.save(); return; }
		if ((ev.ctrlKey || ev.metaKey) && k === "b") { ev.preventDefault(); E.bake(); return; }
		if ((ev.ctrlKey || ev.metaKey) && k === "d") { ev.preventDefault(); E.duplicateSelected(); return; }
		if (ev.ctrlKey || ev.metaKey || ev.altKey) return;
		if (E.tool && E.tool.keydown && E.tool.keydown(ev)) { ev.preventDefault(); E.draw(); return; }
		if (k === "escape") { if (E.tool) { if (E.tool.cancel) E.tool.cancel(); E.draw(); } else E.select(null, null); return; }
		if (k === "enter") { if (E.tool && E.tool.finish) { E.tool.finish(); E.draw(); } return; }
		if (k === "delete" || k === "backspace") { E.deleteSelected(); return; }
		const t = modeTools().find((t) => t.key === ev.key);
		if (t) E.setTool(t);
	};

	/** Rounds a shape's coordinates to 0.1 m (keeps the file tidy). */
	const roundShape = (kind, o) => {
		const r = (a) => a.map((p) => [E.round(p[0]), E.round(p[1])]);
		if (o.points) o.points = r(o.points);
		if (o.center) o.center = [E.round(o.center[0]), E.round(o.center[1])];
		if (o.at) o.at = [E.round(o.at[0]), E.round(o.at[1])];
		for (const k of ["radius", "inner"]) if (typeof o[k] === "number") o[k] = E.round(o[k]);
	};
	E.roundShape = roundShape;

	const resize = () => {
		const r = canvas.parentElement.getBoundingClientRect();
		const dpr = window.devicePixelRatio || 1;
		W = r.width; H = r.height;
		canvas.width = W * dpr; canvas.height = H * dpr;
		ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
		E.draw();
	};

	// --- the server --------------------------------------------------------------------------------

	const get = async (url) => (await fetch(E.q(url), { cache: "no-store" })).json();

	/** The layout as saved: no editor-only fields (those starting with "_"). */
	const clean = () => JSON.parse(JSON.stringify(E.layout, (k, v) => (k.startsWith("_") ? undefined : v)));

	E.save = async () => {
		E.status("Saving…");
		const r = await fetch(E.q("/api/layout"), { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(clean()) });
		if (!r.ok) { E.status("Couldn't save: " + (await r.text()), "bad"); return false; }
		E.dirty = false;
		updateButtons();
		E.status("Saved.", "ok");
		return true;
	};

	E.runGodot = async (url, what) => {
		const btns = document.querySelectorAll("header button");
		btns.forEach((b) => (b.disabled = true));
		const t0 = Date.now();
		const tick = setInterval(() => E.status(`${what}… ${Math.round((Date.now() - t0) / 1000)} s`), 500);
		let r;
		try {
			r = await (await fetch(E.q(url), { method: "POST" })).json();
		} catch (e) {
			r = { ok: false, errors: [String(e)] };
		}
		clearInterval(tick);
		btns.forEach((b) => (b.disabled = false));
		updateButtons();
		return r;
	};

	/** The same JSON whatever order its keys are in. */
	const canon = (v) => (Array.isArray(v) ? v.map(canon) : v && typeof v === "object"
		? Object.fromEntries(Object.keys(v).sort().map((k) => [k, canon(v[k])])) : v);
	/** Whether the land is out of date: the terrain shapes, where the anchored buildings and places
	 * stand (their pads), or the walkways (the lanes painted along them) differ from what it was last
	 * made from. (An old record has no anchors or walkways: then only the shapes count.) */
	const terrainChanged = async () => {
		if (!E.mapInfo().made) return true;  // (a new map: its land isn't made yet)
		const applied = await get("/api/terrain_applied");
		const shapes = Array.isArray(applied) ? applied : (applied && applied.terrain) || [];
		const shaping = (list) => list.filter((t) => t.type !== "mining");  // (the mining half doesn't shape the land)
		if (JSON.stringify(canon(shaping(shapes))) !== JSON.stringify(canon(shaping(clean().terrain || [])))) return true;
		if (!applied || Array.isArray(applied) || !applied.anchors) return false;
		// (an added building's type, the market's size and the village pond on it change the land too)
		const stand = (list) => JSON.stringify(canon((list || []).map((a) => ({ id: a.id, at: a.at, yaw: a.yaw, placed: a.placed, type: a.type,
			market: a.market, pond: a.spots && a.spots.VillagePond }))));
		if (applied.areas && JSON.stringify(canon(applied.areas)) !== JSON.stringify(canon(clean().areas || []))) return true;
		if (stand(applied.anchors) !== stand(clean().anchors)) return true;
		if (!applied.walkways) return false;  // (the lanes are painted along the walkways: redrawn ones need the land redone)
		const walks = (list) => JSON.stringify(canon((list || []).map((l) => ({ id: l.id, points: l.points }))));
		const mine = clean().lines.filter((l) => (E.catalog.lines[l.type] || {}).walk);
		return walks(applied.walkways) !== walks(mine);
	};

	E.bake = async () => {
		if (!(await E.save())) return;
		let r;
		if (await terrainChanged()) {
			const first = !E.mapInfo().made;
			if (!confirm(first ? "Make this map's land (a minute or more, longer for a big map), draw it, then bake?"
				: "The terrain shapes or the buildings moved: regenerate the land (about a minute), redraw the map, then bake?")) { E.status("Saved; not baked."); return; }
			r = await E.runGodot("/api/terrain", first ? "Making the land, then baking" : "Regenerating the land, then baking");
			E.maps = await get("/api/maps");
			await E.reloadWorld();
			E.terrainReport = await get("/api/terrain_report");
		} else {
			r = await E.runGodot("/api/bake", "Baking (Godot is placing everything)");
		}
		E.baked = await get("/api/baked");
		E.bakedStale = false;
		refreshWarnings();
		E.draw();
		if (r.ok) E.status(`Baked in ${r.seconds} s: ${(E.baked.nodes || []).length} gatherables, ${(E.baked.warnings || []).length} warnings.`, "ok");
		else E.status("Bake failed: " + (r.errors || []).join(" / "), "bad");
	};

	E.reloadWorld = async () => {
		const [x0, z0, w, d] = E.bounds();
		// (a map not drawn yet has none: flat ground at 0, nothing on it)
		E.world = { origin: [x0, z0], width: w, depth: d, things: [], labels: [], roads: [], anchors: {}, water_level: -0.15, ...(await get("world.json")) };
		await new Promise((done) => {
			mapImg = new Image();
			mapImg.onload = done;
			mapImg.onerror = done;
			mapImg.src = E.q("map.png?" + Date.now());
		});
	};

	// --- maps (plans/map-maker.md) -------------------------------------------------------------------

	/** Opens map `id` (the page reloads on it, asking first if there's unsaved work). */
	E.openMap = (id) => {
		if (id === E.mapId) return;
		if (E.dirty && !confirm("Leave without saving?")) return;
		E.dirty = false;
		location.search = "?map=" + encodeURIComponent(id);
	};
	const refreshMaps = () => {
		const box = document.getElementById("maplist");
		box.textContent = "";
		for (const m of E.maps.maps) {
			const open = m.id === E.mapId, plays = m.id === E.maps.active;
			box.append(el("div", { class: "m" + (open ? " open" : "") },
				el("span", { class: "name" }, m.name, el("span", { class: "muted" }, `  ${m.size[0]} × ${m.size[1]} m${m.made ? "" : ", land not made yet"}`)),
				plays ? el("span", { class: "tag", title: "The map the game plays" }, "played") : el("button", {
					title: "The game plays this map from now on",
					onclick: async () => {
						if (!confirm(`Play ${m.name} in the game from now on? (Its worlds are kept apart from the other maps'.)`)) return;
						await fetch("/api/maps/play", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id: m.id }) });
						E.maps = await get("/api/maps");
						refreshMaps();
					},
				}, "Play this one"),
				open ? el("span", { class: "muted" }, "open") : el("button", { onclick: () => E.openMap(m.id) }, "Open")));
		}
	};
	const setupMaps = () => {
		const dlg = document.getElementById("mapsdlg");
		document.getElementById("mapname").textContent = E.mapInfo().name;
		document.title = `${E.mapInfo().name}: map editor`;
		document.getElementById("maps").onclick = () => { refreshMaps(); dlg.showModal(); };
		document.getElementById("closemaps").onclick = () => dlg.close();
		// sizes come in whole land tiles: 256 m at a point every 1 m, 128 m at every 0.5 m (serve.py tile())
		const sizes = () => {
			const step = 256 * Number(document.getElementById("newspacing").value);
			for (const [id, want] of [["newwidth", 384], ["newdepth", 512]]) {
				const s = document.getElementById(id), had = Number(s.value) || want;
				s.replaceChildren();
				for (let v = step; v <= 2048; v += step) s.append(el("option", { value: v }, `${v}`));
				s.value = String(Math.max(step, Math.round(had / step) * step));
			}
		};
		document.getElementById("newspacing").onchange = sizes;
		sizes();
		document.getElementById("newmap").onclick = async () => {
			const name = document.getElementById("newname").value.trim();
			if (!name) { document.getElementById("newname").focus(); return; }
			const r = await (await fetch("/api/maps/new", { method: "POST", headers: { "Content-Type": "application/json" },
				body: JSON.stringify({ name, width: Number(document.getElementById("newwidth").value), depth: Number(document.getElementById("newdepth").value),
					spacing: Number(document.getElementById("newspacing").value) }) })).json();
			if (!r.ok) { alert(r.error || "Couldn't make it."); return; }
			E.openMap(r.id);
		};
	};

	E.start = async () => {
		canvas = document.getElementById("map");
		ctx = canvas.getContext("2d");
		canvas.tabIndex = 0;
		E.status("Loading…");
		[E.maps, E.layout, E.catalog, E.baked, E.terrainReport] = await Promise.all([get("/api/maps"), get("/api/layout"), get("/api/catalog"), get("/api/baked"), get("/api/terrain_report")]);
		for (const k of ["areas", "labels", "terrain", "patches", "plots", "lines", "points", "anchors"]) E.layout[k] = E.layout[k] || [];
		await E.reloadWorld();
		if (E.loadHome) await E.loadHome();
		setupMaps();
		{  // start on the map's middle, all of it in view
			const [x0, z0, w, d] = E.bounds();
			const r = canvas.parentElement.getBoundingClientRect();
			E.view = { cx: x0 + w / 2, cz: z0 + d / 2, s: Math.max(0.3, Math.min(r.width / w, r.height / d) * 0.95) };
		}
		{
			const tb = document.getElementById("town");
			const v = E.villageArea ? E.villageArea() : null;
			tb.disabled = !v;
			tb.title = v ? "Town mode: the village's buildings, plots, yards and decorations" : "This map has no village yet (place it with the Areas tool)";
			if (!v) E.town = false;
			tb.onclick = () => E.setTown(!E.town);
		}
		buildToolbar();
		E.setTool(SELECT);
		if (E.town) E.setTown(true);
		refreshLayers();
		refreshList();
		refreshWarnings();
		updateButtons();
		window.addEventListener("resize", resize);
		canvas.addEventListener("mousedown", onDown);
		window.addEventListener("mousemove", (ev) => { if (ev.target === canvas || drag) onMove(ev.target === canvas ? ev : { offsetX: ev.clientX - canvas.getBoundingClientRect().left, offsetY: ev.clientY - canvas.getBoundingClientRect().top, shiftKey: ev.shiftKey, altKey: ev.altKey }); });
		window.addEventListener("mouseup", (ev) => { if (drag || ev.target === canvas) onUp(ev.target === canvas ? ev : { offsetX: ev.clientX - canvas.getBoundingClientRect().left, offsetY: ev.clientY - canvas.getBoundingClientRect().top, shiftKey: ev.shiftKey }); });
		canvas.addEventListener("dblclick", onDbl);
		canvas.addEventListener("wheel", onWheel, { passive: false });
		canvas.addEventListener("contextmenu", (ev) => ev.preventDefault());
		window.addEventListener("keydown", onKey);
		window.addEventListener("beforeunload", (ev) => { if (E.dirty) { ev.preventDefault(); ev.returnValue = ""; } });
		document.getElementById("undo").onclick = E.undo;
		document.getElementById("redo").onclick = E.redo;
		document.getElementById("save").onclick = E.save;
		document.getElementById("bake").onclick = E.bake;
		document.getElementById("filter").oninput = refreshList;
		resize();
		E.status(`${E.layout.patches.length} patches, ${E.layout.lines.length} lines, ${E.layout.points.length} points.`);
	};

	return E;
})();
