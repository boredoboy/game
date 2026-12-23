class_name DialogueSystem
extends PanelContainer
## Диалоговая система: реплики и выборы игрока. Используется бабушками, курьером и сюжетом.
## Варианты передаются словарями {id, label}; выбор уходит сигналом choice_selected.

signal choice_selected(choice_id: String)
signal dialogue_closed

var is_open: bool = false

var _speaker_label: Label
var _text_label: Label
var _choices_box: VBoxContainer
var _next_button: Button
var _lines: Array[String] = []
var _line_index: int = 0
var _choices: Array = []
var _done_signal_pending: bool = false


func _ready() -> void:
    visible = false
    mouse_filter = Control.MOUSE_FILTER_STOP
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.05, 0.06, 0.09, 0.95)
    style.border_color = Color(0.45, 0.55, 0.7)
    style.set_border_width_all(2)
    style.set_corner_radius_all(10)
    style.content_margin_left = 18
    style.content_margin_right = 18
    style.content_margin_top = 14
    style.content_margin_bottom = 14
    add_theme_stylebox_override("panel", style)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    add_child(vbox)
    _speaker_label = Label.new()
    _speaker_label.add_theme_font_size_override("font_size", 20)
    _speaker_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.5))
    vbox.add_child(_speaker_label)
    _text_label = Label.new()
    _text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _text_label.custom_minimum_size = Vector2(620, 64)
    _text_label.add_theme_font_size_override("font_size", 18)
    _text_label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97))
    vbox.add_child(_text_label)
    _choices_box = VBoxContainer.new()
    _choices_box.add_theme_constant_override("separation", 8)
    vbox.add_child(_choices_box)
    _next_button = Button.new()
    _next_button.text = "Далее ▸"
    _next_button.visible = false
    _next_button.pressed.connect(_advance_line)
    vbox.add_child(_next_button)


func show_text(speaker: String, text: String, choices: Array) -> void:
    _lines = [text]
    _choices = choices.duplicate()
    _line_index = 0
    _speaker_label.text = speaker
    is_open = true
    visible = true
    _refresh_current()


## Полный диалог: сначала реплики кнопкой «Далее», потом выборы.
func start_dialogue(speaker: String, lines: Array, choices: Array) -> void:
    _lines.clear()
    for line in lines:
        _lines.append(str(line))
    if _lines.is_empty():
        _lines.append("...")
    _choices = choices.duplicate()
    _line_index = 0
    _speaker_label.text = speaker
    is_open = true
    visible = true
    _refresh_current()


func _refresh_current() -> void:
    for child in _choices_box.get_children():
        child.queue_free()
    _text_label.text = _lines[clampi(_line_index, 0, _lines.size() - 1)] if not _lines.is_empty() else ""
    var has_more_lines := _line_index < _lines.size() - 1
    _next_button.visible = has_more_lines
    if not has_more_lines:
        for choice in _choices:
            if choice is Dictionary:
                var d: Dictionary = choice
                var btn := Button.new()
                btn.text = str(d.get("label", "..."))
                btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
                btn.add_theme_font_size_override("font_size", 17)
                var choice_id := str(d.get("id", ""))
                btn.pressed.connect(func() -> void: _emit_choice(choice_id))
                _choices_box.add_child(btn)


func _advance_line() -> void:
    if _line_index < _lines.size() - 1:
        _line_index += 1
        _refresh_current()


func _emit_choice(choice_id: String) -> void:
    close_dialogue()
    choice_selected.emit(choice_id)


func close_dialogue() -> void:
    if not is_open:
        return
    is_open = false
    visible = false
    dialogue_closed.emit()
