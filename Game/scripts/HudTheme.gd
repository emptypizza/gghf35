class_name HudTheme

static func panel_style(bg: Color, radius: int, border_col: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if border_w > 0:
		sb.border_color = border_col
		sb.set_border_width_all(border_w)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

static func label(text: String, size: int, color: Color, outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.12, 0.10, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	return l

static func poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = points
	p.color = color
	return p

static func disc(cx: float, cy: float, r: float, color: Color) -> Polygon2D:
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * float(i) / 18.0
		pts.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return poly(pts, color)

static func coin_icon(pos: Vector2, r: float) -> Node2D:
	var root := Node2D.new()
	root.position = pos
	root.add_child(disc(0, 0, r, Color(0.78, 0.58, 0.15)))
	root.add_child(disc(0, 0, r * 0.78, Color(1.0, 0.85, 0.30)))
	root.add_child(disc(0, 0, r * 0.42, Color(0.85, 0.65, 0.18)))
	return root

static func role_icon(icon: String, h: float) -> Node2D:
	var root := Node2D.new()
	match icon:
		"sword":
			root.add_child(poly(PackedVector2Array([
				Vector2(-0.12 * h, -h), Vector2(0.12 * h, -h),
				Vector2(0.17 * h, 0.30 * h), Vector2(-0.17 * h, 0.30 * h)]), Color(0.90, 0.93, 0.98)))
			root.add_child(poly(PackedVector2Array([
				Vector2(-0.5 * h, 0.30 * h), Vector2(0.5 * h, 0.30 * h),
				Vector2(0.5 * h, 0.45 * h), Vector2(-0.5 * h, 0.45 * h)]), Color(0.88, 0.66, 0.20)))
			root.add_child(poly(PackedVector2Array([
				Vector2(-0.10 * h, 0.45 * h), Vector2(0.10 * h, 0.45 * h),
				Vector2(0.10 * h, 0.90 * h), Vector2(-0.10 * h, 0.90 * h)]), Color(0.45, 0.30, 0.18)))
			root.add_child(disc(0, 0.95 * h, 0.12 * h, Color(0.88, 0.66, 0.20)))
		"heart":
			var pts := PackedVector2Array()
			for i in 25:
				var t := TAU * float(i) / 24.0
				var x := 16.0 * pow(sin(t), 3.0)
				var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				pts.append(Vector2(x / 16.0 * h, y / 16.0 * h * 0.9 - 0.08 * h))
			root.add_child(poly(pts, Color(0.95, 0.42, 0.56)))
		"staff":
			root.add_child(poly(PackedVector2Array([
				Vector2(-0.09 * h, -0.30 * h), Vector2(0.09 * h, -0.30 * h),
				Vector2(0.09 * h, 0.92 * h), Vector2(-0.09 * h, 0.92 * h)]), Color(0.52, 0.35, 0.20)))
			root.add_child(disc(0, -0.52 * h, 0.32 * h, Color(0.45, 0.80, 1.0)))
			root.add_child(disc(0, -0.52 * h, 0.18 * h, Color(0.88, 0.96, 1.0)))
	return root
