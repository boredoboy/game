class_name SettingsUI
extends PanelContainer
## Панель настроек (главное меню и пауза): графика, звук, управление.
## Применяет настройки через автозагрузку Settings и сохраняет их между запусками.

signal settings_applied
signal close_requested

var _quality_opt: OptionButton
var _resolution_opt: OptionButton
var _shadow_opt: OptionButton
var _fps_opt: OptionButton
var _fullscreen_check: CheckBox
var _vsync_check: CheckBox
var _post_check: CheckBox
var _vol_sliders: Dictionary = {}
var _sens_slider: HSlider
var _sens_value: Label
var _fov_slider: HSlider
var _fov_value: Label


var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.06, 0.07, 0.1, 0.97)
    style.border_color = Color(0.4, 0.5, 0.65)
    style.set_border_width_all(2)
    style.set_corner_radius_all(10)
    style.content_margin_left = 20
    style.content_margin_right = 20
    style.content_margin_top = 16
    style.content_margin_bottom = 16
    add_theme_stylebox_override("panel", style)
    custom_minimum_size = Vector2(560, 560)

    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(520, 520)
    add_child(scroll)
    var vbox := VBoxContainer.new()
    vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    vbox.add_theme_constant_override("separation", 10)
    scroll.add_child(vbox)

    vbox.add_child(_heading("НАСТРОЙКИ"))
    vbox.add_child(_section("Графика"))
    _quality_opt = _option_row(vbox, "Качество графики", ["Очень низкое", "Низкое", "Среднее", "Высокое"])
    _resolution_opt = _option_row(vbox, "Разрешение окна", ["1280×720", "1600×900", "1920×1080"])
    _shadow_opt = _option_row(vbox, "Качество теней", ["Выкл", "Низкое", "Среднее", "Высокое"])
    _fps_opt = _option_row(vbox, "Ограничение FPS", ["Без ограничения", "30", "60", "120"])
    _fullscreen_check = _check_row(vbox, "Полноэкранный режим")
    _vsync_check = _check_row(vbox, "Вертикальная синхронизация (VSync)")
    _post_check = _check_row(vbox, "Постобработка галлюцинаций (шейдер)")

    vbox.add_child(_section("Звук"))
    _add_volume_row(vbox, "Общая громкость", "master")
    _add_volume_row(vbox, "Музыка", "music")
    _add_volume_row(vbox, "Эффекты", "sfx")
    _add_volume_row(vbox, "Окружение", "ambience")
    _add_volume_row(vbox, "Голос", "voice")

    vbox.add_child(_section("Управление"))
    var sens_row := HBoxContainer.new()
    sens_row.add_child(_row_label("Чувствительность мыши"))
    _sens_slider = HSlider.new()
    _sens_slider.min_value = 0.0006
    _sens_slider.max_value = 0.005
    _sens_slider.step = 0.0001
    _sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _sens_slider.value_changed.connect(func(v: float) -> void: _sens_value.text = "%.4f" % v)
    sens_row.add_child(_sens_slider)
    _sens_value = Label.new()
    _sens_value.custom_minimum_size = Vector2(70, 0)
    sens_row.add_child(_sens_value)
    vbox.add_child(sens_row)

    var fov_row := HBoxContainer.new()
    fov_row.add_child(_row_label("Поле зрения (FOV 65–110)"))
    _fov_slider = HSlider.new()
    _fov_slider.min_value = 65.0
    _fov_slider.max_value = 110.0
    _fov_slider.step = 1.0
    _fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _fov_slider.value_changed.connect(func(v: float) -> void: _fov_value.text = "%d°" % int(v))
    fov_row.add_child(_fov_slider)
    _fov_value = Label.new()
    _fov_value.custom_minimum_size = Vector2(70, 0)
    fov_row.add_child(_fov_value)
    vbox.add_child(fov_row)

    var hint := Label.new()
    hint.text = "Клавиши: WASD — движение, Shift — бег, Ctrl — присесть, E — действие,\nG — выбросить, Tab — телефон, I — инвентарь, 1–5 / колесо — слоты, Esc — пауза."
    hint.add_theme_font_size_override("font_size", 14)
    hint.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
    vbox.add_child(hint)

    var buttons := HBoxContainer.new()
    buttons.alignment = BoxContainer.ALIGNMENT_CENTER
    buttons.add_theme_constant_override("separation", 12)
    var apply_btn := Button.new()
    apply_btn.text = "Применить"
    apply_btn.custom_minimum_size = Vector2(170, 42)
    apply_btn.pressed.connect(apply_from_ui)
    buttons.add_child(apply_btn)
    var reset_btn := Button.new()
    reset_btn.text = "Сбросить"
    reset_btn.custom_minimum_size = Vector2(150, 42)
    reset_btn.pressed.connect(reset_defaults)
    buttons.add_child(reset_btn)
    var close_btn := Button.new()
    close_btn.text = "Закрыть"
    close_btn.custom_minimum_size = Vector2(150, 42)
    close_btn.pressed.connect(func() -> void: close_requested.emit())
    buttons.add_child(close_btn)
    vbox.add_child(buttons)

    refresh_from_settings()


func _heading(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 26)
    label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
    return label


func _section(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", 19)
    label.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0))
    return label


func _row_label(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.custom_minimum_size = Vector2(235, 0)
    label.add_theme_font_size_override("font_size", 16)
    return label


func _option_row(parent: Container, label_text: String, items: Array) -> OptionButton:
    var row := HBoxContainer.new()
    row.add_child(_row_label(label_text))
    var opt := OptionButton.new()
    opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for item in items:
        opt.add_item(str(item))
    row.add_child(opt)
    parent.add_child(row)
    return opt


func _check_row(parent: Container, label_text: String) -> CheckBox:
    var check := CheckBox.new()
    check.text = label_text
    check.add_theme_font_size_override("font_size", 16)
    parent.add_child(check)
    return check


func _add_volume_row(parent: Container, label_text: String, key_name: String) -> void:
    var row := HBoxContainer.new()
    row.add_child(_row_label(label_text))
    var slider := HSlider.new()
    slider.min_value = 0.0
    slider.max_value = 1.0
    slider.step = 0.01
    slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var value_label := Label.new()
    value_label.custom_minimum_size = Vector2(52, 0)
    value_label.text = "90%"
    slider.value_changed.connect(func(v: float) -> void: value_label.text = "%d%%" % int(v * 100.0))
    row.add_child(slider)
    row.add_child(value_label)
    parent.add_child(row)
    _vol_sliders[key_name] = slider
    _vol_sliders[key_name + "_label"] = value_label


func _select_by_text(opt: OptionButton, text: String) -> void:
    for i in opt.item_count:
        if opt.get_item_text(i) == text:
            opt.select(i)
            return
    opt.select(0)


func refresh_from_settings() -> void:
    if not _built:
        _ensure_built()
    if not has_node("/root/Settings"):
        return
    var s: Node = get_node("/root/Settings")
    var q := str(s.get("quality_preset"))
    _quality_opt.select(0 if q == "very_low" else 1 if q == "low" else 3 if q == "high" else 2)
    var res := str(s.get("window_resolution")).replace("x", "×")
    _select_by_text(_resolution_opt, res)
    var sh := str(s.get("shadow_quality"))
    _shadow_opt.select(0 if sh == "off" else 1 if sh == "low" else 3 if sh == "high" else 2)
    var fps := int(s.get("fps_limit"))
    _fps_opt.select(0 if fps == 0 else 1 if fps == 30 else 3 if fps == 120 else 2)
    _fullscreen_check.button_pressed = bool(s.get("fullscreen"))
    _vsync_check.button_pressed = bool(s.get("vsync"))
    _post_check.button_pressed = bool(s.get("post_process_enabled"))
    _set_volume("master", float(s.get("master_volume")))
    _set_volume("music", float(s.get("music_volume")))
    _set_volume("sfx", float(s.get("sfx_volume")))
    _set_volume("ambience", float(s.get("ambience_volume")))
    _set_volume("voice", float(s.get("voice_volume")))
    _sens_slider.value = float(s.get("mouse_sensitivity"))
    _fov_slider.value = float(s.get("fov"))


func _set_volume(key_name: String, value: float) -> void:
    var slider := _vol_sliders.get(key_name, null) as HSlider
    if slider != null:
        slider.value = value


func apply_from_ui() -> void:
    if not has_node("/root/Settings"):
        return
    var s: Node = get_node("/root/Settings")
    var qualities := ["very_low", "low", "medium", "high"]
    s.set("quality_preset", qualities[clampi(_quality_opt.selected, 0, 3)])
    var res_text := _resolution_opt.get_item_text(_resolution_opt.selected).replace("×", "x")
    s.set("window_resolution", res_text)
    var shadows := ["off", "low", "medium", "high"]
    s.set("shadow_quality", shadows[clampi(_shadow_opt.selected, 0, 3)])
    var fps_values := [0, 30, 60, 120]
    s.set("fps_limit", fps_values[clampi(_fps_opt.selected, 0, 3)])
    s.set("fullscreen", _fullscreen_check.button_pressed)
    s.set("vsync", _vsync_check.button_pressed)
    s.set("post_process_enabled", _post_check.button_pressed)
    s.set("master_volume", float((_vol_sliders["master"] as HSlider).value))
    s.set("music_volume", float((_vol_sliders["music"] as HSlider).value))
    s.set("sfx_volume", float((_vol_sliders["sfx"] as HSlider).value))
    s.set("ambience_volume", float((_vol_sliders["ambience"] as HSlider).value))
    s.set("voice_volume", float((_vol_sliders["voice"] as HSlider).value))
    s.set("mouse_sensitivity", _sens_slider.value)
    s.set("fov", _fov_slider.value)
    if s.has_method("apply_settings"):
        s.call("apply_settings")
    settings_applied.emit()


func reset_defaults() -> void:
    if not has_node("/root/Settings"):
        return
    var s: Node = get_node("/root/Settings")
    s.set("mouse_sensitivity", 0.0022)
    s.set("fov", 75.0)
    s.set("master_volume", 0.9)
    s.set("music_volume", 0.7)
    s.set("sfx_volume", 0.9)
    s.set("ambience_volume", 0.7)
    s.set("voice_volume", 0.9)
    s.set("quality_preset", "medium")
    s.set("fullscreen", false)
    s.set("vsync", true)
    s.set("post_process_enabled", true)
    s.set("fps_limit", 0)
    s.set("shadow_quality", "medium")
    s.set("window_resolution", "1280x720")
    if s.has_method("apply_settings"):
        s.call("apply_settings")
    refresh_from_settings()
    settings_applied.emit()
