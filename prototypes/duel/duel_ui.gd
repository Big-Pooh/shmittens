extends Node2D



const TRACK_AT: = Rect2(290, 588, 700, 96)
const INK: = Color(0.1, 0.04, 0.16, 0.93)

var duel
var bold: = FontVariation.new()
var pops: Array = []
var bigs: Array = []
var says: Array = []
var banner_: Dictionary = {}
var title_: Array = []
var cards_at: float = 0.0
var picked_at: float = -1.0
var hp_shock: float = 0.0
var hp_seen: float = 1.0
var lights: float = 1.0
var bars: float = 0.0
var end_at: float = -1.0
var star_t: Dictionary = {}
var beat: float = 0.0
var sheet: Texture2D = preload("res://Art/Popo-AnimationSheet.png")
var dj: Texture2D = preload("res://Art/Generated/boss_dj_squeak.png")
var mouse: Texture2D = preload("res://Art/Generated/grunt.png")


func _ready() -> void:
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.9
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func pop(t: String, p: Vector2, color: Color, size: int, life: float) -> void:
	pops.append({"t": t, "p": p.clamp(Vector2(110, 90), Vector2(1170, 540)), "color": color, "size": size, "life": life, "max": life})


func big(t: String, b: float, length: float, color: Color) -> void:
	bigs.append({"t": t, "b": b, "len": length, "color": color})


func say(who: String, t: String, b: float, length: float) -> void:
	says = says.filter(func (s): return s.who != who)
	says.append({"who": who, "t": t, "b": b, "len": length})


func banner(name_: String, sub: String, b: float, length: float) -> void:
	banner_ = {"t": name_, "sub": sub, "b": b, "len": length}


func title(b: float, length: float) -> void:
	title_ = [b, length]


func star_pop(i: int) -> void:
	star_t[i] = beat


func card_rect(i: int) -> Rect2:
	return Rect2(160 + i * 330, 190, 300, 300)


func menu_rect(i: int) -> Rect2:
	return Rect2(330 + i * 330, 410, 290, 84)


func skip_rect() -> Rect2:
	return Rect2(1060, 20, 200, 46)


func again_rect() -> Rect2:
	return Rect2(490, 530, 300, 74)


func step(delta: float, b: float) -> void:
	beat = b
	for p in pops:
		p.life -= delta
	pops = pops.filter(func (p): return p.life > 0.0)
	bigs = bigs.filter(func (g): return beat < g.b + g.len)
	says = says.filter(func (s): return beat < s.b + s.len)
	hp_shock = move_toward(hp_shock, 0.0, delta * 4.0)
	hp_seen = lerpf(hp_seen, duel.hp / duel.BOSS_HP, 1.0 - pow(0.01, delta))
	bars = lerpf(bars, duel.bars_goal, 1.0 - pow(0.002, delta))
	queue_redraw()




func words(t: String, center: Vector2, size: int, color: Color, outline: int = -1) -> void:
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var at = center + Vector2( -w.x / 2.0, size * 0.36)
	draw_string_outline(bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline if outline >= 0 else maxi(size / 5, 6), Color(0.09, 0.02, 0.15, color.a))
	draw_string(bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func panel(r: Rect2, color: Color, edge: Color, width: int = 3, radius: int = 18) -> void:
	var s: = StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.draw(get_canvas_item(), r)


func cat_face(p: Vector2, px: float) -> void:
	draw_texture_rect_region(sheet, Rect2(p - Vector2(32, 24) * px, Vector2(64, 48) * px), Rect2(0, 0, 64, 48))


func pic(t: Texture2D, p: Vector2, px: float) -> void:
	var z = t.get_size() * px
	draw_texture_rect(t, Rect2(p - z / 2.0, z), false)


func star(p: Vector2, r: float, color: Color, turn: float = 0.0) -> void:
	star_on(self, p, r, color, turn)


func star_on(c: CanvasItem, p: Vector2, r: float, color: Color, turn: float = 0.0) -> void:
	var pts: = PackedVector2Array()
	for k in 10:
		pts.append(p + Vector2.from_angle( -PI / 2.0 + turn + k * PI / 5.0) * (r if k % 2 == 0 else r * 0.48))
	c.draw_colored_polygon(pts, color)




func _draw() -> void:
	if duel == null:
		return
	if duel.flash.a > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), duel.flash)
	if duel.menu:
		_menu()
		return
	var show_play = end_at < 0.0 and bars < 0.5 and not duel.choosing and (beat > 13.5 or not duel.lesson.is_empty())
	if show_play:
		if duel.lesson.is_empty():
			_hud()
		else:
			_lesson()
		if duel.turn != "":
			_track()
	if bars > 0.01:
		draw_rect(Rect2(0, 0, 1280, 84 * bars), Color.BLACK)
		draw_rect(Rect2(0, 720 - 84 * bars, 1280, 84 * bars), Color.BLACK)
	if duel.tracing:
		_trace()
	if duel.soloing:
		words("TAP!", Vector2(640, 676), 40, duel.GOLD)
	if duel.choosing:
		_cards()
	for p in pops:
		var k = 1.0 - p.life / p.max
		var size = int(p.size * (1.0 + 0.55 * pow(1.0 - minf(k * 5.0, 1.0), 2.0)))
		words(p.t, p.p + Vector2(0, -34.0 * k), size, Color(p.color, minf(p.life / p.max * 2.5, 1.0)))
	for g in bigs:
		if beat >= g.b:
			var k = (beat - g.b) / g.len
			var grow = 1.0 + 0.9 * pow(1.0 - minf((beat - g.b) * 4.0, 1.0), 2.0)
			var fit = minf(1.0, 1180.0 / bold.get_string_size(g.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 74).x)
			words(g.t, Vector2(640, 168 if duel.lesson.is_empty() else 245), int(74 * grow * fit), Color(g.color, clampf((1.0 - k) * 6.0, 0.0, 1.0)), 16)
	if not banner_.is_empty() and beat >= banner_.b and beat < banner_.b + banner_.len:
		var k = minf((beat - banner_.b) * 3.0, 1.0)
		var out = clampf((banner_.b + banner_.len - beat) * 3.0, 0.0, 1.0)
		var x = lerpf(-700.0, 0.0, 1.0 - pow(1.0 - k, 3.0)) - (1.0 - out) * 900.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, 470), Vector2(x + 700, 470), Vector2(x + 650, 600), Vector2(x, 600)]), Color(0.85, 0.22, 0.58, 0.95))
		words(banner_.t, Vector2(x + 320, 518), 76, Color.WHITE, 14)
		words(banner_.sub, Vector2(x + 320, 574), 26, Color(1, 0.9, 0.6))
	for s in says:
		if beat >= s.b:
			_bubble(s)
	if not title_.is_empty() and beat < title_[0] + title_[1]:
		_title()
	if end_at >= 0.0:
		_end()
	if duel.auto:
		draw_string(ThemeDB.fallback_font, Vector2(14, 712), "prototype - autopilot", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45))


func _hud() -> void:
	for i in duel.HEARTS:
		var on = i < duel.hearts
		var p = Vector2(44 + i * 40, 42)
		var col = Color(1, 0.38, 0.5) if on else Color(1, 1, 1, 0.16)
		draw_circle(p + Vector2(-7, -4), 9, col)
		draw_circle(p + Vector2(7, -4), 9, col)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-15.5, -1), p + Vector2(15.5, -1), p + Vector2(0, 17)]), col)

	var full = duel.meter >= duel.METER_FULL
	var r = Rect2(26, 74, 250, 24)
	panel(r, INK, Color(0.75, 0.6, 1.0), 2, 12)
	var w = (r.size.x - 8) * duel.meter / duel.METER_FULL
	if w > 6:
		panel(Rect2(r.position + Vector2(4, 4), Vector2(w, 16)), duel.GOLD if not full or int(beat * 4.0) % 2 else Color.WHITE, Color.TRANSPARENT, 0, 8)
	words("POWER SOLO READY!" if full else "POWER SOLO", Vector2(151, 86), 16, Color.WHITE, 5)
	if duel.streak > 0:
		words("%d PERFECT TURN%s" % [duel.streak, "S" if duel.streak > 1 else ""], Vector2(1130, 42), 24, duel.GOLD)
	if duel.in_boss:
		var b = Rect2(390, 26, 500, 26)
		panel(b.grow(3), INK, duel.PINK, 3, 14)
		panel(Rect2(b.position, Vector2(maxf(b.size.x * hp_seen, 14), b.size.y)), Color(1, 0.9, 0.7), Color.TRANSPARENT, 0, 11)
		panel(Rect2(b.position, Vector2(maxf(b.size.x * duel.hp / duel.BOSS_HP, 14), b.size.y)), duel.PINK.lerp(Color.WHITE, hp_shock), Color.TRANSPARENT, 0, 11)
		words("DJ SQUEAK", Vector2(640, 39), 20, Color.WHITE, 6)



func _track() -> void:
	var TRACK = TRACK_AT if duel.turn_len <= 4.0 else TRACK_AT.grow_individual(180, 0, 180, 0)
	var mine = duel.turn != "theirs"   # (also in the count-in: the notes to play are already up)
	var tone = duel.MINT if mine else duel.PINK
	var pulse = pow(1.0 - (beat - floorf(beat)), 2.0)
	panel(TRACK.grow(3.0 * pulse), INK, tone, 4, 26)
	var x0 = TRACK.position.x + 62.0
	var span = TRACK.size.x - 92.0
	var y = TRACK.get_center().y
	var L = duel.turn_len
	draw_line(Vector2(x0 - 24, y), Vector2(x0 + span, y), Color(1, 1, 1, 0.18), 4.0)
	for k in int(L):
		var x = x0 + span * k / L
		draw_line(Vector2(x, y - 30), Vector2(x, y + 30), Color(1, 1, 1, 0.3), 3.0)
	var t = beat - (duel.mine_start if mine else duel.turn_start)
	for note in duel.notes:
		var p = Vector2(x0 + span * note.b / L, y)
		var r = 25.0 if note.w != "ba" else 16.0
		if note.state == "":
			continue
		var age = beat - note.at
		var stamp = 1.0 + 0.9 * pow(1.0 - clampf(age * 4.0, 0.0, 1.0), 2.0)
		if note.fake:
			draw_circle(p, 19.0, Color(0.42, 0.38, 0.5))
			for s in [-1.0, 1.0]:
				draw_line(p + Vector2(-17, -17 * s), p + Vector2(17, 17 * s), Color(1, 0.3, 0.4), 7.0)
			continue
		match note.state:
			"sung":
				if mine:
					var d = note.b - t
					draw_circle(p, r, Color(1, 1, 1, 0.16))
					draw_arc(p, r, 0, TAU, 32, Color.WHITE, 4.0)
					if d > -0.1 and d < 1.0:
						draw_arc(p, r + 30.0 * maxf(d, 0.0), 0, TAU, 32, Color(duel.MINT, 1.0 - d), 4.0)
				else:
					draw_circle(p, r * stamp, duel.PINK)
					draw_circle(p + Vector2( -r, -r) * 0.28, r * 0.28, Color(1, 1, 1, 0.6))
			"perfect", "good":
				var col = duel.GOLD if note.state == "perfect" else duel.MINT
				draw_circle(p, r * 1.5 * stamp, Color(col, 0.25))
				star(p, r * 1.35 * stamp, col, 0.1)
			"miss":
				draw_arc(p, r, 0, TAU, 32, Color(0.6, 0.5, 0.65), 4.0)
				words("MISS", p, 17, Color(1, 0.55, 0.65), 6)

	var hx = x0 + span * clampf(t / L, -0.03, 1.0)
	draw_line(Vector2(hx, y - 42), Vector2(hx, y + 42), Color(tone, 0.9), 4.0)
	if mine:
		cat_face(Vector2(hx - 2, y - 52), 0.95)
	else:
		pic(dj if duel.in_boss else mouse, Vector2(hx, y - 56), 1.6 if duel.in_boss else 2.0)
	var quick = L < 4.0
	var text = "YOUR TURN - PLAY IT BACK" if mine else "THEIR TURN - DODGE"
	if quick:
		text = "YOU!" if mine else "SQUEAK!"
	if duel.turn == "ready":
		text = "READY?" if quick else "YOUR TURN - GET READY"
	var tw = 190.0 if quick else 400.0
	panel(Rect2(640 - tw / 2.0, 684, tw, 32), tone, INK, 3, 14)
	var tag = Vector2(640, 700)
	var ww = bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	draw_string(bold, tag + Vector2( -ww.x / 2.0, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.14, 0.03, 0.2))


func _trace() -> void:
	var b = beat - duel.solo_start - 3.0
	for i in 4:
		var p = duel.STARS[i]
		var d = i - b
		var done = i in duel.stars_hit
		if i > 0:
			draw_dashed_line(duel.STARS[i - 1], p, Color(1, 1, 1, 0.35), 4.0, 16.0)
		if done:
			var k = clampf((beat - star_t.get(i, beat)) * 2.5, 0.0, 1.0)
			draw_circle(p, 40.0 + 70.0 * k, Color(duel.GOLD, 0.5 * (1.0 - k)))
			star(p, 46.0, duel.GOLD, beat)
		else:
			star(p, 36.0, Color(1, 1, 1, 0.55))
			if d < 1.2 and d > -0.2:
				draw_arc(p, 42.0 + 70.0 * maxf(d, 0.0), 0, TAU, 40, Color(duel.MINT, 1.2 - d), 6.0)
	if duel.trace.size() > 2:
		draw_polyline(duel.trace, Color(duel.GOLD, 0.35), 26.0)
		draw_polyline(duel.trace, duel.GOLD, 12.0)
		draw_polyline(duel.trace, Color.WHITE, 5.0)
	draw_circle(duel.cursor, 12.0, Color.WHITE)
	words("DRAW: reach each star on the beat" + ("" if duel.touch else " with your mouse"), Vector2(640, 676), 32, duel.GOLD)


func _cards() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.05, 0.01, 0.1, 0.62))
	words("PICK A POWER-UP", Vector2(640, 118), 54, duel.GOLD)
	for i in 3:
		var k = clampf((beat - cards_at - i * 0.5) * 2.0, 0.0, 1.0)
		if k <= 0.0:
			continue
		var r = card_rect(i)
		r.position.y += 500.0 * pow(1.0 - k, 3.0) + sin(beat * PI + i) * 5.0
		var chosen = duel.power == i
		if duel.power >= 0 and not chosen:
			continue
		if chosen:
			r = r.grow(14.0 + 10.0 * pow(1.0 - clampf((beat - picked_at) * 2.0, 0.0, 1.0), 2.0))
		panel(r, Color(0.98, 0.86, 0.95) if chosen else Color(0.3, 0.13, 0.36), duel.GOLD if chosen else duel.PINK, 6, 24)
		var c = r.get_center()
		var icon: Texture2D = duel.pic(duel.POWERS[i].icon)
		if i == 0:
			for f in 3:
				pic(duel.pic(["companion_nori", "companion_kiwi", "companion_pip"][f]), Vector2(c.x + (f - 1) * 82, c.y - 62), 4.6)
		else:
			pic(icon, Vector2(c.x, c.y - 62), 7.0 if i == 1 else 6.5)
		words(duel.POWERS[i].name, Vector2(c.x, c.y + 30), 27, Color.WHITE)
		var lines = duel.POWERS[i].text.split("\n")
		for l in lines.size():
			words(lines[l], Vector2(c.x, c.y + 74 + l * 28), 19, Color(1, 0.92, 0.98), 6)
		if not chosen:
			words(str(i + 1), Vector2(r.position.x + 26, r.position.y + 26), 26, duel.GOLD)


func _bubble(s: Dictionary) -> void:
	var cat = s.who == "cat"
	var k = clampf((beat - s.b) * 4.0, 0.0, 1.0)
	var size = 25
	var w = bold.get_string_size(s.t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 118.0
	var y = 92.0 if bars < 0.5 else 112.0
	var r = Rect2(60 if cat else (880 if bars < 0.5 else 1220) - w, y - 16.0 * (1.0 - k), w, 62)
	panel(r, Color(duel.GOLD, k) if cat else Color(1, 0.74, 0.88, k), Color(0.14, 0.03, 0.2, k), 4, 20)
	if cat:
		cat_face(Vector2(r.position.x + 48, r.get_center().y), 1.25)
	else:
		pic(dj, Vector2(r.position.x + 48, r.get_center().y), 2.0)
	draw_string(bold, Vector2(r.position.x + 96, r.get_center().y + 9), s.t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.14, 0.03, 0.2, k))


func _title() -> void:
	var left = title_[0] + title_[1] - beat
	var a = clampf(left * 2.0, 0.0, 1.0)
	var pulse = pow(1.0 - (beat - floorf(beat)), 3.0)
	words("SHMITTENS!", Vector2(640, 205), 60, Color(duel.PINK, a))
	words("MUSICAL DUEL", Vector2(640, 292), int(104 + 8 * pulse), Color(duel.GOLD, a), 20)
	words("a superhero cat vs. the robot mice, one rhythm at a time", Vector2(640, 382), 26, Color(1, 1, 1, a))


func _end() -> void:
	var k = clampf((beat - end_at) * 1.5, 0.0, 1.0)
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.05, 0.01, 0.1, 0.72 * k))
	words("DUEL WON!", Vector2(640, 190), 84, Color(duel.GOLD, k), 18)
	var s = duel.stats
	var total = maxi(s.perfect + s.good + s.miss, 1)
	words("%d of %d notes played back" % [s.perfect + s.good, total], Vector2(640, 310), 34, Color(1, 1, 1, k))
	words("%d of %d perfect turns" % [s.perfect_turns, s.turns], Vector2(640, 362), 34, Color(1, 1, 1, k))
	words("dodge their rhythm   >   play it back   >   power solo", Vector2(640, 470), 28, Color(duel.MINT, k))
	if not duel.auto:
		_button(again_rect(), "PLAY AGAIN", duel.GOLD, k)




func _button(r: Rect2, t: String, color: Color, alpha: float = 1.0) -> void:
	var over = r.has_point(duel.cursor)
	panel(r.grow(4.0 if over else 0.0), Color(color, alpha), Color(1, 1, 1, alpha) if over else Color(INK, alpha), 4, 22)
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 27)
	draw_string(bold, r.get_center() + Vector2( -w.x / 2.0, 10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(0.14, 0.03, 0.2, alpha))


func _menu() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.05, 0.01, 0.1, 0.45))
	words("SHMITTENS!", Vector2(640, 130), 56, duel.PINK)
	words("MUSICAL DUEL", Vector2(640, 215), 100, duel.GOLD, 20)
	words("Dodge their rhythm. Then play it back.", Vector2(640, 315), 30, Color.WHITE)
	_button(menu_rect(0), "LEARN TO PLAY", duel.MINT)
	_button(menu_rect(1), "SKIP TO DUEL", duel.PINK)
	words("First time? Learn to play takes about a minute and tunes the game to your ears.", Vector2(640, 545), 20, Color(1, 1, 1, 0.9), 6)
	words("Hear the drum when you start? If not: volume up, silent mode off.", Vector2(640, 580), 20, duel.GOLD, 6)
	var window = DisplayServer.window_get_size()
	if window.y > window.x:
		words("TURN YOUR PHONE SIDEWAYS", Vector2(640, 630), 46, duel.GOLD)
	words("early prototype", Vector2(640, 690), 15, Color(1, 1, 1, 0.5), 4)


func _lesson() -> void:
	var l = duel.lesson
	var r = Rect2(230, 18, 800, 112)
	panel(r, INK, duel.GOLD, 4, 24)
	words("%d/4   %s" % [l.step, l.title], Vector2(630, 50), 34, duel.GOLD)
	words(l.text, Vector2(630, 97), 21, Color.WHITE, 5)
	for i in l.of:
		var p = Vector2(630 + (i - (l.of - 1) / 2.0) * 44.0, 160)
		if i < l.done:
			star(p, 17.0, duel.GOLD)
		else:
			draw_arc(p, 11.0, 0, TAU, 24, Color(1, 1, 1, 0.6), 3.0)
	panel(skip_rect(), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.5), 2, 14)
	words("SKIP" if duel.touch else "SKIP (TAB)", skip_rect().get_center(), 19, Color.WHITE, 5)
