extends RefCounted

class_name BeatClock

# The song clock behind Conductor.song_time() (owner, web playtest 2026-12-07: "I still find a
# desync between the beat and shooting").
#
# Before: song time = wall clock since play() minus (time to next mix + output latency), with that
# delay re-read on EVERY call. The delay changes by up to one mix buffer between calls (large on the
# web), so the judged beat jittered, and the wall clock never looked at the music again, so it could
# drift away from what you hear (a browser stall or an audio underrun delays the music for good).
#
# Now: one smooth wall clock whose delay is measured ONCE at play(), then gently steered toward the
# audio stream's own position (position + time since the last mix - output latency):
#   - each frame the gap to the audio is low-pass filtered (SMOOTHING), so mix-buffer jitter in the
#     audio reading never reaches the game;
#   - the clock catches up by at most MAX_SLEW (2%) of real time, so it never jumps or runs backwards;
#   - a gap bigger than SNAP for SNAP_FRAMES readings in a row (a stall, a tab switch) is fixed in
#     one jump; a backward jump holds the clock still until the music catches up (time() never
#     goes backwards, so no beat is played twice);
#   - until the audio position first moves, and whenever it stands still for STALL (web audio
#     before the first click, a silent headless driver), the clock simply runs on the wall clock.
# The player's beat offset is NOT applied here: Conductor.song_time() subtracts it once.
# Pure maths, no engine calls: tests drive it with made-up clocks.

const SMOOTHING = 0.5     # s: time constant of the filtered gap to the audio
const MAX_SLEW = 0.02     # the clock runs at most 2% fast or slow while it catches up
const SNAP = 0.12         # s: a gap this big (for SNAP_FRAMES readings in a row) is jumped at once
const SNAP_FRAMES = 3
const STALL = 0.3         # s: the audio position unchanged this long = the audio isn't running
const MAX_SINCE_MIX = 0.25   # s: ignore absurd "time since last mix" readings

var origin_usec = 0       # wall-clock instant (usec) of song time 0, latency included
var gap = 0.0             # filtered audio - clock gap still to catch up (s)
var _last = -INF          # last time() returned (monotonic guard)
var _far = 0              # readings in a row with a gap > SNAP
var _audio_pos = 0.0      # last audio position seen (stall detection)
var _audio_moved_usec = 0
var _last_sync_usec = -1


# Song time 0 is `delay` seconds after now (the music's first sample reaches the speakers then).
func start(now_usec: int, delay: float):
	origin_usec = now_usec + int(round(delay * 1_000_000.0))
	gap = 0.0
	_last = -INF
	_far = 0
	_audio_pos = 0.0   # playback starts at 0: the audio counts as running once that moves
	_audio_moved_usec = now_usec - int((STALL + 1.0) * 1_000_000.0)
	_last_sync_usec = now_usec


# Seconds of song time at the wall-clock instant now_usec. Never smaller than the last answer.
func time(now_usec: int) -> float:
	var t = (now_usec - origin_usec) / 1_000_000.0
	if t < _last:
		return _last
	_last = t
	return t


# Pause: the song stood still for `usec` microseconds.
func shift(usec: int):
	origin_usec += usec
	_last_sync_usec += usec
	_audio_moved_usec += usec


# One reading of the audio stream, once per frame. audio_pos = AudioStreamPlayer playback position,
# since_mix = AudioServer.get_time_since_last_mix(), latency = output latency (s), loop_len = the
# stream's length (0 = no looping). Returns the correction applied (s, + = clock moved forward).
func sync(now_usec: int, audio_pos: float, since_mix: float, latency: float, loop_len: float) -> float:
	var dt = clampf((now_usec - _last_sync_usec) / 1_000_000.0, 0.0, 0.25)
	_last_sync_usec = now_usec
	if audio_pos != _audio_pos:
		_audio_pos = audio_pos
		_audio_moved_usec = now_usec
	elif (now_usec - _audio_moved_usec) / 1_000_000.0 > STALL:
		_far = 0
		return 0.0   # the audio isn't running: keep the wall clock
	var clock = (now_usec - origin_usec) / 1_000_000.0
	var audio = audio_pos + clampf(since_mix, 0.0, MAX_SINCE_MIX) - latency
	if loop_len > 1.0:
		audio += round((clock - audio) / loop_len) * loop_len   # the music loops; the clock doesn't
	var error = audio - clock
	if absf(error) > SNAP:
		_far += 1
		if _far >= SNAP_FRAMES:
			_far = 0
			gap = 0.0
			origin_usec -= int(round(error * 1_000_000.0))
			return error
		return 0.0   # one odd reading is not a stall: wait for the next ones
	_far = 0
	gap = lerpf(gap, error, 1.0 - exp(-dt / SMOOTHING))
	var step_usec = int(round(clampf(gap, -MAX_SLEW * dt, MAX_SLEW * dt) * 1_000_000.0))
	origin_usec -= step_usec
	gap -= step_usec / 1_000_000.0
	return step_usec / 1_000_000.0
