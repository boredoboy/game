class_name DebugPanel
extends PanelContainer
## Отладочная панель разработчика (F1). Доступна только в редакторе/debug-сборке
## или при запуске с аргументом --debug-tools — обычному игроку недоступна.

signal command_requested(command: String)
signal panel_opened
signal panel_closed

var tools_allowed: bool = false
var is_open: bool = false

var _info_label: Label
var _input: LineEdit


func _ready() -> void:
    tools_allowed = OS.is_debug_build() or OS.has_feature("editor") or OS.get_cmdline_user_args().has("debug-tools")
    visible = false
    mouse_filter = Control.MOUSE_FILTER_STOP
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.03, 0.05, 0.03, 0.94)
    style.border_color = Color(0.35, 0.9, 0.45)
    style.set_border_width_all(2)
    style.set_corner_radius_all(6)
    style.content_margin_left = 12
    style.content_margin_right = 12
    style.content_margin_top = 10
    style.content_margin_bottom = 10
    add_theme_stylebox_override("panel", style)
    custom_minimum_size = Vector2(430, 300)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 6)
    add_child(vbox)
    var title := Label.new()
    title.text = "DEBUG (только разработчик)"
    title.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6))
    title.add_theme_font_size_override("font_size", 16)
    vbox.add_child(title)
    _info_label = Label.new()
    _info_label.add_theme_font_size_override("font_size", 13)
    _info_label.text = "…"
    vbox.add_child(_info_label)
    var hint := Label.new()
    hint.text = "Команды: tp <место> · give <id> · chase · schiza 0 · skipcourier · freeze · ending1 · ending2 · ending3 · ending4 · resetall"
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint.custom_minimum_size = Vector2(400, 0)
    hint.add_theme_font_size_override("font_size", 12)
    hint.add_theme_color_override("font_color", Color(0.7, 0.85, 0.72))
    vbox.add_child(hint)
    _input = LineEdit.new()
    _input.placeholder_text = "команда + Enter (F1 — закрыть)"
    _input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _input.text_submitted.connect(func(text: String) -> void:
        command_requested.emit(text.strip_edges())
        _input.text = ""
    )
    vbox.add_child(_input)


func _unhandled_input(event: InputEvent) -> void:
    if not tools_allowed:
        return
    if event.is_action_pressed("debug_panel"):
        set_open(not is_open)
        get_viewport().set_input_as_handled()


func set_open(value: bool) -> void:
    if not tools_allowed:
        value = false
    is_open = value
    visible = value
    if value:
        panel_opened.emit()
        if _input != null:
            _input.grab_focus()
    else:
        panel_closed.emit()


func update_info(text: String) -> void:
    if _info_label != null:
        _info_label.text = text


func force_open_for_testing() -> void:
    tools_allowed = true
    set_open(true)
