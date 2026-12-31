extends EnemyShot

class_name SnakeShot

# MICE THAT LEARN (backlog item 2, slice 3): a trained weaver's bullet weaves up and down like the mouse
# that fired it, instead of flying straight. Its middle flies like any other bullet (`velocity`: same
# speed, same twists); the swing comes on top, one full wave every SNAKE_BEATS beats, starting the way
# the mouse was moving. A red tail shows the way it came, so the bend can be read.
# The swing runs on game time, not on the song's clock: while a spell is drawn the cat slows down too, and
# a bullet that went on swinging at full speed would sweep over her (the reason weavers look too fast then).

const SNAKE_REACH = 48.0         # px to either side of its middle
const SNAKE_BEATS = 4.0          # as long as the weaver's own wave
const TAIL_SECONDS = 0.16
const TAIL_POINTS = 6
const TAIL = Color(1.0, 0.35, 0.4, 0.85)   # the headband's red

var side: float = 1.0            # +1: swings down first, -1: up
var swing_rate: float = PI       # rad a second


static func weave(at: Vector2, flight: Vector2, first_side: float) -> SnakeShot:
	var shot = SnakeShot.new()
	shot.position = at
	shot.velocity = flight
	shot.kind = Kind.RICE
	shot.side = first_side
	shot.swing_rate = TAU / (SNAKE_BEATS * maxf(Conductor.seconds_per_beat, 0.1))
	return shot


# How far beside its middle it is at this age.
func swing(at_age: float) -> float:
	return side * SNAKE_REACH * sin(maxf(at_age, 0.0) * swing_rate)


func ahead(seconds: float) -> Vector2:
	return super(seconds) + Vector2(0.0, swing(age + seconds) - swing(age))


func _physics_process(delta):
	var middle_y = position.y - swing(age)
	position.y = middle_y      # the bounce off the edges and the bounds are the middle's
	super(delta)
	position.y += swing(age)
	_face()
	queue_redraw()


# (Asked while the parent class moves its middle.)
func _check_graze():
	if grazed:
		return
	var middle = position
	position.y += swing(age)
	super()
	position = middle


# It points where it really flies.
func _face():
	rotation = (velocity + Vector2(0.0, side * SNAKE_REACH * swing_rate * cos(age * swing_rate))).angle()


func _draw():
	super()
	var points = PackedVector2Array()
	for i in TAIL_POINTS:
		var back = minf(TAIL_SECONDS * i / (TAIL_POINTS - 1.0), age)
		points.append((-velocity * back + Vector2(0.0, swing(age - back) - swing(age))).rotated(-rotation))
	if points[0].distance_to(points[-1]) > 2.0:
		draw_polyline(points, HIGH_CONTRAST_LINE if Game.high_contrast else TAIL, 3.0)
