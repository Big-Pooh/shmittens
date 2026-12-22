extends Boss

class_name BigCheese

# World 2, Cheddaria: THE BIG CHEESE, a giant cheese-wheel robot. Three cards:
#   0 "Wheel of Fortune" - a rolling CHEESE WHEEL on the downbeat + a bounce fan off the dunes.
#   1 "Cheese Grater"    - a wall with a moving gap + an accelerating galaxy.
#   2 "Fondue Flood"     - BEAT ARMOUR: cheese rain + split orbs + reversing sun spirals.
# THE CHEESE WHEEL is his signature (backlog H2: "a rolling cheese wheel that sheds wedges"). It is
# the downbeat ring of "Wheel of Fortune" with the same bullets (count, kind, speed and the ring's
# turn of 0.13 rad a bar): instead of spreading at once, the ring rolls out of the boss as a wheel
# cut into 4 wedges, a quarter turn a beat by the music clock, and on the clap of beat 4 it breaks:
# each wedge flies off as one slice, straight out from the middle of the wheel at the ring's speed.
# In the song's calm bars (intro, bridge) he fires the plain ring (rhythm: no signature there).

const TEXTURE = preload("res://Art/Generated/boss_big_cheese.png")
const WHEEL_RADIUS = 52.0
const WEDGES = 4
const WEDGE_SPAN = 64.0 * PI / 180.0   # the bullets of one wedge spread over this arc (the rest is the cut)
# Once ever, with his first wheel (first-time player: say what to do, not "wedge").
const WHEEL_HINT = "THE CHEESE WHEEL BREAKS ON THE CLAP!  its 4 slices fly straight out from the middle - slip between them"
var _hint_shown := false


func _init():
	build(TEXTURE, 5.0, 80.0, 1200.0)
	health_scale = 0.55   # backlog 0.D4 (P5, NORMAL only)
	boss_name = "THE BIG CHEESE"
	cards = [
		{"name": "Wheel of Fortune", "share": 0.34, "seconds": 35.0, "armored": false, "weak": "shockwave"},
		{"name": "Cheese Grater", "share": 0.33, "seconds": 35.0, "armored": false, "weak": "laser"},
		{"name": "Fondue Flood", "share": 0.33, "seconds": 40.0, "armored": true, "weak": "lightning"},
	]


func on_beat(n: int):
	var beat = n % 4
	var bar = n / 4
	match card:
		0:
			if beat == 0:
				if PlanetTwists.calm_bar(bar):
					ring(16, 160.0, bar * 0.13 * mirror)   # intro and bridge: the plain ring
				else:
					wheel(16, 160.0, bar * 0.13 * mirror, n)
			if beat == 2 and bar % 2 == 1:
				bounce_fan(6, 180.0)
		1:
			if beat == 0:
				wall(330.0 + 200.0 * sin(bar * 0.8), 190.0, 170.0)
			if beat == 2:
				galaxy(4, 260.0, 21.0)
		_:
			if beat == 0 and bar % 2 == 0:
				curtain(10, 140.0, 260.0 + 160.0 * sin(bar), EnemyShot.Kind.ORB)
			if beat == 2:
				split_orbs(3, 120.0)
			if beat == 1 or beat == 3:
				sun(2, 150.0, 23.0, bar)
	if beat == 0 and bar % 2 == 0:
		drift_to(360.0 + 140.0 * sin(bar * 0.7), Conductor.seconds_per_beat * 8.0)
	if beat == 3:
		telegraph()


# The cheese wheel (see above): ring(count, speed, offset)'s bullets, launched on the beat
# `launch_beat`. The wedges' middles point at offset + 45° + k * 90° when it breaks; the wheel's
# centre rolls left without slipping (a quarter turn a beat), times the shot-speed factor.
func wheel(count: int, speed: float, offset: float, launch_beat: int) -> Array[EnemyShot]:
	var outer = _tag("wheel")
	count = ring_count(count)
	var factor = Game.shot_speed_factor()
	var center = global_position + Vector2(-hit_radius * 0.5, 0.0)
	var roll = Vector2.LEFT * WHEEL_RADIUS * absf(EnemyShot.WHEEL_SPIN) / maxf(Conductor.seconds_per_beat, 0.01) * factor
	var members: Array = []
	for k in WEDGES:
		members.append([])
	for i in count:
		members[i * WEDGES / count].append(i)
	var shots: Array[EnemyShot] = []
	for k in WEDGES:
		var m: int = members[k].size()
		if m == 0:
			continue
		var middle = offset + PI / WEDGES + TAU * k / WEDGES
		var out = Vector2.from_angle(middle) * speed * factor
		for j in m:
			var a = middle + (j - (m - 1) / 2.0) * WEDGE_SPAN / m
			var shot = fire_shot(Vector2.from_angle(a), speed)
			# the first bullet of each wedge draws the cut before it
			var cut = (middle - a) - PI / WEDGES if j == 0 else NAN
			shot.ride_wheel(center, roll, WHEEL_RADIUS, a - EnemyShot.WHEEL_SPIN * EnemyShot.WHEEL_BEATS, launch_beat, out, cut)
			shots.append(shot)
	shot_tag = outer
	if not _hint_shown:
		_hint_shown = true
		if not Game.tutorial_mode and Game.first_time("cheese_wheel"):
			Game.hint.emit(WHEEL_HINT)
	return shots


func on_lead_note(pitch: int, _length: int):
	staff_note(pitch, 200.0)
