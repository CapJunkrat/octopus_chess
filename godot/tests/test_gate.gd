extends Node
## Tests the TapTap-build gate (game/store_gate.gd) against a fake TapTap backend, and the
## gate screen (ui/gate_screen.gd). Run headless; exits 1 on failure:
##   godot --headless res://tests/test_gate.tscn
## Uses a scratch settings file, never the player's.

const GateScreenScene := preload("res://scenes/ui/gate_screen.tscn")

var failures := 0


## Same API as the Android plugin singleton "TapTapGate".
class FakeTapTap:
	extends Object
	signal login_succeeded(open_id: String)
	signal login_failed(message: String)
	signal login_cancelled
	signal compliance_result(code: int)
	signal consent_answered(agreed: bool)

	var configured := true
	var can_show_dialog := true
	var cached_id := ""
	var calls: Array[String] = []

	func is_configured() -> bool:
		return configured

	func init_sdk() -> void:
		calls.append("init")

	func cached_open_id() -> String:
		return cached_id

	func login() -> void:
		calls.append("login")

	func start_compliance(id: String) -> void:
		calls.append("verify:" + id)

	func logout() -> void:
		calls.append("logout")

	func debug_log(_lines: int) -> String:
		return "FAKE LOGCAT"

	func show_consent_dialog(title: String, message: String, link: String, url: String,
			agree: String, decline: String) -> bool:
		calls.append("dialog")
		var ok := title != "" and link != "" and link in message and url.begins_with("https://") \
				and agree != "" and decline != ""
		if not ok:
			calls.append("dialog-bad-args")
		return can_show_dialog


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		push_error("FAIL: " + msg)


func _ready() -> void:
	Settings.path = "user://test_gate_settings.cfg"
	Settings.reset_defaults()
	_test_other_builds_pass()
	_test_missing_plugin_blocks()
	_test_full_flow()
	_test_results()
	_test_cached_login_and_config()
	_test_screen()
	_test_native_consent()
	await _test_timeout()
	_test_debug_report()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("FAILURES: ", failures)
	get_tree().quit(1 if failures > 0 else 0)


func _gate(fake: FakeTapTap) -> Array:
	var g := StoreGate.new()
	add_child(g)
	g.required = true
	g.backend = fake
	var log := {"passed": 0, "quit": 0, "msg": ""}
	g.passed.connect(func() -> void: log.passed += 1)
	g.quit_requested.connect(func() -> void: log.quit += 1)
	g.state_changed.connect(func(_s: StoreGate.State, key: String) -> void: log.msg = key)
	return [g, log]


func _test_other_builds_pass() -> void:
	print("builds without TapTap pass at once")
	var g := StoreGate.new()
	add_child(g)
	g.required = false
	var n := [0]
	g.passed.connect(func() -> void: n[0] += 1)
	g.begin()
	check(g.state == StoreGate.State.PASSED and n[0] == 1, "passed straight away")
	check(not OS.has_feature("taptap"), "desktop/test runs are not the TapTap build")
	g.queue_free()


func _test_missing_plugin_blocks() -> void:
	print("a TapTap build without the plugin never lets the player in")
	var g := StoreGate.new()
	add_child(g)
	g.required = true
	var n := [0]
	g.passed.connect(func() -> void: n[0] += 1)
	g.begin()
	check(g.state == StoreGate.State.ERROR and n[0] == 0, "error, not passed")
	g.queue_free()


func _test_full_flow() -> void:
	print("consent -> login -> verification -> play, then a play-time block")
	Settings.reset_defaults()
	var fake := FakeTapTap.new()
	var r := _gate(fake)
	var g: StoreGate = r[0]
	var log: Dictionary = r[1]
	g.begin()
	check(g.state == StoreGate.State.CONSENT, "asks for privacy consent first")
	check(fake.calls.is_empty(), "TapSDK is not initialised before consent")
	g.agree()
	check(Settings.privacy_ok, "consent is remembered")
	check(fake.calls == ["init"], "TapSDK initialised after consent")
	check(g.state == StoreGate.State.LOGIN, "then asks for TapTap login")
	g.login()
	check(g.state == StoreGate.State.BUSY and "login" in fake.calls, "login started")
	fake.login_succeeded.emit("open-123")
	check("verify:open-123" in fake.calls, "verification uses the TapTap openId")
	check(log.passed == 0, "not passed while verifying")
	fake.compliance_result.emit(StoreGate.LOGIN_SUCCESS)
	check(g.state == StoreGate.State.PASSED and log.passed == 1, "passed after verification")
	fake.compliance_result.emit(StoreGate.DURATION_LIMIT)
	check(g.state == StoreGate.State.BLOCKED and log.msg == "GATE_DURATION", "play-time limit blocks mid-game")
	g.retry()
	check(fake.calls.count("verify:open-123") == 2, "retry checks again")
	fake.compliance_result.emit(StoreGate.LOGIN_SUCCESS)
	check(log.passed == 2, "passed again when the block lifts")
	g.decline()
	check(log.quit == 1, "declining the privacy policy asks to quit")
	g.queue_free()
	fake.free()


func _test_results() -> void:
	print("each compliance result")
	Settings.reset_defaults()
	Settings.privacy_ok = true
	var fake := FakeTapTap.new()
	fake.cached_id = "abc"
	var r := _gate(fake)
	var g: StoreGate = r[0]
	var log: Dictionary = r[1]
	g.begin()
	var cases := {
		StoreGate.PERIOD_RESTRICT: [StoreGate.State.BLOCKED, "GATE_PERIOD"],
		StoreGate.AGE_LIMIT: [StoreGate.State.BLOCKED, "GATE_AGE"],
		StoreGate.REAL_NAME_STOP: [StoreGate.State.ERROR, "GATE_REALNAME_STOP"],
		StoreGate.NETWORK_ERROR: [StoreGate.State.ERROR, "GATE_ERR_NETWORK"],
		4242: [StoreGate.State.ERROR, "GATE_ERR_NETWORK"],
	}
	for code: int in cases:
		fake.compliance_result.emit(code)
		check(g.state == cases[code][0] and log.msg == cases[code][1], "code %d -> %s" % [code, cases[code][1]])
	check(log.passed == 0, "none of them lets the player in")
	for code: int in [StoreGate.SWITCH_ACCOUNT, StoreGate.EXITED, StoreGate.TOKEN_EXPIRED]:
		fake.calls.clear()
		fake.compliance_result.emit(code)
		check(g.state == StoreGate.State.LOGIN and "logout" in fake.calls, "code %d -> log out, log in again" % code)
	g.retry()
	check(g.state == StoreGate.State.LOGIN, "after logout, retry goes back to login")
	fake.login_failed.emit("boom")
	check(g.state == StoreGate.State.LOGIN and log.msg == "GATE_LOGIN_FAILED", "login failure is shown")
	g.queue_free()
	fake.free()


func _test_cached_login_and_config() -> void:
	print("cached login, missing configuration")
	Settings.reset_defaults()
	Settings.privacy_ok = true
	var fake := FakeTapTap.new()
	fake.cached_id = "cached"
	var r := _gate(fake)
	var g: StoreGate = r[0]
	g.begin()
	check(fake.calls == ["init", "verify:cached"], "an earlier login goes straight to verification")
	g.queue_free()
	fake.free()

	var bad := FakeTapTap.new()
	bad.configured = false
	var r2 := _gate(bad)
	var g2: StoreGate = r2[0]
	var log2: Dictionary = r2[1]
	g2.begin()
	check(g2.state == StoreGate.State.ERROR and log2.msg == "GATE_ERR_CONFIG", "no Client ID -> configuration error")
	check(not "init" in bad.calls, "SDK not initialised without configuration")
	g2.queue_free()
	bad.free()


func _test_screen() -> void:
	print("gate screen")
	var s: GateScreen = GateScreenScene.instantiate()
	add_child(s)
	var got: Array[String] = []
	s.agree_pressed.connect(func() -> void: got.append("agree"))
	s.decline_pressed.connect(func() -> void: got.append("decline"))
	s.login_pressed.connect(func() -> void: got.append("login"))
	s.retry_pressed.connect(func() -> void: got.append("retry"))
	var primary: Button = s.get_node("%PrimaryBtn")
	var secondary: Button = s.get_node("%SecondaryBtn")
	s.show_state(StoreGate.State.CONSENT, "")
	check(s.visible and secondary.visible and primary.text == tr("GATE_AGREE"), "consent: agree and decline")
	primary.pressed.emit()
	secondary.pressed.emit()
	s.show_state(StoreGate.State.LOGIN, "")
	check(not secondary.visible and primary.text == tr("GATE_LOGIN"), "login button")
	primary.pressed.emit()
	s.show_state(StoreGate.State.BUSY, "GATE_VERIFYING")
	check(not primary.visible and (s.get_node("%Body") as Label).text == tr("GATE_VERIFYING"), "busy: message only")
	s.show_state(StoreGate.State.BLOCKED, "GATE_DURATION")
	primary.pressed.emit()
	check(got == ["agree", "decline", "login", "retry"], "taps reported as events: %s" % [got])
	s.show_state(StoreGate.State.PASSED, "")
	check(not s.visible, "hidden once the player may play")
	s.queue_free()


func _test_native_consent() -> void:
	print("native consent dialog (TapTap build)")
	Settings.reset_defaults()
	var fake := FakeTapTap.new()
	var r := _gate(fake)
	var g: StoreGate = r[0]
	var log: Dictionary = r[1]
	var d := NativeConsentDialog.new()
	d.backend = fake
	add_child(d)
	var s: GateScreen = GateScreenScene.instantiate()
	add_child(s)
	s.set_native_consent(d.available())
	d.agree_pressed.connect(g.agree)
	d.decline_pressed.connect(g.decline)
	g.state_changed.connect(s.show_state)
	g.state_changed.connect(d.show_state)
	g.begin()
	check(fake.calls == ["dialog"], "consent asked once, natively, before TapSDK starts: %s" % [fake.calls])
	var primary: Button = s.get_node("%PrimaryBtn")
	check(s.visible and not primary.visible and not (s.get_node("%SecondaryBtn") as Button).visible,
			"the card shows no consent buttons of its own")
	d.show_state(StoreGate.State.CONSENT, "")
	check(fake.calls.count("dialog") == 1, "not shown twice while open")
	fake.consent_answered.emit(true)
	check(Settings.privacy_ok and fake.calls.slice(1) == ["init"], "agree -> TapSDK initialised")
	check(g.state == StoreGate.State.LOGIN and primary.visible, "then the card asks for login")
	g.queue_free()
	d.queue_free()
	s.queue_free()

	Settings.reset_defaults()
	fake = FakeTapTap.new()
	r = _gate(fake)
	g = r[0]
	log = r[1]
	d = NativeConsentDialog.new()
	d.backend = fake
	add_child(d)
	d.decline_pressed.connect(g.decline)
	g.state_changed.connect(d.show_state)
	g.begin()
	fake.consent_answered.emit(false)
	check(log.quit == 1 and not "init" in fake.calls and not Settings.privacy_ok, "decline quits, TapSDK never starts")
	g.queue_free()
	d.queue_free()

	print("falls back to the card when the dialog cannot be shown")
	Settings.reset_defaults()
	fake = FakeTapTap.new()
	fake.can_show_dialog = false
	r = _gate(fake)
	g = r[0]
	d = NativeConsentDialog.new()
	d.backend = fake
	add_child(d)
	s = GateScreenScene.instantiate()
	add_child(s)
	s.set_native_consent(d.available())
	d.unavailable.connect(s.set_native_consent.bind(false))
	g.state_changed.connect(s.show_state)
	g.state_changed.connect(d.show_state)
	g.begin()
	check(not d.available() and (s.get_node("%PrimaryBtn") as Button).visible
			and (s.get_node("%PrimaryBtn") as Button).text == tr("GATE_AGREE"), "card shows agree / decline again")
	check(not "init" in fake.calls, "still no TapSDK before consent")
	g.queue_free()
	d.queue_free()
	s.queue_free()

	print("other builds have no native dialog")
	var plain := NativeConsentDialog.new()
	add_child(plain)
	check(not plain.available(), "no plugin -> not available")
	plain.show_state(StoreGate.State.CONSENT, "")  # must not crash
	plain.queue_free()


func _test_timeout() -> void:
	print("verification timeout")
	Settings.reset_defaults()
	Settings.privacy_ok = true
	var fake := FakeTapTap.new()
	fake.cached_id = "abc"
	var r := _gate(fake)
	var g: StoreGate = r[0]
	var log: Dictionary = r[1]
	g.verify_timeout = 0.05
	g.begin()
	await get_tree().create_timer(0.15).timeout
	check(g.state == StoreGate.State.ERROR and log.msg == "GATE_ERR_TIMEOUT", "no result -> timeout error with retry")
	fake.calls.clear()
	g.retry()
	check(fake.calls == ["verify:abc"], "retry asks again")
	fake.compliance_result.emit(StoreGate.LOGIN_SUCCESS)
	await get_tree().create_timer(0.15).timeout
	check(g.state == StoreGate.State.PASSED and log.passed == 1, "a result in time cancels the timeout")
	g.queue_free()
	fake.free()


func _test_debug_report() -> void:
	print("debug report and the hidden debug panel")
	Settings.reset_defaults()
	Settings.privacy_ok = true
	var fake := FakeTapTap.new()
	var r := _gate(fake)
	var g: StoreGate = r[0]
	g.begin()
	fake.login_failed.emit("bad signature")
	var report := g.debug_report()
	check("login failed: bad signature" in report and "state LOGIN" in report, "report lists what the gate saw")
	check(report.ends_with("FAKE LOGCAT"), "report ends with the plugin's logcat")
	for i in StoreGate.MAX_EVENTS + 20:
		g._note("x")
	check(g.events.size() == StoreGate.MAX_EVENTS, "event history is capped")
	g.queue_free()
	fake.free()

	var s: GateScreen = GateScreenScene.instantiate()
	add_child(s)
	var asked := [0]
	var copied: Array[String] = []
	s.debug_requested.connect(func() -> void: asked[0] += 1)
	s.debug_copy_pressed.connect(func(t: String) -> void: copied.append(t))
	var icon: Control = s.get_node("%Icon")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	for i in GateScreen.DEBUG_TAPS - 1:
		icon.gui_input.emit(tap)
	check(asked[0] == 0, "fewer taps do nothing")
	icon.gui_input.emit(tap)
	check(asked[0] == 1, "%d quick taps on the octopus ask for the log" % GateScreen.DEBUG_TAPS)
	s.show_debug("LOG TEXT")
	var panel: DebugLogPanel = s._debug
	check(panel.visible, "debug panel shown")
	panel._copy.pressed.emit()
	check(copied == ["LOG TEXT"], "copy reports the shown text")
	check(s.close_debug() and not panel.visible and not s.close_debug(), "back closes the panel first")
	s.queue_free()
