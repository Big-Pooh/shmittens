extends Boss

class_name BigCheese

# World 2, Cheddaria: THE BIG CHEESE, a giant cheese-wheel robot. Three cards:
#   0 "Wheel of Fortune" - a rolling CHEESE WHEEL on the downbeat + a bounce fan off the dunes.
#   1 "Cheese Grater"    - a wall with a moving gap + an accelerating galaxy.
#   2 "Fondue Flood"     - BEAT ARMOUR: cheese rain + split orbs + reversing sun spirals.
# THE CHEESE WHEEL is his signature (backlog H2: "a rolling cheese wheel that sheds wedges"). It is
# the downbeat ring of "Wheel of Fortune" with the same bullets (count, kind, speed and the ring's
# turn of 0.13 rad a bar): instead of spreading at once, the ring rolls out of the boss as a wheel
# cut into wedges (4; more on HARD/BULLET HELL, about 4 bullets each, so their denser rings stay
# dense where the cat is), rolling and turning a quarter turn a beat by the music clock, and on the
# clap of beat 4 it breaks: each wedge flies off as one slice, straight out from the middle of the
# wheel at the ring's speed. In the song's calm bars (intro, bridge) he fires the plain ring, and in
# the first A section only every other bar is a wheel (rhythm: the signature builds with the song).

const TEXTURE = preload("res://Art/Generated/boss_big_cheese.png")
const WHEEL_RADIUS = 52.0
const WEDGES = 4                         # at least; about one per 4 bullets on the denser rings
const WEDGE_FILL = 0.71                  # a wedge's bullets spread over this share of its arc (the rest is the cut)
const FIRST_A = Vector2i(4, 12)          # [first, end) loop bars of the first A section (EnemyShot.HOP_BEAT4_BARS)
# Once ever, when "Wheel of Fortune" starts (first-time player: the action first, no "clap", and
# say they are bullets: gold cheese wedges are pickups).
const WHEEL_HINT = "DODGE THE CHEESE WHEEL!  on beat 4 it breaks into slices of bullets - fly through the gaps"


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
				if not wheel_bar(bar):
					ring(16, 160.0, bar * 0.13 * mirror)   # intro, bridge, half the first A section: the plain ring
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


# The bars that roll a wheel (see above): not the calm bars; in the first A section the even ones.
static func wheel_bar(bar: int) -> bool:
	if PlanetTwists.calm_bar(bar):
		return false
	var loop_bar = bar % MusicPatterns.BARS
	return bar % 2 == 0 or loop_bar < FIRST_A.x or loop_bar >= FIRST_A.y


# Wedges for a wheel of `count` bullets: 4, or about one per 4 bullets on the denser rings.
static func wedges_for(count: int) -> int:
	return maxi(WEDGES, count / 4)


func _start_card(index: int):
	super(index)
	if index == 0 and not Game.tutorial_mode and Game.first_time("cheese_wheel"):
		Game.hint.emit(WHEEL_HINT)


# The cheese wheel (see above): ring(count, speed, offset)'s bullets, launched on the beat
# `launch_beat`. The wedges' middles point at offset + half a wedge + k wedges when it breaks; the
# centre rolls left without slipping (a quarter turn a beat), the same at every shot speed: only the
# slices fly at the ring's speed times the shot-speed factor.
func wheel(count: int, speed: float, offset: float, launch_beat: int) -> Array[EnemyShot]:
	var outer = _tag("wheel")
	count = ring_count(count)
	var wedges = wedges_for(count)
	var center = global_position + Vector2(-hit_radius * 0.5, 0.0)
	var roll = WHEEL_RADIUS * absf(EnemyShot.WHEEL_SPIN)
	var shots: Array[EnemyShot] = []
	for k in wedges:
		var first = k * count / wedges
		var m = (k + 1) * count / wedges - first
		if m <= 0:
			continue
		var middle = offset + PI / wedges + TAU * k / wedges
		var out = Vector2.from_angle(middle) * speed * Game.shot_speed_factor()
		var mates: Array = []
		for j in m:
			var a = middle + (j - (m - 1) / 2.0) * TAU / wedges * WEDGE_FILL / m
			var shot = fire_shot(Vector2.from_angle(a), speed)
			mates.append(shot)
			# every bullet knows its wedge's cut; the first one still flying draws it
			shot.ride_wheel(center, roll, WHEEL_RADIUS, a - EnemyShot.WHEEL_SPIN * EnemyShot.WHEEL_BEATS, launch_beat, out, (middle - a) - PI / wedges, mates)
			shots.append(shot)
	shot_tag = outer
	return shots


func on_lead_note(pitch: int, _length: int):
	staff_note(pitch, 200.0)
