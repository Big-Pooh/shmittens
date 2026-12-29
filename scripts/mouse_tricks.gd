extends RefCounted

class_name MouseTricks

# MICE THAT LEARN (backlog item 2, owner verdict v0.12: "the mice never get stronger"): from the second
# half of planet 5 on, some mice have been training. They wear a red HEADBAND and know a second trick:
#   - gunner: its 3 bullets come one by one, on the off-beats after 1, 2 and 3, each aimed at the cat
#     where she is then (instead of a fan on the downbeat): keep moving;
#   - dasher: its first charge is a feint, behind a dashed line; it then lines up again behind a solid
#     one and means it (a plain dasher beside it charges on the first beat, so the lines must differ).
# Same bullets per bar, bullet speed and health as before, and the same warnings: only when and where
# changes. Which mice: a wave group in Levels with "trained": "half" (every second mouse: the plain and
# the new attack take turns) or "all" (planet 8). Being data, it holds in ZOOMIES RUNs and Endless too.

const KINDS = ["gunner", "dasher"]
const ASSIST_OFF = 2   # beginner care: after two game overs (RELAXED: one) nobody wears a headband
const BAND = preload("res://Art/Generated/headband.png")
const BAND_B = preload("res://Art/Generated/headband_b.png")
const BAND_COLOR = Color(1, 0.6, 0.6)
const HINTS = {
	"gunner": "RED HEADBAND = TRAINED!  These gunners shoot one bullet at a time: keep moving",
	"dasher": "RED HEADBAND = TRAINED!  A DASHED line is a trick: dodge the SOLID one",
}


# Dresses the trained mice of a group that was just created (before they enter the tree).
static func train_group(group: Dictionary, enemies: Array) -> void:
	var share: String = group.get("trained", "")
	if share == "" or not KINDS.has(group.enemy) or Game.assist >= ASSIST_OFF:
		return
	for i in enemies.size():
		if share == "all" or i % 2 == 1:
			enemies[i].trained = true


# The first wave with each kind of trained mouse says what the headband means, once ever.
static func announce(enemies: Array, kind: String) -> void:
	if HINTS.has(kind) and enemies.any(func(e): return e.trained) and Game.first_time("trained_" + kind):
		Game.hint.emit(HINTS[kind])


static func make_band(mouse: Sprite2D) -> Sprite2D:
	var band = Sprite2D.new()
	band.name = "Headband"
	band.texture = BAND
	# both pictures are drawn from their left edge; a dasher's is 2 px wider than the band's
	band.position.x = (BAND.get_width() - mouse.texture.get_width()) / 2.0
	return band
