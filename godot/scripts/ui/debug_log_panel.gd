class_name DebugLogPanel
extends Control
## Hidden tester tool on the gate screen (TapTap build): shows the text from
## StoreGate.debug_report() so a tester without a computer can copy the log and send it.
## View only: it shows the text it is given and reports Copy / Refresh taps.

signal copy_pressed(text: String)
signal refresh_pressed

var _text: TextEdit
var _copy: Button


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	var veil := ColorRect.new()
	veil.color = Color(0.04, 0.12, 0.14, 0.96)
	veil.set_anchors_preset(PRESET_FULL_RECT)
	add_child(veil)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)
	_text = TextEdit.new()
	_text.editable = false
	_text.virtual_keyboard_enabled = false
	_text.context_menu_enabled = false
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.size_flags_vertical = SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", 18)
	box.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_copy = _button(row, "复制 Copy", func() -> void:
		copy_pressed.emit(_text.text)
		_copy.text = "已复制 Copied")
	_button(row, "刷新 Refresh", refresh_pressed.emit)
	_button(row, "关闭 Close", hide)


func show_text(text: String) -> void:
	_text.text = text
	_copy.text = "复制 Copy"
	show()
	_text.scroll_vertical = _text.get_line_count()  # newest lines are at the end


func _button(row: HBoxContainer, label: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(0, 88)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(on_press)
	row.add_child(b)
	return b
