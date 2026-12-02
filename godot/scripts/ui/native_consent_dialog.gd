class_name NativeConsentDialog
extends Node
## TapTap build: shows StoreGate's privacy-consent step as a native Android dialog, drawn by
## the plugin (TapTapGate.show_consent_dialog). A Godot-drawn card is pixels on a GL surface, so
## compliance scanners (TapTap's 合规检测) cannot read it or find its buttons and count TapSDK's
## start-up as "without consent"; a native dialog lets them see the moment of consent.
## View only: shows the dialog when the state is CONSENT and reports the answer as
## agree_pressed / decline_pressed, like GateScreen's buttons. StoreGate decides what follows.

signal agree_pressed
signal decline_pressed
signal unavailable  ## the dialog could not be shown; GateScreen must ask instead

## The plugin singleton (or a test fake); looked up when left null.
var backend: Object
var _connected := false
var _open := false  # the native dialog is on screen


func _ready() -> void:
	if backend == null and OS.has_feature("taptap") and Engine.has_singleton("TapTapGate"):
		backend = Engine.get_singleton("TapTapGate")


## True when consent will be asked natively (GateScreen then hides its own consent buttons).
func available() -> bool:
	return backend != null


func show_state(state: StoreGate.State, _message_key: String) -> void:
	if state != StoreGate.State.CONSENT:
		_open = false
		return
	if backend == null or _open:
		return
	if not _connected:
		backend.consent_answered.connect(_on_answered)
		_connected = true
	_open = backend.show_consent_dialog(tr("BRAND"), tr("GATE_CONSENT_BODY"), tr("GATE_PRIVACY_LINK"),
			StoreGate.PRIVACY_URL, tr("GATE_AGREE"), tr("GATE_DECLINE"))
	if not _open:
		backend = null
		unavailable.emit()


func _on_answered(agreed: bool) -> void:
	_open = false
	if agreed:
		agree_pressed.emit()
	else:
		decline_pressed.emit()
