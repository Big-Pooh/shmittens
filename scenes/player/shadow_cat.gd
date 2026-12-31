extends Node2D

class_name ShadowCat

# ECHO's shadow (backlog 14, scripts/cats.gd): an on-beat tap leaves it where the cat was. On the beat after
# the tap's own it fires the same shot again, toward where the player aims by then, and fades. (While a spell
# is drawn: toward where she aimed before it.)
# The gun level and the weapon are the tap's. Its shots are echoes (PlayerShot.echo_of).

const COLOR = Color(0.75, 0.5, 1.0)
const FADE = 0.25        # s, after it has fired
const RING_GAP = 75.0    # px
const WAIT_MAX = 2.0     # s: the music stopped or changed under it, so its beat never comes

var gun: Node2D          # the cat's gun (gun.gd) fires for it
var tap: int = 0         # the beat of the tap
var weapon: int = 0
var gun_level: int = 1
var damage: float = 1.0  # what the tap itself did, times the cat's echo share
var judgement: int = 0   # of the tap
var fired: bool = false
var time: float = 0.0
var sprite: Sprite2D
var cross: Node2D = Node2D.new()
var meets: Vector2 = Vector2.INF   # the mouse where a CROSSFIRE is waiting for a tap, INF: none


# at: the cat; her picture is copied as it is right now.
static func create(cat: Shmitten, beat: int, dmg: float, judged: int) -> ShadowCat:
	var shadow = ShadowCat.new()
	shadow.position = cat.global_position
	shadow.gun = cat.get_node("Gun")
	shadow.tap = beat
	shadow.weapon = Game.weapon
	shadow.gun_level = Game.gun_level
	shadow.damage = dmg
	shadow.judgement = judged
	shadow.sprite = Sprite2D.new()
	shadow.sprite.texture = cat.sprite.texture
	shadow.sprite.hframes = cat.sprite.hframes
	shadow.sprite.vframes = cat.sprite.vframes
	shadow.sprite.frame = cat.sprite.frame
	shadow.sprite.scale = cat.sprite.scale
	shadow.sprite.modulate = Color(COLOR, 0.5)
	shadow.add_child(shadow.sprite)
	return shadow


func _ready():
	z_index = -1   # behind the cat
	add_to_group("shadows")
	cross.z_as_relative = false
	cross.z_index = 39   # under a crossfire's own (CrossMark)
	cross.draw.connect(_draw_cross)
	add_child(cross)
	Conductor.beat.connect(_on_beat)
	Conductor.track_started.connect(_on_track)   # beats count from 0 again


func _on_track(_track: String):
	queue_free()


func _on_beat(n: int):
	if fired or n <= tap or not is_inside_tree() or is_queued_for_deletion():
		return
	if Game.is_game_over:
		queue_free()
		return
	fired = true
	time = 0.0
	meets = Vector2.INF
	sprite.modulate = Color(1.6, 1.3, 2.0, 0.9)
	queue_redraw()
	cross.queue_redraw()
	gun.shadow_volley(self, global_position + gun.position)
	Game.track("echo_shots")


func _process(delta: float):
	time += delta / maxf(Engine.time_scale, 0.01)   # (drawing slows the game down, not the music)
	if fired:
		sprite.modulate.a = 0.9 * (1.0 - time / FADE)
	if time >= (FADE if fired else WAIT_MAX):
		queue_free()
	elif not fired:
		meets = gun.crossing(self) if Conductor.playing and not Game.drawing else Vector2.INF
		queue_redraw()
		cross.queue_redraw()


# Where a tap would make a CROSSFIRE, a cross closes on that mouse until the beat: her gold way and the
# shadow's. Over the mice, faint while the last one goes off (CrossMark).
func _draw_cross():
	if meets == Vector2.INF:
		return
	var left: float = clampf(tap + 1 - Conductor.beat_position(), 0.0, 1.0)
	var at: Vector2 = meets - global_position
	var arms: Array = [[gun.global_position - global_position, UiTheme.GOLD], [gun.position, COLOR]]
	for arm in arms:
		var way: Vector2 = arm[0].direction_to(at) * lerpf(30.0, 60.0, left)
		cross.draw_line(at - way, at + way, Color(0, 0, 0, 0.6 - 0.4 * left), 7.0)
	for arm in arms:
		var way: Vector2 = arm[0].direction_to(at) * lerpf(30.0, 60.0, left)
		cross.draw_line(at - way, at + way, Color(arm[1], 0.95 - 0.55 * left), 3.0)


# A ring closes in on it, as on the cat (gold for a downbeat): it lands when the shadow fires. Not next to
# the cat's own, where two rings would blur the beat.
# When it can make a CROSSFIRE: the way it will shoot.
func _draw():
	if meets != Vector2.INF:
		var to: Vector2 = meets - global_position
		draw_dashed_line(gun.position + gun.position.direction_to(to) * 40.0, to, Color(COLOR, 0.55), 2.0, 12.0)
	if fired or not Conductor.playing or not Game.beat_ring or gun.player.global_position.distance_to(global_position) < RING_GAP:
		return
	var left: float = clampf(tap + 1 - Conductor.beat_position(), 0.0, 1.0)
	draw_arc(Vector2(4, 4), 26.0 + 22.0 * left, 0, TAU, 36, Color(UiTheme.GOLD if (tap + 1) % Conductor.BEATS_PER_BAR == 0 else COLOR, 0.65 * (1.0 - left)), 2.0)
