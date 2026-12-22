class_name CourierNPC
extends Node3D
## Курьер у точки сброса: стоит с телефоном, машет игроку. Появляется после оплаты —
## до этого в точке только фургон/дроны и предупреждение по телефону.

var courier_present: bool = false

var _time: float = 0.0
var _head: Node3D
var _arm_r: Node3D
var _arm_l: Node3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    add_to_group("courier_npc")
    var parts := CharacterFactory.build_humanoid({
        "skin": Color(0.76, 0.55, 0.42),
        "clothes": Color(0.75, 0.45, 0.12),
        "pants": Color(0.15, 0.16, 0.2),
        "hat": "cap",
        "backpack_color": Color(0.75, 0.45, 0.12),
    })
    var visual := parts["root"] as Node3D
    add_child(visual)
    _head = parts["head"] as Node3D
    _arm_r = parts["arm_r"] as Node3D
    _arm_l = parts["arm_l"] as Node3D
    if _arm_r != null:
        _arm_r.rotation_degrees = Vector3(-55, 0, -6)
        var phone := MeshInstance3D.new()
        var pm := BoxMesh.new()
        pm.size = Vector3(0.07, 0.14, 0.012)
        pm.material = CharacterFactory.emissive_mat(Color(0.65, 0.85, 1.0), 1.2)
        phone.mesh = pm
        phone.position = Vector3(0, -0.62, 0.02)
        phone.rotation_degrees = Vector3(35, 0, 0)
        _arm_r.add_child(phone)

    var area := InteractableObject.new()
    area.name = "Interactable"
    area.interaction_id = "courier"
    area.prompt_title = "Курьер"
    area.prompt_hint = "E — поговорить"
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.55
    capsule.height = 1.9
    shape.shape = capsule
    shape.position.y = 0.95
    area.add_child(shape)
    add_child(area)


func set_present(value: bool, pos: Vector3, yaw_degrees: float) -> void:
    _ensure_built()
    courier_present = value
    visible = value
    global_position = pos
    rotation.y = deg_to_rad(yaw_degrees)


var _player_ref: Node3D


func _process(delta: float) -> void:
    _time += delta
    if not courier_present:
        return
    if _player_ref == null:
        var p := get_tree().get_first_node_in_group("player")
        if p != null:
            _player_ref = p as Node3D
    if _head != null:
        _head.rotation.x = lerpf(_head.rotation.x, 0.28, clampf(delta * 5.0, 0.0, 1.0))
        if _player_ref != null:
            var to_player := _player_ref.global_position - global_position
            if to_player.length() < 6.0:
                var target_yaw := atan2(-to_player.x, -to_player.z)
                rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 4.0, 0.0, 1.0))
                _head.rotation.x = 0.05
    if _arm_l != null:
        _arm_l.rotation_degrees = Vector3(-18 - sin(_time * 2.0) * 6.0, 0, 10)
