class_name Controls
extends Object
# What the keys and the buttons of a pad do, for the pages that list them and the hint of the display. The keys are read from the input map.

const ROWS := [["MOVE", ["up", "left", "down", "right"], "LEFT STICK"], ["JUMP", ["jump"], "A"], ["DASH", ["boost"], "RT"], ["SPRAY", ["spray"], "LT"],
		["CAMERA", ["look_left", "look_right", "look_up", "look_down"], "RIGHT STICK"], ["PAUSE", ["pause"], "START"]]
const KEYS := {"Escape": "ESC"}
const MOUSE := {MOUSE_BUTTON_LEFT: "LEFT MOUSE", MOUSE_BUTTON_RIGHT: "RIGHT MOUSE", MOUSE_BUTTON_MIDDLE: "MIDDLE MOUSE"}


static func keys_of(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(event: InputEvent) -> bool: return event is InputEventKey).map(func(event: InputEventKey) -> String:
		# the letter on the key of this keyboard; without a display there is no layout to ask
		var code := event.keycode if event.keycode != KEY_NONE else event.physical_keycode if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
		var name := OS.get_keycode_string(code)
		return KEYS.get(name, name.to_upper()))


## The rows as [what it does, the keys and what the mouse has for it, the button of a pad].
static func rows(mouse := true) -> Array:
	return ROWS.map(func(row: Array) -> Array:
		var keys: Array = keys_of(row[1][0]) if row[1].size() == 1 else row[1].map(func(action: String) -> String: return keys_of(action).back())
		for event in InputMap.action_get_events(row[1][0]):
			if mouse and event is InputEventMouseButton:
				keys.append(MOUSE[event.button_index])
		return [row[0], " ".join(keys) + (" / MOUSE" if mouse and row[1].has("look_left") else "") if row[1].size() > 1 else " / ".join(keys), row[2]])


static var pad_shown := false          # the buttons of a pad are shown even when none is there


static func pad() -> bool:
	return pad_shown or not Input.get_connected_joypads().is_empty()


## The words of the practice; without a pad the names of the keys stand in the place of the marks ($b and a letter).
static func spelled(text: String) -> String:
	return text if pad() else text.replace("$b1", rows()[0][1]).replace("$br", name_of("boost")).replace("$bl", name_of("spray")).replace("$bj", name_of("jump"))


## How an action is asked for: the button while a pad is there, else its first key.
static func name_of(action: String) -> String:
	if pad():
		for row: Array in ROWS:
			if row[1] == [action]:
				return row[2]
	return keys_of(action).front()
