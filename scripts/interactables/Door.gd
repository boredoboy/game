class_name Door
extends Node3D
## Дверь на петле (Node3D-пивот): панель, статичное тело, ручка, интерактивная зона.
## Плавно открывается/закрывается, умеет быть запертой. Движение сообщает GameManager
## сигналом door_moved — тот играет скрип и эмитит шум для Сэма.

signal door_moved(door: Door, is_open_now: bool)
signal door_locked_attempt(door: Door)

var is_open: bool = false
var locked: bool = false
var door_id: String = "door"
var _pivot: Node3D
var _target_angle: float = 0.0
var _open_angle_deg: float = 100.0


func setup(p_door_id: String, width: float, height: float, panel_color: Color, open_positive: bool = true, p_locked: bool = false, handle_side: int = 1) -> void:
    door_id = p_door_id
    locked = p_locked
    _open_angle_deg = 100.0 if open_positive else -100.0
    name = "Door_" + p_door_id
    _pivot = Node3D.new()
    _pivot.name = "Pivot"
    add_child(_pivot)

    var body := StaticBody3D.new()
    body.name = "PanelBody"
    body.collision_layer = 1
    body.collision_mask = 0
    _pivot.add_child(body)

    var panel_mat := StandardMaterial3D.new()
    panel_mat.albedo_color = panel_color
    panel_mat.roughness = 0.75
    var panel := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(width, height, 0.06)
    bm.material = panel_mat
    panel.mesh = bm
    panel.position = Vector3(width * 0.5, height * 0.5, 0)
    panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    body.add_child(panel)

    var inset := MeshInstance3D.new()
    var inset_mesh := BoxMesh.new()
    inset_mesh.size = Vector3(width * 0.62, height * 0.55, 0.015)
    var inset_mat := StandardMaterial3D.new()
    inset_mat.albedo_color = panel_color.darkened(0.22)
    inset_mat.roughness = 0.85
    inset_mesh.material = inset_mat
    inset.mesh = inset_mesh
    inset.position = Vector3(width * 0.5, height * 0.55, 0.038)
    body.add_child(inset)

    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(width, height, 0.1)
    shape.shape = box_shape
    shape.position = Vector3(width * 0.5, height * 0.5, 0)
    body.add_child(shape)

    var handle_mat := StandardMaterial3D.new()
    handle_mat.albedo_color = Color(0.65, 0.62, 0.55)
    handle_mat.metallic = 0.8
    handle_mat.roughness = 0.35
    var handle := MeshInstance3D.new()
    var hm := BoxMesh.new()
    hm.size = Vector3(0.16, 0.025, 0.03)
    hm.material = handle_mat
    handle.mesh = hm
    handle.position = Vector3((width - 0.14) * float(handle_side > 0) + 0.07, 1.02, 0.07)
    if handle_side < 0:
        handle.position.x = 0.14
    body.add_child(handle)

    var area := InteractableObject.new()
    area.name = "Interactable"
    area.interaction_id = "door:" + p_door_id
    area.prompt_title = "Открыть дверь"
    var area_shape := CollisionShape3D.new()
    var area_box := BoxShape3D.new()
    area_box.size = Vector3(width + 0.5, height, 0.7)
    area_shape.shape = area_box
    area_shape.position = Vector3(width * 0.5, height * 0.5, 0)
    area.add_child(area_shape)
    _pivot.add_child(area)


func _process(delta: float) -> void:
    if _pivot == null:
        return
    var target := deg_to_rad(_open_angle_deg) if is_open else 0.0
    _pivot.rotation.y = lerpf(_pivot.rotation.y, target, clampf(delta * 5.0, 0.0, 1.0))


func set_open(value: bool, emit_signal: bool = true) -> void:
    if locked and value and not is_open:
        door_locked_attempt.emit(self)
        return
    if is_open == value:
        return
    is_open = value
    door_moved.emit(self, is_open)


func toggle_by_player() -> bool:
    if locked and not is_open:
        door_locked_attempt.emit(self)
        return false
    set_open(not is_open)
    return true


func get_interactable() -> InteractableObject:
    if _pivot == null:
        return null
    return _pivot.get_node_or_null("Interactable") as InteractableObject
