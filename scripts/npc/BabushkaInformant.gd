class_name BabushkaInformant
extends Node3D
## Бабушки у подъезда: диалог с вариантами «подкупить семечками / сблефовать / нагрубить».
## Эффекты применяет GameManager через DialogueSystem; здесь — модель, сидение и анимация.

var babushka_name: String = "Бабушка Зина"
var allied: bool = false
var angered: bool = false

var _time: float = 0.0
var _phase: float = 0.0
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _visual_root: Node3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    add_to_group("babushkas")
    _phase = randf() * TAU
    var clothes := Color(0.42, 0.2, 0.3)
    if babushka_name == "Бабушка Валя":
        clothes = Color(0.2, 0.32, 0.42)
    elif babushka_name == "Бабушка Рая":
        clothes = Color(0.38, 0.34, 0.18)
    var parts := CharacterFactory.build_humanoid({
        "skin": Color(0.82, 0.62, 0.48),
        "clothes": clothes,
        "pants": clothes.darkened(0.25),
        "hat": "kerchief",
        "skirt": true,
    })
    _visual_root = parts["root"] as Node3D
    _visual_root.position = Vector3(0, -0.42, 0.08)
    add_child(_visual_root)
    _head = parts["head"] as Node3D
    _arm_l = parts["arm_l"] as Node3D
    _arm_r = parts["arm_r"] as Node3D
    var leg_l := parts["leg_l"] as Node3D
    var leg_r := parts["leg_r"] as Node3D
    if leg_l != null:
        leg_l.rotation_degrees = Vector3(-88, 0, 4)
    if leg_r != null:
        leg_r.rotation_degrees = Vector3(-88, 0, -4)
    if _arm_l != null:
        _arm_l.rotation_degrees = Vector3(-38, 0, 12)
    if _arm_r != null:
        _arm_r.rotation_degrees = Vector3(-44, 0, -10)

    # Пакет семечек в руке.
    if _arm_r != null:
        var bag := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(0.11, 0.16, 0.05)
        bm.material = CharacterFactory.mat(Color(0.72, 0.55, 0.3), 0.9)
        bag.mesh = bm
        bag.position = Vector3(0, -0.68, 0.03)
        _arm_r.add_child(bag)

    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.25
    shape.shape = capsule
    shape.position.y = 0.75
    body.add_child(shape)
    add_child(body)

    var area := InteractableObject.new()
    area.name = "Interactable"
    area.interaction_id = "babushka"
    area.prompt_title = "Поговорить с бабушками"
    area.prompt_hint = "E — диалог"
    var area_shape := CollisionShape3D.new()
    var area_box := BoxShape3D.new()
    area_box.size = Vector3(1.5, 1.9, 1.5)
    area_shape.shape = area_box
    area_shape.position.y = 0.85
    area.add_child(area_shape)
    add_child(area)


func setup_babushka(p_name: String, pos: Vector3, yaw_degrees: float) -> void:
    babushka_name = p_name
    _ensure_built()
    global_position = pos
    rotation.y = deg_to_rad(yaw_degrees)


func mark_allied() -> void:
    allied = true


func mark_angered() -> void:
    angered = true


func _process(delta: float) -> void:
    _time += delta
    if _head != null:
        _head.rotation.y = sin(_time * 0.7 + _phase) * 0.22
        _head.rotation.x = 0.16 + sin(_time * 1.3 + _phase) * 0.05
    if _arm_r != null:
        # Иногда щёлкает семечки: рука поднимается к лицу.
        var cycle := fmod(_time + _phase, 5.0)
        var lift := 0.0
        if cycle < 1.1:
            lift = sin(cycle / 1.1 * PI) * 0.5
        _arm_r.rotation.x = _lift_to_pitch(lift)
    if _visual_root != null:
        _visual_root.position.y = -0.42 + sin(_time * 1.1 + _phase) * 0.008


func _lift_to_pitch(lift: float) -> float:
    return -0.77 - lift
