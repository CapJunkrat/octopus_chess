class_name StoreGate
extends Node
## Decides whether the player may play. Only the TapTap build (feature tag "taptap", added by
## addons/taptap_gate) has a gate: privacy consent -> TapSDK init -> TapTap login ->
## 实名认证/防沉迷 check. Every other build, desktop and the tests pass straight away.
##
## It talks to a backend with the API of the Android plugin singleton "TapTapGate"
## (android_plugin/.../TapTapGatePlugin.java): is_configured(), init_sdk(), cached_open_id(),
## login(), start_compliance(id), logout(), debug_log(lines), and the signals
## login_succeeded(open_id), login_failed(message), login_cancelled(), compliance_result(code).
## Tests pass a fake backend with the same API. The view (ui/gate_screen.gd) only shows
## `state` and reports taps back to agree() / decline() / login() / retry().
## debug_report() gathers what happened (plus the plugin's logcat) for the hidden debug panel.

signal state_changed(state: State, message_key: String)
signal passed  ## the player may play (fires again after a block is lifted)
signal quit_requested  ## the player declined the privacy policy

enum State { CONSENT, BUSY, LOGIN, BLOCKED, ERROR, PASSED }

## TapSDK result codes (com.taptap.sdk.compliance.constants.ComplianceMessage).
const LOGIN_SUCCESS := 500
const EXITED := 1000
const SWITCH_ACCOUNT := 1001
const PERIOD_RESTRICT := 1030
const DURATION_LIMIT := 1050
const OPEN_ALERT_TIP := 1095
const AGE_LIMIT := 1100
const NETWORK_ERROR := 1200
const TOKEN_EXPIRED := 9001
const REAL_NAME_STOP := 9002

const MAX_EVENTS := 200

const PRIVACY_URL := "https://capjunkrat.github.io/octopus_chess/privacy-taptap.html"

## Whether this build has a gate; set by the "taptap" feature tag, tests override it.
var required := OS.has_feature("taptap")
## The plugin singleton (or a test fake); looked up in begin() when left null.
var backend: Object
var state := State.PASSED
## Seconds to wait for a 实名认证 result before offering a retry; tests shorten it.
var verify_timeout := 20.0
## What the gate saw, newest last, for debug_report().
var events: PackedStringArray = []
var _open_id := ""
var _connected := false
var _verify_id := 0  # bumped per check, so a stale timeout is ignored


## Starts the gate (once, at launch).
func begin() -> void:
	if not required:
		_set_state(State.PASSED)
		passed.emit()
		return
	if backend == null and Engine.has_singleton("TapTapGate"):
		backend = Engine.get_singleton("TapTapGate")
	if backend == null:
		_set_state(State.ERROR, "GATE_ERR_PLUGIN")  # never let a TapTap build skip the check
		return
	if not Settings.privacy_ok:
		_set_state(State.CONSENT)
		return
	_start_sdk()


func agree() -> void:
	Settings.set_value("privacy_ok", true)
	_start_sdk()


func decline() -> void:
	quit_requested.emit()


func login() -> void:
	_set_state(State.BUSY, "GATE_LOGGING_IN")
	backend.login()


## The retry button: back to whichever step failed.
func retry() -> void:
	if backend == null or not backend.is_configured():
		begin()
	elif _open_id != "":
		_verify(_open_id)
	else:
		_set_state(State.LOGIN)


func _start_sdk() -> void:
	if not backend.is_configured():
		_set_state(State.ERROR, "GATE_ERR_CONFIG")
		return
	if not _connected:
		backend.login_succeeded.connect(_on_login_succeeded)
		backend.login_failed.connect(func(msg: String) -> void:
			_note("login failed: " + msg)
			_set_state(State.LOGIN, "GATE_LOGIN_FAILED"))
		backend.login_cancelled.connect(func() -> void:
			_note("login cancelled")
			_set_state(State.LOGIN))
		backend.compliance_result.connect(_on_compliance)
		_connected = true
	backend.init_sdk()
	_open_id = backend.cached_open_id()
	if _open_id != "":
		_verify(_open_id)
	else:
		_set_state(State.LOGIN)


func _on_login_succeeded(open_id: String) -> void:
	_note("login ok")
	_open_id = open_id
	_verify(open_id)


func _verify(open_id: String) -> void:
	_set_state(State.BUSY, "GATE_VERIFYING")
	_verify_id += 1
	var id := _verify_id
	get_tree().create_timer(verify_timeout).timeout.connect(func() -> void:
		if id == _verify_id and state == State.BUSY:
			_note("no 实名认证 result after %ds" % int(verify_timeout))
			_set_state(State.ERROR, "GATE_ERR_TIMEOUT"))
	backend.start_compliance(open_id)


func _on_compliance(code: int) -> void:
	_note("compliance result %d" % code)
	_verify_id += 1
	match code:
		LOGIN_SUCCESS:
			var was_passed := state == State.PASSED
			_set_state(State.PASSED)
			if not was_passed:
				passed.emit()
		PERIOD_RESTRICT:
			_set_state(State.BLOCKED, "GATE_PERIOD")
		DURATION_LIMIT:
			_set_state(State.BLOCKED, "GATE_DURATION")
		AGE_LIMIT:
			_set_state(State.BLOCKED, "GATE_AGE")
		REAL_NAME_STOP:
			_set_state(State.ERROR, "GATE_REALNAME_STOP")
		NETWORK_ERROR:
			_set_state(State.ERROR, "GATE_ERR_NETWORK")
		EXITED, SWITCH_ACCOUNT, TOKEN_EXPIRED:
			backend.logout()
			_open_id = ""
			_set_state(State.LOGIN)
		OPEN_ALERT_TIP:
			pass  # the SDK shows its own reminder; play goes on
		_:
			_set_state(State.ERROR, "GATE_ERR_NETWORK")


## Text for the hidden debug panel: build, device, what the gate saw and the plugin's logcat
## (TapSDK included; the plugin masks keys and tokens).
func debug_report() -> String:
	var lines := PackedStringArray([
		"Octo Chain %s (TapTap build: %s)" % [ProjectSettings.get_setting("application/config/version", "?"), required],
		"%s, %s %s" % [Time.get_datetime_string_from_system(), OS.get_model_name(), OS.get_version()],
		"state: %s" % State.keys()[state],
		"--- gate ---",
	])
	lines.append_array(events)
	# no has_method() guard: it answers false for Android plugin singletons (JNISingleton)
	if backend != null:
		lines.append("--- logcat ---")
		lines.append(backend.debug_log(400))
	return "\n".join(lines)


func _set_state(s: State, message_key := "") -> void:
	state = s
	_note("state %s %s" % [State.keys()[s], message_key])
	state_changed.emit(s, message_key)


func _note(text: String) -> void:
	events.append("%s %s" % [Time.get_time_string_from_system(), text])
	if events.size() > MAX_EVENTS:
		events.remove_at(0)
