class_name InventoryManager
extends Node
## Инвентарь на 5 слотов: подбор, перемещение, выбрасывание, использование, крафт.
## Слот — словарь {item_id: String, count: int, state: String}.
## state у DDR5: "" (обычная), "frozen" (в морозилке/оттаивает), "shielded_timer" не нужен —
## экранированная память оформлена отдельным предметом shielded_ddr5.

signal inventory_changed
signal item_used(item_id: String)
signal selection_changed(index: int)

const SLOT_COUNT: int = 5

var slots: Array = []
var selected_index: int = 0
var recipes: Array[RecipeData] = []


func _init() -> void:
    for i in SLOT_COUNT:
        slots.append({"item_id": "", "count": 0, "state": ""})
    _build_recipes()


func _build_recipes() -> void:
    recipes.clear()
    recipes.append(_recipe("fake_ddr5", {"ddr2": 1, "tape": 1},
        "DDR2 + изолента = фейковая DDR5 (15 секунд внимания Сэма)"))
    recipes.append(_recipe("shielded_ddr5", {"ddr5": 1, "foil": 1},
        "DDR5 + фольга = экранированная DDR5 (30 секунд невидимости)"))
    recipes.append(_recipe("hot_tea", {"tea": 1, "mug": 1},
        "Чай + кружка + кипяток из чайника = горячий чай (минус шиза)"))
    recipes.append(_recipe("hdd_decoy", {"hdd": 1, "cable": 1},
        "HDD + кабель = приманка GPT-6_WEIGHTS_FINAL.bin (20 секунд)"))


func _recipe(result_id: String, ingredients: Dictionary, description: String) -> RecipeData:
    var r := RecipeData.new()
    r.recipe_id = "recipe_" + result_id
    r.result_id = result_id
    r.ingredients = ingredients.duplicate()
    r.description = description
    return r


func get_slot(index: int) -> Dictionary:
    if index < 0 or index >= slots.size():
        return {}
    return slots[index]


func get_selected_slot() -> Dictionary:
    return get_slot(selected_index)


func selected_item_id() -> String:
    var s := get_selected_slot()
    return str(s.get("item_id", ""))


func count_item(item_id: String) -> int:
    var total := 0
    for s in slots:
        if str(s.get("item_id", "")) == item_id:
            total += int(s.get("count", 0))
    return total


func has_item(item_id: String, needed: int = 1) -> bool:
    return count_item(item_id) >= needed


func find_ddr5_location() -> Dictionary:
    ## Возвращает слот с настоящей DDR5 (для системы «запах мегагерц») или пустой словарь.
    for i in slots.size():
        var s: Dictionary = slots[i]
        var id := str(s.get("item_id", ""))
        if id == "ddr5" or id == "shielded_ddr5":
            var out: Dictionary = s.duplicate()
            out["slot_index"] = i
            return out
    return {}


func set_selected(index: int) -> void:
    var clamped := clampi(index, 0, SLOT_COUNT - 1)
    if clamped != selected_index:
        selected_index = clamped
        selection_changed.emit(selected_index)
        inventory_changed.emit()


func cycle_selection(step: int) -> void:
    var next := wrapi(selected_index + step, 0, SLOT_COUNT)
    set_selected(next)


func add_item(item_id: String, count: int = 1, state: String = "") -> int:
    ## Возвращает, сколько предметов НЕ поместилось.
    if item_id.is_empty() or count <= 0:
        return 0
    var data := ItemDatabase.get_item(item_id)
    var remaining := count
    if data != null and data.stackable:
        for s in slots:
            if remaining <= 0:
                break
            if str(s.get("item_id", "")) == item_id and str(s.get("state", "")) == state:
                var space := data.max_stack - int(s.get("count", 0))
                if space > 0:
                    var take := mini(space, remaining)
                    s["count"] = int(s.get("count", 0)) + take
                    remaining -= take
    if remaining > 0:
        for s in slots:
            if remaining <= 0:
                break
            if str(s.get("item_id", "")).is_empty():
                var take := remaining
                var cap := 1
                if data != null and data.stackable:
                    cap = data.max_stack
                take = mini(take, cap)
                s["item_id"] = item_id
                s["count"] = take
                s["state"] = state
                remaining -= take
    if remaining != count:
        inventory_changed.emit()
    return remaining


func remove_item(item_id: String, count: int = 1) -> bool:
    if count_item(item_id) < count:
        return false
    var left := count
    for s in slots:
        if left <= 0:
            break
        if str(s.get("item_id", "")) == item_id:
            var take := mini(left, int(s.get("count", 0)))
            s["count"] = int(s.get("count", 0)) - take
            left -= take
            if int(s.get("count", 0)) <= 0:
                s["item_id"] = ""
                s["count"] = 0
                s["state"] = ""
    inventory_changed.emit()
    return true


func take_selected(count: int = 1) -> Dictionary:
    ## Забирает предметы из выбранного слота (для выбрасывания на землю).
    var s := get_selected_slot()
    if s.is_empty() or str(s.get("item_id", "")).is_empty():
        return {}
    var take := mini(count, int(s.get("count", 0)))
    var result := {"item_id": str(s.get("item_id", "")), "count": take, "state": str(s.get("state", ""))}
    s["count"] = int(s.get("count", 0)) - take
    if int(s.get("count", 0)) <= 0:
        s["item_id"] = ""
        s["count"] = 0
        s["state"] = ""
    inventory_changed.emit()
    return result


func move_slot(from_index: int, to_index: int) -> void:
    if from_index == to_index:
        return
    if from_index < 0 or from_index >= slots.size() or to_index < 0 or to_index >= slots.size():
        return
    var tmp: Dictionary = slots[from_index]
    slots[from_index] = slots[to_index]
    slots[to_index] = tmp
    inventory_changed.emit()


func use_selected() -> bool:
    var s := get_selected_slot()
    var id := str(s.get("item_id", ""))
    if id.is_empty():
        return false
    var data := ItemDatabase.get_item(id)
    if data == null or not data.usable:
        return false
    item_used.emit(id)
    return true


func consume_selected_one() -> void:
    take_selected(1)


func set_selected_state(state: String) -> void:
    var s := get_selected_slot()
    if not s.is_empty():
        s["state"] = state
        inventory_changed.emit()


func can_craft(recipe: RecipeData) -> bool:
    if recipe == null:
        return false
    for item_id in recipe.ingredients.keys():
        if count_item(str(item_id)) < int(recipe.ingredients[item_id]):
            return false
    return true


func craft(recipe: RecipeData) -> bool:
    if not can_craft(recipe):
        return false
    for item_id in recipe.ingredients.keys():
        remove_item(str(item_id), int(recipe.ingredients[item_id]))
    var left := add_item(recipe.result_id, recipe.result_count)
    if left > 0:
        # Инвентарь переполнен: вернём ингредиенты, чтобы не терять предметы молча.
        for item_id in recipe.ingredients.keys():
            add_item(str(item_id), int(recipe.ingredients[item_id]))
        remove_item(recipe.result_id, recipe.result_count - left)
        inventory_changed.emit()
        return false
    inventory_changed.emit()
    return true


func serialize() -> Array:
    var out: Array = []
    for s in slots:
        out.append({
            "item_id": str(s.get("item_id", "")),
            "count": int(s.get("count", 0)),
            "state": str(s.get("state", "")),
        })
    return out


func deserialize(data: Array) -> void:
    for i in SLOT_COUNT:
        if i < data.size() and data[i] is Dictionary:
            var d: Dictionary = data[i]
            slots[i] = {
                "item_id": str(d.get("item_id", "")),
                "count": int(d.get("count", 0)),
                "state": str(d.get("state", "")),
            }
        else:
            slots[i] = {"item_id": "", "count": 0, "state": ""}
    inventory_changed.emit()
