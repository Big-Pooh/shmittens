extends CardPick

class_name RushPick

# The title's BOSS RUSH: how many bosses? Only asked once all eight are open (Game.rush_sizes());
# picked emits the number of bosses. Esc goes back.

const TITLES = {"4": "WORLD 1", "8": "BOTH WORLDS"}
const WIDTH = 380.0


static func create(sizes: Array) -> RushPick:
	var pick = RushPick.new()
	pick.name = "RushPick"
	pick.can_cancel = true
	for bosses in sizes:
		pick.offers.append(str(bosses))
	return pick


func _ready():
	layer = 60   # over the title's menu
	add_to_group("overlay_menus")
	add_background()
	add_child(line("BOSS RUSH", 44, UiTheme.GOLD, 120))
	add_child(line("The bosses back to back, against the clock   ·   %s goes back" % Game.btn("Esc", "START"), 20, Color(0.9, 0.9, 1), 190))
	for bosses in offers:
		var last: int = int(bosses) - 1   # its last boss is the picture
		var card = add_card(BossRush.portrait(last), TITLES[bosses], "%s bosses in a row, %d lives for all of them" % [bosses, BossRush.RUSH_LIVES[int(bosses)]], WIDTH)
		var key: String = BossRush.key_for(int(bosses), Game.challenge == Game.Challenge.HARD)
		add_to_card(card, line("best " + Game.rush_best_text(key), 18, UiTheme.CREAM, 212, WIDTH))
	icons.map(func(icon): icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	add_key_help(580)


func _input(event: InputEvent):
	if not menu_key(event):
		super(event)
