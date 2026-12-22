class_name EngineerAI
extends CharacterBody3D
## Инженер OpenAI (хардкор): напарник Сэма. Ставит глушилку у электрощитка/на крыше,
## глушит GPS телефона, пытается вскрыть запертую дверь квартиры и передаёт Сэму сведения.
## Управляется задачами от GameManager: set_task("jammer"/"pick_lock"/"patrol", pos).

signal task_completed(task_id: String)
signal jammer_installed(duration: float)
signal lockpick_started

var task_id: String = "patrol"
var jammer_active: bool = false
var jammer_remaining: float = 0.0
var pick_progress: float = 0.0
var pick_duration: float = 9.0

var player_ref: Node3D
var nav: NavigationWaypoints

var _path: Array[Vector3] = []
var _path_index: int = 0
var _target: Vector3 = Vector3.ZERO
var _patrol_route: Array[int] = []
var _patrol_index: int = 0
var _walk_phase: float = 0.0
var _time: float = 0.0
var _waiting: bool = false

var _visual: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    collision_layer = 16
    collision_mask = 1
    floor_snap_length = 0.5
    floor_max_angle = deg_to_rad(55.0)
    safe_margin = 0.09
    add_to_group("engineers")

    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.36
    capsule.height = 1.85
    shape.shape = capsule
    shape.position.y = 0.95
    add_child(shape)

    var parts := CharacterFactory.build_humanoid({
        "skin": Color(0.8, 0.6, 0.48),
        "clothes": Color(0.13, 0.1, 0.09),
        "pants": Color(0.12, 0.11, 0.12),
        "hat": "cap",
        "long_coat": true,
        "tool_box": true,
        "backpack_color": Color(0.2, 0.2, 0.24),
        "jammer_pack": true,
    })
    _visual = parts["root"] as Node3D
    add_child(_visual)
    _head = parts["head"] as Node3D
    _arm_l = parts["arm_l"] as Node3D
    _arm_r = parts["arm_r"] as Node3D
    _leg_l = parts["leg_l"] as Node3D
    _leg_r = parts["leg_r"] as Node3D

    var p := get_tree().get_first_node_in_group("player")
    if p != null:
        player_ref = p as Node3D
    var n := get_tree().get_first_node_in_group("navigation")
    if n != null:
        nav = n as NavigationWaypoints


func setup_patrol(route: Array, spawn_pos: Vector3) -> void:
    _ensure_built()
    _patrol_route.clear()
    _patrol_route.assign(route)
    global_position = spawn_pos
    if nav != null and not _patrol_route.is_empty():
        _patrol_index = nav.nearest_point(spawn_pos)


func set_task(p_task_id: String, target_pos: Vector3) -> void:
    task_id = p_task_id
    _target = target_pos
    pick_progress = 0.0
    _waiting = false
    _goto(target_pos)


func inform_suspected(pos: Vector3) -> void:
    if task_id == "patrol":
        task_id = "investigate"
        _target = pos
        _goto(pos)


func interrupt_pick() -> void:
    if task_id == "pick_lock":
        pick_progress = 0.0
        task_id = "investigate"
        if player_ref != null:
            _target = player_ref.global_position
            _goto(_target)


func _goto(target: Vector3) -> void:
    if nav != null:
        _path = nav.find_path(global_position, target)
    else:
        _path = [target]
    _path_index = 0


func _at_target() -> bool:
    var flat_dist := Vector3(_target.x - global_position.x, 0, _target.z - global_position.z).length()
    return flat_dist < 0.9 and absf(_target.y - global_position.y) < 1.6


func _physics_process(delta: float) -> void:
    _time += delta
    if jammer_remaining > 0.0:
        jammer_remaining -= delta
        if jammer_remaining <= 0.0:
            jammer_active = false
    if _visual == null:
        return
    var speed := 2.1
    var want_move := false

    if task_id == "patrol":
        if _path_index >= _path.size() or _reached():
            if not _patrol_route.is_empty() and nav != null:
                _patrol_index = (_patrol_index + 1) % _patrol_route.size()
                _goto(nav.get_point(_patrol_route[_patrol_index]))
        want_move = true
    elif task_id == "jammer":
        want_move = not _at_target()
        if _at_target():
            speed = 0.0
            _waiting = true
            if jammer_remaining <= 0.0:
                jammer_active = true
                jammer_remaining = 35.0
                jammer_installed.emit(35.0)
                task_completed.emit("jammer")
                task_id = "patrol"
                _path.clear()
    elif task_id == "pick_lock":
        want_move = not _at_target()
        if _at_target():
            speed = 0.0
            if pick_progress == 0.0:
                lockpick_started.emit()
            pick_progress += delta / pick_duration
            if pick_progress >= 1.0:
                task_completed.emit("pick_lock")
                task_id = "patrol"
                _path.clear()
    elif task_id == "investigate":
        want_move = not _at_target()
        if _at_target():
            speed = 0.0
            task_id = "patrol"
            _path.clear()

    _apply_movement(delta, speed if want_move else 0.0, want_move)
    _animate(delta, speed if want_move else 0.0)


func _reached() -> bool:
    if _path_index >= _path.size():
        return true
    var t := _path[_path_index]
    return Vector3(t.x - global_position.x, 0, t.z - global_position.z).length() < 0.7


func _apply_movement(delta: float, speed: float, want_move: bool) -> void:
    var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * 1.4
    var move_dir := Vector3.ZERO
    if want_move and speed > 0.01 and _path_index < _path.size():
        var target := _path[_path_index]
        var to_target := target - global_position
        to_target.y = 0.0
        if to_target.length() > 0.05:
            move_dir = to_target.normalized()
        if _reached():
            _path_index += 1
    var desired := move_dir * speed
    velocity.x = lerpf(velocity.x, desired.x, clampf(delta * 5.0, 0.0, 1.0))
    velocity.z = lerpf(velocity.z, desired.z, clampf(delta * 5.0, 0.0, 1.0))
    velocity.y -= gravity * delta
    if is_on_floor() and velocity.y < 0.0:
        velocity.y = -0.6
    move_and_slide()
    if move_dir.length() > 0.01:
        var target_yaw := atan2(-move_dir.x, -move_dir.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 6.0, 0.0, 1.0))
        _walk_phase += delta * speed * 2.4
    elif task_id == "pick_lock" and _at_target():
        var to_door := _target - global_position
        if to_door.length() > 0.2:
            rotation.y = lerp_angle(rotation.y, atan2(-to_door.x, -to_door.z), clampf(delta * 5.0, 0.0, 1.0))


func _animate(delta: float, speed: float) -> void:
    if _leg_l == null:
        return
    var swing := sin(_walk_phase) * clampf(speed / 2.2, 0.0, 1.0) * 0.55
    _leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, clampf(delta * 12.0, 0.0, 1.0))
    _leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, clampf(delta * 12.0, 0.0, 1.0))
    _arm_r.rotation.x = lerpf(_arm_r.rotation.x, -swing * 0.7, clampf(delta * 10.0, 0.0, 1.0))
    if task_id == "pick_lock" and _at_target():
        _arm_l.rotation.x = lerpf(_arm_l.rotation.x, deg_to_rad(-62.0) + sin(_time * 9.0) * 0.12, clampf(delta * 8.0, 0.0, 1.0))
        _arm_r.rotation.x = lerpf(_arm_r.rotation.x, deg_to_rad(-58.0) + cos(_time * 9.0) * 0.12, clampf(delta * 8.0, 0.0, 1.0))
        if _head != null:
            _head.rotation.x = lerpf(_head.rotation.x, 0.45, clampf(delta * 6.0, 0.0, 1.0))
    elif task_id == "jammer" and _at_target():
        _arm_l.rotation.x = lerpf(_arm_l.rotation.x, deg_to_rad(-35.0) + sin(_time * 3.0) * 0.18, clampf(delta * 8.0, 0.0, 1.0))
        _arm_r.rotation.x = lerpf(_arm_r.rotation.x, deg_to_rad(-35.0) + cos(_time * 3.0) * 0.18, clampf(delta * 8.0, 0.0, 1.0))
    else:
        _arm_l.rotation.x = lerpf(_arm_l.rotation.x, -swing * 0.8, clampf(delta * 10.0, 0.0, 1.0))
        if _head != null:
            _head.rotation.x = lerpf(_head.rotation.x, 0.1, clampf(delta * 6.0, 0.0, 1.0))
    if _visual != null:
        _visual.position.y = absf(sin(_walk_phase)) * 0.04 * clampf(speed / 2.2, 0.0, 1.0)


func get_debug_text() -> String:
    return "Инженер: задача %s, глушилка %s" % [task_id, "on" if jammer_active else "off"]
