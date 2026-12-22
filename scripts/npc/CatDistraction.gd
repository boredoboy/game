class_name CatDistraction
extends Node3D
## Подъездный кот: бродит по двору и холлу, мешает Сэму (сигнал cat_distracted_sam).
## Погладить кота (E) — маленький бонус спокойствия от GameManager.

signal cat_distracted_sam(world_pos: Vector3)

var wander_points: Array[Vector3] = []
var speed: float = 1.5
var dash_speed: float = 4.2
var active: bool = true

var _target: Vector3 = Vector3.ZERO
var _pause_timer: float = 1.0
var _index: int = 0
var _walk_phase: float = 0.0
var _time: float = 0.0
var _distract_cooldown: float = 0.0
var _dash_target: Vector3 = Vector3.ZERO
var _dashing: bool = false

var _legs: Array = []
var _tail: Node3D
var _head: Node3D
var _visual_root: Node3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    add_to_group("cat")
    var parts := CharacterFactory.build_cat()
    _visual_root = parts["root"] as Node3D
    add_child(_visual_root)
    _legs = parts["legs"]
    _tail = parts["tail"] as Node3D
    _head = parts["head"] as Node3D

    var area := InteractableObject.new()
    area.name = "Interactable"
    area.interaction_id = "cat_pet"
    area.prompt_title = "Погладить кота"
    area.prompt_hint = "E — кот одобряет"
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(0.8, 0.8, 0.8)
    shape.shape = box
    shape.position.y = 0.3
    area.add_child(shape)
    add_child(area)


func setup_cat(points: Array[Vector3], spawn_pos: Vector3) -> void:
    _ensure_built()
    wander_points = points.duplicate()
    global_position = spawn_pos
    if not wander_points.is_empty():
        _target = wander_points[0]


func _physics_process(delta: float) -> void:
    _time += delta
    if _distract_cooldown > 0.0:
        _distract_cooldown -= delta
    if not active:
        return
    var current_speed := speed
    var goal := _target
    if _dashing:
        goal = _dash_target
        current_speed = dash_speed
    if _pause_timer > 0.0 and not _dashing:
        _pause_timer -= delta
        _animate(delta, 0.0, true)
        return
    var to_goal := goal - global_position
    to_goal.y = 0.0
    if to_goal.length() < 0.45:
        if _dashing:
            _dashing = false
        _pick_next_point()
        _pause_timer = randf_range(1.2, 3.5)
        _animate(delta, 0.0, true)
        return
    var step := to_goal.normalized() * current_speed * delta
    global_position += step
    global_position.y = _ground_height_at(global_position)
    var target_yaw := atan2(to_goal.x, to_goal.z) # модель кота смотрит в +Z
    rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))
    _walk_phase += delta * current_speed * 4.2
    _animate(delta, current_speed, false)
    _maybe_distract_sam()


func _ground_height_at(pos: Vector3) -> float:
    # Кот бродит только по двору и холлу первого этажа (y=0).
    return 0.0 if pos.y < 0.8 else pos.y


func _pick_next_point() -> void:
    if wander_points.is_empty():
        return
    _index = (_index + 1) % wander_points.size()
    _target = wander_points[_index]


func _maybe_distract_sam() -> void:
    if _distract_cooldown > 0.0 or _dashing:
        return
    var sam := get_tree().get_first_node_in_group("sam") as Node3D
    if sam == null:
        return
    var dist := global_position.distance_to(sam.global_position)
    if dist < 3.2 and randf() < 0.02:
        # Кот перебегает дорогу Сэму.
        var to_sam := sam.global_position - global_position
        var side := Vector3(-to_sam.z, 0, to_sam.x).normalized()
        _dash_target = sam.global_position + side * 3.0
        _dash_target.y = 0.0
        _dashing = true
        _distract_cooldown = 25.0
        cat_distracted_sam.emit(global_position)
        AudioManager.play_sfx_3d("meow", global_position, -8.0, 20.0)


func _animate(delta: float, current_speed: float, sitting: bool) -> void:
    if _visual_root == null:
        return
    var trotting := clampf(current_speed / speed, 0.0, 1.0)
    for i in _legs.size():
        var leg := _legs[i] as Node3D
        if leg == null:
            continue
        var phase_offset := 0.0 if i == 0 or i == 3 else PI
        var target_rot := sin(_walk_phase + phase_offset) * 0.55 * trotting
        leg.rotation.x = lerpf(leg.rotation.x, target_rot, clampf(delta * 14.0, 0.0, 1.0))
    if _tail != null:
        _tail.rotation.z = sin(_time * 2.2) * 0.35
        _tail.rotation.x = deg_to_rad(-38.0) + (deg_to_rad(24.0) if sitting else 0.0)
    if _head != null:
        _head.rotation.x = lerpf(_head.rotation.x, 0.35 if sitting else 0.05, clampf(delta * 6.0, 0.0, 1.0))
        _head.rotation.y = sin(_time * 0.9) * (0.25 if sitting else 0.05)
    _visual_root.position.y = absf(sin(_walk_phase)) * 0.03 * trotting


func meow_at_player() -> void:
    AudioManager.play_sfx_3d("meow", global_position, -10.0, 16.0)
