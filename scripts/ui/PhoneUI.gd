class_name PhoneUI
extends PanelContainer
## Телефон игрока (Tab): сообщения курьера, статус связи, GPS-карта района, выбор точки сброса.
## В хардкоре глушилки инженеров отключают GPS (GameManager передаёт gps_jammed).

signal drop_chosen(point_id: String)

var is_open: bool = false
var messages: Array[String] = []

var _msg_label: Label
var _status_label: Label
var _timer_label: Label
var _map: MapView


class MapView:
    extends Control
    var player_pos: Vector3 = Vector3.ZERO
    var sam_pos: Vector3 = Vector3.ZERO
    var courier_pos: Vector3 = Vector3.ZERO
    var drop_pos: Vector3 = Vector3.ZERO
    var show_sam: bool = true

    func _world_to_map(world: Vector3) -> Vector2:
        # Район: x -40..44, z -26..40 -> карта.
        var nx := clampf((world.x + 40.0) / 84.0, 0.0, 1.0)
        var nz := clampf((world.z + 26.0) / 66.0, 0.0, 1.0)
        return Vector2(nx * size.x, nz * size.y)

    func _draw() -> void:
        draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.1, 0.08))
        # Дом игрока.
        var house := Rect2(_world_to_map(Vector3(-20, 0, -20)), _world_to_map(Vector3(20, 0, -8)) - _world_to_map(Vector3(-20, 0, -20)))
        draw_rect(house, Color(0.35, 0.38, 0.45))
        draw_string(get_theme_default_font(), house.position + Vector2(4, 14), "ДОМ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.9, 0.9))
        # Гаражи.
        var garages := Rect2(_world_to_map(Vector3(27, 0, -4)), _world_to_map(Vector3(33, 0, 14)) - _world_to_map(Vector3(27, 0, -4)))
        draw_rect(garages, Color(0.3, 0.3, 0.32))
        draw_string(get_theme_default_font(), garages.position + Vector2(2, 12), "ГАРАЖИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.85, 0.85))
        _dot(drop_pos, Color(0.4, 1.0, 0.5), 7.0, "СБРОС")
        if show_sam:
            _dot(sam_pos, Color(1.0, 0.25, 0.2), 6.0, "СЭМ?")
        _dot(courier_pos, Color(1.0, 0.65, 0.2), 6.0, "")
        _dot(player_pos, Color(0.4, 0.8, 1.0), 7.0, "ТЫ")

    func _dot(world: Vector3, color: Color, radius: float, text: String) -> void:
        var p := _world_to_map(world)
        draw_circle(p, radius, color)
        draw_circle(p, radius * 0.45, Color.WHITE)
        if text != "":
            draw_string(get_theme_default_font(), p + Vector2(radius + 3, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)


func _ready() -> void:
    visible = false
    mouse_filter = Control.MOUSE_FILTER_STOP
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.05, 0.06, 0.08, 0.98)
    style.border_color = Color(0.35, 0.4, 0.5)
    style.set_border_width_all(3)
    style.set_corner_radius_all(18)
    style.content_margin_left = 16
    style.content_margin_right = 16
    style.content_margin_top = 14
    style.content_margin_bottom = 14
    add_theme_stylebox_override("panel", style)
    custom_minimum_size = Vector2(360, 640)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    add_child(vbox)

    var header := Label.new()
    header.text = "ALTMANPhone · район"
    header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    header.add_theme_font_size_override("font_size", 19)
    header.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
    vbox.add_child(header)

    _status_label = Label.new()
    _status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _status_label.add_theme_font_size_override("font_size", 15)
    vbox.add_child(_status_label)
    _timer_label = Label.new()
    _timer_label.add_theme_font_size_override("font_size", 17)
    _timer_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
    vbox.add_child(_timer_label)

    _map = MapView.new()
    _map.custom_minimum_size = Vector2(320, 170)
    _map.size_flags_vertical = Control.SIZE_EXPAND_FILL
    vbox.add_child(_map)

    var msg_title := Label.new()
    msg_title.text = "Сообщения курьера:"
    msg_title.add_theme_font_size_override("font_size", 16)
    msg_title.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
    vbox.add_child(msg_title)
    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(320, 150)
    vbox.add_child(scroll)
    _msg_label = Label.new()
    _msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _msg_label.add_theme_font_size_override("font_size", 15)
    scroll.add_child(_msg_label)

    var drop_label := Label.new()
    drop_label.text = "Точка сброса материнской платы:"
    drop_label.add_theme_font_size_override("font_size", 16)
    vbox.add_child(drop_label)
    var drop_row := HBoxContainer.new()
    drop_row.add_theme_constant_override("separation", 8)
    var garage_btn := Button.new()
    garage_btn.text = "За гаражами"
    garage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    garage_btn.pressed.connect(func() -> void: drop_chosen.emit("garage"))
    drop_row.add_child(garage_btn)
    var roof_btn := Button.new()
    roof_btn.text = "На крыше"
    roof_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    roof_btn.pressed.connect(func() -> void: drop_chosen.emit("roof"))
    drop_row.add_child(roof_btn)
    vbox.add_child(drop_row)

    var hint := Label.new()
    hint.text = "Tab — закрыть телефон"
    hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hint.add_theme_color_override("font_color", Color(0.6, 0.65, 0.72))
    vbox.add_child(hint)


func push_message(text: String) -> void:
    messages.append(text)
    _refresh_messages()


func _refresh_messages() -> void:
    if _msg_label == null:
        return
    var joined := ""
    for msg in messages:
        joined += "▸ " + msg + "\n\n"
    _msg_label.text = joined.strip_edges()


func set_phone_open(value: bool) -> void:
    is_open = value
    visible = value
    if value:
        _refresh_messages()
        queue_redraw()


func refresh_info(status_text: String, timer_text: String, player_pos: Vector3, sam_pos: Vector3, courier_pos: Vector3, drop_pos: Vector3, gps_jammed: bool) -> void:
    _status_label.text = status_text
    _timer_label.text = timer_text
    _map.player_pos = player_pos
    _map.sam_pos = sam_pos
    _map.courier_pos = courier_pos
    _map.drop_pos = drop_pos
    _map.show_sam = not gps_jammed
    _map.queue_redraw()
