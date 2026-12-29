extends RunSummary

class_name RushSummary

# The end card of a BOSS RUSH: the time, the best one, and every boss with the clock as it went down.
# Buttons and keys are RunSummary's.

const WIDTH = 146.0     # of one boss; eight fit on the screen
const PICTURE = 92.0


static func create(is_best: bool) -> RushSummary:
	var card = RushSummary.new()
	card.new_best = is_best
	return card


func _fill():
	var rush: BossRush = Game.run
	var down: int = rush.splits.size()
	add_child(TreatPick.line("BOSS RUSH CLEAR!" if rush.finished else "OUT OF LIVES!", 48, UiTheme.GOLD, 60))
	var where: String = "All %d bosses, with %d %s left" % [rush.size(), Game.lives, "life" if Game.lives == 1 else "lives"] if rush.finished else "%s got you: boss %d of %d" % [BossRush.NAMES[maxi(rush.stop, 0)], maxi(rush.stop, 0) + 1, rush.size()]
	add_child(TreatPick.line(where, 22, Color(0.9, 0.9, 1), 130))
	add_child(TreatPick.line("TIME  " + BossRush.time_text(rush.clock), 44, UiTheme.GOLD if rush.finished else Color(0.75, 0.75, 0.9), 172))
	var record: String = Game.rush_best_text(rush.score_key())
	var best: String = "best " + record if record != "-" else "No best time yet: beat all %d bosses to set one" % rush.size()
	if new_best:
		best = "NEW BEST TIME WITH HELP!" if Game.run_had_help() else "NEW BEST TIME!"
		if rush.gained > 0.0:
			best += "   %.1f s faster" % rush.gained
	add_child(TreatPick.line(best, 22, UiTheme.PINK_LIGHT, 234))
	for i in rush.size():
		_add_boss(i, 640.0 + (i - rush.size() / 2.0) * WIDTH, down)


func _add_boss(i: int, x: float, down: int):
	var rush: BossRush = Game.run
	var picture = TextureRect.new()
	picture.texture = BossRush.portrait(rush.planets[i])
	picture.position = Vector2(x + (WIDTH - PICTURE) / 2.0, 296)
	picture.size = Vector2(PICTURE, PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.modulate = Color.WHITE if i < down else Color(0.3, 0.28, 0.4)
	add_child(picture)
	var texts: Array = [[BossRush.NAMES[rush.planets[i]], 15, UiTheme.CREAM if i < down else Color(0.6, 0.58, 0.7), 396.0]]
	if i < down:
		texts.append([BossRush.time_text(rush.splits[i]), 24, UiTheme.GOLD, 420.0])
		texts.append(["this boss " + BossRush.time_text(rush.splits[i] - (rush.splits[i - 1] if i > 0 else 0.0)), 14, Color(0.8, 0.8, 0.92), 454.0])
	for t in texts:
		var label = TreatPick.line(t[0], t[1], t[2], t[3], WIDTH)
		label.position.x = x
		add_child(label)


func _again_text() -> String:
	return "AGAIN"


func _hint() -> String:
	return "The clock runs only while a boss is on screen"
