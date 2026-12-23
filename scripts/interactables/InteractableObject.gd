class_name InteractableObject
extends Area3D
## Единый компонент взаимодействия. Любой интерактивный объект — Area3D с этим скриптом:
## игрок смотрит RayCast3D, HUD показывает prompt_title/prompt_hint, по E GameManager
## получает сигнал interacted и выполняет действие по interaction_id.

signal interacted(interactable: InteractableObject)

@export var interaction_id: String = ""
@export var prompt_title: String = "Взаимодействие"
@export var prompt_hint: String = ""
@export var interaction_enabled: bool = true

var custom_prompt: String = ""
var custom_hint: String = ""


func _init() -> void:
    collision_layer = 4 # слой 3 «Interactable»
    collision_mask = 0
    monitoring = false
    monitorable = true
    add_to_group("interactables")


func _ready() -> void:
    collision_layer = 4 # слой 3 «Interactable»
    collision_mask = 0
    monitoring = false
    monitorable = true
    add_to_group("interactables")


func get_prompt_title() -> String:
    if custom_prompt != "":
        return custom_prompt
    return prompt_title


func get_prompt_hint() -> String:
    if custom_hint != "":
        return custom_hint
    return prompt_hint


func set_custom_prompt(title: String, hint: String = "") -> void:
    custom_prompt = title
    custom_hint = hint


func clear_custom_prompt() -> void:
    custom_prompt = ""
    custom_hint = ""


func trigger_interaction() -> bool:
    if not interaction_enabled:
        return false
    interacted.emit(self)
    return true
