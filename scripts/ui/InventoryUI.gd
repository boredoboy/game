class_name InventoryUI
extends PanelContainer
## Полный инвентарь (I): слоты, описание выбранного предмета, использование/выброс, крафт.
## Клик по слоту выбирает его, второй клик по другому слоту меняет предметы местами.

signal use_requested
signal drop_requested
signal craft_requested(recipe: RecipeData)
signal slot_selected(index: int)
signal slots_swapped(from_index: int, to_index: int)

var is_open: bool = false

var _slots_box: VBoxContainer
var _detail_label: Label
var _craft_box: VBoxContainer
var _inv_ref: InventoryManager
var _pending_slot: int = -1


func _ready() -> void:
    visible = false
    mouse_filter = Control.MOUSE_FILTER_STOP
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.05, 0.06, 0.09, 0.97)
    style.border_color = Color(0.42, 0.52, 0.68)
    style.set_border_width_all(2)
    style.set_corner_radius_all(10)
    style.content_margin_left = 18
    style.content_margin_right = 18
    style.content_margin_top = 14
    style.content_margin_bottom = 14
    add_theme_stylebox_override("panel", style)
    custom_minimum_size = Vector2(620, 540)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    add_child(vbox)
    var title := Label.new()
    title.text = "ИНВЕНТАРЬ  (I — закрыть, G — выбросить выбранное)"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 21)
    title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
    vbox.add_child(title)
    _slots_box = VBoxContainer.new()
    _slots_box.add_theme_constant_override("separation", 6)
    vbox.add_child(_slots_box)
    _detail_label = Label.new()
    _detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _detail_label.custom_minimum_size = Vector2(580, 58)
    _detail_label.add_theme_font_size_override("font_size", 16)
    vbox.add_child(_detail_label)
    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation", 10)
    var use_btn := Button.new()
    use_btn.text = "Использовать (ЛКМ)"
    use_btn.pressed.connect(func() -> void: use_requested.emit())
    actions.add_child(use_btn)
    var drop_btn := Button.new()
    drop_btn.text = "Выбросить (G)"
    drop_btn.pressed.connect(func() -> void: drop_requested.emit())
    actions.add_child(drop_btn)
    vbox.add_child(actions)
    var craft_title := Label.new()
    craft_title.text = "Крафт:"
    craft_title.add_theme_font_size_override("font_size", 18)
    craft_title.add_theme_color_override("font_color", Color(0.65, 0.9, 1.0))
    vbox.add_child(craft_title)
    _craft_box = VBoxContainer.new()
    _craft_box.add_theme_constant_override("separation", 6)
    vbox.add_child(_craft_box)


func set_inventory_open(value: bool) -> void:
    is_open = value
    visible = value
    if value and _inv_ref != null:
        refresh(_inv_ref)


func refresh(inv: InventoryManager) -> void:
    _inv_ref = inv
    if _slots_box == null:
        return
    for child in _slots_box.get_children():
        child.queue_free()
    for child in _craft_box.get_children():
        child.queue_free()
    for i in inv.slots.size():
        var slot: Dictionary = inv.slots[i]
        var item_id := str(slot.get("item_id", ""))
        var btn := Button.new()
        btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
        btn.add_theme_font_size_override("font_size", 16)
        if item_id.is_empty():
            btn.text = "%d. — пусто —" % (i + 1)
            btn.modulate = Color(0.65, 0.68, 0.72)
        else:
            var data := ItemDatabase.get_item(item_id)
            var nm := data.display_name if data != null else item_id
            var cnt := int(slot.get("count", 1))
            var state_txt := ""
            if str(slot.get("state", "")) == "frozen":
                state_txt = " [заморожена]"
            btn.text = "%d. %s ×%d%s%s" % [i + 1, nm, cnt, state_txt, "  ◀ выбран" if i == inv.selected_index else ""]
            if i == inv.selected_index:
                btn.modulate = Color(1.15, 1.1, 0.85)
        var pressed_index := i
        btn.pressed.connect(func() -> void: _on_slot_button(pressed_index))
        _slots_box.add_child(btn)
    var sel := inv.get_selected_slot()
    var sel_id := str(sel.get("item_id", ""))
    if sel_id.is_empty():
        _detail_label.text = "Выбери слот кликом. Колесо мыши и клавиши 1–5 переключают слоты в игре."
    else:
        var data2 := ItemDatabase.get_item(sel_id)
        if data2 != null:
            var frozen_note := "\nЗаморожена! Перед установкой отогрей её в руках (E у ПК запустит отогрев, или используй ЛКМ)."
            if str(sel.get("state", "")) == "frozen":
                _detail_label.text = data2.description + frozen_note
            else:
                _detail_label.text = data2.description
    for recipe in inv.recipes:
        var craft_btn := Button.new()
        craft_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
        craft_btn.add_theme_font_size_override("font_size", 15)
        var can := inv.can_craft(recipe)
        craft_btn.text = ("▸ " if can else "· ") + recipe.description
        craft_btn.disabled = not can
        var rec := recipe
        craft_btn.pressed.connect(func() -> void: craft_requested.emit(rec))
        _craft_box.add_child(craft_btn)


func _on_slot_button(index: int) -> void:
    if _pending_slot >= 0 and _pending_slot != index:
        slots_swapped.emit(_pending_slot, index)
        _pending_slot = -1
        return
    _pending_slot = index
    slot_selected.emit(index)
