class_name HardcoreDrone
extends Node3D
## Дрон-пылесос OpenAI (только хардкор): летает у окон и над двором, сканирует красным лучом.
## При обнаружении игрока поднимает тревогу и передаёт Сэму координаты (сигнал drone_alarm).

signal drone_alarm(world_pos: Vector3)

var patrol_points: Array[Vector3] = []
var speed: float = 3.6
var scan_enabled: bool = true
var awareness: float = 0.0
var cooldown: float = 0.0

var _index: int = 0
var _time: float = 0.0
var _check_timer: float = 0.0
var _rotors: Array = []
var _scan_light: SpotLight3D
var _eye_mat: StandardMaterial3D
var _player: Node3D
var _ray: RayCast3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    add_to_group("drones")
    var parts := CharacterFactory.build_drone()
    var visual := parts["root"] as Node3D
    add_child(visual)
    _rotors = parts["rotors"]
    _scan_light = parts["scan_light"] as SpotLight3D
    var eye := visual.get_node_or_null("Eye") as MeshInstance3D
    if eye != null and eye.mesh is SphereMesh:
        _eye_mat = (eye.mesh as SphereMesh).material as StandardMaterial3D
    _ray = RayCast3D.new()
    _ray.name = "ScanRay"
    _ray.collision_mask = 3 # мир + игрок
    _ray.collide_with_areas = false
    _ray.collide_with_bodies = true
    _ray.enabled = true
    add_child(_ray)
    var p := get_tree().get_first_node_in_group("player")
    if p != null:
        _player = p as Node3D


func setup_patrol(points: Array[Vector3], start_index: int = 0) -> void:
    _ensure_built()
    patrol_points = points.duplicate()
    _index = clampi(start_index, 0, maxi(patrol_points.size() - 1, 0))
    if not patrol_points.is_empty():
        global_position = patrol_points[_index]


func _physics_process(delta: float) -> void:
    _time += delta
    if cooldown > 0.0:
        cooldown -= delta
    if patrol_points.is_empty():
        return
    var target := patrol_points[_index]
    var hover := Vector3(sin(_time * 1.7) * 0.35, sin(_time * 2.3) * 0.22, cos(_time * 1.3) * 0.35)
    var desired := target + hover
    var to_target := desired - global_position
    if to_target.length() < 0.8:
        _index = (_index + 1) % patrol_points.size()
        target = patrol_points[_index]
        to_target = target - global_position
    if to_target.length() > 0.01:
        var step := to_target.normalized() * speed * delta
        if step.length() > to_target.length():
            step = to_target
        global_position += step
        var target_yaw := atan2(to_target.x, to_target.z) # глаз дрона спереди (+Z)
        rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 3.5, 0.0, 1.0))
    rotation.z = sin(_time * 1.9) * 0.06
    rotation.x = clampf(to_target.normalized().dot(-global_transform.basis.z) * 0.18, -0.2, 0.2) if to_target.length() > 0.1 else 0.0
    for rotor in _rotors:
        (rotor as Node3D).rotate_y(delta * 28.0)
    if _scan_light != null:
        _scan_light.light_energy = 2.0 + sin(_time * 6.0) * 0.5
    if _eye_mat != null:
        _eye_mat.emission_energy_multiplier = 2.4 + awareness / 100.0 * 3.0 + (1.2 if cooldown > 0.0 and int(_time * 4.0) % 2 == 0 else 0.0)
    _update_scan(delta)


func _update_scan(delta: float) -> void:
    if not scan_enabled or _player == null or cooldown > 0.0:
        awareness = clampf(awareness - 80.0 * delta, 0.0, 100.0)
        return
    _check_timer -= delta
    if _check_timer > 0.0:
        return
    _check_timer = 0.18
    var player_pos := _player.global_position + Vector3(0, 1.1, 0)
    var to_player := player_pos - global_position
    var dist := to_player.length()
    var max_range := 13.0
    # Внутри квартиры дрон видит только игрока у окна: дистанция считается до игрока,
    # а луч проходит через оконный проём (стены блокируют).
    if dist > max_range:
        awareness = clampf(awareness - 30.0, 0.0, 100.0)
        return
    if to_player.dot(-global_transform.basis.y) < -2.0 and global_position.y < player_pos.y:
        # Игрок сильно выше дрона и не под лучом — не сканируем.
        awareness = clampf(awareness - 30.0, 0.0, 100.0)
        return
    _ray.target_position = global_transform.basis.inverse() * to_player
    _ray.force_raycast_update()
    var sees := false
    if _ray.is_colliding():
        sees = _ray.get_collider() == _player
    var player_hidden := bool(_player.get("hidden")) if _player.get("hidden") != null else false
    if sees and not player_hidden:
        awareness = clampf(awareness + 46.0, 0.0, 100.0)
        if awareness >= 100.0:
            cooldown = 7.0
            drone_alarm.emit(_player.global_position)
            awareness = 0.0
    else:
        awareness = clampf(awareness - 26.0, 0.0, 100.0)


func get_debug_text() -> String:
    return "Дрон: обнаружение %.0f%%" % awareness
