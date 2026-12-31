class_name DuelUi
extends Node2D

# Everything drawn on top of the fight, and every menu. Immediate mode: a screen draws its buttons
# with button(), which also remembers where they are; game.gd asks hit() what was pressed.
# Coordinates are 1280x720 with the origin at the left of the middle 1280 px (game.gd moves the
# whole picture on wider screens; `side` is how much there is to either side).

const INK: Color = Color(0.1, 0.04, 0.16, 0.93)
const DARK: Color = Color(0.14, 0.03, 0.2)
const PINK: Color = DuelBattle.PINK
const MINT: Color = DuelBattle.MINT
const GOLD: Color = DuelBattle.GOLD
const ICE: Color = DuelBattle.ICE
const LILAC: Color = DuelBattle.LILAC
const TRACK_AT: Rect2 = Rect2(290, 588, 700, 96)
const BOSS_BAR: Rect2 = Rect2(390, 26, 500, 26)
const UNDER_BUBBLE: float = 34.0
const POWER_ROW: float = 100.0   # the list on the pause screen
const POWER_SIZE: int = 27
const POWER_ICON: float = 34.0   # under the hearts
const PAUSE_RIGHT: float = 836.0
const ROW: int = 9             # hearts that fit left of it

var game
var bold = FontVariation.new()
var buttons: Array = []        # [id, Rect2] of this frame
var side: float = 0.0
var beat: float = 0.0
var clock: float = 0.0         # seconds, for the menus

# over the fight
var pops: Array = []
var bigs: Array = []
var says: Array = []
var banner_: Dictionary = {}
var title_: Array = []
var cards_at: float = 0.0
var picked_at: float = -1.0
var landed_at: float = -10.0   # clock: the power-up just taken lands among the others
var hp_shock: float = 0.0
var hp_seen: float = 1.0
var bars: float = 0.0
var star_t: Dictionary = {}
var medal_at: float = -100.0   # the beat a LIGHTS OUT medal was won

var sheet: Texture2D = preload("res://Art/Popo-AnimationSheet.png")
var mouse: Texture2D = preload("res://Art/Generated/grunt.png")


func _ready() -> void:
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.9
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func clear() -> void:
	pops.clear()
	bigs.clear()
	says.clear()
	banner_ = {}
	title_ = []
	bars = 0.0
	hp_seen = 1.0
	star_t = {}
	medal_at = -100.0
	landed_at = -10.0


func pop(t: String, p: Vector2, color: Color, size: int, life: float) -> void:
	pops.append({"t": t, "p": p.clamp(Vector2(110, 90), Vector2(1170, 540)), "color": color, "size": size, "life": life, "max": life})


# What went wrong with a tap, just over the bar: only the newest one, they would pile up.
# stays: a hit doesn't clear it.
func hint(t: String, color: Color, size: int, life: float, stays: bool = false) -> void:
	unhint()
	pop(t, Vector2(640, 540), color, size, life)
	pops[-1].stays = stays


func unhint(all: bool = true) -> void:
	pops = pops.filter(func(p): return not p.has("stays") or (p.stays and not all))


func big(t: String, b: float, length: float, color: Color, sub: String = "", lower: float = 0.0) -> void:
	bigs.append({"t": t, "b": b, "len": length, "color": color, "sub": sub, "lower": lower})


func big_y(g: Dictionary, f) -> float:
	return g.lower + (168 if f.lesson.is_empty() else 245)


# A headline that starts while somebody is speaking there goes under the bubble. Decided once: no jumps.
func _make_room() -> void:
	for g in bigs:
		if beat < g.b or g.has("placed"):
			continue
		g.placed = true
		var w = minf(bold.get_string_size(g.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 74).x, 1180.0) + 32.0   # with its outline
		if g.lower == 0.0 and says.any(func(s): return beat >= s.b and bubble_at(s).end.x > 640.0 - w / 2.0 and bubble_at(s).position.x < 640.0 + w / 2.0):
			g.lower = UNDER_BUBBLE


func say(who: String, t: String, b: float, length: float) -> void:
	says = says.filter(func(s): return s.who != who)
	says.append({"who": who, "t": t, "b": b, "len": length})


func banner(name_: String, sub: String, b: float, length: float) -> void:
	banner_ = {"t": name_, "sub": sub, "b": b, "len": length}


func title(t: String, over_: String, b: float, length: float) -> void:
	title_ = [b, length, t, over_]


func star_pop(i: int) -> void:
	star_t[i] = beat


func hit(p: Vector2) -> String:
	for i in range(buttons.size() - 1, -1, -1):
		if buttons[i][1].grow(6.0).has_point(p):
			return buttons[i][0]
	return ""


func step(delta: float) -> void:
	clock += delta
	var f = game.battle
	if f and not game.paused:
		beat = game.song.beat()
		for p in pops:
			p.life -= delta
		pops = pops.filter(func(p): return p.life > 0.0)
		bigs = bigs.filter(func(g): return beat < g.b + g.len)
		says = says.filter(func(s): return beat < s.b + s.len)
		_make_room()
		hp_shock = move_toward(hp_shock, 0.0, delta * 4.0)
		hp_seen = lerpf(hp_seen, f.hp / f.hp_max, 1.0 - pow(0.01, delta))
		bars = lerpf(bars, f.bars_goal, 1.0 - pow(0.002, delta))
		if f.choosing and f.picked >= 0:
			landed_at = clock
	queue_redraw()


# ------------------------------------------------------------------ pieces

func words(t: String, center: Vector2, size: int, color: Color, outline: int = -1) -> void:
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var at = center + Vector2(-w.x / 2.0, size * 0.36)
	draw_string_outline(bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline if outline >= 0 else maxi(size / 5, 6), Color(0.09, 0.02, 0.15, color.a))
	draw_string(bold, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# `words`, but from the left.
func words_from(t: String, left: Vector2, size: int, color: Color, outline: int = -1) -> void:
	words(t, left + Vector2(bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0, 0), size, color, outline)


func plain(t: String, center: Vector2, size: int, color: Color) -> void:
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(bold, center + Vector2(-w.x / 2.0, size * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# Shrinks to fit `width`.
func fit(t: String, center: Vector2, size: int, width: float, color: Color, outline: int = -1) -> void:
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	words(t, center, size if w <= width else int(size * width / w), color, outline)


func panel(r: Rect2, color: Color, edge: Color, width: int = 3, radius: int = 18) -> void:
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.draw(get_canvas_item(), r)


func button(id: String, r: Rect2, t: String, color: Color, size: int = 27) -> void:
	buttons.append([id, r])
	var over_ = r.has_point(game.cursor) and not game.touch
	panel(r.grow(4.0 if over_ else 0.0), color, Color.WHITE if over_ else INK, 4, 22)
	var w = bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	plain(t, r.get_center(), size if w < r.size.x - 20.0 else int(size * (r.size.x - 20.0) / w), DARK)


func dim(alpha: float) -> void:
	draw_rect(Rect2(-side, 0, 1280 + side * 2.0, 720), Color(0.05, 0.01, 0.1, alpha))


func cat_face(p: Vector2, px: float) -> void:
	draw_texture_rect_region(sheet, Rect2(p - Vector2(32, 24) * px, Vector2(64, 48) * px), Rect2(0, 0, 64, 48))


func pic(t: Texture2D, p: Vector2, px: float, tint: Color = Color.WHITE) -> void:
	var z = t.get_size() * px
	draw_texture_rect(t, Rect2(p - z / 2.0, z), false, tint)


# Kept: a texture that is only loaded inside _draw() is gone before the frame is shown.
static var gallery: Dictionary = {}

static func art(name_: String) -> Texture2D:
	if not gallery.has(name_):
		gallery[name_] = load("res://Art/Generated/%s.png" % name_)
	return gallery[name_]


func star(p: Vector2, r: float, color: Color, turn_: float = 0.0) -> void:
	star_on(self, p, r, color, turn_)


func star_on(c: CanvasItem, p: Vector2, r: float, color: Color, turn_: float = 0.0) -> void:
	var pts = PackedVector2Array()
	for k in 10:
		pts.append(p + Vector2.from_angle(-PI / 2.0 + turn_ + k * PI / 5.0) * (r if k % 2 == 0 else r * 0.48))
	c.draw_colored_polygon(pts, color)


func stars(p: Vector2, count: int, r: float, gap: float) -> void:
	for i in 3:
		star(p + Vector2((i - 1) * gap, 0), r, GOLD if i < count else Color(1, 1, 1, 0.2))


# The LIGHTS OUT medal: a moon on a ribbon. Hollow while it can still be won.
func medal(p: Vector2, r: float, won: bool = true) -> void:
	var tone = GOLD if won else Color(0.6, 0.53, 0.72)
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([p + Vector2(s * 0.1, -0.7) * r, p + Vector2(s * 0.75, -0.4) * r, p + Vector2(s * 1.0, -1.75) * r, p + Vector2(s * 0.3, -1.75) * r]), LILAC if won else tone)
	draw_circle(p, r * 1.14, DARK)
	draw_circle(p, r, tone)
	draw_circle(p, r * 0.8, DARK if not won else Color(0.93, 0.66, 0.2))
	var moon = PackedVector2Array()   # a crescent: the outer edge, then the inner one back
	for k in 13:
		moon.append(p + Vector2(-0.02, 0.0) * r + Vector2.from_angle(PI * 0.35 + PI * 1.3 * k / 12.0) * r * 0.58)
	for k in range(1, 12):
		moon.append(p + Vector2(0.24, 0.0) * r + Vector2.from_angle(PI * 1.6 - PI * 1.2 * k / 12.0) * r * 0.5)
	draw_colored_polygon(moon, Color(1, 0.98, 0.85) if won else tone)


func padlock(p: Vector2, s: float) -> void:
	draw_arc(p + Vector2(0, -8) * s, 9.0 * s, PI, TAU, 16, Color(1, 1, 1, 0.8), 4.0 * s)
	draw_rect(Rect2(p + Vector2(-13, -8) * s, Vector2(26, 20) * s), Color(1, 1, 1, 0.8))


# ------------------------------------------------------------------ screens

func _draw() -> void:
	buttons.clear()
	match game.screen:
		"title": _title_screen()
		"map": _map()
		"story": _story()
		"settings": _settings()
		"hats": _hats()
		"results": _results()
		"ko": _ko()
		"jam_over": _jam_over()
		"ending": _ending()
		"battle": _battle()
	if game.screen == "battle" and game.paused:
		_pause()
	var window = DisplayServer.window_get_size()
	if window.y > window.x:
		var above = -game.position.y   # the empty space over the picture
		draw_rect(Rect2(0, above, 1280, -above), Color(0.05, 0.01, 0.1))
		draw_rect(Rect2(0, 720, 1280, -above), Color(0.05, 0.01, 0.1))
		words("TURN YOUR PHONE SIDEWAYS", Vector2(640, above / 2.0), 76, GOLD)


func _title_screen() -> void:
	dim(0.45)
	var bob = sin(clock * 3.0) * 6.0
	words("SHMITTENS!", Vector2(640, 92), 54, PINK)
	words("MUSICAL DUEL", Vector2(640, 178), 100, GOLD, 20)
	words("Dodge their rhythm. Then play it back.", Vector2(640, 262), 28, Color.WHITE)
	cat_face(Vector2(170, 400 + bob), 3.6)
	pic(art("boss_dj_squeak"), Vector2(1110, 390 - bob), 6.0)
	button("play", Rect2(440, 312, 400, 96), "PLAY" if DuelSave.data.taught else "START", MINT, 42)
	button("jam", Rect2(440, 424, 194, 72), "ENDLESS JAM", PINK, 24)
	button("daily", Rect2(646, 424, 194, 72), "DAILY JAM", PINK, 24)
	button("learn", Rect2(440, 510, 194, 62), "LEARN TO PLAY", Color(0.8, 0.72, 1.0), 21)
	button("settings", Rect2(646, 510, 194, 62), "SETTINGS", Color(0.8, 0.72, 1.0), 21)
	words("Best with sound: volume up, silent mode off.", Vector2(640, 606), 20, GOLD, 6)
	if DuelSave.data.jam > 0 or DuelSave.data.daily_run > 1:
		words("Best jam: %d" % DuelSave.data.jam + ("     Daily: %d days in a row" % DuelSave.data.daily_run if DuelSave.data.daily_run > 1 else ""), Vector2(640, 642), 22, Color(1, 1, 1, 0.85), 6)
	words("version %s" % game.VERSION, Vector2(640, 692), 15, Color(1, 1, 1, 0.5), 4)


func node_at(i: int) -> Vector2:
	return Vector2(150 + i * 140, 350 + (90.0 if i % 2 == 0 else -40.0))


func _map() -> void:
	dim(0.5)
	words("PICK A PLANET", Vector2(640, 48), 44, GOLD)
	button("title", Rect2(24, 20, 130, 56), "BACK", Color(0.8, 0.72, 1.0), 22)
	button("hats", Rect2(1126, 20, 130, 56), "HATS", PINK, 22)
	star(Vector2(1010, 46), 18.0, GOLD)
	words("%d / %d" % [DuelSave.total_stars(), 48 if DuelSave.data.ended else 24], Vector2(1070, 48), 24, Color.WHITE)
	var got = DuelSave.data.b_stars if game.side_b else DuelSave.data.stars
	var best = (DuelSave.data.b_best if game.side_b else DuelSave.data.best)[game.planet]
	if DuelSave.data.ended:
		button("side", Rect2(170, 20, 170, 56), "SIDE B" if game.side_b else "SIDE A", GOLD if game.side_b else MINT, 24)
	if DuelSave.data.flops.max() > 0:
		medal(Vector2(868, 50), 15.0, DuelSave.medals() > 0)
		words("%d / 8" % DuelSave.medals(), Vector2(924, 48), 24, Color.WHITE)
	for i in 7:
		var on = i < DuelSave.data.unlocked
		draw_dashed_line(node_at(i), node_at(i + 1), Color(GOLD if on else Color.WHITE, 0.8 if on else 0.25), 5.0, 14.0)
	for i in 8:
		var w = DuelWorlds.LIST[i]
		var p = node_at(i)
		var open = i <= DuelSave.data.unlocked
		var chosen = i == game.planet
		var r = 58.0 if chosen else 48.0
		var tone: Color = Levels.LEVELS[i].get("planet_color", PINK)
		draw_circle(p, r + (6.0 if chosen else 3.0), GOLD if chosen else INK)
		draw_circle(p, r, tone.darkened(0.15) if open else Color(0.25, 0.2, 0.32))
		if open:
			var boss_art = art(w.boss.art)
			pic(boss_art, p + Vector2(0, sin(clock * 3.0 + i) * 3.0 if chosen else 0.0), r * 1.5 / maxf(boss_art.get_width(), boss_art.get_height()))
			stars(p + Vector2(0, r + 20.0), got[i], 11.0, 24.0)
			if DuelSave.data.flops[i] > 0:
				medal(p + Vector2(0.8, -0.62) * r, 17.0, DuelSave.data.flops[i] > 1)
			buttons.append(["planet%d" % i, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0)])
		else:
			padlock(p, 1.0)
	var w = DuelWorlds.LIST[game.planet]
	panel(Rect2(130, 548, 1020, 146), INK, GOLD, 4, 24)
	fit("%d. %s" % [game.planet + 1, w.name], Vector2(400, 586), 36, 480.0, GOLD)
	fit("%s   vs. %s" % ["NEW TUNES" if game.side_b else w.twist, w.boss.name], Vector2(400, 626), 23, 500.0, Color.WHITE, 6)
	if DuelSave.data.flops[game.planet] == 1 and "trip_" + w.boss.trip in DuelSave.data.told and (best == 0 or fmod(clock, 6.0) < 3.5):   # takes turns with the best score
		medal(Vector2(176, 668), 14.0, false)
		fit("Trip him TWICE in the dark: win a medal!", Vector2(420, 664), 23, 456.0, LILAC, 5)
	else:
		words("Best: %d" % best if best > 0 else "%d beats a minute" % int(w.bpm), Vector2(400, 664), 23, Color(1, 1, 1, 0.8), 5)
	button("level", Rect2(670, 584, 200, 74), ["CHILL", "NORMAL", "EXPERT"][DuelSave.data.level], [ICE, Color(0.8, 0.72, 1.0), PINK][DuelSave.data.level], 26)
	button("go", Rect2(890, 572, 236, 98), "PLAY!", MINT, 42)


func _story() -> void:
	dim(0.72)
	var w = DuelWorlds.LIST[game.planet]
	words(w.name, Vector2(640, 130), 62, GOLD)
	var lines = w.story.split("\n")
	for i in lines.size():
		var k = clampf((clock - game.screen_at) * 2.0 - i * 0.9, 0.0, 1.0)
		fit(lines[i], Vector2(640, 250 + i * 48), 29, 1180.0, Color(1, 1, 1, k))
	if game.planet == 0:
		pic(art("queen"), Vector2(640, 470 + sin(clock * 3.0) * 5.0), 4.5)
	else:
		pic(art(w.boss.art), Vector2(640, 470 + sin(clock * 3.0) * 5.0), 180.0 / art(w.boss.art).get_height())
	button("fight", Rect2(510, 600, 260, 80), "LET'S GO", MINT, 34)


func _settings() -> void:
	dim(0.62)
	words("SETTINGS", Vector2(640, 70), 50, GOLD)
	var d = DuelSave.data
	var soft = Color(0.8, 0.72, 1.0)
	words("Volume", Vector2(400, 175), 28, Color.WHITE)
	button("vol-", Rect2(560, 140, 90, 70), "-", soft, 40)
	words("%d%%" % int(round(d.volume * 100.0)), Vector2(740, 175), 30, GOLD)
	button("vol+", Rect2(830, 140, 90, 70), "+", soft, 40)
	words("Timing", Vector2(400, 275), 28, Color.WHITE)
	button("off-", Rect2(560, 240, 90, 70), "-", soft, 40)
	words("%d ms" % int(round(d.offset * 1000.0)), Vector2(740, 275), 30, GOLD)
	button("off+", Rect2(830, 240, 90, 70), "+", soft, 40)
	words("The game tunes this while you play. New headphones? Do the TAP TEST.", Vector2(640, 335), 22, Color(1, 1, 1, 0.85), 5)
	words("Difficulty", Vector2(400, 415), 28, Color.WHITE)
	for i in 3:
		button("level%d" % i, Rect2(540 + i * 150, 380, 140, 70), ["CHILL", "NORMAL", "EXPERT"][i], [ICE, GOLD, PINK][i] if d.level == i else Color(0.55, 0.48, 0.65), 22)
	words(["8 hearts, slower bullets, relaxed timing", "5 hearts", "3 hearts, faster bullets, sharp timing"][d.level], Vector2(760, 474), 23, Color(1, 1, 1, 0.85), 5)
	words("Screen shake", Vector2(400, 535), 28, Color.WHITE)
	button("test", Rect2(950, 240, 170, 70), "TAP TEST", MINT, 24)
	button("shake", Rect2(560, 500, 140, 70), "ON" if d.shake else "OFF", GOLD if d.shake else Color(0.55, 0.48, 0.65), 24)
	button("back", Rect2(510, 610, 260, 76), "DONE", MINT, 32)


func _hats() -> void:
	dim(0.62)
	words("HATS", Vector2(640, 62), 50, GOLD)
	star(Vector2(565, 118), 14.0, GOLD)
	words("%d stars" % DuelSave.total_stars(), Vector2(645, 120), 24, Color.WHITE)
	for i in DuelWorlds.HATS.size():
		var h = DuelWorlds.HATS[i]
		var r = Rect2(100 + (i % 4) * 278, 165 + (i / 4) * 215, 246, 196)
		var open = DuelSave.total_stars() >= h.stars
		var on = DuelSave.data.hat == h.id
		panel(r, Color(0.3, 0.13, 0.36) if open else Color(0.16, 0.1, 0.2), GOLD if on else (PINK if open else Color(1, 1, 1, 0.25)), 6 if on else 3, 22)
		var c = r.get_center()
		cat_face(c + Vector2(0, 0), 2.3)
		if h.id != "" and open:
			pic(art(h.id), c + Vector2(18, -38), 2.3)
		if open:
			words(h.name, c + Vector2(0, 74), 21, Color.WHITE)
			buttons.append(["hat%d" % i, r])
		else:
			draw_rect(r.grow(-6.0), Color(0.1, 0.05, 0.15, 0.6))
			padlock(c + Vector2(0, -14), 1.4)
			words("%d stars" % h.stars, c + Vector2(0, 74), 21, GOLD)
	button("map", Rect2(510, 612, 260, 76), "DONE", MINT, 32)


func _pause() -> void:
	buttons.clear()
	if game.resuming > 0.0:
		words(str(int(ceil(game.resuming / 0.6))), Vector2(640, 330), 150, MINT, 22)
		return
	dim(0.72)
	var powers = game.battle.powers
	var x = 460.0 if powers.is_empty() else PAUSE_RIGHT
	words("PAUSED", Vector2(640, 190 if powers.is_empty() else 98), 70, GOLD)
	button("resume", Rect2(x, 280, 360, 92), "KEEP PLAYING", MINT, 36)
	button("restart", Rect2(x, 390, 360, 76), "START AGAIN", Color(0.8, 0.72, 1.0), 28)
	button("quit", Rect2(x, 484, 360, 76), "LEAVE", PINK, 28)
	if powers.is_empty():
		return
	var box = powers_box(powers.size())   # what the little icons under the hearts do
	panel(box, Color(0.17, 0.08, 0.22, 0.96), PINK, 4, 24)
	words("YOUR POWER-UP" if powers.size() == 1 else "YOUR POWER-UPS", Vector2(box.get_center().x, box.position.y + 40), 32, Color.WHITE)
	for i in powers.size():
		var p = DuelWorlds.power(powers[i])
		var y = box.position.y + 74 + (i + 0.5) * POWER_ROW
		var t = art(p.icon)
		pic(t, Vector2(box.position.x + 66, y), 68.0 / maxf(t.get_width(), t.get_height()))
		words_from(p.name, Vector2(box.position.x + 122, y - 20), 30, GOLD)
		words_from(power_line(p), Vector2(box.position.x + 122, y + 20), POWER_SIZE, Color.WHITE, 6)


static func powers_box(of: int) -> Rect2:
	var high = 74 + of * POWER_ROW + 14.0
	return Rect2(74, 420.0 - high / 2.0, 710, high)


static func power_line(p: Dictionary) -> String:
	return p.get("have", p.text.replace("\n", " "))


func _ko() -> void:
	dim(0.72)
	var r = game.result
	words("KNOCKED OUT!", Vector2(640, 150), 78, PINK, 18)
	fit(("+1 heart for the next try.  " if r.kos < 3 else "") + ("Tap ONCE for each note: too many taps, and the cat is out of breath!" if r.stats.get("winded", 0) > 2 else "Bullets take hearts: keep the pink dot in the gaps!" if r.planet <= 3 else DuelWorlds.LIST[r.planet].about), Vector2(640, 240), 30, 1160.0, Color.WHITE)
	cat_face(Vector2(640, 350), 3.4)
	button("retry", Rect2(420, 450, 440, 96), "BACK TO THE BOSS" if r.at_boss else "TRY AGAIN", MINT, 36)
	button("map", Rect2(420, 562, 212, 70), "MAP", Color(0.8, 0.72, 1.0), 26)
	if DuelSave.data.level > 0:
		button("easier", Rect2(648, 562, 212, 70), "EASIER", ICE, 26)


func _results() -> void:
	dim(0.72)
	var r = game.result
	var k = clock - game.screen_at
	fit(DuelWorlds.LIST[r.planet].name + (" - SIDE B DONE!" if r.side_b else " IS FREE!"), Vector2(640, 86), 54, 1200.0, GOLD, 16)
	for i in 3:
		var t = clampf((k - 0.4 - i * 0.45) * 4.0, 0.0, 1.0)
		var p = Vector2(640 + (i - 1) * 150, 210 - (18 if i == 1 else 0))
		star(p, 58.0, Color(1, 1, 1, 0.16))
		if i < r.stars and t > 0.0:
			star(p, 58.0 * (1.0 + 0.8 * pow(1.0 - t, 2.0)), GOLD, (1.0 - t) * 2.0)
	# both halves of the duel, gold when it is good enough for the third star
	var dodged = DuelBattle.dodged_enough(r.stats)
	var halves = [["Dodged %d of %d tunes" % [r.stats.get("dodged", 0), r.stats.get("tunes", 0)], dodged], ["Played %d%% of the notes" % int(r.accuracy * 100.0), r.accuracy >= 0.9]]
	for i in 2:
		var at = Vector2([425, 865][i], 318)
		words(halves[i][0], at, 32, GOLD if halves[i][1] else Color.WHITE)
		star(at - Vector2(bold.get_string_size(halves[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x / 2.0 + 26.0, 0), 15.0, GOLD if halves[i][1] else Color(1, 1, 1, 0.25))
	var extra = r.stats.get("extra", 0)
	var giants = r.stats.get("giants", 0)
	fit("%d perfect turns   -   " % r.stats.perfect_turns + ("%d GIANT hits   -   " % giants if giants > 1 else "1 GIANT hit   -   " if giants == 1 else "") + "best streak %d notes" % r.stats.best_combo + ("   -   %d from memory" % r.stats.memory if r.stats.get("memory", 0) > 0 else "")
		+ ("   -   %d extra taps count as misses" % extra if extra > 1 else ""), Vector2(640, 364), 26, 1200.0, Color(1, 1, 1, 0.9))
	words("SCORE  %d" % int(r.score * clampf(k * 0.8, 0.0, 1.0)), Vector2(640, 420), 42, MINT)
	if game.better:
		words("NEW BEST!", Vector2(960, 420), 28, PINK)
	var rematch = r.stats.get("medal", 0) == 0 and r.stats.get("lit", 0) > 0 and DuelSave.data.flops[r.planet] == 1
	if r.stats.get("medal", 0) > 0 and k > 1.8:   # after the stars
		medal(Vector2(1045, 184), 38.0 * (1.0 + 0.25 * pow(1.0 - minf((k - 1.8) * 4.0, 1.0), 2.0)))
		words("LIGHTS OUT MEDAL!", Vector2(1045, 250), 27, GOLD)
	elif rematch:
		medal(Vector2(1045, 176), 30.0, false)
		words("NEXT TIME: LIGHTS OUT!", Vector2(1045, 232), 25, LILAC)
		words("Trip him twice, win a medal", Vector2(1045, 264), 24, Color.WHITE, 6)
	if r.encore:
		words("ENCORE!  +1000", Vector2(320, 420), 26, GOLD)
	var tip = ""
	if r.stars < 3 and r.accuracy < 0.9 and r.stats.get("winded", 0) > 2:
		tip = "More stars: tap ONCE for each note" + (". Too many taps, and the cat is out of breath" if dodged else ", and dodge half of the tunes without a hit")
	elif r.stars < 2:
		tip = "2 stars: play back 75% of the notes"
	elif r.stars < 3:
		var todo = []   # only what is still missing
		if not dodged:
			todo.append("dodge half of the tunes without a hit")
		if r.accuracy < 0.9:
			todo.append("play 90% of the notes")
		if r.kos > 0:
			todo.append("no knock-out" if not todo.is_empty() else "win without a knock-out")
		tip = "3 stars: " + ", ".join(todo)
	elif game.new_hat != "":
		tip = "New hat: %s!" % game.new_hat
	fit(tip, Vector2(640, 474), 27, 1200.0, GOLD, 6)
	button("next", Rect2(660, 540, 300, 96), "NEXT", MINT, 40)
	button("retry_all", Rect2(320, 540, 300, 96), "PLAY AGAIN", Color(0.8, 0.72, 1.0), 30)
	if rematch:
		medal(Vector2(334, 552), 22.0, false)


func _jam_over() -> void:
	dim(0.72)
	var r = game.result
	words("WHAT A JAM!", Vector2(640, 130), 74, GOLD, 18)
	words("%d groups of mice" % r.wave, Vector2(640, 230), 34, Color.WHITE)
	words("SCORE  %d" % r.score, Vector2(640, 300), 50, MINT)
	words("NEW BEST!" if game.better else "Best: %d" % (DuelSave.data.daily if game.daily else DuelSave.data.jam), Vector2(640, 366), 30, PINK if game.better else Color(1, 1, 1, 0.85))
	if game.daily:
		var n = DuelSave.data.daily_run
		words("Everybody gets the same tunes today." if n < 2 else "%d DAYS IN A ROW!" % n, Vector2(640, 412), 24, Color(1, 1, 1, 0.9) if n < 2 else GOLD, 6)
		words("Come back tomorrow for day %d." % (n + 1), Vector2(640, 446), 24, Color(1, 1, 1, 0.9), 6)
	button("jam_again", Rect2(660, 480, 300, 96), "AGAIN!", MINT, 40)
	button("title", Rect2(320, 480, 300, 96), "MENU", Color(0.8, 0.72, 1.0), 32)


func _ending() -> void:
	dim(0.6)
	words("ENCORE!", Vector2(640, 110), 96, GOLD, 20)
	var lines = DuelWorlds.ENDING.split("\n")
	for i in lines.size():
		fit(lines[i], Vector2(640, 216 + i * 44), 27, 1160.0, Color(1, 1, 1, clampf((clock - game.screen_at) * 1.5 - i, 0.0, 1.0)))
	var hop = absf(sin(clock * 4.0)) * 16.0
	cat_face(Vector2(500, 440 - hop), 3.6)
	pic(art("queen"), Vector2(650, 440 - absf(sin(clock * 4.0 + 1.0)) * 16.0), 4.5)
	pic(art("boss_sho"), Vector2(820, 440 - absf(sin(clock * 4.0 + 2.0)) * 16.0), 4.0)
	words("Stars: %d.  SIDE B is now open on the map: new, harder tunes on every planet!" % DuelSave.total_stars(), Vector2(640, 560), 24, MINT, 6)
	button("map", Rect2(510, 610, 260, 80), "TAKE A BOW", MINT, 32)


# ------------------------------------------------------------------ the fight

func _battle() -> void:
	var f = game.battle
	if f == null:
		return
	if f.flash.a > 0.0:
		draw_rect(Rect2(-side, 0, 1280 + side * 2.0, 720), f.flash)
	var show_play = bars < 0.5 and not f.choosing and not f.over
	if show_play:
		if f.lesson.is_empty():
			_hud(f)
		else:
			_lesson(f)
		if f.turn != "" or f.showing:
			_track(f)
	if bars > 0.01:
		draw_rect(Rect2(-side, 0, 1280 + side * 2.0, 84 * bars), Color.BLACK)
		draw_rect(Rect2(-side, 720 - 84 * bars, 1280 + side * 2.0, 84 * bars + 2.0), Color.BLACK)
	if f.tracing:
		_trace(f)
	if f.soloing or (f.mech and beat < f.solo_start + 11.9):
		words("TAP when the ring closes!", Vector2(640, 676), 38, GOLD)
	if f.choosing:
		_cards(f)
	for p in pops:
		var k = 1.0 - p.life / p.max
		words(p.t, p.p + Vector2(0, -34.0 * k), int(p.size * (1.0 + 0.55 * pow(1.0 - minf(k * 5.0, 1.0), 2.0))), Color(p.color, minf(p.life / p.max * 2.5, 1.0)))
	for g in bigs:
		if beat >= g.b:
			var k = (beat - g.b) / g.len
			var grow = 1.0 + 0.9 * pow(1.0 - minf((beat - g.b) * 4.0, 1.0), 2.0)
			var small = minf(1.0, 1180.0 / bold.get_string_size(g.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 74).x)
			var a = clampf((1.0 - k) * maxf(6.0, g.len / 0.75), 0.0, 1.0)   # gone in 3/4 of a beat at most
			var y = big_y(g, f)
			words(g.t, Vector2(640, y), int(74 * grow * small), Color(g.color, a), 16)
			if g.sub != "":
				fit(g.sub, Vector2(640, y + 66), 30, 1160.0, Color(1, 1, 1, a), 10)
	if beat < medal_at + 3.0:   # gone before his next tune
		var grow = 1.0 + 0.8 * pow(1.0 - minf((beat - medal_at) * 3.0, 1.0), 2.0)
		medal(Vector2(640, 385), 48.0 * grow * minf((medal_at + 3.0 - beat) * 4.0, 1.0))
	if not banner_.is_empty() and beat >= banner_.b and beat < banner_.b + banner_.len:
		_banner()
	for s in says:
		if beat >= s.b:
			_bubble(f, s)
	if not title_.is_empty() and beat < title_[0] + title_[1]:
		var a = clampf((title_[0] + title_[1] - beat) * 2.0, 0.0, 1.0)
		var pulse = pow(1.0 - (beat - floorf(beat)), 3.0)
		words(title_[3], Vector2(640, 205), 40, Color(PINK, a))
		fit(title_[2], Vector2(640, 296), int(96 + 8 * pulse), 1150.0, Color(GOLD, a), 20)
	if f.over or f.choosing:
		return
	if f.lesson.is_empty():
		buttons.append(["pause", Rect2(1204, 10, 66, 62)])
		panel(Rect2(1212, 16, 50, 50), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.5), 2, 14)
		for k in 2:
			draw_rect(Rect2(1227 + k * 13, 29, 7, 24), Color(1, 1, 1, 0.9))


# Where heart `i` of `of` is, and how big. One row up to 9, then two: 14 (CHILL, NINE LIVES, 3 knock-outs)
# used to run under the boss's bar, and the first hits seemed to cost nothing.
static func heart_at(i: int, of: int) -> Array:
	if of <= ROW:
		return [Vector2(44 + i * 38, 42), 1.0]
	var row = ceili(of / 2.0)
	return [Vector2(42 + (i % row) * 35, 22 + (i / row) * 29), 0.85]


# The power-ups you have: right of the POWER SOLO bar, over the backup singers. The jam has no such bar.
static func power_at(i: int, kind: String) -> Vector2:
	return Vector2(302 + i * 44, 86) if kind == "planet" else Vector2(46 + i * 44, 94)


func _hud(f) -> void:
	for i in f.hearts_max:
		var place = heart_at(i, f.hearts_max)
		var p: Vector2 = place[0]
		var s: float = place[1]
		var col = Color(1, 0.38, 0.5) if i < f.hearts else Color(0.33, 0.28, 0.42)   # solid: its three parts overlap
		if f.hearts == 1 and i == 0:
			p.y += sin(beat * TAU) * 3.0
		draw_circle(p + Vector2(-7, -4) * s, 9 * s, col)
		draw_circle(p + Vector2(7, -4) * s, 9 * s, col)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-15.5, -1) * s, p + Vector2(15.5, -1) * s, p + Vector2(0, 17) * s]), col)
	if f.kind == "planet":
		var full = f.meter >= f.METER_FULL
		var r = Rect2(26, 74, 250, 24)
		panel(r, INK, Color(0.75, 0.6, 1.0), 2, 12)
		var w = (r.size.x - 8) * f.meter / f.METER_FULL
		if w > 6:
			panel(Rect2(r.position + Vector2(4, 4), Vector2(w, 16)), GOLD if not full or int(beat * 4.0) % 2 else Color.WHITE, Color.TRANSPARENT, 0, 8)
		words("POWER SOLO READY!" if full else "POWER SOLO", Vector2(151, 86), 19, Color.WHITE, 6)
	for i in f.powers.size():
		var t = art(DuelWorlds.power(f.powers[i]).icon)
		var new_ = pow(1.0 - clampf((clock - landed_at) / 0.7, 0.0, 1.0), 2.0) if i == f.powers.size() - 1 else 0.0
		if new_ > 0.0:
			draw_circle(power_at(i, f.kind), 20.0 + 26.0 * (1.0 - new_), Color(GOLD, 0.6 * new_))
		pic(t, power_at(i, f.kind), POWER_ICON * (1.0 + 0.6 * new_) / maxf(t.get_width(), t.get_height()))
	words(str(f.score), Vector2(1100, 40), 28, Color.WHITE)
	if f.combo > 2:
		words("%d in a row" % f.combo, Vector2(1100, 74), 24, GOLD, 6)
	if f.kind == "jam":
		words("GROUP %d" % f.jam_wave, Vector2(640, 40), 28, GOLD)
	if f.in_boss:
		var b = BOSS_BAR
		panel(b.grow(3), INK, PINK, 3, 14)
		panel(Rect2(b.position, Vector2(maxf(b.size.x * hp_seen, 14), b.size.y)), Color(1, 0.9, 0.7), Color.TRANSPARENT, 0, 11)
		panel(Rect2(b.position, Vector2(maxf(b.size.x * f.hp / f.hp_max, 14), b.size.y)), PINK.lerp(Color.WHITE, hp_shock), Color.TRANSPARENT, 0, 11)
		words(f.world.boss.name, Vector2(640, 39), 20, Color.WHITE, 6)


func _track(f) -> void:
	var box = TRACK_AT if f.turn_len <= 4.0 else TRACK_AT.grow_individual(180, 0, 180, 0)
	var mine = f.turn != "theirs"   # also in the count-in: the notes to play are already up
	var blind = mine and f.mode == "blind"
	var back = mine and f.mode == "reverse"
	var memory = f.melt > 0.0 and f.mode == ""
	var tone = PINK if not mine else (ICE if blind else (GOLD if back else (LILAC if memory else MINT)))
	var tired = f.winded and f.turn == "mine"
	if tired:
		tone = Color(0.72, 0.74, 0.9)
	var pulse = pow(1.0 - (beat - floorf(beat)), 2.0)
	panel(box.grow(3.0 * pulse), INK, tone, 4, 26)
	var x0 = box.position.x + 62.0
	var span = box.size.x - 92.0
	var y = box.get_center().y
	var L = f.turn_len
	draw_line(Vector2(x0 - 24, y), Vector2(x0 + span, y), Color(1, 1, 1, 0.18), 4.0)
	for k in int(L):
		var x = x0 + span * k / L
		draw_line(Vector2(x, y - 30), Vector2(x, y + 30), Color(1, 1, 1, 0.55 if k == 4 else 0.3), 3.0)
	if memory:   # where the "and" is, now that nothing else says it
		for k in int(L):
			var x = x0 + span * (k + 0.5) / L
			draw_line(Vector2(x, y - 12), Vector2(x, y + 12), Color(LILAC, 0.45), 3.0)
	var t = beat - (f.mine_start if mine else f.turn_start)
	if f.showing:   # the bar before the count-in is his example
		t += 8.0
	if f.mode == "call":
		_call_track(f, mine, x0, span, y)
	for note in f.notes:
		if note.state == "":
			continue
		var p = Vector2(x0 + span * (note.m if mine else note.b) / L, y)
		var r = 16.0 if note.w == "ba" else 25.0
		var tail = Vector2(span * note.hold / L, 0)
		var stamp = 1.0 + 0.9 * pow(1.0 - clampf((beat - note.at) * 4.0, 0.0, 1.0), 2.0)
		var here = f.seen(note, t) if mine and note.state == "sung" else 1.0   # FROM MEMORY: it melts
		if here <= 0.0:
			continue
		if here < 1.0 and note.m <= f.melt and t < note.m:   # gone before the cat plays; later ones only fade, nothing else should move
			p.y += 22.0 * (1.0 - here)
			r *= 0.6 + 0.4 * here
		if note.fake:
			if blind and note.state == "sung":
				continue
			draw_circle(p, 19.0, Color(0.42, 0.38, 0.5, here))
			for s in [-1.0, 1.0]:
				draw_line(p + Vector2(-17, -17 * s), p + Vector2(17, 17 * s), Color(1, 0.3, 0.4, here), 7.0)
			continue
		match note.state:
			"called":   # the cat's own tune: a star while it is played, then what the boss still has to copy
				if mine:
					star(p, r * 1.35 * stamp, GOLD, 0.1)
				else:
					draw_arc(p, r, 0, TAU, 32, GOLD if f._trips(note) else PINK, 5.0)
			"gap":
				hole(p, r, GOLD)
			"trip":
				draw_circle(p, r * 1.7 * stamp, Color(GOLD, 0.3))
				if note.has("gap"):   # not a star: nobody tapped here
					hole(p, r * 1.3 * stamp, GOLD)
				else:
					star(p, r * 1.5 * stamp, GOLD, (beat - note.at) * 3.0)
			"sung":
				if blind:
					continue
				if memory and mine and t > note.m and here < 1.0:   # too late: grey, like a miss
					draw_arc(p, r, 0, TAU, 32, Color(0.6, 0.5, 0.65), 4.0)
				elif mine:
					var d = note.m - t
					if note.hold > 0.0:
						draw_line(p, p + tail, Color(1, 1, 1, 0.3 * here), r * 1.3)
						draw_circle(p + tail, r * 0.65, Color(1, 1, 1, 0.3 * here))
						if beat - f.mine_start < note.m:
							words("HOLD", p + tail / 2.0, 26, Color(1, 1, 1, here), 7)
					draw_circle(p, r, Color(0.24, 0.18, 0.3, here))
					if f.own_turn:
						star(p, r * 0.6, Color(GOLD, 0.25 if tired else 0.8), 0.1)
					draw_arc(p, r, 0, TAU, 32, Color(1, 1, 1, 0.3 if tired else here), 4.0)
					if d > -0.1 and d < 1.0 and not tired:
						draw_arc(p, r + 30.0 * maxf(d, 0.0), 0, TAU, 32, Color(tone, (1.0 - d) * here), 4.0)
				else:
					if note.hold > 0.0:
						var sung = clampf((beat - f.turn_start - note.b) / note.hold, 0.0, 1.0)
						draw_line(p, p + tail, Color(PINK, 0.25), r * 1.3)
						draw_line(p, p + tail * sung, PINK, r * 1.3)
					draw_circle(p, r * stamp, PINK)
					if f.own_turn:   # the cat wrote this one
						star(p, r * 0.75, GOLD, 0.1)
					else:
						draw_circle(p + Vector2(-r, -r) * 0.28, r * 0.28, Color(1, 1, 1, 0.6))
			"holding":
				var done = clampf((beat - f.mine_start - note.m) / note.hold, 0.0, 1.0)
				draw_line(p, p + tail, Color(1, 1, 1, 0.3), r * 1.3)
				draw_line(p, p + tail * done, GOLD, r * 1.3)
				draw_circle(p + tail, r * 0.65, Color(1, 1, 1, 0.5))
				star(p, r * 1.35 * stamp, GOLD, beat)
			"perfect", "good":
				var col = GOLD if note.state == "perfect" else MINT
				if note.hold > 0.0:
					draw_line(p, p + tail, Color(col, 0.7), r * 1.1)
				draw_circle(p, r * 1.5 * stamp, Color(col, 0.25))
				star(p, r * 1.35 * stamp, col, 0.1)
			"miss":
				draw_arc(p, r, 0, TAU, 32, Color(0.6, 0.5, 0.65), 4.0)
				words("MISS", p, 22, Color(1, 0.55, 0.65), 6)
	if blind:   # frost over the whole bar; hits still show
		panel(box.grow(-10.0), Color(0.75, 0.9, 1.0, 0.16), Color(ICE, 0.5), 2, 18)
		for k in 9:
			var p = Vector2(box.position.x + 40.0 + k * (box.size.x - 80.0) / 8.0, y + (18.0 if k % 2 == 0 else -18.0))
			for a in 3:
				var d = Vector2.from_angle(a * PI / 3.0 + 0.2 * k) * 9.0
				draw_line(p - d, p + d, Color(1, 1, 1, 0.35), 2.0)
	if back:
		for k in 5:
			var x = x0 + span * (0.9 - k * 0.2) - fmod(beat, 1.0) * 24.0
			draw_polyline(PackedVector2Array([Vector2(x + 9, y - 40), Vector2(x, y - 32), Vector2(x + 9, y - 24)]), Color(GOLD, 0.7), 4.0)
	var hx = x0 + span * clampf(t / L, -0.03, 1.0)
	if f.showing:
		mine = false   # his face
	draw_line(Vector2(hx, y - 42), Vector2(hx, y + 42), Color(tone, 0.9), 4.0)
	if mine:
		cat_face(Vector2(hx - 2, y - 52), 0.95)
	elif f.in_boss:
		var a = art(f.world.boss.art)
		pic(a, Vector2(hx, y - 60), 52.0 / a.get_height())
	else:
		pic(mouse, Vector2(hx, y - 56), 2.0)
	var text = "THEIR TURN - DODGE"
	if f.showing:
		text = "WATCH HIM TRIP"
	elif f.turn == "ready":
		text = "YOUR TURN - GET READY"
	elif mine:
		text = "YOUR TURN - PLAY IT BACK"
	if L < 4.0:
		text = {"theirs": "LISTEN!" if memory else "DODGE!", "ready": "READY?", "mine": "YOU!"}[f.turn]
	elif f.mode == "call" and not f.showing:
		text = {"theirs": "THE BOSS COPIES - DODGE", "ready": "YOU GO FIRST - GET READY", "mine": "TRIP HIM IN THE DARK!" if f.dark and f.level > 0 else DuelWorlds.TRIPS[f.world.boss.trip].short}[f.turn]
		if f.dark and f.hinted and f.turn == "ready":   # a last reminder, then it is up to you (not on CHILL)
			var way = DuelWorlds.TRIPS[f.world.boss.trip]
			text = way.get("dark", way.short).to_upper()
	elif f.own_turn:
		text = {"theirs": "YOUR OWN TUNE - DODGE", "ready": "YOUR OWN TUNE - GET READY", "mine": "YOUR OWN TUNE - PLAY IT!"}[f.turn]
	elif blind:
		text = "YOUR TURN - PLAY BY EAR"
	elif back:
		text = "YOUR TURN - BACK TO FRONT"
	elif memory:
		text = "LISTEN AND REMEMBER!" if not mine else ("GET READY - FROM MEMORY" if f.turn == "ready" else "YOUR TURN - FROM MEMORY")
	if tired:
		text = "PHEW!" if L < 4.0 else "OUT OF BREATH"
	var tw = 200.0 if L < 4.0 else 460.0
	panel(Rect2(640 - tw / 2.0, 680, tw, 38), tone, INK, 3, 16)
	plain(text, Vector2(640, 699), 25, DARK)


# CALL THE TUNE: the empty spots (white on the beat, small and gold between) and the notes left. The
# circles where the boss would trip light up; where he trips over an empty beat there is a hole instead: don't
# tap that one. Before that he shows one way to do it, and it stays as a ghost.
func _call_track(f, mine: bool, x0: float, span: float, y: float) -> void:
	if not mine:
		return
	var rule = f.world.boss.trip
	var demo = DuelWorlds.TRIPS[rule].demo if f.turn != "mine" and not f.dark else []
	var now = (beat - f.mine_start + 8.0) * 2.0   # his example, in half beats
	var glow = 0.55 + 0.3 * pow(1.0 - (beat - floorf(beat)), 2.0)
	if rule in ["loops", "mirror"]:   # two halves
		var mid = x0 + span * 3.5 / 8.0
		draw_line(Vector2(mid, y - 34), Vector2(mid, y + 34), Color(ICE, 0.9), 4.0)
	var gaps = DuelWorlds.gaps(rule)
	if gaps:   # the holes in his example, then the ones the cat has made; they stay when the notes are used up
		_gap_track(f, demo, now, x0, span, y)
		_notes_left(f)
		return
	for k in range(0, 8, DuelWorlds.TRIPS[rule].get("step", 1)):
		var p = Vector2(x0 + span * k / 8.0, y)
		if f.notes.any(func(x): return x.b == k * 0.5):
			continue
		var r = 25.0 if k % 2 == 0 else 16.0
		var lit = not f.dark and f.call_left > 0 and f.trap(k)
		if rule == "loops" and (beat - f.mine_start) * 2.0 < k - 3.5:   # not before that spot of the first half has gone by
			lit = false
		if not demo.is_empty():
			lit = k == demo[-1] and now >= k
		if lit:
			r += 4.0
			draw_circle(p, r, Color(MINT, glow))
		draw_arc(p, r, 0, TAU, 32, Color(1, 1, 1, 0.85) if k % 2 == 0 else Color(GOLD, 0.75), 4.0)
		if lit and not demo.is_empty():
			words("TRIP!", Vector2(p.x, 568), 26, MINT, 7)
		elif k in demo and now >= k:   # pink like all his notes, so it doesn't look like the cat's
			draw_circle(p, r * 0.72, Color(PINK, 0.85))
		if rule == "claps" and k % 2 == 0:
			words(str(k / 2 + 1), p, 26, Color.WHITE, 6)
	_notes_left(f)


# Tanky: circles on the beat only. In his example he falls into the holes; in the count-in they say what to do.
func _gap_track(f, demo: Array, now: float, x0: float, span: float, y: float) -> void:
	var rule = f.world.boss.trip
	var holes = DuelWorlds.stumbles(rule, demo)
	for k in range(0, 8, DuelWorlds.TRIPS[rule].step):
		var p = Vector2(x0 + span * k / 8.0, y)
		if f.notes.any(func(x): return x.b == k * 0.5):
			continue
		if f.showing and k in holes and now >= k:
			hole(p, 31.0, LILAC)
			words("OOF!", Vector2(p.x, 568), 26, LILAC, 7)
		elif not f.showing and (k in holes or (demo.is_empty() and not f.dark and f.trap(k))):
			hole(p, 37.0, LILAC)   # lilac, not mint: mint circles are the ones to tap
			words("SKIP", p, 26, LILAC, 7)
		else:
			draw_arc(p, 25.0, 0, TAU, 32, Color(1, 1, 1, 0.85), 4.0)
			if f.showing and k in demo and now >= k:
				draw_circle(p, 18.0, Color(PINK, 0.85))
			elif not f.showing and k in demo:
				words("TAP", p, 26, Color.WHITE, 7)


func _notes_left(f) -> void:
	if f.showing:
		return
	if f.turn == "mine" and not f.dark and DuelWorlds.gaps(f.world.boss.trip) and DuelWorlds.stumbles(f.world.boss.trip, f._eighths()).size() >= 2:
		words("GOT HIM! NOW WAIT!", Vector2(640, 538), 26, GOLD, 6)   # one more note would fill a hole
		return
	for i in f.call_most():
		star(Vector2(660 + i * 38, 536), 17.0, GOLD if i < f.call_left else Color(1, 1, 1, 0.2))
	words("NOTES LEFT" if f.call_left > 0 else "THAT'S ALL!", Vector2(555, 538), 26, Color.WHITE, 6)


# Nothing to stand on: black, with a broken rim.
func hole(p: Vector2, r: float, rim: Color) -> void:
	draw_circle(p, r, Color(0.02, 0.0, 0.04))
	for k in 6:
		draw_arc(p, r, TAU * k / 6.0, TAU * (k + 0.55) / 6.0, 8, rim, 5.0)


func _trace(f) -> void:
	var b = beat - f.solo_start - 3.0
	for i in 4:
		var p = f.stars[i]
		var d = i - b
		if i > 0:
			draw_dashed_line(f.stars[i - 1], p, Color(1, 1, 1, 0.35), 4.0, 16.0)
		if i in f.stars_hit:
			var k = clampf((beat - star_t.get(i, beat)) * 2.5, 0.0, 1.0)
			draw_circle(p, 40.0 + 70.0 * k, Color(GOLD, 0.5 * (1.0 - k)))
			star(p, 46.0, GOLD, beat)
		else:
			star(p, 36.0, Color(1, 1, 1, 0.55))
			words(str(i + 1), p, 24, Color.WHITE)
			if d < 1.2 and d > -0.2:
				draw_arc(p, 42.0 + 70.0 * maxf(d, 0.0), 0, TAU, 40, Color(MINT, minf(1.2 - d, 1.0)), 6.0)
	if f.trace.size() > 2:
		draw_polyline(f.trace, Color(GOLD, 0.35), 26.0)
		draw_polyline(f.trace, GOLD, 12.0)
		draw_polyline(f.trace, Color.WHITE, 5.0)
	draw_circle(game.cursor, 12.0, Color.WHITE)
	words("SLIDE from star to star, on the beat" if game.touch else "MOVE THE MOUSE from star to star, on the beat", Vector2(640, 676), 32, GOLD)


func card_rect(i: int, of: int) -> Rect2:
	return Rect2(640 - of * 165 + 15 + i * 330, 190, 300, 300)


func _cards(f) -> void:
	var fly = clampf((beat - picked_at - f.CARD_STAYS) / (f.CARD_GONE - f.CARD_STAYS), 0.0, 1.0) if f.picked >= 0 else 0.0   # the card fades, its picture flies to its place under the hearts
	var here = 1.0 - fly
	dim(0.62 * here)
	var open = beat >= f.cards_open   # dark until then: they jump on the beat, and are taken when fully lit
	var lit = clampf(0.5 + 0.5 * (beat - f.cards_open) / f.CARDS_LIT, 0.0, 1.0) if open else 0.0
	var jump = 12.0 * pow(1.0 - clampf((beat - f.cards_open) * 2.0, 0.0, 1.0), 2.0) if open else 0.0
	words("PICK A POWER-UP", Vector2(640, 118), 54, Color(0.62, 0.55, 0.68).lerp(GOLD, lit) * Color(1, 1, 1, here))
	for i in f.offer.size():
		var k = clampf((beat - cards_at - i * 0.5) * 2.0, 0.0, 1.0)
		if k <= 0.0:
			continue
		var r = card_rect(i, f.offer.size())
		if f.can_choose():
			buttons.append(["card%d" % i, r])
		r.position.y += 500.0 * pow(1.0 - k, 3.0) + sin(beat * PI + i) * 5.0
		var chosen = f.picked == i
		if f.picked >= 0 and not chosen:
			continue
		if chosen:
			r = r.grow(14.0 + 10.0 * pow(1.0 - clampf((beat - picked_at) * 2.0, 0.0, 1.0), 2.0))
		else:
			r = r.grow(jump)
		panel(r, Color(0.55, 0.25, 0.55, here) if chosen else Color(0.17, 0.08, 0.22).lerp(Color(0.36, 0.16, 0.43), lit), Color(GOLD, here) if chosen else Color(0.42, 0.33, 0.48).lerp(PINK, lit), 6, 24)
		var c = r.get_center()
		var p = f.offer[i]
		var ease_ = fly * fly * (3.0 - 2.0 * fly)
		var to = power_at(f.powers.size() - 1, f.kind)
		if p.id == "singers":
			for n in [0, 2, 1]:   # they fly as one: the kiwi is their icon
				var t = art(["companion_nori", "companion_kiwi", "companion_pip"][n])
				pic(t, Vector2(c.x + (n - 1) * 82, c.y - 62).lerp(to, ease_), lerpf(4.6, POWER_ICON * 1.6 / maxf(t.get_width(), t.get_height()), ease_), Color(1, 1, 1, 1.0 if n == 1 else here))
		else:
			var t = art(p.icon)
			pic(t, Vector2(c.x, c.y - 62).lerp(to, ease_), lerpf(92.0, POWER_ICON * 1.6, ease_) / maxf(t.get_width(), t.get_height()))
		words(p.name, Vector2(c.x, c.y + 30), 27, Color(1, 1, 1, here))
		var lines = p.text.split("\n")
		for l in lines.size():
			words(lines[l], Vector2(c.x, c.y + 74 + l * 34), POWER_SIZE, Color(1, 0.92, 0.98, here), 6)
	if f.can_choose():
		words("Tap one. Take your time!" if game.touch else "Click one. Take your time!", Vector2(640, 552), 30, Color.WHITE, 8)
		words("PAUSE shows again what it does.", Vector2(640, 596), 27, Color(1, 0.92, 0.98), 7)


func _banner() -> void:
	var k = minf((beat - banner_.b) * 3.0, 1.0)
	var out = clampf((banner_.b + banner_.len - beat) * 3.0, 0.0, 1.0)
	var x = lerpf(-700.0, 0.0, 1.0 - pow(1.0 - k, 3.0)) - (1.0 - out) * 1100.0
	draw_colored_polygon(PackedVector2Array([Vector2(x - side, 470), Vector2(x + 740, 470), Vector2(x + 690, 600), Vector2(x - side, 600)]), Color(0.85, 0.22, 0.58, 0.95))
	fit(banner_.t, Vector2(x + 340, 518), 72, 620.0, Color.WHITE, 14)
	fit(banner_.sub, Vector2(x + 340, 574), 26, 620.0, Color(1, 0.9, 0.6))


func bubble_at(s: Dictionary) -> Rect2:
	var w = bold.get_string_size(s.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 118.0
	return Rect2(60.0 if s.who == "cat" else 1220.0 - w, 92.0 if bars < 0.5 else 112.0, w, 62)


func _bubble(f, s: Dictionary) -> void:
	var is_cat = s.who == "cat"
	var k = clampf((beat - s.b) * 4.0, 0.0, 1.0)
	var r = bubble_at(s)
	r.position.y -= 16.0 * (1.0 - k)
	panel(r, Color(GOLD, k) if is_cat else Color(1, 0.74, 0.88, k), Color(DARK, k), 4, 20)
	if is_cat:
		cat_face(Vector2(r.position.x + 48, r.get_center().y), 1.25)
	else:
		var a = art(f.world.boss.art)
		pic(a, Vector2(r.position.x + 48, r.get_center().y), 64.0 / maxf(a.get_width(), a.get_height()))
	draw_string(bold, Vector2(r.position.x + 96, r.get_center().y + 9), s.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color(DARK, k))


func _lesson(f) -> void:
	var l = f.lesson
	panel(Rect2(180, 18, 860, 112), INK, GOLD, 4, 24)
	words("%d/4   %s" % [l.step, l.title], Vector2(610, 50), 34, GOLD)
	fit(l.text, Vector2(610, 97), 30, 830.0, Color.WHITE, 7)
	for i in l.of:
		var p = Vector2(610 + (i - (l.of - 1) / 2.0) * 44.0, 160)
		if i < l.done:
			star(p, 17.0, GOLD)
		else:
			draw_arc(p, 11.0, 0, TAU, 24, Color(1, 1, 1, 0.6), 3.0)
	button("skip", Rect2(1070, 20, 186, 60), "SKIP", Color(0.8, 0.72, 1.0), 22)
