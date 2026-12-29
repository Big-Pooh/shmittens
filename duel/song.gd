class_name DuelSong
extends Node

# The music and the clock of Musical Duel. A song is a loop of 32 beats in seven stems that play
# together (duel/tools/gen_music.py); mix() fades them in and out with the fight. Everything on
# screen and every judgement reads beat(), which follows what the player HEARS: the music's own
# position, minus the output delay, minus the player's own delay from the tap lesson.

const STEMS: Array[String] = ["drums_a", "bass_a", "lead_a", "drums_b", "bass_b", "lead_b", "drop"]
const OFF_DB: float = -60.0
const WEB_LATENCY: float = 0.08   # browsers that don't tell
const NOTES: String = "res://prototypes/duel/audio/"

var bpm: float = 100.0
var spb: float = 0.6
var loop: float = 19.2
var key: int = 0
var planet: int = -1
var time: float = 0.0
var offset: float = 0.0           # the player's own delay (s), from the tap lesson or the settings
var offset_goal: float = 0.0      # retune() slides there, too slowly to notice
var running: bool = false
var simulated: bool = false       # tests, bots and movies: the clock is the game's, not the speakers'

var _web: bool = OS.has_feature("web")
var _player: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _goal: Array[float] = []
var _level: Array[float] = []
var _voices: Array[AudioStreamPlayer] = []
var _sounds: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	simulated = OS.has_feature("movie") or AudioServer.get_driver_name() == "Dummy"
	_player = AudioStreamPlayer.new()
	_player.volume_db = -3.0
	add_child(_player)
	for i in STEMS.size():
		_goal.append(0.0)
		_level.append(0.0)
	for i in 20:
		var v = AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)


# Loads planet `index`'s song and starts it from the top.
func start(index: int) -> void:
	var w = DuelWorlds.LIST[index]
	if index != planet:
		planet = index
		bpm = w.bpm
		key = w.key
		spb = 60.0 / bpm
		loop = spb * 32.0
		_sync = AudioStreamSynchronized.new()
		_sync.stream_count = STEMS.size()
		for i in STEMS.size():
			var s: AudioStreamWAV = load("res://duel/audio/p%d_%s.wav" % [index + 1, STEMS[i]]).duplicate()
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(round(loop * s.mix_rate))
			_sync.set_sync_stream(i, s)
		_player.stream = _sync
	for i in STEMS.size():
		_goal[i] = 0.0
		_level[i] = 0.0
		_sync.set_sync_stream_volume(i, OFF_DB)
	_player.stream_paused = false
	_player.play()
	time = 0.0
	running = true


func stop() -> void:
	running = false
	_player.stop()


func pause(on: bool) -> void:
	if _player.playing or _player.stream_paused:
		_player.stream_paused = on
	running = not on


func latency() -> float:
	if simulated:
		return 0.0
	var told = AudioServer.get_output_latency()
	if told > 0.0 and told <= 0.5:
		return told
	return WEB_LATENCY if _web else 0.0


func set_offset(seconds: float) -> void:
	offset = clampf(seconds, -0.15, 0.45)
	offset_goal = offset


func retune(seconds: float) -> void:
	offset_goal = clampf(seconds, -0.15, 0.45)


func beat() -> float:   # what the player hears now
	return (time - offset) / spb


func sound_beat() -> float:   # what has to start now to be heard on time
	return (time + latency()) / spb


func mix(stems: Dictionary) -> void:
	for i in STEMS.size():
		_goal[i] = stems.get(STEMS[i], 0.0)


func tick(delta: float) -> void:
	if not running:
		return
	time += delta
	offset = move_toward(offset, offset_goal, delta * 0.03)
	if not simulated and _player.playing:
		var heard = _player.get_playback_position() + AudioServer.get_time_since_last_mix() - latency()
		var error = wrapf(heard - time, -loop / 2.0, loop / 2.0)
		time += error if absf(error) > 0.15 else error * minf(delta * 4.0, 1.0)
	for i in STEMS.size():
		if _level[i] != _goal[i]:
			_level[i] = move_toward(_level[i], _goal[i], delta * 9.0)
			_sync.set_sync_stream_volume(i, linear_to_db(_level[i]) if _level[i] > 0.001 else OFF_DB)


# `tuned`: a note, moved into the song's key. `now`: answers a tap, so it takes the browser's fast
# path; sounds planned ahead go through the same path as the music to stay in step with it.
func play(sound: String, volume_db: float = 0.0, now: bool = true, tuned: bool = false) -> void:
	if not _sounds.has(sound):
		for folder in [NOTES, "res://duel/audio/", "res://Audio/"]:
			if ResourceLoader.exists(folder + sound + ".wav"):
				_sounds[sound] = load(folder + sound + ".wav")
				break
	var voice = _voices[0]
	for v in _voices:
		if not v.playing:
			voice = v
			break
		if v.get_playback_position() > voice.get_playback_position():
			voice = v
	voice.stream = _sounds[sound]
	voice.volume_db = volume_db
	voice.pitch_scale = pow(2.0, key / 12.0) if tuned else 1.0
	voice.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE if now and _web else AudioServer.PLAYBACK_TYPE_STREAM
	voice.play()
