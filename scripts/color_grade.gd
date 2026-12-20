class_name ColorGrade
## Builds the colour-grading lookup table (a small 3D texture, the Environment's
## adjustment_color_correction) from two tints: one for the darks, one for the brights. The time of
## day's grade (cool blue nights, a warm dusk) and the biome's (BiomeMood shadow_tint /
## highlight_tint) multiply together; DayNightSky rebuilds the table when the result changes.
## Also calms the greens (grass and leaves are painted bright; plans/lighting.md): less saturated
## and nudged toward olive, and a gentle S-curve for contrast.

const SIZE := 16


## The table: every colour's darks pulled toward `shadows`, its brights toward `highlights`;
## greens lose `green_calm` of their saturation and turn `green_warm` toward yellow (0..1 each);
## `contrast` (0..1) is how strong the S-curve is.
static func make_lut(shadows: Color, highlights: Color, green_calm := 0.0, green_warm := 0.0,
		contrast := 0.0) -> ImageTexture3D:
	var images: Array[Image] = []
	for b in SIZE:
		var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for g in SIZE:
			for r in SIZE:
				var c := Color(r / (SIZE - 1.0), g / (SIZE - 1.0), b / (SIZE - 1.0))
				c = _calm_greens(c, green_calm, green_warm)
				c = _s_curve(c, contrast)
				var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				var dark := (1.0 - lum) * (1.0 - lum)
				var bright := lum * lum
				var tint := Color.WHITE.lerp(shadows, dark) * Color.WHITE.lerp(highlights, bright)
				img.set_pixel(r, g, Color(clampf(c.r * tint.r, 0, 1), clampf(c.g * tint.g, 0, 1),
						clampf(c.b * tint.b, 0, 1)))
		images.append(img)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, images)
	return tex


## Greens (hue about 75..160 degrees, most at 115) lose saturation and slide toward yellow.
static func _calm_greens(c: Color, calm: float, warm: float) -> Color:
	if (calm <= 0.0 and warm <= 0.0) or c.s < 0.01:
		return c
	var w := clampf(1.0 - absf(c.h - 0.32) / 0.12, 0.0, 1.0)  # how green
	w = w * w * (3.0 - 2.0 * w) * smoothstep(0.05, 0.3, c.s)
	if w <= 0.0:
		return c
	return Color.from_hsv(c.h - 0.035 * warm * w, c.s * (1.0 - calm * w), c.v)


## A gentle S-curve on each channel round middle grey.
static func _s_curve(c: Color, k: float) -> Color:
	if k <= 0.0:
		return c
	var f := func(x: float) -> float: return lerpf(x, x * x * (3.0 - 2.0 * x), k)
	return Color(f.call(c.r), f.call(c.g), f.call(c.b))
