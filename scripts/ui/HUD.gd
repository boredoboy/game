class_name HUD
extends CanvasLayer
## HUD: прицел, подсказка взаимодействия, цель квеста, шкалы запаха/шизы/выносливости,
## хотбар из 5 слотов, тосты, телефон, инвентарь, диалог, пауза и слой галлюцинаций.

signal resume_requested
signal save_requested
signal restart_requested
signal menu_requested
signal settings_toggled_pause

var phone: PhoneUI
var inventory_ui: InventoryUI
var dialogue: DialogueSystem
var debug_panel: DebugPanel
var pause_panel: PanelContainer
var settings_panel: SettingsUI

var _interact_panel: PanelContainer
var _interact_title: Label
var _interact_hint: Label
var _objective_label: Label
var _timer_label: Label
var _scent_bar: ProgressBar
var _scent_fill: StyleBoxFlat
var _schiza_bar: ProgressBar
var _stamina_bar: ProgressBar
var _hotbar_slots: Array[PanelContainer] = []
var _hotbar_labels: Array[Label] = []
var _toast_box: VBoxContainer
var _warning_label: Label
var _progress_panel: PanelContainer
var _progress_bar: ProgressBar
var _progress_label: Label
var _hallucination_rect: ColorRect
var _hallucination_mat: ShaderMaterial
var _hide_hint: Label
var _time_accum: float = 0.0
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    process_mode = Node.PROCESS_MODE_ALWAYS
    layer = 10
    _build_hallucination_layer()
    _build_crosshair_and_prompt()
    _build_top_bars()
    _build_hotbar()
    _build_toasts()
    _build_progress()
    _build_child_panels()
    _build_pause_menu()


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = bg
    style.border_color = border
    style.set_border_width_all(1)
    style.set_corner_radius_all(7)
    style.content_margin_left = 10
    style.content_margin_right = 10
    style.content_margin_top = 7
    style.content_margin_bottom = 7
    return style


func _bar(fill_color: Color, width: float, height: float) -> ProgressBar:
    var bar := ProgressBar.new()
    bar.min_value = 0.0
    bar.max_value = 100.0
    bar.value = 0.0
    bar.custom_minimum_size = Vector2(width, height)
    bar.show_percentage = false
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color(0.05, 0.06, 0.08, 0.85)
    bg.border_color = Color(0.4, 0.45, 0.55)
    bg.set_border_width_all(1)
    bg.set_corner_radius_all(4)
    bar.add_theme_stylebox_override("background", bg)
    var fill := StyleBoxFlat.new()
    fill.bg_color = fill_color
    fill.set_corner_radius_all(4)
    bar.add_theme_stylebox_override("fill", fill)
    if fill_color == Color(0.35, 0.8, 1.0):
        _scent_fill = fill
    return bar


func _build_hallucination_layer() -> void:
    _hallucination_rect = ColorRect.new()
    _hallucination_rect.name = "HallucinationLayer"
    _hallucination_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    _hallucination_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _hallucination_rect.color = Color.WHITE
    var shader_path := "res://shaders/hallucination.gdshader"
    if ResourceLoader.exists(shader_path):
        var shader := load(shader_path) as Shader
        if shader != null:
            _hallucination_mat = ShaderMaterial.new()
            _hallucination_mat.shader = shader
            _hallucination_mat.set_shader_parameter("intensity", 0.0)
            _hallucination_rect.material = _hallucination_mat
    _hallucination_rect.visible = false
    add_child(_hallucination_rect)


func set_hallucination_intensity(intensity: float, post_enabled: bool) -> void:
    var value := clampf(intensity, 0.0, 1.0)
    if not post_enabled:
        value = 0.0
    _hallucination_rect.visible = value > 0.01
    if _hallucination_mat != null:
        _hallucination_mat.set_shader_parameter("intensity", value)


func _build_crosshair_and_prompt() -> void:
    var cross := ColorRect.new()
    cross.color = Color(1, 1, 1, 0.85)
    cross.custom_minimum_size = Vector2(5, 5)
    cross.size = Vector2(5, 5)
    cross.set_anchors_preset(Control.PRESET_CENTER)
    cross.position = Vector2(-2, -2)
    cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(cross)

    _interact_panel = PanelContainer.new()
    _interact_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _interact_panel.position = Vector2(-230, -150)
    _interact_panel.custom_minimum_size = Vector2(460, 54)
    _interact_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.88), Color(0.55, 0.65, 0.8)))
    _interact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var vbox := VBoxContainer.new()
    _interact_panel.add_child(vbox)
    _interact_title = Label.new()
    _interact_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _interact_title.add_theme_font_size_override("font_size", 19)
    _interact_title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
    vbox.add_child(_interact_title)
    var hint := Label.new()
    hint.name = "Hint"
    _interact_hint = hint
    hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hint.add_theme_font_size_override("font_size", 14)
    hint.add_theme_color_override("font_color", Color(0.72, 0.8, 0.9))
    vbox.add_child(hint)
    _interact_panel.visible = false
    add_child(_interact_panel)


func _build_top_bars() -> void:
    var objective_panel := PanelContainer.new()
    objective_panel.position = Vector2(14, 12)
    objective_panel.custom_minimum_size = Vector2(470, 0)
    objective_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.8), Color(0.4, 0.48, 0.62)))
    objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var ov := VBoxContainer.new()
    objective_panel.add_child(ov)
    _objective_label = Label.new()
    _objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _objective_label.custom_minimum_size = Vector2(450, 0)
    _objective_label.add_theme_font_size_override("font_size", 16)
    _objective_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
    ov.add_child(_objective_label)
    _timer_label = Label.new()
    _timer_label.add_theme_font_size_override("font_size", 14)
    _timer_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45))
    ov.add_child(_timer_label)
    add_child(objective_panel)

    var bars_panel := PanelContainer.new()
    bars_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    bars_panel.position = Vector2(-268, 12)
    bars_panel.custom_minimum_size = Vector2(254, 0)
    bars_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.8), Color(0.4, 0.48, 0.62)))
    bars_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var bv := VBoxContainer.new()
    bv.add_theme_constant_override("separation", 4)
    bars_panel.add_child(bv)
    var scent_title := Label.new()
    scent_title.text = "Запах мегагерц (DDR5)"
    scent_title.add_theme_font_size_override("font_size", 14)
    scent_title.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0))
    bv.add_child(scent_title)
    _scent_bar = _bar(Color(0.35, 0.8, 1.0), 230, 15)
    bv.add_child(_scent_bar)
    var schiza_title := Label.new()
    schiza_title.text = "Шизофрениометр"
    schiza_title.add_theme_font_size_override("font_size", 14)
    schiza_title.add_theme_color_override("font_color", Color(0.85, 0.6, 1.0))
    bv.add_child(schiza_title)
    _schiza_bar = _bar(Color(0.72, 0.42, 1.0), 230, 13)
    bv.add_child(_schiza_bar)
    _stamina_bar = _bar(Color(0.5, 0.95, 0.55), 230, 10)
    _stamina_bar.value = 100.0
    bv.add_child(_stamina_bar)
    add_child(bars_panel)

    _warning_label = Label.new()
    _warning_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _warning_label.position = Vector2(-220, 16)
    _warning_label.size = Vector2(440, 34)
    _warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _warning_label.add_theme_font_size_override("font_size", 24)
    _warning_label.visible = false
    _warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_warning_label)


func _build_hotbar() -> void:
    var box := HBoxContainer.new()
    box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    box.position = Vector2(-190, -78)
    box.add_theme_constant_override("separation", 7)
    box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    for i in 5:
        var slot_panel := PanelContainer.new()
        slot_panel.custom_minimum_size = Vector2(68, 62)
        slot_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.82), Color(0.35, 0.42, 0.55)))
        var vbox := VBoxContainer.new()
        slot_panel.add_child(vbox)
        var num := Label.new()
        num.text = str(i + 1)
        num.add_theme_font_size_override("font_size", 11)
        num.add_theme_color_override("font_color", Color(0.6, 0.7, 0.85))
        vbox.add_child(num)
        var item_label := Label.new()
        item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        item_label.add_theme_font_size_override("font_size", 13)
        item_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
        item_label.text = "—"
        item_label.custom_minimum_size = Vector2(62, 34)
        item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        vbox.add_child(item_label)
        box.add_child(slot_panel)
        _hotbar_slots.append(slot_panel)
        _hotbar_labels.append(item_label)
    add_child(box)


func _build_toasts() -> void:
    _toast_box = VBoxContainer.new()
    _toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
    _toast_box.position = Vector2(-300, 62)
    _toast_box.custom_minimum_size = Vector2(600, 0)
    _toast_box.add_theme_constant_override("separation", 6)
    _toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
    _toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_toast_box)


func show_toast(text: String, duration: float = 4.5, accent: Color = Color(1.0, 0.85, 0.55)) -> void:
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.9), accent.darkened(0.25)))
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var label := Label.new()
    label.text = text
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.custom_minimum_size = Vector2(580, 0)
    label.add_theme_font_size_override("font_size", 17)
    label.add_theme_color_override("font_color", Color(0.97, 0.97, 0.99))
    panel.add_child(label)
    _toast_box.add_child(panel)
    var tween := create_tween()
    panel.modulate.a = 0.0
    tween.tween_property(panel, "modulate:a", 1.0, 0.25)
    tween.tween_interval(duration)
    tween.tween_property(panel, "modulate:a", 0.0, 0.5)
    tween.tween_callback(panel.queue_free)


func _build_progress() -> void:
    _progress_panel = PanelContainer.new()
    _progress_panel.set_anchors_preset(Control.PRESET_CENTER)
    _progress_panel.position = Vector2(-170, 70)
    _progress_panel.custom_minimum_size = Vector2(340, 64)
    _progress_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.9), Color(0.55, 0.7, 0.9)))
    _progress_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 5)
    _progress_panel.add_child(vbox)
    _progress_label = Label.new()
    _progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _progress_label.add_theme_font_size_override("font_size", 16)
    vbox.add_child(_progress_label)
    _progress_bar = _bar(Color(0.45, 0.9, 1.0), 310, 14)
    vbox.add_child(_progress_bar)
    _progress_panel.visible = false
    add_child(_progress_panel)

    _hide_hint = Label.new()
    _hide_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    _hide_hint.position = Vector2(-260, -215)
    _hide_hint.size = Vector2(520, 30)
    _hide_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _hide_hint.add_theme_font_size_override("font_size", 17)
    _hide_hint.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
    _hide_hint.text = "Ты в укрытии. ПКМ — задержать дыхание · E — выйти"
    _hide_hint.visible = false
    _hide_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_hide_hint)


func _build_child_panels() -> void:
    phone = PhoneUI.new()
    phone.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
    phone.position = Vector2(-392, -320)
    add_child(phone)

    inventory_ui = InventoryUI.new()
    inventory_ui.set_anchors_preset(Control.PRESET_CENTER)
    inventory_ui.position = Vector2(-310, -270)
    add_child(inventory_ui)

    dialogue = DialogueSystem.new()
    dialogue.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    dialogue.position = Vector2(-340, -330)
    dialogue.custom_minimum_size = Vector2(680, 0)
    add_child(dialogue)

    debug_panel = DebugPanel.new()
    debug_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
    debug_panel.position = Vector2(14, 120)
    add_child(debug_panel)


func _build_pause_menu() -> void:
    pause_panel = PanelContainer.new()
    pause_panel.set_anchors_preset(Control.PRESET_CENTER)
    pause_panel.position = Vector2(-190, -230)
    pause_panel.custom_minimum_size = Vector2(380, 460)
    pause_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.09, 0.97), Color(0.5, 0.6, 0.75)))
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 12)
    pause_panel.add_child(vbox)
    var title := Label.new()
    title.text = "ПАУЗА"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 30)
    title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
    vbox.add_child(title)
    var resume_btn := _pause_button("Продолжить")
    resume_btn.pressed.connect(func() -> void: resume_requested.emit())
    vbox.add_child(resume_btn)
    var save_btn := _pause_button("Сохранить игру")
    save_btn.pressed.connect(func() -> void: save_requested.emit())
    vbox.add_child(save_btn)
    var settings_btn := _pause_button("Настройки")
    settings_btn.pressed.connect(func() -> void: settings_toggled_pause.emit())
    vbox.add_child(settings_btn)
    var restart_btn := _pause_button("Начать заново")
    restart_btn.pressed.connect(func() -> void: restart_requested.emit())
    vbox.add_child(restart_btn)
    var menu_btn := _pause_button("В главное меню")
    menu_btn.pressed.connect(func() -> void: menu_requested.emit())
    vbox.add_child(menu_btn)
    var note := Label.new()
    note.text = "DDR5: Сэм уже близко\nПроект ALTMAN_32GB"
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    note.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
    vbox.add_child(note)
    pause_panel.visible = false
    add_child(pause_panel)

    settings_panel = SettingsUI.new()
    settings_panel.set_anchors_preset(Control.PRESET_CENTER)
    settings_panel.position = Vector2(-280, -300)
    settings_panel.visible = false
    settings_panel.close_requested.connect(func() -> void:
        settings_panel.visible = false
    )
    add_child(settings_panel)


func _pause_button(text: String) -> Button:
    var btn := Button.new()
    btn.text = text
    btn.custom_minimum_size = Vector2(320, 46)
    btn.add_theme_font_size_override("font_size", 19)
    return btn


func set_pause_open(value: bool) -> void:
    pause_panel.visible = value
    if not value:
        settings_panel.visible = false


func set_interact_prompt(title: String, hint: String) -> void:
    if title.is_empty():
        _interact_panel.visible = false
        return
    _interact_panel.visible = true
    _interact_title.text = "[ E ]  " + title
    if _interact_hint != null:
        _interact_hint.text = hint


func set_objective(text: String, timer_text: String) -> void:
    _objective_label.text = text
    _timer_label.text = timer_text


func update_bars(scent: float, schiza: float, stamina_fraction: float, sam_state_name: String, awareness: float) -> void:
    _scent_bar.value = scent
    if _scent_fill != null:
        _scent_fill.bg_color = Color(0.35, 0.8, 1.0).lerp(Color(1.0, 0.25, 0.2), clampf(scent / 100.0, 0.0, 1.0))
    _schiza_bar.value = schiza
    _stamina_bar.value = stamina_fraction * 100.0
    if sam_state_name == "CHASE":
        _warning_label.visible = true
        _warning_label.text = "ОН ЗА ТОБОЙ!"
        _warning_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15))
    elif awareness >= 45.0:
        _warning_label.visible = true
        _warning_label.text = "Сэм что-то заметил…"
        _warning_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
    elif sam_state_name == "INVESTIGATE" or sam_state_name == "SEARCH":
        _warning_label.visible = true
        _warning_label.text = "Сэм рядом. Тихо."
        _warning_label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
    else:
        _warning_label.visible = false


func set_progress(label_text: String, fraction: float) -> void:
    if fraction < 0.0:
        _progress_panel.visible = false
        return
    _progress_panel.visible = true
    _progress_label.text = label_text
    _progress_bar.value = clampf(fraction, 0.0, 1.0) * 100.0


func set_hidden_ui(value: bool) -> void:
    _hide_hint.visible = value


func refresh_hotbar(inv: InventoryManager) -> void:
    if inv == null:
        return
    for i in _hotbar_labels.size():
        var slot: Dictionary = inv.slots[i]
        var item_id := str(slot.get("item_id", ""))
        if item_id.is_empty():
            _hotbar_labels[i].text = "—"
        else:
            var data := ItemDatabase.get_item(item_id)
            var nm := data.display_name if data != null else item_id
            if nm.length() > 16:
                nm = nm.substr(0, 15) + "…"
            var cnt_txt := ""
            if int(slot.get("count", 1)) > 1:
                cnt_txt = " ×%d" % int(slot.get("count", 1))
            var frozen := " ❄" if str(slot.get("state", "")) == "frozen" else ""
            _hotbar_labels[i].text = nm + cnt_txt + frozen
        var border_color := Color(1.0, 0.85, 0.4) if i == inv.selected_index else Color(0.35, 0.42, 0.55)
        var bg := Color(0.12, 0.11, 0.05, 0.92) if i == inv.selected_index else Color(0.04, 0.05, 0.08, 0.82)
        _hotbar_slots[i].add_theme_stylebox_override("panel", _panel_style(bg, border_color))
