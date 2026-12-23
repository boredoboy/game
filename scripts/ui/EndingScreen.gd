class_name EndingScreen
extends Control
## Экран концовки: отдельная сцена (scenes/ui/ending_screen.tscn), четыре финала игры.
## Данные концовок используются и в галерее главного меню.

signal restart_requested
signal menu_requested

const ENDINGS: Dictionary = {
    "legalization": {
        "title": "КОНЦОВКА 1\n«Легализация мегагерц»",
        "accent": Color(0.3, 0.9, 0.5),
        "bg": Color(0.03, 0.1, 0.06),
        "text": "Система запускается с первого раза. DDR5 6000+ МГц уходит в слот, вентиляторы гудят, на экране — рабочий стол.\n\nРадар Сэма сходит с ума: сигнал тонет в шуме запущенного железа. Лысый человек с планшетом смотрит на пустой двор, роняет планшет в лужу и убегает к чёрному электрокару.\n\nМегагерцы легализованы. Ты и твой компьютер — снова дома.",
        "flair": "BOOT OK · DDR5 32GB ONLINE",
    },
    "training": {
        "title": "КОНЦОВКА 2\n«Обучение завершено»",
        "accent": Color(0.45, 0.75, 1.0),
        "bg": Color(0.03, 0.06, 0.13),
        "text": "Сэм хватает тебя за рукав ровно на границе света подъездной лампы.\n\n«Спасибо за вклад в развитие нейросетей», — говорит он и забирает память. Вечером ты видишь репортаж: новый дата-центр OpenAI гремит вентиляторами, а на планшете Сэма светится график обучения.\n\nТвои 6000 МГц теперь внутри. Ты — снаружи. И это тоже результат.",
        "flair": "TRAINING COMPLETE · LOSS = 0.0001",
    },
    "kcas": {
        "title": "КОНЦОВКА 3\n«Блок питания KCAS»",
        "accent": Color(1.0, 0.55, 0.2),
        "bg": Color(0.13, 0.05, 0.02),
        "text": "Три раза ты подсунул Сэму фейковую DDR2 в изоленте. Три раза он изучал её с видом человека, которому только что продали воздух.\n\nНа четвёртый он молча оставил у твоей двери коробку: «БП KCAS 300W. Надёжно. Германия».\n\nТы вставляешь его в системный блок и нажимаешь кнопку. Комната вспыхивает. Это было последнее, что ты успел подумать про мегагерцы.",
        "flair": "KCAS 300W · ВНИМАНИЕ: НЕ ВКЛЮЧАТЬ",
    },
    "token": {
        "title": "КОНЦОВКА 4 (СЕКРЕТНАЯ)\n«Ты и есть токен»",
        "accent": Color(0.85, 0.6, 1.0),
        "bg": Color(0.08, 0.03, 0.13),
        "text": "Экран заполняется знакомыми символами. Звенят вентиляторы, которых нет. Шёпот из вентиляции наконец складывается в понятную фразу:\n\n«Осталось одна итерация».\n\nТы хотел спрятать мегагерцы от радара. Вместо этого радар нашёл тебя — и ты стал частью сети. Токен за токеном.",
        "flair": "token_∞ · token_∞ · token_∞",
    },
}


var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    set_anchors_preset(Control.PRESET_FULL_RECT)
    _sync_viewport_size()
    if get_viewport() != null and not get_viewport().size_changed.is_connected(_sync_viewport_size):
        get_viewport().size_changed.connect(_sync_viewport_size)
    _build_ui()


func _sync_viewport_size() -> void:
    # A Control parented beneath CanvasLayer/Node3D may otherwise retain a zero rect;
    # explicitly size the final card to the viewport so its opaque background and layout render.
    if get_viewport() != null:
        size = get_viewport().get_visible_rect().size


var _title_label: Label
var _body_label: Label
var _stats_label: Label
var _flair_label: Label
var _bg_rect: ColorRect
var _flash_rect: ColorRect


func _build_ui() -> void:
    _bg_rect = ColorRect.new()
    _bg_rect.color = Color(0.02, 0.03, 0.05)
    _bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(_bg_rect)
    _flash_rect = ColorRect.new()
    _flash_rect.color = Color(1, 0.85, 0.6)
    _flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    _flash_rect.modulate.a = 0.0
    _flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_flash_rect)

    var center := VBoxContainer.new()
    center.set_anchors_preset(Control.PRESET_CENTER)
    center.position = Vector2(-360, -250)
    center.size = Vector2(720, 500)
    center.add_theme_constant_override("separation", 18)
    add_child(center)

    _flair_label = _make_label("", 20, Color(0.7, 0.85, 1.0))
    _flair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(_flair_label)
    _title_label = _make_label("ФИНАЛ", 42, Color.WHITE)
    _title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(_title_label)
    _body_label = _make_label("", 19, Color(0.92, 0.93, 0.95))
    _body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _body_label.custom_minimum_size = Vector2(700, 240)
    center.add_child(_body_label)
    _stats_label = _make_label("", 16, Color(0.75, 0.8, 0.85))
    _stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(_stats_label)

    var buttons := HBoxContainer.new()
    buttons.alignment = BoxContainer.ALIGNMENT_CENTER
    buttons.add_theme_constant_override("separation", 16)
    center.add_child(buttons)
    var restart_btn := _make_button("Играть снова")
    restart_btn.pressed.connect(func() -> void: restart_requested.emit())
    buttons.add_child(restart_btn)
    var menu_btn := _make_button("В главное меню")
    menu_btn.pressed.connect(func() -> void: menu_requested.emit())
    buttons.add_child(menu_btn)


func _make_label(text: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    return label


func _make_button(text: String) -> Button:
    var btn := Button.new()
    btn.text = text
    btn.custom_minimum_size = Vector2(210, 48)
    btn.add_theme_font_size_override("font_size", 19)
    return btn


func show_ending(ending_id: String, stats_text: String = "") -> void:
    _ensure_built()
    var data: Dictionary = ENDINGS.get(ending_id, ENDINGS["legalization"])
    visible = true
    _bg_rect.color = data.get("bg", Color(0.02, 0.03, 0.05))
    _title_label.text = str(data.get("title", "ФИНАЛ"))
    _title_label.add_theme_color_override("font_color", data.get("accent", Color.WHITE))
    _body_label.text = str(data.get("text", ""))
    _flair_label.text = str(data.get("flair", ""))
    _flair_label.add_theme_color_override("font_color", data.get("accent", Color.WHITE))
    _stats_label.text = stats_text
    if ending_id == "kcas":
        _flash_rect.modulate.a = 0.95
        var tween := create_tween()
        tween.tween_property(_flash_rect, "modulate:a", 0.0, 1.4)
    elif ending_id == "token":
        var tween2 := create_tween()
        tween2.tween_property(_flair_label, "modulate:a", 0.25, 1.2).from(1.0)


static func get_title(ending_id: String) -> String:
    var data: Dictionary = ENDINGS.get(ending_id, {})
    return str(data.get("title", ending_id))


static func get_description(ending_id: String) -> String:
    var data: Dictionary = ENDINGS.get(ending_id, {})
    return str(data.get("text", ""))
