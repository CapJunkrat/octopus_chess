class_name ConfirmDialog
extends Control
## A question card with two answers (e.g. "pick Hard before beating Medium?"). The caller passes
## all text and what to do on each answer. The cancel answer is the highlighted one.
## The callbacks belong to this one question: an answer may open the next question at once.

@onready var _icon: OctoIcon = %Icon
@onready var _title: Label = %Title
@onready var _body: Label = %Body

var _on_confirm := Callable()
var _on_cancel := Callable()


func _ready() -> void:
	%ConfirmBtn.pressed.connect(func() -> void: _answer(true))
	%CancelBtn.pressed.connect(cancel)


func open(title: String, body: String, confirm_text: String, cancel_text: String,
		on_confirm := Callable(), on_cancel := Callable(), pose := "charged") -> void:
	_icon.pose = pose
	_title.text = title
	_body.text = body
	%ConfirmBtn.text = confirm_text
	%CancelBtn.text = cancel_text
	_on_confirm = on_confirm
	_on_cancel = on_cancel
	show()


## Back button or the cancel answer.
func cancel() -> void:
	_answer(false)


func _answer(yes: bool) -> void:
	var cb := _on_confirm if yes else _on_cancel
	_on_confirm = Callable()
	_on_cancel = Callable()
	hide()
	if cb.is_valid():
		cb.call()
