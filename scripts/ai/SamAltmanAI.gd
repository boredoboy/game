class_name SamAltmanAI
extends CharacterBody3D
## Сэм Альтман: конечный автомат PATROL / INVESTIGATE / DISTRACTED / CHASE / SEARCH / DELAYED.
## Зрение — конус + прямая видимость (RayCast3D), слух — NoiseManager, навигация — граф точек
## NavigationWaypoints (+ NavigationAgent3D для синхронизации цели, если в сцене есть bake-меш).
## Память: последнее место игрока, источники шума, проверенные места, использованные приманки.

signal state_changed(new_state: String)
signal awareness_changed(value: float)
signal caught_player
signal distraction_started(kind: String, world_pos: Vector3)
signal spotted_player(world_pos: Vector3)

enum State { PATROL, INVESTIGATE, DISTRACTED, CHASE, SEARCH, DELAYED }

const WALK_SPEED: float = 2.25
const INVESTIGATE_SPEED: float = 3.1
const CHASE_SPEED: float = 5.05
const VISION_RANGE: float = 19.0
const CATCH_RADIUS: float = 1.3

var state: int = State.PATROL
var awareness: float = 0.0
var power_off_slow: bool = false
var dormant: bool = false # для главного меню: Сэм стоит/идёт фоново без погони

var player_ref: Node3D
var nav: NavigationWaypoints
var hide_spots_provider: Callable = Callable()
var knock_callback: Callable = Callable()

var last_known_player_pos: Vector3 = Vector3.ZERO
var has_last_known: bool = false
var last_scent_pos: Vector3 = Vector3.ZERO
var has_last_scent: bool = false
var checked_places: Dictionary = {}
var used_bait_positions: Array[Vector3] = []

var _path: Array[Vector3] = []
var _path_index: int = 0
var _patrol_route: Array[int] = []
var _patrol_index: int = 0
var _state_timer: float = 0.0
var _pending_kind: String = ""
var _pending_duration: float = 0.0
var _pending_target: Vector3 = Vector3.ZERO
var _pending_delay: float = 0.0
var _lose_sight_timer: float = 0.0
var _look_timer: float = 0.0
var _search_hide_checks_done: int = 0
var _tablet_pause_timer: float = 0.0
var _vision_timer: float = 0.0
var _door_check_timer: float = 0.0
var _stuck_timer: float = 0.0
var _walk_phase: float = 0.0
var _time: float = 0.0

var visual_root: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _flashlight: SpotLight3D
var _vision_ray: RayCast3D
var _nav_agent: NavigationAgent3D
var _built: bool = false


func _ready() -> void:
    _ensure_built()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    collision_layer = 16 # слой 5 «Enemy»
    collision_mask = 1
    floor_snap_length = 0.5
    floor_max_angle = deg_to_rad(55.0)
    safe_margin = 0.09
    add_to_group("sam")

    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.36
    capsule.height = 1.85
    shape.shape = capsule
    shape.position.y = 0.95
    add_child(shape)

    var parts := CharacterFactory.build_humanoid({
        "skin": Color(0.87, 0.68, 0.55),
        "clothes": Color(0.09, 0.1, 0.13),
        "pants": Color(0.08, 0.09, 0.12),
        "shirt_front": true,
        "tie": true,
        "tablet": true,
        "leather_jacket": true,
        "hair": "short_dark",
        "hat": "none",
    })
    visual_root = parts["root"] as Node3D
    add_child(visual_root)
    _head = parts["head"] as Node3D
    _arm_l = parts["arm_l"] as Node3D
    _arm_r = parts["arm_r"] as Node3D
    _leg_l = parts["leg_l"] as Node3D
    _leg_r = parts["leg_r"] as Node3D
    # Отдельная текстура лица Сэма (если появится файл — подхватит загрузчик).
    var face_path := "res://textures/sam_face.png"
    if ResourceLoader.exists(face_path):
        var tex := load(face_path) as Texture2D
        if tex != null:
            var skull := _head.get_node_or_null("Skull") as MeshInstance3D
            if skull != null and skull.mesh is SphereMesh:
                var face_mat := StandardMaterial3D.new()
                face_mat.albedo_texture = tex
                face_mat.roughness = 0.65
                (skull.mesh as SphereMesh).material = face_mat
    _flashlight = SpotLight3D.new()
    _flashlight.name = "Flashlight"
    _flashlight.light_color = Color(0.85, 0.9, 1.0)
    _flashlight.light_energy = 0.0
    _flashlight.spot_range = 16.0
    _flashlight.spot_angle = 32.0
    _flashlight.spot_attenuation = 1.1
    _flashlight.position = Vector3(0.22, 0.02, 0.1)
    _flashlight.rotation_degrees = Vector3(-14, 188, 0)
    _flashlight.shadow_enabled = false
    if _head != null:
        _head.add_child(_flashlight)

    _vision_ray = RayCast3D.new()
    _vision_ray.name = "VisionRay"
    _vision_ray.collision_mask = 3 # мир + игрок
    _vision_ray.collide_with_areas = false
    _vision_ray.collide_with_bodies = true
    _vision_ray.enabled = true
    if _head != null:
        _head.add_child(_vision_ray)

    _nav_agent = NavigationAgent3D.new()
    _nav_agent.name = "NavigationAgent3D"
    _nav_agent.avoidance_enabled = false
    _nav_agent.max_speed = CHASE_SPEED
    add_child(_nav_agent)

    var player_node := get_tree().get_first_node_in_group("player")
    if player_node != null:
        player_ref = player_node as Node3D
    var nav_node := get_tree().get_first_node_in_group("navigation")
    if nav_node != null:
        nav = nav_node as NavigationWaypoints


func setup_patrol(route: Array, spawn_pos: Vector3) -> void:
    _ensure_built()
    _patrol_route.clear()
    _patrol_route.assign(route)
    global_position = spawn_pos
    _patrol_index = 0
    if not _patrol_route.is_empty() and nav != null:
        _patrol_index = nav.nearest_point(spawn_pos)


func teleport_to(pos: Vector3) -> void:
    _ensure_built()
    global_position = pos
    velocity = Vector3.ZERO
    _path.clear()


func get_state_name() -> String:
    match state:
        State.PATROL:
            return "PATROL"
        State.INVESTIGATE:
            return "INVESTIGATE"
        State.DISTRACTED:
            return "DISTRACTED"
        State.CHASE:
            return "CHASE"
        State.SEARCH:
            return "SEARCH"
        State.DELAYED:
            return "DELAYED"
    return "?"


func set_state(new_state: int, timer: float = 0.0) -> void:
    if state == new_state:
        _state_timer = maxf(_state_timer, timer)
        return
    state = new_state
    _state_timer = timer
    state_changed.emit(get_state_name())


func _goto(target: Vector3) -> void:
    if nav != null:
        _path = nav.find_path(global_position, target)
    else:
        _path = [target]
    _path_index = 0
    if _nav_agent != null:
        _nav_agent.target_position = target


func _current_target() -> Vector3:
    if _path_index < _path.size():
        return _path[_path_index]
    return global_position


func alert_to_position(pos: Vector3, kind: String, distraction_duration: float = 0.0) -> void:
    ## kind: scent / fake_ddr5 / hdd_decoy / microwave / noise — решает, отвлечёт ли Сэма приманка.
    if dormant:
        return
    last_scent_pos = pos
    has_last_scent = true
    _pending_target = pos
    _pending_kind = kind
    _pending_duration = distraction_duration
    if state != State.CHASE:
        set_state(State.INVESTIGATE)
        _goto(pos)


func delay_at(pos: Vector3, duration: float, kind: String = "delay") -> void:
    if dormant:
        return
    _pending_delay = duration
    _pending_kind = kind
    _pending_target = pos
    if state != State.CHASE:
        set_state(State.INVESTIGATE)
        _goto(pos)


func hear_noise(world_pos: Vector3, radius: float, kind: String, intensity: float = 1.0) -> void:
    if dormant or not is_inside_tree():
        return
    if state == State.CHASE or state == State.DISTRACTED or state == State.DELAYED:
        return
    var dist := global_position.distance_to(world_pos)
    if dist > radius * maxf(intensity, 0.2):
        return
    if kind == "fake_ddr5" or kind == "hdd_decoy" or kind == "microwave_decoy":
        var duration := 15.0
        if kind == "hdd_decoy":
            duration = 20.0
        elif kind == "microwave_decoy":
            duration = 12.0
        alert_to_position(world_pos, kind, duration)
        return
    if kind == "breathing" and dist > radius:
        return
    alert_to_position(world_pos, "noise", 0.0)


func flee_to(pos: Vector3) -> void:
    ## Финал легализации: Сэм бросает планшет и убегает к заданной точке (дороге).
    set_state(State.INVESTIGATE)
    _pending_kind = "flee"
    _pending_duration = 0.0
    _pending_target = pos
    _goto(pos)


func force_chase_debug() -> void:
    if player_ref != null:
        has_last_known = true
        last_known_player_pos = player_ref.global_position
        set_state(State.CHASE, 999.0)
        _goto(player_ref.global_position)


func _physics_process(delta: float) -> void:
    if not _built:
        _ensure_built()
    _time += delta
    if visual_root == null:
        return
    _update_vision(delta)
    _update_state(delta)
    _apply_movement(delta)
    _animate_visual(delta)


func _update_vision(delta: float) -> void:
    awareness_changed.emit(awareness)
    if dormant or player_ref == null:
        return
    var player_pos := player_ref.global_position + Vector3(0, 1.2, 0)
    var to_player := player_pos - (global_position + Vector3(0, 1.55, 0))
    var dist := to_player.length()
    var visible := false
    if dist <= VISION_RANGE:
        var forward := -global_transform.basis.z
        forward.y = 0.0
        if forward.length() > 0.01:
            forward = forward.normalized()
            var dir_flat := Vector3(to_player.x, 0, to_player.z)
            if dir_flat.length() > 0.01:
                dir_flat = dir_flat.normalized()
                var angle := rad_to_deg(forward.angle_to(dir_flat))
                var half_fov := 42.0
                if dist < 2.2:
                    half_fov = 95.0 # краем глаза почти вплотную
                if angle <= half_fov:
                    visible = _has_line_of_sight(player_pos)
    var player_hidden := false
    if player_ref.has_method("is_crouched"):
        player_hidden = bool(player_ref.call("is_crouched")) and bool(player_ref.get("hidden"))
    if player_hidden:
        visible = false

    if visible:
        var rate := lerpf(260.0, 55.0, clampf(dist / VISION_RANGE, 0.0, 1.0))
        if player_ref.has_method("is_crouched") and bool(player_ref.call("is_crouched")):
            rate *= 0.45
        awareness = clampf(awareness + rate * delta, 0.0, 100.0)
        last_known_player_pos = player_ref.global_position
        has_last_known = true
        _lose_sight_timer = 0.0
        if awareness >= 100.0 and state != State.CHASE:
            spotted_player.emit(player_ref.global_position)
            set_state(State.CHASE, 999.0)
        elif awareness >= 45.0 and state != State.CHASE and state != State.DISTRACTED and state != State.DELAYED:
            if state != State.INVESTIGATE:
                set_state(State.INVESTIGATE)
            _goto(player_ref.global_position)
    else:
        awareness = clampf(awareness - 55.0 * delta, 0.0, 100.0)
        if state == State.CHASE:
            _lose_sight_timer += delta
            if _lose_sight_timer > 3.5:
                set_state(State.SEARCH, 16.0)
                _search_hide_checks_done = 0
                _goto(last_known_player_pos)
                _lose_sight_timer = 0.0


func _has_line_of_sight(target_pos: Vector3) -> bool:
    if _vision_ray == null:
        return true
    var from := global_position + Vector3(0, 1.55, 0)
    var to := target_pos
    # RayCast3D целится локально: считаем направление в базисе головы.
    var head_global := _head.global_position if _head != null else from
    var local_dir := (_head.global_transform.basis.inverse() * (to - head_global)) if _head != null else (to - from)
    _vision_ray.target_position = local_dir
    _vision_ray.force_raycast_update()
    if not _vision_ray.is_colliding():
        return true
    var collider := _vision_ray.get_collider()
    return collider == player_ref


func _update_state(delta: float) -> void:
    if _state_timer > 0.0:
        _state_timer -= delta
    match state:
        State.PATROL:
            _update_patrol(delta)
        State.INVESTIGATE:
            _update_investigate(delta)
        State.DISTRACTED:
            if _state_timer <= 0.0:
                set_state(State.SEARCH, 7.0)
                _search_hide_checks_done = 0
                if has_last_scent:
                    _goto(last_scent_pos)
        State.CHASE:
            _update_chase(delta)
        State.SEARCH:
            _update_search(delta)
        State.DELAYED:
            if _state_timer <= 0.0:
                _pending_delay = 0.0
                set_state(State.PATROL)
                _start_next_patrol_leg()
    _flashlight.light_energy = 3.2 if (power_off_slow or state == State.CHASE or state == State.INVESTIGATE or state == State.SEARCH or state == State.DISTRACTED) else 0.0


func _update_patrol(delta: float) -> void:
    if _tablet_pause_timer > 0.0:
        _tablet_pause_timer -= delta
        return
    if _path.is_empty() or _path_index >= _path.size():
        _start_next_patrol_leg()
        if randf() < 0.38:
            _tablet_pause_timer = randf_range(1.6, 3.4)
            if randf() < 0.5:
                AudioManager.play_sfx_3d("tablet_beep", global_position, -16.0, 18.0)
        return
    if _reached_current_target(0.7):
        _path_index += 1


func _start_next_patrol_leg() -> void:
    if _patrol_route.is_empty() or nav == null:
        return
    _patrol_index = (_patrol_index + 1) % _patrol_route.size()
    var dest: Vector3 = nav.get_point(_patrol_route[_patrol_index])
    _goto(dest)


func _update_investigate(delta: float) -> void:
    if _path_index >= _path.size() or _reached_current_target(0.8):
        _look_timer += delta
        if _look_timer > 2.2:
            _look_timer = 0.0
            checked_places[_pending_target.round()] = true
            if _pending_delay > 0.0:
                var delay := _pending_delay
                _pending_delay = 0.0
                set_state(State.DELAYED, delay)
                distraction_started.emit(_pending_kind if _pending_kind != "" else "delay", global_position)
                return
            if _pending_duration > 0.0 and (_pending_kind == "fake_ddr5" or _pending_kind == "hdd_decoy" or _pending_kind == "microwave_decoy"):
                used_bait_positions.append(_pending_target)
                distraction_started.emit(_pending_kind, _pending_target)
                set_state(State.DISTRACTED, _pending_duration)
                return
            if _pending_kind == "flee":
                set_state(State.PATROL)
                _start_next_patrol_leg()
                return
            set_state(State.SEARCH, 9.0)
            _search_hide_checks_done = 0
            var look_at := _pending_target
            _goto(look_at)


func _update_chase(delta: float) -> void:
    var target := last_known_player_pos if has_last_known else global_position
    if player_ref != null and awareness > 30.0:
        target = player_ref.global_position
    if _path.is_empty() or _reached_current_target(0.9):
        _goto(target)
    elif _current_target().distance_to(target) > 6.0 and int(_time * 2.0) != int((_time - delta) * 2.0):
        _goto(target)
    if player_ref != null:
        var dist_to_player := global_position.distance_to(player_ref.global_position)
        var player_hidden := bool(player_ref.get("hidden")) if player_ref.get("hidden") != null else false
        if dist_to_player <= CATCH_RADIUS and not player_hidden:
            caught_player.emit()


func _update_search(delta: float) -> void:
    if _state_timer <= 0.0 and _search_hide_checks_done >= 2:
        has_last_known = false
        set_state(State.PATROL)
        _start_next_patrol_leg()
        return
    if _path.is_empty() or _reached_current_target(0.8):
        _look_timer += delta
        if _look_timer > 1.6:
            _look_timer = 0.0
            _search_hide_checks_done += 1
            _maybe_check_hide_spots()
            if _state_timer <= 0.0 and _search_hide_checks_done >= 2:
                has_last_known = false
                set_state(State.PATROL)
                _start_next_patrol_leg()
                return
            # Осмотреться вокруг: маленький случайный сдвиг цели.
            _goto(global_position + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0)))


func _maybe_check_hide_spots() -> void:
    if player_ref == null or not hide_spots_provider.is_valid():
        return
    if not bool(player_ref.get("hidden")):
        return
    var spots: Variant = hide_spots_provider.call()
    if not (spots is Array):
        return
    var breath_audible := true
    if player_ref.has_method("get_noise_radius"):
        breath_audible = float(player_ref.call("get_noise_radius")) > 0.0
    for spot in spots:
        if spot is Vector3:
            var sp := spot as Vector3
            if global_position.distance_to(sp) < 5.5:
                checked_places[sp.round()] = true
                if breath_audible:
                    caught_player.emit()
                else:
                    # Задержал дыхание вовремя — прямая проверка шкафа его не нашла.
                    awareness = maxf(awareness, 60.0)
                return


func _reached_current_target(tolerance: float) -> bool:
    if _path_index >= _path.size():
        return true
    var target := _path[_path_index]
    var flat := Vector3(target.x - global_position.x, 0, target.z - global_position.z)
    var vertical_ok := absf(target.y - global_position.y) < 1.6
    return vertical_ok and flat.length() <= tolerance


func _speed_for_state() -> float:
    var speed := WALK_SPEED
    match state:
        State.INVESTIGATE:
            speed = INVESTIGATE_SPEED
        State.CHASE:
            speed = CHASE_SPEED
        State.SEARCH:
            speed = 2.7
        State.DISTRACTED, State.DELAYED:
            speed = 0.0
        _:
            speed = WALK_SPEED
    if power_off_slow and state != State.CHASE:
        speed *= 0.62
    if _tablet_pause_timer > 0.0 and state == State.PATROL:
        speed = 0.0
    return speed


func _apply_movement(delta: float) -> void:
    var speed := _speed_for_state()
    var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * 1.4
    var target_pos := _current_target()
    var move_dir := Vector3.ZERO
    var moving := false
    if speed > 0.01 and _path_index < _path.size():
        var to_target := target_pos - global_position
        to_target.y = 0.0
        if to_target.length() > 0.05:
            move_dir = to_target.normalized()
            moving = true
            if _reached_current_target(0.65):
                _path_index += 1
                if _path_index < _path.size():
                    var nt := _path[_path_index] - global_position
                    nt.y = 0.0
                    move_dir = nt.normalized() if nt.length() > 0.05 else move_dir
    var desired := move_dir * speed
    var accel := 7.0 if state == State.CHASE else 5.0
    velocity.x = lerpf(velocity.x, desired.x, clampf(delta * accel, 0.0, 1.0))
    velocity.z = lerpf(velocity.z, desired.z, clampf(delta * accel, 0.0, 1.0))
    velocity.y -= gravity * delta
    if is_on_floor() and velocity.y < 0.0:
        velocity.y = -0.6
    move_and_slide()

    if moving and move_dir.length() > 0.01:
        var target_yaw := atan2(-move_dir.x, -move_dir.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * (6.0 if state != State.CHASE else 9.0), 0.0, 1.0))
    elif state == State.DISTRACTED:
        # Смотрит на приманку / в планшет.
        var to_bait := _pending_target - global_position
        if to_bait.length() > 0.3:
            var target_yaw2 := atan2(-to_bait.x, -to_bait.z)
            rotation.y = lerp_angle(rotation.y, target_yaw2, clampf(delta * 4.0, 0.0, 1.0))
    elif state == State.SEARCH or state == State.INVESTIGATE:
        rotation.y += delta * 0.55 * (1.0 if int(_time) % 2 == 0 else -0.6)

    var horizontal_speed := Vector3(velocity.x, 0, velocity.z).length()
    if moving:
        _walk_phase += delta * horizontal_speed * 2.35
        if horizontal_speed < 0.3 and speed > 0.5:
            _stuck_timer += delta
            if _stuck_timer > 2.5:
                _stuck_timer = 0.0
                if _path_index < _path.size():
                    _path_index += 1
        else:
            _stuck_timer = 0.0


func _animate_visual(delta: float) -> void:
    if _leg_l == null:
        return
    var horizontal_speed := Vector3(velocity.x, 0, velocity.z).length()
    var swing_amount := clampf(horizontal_speed / 3.0, 0.0, 1.0) * 0.6
    if state == State.CHASE:
        swing_amount = 0.85
    var leg_swing := sin(_walk_phase) * swing_amount
    _leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_swing, clampf(delta * 12.0, 0.0, 1.0))
    _leg_r.rotation.x = lerpf(_leg_r.rotation.x, -leg_swing, clampf(delta * 12.0, 0.0, 1.0))
    # Левая рука качается, правая держит планшет.
    _arm_l.rotation.x = lerpf(_arm_l.rotation.x, -leg_swing * 0.8, clampf(delta * 10.0, 0.0, 1.0))
    var tablet_arm_pitch := deg_to_rad(-72.0)
    if state == State.DISTRACTED:
        tablet_arm_pitch = deg_to_rad(-88.0)
    elif state == State.DELAYED:
        tablet_arm_pitch = deg_to_rad(-48.0)
    _arm_r.rotation.x = lerpf(_arm_r.rotation.x, tablet_arm_pitch + sin(_walk_phase) * 0.06 * swing_amount, clampf(delta * 8.0, 0.0, 1.0))
    _arm_l.rotation.z = lerpf(_arm_l.rotation.z, deg_to_rad(28.0) if state == State.DELAYED else 0.0, clampf(delta * 6.0, 0.0, 1.0))

    if _head != null:
        var head_pitch := 0.08
        var head_yaw := 0.0
        if state == State.PATROL:
            head_yaw = sin(_time * 0.55) * 0.38
            head_pitch = 0.22 if _tablet_pause_timer > 0.0 else 0.08
        elif state == State.DISTRACTED:
            head_pitch = 0.55
            head_yaw = sin(_time * 1.4) * 0.12
        elif state == State.DELAYED:
            head_pitch = 0.18
            head_yaw = sin(_time * 5.0) * 0.08 # раздражённо качает головой
        elif state == State.CHASE:
            head_pitch = 0.02
            head_yaw = 0.0
        _head.rotation.x = lerpf(_head.rotation.x, head_pitch, clampf(delta * 6.0, 0.0, 1.0))
        _head.rotation.y = lerpf(_head.rotation.y, head_yaw, clampf(delta * 5.0, 0.0, 1.0))

    if visual_root != null:
        var bob := absf(sin(_walk_phase)) * 0.045 * clampf(horizontal_speed / 3.0, 0.0, 1.0)
        visual_root.position.y = bob
        visual_root.rotation.x = lerpf(visual_root.rotation.x, -0.14 if state == State.CHASE else -0.03, clampf(delta * 5.0, 0.0, 1.0))


func get_debug_text() -> String:
    return "Сэм: %s | осознание %.0f | цель %s" % [get_state_name(), awareness, str(_current_target())]
