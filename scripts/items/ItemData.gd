class_name ItemData
extends Resource
## Описание одного предмета игры. Ресурсы предметов лежат в res://resources/items/*.tres,
## а ItemDatabase умеет собирать те же определения кодом, если .tres отсутствует.

@export var item_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
## Визуальный тип 3D-модели при выпадении на землю и в руке игрока.
@export var mesh_kind: String = "box"
@export var color: Color = Color(0.8, 0.8, 0.8)
@export var stackable: bool = false
@export var max_stack: int = 1
@export var usable: bool = false
@export var mass: float = 0.4


func is_real_ddr5() -> bool:
    return item_id == "ddr5" or item_id == "shielded_ddr5"


func short_letter() -> String:
    if display_name.is_empty():
        return "?"
    return display_name.substr(0, 1).to_upper()
