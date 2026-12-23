extends SceneTree
# A phone player: steers while the mice play, needs 0.35 s after the turn changes to lift and tap,
# then taps each note 0.09 s late. Prints how many first notes were hit.
func _initialize(): _go.call_deferred()
func _go():
	var d = load("res://prototypes/duel/duel.tscn").instantiate()
	root.add_child(d); current_scene = d
	await process_frame
	d.song.movie = true; d.touch = true
	d.begin(false)
	d.power = 1
	var first_ok = 0; var firsts = 0; var ok = 0; var all = 0; var seen = null; var changed = 0.0; var old = ""
	for f in 60 * 75:
		await process_frame
		d.hearts = 5
		var t = d.song.time
		if d.turn != old:
			if old == "theirs": changed = t
			old = d.turn
		if d.turn == "": continue
		var mine = d.mine_start if "mine_start" in d else d.turn_start + d.turn_len
		if d.turn != "theirs" and t - changed > 0.35:
			for note in d.notes:
				if note.state == "sung" and not note.fake and not note.has("tapped") and d.song.beat() >= mine + note.b + 0.09 / d.song.SPB:
					note.tapped = true
					var e = InputEventScreenTouch.new(); e.pressed = true; e.position = Vector2(900, 300); d._unhandled_input(e)
					break
		if d.turn != "theirs" and d.song.beat() > mine + d.turn_len - 0.25 and (seen == null or seen != d.turn_start):
			seen = d.turn_start; firsts += 1
			first_ok += 1 if d.notes[0].state in ["perfect", "good"] else 0
			for n in d.notes:
				all += 1
				ok += 1 if n.state in ["perfect", "good"] else 0
	print("turns %d, first note hit %d, notes hit %d of %d" % [firsts, first_ok, ok, all])
	quit()
