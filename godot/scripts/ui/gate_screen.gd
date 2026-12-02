class_name GateScreen
extends Control
## Full-screen card shown while StoreGate (game/store_gate.gd) has not let the player in:
## privacy consent (or only the brand, behind a NativeConsentDialog), TapTap login,
## "verifying…", a 防沉迷 block or an error. View only: it
## shows the state it is given and reports taps; StoreGate decides what happens next.
## Tapping the octopus 5 times quickly asks for the debug log (debug_requested); the text is
## shown in a DebugLogPanel on top.

signal agree_pressed
signal decline_pressed
signal login_pressed
signal retry_pressed
signal privacy_pressed
signal debug_requested
signal debug_copy_pressed(text: String)

const DEBUG_TAPS := 5
const DEBUG_WINDOW_MS := 3000

@onready var _body: Label = %Body
@onready var _primary: Button = %PrimaryBtn
@onready var _secondary: Button = %SecondaryBtn
@onready var _privacy: Button = %PrivacyBtn
@onready var _icon: Control = %Icon

var _state := StoreGate.State.PASSED
var _message_key := ""
## When on, a NativeConsentDialog asks for consent and this card only shows the brand behind it.
var _native_consent := false
var _taps: Array[int] = []  # msec of recent taps on the octopus
var _debug := DebugLogPanel.new()


func _ready() -> void:
	_primary.pressed.connect(_on_primary)
	_secondary.pressed.connect(decline_pressed.emit)
	_privacy.pressed.connect(privacy_pressed.emit)
	_icon.mouse_filter = MOUSE_FILTER_STOP  # OctoIcon ignores the mouse by default
	_icon.gui_input.connect(_on_icon_input)
	add_child(_debug)
	_debug.copy_pressed.connect(debug_copy_pressed.emit)
	_debug.refresh_pressed.connect(debug_requested.emit)


func set_native_consent(on: bool) -> void:
	_native_consent = on
	show_state(_state, _message_key)


func show_debug(text: String) -> void:
	_debug.show_text(text)


## Closes the debug panel if it is open; true when it was.
func close_debug() -> bool:
	if not _debug.visible:
		return false
	_debug.hide()
	return true


func _on_icon_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton  # touches arrive as emulated mouse clicks
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var now := Time.get_ticks_msec()
	_taps.append(now)
	_taps = _taps.filter(func(t: int) -> bool: return now - t <= DEBUG_WINDOW_MS)
	if _taps.size() >= DEBUG_TAPS:
		_taps.clear()
		debug_requested.emit()


func _on_primary() -> void:
	match _state:
		StoreGate.State.CONSENT:
			agree_pressed.emit()
		StoreGate.State.LOGIN:
			login_pressed.emit()
		_:
			retry_pressed.emit()


func show_state(state: StoreGate.State, message_key: String) -> void:
	_state = state
	_message_key = message_key
	visible = state != StoreGate.State.PASSED
	var body_key := message_key
	var primary_key := ""
	match state:
		StoreGate.State.CONSENT:
			body_key = "GATE_CONSENT_BODY"
			primary_key = "GATE_AGREE"
		StoreGate.State.LOGIN:
			if body_key == "":
				body_key = "GATE_LOGIN_HINT"
			primary_key = "GATE_LOGIN"
		StoreGate.State.BLOCKED, StoreGate.State.ERROR:
			primary_key = "GATE_RETRY"
	_body.text = tr(body_key) if body_key != "" else ""
	_primary.visible = primary_key != ""
	_primary.text = tr(primary_key) if primary_key != "" else ""
	_secondary.visible = state == StoreGate.State.CONSENT
	_secondary.text = tr("GATE_DECLINE")
	_privacy.visible = state in [StoreGate.State.CONSENT, StoreGate.State.LOGIN]
	_privacy.text = tr("GATE_PRIVACY")
	if state == StoreGate.State.CONSENT and _native_consent:
		_body.text = ""
		_body.visible = false
		_primary.visible = false
		_secondary.visible = false
		_privacy.visible = false
	else:
		_body.visible = true
