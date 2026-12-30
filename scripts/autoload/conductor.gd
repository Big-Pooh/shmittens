extends Node

# The beat clock (autoload "Conductor").
#
# Plays a track's 4 layers (drums, bass, arp, lead) in sync with AudioStreamSynchronized and
# emits beat/bar signals. Timing is a BeatClock: the wall clock since play() (latency measured
# once, at play), steered gently toward the music's own playback position every frame so it never
# jitters with the audio mix and never drifts from what you hear (owner web playtest 2026-12-07).
# Everything that judges or shows the beat (judge(), EARLY/LATE, the beat ring, the beat bar, the
# crosshair pulse) reads the same song_time(). It runs in real time, so beats keep coming during
# slow motion (Engine.time_scale) and while the tree is paused they stop.
#
# judge() rates an input against the nearest beat: PERFECT / GOOD / MISS (good_window() widens
# GOOD on the first two planets and while assisted).

signal beat(n: int)        # n counts beats since the track started (0, 1, 2, ...)
signal bar(n: int)
signal track_started(track_name: String)
# A note of the lead melody starts now (pitch = scale index 0..7, length in 8th notes).
signal lead_note(pitch: int, length: int)
signal eighth(n: int)   # every 8th note (odd n = the off-beat hi-hat)

enum Judgement { MISS, GOOD, PERFECT }

const LAYERS = ["drums", "bass", "arp", "lead"]
const BEATS_PER_BAR = 4
# Owner 2026-12-07 ("I'm missing a lot of shots"): wider windows on NORMAL/RELAXED.
# HARD, TOUHOU and Endless keep the old strict windows (50 ms PERFECT, 100 ms GOOD).
const PERFECT_WINDOW = 0.07       # NORMAL / RELAXED story (was 0.05)
const STRICT_PERFECT_WINDOW = 0.05   # HARD, TOUHOU, Endless
const GOOD_WINDOW = 0.15          # NORMAL story, planet 3 on (was 0.10)
const STRICT_GOOD_WINDOW = 0.10   # HARD, TOUHOU and Endless
const ASSIST_GOOD_WINDOW = 0.22   # beginner care: wider GOOD window while assisted (and in the tutorial) (was 0.14)
# Backlog 0.G rhythm on-ramp (owner playtest 2026-11-30: "too unforgiving, doesn't ease you in"):
# the story's first planets are kinder. PERFECT stays the same everywhere.
const PLANET_GOOD_WINDOW = [0.20, 0.18]   # planet 1, planet 2 (NORMAL story only) (was 0.14, 0.12)
const TRACK_BPM = {
	# owner 2026-12-07 ("I'm missing a lot of shots"): every track ~15% slower again
	# (was level1 92 ... boss8 136; before that 110/125/140). Keep in sync with tools/gen_audio.py.
	"level1": 78, "level2": 88, "level3": 98,
	"boss1": 85, "boss2": 95, "boss3": 105,
	"level4": 102, "boss4": 108,
	"level5": 92, "boss5": 98, "level6": 105, "boss6": 112,
	"level7": 95, "boss7": 102, "level8": 108, "boss8": 115,
}
const SETTINGS_PATH = "user://settings.cfg"
const SILENT_DB = -60.0
const MUFFLED_CUTOFF = 900.0

var bpm = 120.0
var seconds_per_beat = 0.5
var track = ""
var playing = false
# Player-adjustable latency compensation in milliseconds (+ = judge later).
var offset_ms = 0.0
# Tests set this to drive the clock directly (seconds); -1 = use the real clock.
var time_override = -1.0
# Simulation (automated playthroughs): advance time_override by unscaled frame time each frame
var sim_clock = false
# backlog 0.D5c: unscaled milliseconds of simulated time, so gameplay timers that run on the real
# clock (draw time limit, click suppression, throttles) replay the same way for the same seed
var sim_msec = 0.0

var _player: AudioStreamPlayer
var _stream: AudioStreamSynchronized
var _clock = BeatClock.new()
# the headless "Dummy" driver (tests, bot playthroughs) mixes ahead of real time and nobody hears
# it: the clock keeps to the wall clock there
var audio_sync = true
var _web = false
# one console line per track a few seconds in, for the owner's web retest (browser console)
const REPORT_AFTER = 4.0
var _sync_total = 0.0
var _seeks = 0
var _reported = false
var _skip_beats = false
# beat error (s, offset applied) of the last judge() call: the EARLY/LATE hint shows this one
var last_error = 0.0
var _pause_started_usec = -1
# bumped by play(); lets the beat loop notice a track change made by a beat listener
var _generation = 0
var _last_beat = -1
var _last_eighth = -1
var _layer_count = 0
var _music_bus = -1
var _lowpass: AudioEffectLowPassFilter


func _ready():
	# keep ticking while paused so we can track pause time and resume in sync
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_bus()
	audio_sync = AudioServer.get_driver_name() != "Dummy"
	_web = OS.has_feature("web")
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	add_child(_player)
	_load_settings()


func _setup_bus():
	_music_bus = AudioServer.get_bus_index("Music")
	if _music_bus == -1:
		AudioServer.add_bus()
		_music_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_music_bus, "Music")
		AudioServer.set_bus_send(_music_bus, "Master")
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = MUFFLED_CUTOFF
	AudioServer.add_bus_effect(_music_bus, _lowpass)
	AudioServer.set_bus_effect_enabled(_music_bus, 0, false)


# Starts a track from its first beat. Layers above `layers` start silent.
func play(track_name: String, layers: int = 2):
	track = track_name
	bpm = TRACK_BPM.get(track_name, 120)
	seconds_per_beat = 60.0 / bpm
	# release the previous track's stream + playback before building the new one (avoids a leak)
	_player.stop()
	_player.stream = null
	_pause_started_usec = -1   # that pause was the last track's; if it still lasts, _process holds this one
	_player.stream_paused = false
	_stream = AudioStreamSynchronized.new()
	_stream.stream_count = LAYERS.size()
	for i in LAYERS.size():
		var path = "res://Audio/Music/%s_%s.wav" % [track_name, LAYERS[i]]
		if ResourceLoader.exists(path):
			_stream.set_sync_stream(i, load(path))
		else:
			push_warning("missing music, this layer is silent: " + path)   # left out of this export?
	_player.stream = _stream
	_layer_count = -1
	set_layers(layers)
	_player.play()
	# the music's first sample is heard after the next mix + the output latency: measured once here
	_clock.start(Time.get_ticks_usec(), AudioServer.get_time_to_next_mix() + output_latency())
	_sync_total = 0.0
	_seeks = 0
	_reported = false
	_last_beat = -1
	_last_eighth = -1
	_generation += 1
	# tests drive the clock directly: a new track restarts it at 0, like the real clock
	if time_override >= 0.0:
		time_override = 0.0
	playing = true
	track_started.emit(track)


func stop():
	playing = false
	_player.stop()


# Number of audible layers, 1..4 (drums, +bass, +arp, +lead). Used for music intensity.
func set_layers(count: int):
	count = clamp(count, 1, LAYERS.size())
	if count == _layer_count or _stream == null:
		return
	_layer_count = count
	for i in LAYERS.size():
		var target = 0.0 if i < count else SILENT_DB
		var from = _stream.get_sync_stream_volume(i)
		create_tween().tween_method(func(db): _stream.set_sync_stream_volume(i, db), from, target, 0.4)


func get_layers() -> int:
	return _layer_count


# Muffles the music (low-pass) e.g. while drawing a gesture in slow motion.
func set_muffled(muffled: bool):
	AudioServer.set_bus_effect_enabled(_music_bus, 0, muffled)


# Seconds since the track's first beat, as heard by the player (latency + offset corrected).
func song_time() -> float:
	if time_override >= 0.0:
		return time_override - offset_ms / 1000.0
	if not playing:
		return 0.0
	if _pause_started_usec >= 0 and not get_tree().paused:
		_resume()   # unpaused this frame: physics and input may ask before _process runs
	var now = _pause_started_usec if _pause_started_usec >= 0 else Time.get_ticks_usec()
	return _clock.time(now) - offset_ms / 1000.0


# The game was paused just now: the music and the clock stop at once, not on the next frame. A hidden
# browser tab gets no next frame until the player is back (backlog 40).
func hold():
	if playing and _pause_started_usec < 0:
		_pause_started_usec = Time.get_ticks_usec()
		_player.stream_paused = true


# After a pause: shift the clock by the paused time, so beats continue exactly where they left off.
func _resume():
	_clock.shift(Time.get_ticks_usec() - _pause_started_usec)
	_pause_started_usec = -1
	_player.stream_paused = false


# Browsers often report a missing or silly output latency; fall back to a typical web value.
const WEB_FALLBACK_LATENCY = 0.08
const MAX_SANE_LATENCY = 0.5

func output_latency() -> float:
	return sane_latency(AudioServer.get_output_latency(), _web)


static func sane_latency(reported: float, web: bool) -> float:
	if reported > 0.0 and reported <= MAX_SANE_LATENCY:
		return reported
	return WEB_FALLBACK_LATENCY if web else 0.0


# Once per frame: steer the clock toward where the music actually is.
func _sync_to_audio():
	if not audio_sync or _stream == null or not _player.playing or _player.stream_paused:
		return
	var now = Time.get_ticks_usec()
	var latency = output_latency()
	var length = _stream.get_length()
	var correction = _clock.sync(now, _player.get_playback_position(), AudioServer.get_time_since_last_mix(), latency, length)
	_sync_total += correction
	if correction > 0.5 * seconds_per_beat:
		_skip_beats = true   # the music ran on without us (e.g. a hidden tab): don't fire the missed beats at once
	if not is_nan(_clock.seek_to):
		# the music fell far behind (web audio waiting for a click, a long underrun): move it to the game
		_player.seek(fposmod(_clock.seek_to + latency, length) if length > 0.0 else maxf(_clock.seek_to + latency, 0.0))
		_clock.seeked(now)
		_seeks += 1
	if not _reported and _clock.time(now) > REPORT_AFTER:
		_reported = true
		print("[beat sync] %s: clock moved %+d ms toward the music in the first %d s, music moved %d time(s), latency %d ms" % [track, int(_sync_total * 1000.0), int(REPORT_AFTER), _seeks, int(latency * 1000.0)])


func beat_position(t: float = song_time()) -> float:
	return t / seconds_per_beat


# 0..1 progress through the current beat (0 = on the beat).
func beat_phase(t: float = song_time()) -> float:
	var p = beat_position(t)
	return p - floor(p)


# Real seconds since the last beat, for marks that flash on it (the beat bar's ring, the crosshair).
# They are drawn from this instead of a timer or tween: those run on slowed-down time while a spell
# is drawn (backlog 30). INF without music or before the first beat: nothing to flash for.
func beat_age() -> float:
	var t = song_time()
	if t < 0.0 or (not playing and time_override < 0.0):
		return INF
	return beat_phase(t) * seconds_per_beat


# Signed seconds from the nearest beat (negative = early).
func beat_error(t: float = song_time()) -> float:
	var p = beat_position(t)
	return (p - round(p)) * seconds_per_beat


# The beat that comes after what the player does now. A release a moment before a beat still belongs to
# that beat (as judge() sees it), so the one after it is next.
func next_beat() -> int:
	var upcoming: int = int(floor(beat_position())) + 1
	var error: float = beat_error()
	return upcoming + 1 if error < 0.0 and -error <= good_window() else upcoming


# Browsers add audio jitter: the PERFECT window is WEB_EXTRA s wider in the web build.
const WEB_EXTRA = 0.015

func _strict() -> bool:
	return Game.endless_mode or Game.challenge != Game.Challenge.NORMAL


func perfect_window() -> float:
	var base = PERFECT_WINDOW
	if _strict() and not Game.tutorial_mode and Game.assist == 0:
		base = STRICT_PERFECT_WINDOW
	return base + (WEB_EXTRA if OS.has_feature("web") else 0.0)


func good_window() -> float:
	if Game.assist > 0 or Game.tutorial_mode:
		return ASSIST_GOOD_WINDOW
	if _strict():
		return STRICT_GOOD_WINDOW
	if Game.level >= 0 and Game.level < PLANET_GOOD_WINDOW.size():
		return PLANET_GOOD_WINDOW[Game.level]
	return GOOD_WINDOW


func judge(t: float = song_time()) -> Judgement:
	last_error = beat_error(t)
	var error = absf(last_error)
	if error <= perfect_window():
		return Judgement.PERFECT
	if error <= good_window():
		return Judgement.GOOD
	return Judgement.MISS


# Sprint 7 performance: the beat phase computed ONCE per frame for every bullet that pulses
# (calling beat_phase() per bullet queried the audio clock hundreds of times a frame).
var frame_phase = 0.0


# Milliseconds for gameplay timers: Time.get_ticks_msec() in play, simulated time in bot runs
# (at ~100x the real clock barely moves between frames and differs from run to run).
func ticks_msec() -> int:
	return int(sim_msec) if sim_clock else Time.get_ticks_msec()


# Bot runs: frame time is scaled by Engine.time_scale (slow motion while drawing); count it unscaled.
func advance_sim_msec(delta: float) -> void:
	if sim_clock:
		sim_msec += delta / max(Engine.time_scale, 0.01) * 1000.0


func _process(_delta):
	advance_sim_msec(_delta)
	# While the game is paused: pause the music and freeze the clock; on resume, shift the
	# start time by the paused duration so beats continue exactly where they left off.
	if get_tree().paused:
		hold()
		frame_phase = beat_phase() if playing or time_override >= 0.0 else 0.0
		return
	if _pause_started_usec >= 0:
		_resume()
	elif playing and time_override < 0.0:
		_sync_to_audio()
	frame_phase = beat_phase() if playing or time_override >= 0.0 else 0.0
	if sim_clock and time_override >= 0.0:
		time_override += _delta / max(Engine.time_scale, 0.01)
	if not playing and time_override < 0.0:
		return
	var current = int(floor(beat_position()))
	if _skip_beats:
		_skip_beats = false
		_last_beat = maxi(_last_beat, current - 1)
		_last_eighth = maxi(_last_eighth, int(floor(beat_position() * 2.0)) - 1)
	var generation = _generation
	while _last_beat < current:
		_last_beat += 1
		if _last_beat >= 0:
			beat.emit(_last_beat)
			if _last_beat % BEATS_PER_BAR == 0:
				bar.emit(_last_beat / BEATS_PER_BAR)
		# a listener started a new track (e.g. boss music): stop emitting the old track's beats
		if _generation != generation:
			break
	if _generation != generation:
		return
	# lead melody notes (8th-note grid), from the generated MusicPatterns
	var eighth_now = int(floor(beat_position() * 2.0))
	while _last_eighth < eighth_now:
		_last_eighth += 1
		if _last_eighth < 0:
			continue
		eighth.emit(_last_eighth)
		var bar_index = (_last_eighth / 8) % MusicPatterns.BARS
		var step = _last_eighth % 8
		for note in MusicPatterns.lead(track)[bar_index]:
			if note[0] == step:
				lead_note.emit(note[1], note[2])
		if _generation != generation:
			break


# Tests: restart beat counting (used together with time_override).
func reset_beats():
	_last_beat = -1
	_last_eighth = -1


func _exit_tree():
	# release the music streams so quitting doesn't report leaks
	_player.stop()
	_player.stream = null
	_stream = null


func set_offset_ms(value: float):
	offset_ms = clamp(value, -200.0, 200.0)
	var config = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("audio", "beat_offset_ms", offset_ms)
	config.save(SETTINGS_PATH)


func _load_settings():
	var config = ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		offset_ms = config.get_value("audio", "beat_offset_ms", 0.0)
