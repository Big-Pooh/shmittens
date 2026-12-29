extends RefCounted

class_name MouseTricks

# MICE THAT LEARN (backlog item 2, owner verdict v0.12: "the mice never get stronger"): from the second
# half of planet 5 on, some mice have been training. They wear a red HEADBAND and know a second trick:
#   - gunner: its 3 bullets come one by one, on the off-beats after 1, 2 and 3, each aimed at the cat
#     where she is then (instead of a fan on the downbeat): keep moving;
#   - dasher: its first charge is a feint, behind dashed lines; it then lines up again behind a solid
#     one and means it (a plain dasher beside it charges on the first beat, so the lines must differ).
# Same bullets per bar, bullet speed and health as before, and the same warnings: only when and where
# changes. Which mice: a wave group in Levels with "trained": "half" (every second mouse: the plain and
# the new attack take turns, which is harder than either alone) or "all". Being data, it holds in ZOOMIES RUNs and Endless too.

const ASSIST_OFF = 2   # beginner care: after two game overs (RELAXED: one) nobody wears a headband
const BAND = preload("res://Art/Generated/headband.png")
const BAND_B = preload("res://Art/Generated/headband_b.png")
const BAND_COLOR = Color(1, 0.6, 0.6)
const HINTS = {   # the kinds that have a second trick, and what the first one says
	"gunner": "RED HEADBAND:  shoots one by one, right at you. Keep moving!",
	"dasher": "RED HEADBAND:  DASHED lines are a bluff. Dodge the SOLID line!",
}


# Dresses the trained mice of a group that was just created (before they enter the tree).
static func train_group(group: Dictionary, enemies: Array) -> void:
	var share: String = group.get("trained", "")
	if share == "" or not HINTS.has(group.enemy) or Game.assist >= ASSIST_OFF:
		return
	for i in enemies.size():
		if share == "all" or i % 2 == 1:
			enemies[i].trained = true


# The first trained mouse of each kind says what the headband means, once ever: as it comes in (after a
# set-piece entry: as it lands), so that the text is up before its first attack and still there during it.
static func announce(kind: String) -> void:
	if HINTS.has(kind) and Game.first_time("trained_" + kind):
		Game.hint.emit(HINTS[kind])


static func make_band(mouse: Sprite2D) -> Sprite2D:
	var band = Sprite2D.new()
	band.name = "Headband"
	band.texture = BAND
	# both pictures are drawn from their left edge; a dasher's is 2 px wider than the band's
	band.position.x = (BAND.get_width() - mouse.texture.get_width()) / 2.0
	return band
