extends CardPick

class_name DifficultyPick

# "How do you want to play?" (backlog 31). Asked once: at the end of the tutorial, where first-time
# players come from (they never see the title's menu before planet 1), or on the first NEW GAME for
# whoever has not answered yet. Picking emits the name Game.pick_difficulty() takes.

const CARDS = {
	"relaxed": ["RELAXED", "bubble", "Fewer, slower shots, one more life, and a bubble that blocks a hit."],
	"normal": ["NORMAL", "claws", "The full challenge. A little help comes only if you run out of lives."],
	"hard": ["HARD", "fever", "Faster and denser patterns, tighter timing and no help."],
	"touhou": ["BULLET HELL", "stash", "Twice the bullets, graze x3, a bomb per life."],
}

signal cancelled

var can_cancel: bool = false   # on the title, Esc goes back to the menu


static func create(names: Array[String], cancel := false) -> DifficultyPick:
	var pick = DifficultyPick.new()
	pick.name = "DifficultyChoice"
	pick.offers = names
	pick.can_cancel = cancel
	return pick


func _ready():
	layer = 60 if can_cancel else 20   # over the title's menu, under the pause menu
	add_to_group("overlay_menus")
	add_background()
	add_child(line("HOW DO YOU WANT TO PLAY?", 44, UiTheme.GOLD, 120))
	var where: String = "in SETTINGS   ·   Esc goes back" if can_cancel else "press Esc, then Settings"
	add_child(line("You can change it at any time: %s" % where, 20, Color(0.9, 0.9, 1), 190))
	var width: float = CARD.x if offers.size() <= 3 else 270.0
	for id in offers:
		var card = add_card(ZoomiesRun.icon(CARDS[id][1]), CARDS[id][0], CARDS[id][2], width)
		if id == "relaxed":
			add_to_card(card, line("NEW TO THIS? START HERE!", 20, UiTheme.MINT, -36, width))
	add_key_help(580)


func _input(event: InputEvent):
	if can_cancel and not done and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		done = true
		cancelled.emit()
		queue_free()
		return
	super(event)
