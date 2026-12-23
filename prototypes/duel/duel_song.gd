extends Node





const BPM: float = 112.0
const SPB: float = 60.0 / BPM
const LOOP: float = SPB * 32.0
const LAYERS: Array[String] = ["drums_a", "bass_a", "stabs_a", "arp_a", "drums_b", "bass_b", "stabs_b", "arp_b", "drop"]
const OFF_DB: float = -60.0

var time: float = 0.0


var offset: float = 0.0
const SETTINGS: String = "user://duel_2.cfg"   # (_2: delays saved by a first version that could not be heard on iPhones are no good)
const WEB_LATENCY: float = 0.08
var running: bool = false
var movie: bool = OS.has_feature("movie")
var _web: bool = OS.has_feature("web")
var _player: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _goal: Array[float] = []
var _level: Array[float] = []
var _voices: Array[AudioStreamPlayer] = []
var _sounds: Dictionary = {}


func _ready() -> void:
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = LAYERS.size()
	for i in LAYERS.size():
		var s: AudioStreamWAV = load("res://prototypes/duel/audio/%s.wav" % LAYERS[i]).duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(round(LOOP * s.mix_rate))
		_sync.set_sync_stream(i, s)
		_sync.set_sync_stream_volume(i, OFF_DB)
		_goal.append(0.0)
		_level.append(0.0)
	_player = AudioStreamPlayer.new()
	_player.stream = _sync
	_player.volume_db = -3.0
	add_child(_player)
	var saved: = ConfigFile.new()
	if not movie and saved.load(SETTINGS) == OK:
		offset = clampf(saved.get_value("audio", "offset", 0.0), -0.15, 0.45)
	for file in ResourceLoader.list_directory("res://prototypes/duel/audio"):
		if file.ends_with(".wav") and not file.get_basename() in LAYERS:
			_sounds[file.get_basename()] = load("res://prototypes/duel/audio/" + file)
	for i in 20:
		var v = AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)


func start() -> void:
	_player.play()
	time = 0.0
	running = true


func latency() -> float:
	if movie:
		return 0.0
	var told = AudioServer.get_output_latency()
	if told > 0.0 and told <= 0.5:
		return told
	return WEB_LATENCY if OS.has_feature("web") else 0.0


func set_offset(seconds: float) -> void:
	offset = clampf(seconds, -0.15, 0.45)
	if not movie:
		var saved: = ConfigFile.new()
		saved.set_value("audio", "offset", offset)
		saved.save(SETTINGS)


func beat() -> float:
	return (time - offset) / SPB



func sound_beat() -> float:
	return (time + latency()) / SPB



func mix(layers: Dictionary) -> void:
	for i in LAYERS.size():
		_goal[i] = layers.get(LAYERS[i], 0.0)


func tick(delta: float) -> void:
	if not running:
		return
	time += delta
	if not movie and _player.playing:
		var heard = _player.get_playback_position() + AudioServer.get_time_since_last_mix() - latency()
		var error = wrapf(heard - time, -LOOP / 2.0, LOOP / 2.0)
		time += error if absf(error) > 0.15 else error * minf(delta * 4.0, 1.0)
	for i in LAYERS.size():
		_level[i] = move_toward(_level[i], _goal[i], delta * 9.0)
		_sync.set_sync_stream_volume(i, linear_to_db(_level[i]) if _level[i] > 0.001 else OFF_DB)




func play(sound: String, volume_db: float = 0.0, now: bool = true) -> void:
	if not _sounds.has(sound):
		var own = "res://prototypes/duel/audio/%s.wav" % sound
		_sounds[sound] = load(own if ResourceLoader.exists(own) else "res://Audio/%s.wav" % sound)
	var voice = _voices[0]
	for v in _voices:
		if not v.playing:
			voice = v
			break
		if v.get_playback_position() > voice.get_playback_position():
			voice = v
	voice.stream = _sounds[sound]
	voice.volume_db = volume_db
	voice.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE if now and _web else AudioServer.PLAYBACK_TYPE_STREAM
	voice.play()
