extends RefCounted
## Ensures keyboard and gamepad UI actions stay bound even if a host strips defaults.

static func ensure() -> void:
	_ensure_action("ui_accept")
	_ensure_action("ui_cancel")
	_ensure_action("ui_up")
	_ensure_action("ui_down")
	_ensure_action("ui_left")
	_ensure_action("ui_right")
	_add_key("ui_accept", KEY_ENTER)
	_add_key("ui_accept", KEY_KP_ENTER)
	_add_key("ui_accept", KEY_SPACE)
	_add_joy_button("ui_accept", JOY_BUTTON_A)
	_add_key("ui_cancel", KEY_ESCAPE)
	_add_joy_button("ui_cancel", JOY_BUTTON_B)
	_add_key("ui_up", KEY_UP)
	_add_joy_button("ui_up", JOY_BUTTON_DPAD_UP)
	_add_joy_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_key("ui_down", KEY_DOWN)
	_add_joy_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_add_joy_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0)
	_add_key("ui_left", KEY_LEFT)
	_add_joy_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_axis("ui_left", JOY_AXIS_LEFT_X, -1.0)
	_add_key("ui_right", KEY_RIGHT)
	_add_joy_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_axis("ui_right", JOY_AXIS_LEFT_X, 1.0)


static func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


static func _add_key(action: String, keycode: Key) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == keycode:
			return
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)


static func _add_joy_button(action: String, button: JoyButton) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button:
			return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	InputMap.action_add_event(action, ev)


static func _add_joy_axis(action: String, axis: JoyAxis, value: float) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			var motion := ev as InputEventJoypadMotion
			if motion.axis == axis and is_equal_approx(motion.axis_value, value):
				return
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


static func has_joy_accept() -> bool:
	return _has_joy_button("ui_accept", JOY_BUTTON_A)


static func has_joy_cancel() -> bool:
	return _has_joy_button("ui_cancel", JOY_BUTTON_B)


static func _has_joy_button(action: String, button: JoyButton) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button:
			return true
	return false
