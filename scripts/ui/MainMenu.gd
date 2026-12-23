class_name MainMenu
extends Node3D
## Главное меню: живой 3D-фон (тот же двор и панелька, Сэм патрулирует вдалеке),
## Новая игра / Продолжить / Выбор сложности / Настройки / Галерея концовок / Авторы / Выход.

var _camera: Camera3D
var _camera_base_pos: Vector3 = Vector3(2.0, 2.35, 14.0)
var _time: float = 0.0
var _continue_btn: Button
var _status_label: Label
var _panels: Dictionary = {}
var _gallery_box: VBoxContainer
var _difficulty_btn: Button
var _hardcore_selected: bool = false


func _ready() -> void:
    randomize()
    # 3D-фон: весь мир как в игре.
    var world := WorldBuilder.new()
    add_child(world)
    world._build_all_once()
    _camera = Camera3D.new()
    _camera.name = "MenuCamera"
    _camera.position = _camera_base_pos
    _camera.rotation_degrees = Vector3(-4, -36, 0)
    _camera.fov = 58.0
    _camera.current = true
    add_child(_camera)
    _build_ui()
    _refresh_continue_state()
    call_deferred("_setup_background_sam")


func _setup_background_sam() -> void:
    var sam_scene_path := "res://scenes/enemies/sam.tscn"
    if not ResourceLoader.exists(sam_scene_path):
        return
    var sam := (load(sam_scene_path) as PackedScene).instantiate() as Node3D
    add_child(sam)
    if sam.has_method("setup_patrol"):
        sam.set("dormant", true)
        sam.call("setup_patrol", [100, 102, 136, 103, 137, 101], Vector3(6, 0, 2))


func _process(delta: float) -> void:
    _time += delta
    if _camera != null:
        _camera.position = _camera_base_pos + Vector3(sin(_time * 0.13) * 0.7, sin(_time * 0.21) * 0.25, cos(_time * 0.1) * 0.5)
        _camera.rotation_degrees = Vector3(-4 + sin(_time * 0.17) * 0.8, -36 + sin(_time * 0.11) * 1.6, 0)


func _refresh_continue_state() -> void:
    if _continue_btn == null:
        return
    _continue_btn.disabled = not SaveManager.has_save()
    if SaveManager.has_save():
        var data := SaveManager.load_game()
        if data.is_empty():
            _continue_btn.disabled = true
            _status_label.text = "Сохранение повреждено: " + SaveManager.last_error
        else:
            _status_label.text = "Найдено сохранение. Можно продолжить."


func _build_ui() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 5
    add_child(layer)
    var root := Control.new()
    root.set_anchors_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(root)

    var title_bg := PanelContainer.new()
    title_bg.position = Vector2(36, 30)
    title_bg.custom_minimum_size = Vector2(640, 0)
    title_bg.add_theme_stylebox_override("panel", _style(Color(0.03, 0.05, 0.09, 0.78), Color(0.45, 0.6, 0.8)))
    title_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var title_box := VBoxContainer.new()
    title_bg.add_child(title_box)
    var title := Label.new()
    title.text = "DDR5: СЭМ УЖЕ БЛИЗКО"
    title.add_theme_font_size_override("font_size", 44)
    title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
    title_box.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "PROJECT: ALTMAN_32GB · комедийный инди-хоррор про 32 гигабайта и честного курьера"
    subtitle.add_theme_font_size_override("font_size", 16)
    subtitle.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
    title_box.add_child(subtitle)
    var story := Label.new()
    story.text = "У тебя дома лежит DDR5 на 32 ГБ, а материнской платы нет.\nСэм обнаружил бесхозные мегагерцы за 30 километров.\nПродержись три минуты, встречай курьера и не дай памяти уехать в дата-центр."
    story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    story.custom_minimum_size = Vector2(620, 0)
    story.add_theme_font_size_override("font_size", 15)
    story.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95))
    title_box.add_child(story)
    root.add_child(title_bg)

    var menu_panel := PanelContainer.new()
    menu_panel.position = Vector2(36, 250)
    menu_panel.custom_minimum_size = Vector2(320, 0)
    menu_panel.add_theme_stylebox_override("panel", _style(Color(0.03, 0.05, 0.09, 0.85), Color(0.4, 0.52, 0.7)))
    var menu_box := VBoxContainer.new()
    menu_box.add_theme_constant_override("separation", 10)
    menu_panel.add_child(menu_box)
    root.add_child(menu_panel)

    var new_btn := _menu_button("Новая игра")
    new_btn.pressed.connect(_on_new_game_pressed)
    menu_box.add_child(new_btn)
    _continue_btn = _menu_button("Продолжить")
    _continue_btn.pressed.connect(_on_continue_pressed)
    menu_box.add_child(_continue_btn)
    _difficulty_btn = _menu_button("Сложность: Обычная")
    _difficulty_btn.pressed.connect(func() -> void:
        _hardcore_selected = not _hardcore_selected
        _difficulty_btn.text = "Сложность: Хардкор (дроны и инженеры)" if _hardcore_selected else "Сложность: Обычная"
        AudioManager.play_sfx("ui_click", -6.0)
    )
    menu_box.add_child(_difficulty_btn)
    var settings_btn := _menu_button("Настройки")
    settings_btn.pressed.connect(func() -> void: _show_panel("settings"))
    menu_box.add_child(settings_btn)
    var gallery_btn := _menu_button("Галерея концовок")
    gallery_btn.pressed.connect(func() -> void:
        _refresh_gallery()
        _show_panel("gallery")
    )
    menu_box.add_child(gallery_btn)
    var credits_btn := _menu_button("Авторы")
    credits_btn.pressed.connect(func() -> void: _show_panel("credits"))
    menu_box.add_child(credits_btn)
    var exit_btn := _menu_button("Выход")
    exit_btn.pressed.connect(func() -> void: get_tree().quit())
    menu_box.add_child(exit_btn)

    _status_label = Label.new()
    _status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _status_label.custom_minimum_size = Vector2(300, 0)
    _status_label.add_theme_font_size_override("font_size", 14)
    _status_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.55))
    menu_box.add_child(_status_label)

    var hint := Label.new()
    hint.text = "WASD · Shift бег · E действие · Tab телефон · I инвентарь · Esc пауза"
    hint.position = Vector2(36, 640)
    hint.add_theme_font_size_override("font_size", 15)
    hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9, 0.9))
    hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(hint)

    _build_panels(root)


func _style(bg: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = bg
    style.border_color = border
    style.set_border_width_all(2)
    style.set_corner_radius_all(10)
    style.content_margin_left = 16
    style.content_margin_right = 16
    style.content_margin_top = 12
    style.content_margin_bottom = 12
    return style


func _menu_button(text: String) -> Button:
    var btn := Button.new()
    btn.text = text
    btn.custom_minimum_size = Vector2(288, 46)
    btn.add_theme_font_size_override("font_size", 19)
    btn.pressed.connect(func() -> void: AudioManager.play_sfx("ui_click", -8.0))
    return btn


func _build_panels(root: Control) -> void:
    # Подтверждение новой игры.
    var confirm := _center_panel(root, Vector2(430, 210))
    var confirm_box := _panel_box(confirm)
    _add_panel_title(confirm_box, "Начать заново?")
    _add_panel_text(confirm_box, "Текущее сохранение будет удалено.")
    var confirm_row := HBoxContainer.new()
    confirm_row.alignment = BoxContainer.ALIGNMENT_CENTER
    var yes_btn := Button.new()
    yes_btn.text = "Да, новая игра"
    yes_btn.custom_minimum_size = Vector2(170, 42)
    yes_btn.pressed.connect(func() -> void: _show_panel(""))
    yes_btn.pressed.connect(func() -> void: _show_panel("difficulty"))
    confirm_row.add_child(yes_btn)
    var no_btn := Button.new()
    no_btn.text = "Отмена"
    no_btn.custom_minimum_size = Vector2(140, 42)
    no_btn.pressed.connect(func() -> void: _show_panel(""))
    confirm_row.add_child(no_btn)
    confirm_box.add_child(confirm_row)
    _panels["confirm"] = confirm

    # Выбор сложности.
    var difficulty := _center_panel(root, Vector2(560, 330))
    var diff_box := _panel_box(difficulty)
    _add_panel_title(diff_box, "Выбор сложности")
    _add_panel_text(diff_box, "Обычная: Сэм, двор, три минуты до курьера.\nХардкор: + дроны-пылесосы OpenAI у окон и инженеры в кожанках (глушилки GPS, попытка вскрыть дверь).")
    var normal_btn := _menu_button("Обычная игра")
    normal_btn.pressed.connect(func() -> void: _start_new_game(false))
    diff_box.add_child(normal_btn)
    var hard_btn := _menu_button("ХАРДКОР")
    hard_btn.custom_minimum_size = Vector2(288, 52)
    hard_btn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
    hard_btn.pressed.connect(func() -> void: _start_new_game(true))
    diff_box.add_child(hard_btn)
    var diff_close := _menu_button("Отмена")
    diff_close.pressed.connect(func() -> void: _show_panel(""))
    diff_box.add_child(diff_close)
    _panels["difficulty"] = difficulty

    # Настройки.
    var settings := SettingsUI.new()
    settings.set_anchors_preset(Control.PRESET_CENTER)
    settings.position = Vector2(-280, -300)
    settings.visible = false
    settings.close_requested.connect(func() -> void: _show_panel(""))
    root.add_child(settings)
    _panels["settings"] = settings

    # Галерея концовок.
    var gallery := _center_panel(root, Vector2(700, 470))
    var gallery_box := _panel_box(gallery)
    _add_panel_title(gallery_box, "Галерея концовок")
    _gallery_box = VBoxContainer.new()
    _gallery_box.add_theme_constant_override("separation", 12)
    gallery_box.add_child(_gallery_box)
    var gallery_close := _menu_button("Закрыть")
    gallery_close.pressed.connect(func() -> void: _show_panel(""))
    gallery_box.add_child(gallery_close)
    _panels["gallery"] = gallery

    # Авторы.
    var credits := _center_panel(root, Vector2(620, 420))
    var credits_box := _panel_box(credits)
    _add_panel_title(credits_box, "Авторы")
    _add_panel_text(credits_box, "PROJECT: ALTMAN_32GB\n\nLead Game Designer · Senior Godot Developer\nTechnical Director · 3D Environment Artist\nTechnical Artist · AI Programmer · Gameplay Programmer\nUI/UX Designer · Sound Designer · Level Designer\nQA Engineer · Performance Engineer\n\nСделано в Godot Engine 4.8 (Compatibility).\nВсе модели, текстуры и звуки процедурные.\nСэм не пострадал. Планшет — в луже.\n\nСпасибо бабушкам, коту и курьеру.")
    var credits_close := _menu_button("Хорошо")
    credits_close.pressed.connect(func() -> void: _show_panel(""))
    credits_box.add_child(credits_close)
    _panels["credits"] = credits


func _center_panel(parent: Control, panel_size: Vector2) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.set_anchors_preset(Control.PRESET_CENTER)
    panel.position = -panel_size * 0.5
    panel.custom_minimum_size = panel_size
    panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.06, 0.1, 0.97), Color(0.5, 0.62, 0.8)))
    panel.visible = false
    parent.add_child(panel)
    return panel


func _panel_box(panel: PanelContainer) -> VBoxContainer:
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 12)
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    panel.add_child(box)
    return box


func _add_panel_title(box: VBoxContainer, text: String) -> void:
    var label := Label.new()
    label.text = text
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 26)
    label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
    box.add_child(label)


func _add_panel_text(box: VBoxContainer, text: String) -> void:
    var label := Label.new()
    label.text = text
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 17)
    box.add_child(label)


func _show_panel(panel_name: String) -> void:
    for key in _panels.keys():
        (_panels[key] as Control).visible = key == panel_name
    AudioManager.play_sfx("ui_click", -10.0)


func _on_new_game_pressed() -> void:
    if SaveManager.has_save():
        _show_panel("confirm")
    else:
        _show_panel("difficulty")


func _on_continue_pressed() -> void:
    Engine.set_meta("new_game", false)
    get_tree().change_scene_to_file("res://scenes/main/game.tscn")


func _start_new_game(hardcore: bool) -> void:
    SaveManager.delete_save()
    Engine.set_meta("hardcore_mode", hardcore)
    Engine.set_meta("new_game", true)
    AudioManager.play_sfx("success", -4.0)
    get_tree().change_scene_to_file("res://scenes/main/game.tscn")


func _refresh_gallery() -> void:
    if _gallery_box == null:
        return
    for child in _gallery_box.get_children():
        child.queue_free()
    var ids := ["legalization", "training", "kcas", "token"]
    for ending_id in ids:
        var unlocked := SaveManager.is_ending_unlocked(ending_id)
        var label := Label.new()
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        label.custom_minimum_size = Vector2(660, 0)
        if unlocked:
            label.text = "✓ " + EndingScreen.get_title(ending_id).replace("\n", " — ")
            label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
        else:
            label.text = "✗ ??? — концовка не открыта (ищите подсказки в игре)"
            label.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65))
        label.add_theme_font_size_override("font_size", 16)
        _gallery_box.add_child(label)
