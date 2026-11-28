class_name Hud
extends VBoxContainer
## Top of the screen: title, mode switch, mute / settings, score bar, turn pill, undo / restart.
## A pure view: it emits signals and Main pushes state into it. Layout lives in scenes/ui/hud.tscn.

signal mode_picked(mode: GameTypes.Mode)
signal mute_pressed
signal settings_pressed
signal undo_pressed
signal restart_pressed

@onready var _brand: Label = %Brand
@onready var _tag: Control = %Tag
@onready var _pvp: Button = %PvpBtn
@onready var _ai: Button = %AiBtn
@onready var _mute_glyph: IconGlyph = %MuteGlyph
@onready var _red_n: Label = %RedN
@onready var _blue_n: Label = %BlueN
@onready var _red_lbl: Label = %RedLbl
@onready var _blue_lbl: Label = %BlueLbl
@onready var _bar: ScoreBar = %Bar
@onready var _pill: PanelContainer = %Pill
@onready var _turn_icon: OctoIcon = %TurnIcon
@onready var _turn_lbl: Label = %TurnLbl
@onready var _undo: Button = %UndoBtn
@onready var _restart: Button = %RestartBtn

var _pill_sb: StyleBoxFlat
var _thinking := ""  ## base text while the AI thinks; the dots are animated
var _think_t := 0.0


func _ready() -> void:
	# own copy of the pill style so its border can follow the turn colour
	_pill_sb = (_pill.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	_pill.add_theme_stylebox_override("panel", _pill_sb)
	_pvp.pressed.connect(func() -> void: mode_picked.emit(GameTypes.Mode.TWO_PLAYER))
	_ai.pressed.connect(func() -> void: mode_picked.emit(GameTypes.Mode.VS_AI))
	%MuteBtn.pressed.connect(mute_pressed.emit)
	%SettingsBtn.pressed.connect(settings_pressed.emit)
	_undo.pressed.connect(undo_pressed.emit)
	_restart.pressed.connect(restart_pressed.emit)


func _process(delta: float) -> void:
	if _thinking != "":
		_think_t += delta
		_turn_lbl.text = _thinking + ".".repeat(1 + int(_think_t * 3.0) % 3)


func set_scores(red: int, blue: int, red_label: String, blue_label: String) -> void:
	_red_n.text = str(red)
	_blue_n.text = str(blue)
	_red_lbl.text = red_label
	_blue_lbl.text = blue_label
	_bar.ratio = 0.5 if red + blue == 0 else float(red) / float(red + blue)


## player colours the pill; with `thinking` the text gets animated dots.
func set_turn(player: int, text: String, nervous := false, thinking := false) -> void:
	_pill_sb.border_color = OctoArt.BODY[player]
	_pill_sb.shadow_color = OctoArt.GLOW[player]
	_turn_icon.player = player
	_turn_icon.nervous = nervous
	if thinking:
		if _thinking != text:
			_think_t = 0.0
		_thinking = text
		_turn_lbl.text = text + "."
	else:
		_thinking = ""
		_turn_lbl.text = text


## `locked` greys out the controls that don't apply during the tutorial.
func set_controls(undo_enabled: bool, locked: bool) -> void:
	_undo.disabled = not undo_enabled
	_restart.disabled = locked
	_pvp.disabled = locked
	_ai.disabled = locked


func set_mode(mode: GameTypes.Mode) -> void:
	_pvp.set_pressed_no_signal(mode == GameTypes.Mode.TWO_PLAYER)
	_ai.set_pressed_no_signal(mode == GameTypes.Mode.VS_AI)


func set_muted(muted: bool) -> void:
	_mute_glyph.kind = "muted" if muted else "sound"


## The English title is longer, so the tag is hidden and the title shrinks a little.
func set_lang(lang: String) -> void:
	_tag.visible = lang == "zh"
	_brand.add_theme_font_size_override("font_size", 54 if lang == "zh" else 48)
