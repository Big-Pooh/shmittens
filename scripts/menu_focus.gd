extends Node

class_name MenuFocus

# Menus without a mouse (backlog 28). A gamepad presses the button that has the focus, so the menu on top
# needs one. While a gamepad is in use this gives it one: the button the player was last on there, or the
# menu's first. With keys nothing is selected until an arrow asks for it, as SPACE is also the beat.
#
# An open menu is in the group "overlay_menus" (the highest layer is on top); a title or ending screen is the
# scene itself. A menu that can be used this way has menu_focus(asked) -> Control: where to start, or null
# for "not now". asked: the player pressed a direction (it didn't just open).

const GROUP = "overlay_menus"
const DIRECTIONS = ["ui_up", "ui_down", "ui_left", "ui_right"]


func _init():
	name = "MenuFocus"
	process_mode = Node.PROCESS_MODE_ALWAYS   # the pause menu too


# For menus that hide instead of being freed: their first button is selected again each time.
static func opened(menu: Node) -> void:
	menu.add_to_group(GROUP)
	menu.remove_meta("last_focus")


static func closed(menu: Node) -> void:
	menu.remove_from_group(GROUP)


static func is_direction(event: InputEvent) -> bool:
	return DIRECTIONS.any(func(action): return event.is_action(action))


func top_menu() -> Node:
	var top: Node = null
	for menu: CanvasLayer in get_tree().get_nodes_in_group(GROUP):
		if top == null or menu.layer >= top.layer:
			top = menu
	if top == null:
		top = get_tree().current_scene
	return top if top and top.has_method("menu_focus") else null


func _process(_delta: float) -> void:
	var menu: Node = top_menu()
	if menu == null:
		return
	if _has_focus(menu):
		menu.set_meta("last_focus", get_viewport().gui_get_focus_owner())
	elif Game.using_pad:
		_select(menu, false)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		Game.using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		Game.using_pad = false
	if _asks(event):
		var menu: Node = top_menu()
		if menu and not _has_focus(menu) and _select(menu, true):
			get_viewport().set_input_as_handled()   # this press shows where you are, the next one moves


# A stick sends an event for every small move: only pushing it counts, not still holding it from the fight.
func _asks(event: InputEvent) -> bool:
	return DIRECTIONS.any(func(action): return event.is_action_pressed(action) and (not event is InputEventJoypadMotion or Input.is_action_just_pressed(action)))


func _has_focus(menu: Node) -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner()
	return focused != null and menu.is_ancestor_of(focused)


func _select(menu: Node, asked: bool) -> bool:
	var target: Control = menu.menu_focus(asked)
	if target == null:
		return false
	var last = menu.get_meta("last_focus") if menu.has_meta("last_focus") else null
	if is_instance_valid(last) and last.is_visible_in_tree():
		target = last
	target.grab_focus()
	return true
