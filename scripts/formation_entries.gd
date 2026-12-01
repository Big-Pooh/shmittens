extends RefCounted

class_name FormationEntries

# Set-piece entries (backlog 0.C, Chicken-Invaders style): how a group flies in to its slots.
# A wave group opts in with "entry": <kind> (and "from": "bottom" for a swoop from below).
#   "swoop"  - streams in from above (or below), dives past its slot and hooks back into it
#   "spiral" - corkscrews in from the right, the loop shrinking as it arrives
#   "split"  - half the group comes from the top, half from the bottom; they converge mid-screen
#   "march"  - single file along the upper lane, each mouse peeling off to its slot
# Every path is a quadratic Bezier (plus a shrinking loop for the spiral) that starts off screen
# and stays right of x = 640 while on screen. The cat can still fly into the right half, so a
# mouse on its way in can ram a cat that sits there (as a straight entry can).
# Entering mice don't shoot or step (EnemyBase skips their beats); the whole group lands
# together on a beat (sync_group) and its first beat after landing is a warning flash, so a
# set-piece entry never ends in an unwarned shot.

const KINDS = ["swoop", "spiral", "split", "march"]
const SPEED = 520.0          # px/s along the slowest mouse's path (straight entries: 420)
const MIN_X = 660.0          # control points never go further left than this
const STREAM_GAP = 35.0      # swoop/split: each mouse starts a little further out -> a stream
const MARCH_GAP = 60.0       # march: spacing of the single file
const MARCH_LANE = -150.0    # march: lane offset from mid-screen (not the cat's default row)
const SPIRAL_RADIUS = 110.0
const SPIRAL_TURNS = 1.25
const OFF_TOP = -70.0
const OFF_BOTTOM = 790.0


# Sets enemy i of a group up for its entry: start, control point, duration.
static func setup(enemy: EnemyBase, kind: String, slot: Vector2, i: int, from_below := false) -> void:
	var mid_y: float = Game.SCREEN.get_center().y
	var start: Vector2
	var ctrl: Vector2
	match kind:
		"swoop":
			var side = 1.0 if from_below else -1.0   # -1: from the top
			var edge = OFF_BOTTOM if from_below else OFF_TOP
			start = Vector2(slot.x + 180.0 + (i % 4) * 30.0, edge + side * i * STREAM_GAP)
			ctrl = Vector2(max(slot.x - 220.0, MIN_X), slot.y - side * 100.0)
		"split":
			var below = i % 2 == 1
			var row = i / 2
			start = Vector2(slot.x + 140.0, OFF_BOTTOM + row * STREAM_GAP if below else OFF_TOP - row * STREAM_GAP)
			ctrl = Vector2(slot.x + 240.0, mid_y)
		"march":
			start = Vector2(Levels.SPAWN_X + 40.0 + i * MARCH_GAP, mid_y + MARCH_LANE)
			ctrl = Vector2(max(slot.x, MIN_X), mid_y + MARCH_LANE)
		"spiral":
			start = Vector2(Levels.SPAWN_X + 60.0 + (i % 4) * 40.0, slot.y)
			ctrl = start   # unused: the spiral is a lerp plus a shrinking loop
		_:
			push_warning("unknown entry '%s'" % kind)
			enemy.position = Vector2(Levels.SPAWN_X + (i % 4) * 40.0, slot.y)
			return
	enemy.entry_kind = kind
	enemy.entry_from = start
	enemy.entry_ctrl = ctrl
	enemy.entry_phase = i * PI * 0.5
	enemy.entry_t = 0.0
	enemy.entry_seconds = seconds(kind, start, ctrl, slot)
	enemy.position = start


# The whole group lands together, on a beat: every mouse takes the slowest one's time, rounded up
# to whole beats (waves spawn on a bar, so the landing falls on the beat grid). The streams still
# read as streams because the start points are staggered.
static func sync_group(enemies: Array) -> void:
	var longest = 0.0
	for e in enemies:
		if e.entry_kind != "":
			longest = max(longest, e.entry_seconds)
	if longest <= 0.0:
		return
	var spb: float = Conductor.seconds_per_beat
	var landing = ceil(longest / spb - 0.001) * spb if spb > 0.0 else longest
	for e in enemies:
		if e.entry_kind != "":
			e.entry_seconds = landing


# Rough path length / SPEED (chord average for the Bezier, plus the loops for the spiral).
static func seconds(kind: String, start: Vector2, ctrl: Vector2, slot: Vector2) -> float:
	var length: float
	if kind == "spiral":
		length = start.distance_to(slot) + SPIRAL_RADIUS * PI * SPIRAL_TURNS
	else:
		length = (start.distance_to(ctrl) + ctrl.distance_to(slot) + start.distance_to(slot)) * 0.5
	return max(length / SPEED, 0.4)


# Position along the entry at t in [0, 1] (t = 1 is exactly the slot).
static func point(kind: String, start: Vector2, ctrl: Vector2, slot: Vector2, t: float, phase := 0.0) -> Vector2:
	t = clampf(t, 0.0, 1.0)
	if kind == "spiral":
		var radius = SPIRAL_RADIUS * (1.0 - t)
		return start.lerp(slot, t) + Vector2.from_angle(phase + t * TAU * SPIRAL_TURNS) * radius
	var u = 1.0 - t
	return start * u * u + ctrl * 2.0 * u * t + slot * t * t


# One physics step of an entering enemy; returns true when it has arrived.
static func step(enemy: EnemyBase, delta: float) -> bool:
	enemy.entry_t = min(enemy.entry_t + delta / enemy.entry_seconds, 1.0)
	enemy.position = point(enemy.entry_kind, enemy.entry_from, enemy.entry_ctrl, enemy.slot_position, enemy.entry_t, enemy.entry_phase)
	return enemy.entry_t >= 1.0
