extends CanvasLayer
## Сенсорное управление для Android: виртуальный джойстик слева, обзор пальцем
## справа и экранные кнопки (E, прыжок, присед, телефон, рюкзак, пауза).
## Создаётся игроком только на устройствах с сенсорным экраном; на ПК не виден
## и не влияет на управление. Когда открыто меню/телефон/инвентарь (input_enabled
## игрока выключен), слой скрывается и весь ввод уходит интерфейсу.

const STICK_RADIUS: float = 72.0
const LOOK_SENS_FACTOR: float = 1.7

var _player: Player = null
var _pad: Control = null
var _stick_base: TextureRect = null
var _stick_knob: TextureRect = null
var _buttons: Array[Button] = []
var _stick_id: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _look_id: int = -1
var _crouch_on: bool = false


func _ready() -> void:
    layer = 30
    _build_ui()


func setup(player: Player) -> void:
    _player = player
    _build_ui()
    _refresh_visibility(true)


func _process(_delta: float) -> void:
    _refresh_visibility(false)


func _refresh_visibility(force: bool) -> void:
    if _pad == null:
        return
    var active: bool = _player != null and _player.input_enabled
    if _pad.visible != active or force:
        _pad.visible = active
        if not active:
            _reset_touches()


func _reset_touches() -> void:
    _stick_id = -1
    _look_id = -1
    if _stick_base != null:
        _stick_base.visible = false
    if _stick_knob != null:
        _stick_knob.visible = false
    if _player != null:
        _player.set_touch_move(Vector2.ZERO)


# ---------------------------------------------------------------- построение UI
func _build_ui() -> void:
    if _pad != null:
        return
    _pad = Control.new()
    _pad.name = "Pad"
    _pad.set_anchors_preset(Control.PRESET_FULL_RECT)
    _pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_pad)

    var base_tex: Texture2D = _make_circle_texture(160, 0.30)
    var knob_tex: Texture2D = _make_circle_texture(80, 0.55)
    _stick_base = TextureRect.new()
    _stick_base.texture = base_tex
    _stick_base.custom_minimum_size = Vector2(160, 160)
    _stick_base.size = Vector2(160, 160)
    _stick_base.stretch_mode = TextureRect.STRETCH_SCALE
    _stick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _stick_base.visible = false
    _pad.add_child(_stick_base)
    _stick_knob = TextureRect.new()
    _stick_knob.texture = knob_tex
    _stick_knob.custom_minimum_size = Vector2(80, 80)
    _stick_knob.size = Vector2(80, 80)
    _stick_knob.stretch_mode = TextureRect.STRETCH_SCALE
    _stick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _stick_knob.visible = false
    _pad.add_child(_stick_knob)

    # Кнопки справа внизу: действие, прыжок, присед.
    _add_button("E", Vector2(1, 1), Vector2(-196, -336), Vector2(-56, -196), 30)
    _add_button("ПРЫЖОК", Vector2(1, 1), Vector2(-206, -486), Vector2(-46, -356), 20)
    _add_button("ПРИСЕД", Vector2(1, 1), Vector2(-356, -206), Vector2(-216, -86), 20, "crouch")
    # Верхние малые кнопки.
    _add_button("ТЕЛЕФОН", Vector2(1, 0), Vector2(-216, 84), Vector2(-106, 144), 16, "phone")
    _add_button("РЮКЗАК", Vector2(1, 0), Vector2(-336, 84), Vector2(-226, 144), 16, "inventory_panel")
    _add_button("ПАУЗА", Vector2(0, 0), Vector2(16, 150), Vector2(126, 206), 16, "pause_game")


func _add_button(text: String, anchors: Vector2, off_min: Vector2, off_max: Vector2, font_size: int, action: String = "interact") -> Button:
    var b := Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_NONE
    b.anchor_left = anchors.x
    b.anchor_top = anchors.y
    b.anchor_right = anchors.x
    b.anchor_bottom = anchors.y
    b.offset_left = off_min.x
    b.offset_top = off_min.y
    b.offset_right = off_max.x
    b.offset_bottom = off_max.y
    b.add_theme_font_size_override("font_size", font_size)
    b.modulate = Color(1, 1, 1, 0.85)
    b.set_meta("action", action)
    b.button_down.connect(_on_button_down.bind(b))
    b.button_up.connect(_on_button_up.bind(b))
    _pad.add_child(b)
    _buttons.append(b)
    return b


func _on_button_down(button: Button) -> void:
    var action: String = str(button.get_meta("action"))
    if action == "crouch":
        _crouch_on = not _crouch_on
        _send_action("crouch", _crouch_on)
        button.modulate = Color(1.0, 0.85, 0.4, 1.0) if _crouch_on else Color(1, 1, 1, 0.85)
        return
    _send_action(action, true)


func _on_button_up(button: Button) -> void:
    var action: String = str(button.get_meta("action"))
    if action == "crouch":
        return # присед — переключатель, отпускание кнопки его не снимает
    _send_action(action, false)


func _send_action(action: String, pressed: bool) -> void:
    var ev := InputEventAction.new()
    ev.action = action
    ev.pressed = pressed
    Input.parse_input_event(ev)


func _make_circle_texture(size_px: int, alpha: float) -> ImageTexture:
    var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
    var center := Vector2(size_px * 0.5, size_px * 0.5)
    var radius: float = size_px * 0.5
    for py in range(size_px):
        for px in range(size_px):
            if Vector2(px, py).distance_to(center) <= radius:
                img.set_pixel(px, py, Color(1, 1, 1, alpha))
    return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- ввод
func _input(event: InputEvent) -> void:
    if _player == null or not _player.input_enabled:
        return
    if event is InputEventScreenTouch:
        var touch := event as InputEventScreenTouch
        if touch.pressed:
            if _point_on_button(touch.position):
                return
            var viewport_width: float = get_viewport().get_visible_rect().size.x
            if touch.position.x < viewport_width * 0.45 and _stick_id == -1:
                _stick_id = touch.index
                _stick_origin = touch.position
                _update_stick_visuals(touch.position)
            elif _look_id == -1:
                _look_id = touch.index
            get_viewport().set_input_as_handled()
        else:
            if touch.index == _stick_id:
                _stick_id = -1
                _player.set_touch_move(Vector2.ZERO)
                _stick_base.visible = false
                _stick_knob.visible = false
                get_viewport().set_input_as_handled()
            elif touch.index == _look_id:
                _look_id = -1
                get_viewport().set_input_as_handled()
    elif event is InputEventScreenDrag:
        var drag := event as InputEventScreenDrag
        if drag.index == _stick_id:
            _update_stick_visuals(drag.position)
            get_viewport().set_input_as_handled()
        elif drag.index == _look_id:
            _player.apply_look_pixels(drag.relative)
            get_viewport().set_input_as_handled()
    elif event is InputEventMouseButton:
        # Эмулированная мышь от касаний: над кнопками не трогаем (GUI нажмёт кнопку),
        # в остальных местах глушим, чтобы касание не считалось кликом ЛКМ в игре.
        var mb := event as InputEventMouseButton
        if not _point_on_button(mb.position):
            get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion:
        # Мышь на сенсорном устройстве не захватывается: движение от пальца
        # обрабатывает обзор выше, дубли не нужны.
        get_viewport().set_input_as_handled()


func _update_stick_visuals(pos: Vector2) -> void:
    var offset: Vector2 = (pos - _stick_origin).limit_length(STICK_RADIUS)
    var stick_vec: Vector2 = offset / STICK_RADIUS
    if stick_vec.length() < 0.12:
        stick_vec = Vector2.ZERO
    _player.set_touch_move(stick_vec)
    _stick_base.visible = true
    _stick_knob.visible = true
    _stick_base.position = _stick_origin - _stick_base.size * 0.5
    _stick_knob.position = _stick_origin + offset - _stick_knob.size * 0.5


func _point_on_button(pos: Vector2) -> bool:
    for b: Button in _buttons:
        if b.visible and b.get_global_rect().has_point(pos):
            return true
    return false
