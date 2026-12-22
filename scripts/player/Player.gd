class_name Player
extends CharacterBody3D
## Контроллер игрока от первого лица: WASD/Shift/Ctrl/Space, плавное ускорение,
## выносливость, покачивание и наклон камеры, вид от руки, шаги по поверхностям,
## укрытия и отогревание DDR5. Строит свою сцену сам, если в .tscn только корень.

signal stepped(surface_name: String, world_pos: Vector3)
signal landed_on_ground(intensity: float)
signal warming_finished
signal stamina_changed(fraction: float)

const WALK_SPEED: float = 3.4
const SPRINT_SPEED: float = 5.7
const CROUCH_SPEED: float = 1.7
const GRAVITY_MULT: float = 1.45
const TouchControlsScript := preload("res://scripts/player/TouchControls.gd")

var input_enabled: bool = true
var hidden: bool = false
var warming: bool = false
var warming_remaining: float = 0.0
var surface_resolver: Callable = Callable()
var current_surface: String = "concrete"

var stamina: float = 100.0
var _stamina_delay: float = 0.0
var _pitch: float = 0.0
var _bob_phase: float = 0.0
var _last_bob_step: int = 0
var _was_on_floor: bool = true
var _fall_speed: float = 0.0
var _crouch_amount: float = 0.0
var _eye_height: float = 1.62

var head: Node3D
var camera: Camera3D
var interact_ray: RayCast3D
var viewmodel: Node3D
var collision_shape: CollisionShape3D
var _viewmodel_item: String = ""
var _hidden_yaw_offset: float = 0.0
var _hidden_pitch_offset: float = 0.0
var _hidden_entry_pitch: float = 0.0
var _built: bool = false
var _touch_move: Vector2 = Vector2.ZERO
var _touch_sprint: bool = false
var _touch_controls: Node = null


func _ready() -> void:
    _ensure_built()
    _setup_touch_controls()


func _setup_touch_controls() -> void:
    if _touch_controls != null:
        return
    if not DisplayServer.is_touchscreen_available():
        return
    _touch_controls = TouchControlsScript.new()
    _touch_controls.name = "TouchControls"
    add_child(_touch_controls)
    _touch_controls.call("setup", self)


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    collision_layer = 2 # слой 2 «Player»
    collision_mask = 1 # мир
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(52.0)
    safe_margin = 0.08
    add_to_group("player")
    _build_body()


func _build_body() -> void:
    collision_shape = CollisionShape3D.new()
    collision_shape.name = "BodyCollision"
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.7
    collision_shape.shape = capsule
    collision_shape.position.y = 0.85
    add_child(collision_shape)

    head = Node3D.new()
    head.name = "Head"
    head.position.y = _eye_height
    add_child(head)

    camera = Camera3D.new()
    camera.name = "Camera"
    camera.fov = 75.0
    camera.current = true
    camera.far = 220.0
    head.add_child(camera)

    interact_ray = RayCast3D.new()
    interact_ray.name = "InteractRay"
    interact_ray.target_position = Vector3(0, 0, -2.8)
    interact_ray.collision_layer = 0
    interact_ray.collision_mask = 12 # Interactable (4) + Item (8)
    interact_ray.collide_with_areas = true
    interact_ray.collide_with_bodies = true
    interact_ray.enabled = true
    camera.add_child(interact_ray)

    viewmodel = Node3D.new()
    viewmodel.name = "ViewModel"
    viewmodel.position = Vector3(0.26, -0.22, -0.5)
    viewmodel.rotation_degrees = Vector3(-8, -14, 4)
    camera.add_child(viewmodel)


func reset_player(spawn_pos: Vector3, yaw_degrees: float) -> void:
    _ensure_built()
    global_position = spawn_pos
    velocity = Vector3.ZERO
    rotation.y = deg_to_rad(yaw_degrees)
    _pitch = 0.0
    if head != null:
        head.rotation = Vector3.ZERO
    hidden = false
    warming = false
    stamina = 100.0


func set_mouse_captured(captured: bool) -> void:
    if DisplayServer.is_touchscreen_available():
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        return
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


## Сенсорный ввод (Android): вектор джойстика в тех же осях, что и WASD
## (x — вправо, y — назад; вверх по экрану даёт отрицательный y = вперёд).
func set_touch_move(stick: Vector2) -> void:
    _touch_move = stick.limit_length(1.0)
    _touch_sprint = stick.length() > 0.92


## Обзор пальцем: relative в пикселях, чувствительность как у мыши (чуть выше).
func apply_look_pixels(relative: Vector2) -> void:
    if not input_enabled:
        return
    var sens := 0.0022
    if has_node("/root/Settings"):
        sens = float(get_node("/root/Settings").get("mouse_sensitivity"))
    sens *= 1.7
    if hidden:
        _hidden_yaw_offset = clampf(_hidden_yaw_offset - relative.x * sens, -0.62, 0.62)
        _hidden_pitch_offset = clampf(_hidden_pitch_offset - relative.y * sens, -0.45, 0.5)
        if head != null:
            head.rotation = Vector3(_hidden_entry_pitch + _hidden_pitch_offset, _hidden_yaw_offset, 0)
        return
    rotate_y(-relative.x * sens)
    _pitch = clampf(_pitch - relative.y * sens, deg_to_rad(-86.0), deg_to_rad(86.0))
    if head != null:
        head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
    if not input_enabled:
        return
    if hidden:
        # В укрытии можно осматриваться ограниченно: шкаф — узкая щель, диван — над спинкой.
        if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            var hmotion := event as InputEventMouseMotion
            var hsens := 0.0022
            if has_node("/root/Settings"):
                hsens = float(get_node("/root/Settings").get("mouse_sensitivity"))
            _hidden_yaw_offset = clampf(_hidden_yaw_offset - hmotion.relative.x * hsens, -0.62, 0.62)
            _hidden_pitch_offset = clampf(_hidden_pitch_offset - hmotion.relative.y * hsens, -0.45, 0.5)
            if head != null:
                head.rotation = Vector3(_hidden_entry_pitch + _hidden_pitch_offset, _hidden_yaw_offset, 0)
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var motion := event as InputEventMouseMotion
        var sens := 0.0022
        if has_node("/root/Settings"):
            sens = float(get_node("/root/Settings").get("mouse_sensitivity"))
        rotate_y(-motion.relative.x * sens)
        _pitch = clampf(_pitch - motion.relative.y * sens, deg_to_rad(-86.0), deg_to_rad(86.0))
        if head != null:
            head.rotation.x = _pitch


func is_sprinting_now() -> bool:
    return input_enabled and not hidden and (Input.is_action_pressed("sprint") or _touch_sprint) and _is_moving_intent()


func _is_moving_intent() -> bool:
    return Input.get_axis("move_left", "move_right") != 0.0 or Input.get_axis("move_forward", "move_back") != 0.0 or _touch_move.length() > 0.05


func get_move_speed() -> float:
    if hidden:
        return 0.0
    var crouching := Input.is_action_pressed("crouch") or _crouch_amount > 0.5
    var speed := WALK_SPEED
    if crouching:
        speed = CROUCH_SPEED
    elif Input.is_action_pressed("sprint") and stamina > 1.0 and _is_moving_intent() and not warming:
        speed = SPRINT_SPEED
    if warming:
        speed *= 0.35
    return speed


func get_noise_radius() -> float:
    if hidden:
        # Дыхание слышно, если игрок не задерживает его (ПКМ).
        if Input.is_action_pressed("alt_use"):
            return 0.0
        return 5.0
    if not is_on_floor():
        return 4.0
    var horizontal := Vector3(velocity.x, 0, velocity.z).length()
    if horizontal < 0.3:
        return 0.0
    if Input.is_action_pressed("crouch"):
        return 1.5
    if Input.is_action_pressed("sprint") and horizontal > WALK_SPEED + 0.4:
        return 16.0
    return 6.0


func get_noise_kind() -> String:
    if hidden:
        return "breathing"
    if Input.is_action_pressed("sprint"):
        return "running"
    if Input.is_action_pressed("crouch"):
        return "quiet_steps"
    return "steps"


func is_crouched() -> bool:
    return _crouch_amount > 0.5 or hidden


func start_warming(duration: float = 5.0) -> void:
    warming = true
    warming_remaining = duration


func cancel_warming() -> void:
    warming = false
    warming_remaining = 0.0


func is_warming() -> bool:
    return warming


func enter_hide(feet_pos: Vector3, yaw_degrees: float, pitch_degrees: float) -> void:
    hidden = true
    cancel_warming()
    global_position = feet_pos
    velocity = Vector3.ZERO
    rotation.y = deg_to_rad(yaw_degrees)
    _pitch = deg_to_rad(pitch_degrees)
    _hidden_entry_pitch = _pitch
    _hidden_yaw_offset = 0.0
    _hidden_pitch_offset = 0.0
    if head != null:
        head.rotation = Vector3(_pitch, 0, 0)
    _crouch_amount = 1.0


func exit_hide(exit_pos: Vector3, yaw_degrees: float) -> void:
    hidden = false
    global_position = exit_pos
    velocity = Vector3.ZERO
    rotation.y = deg_to_rad(yaw_degrees)
    _pitch = 0.0
    _hidden_yaw_offset = 0.0
    _hidden_pitch_offset = 0.0
    _hidden_entry_pitch = 0.0
    if head != null:
        head.rotation = Vector3.ZERO
    _crouch_amount = 0.0


func look_target() -> InteractableObject:
    _ensure_built()
    if interact_ray == null or not interact_ray.is_colliding():
        return null
    var collider := interact_ray.get_collider()
    if collider is InteractableObject:
        return collider as InteractableObject
    # Панель двери / корпус предмета: ищем интерактив у родителя или среди детей.
    var node := collider as Node
    var depth := 0
    while node != null and depth < 5:
        if node is InteractableObject:
            return node as InteractableObject
        var found := node.find_child("Interactable", true, false)
        if found is InteractableObject:
            return found as InteractableObject
        node = node.get_parent()
        depth += 1
    return null


func set_viewmodel_item(item_id: String) -> void:
    _ensure_built()
    if item_id == _viewmodel_item or viewmodel == null:
        return
    _viewmodel_item = item_id
    for child in viewmodel.get_children():
        child.queue_free()
    if item_id.is_empty():
        return
    var visual := ItemPickup.build_visual(item_id)
    visual.scale = Vector3.ONE * 1.5
    visual.rotation_degrees = Vector3(18, -28, 8)
    viewmodel.add_child(visual)


func _physics_process(delta: float) -> void:
    if not _built:
        _ensure_built()
    if head == null:
        return
    var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * GRAVITY_MULT

    # Присед (или укрытие): меняем капсулу и высоту глаз.
    var want_crouch := false
    if not hidden and input_enabled:
        want_crouch = Input.is_action_pressed("crouch")
    if hidden:
        want_crouch = true
    _crouch_amount = lerpf(_crouch_amount, 1.0 if want_crouch else 0.0, clampf(delta * 9.0, 0.0, 1.0))
    var capsule := collision_shape.shape as CapsuleShape3D
    if capsule != null:
        capsule.height = lerpf(1.7, 1.05, _crouch_amount)
        collision_shape.position.y = capsule.height * 0.5
    _eye_height = lerpf(1.62, 1.02, _crouch_amount)
    head.position.y = _eye_height

    if warming:
        warming_remaining -= delta
        if Input.is_action_just_pressed("sprint") or Input.is_action_just_pressed("jump"):
            cancel_warming()
        elif warming_remaining <= 0.0:
            warming = false
            warming_finished.emit()

    # Выносливость: бег и задержка дыхания в укрытии.
    var sprinting := false
    if hidden:
        if Input.is_action_pressed("alt_use") and input_enabled:
            stamina = maxf(0.0, stamina - 34.0 * delta)
            _stamina_delay = 0.4
        else:
            _regen_stamina(delta)
    else:
        var input_vec_tmp := _read_input_vector()
        sprinting = input_enabled and (Input.is_action_pressed("sprint") or _touch_sprint) and input_vec_tmp.length() > 0.1 and stamina > 1.0 and not warming and _crouch_amount < 0.4
        if sprinting:
            stamina = maxf(0.0, stamina - 21.0 * delta)
            _stamina_delay = 0.9
        else:
            _regen_stamina(delta)
    stamina_changed.emit(stamina / 100.0)

    if hidden or not input_enabled:
        velocity.x = 0.0
        velocity.z = 0.0
        if not is_on_floor():
            velocity.y -= gravity * delta
        else:
            velocity.y = -0.5
        move_and_slide()
        _update_camera_roll(delta, 0.0, false)
        return

    var input_vec := _read_input_vector()
    var wish_dir := (transform.basis * Vector3(input_vec.x, 0, input_vec.y))
    wish_dir.y = 0.0
    if wish_dir.length() > 1.0:
        wish_dir = wish_dir.normalized()
    var speed := get_move_speed()
    if sprinting:
        speed = SPRINT_SPEED
    if warming:
        speed *= 0.35
    var target_horizontal := wish_dir * input_vec.length() * speed
    var accel := 11.0 if is_on_floor() else 3.2
    velocity.x = lerpf(velocity.x, target_horizontal.x, clampf(delta * accel, 0.0, 1.0))
    velocity.z = lerpf(velocity.z, target_horizontal.z, clampf(delta * accel, 0.0, 1.0))

    if is_on_floor():
        if _fall_speed > 4.0:
            landed_on_ground.emit(clampf(_fall_speed / 12.0, 0.3, 1.5))
        _fall_speed = 0.0
        if Input.is_action_just_pressed("jump") and _crouch_amount < 0.6:
            velocity.y = 5.1
    else:
        if velocity.y < 0.0:
            _fall_speed = maxf(_fall_speed, -velocity.y)
    velocity.y -= gravity * delta
    if velocity.y < -28.0:
        velocity.y = -28.0
    _was_on_floor = is_on_floor()

    var before_pos := global_position
    move_and_slide()

    # Шаги и покачивание.
    var horizontal_speed := Vector2(velocity.x, velocity.z).length()
    if is_on_floor() and horizontal_speed > 0.6:
        var stride := 2.15 if horizontal_speed > WALK_SPEED + 0.8 else 1.75
        _bob_phase += delta * horizontal_speed * stride
        var step_index := int(floor(_bob_phase / PI))
        if step_index != _last_bob_step:
            _last_bob_step = step_index
            _resolve_surface()
            stepped.emit(current_surface, global_position)
    var bob_x := sin(_bob_phase) * 0.028 if horizontal_speed > 0.6 else 0.0
    var bob_y := -absf(cos(_bob_phase)) * 0.035 if horizontal_speed > 0.6 else 0.0
    if camera != null:
        camera.position = Vector3(bob_x, bob_y, 0)
        var base_fov := 75.0
        if has_node("/root/Settings"):
            base_fov = float(get_node("/root/Settings").get("fov"))
        var target_fov := base_fov + (6.0 if sprinting else 0.0)
        camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))
    if viewmodel != null:
        var sway := clampf(horizontal_speed / SPRINT_SPEED, 0.0, 1.0)
        viewmodel.position = Vector3(0.26 + bob_x * 0.6, -0.22 + bob_y * 0.7 - (0.02 if warming else 0.0), -0.5)
        viewmodel.rotation_degrees = Vector3(-8.0 - sway * 5.0 - (14.0 if warming else 0.0), -14, 4)
    _update_camera_roll(delta, input_vec.x, Input.is_action_pressed("crouch"))

    if global_position.y < -5.0:
        # Страховка от проваливания сквозь мир.
        global_position.y = before_pos.y
        velocity = Vector3.ZERO


func _regen_stamina(delta: float) -> void:
    if _stamina_delay > 0.0:
        _stamina_delay -= delta
        return
    stamina = minf(100.0, stamina + 15.0 * delta)


func _read_input_vector() -> Vector2:
    if not input_enabled or hidden:
        return Vector2.ZERO
    var x := Input.get_axis("move_left", "move_right")
    var y := Input.get_axis("move_forward", "move_back")
    # Input.get_axis(forward, back): вперёд даёт отрицательный Y — так и нужно для базиса.
    var combined := Vector2(x, y) + _touch_move
    return combined.limit_length(1.0)


func _resolve_surface() -> void:
    if surface_resolver.is_valid():
        var result: Variant = surface_resolver.call(global_position)
        if result is String and str(result) != "":
            current_surface = str(result)
            return
    current_surface = "concrete"


func _update_camera_roll(delta: float, strafe: float, crouching: bool) -> void:
    if camera == null:
        return
    var target_roll := -strafe * 0.022 + (0.012 if crouching else 0.0)
    camera.rotation.z = lerpf(camera.rotation.z, target_roll, clampf(delta * 7.0, 0.0, 1.0))


func get_debug_text() -> String:
    return "Игрок %s | вынос %.0f | шум %.1f" % [str(global_position), stamina, get_noise_radius()]
