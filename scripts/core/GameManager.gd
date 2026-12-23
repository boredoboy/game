class_name GameManager
extends Node3D
## Корень игровой сцены: собирает мир, игрока, Сэма, NPC и все менеджеры,
## ведёт сюжет, маршрутизирует взаимодействия, приманки, концовки, сейвы и дебаг.

var world_builder: WorldBuilder
var player: Player
var sam: SamAltmanAI
var hud: HUD
var inventory: InventoryManager
var noise_manager: NoiseManager
var signal_manager: MegahertzSignalManager
var hallucination_manager: HallucinationManager
var quest_manager: QuestManager
var courier_manager: CourierManager
var random_events: RandomEventsManager
var ending_screen: EndingScreen

var engineers: Array = []
var drones: Array = []
var babushkas: Array = []
var cat: CatDistraction
var courier_npc: CourierNPC

var hardcore: bool = false
var started: bool = false
var loading_save: bool = false
var paused_game: bool = false
var ending_triggered: bool = false

var _elapsed: float = 0.0
var _phone_open: bool = false
var _inventory_open: bool = false
var _debug_open: bool = false
var _dialogue_context: String = ""
var _active_decoy_kind: String = ""
var _ddr5_in_freezer: bool = false
var _ddr5_in_pc_case: bool = false
var _ddr5_installed: bool = false
var _courier_paid: bool = false
var _board_spawned: bool = false
var _drop_explicit: bool = false
var _courier_arrived_at: float = -1.0
var _power_off: bool = false
var _tv_on: bool = false
var _radio_until: float = -1.0
var _kettle_hot_until: float = -1.0
var _microwave_cooldown_until: float = 0.0
var _spam_cooldown_until: float = 0.0
var _pc_screen_on: bool = false
var _cash_taken: Dictionary = {}
var _apartment_clues_seen: Dictionary = {}
var _district_shop_stock_collected: Dictionary = {}
var _thaw_pending: bool = false
var _door_by_player: bool = false
var _lift_target_y: float = 0.15
var _lift_moving: bool = false
var _breath_noise_timer: float = 0.0
var _phone_refresh_timer: float = 0.0
var _autosave_timer: float = 0.0
var _debug_info_timer: float = 0.0
var _router_sound_timer: float = 3.0
var _next_jammer_at: float = 85.0
var _lockpick_cooldown_until: float = 0.0
var _max_detection: float = 0.0
var _items_picked: int = 0
var _intro_step: int = 0
var _sam_debug_frozen: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _rng.randomize()
    hardcore = bool(Engine.get_meta("hardcore_mode", false)) if Engine.has_meta("hardcore_mode") else false
    var is_new_game := true
    if Engine.has_meta("new_game"):
        is_new_game = bool(Engine.get_meta("new_game", true))

    world_builder = WorldBuilder.new()
    add_child(world_builder)
    world_builder._build_all_once()

    noise_manager = NoiseManager.new()
    add_child(noise_manager)
    signal_manager = MegahertzSignalManager.new()
    add_child(signal_manager)
    hallucination_manager = HallucinationManager.new()
    add_child(hallucination_manager)
    quest_manager = QuestManager.new()
    add_child(quest_manager)
    courier_manager = CourierManager.new()
    add_child(courier_manager)
    random_events = RandomEventsManager.new()
    add_child(random_events)
    inventory = InventoryManager.new()
    add_child(inventory)

    _spawn_player()
    _spawn_actors()
    _spawn_starting_items()

    hud = HUD.new()
    add_child(hud)
    hud._ensure_built()
    _spawn_ending_screen()
    _connect_signals()
    _connect_world_interactables()
    _apply_quality()

    if is_new_game:
        _setup_new_game()
    else:
        started = true
        _load_saved_game()

    _refresh_input_state()
    hud.refresh_hotbar(inventory)
    player.set_viewmodel_item(inventory.selected_item_id())
    _elapsed = quest_manager.elapsed_time
    started = true


# ---------------------------------------------------------------- спавн
func _spawn_player() -> void:
    var player_scene := load("res://scenes/player/player.tscn") as PackedScene
    player = player_scene.instantiate() as Player
    add_child(player)
    player._ensure_built()
    var spawn_pos: Vector3 = world_builder.get_marker("player_spawn", Vector3(-4.5, 3.25, -11))
    var yaw: float = float(world_builder.markers.get("player_spawn_yaw", -35.0))
    player.reset_player(spawn_pos, yaw)
    player.surface_resolver = Callable(self, "_surface_at")
    player.camera.far = 120.0


func _spawn_actors() -> void:
    # Сэм
    var sam_scene := load("res://scenes/enemies/sam.tscn") as PackedScene
    sam = sam_scene.instantiate() as SamAltmanAI
    add_child(sam)
    sam._ensure_built()
    sam.player_ref = player
    sam.nav = world_builder.nav
    sam.hide_spots_provider = Callable(self, "_get_hide_spot_positions")
    var sam_spawn: Vector3 = world_builder.get_marker("sam_spawn", Vector3(20, 0, 16))
    var patrol_route: Array[int] = [100, 102, 136, 137, 103, 104, 139, 131, 139, 104, 110, 111, 112, 113, 114, 115, 113, 112, 111, 110, 104, 103, 136, 101]
    sam.setup_patrol(patrol_route, sam_spawn)

    # Бабушки на скамейке.
    var babushka_scene := load("res://scenes/npc/babushka.tscn") as PackedScene
    var bench_pos: Vector3 = world_builder.get_marker("bench_pos", Vector3(12, 0, -3.4))
    var names := ["Бабушка Зина", "Бабушка Валя", "Бабушка Рая"]
    for i in 3:
        var b := babushka_scene.instantiate() as BabushkaInformant
        b.babushka_name = names[i]
        add_child(b)
        b.setup_babushka(names[i], bench_pos + Vector3(-0.75 + float(i) * 0.75, 0, 0.32), 0.0)
        babushkas.append(b)

    # Кот.
    var cat_scene := load("res://scenes/npc/cat.tscn") as PackedScene
    cat = cat_scene.instantiate() as CatDistraction
    add_child(cat)
    cat.setup_cat([
        Vector3(17.4, 0, -10.4), Vector3(17.5, 0, -5.5), Vector3(12, 0, -3.4),
        Vector3(0, 0, 6), Vector3(-14, 0, 2), Vector3(12, 0, -3.4), Vector3(17.5, 0, -5.5),
        Vector3(17.4, 0, -10.4), Vector3(-6, 0, -10.2),
    ], Vector3(17.4, 0, -10.4))

    # Курьер (скрыт до прибытия).
    var courier_scene := load("res://scenes/npc/courier.tscn") as PackedScene
    courier_npc = courier_scene.instantiate() as CourierNPC
    add_child(courier_npc)
    courier_npc.set_present(false, world_builder.get_marker("courier_garage_pos", Vector3(36, 0, 8)), 120.0)

    # Хардкор: инженеры и дроны.
    var engineer_scene := load("res://scenes/enemies/engineer.tscn") as PackedScene
    var eng1 := engineer_scene.instantiate() as EngineerAI
    add_child(eng1)
    eng1.player_ref = player
    eng1.nav = world_builder.nav
    eng1.setup_patrol([101, 100, 102, 135, 102, 100, 136, 103], world_builder.get_marker("engineer1_spawn", Vector3(-20, 0, 20)))
    engineers.append(eng1)
    var eng2 := engineer_scene.instantiate() as EngineerAI
    add_child(eng2)
    eng2.player_ref = player
    eng2.nav = world_builder.nav
    eng2.setup_patrol([123, 124, 122, 121, 120, 113, 114, 115, 113, 122, 123], world_builder.get_marker("engineer2_spawn", Vector3(17.2, 6.4, -9.8)))
    engineers.append(eng2)

    var drone_scene := load("res://scenes/enemies/drone.tscn") as PackedScene
    var drone_points: Array = world_builder.markers.get("drone_patrol", [])
    for i in 2:
        var drone := drone_scene.instantiate() as HardcoreDrone
        add_child(drone)
        var pts: Array[Vector3] = []
        for idx in [i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 3]:
            if idx < drone_points.size() and drone_points[idx] is Vector3:
                pts.append(drone_points[idx])
        drone.setup_patrol(pts, 0)
        drones.append(drone)

    _set_hardcore_actors_visible(hardcore)


func _set_hardcore_actors_visible(value: bool) -> void:
    for eng in engineers:
        (eng as Node3D).visible = value
        (eng as Node3D).set_physics_process(value)
        (eng as Node3D).set_process(value)
    for drone in drones:
        (drone as Node3D).visible = value
        (drone as Node3D).set_physics_process(value)
        (drone as Node3D).set_process(value)
        if drone.has_method("setup_patrol"):
            drone.set("scan_enabled", value)


func _spawn_starting_items() -> void:
    _spawn_pickup("foil", world_builder.get_marker("foil_spawn", Vector3(5, 4.2, -19)), "foil")
    _spawn_pickup("tape", world_builder.get_marker("tape_spawn", Vector3(0.5, 4.2, -19)), "tape")
    _spawn_pickup("seeds", world_builder.get_marker("seeds_spawn", Vector3(3.4, 4.1, -16.8)), "seeds")
    _spawn_pickup("mug", world_builder.get_marker("mug_spawn", Vector3(3.9, 4.1, -17)), "mug")
    _spawn_pickup("tea", world_builder.get_marker("tea_spawn", Vector3(2.9, 4.1, -16.6)), "tea", 2)
    _spawn_pickup("energy_drink", world_builder.get_marker("energy_spawn", Vector3(3.4, 4.1, -16.3)), "energy_drink", 1)
    _spawn_pickup("ddr2", world_builder.get_marker("ddr2_spawn", Vector3(7.35, 4.0, -11.15)), "ddr2")
    _spawn_pickup("hdd", world_builder.get_marker("hdd_spawn", Vector3(6.9, 4.0, -9.95)), "hdd")
    _spawn_pickup("cable", world_builder.get_marker("cable_spawn", Vector3(7.5, 4.0, -10.3)), "cable")
    _spawn_pickup("hot_tea", world_builder.get_marker("tea_spawn", Vector3(3.2, 4.1, -17.3)), "hot_tea", 1)


func _spawn_ending_screen() -> void:
    var layer := CanvasLayer.new()
    layer.name = "EndingLayer"
    layer.layer = 20
    layer.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(layer)
    var scene := load("res://scenes/ui/ending_screen.tscn") as PackedScene
    ending_screen = scene.instantiate() as EndingScreen
    ending_screen.visible = false
    layer.add_child(ending_screen)
    ending_screen._ensure_built()
    ending_screen.restart_requested.connect(_on_end_restart)
    ending_screen.menu_requested.connect(_go_to_main_menu)


func _setup_new_game() -> void:
    inventory.add_item("ddr5", 1)
    inventory.add_item("keys", 1)
    quest_manager.reset_quest()
    courier_manager.start_courier()
    random_events.reset_events()
    signal_manager.reset_signal()
    hallucination_manager.reset_hallucination()
    hud.phone.push_message("Странное утро: в районе пропала связь, а у подъезда стоит чёрный электрокар. Твоя DDR5 дома? Проверь морозилку, корпус ПК или фольгу.")
    hud.phone.push_message("Курьер: Заказ принят. Материнская плата будет через 3 минуты. Наличными, как договаривались.")
    hud.show_toast("Сэм уже близко. Спрячь DDR5 (морозилка на кухне!) и не шуми.\nТелефон — Tab, инвентарь и крафт — I.", 7.0, Color(1.0, 0.4, 0.3))


# ---------------------------------------------------------------- сигналы
func _connect_signals() -> void:
    inventory.inventory_changed.connect(_on_inventory_changed)
    inventory.item_used.connect(_on_item_used)
    player.stepped.connect(_on_player_stepped)
    player.landed_on_ground.connect(_on_player_landed)
    player.warming_finished.connect(_on_warming_finished)
    noise_manager.noise_emitted.connect(sam.hear_noise)
    noise_manager.noise_emitted.connect(_on_noise_emitted)
    signal_manager.signal_locked.connect(_on_signal_locked)
    hallucination_manager.reached_maximum.connect(func() -> void: _trigger_ending("token"))
    hallucination_manager.stage_changed.connect(_on_hallucination_stage)
    quest_manager.quest_changed.connect(func(_stage: int, objective: String) -> void:
        hud.set_objective(objective, _timer_text())
    )
    courier_manager.courier_arrived.connect(_on_courier_arrived)
    courier_manager.courier_message.connect(_on_courier_message)
    courier_manager.board_delivery_ready.connect(_on_board_delivered)
    random_events.random_event.connect(_on_random_event)
    sam.caught_player.connect(func() -> void: _trigger_ending("training"))
    sam.spotted_player.connect(func(_pos: Vector3) -> void:
        for eng in engineers:
            (eng as EngineerAI).inform_suspected(_pos)
        hud.show_toast("Сэм тебя увидел! Беги, прячься или шуми приманкой.", 3.5, Color(1.0, 0.4, 0.35))
        AudioManager.play_sfx("alarm", -6.0)
    )
    sam.distraction_started.connect(_on_sam_distraction)
    cat.cat_distracted_sam.connect(func(pos: Vector3) -> void:
        if sam.get_state_name() != "CHASE":
            sam.delay_at(pos, 8.0, "cat")
            hud.show_toast("Кот перебежал Сэму дорогу — он споткнулся о смысл жизни на 8 секунд.", 4.0, Color(0.7, 1.0, 0.7))
    )
    for drone in drones:
        (drone as HardcoreDrone).drone_alarm.connect(_on_drone_alarm)
    for eng in engineers:
        (eng as EngineerAI).jammer_installed.connect(func(_dur: float) -> void:
            hud.show_toast("Инженеры включили глушилку: GPS и телефон глючат, запах мегагерц слабее.", 5.0, Color(1.0, 0.5, 0.4))
            hud.phone.push_message("Неизвестный номер: GPS недоступен. Это ненадолго.")
        )
        (eng as EngineerAI).lockpick_started.connect(func() -> void:
            hud.show_toast("Кто-то возится с замком твоей квартиры! Стучи, шуми или беги к двери.", 5.0, Color(1.0, 0.3, 0.25))
            AudioManager.play_sfx_3d("knock", world_builder.get_marker("apartment_door_pos", Vector3(8, 3.2, -12.5)), -4.0, 20.0)
        )
        (eng as EngineerAI).task_completed.connect(_on_engineer_task_completed)
    # HUD
    hud.resume_requested.connect(func() -> void: _set_pause(false))
    hud.save_requested.connect(func() -> void: save_game_now(false))
    hud.restart_requested.connect(_on_end_restart)
    hud.menu_requested.connect(_go_to_main_menu)
    hud.settings_toggled_pause.connect(func() -> void:
        hud.settings_panel.visible = not hud.settings_panel.visible
        if hud.settings_panel.visible:
            hud.settings_panel.refresh_from_settings()
    )
    hud.settings_panel.settings_applied.connect(_apply_quality)
    hud.phone.drop_chosen.connect(_on_drop_chosen)
    hud.dialogue.choice_selected.connect(_on_dialogue_choice)
    hud.inventory_ui.use_requested.connect(func() -> void: inventory.use_selected())
    hud.inventory_ui.drop_requested.connect(drop_selected_item)
    hud.inventory_ui.craft_requested.connect(_on_craft_requested)
    hud.inventory_ui.slot_selected.connect(func(index: int) -> void:
        inventory.set_selected(index)
        AudioManager.play_sfx("ui_click", -12.0)
    )
    hud.inventory_ui.slots_swapped.connect(func(from_index: int, to_index: int) -> void:
        inventory.move_slot(from_index, to_index)
        inventory.set_selected(to_index)
    )
    hud.debug_panel.command_requested.connect(execute_debug_command)
    hud.debug_panel.panel_opened.connect(func() -> void:
        _debug_open = true
        _refresh_input_state()
    )
    hud.debug_panel.panel_closed.connect(func() -> void:
        _debug_open = false
        _refresh_input_state()
    )
    # Двери мира.
    for door_value in world_builder.doors.values():
        var door := door_value as Door
        if door != null:
            door.door_moved.connect(_on_door_moved)
            door.door_locked_attempt.connect(_on_door_locked_attempt)


func _connect_world_interactables() -> void:
    for node in get_tree().get_nodes_in_group("interactables"):
        var inter := node as InteractableObject
        if inter != null and not inter.interacted.is_connected(_on_interactable_triggered):
            inter.interacted.connect(_on_interactable_triggered)


# ---------------------------------------------------------------- качество
func _apply_quality() -> void:
    if world_builder == null or player == null:
        return
    var sun := world_builder.markers.get("sun", null) as DirectionalLight3D
    if sun != null:
        sun.shadow_enabled = Settings.shadows_enabled()
    var we := world_builder.get_node_or_null("WorldEnvironment") as WorldEnvironment
    if we != null and we.environment != null:
        match str(Settings.get("quality_preset")):
            "very_low":
                we.environment.fog_density = 0.03
            "low":
                we.environment.fog_density = 0.02
            "high":
                we.environment.fog_density = 0.007
            _:
                we.environment.fog_density = 0.012
    player.camera.far = Settings.view_distance()
    _ensure_dust_particles()


func _ensure_dust_particles() -> void:
    if world_builder.get_node_or_null("DustParticles") != null:
        var existing := world_builder.get_node("DustParticles") as CPUParticles3D
        existing.amount = Settings.particle_amount()
        existing.emitting = existing.amount > 0
        return
    var amount := Settings.particle_amount()
    if amount <= 0:
        return
    var particles := CPUParticles3D.new()
    particles.name = "DustParticles"
    particles.amount = amount
    particles.lifetime = 9.0
    particles.preprocess = 9.0
    particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    particles.emission_box_extents = Vector3(26, 3, 24)
    particles.direction = Vector3(0, -1, 0)
    particles.spread = 180.0
    particles.initial_velocity_min = 0.05
    particles.initial_velocity_max = 0.2
    particles.gravity = Vector3.ZERO
    particles.scale_amount_min = 0.6
    particles.scale_amount_max = 1.4
    var mesh := SphereMesh.new()
    mesh.radius = 0.015
    mesh.height = 0.03
    mesh.radial_segments = 6
    mesh.rings = 3
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color = Color(0.9, 0.9, 0.95, 0.35)
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mesh.material = mat
    particles.mesh = mesh # у CPUParticles3D свойство называется mesh, не draw_pass_1
    particles.position = Vector3(0, 3.5, 2)
    particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    world_builder.add_child(particles)


# ---------------------------------------------------------------- ввод и UI-состояния
func _ui_blocking() -> bool:
    return paused_game or ending_triggered or _phone_open or _inventory_open or _debug_open or (hud != null and hud.dialogue.is_open)


func _refresh_input_state() -> void:
    if player == null:
        return
    var blocking := _ui_blocking()
    player.input_enabled = not blocking
    if blocking or DisplayServer.is_touchscreen_available():
        # На сенсорном устройстве мышь не захватываем: обзор — пальцем, курсор не нужен.
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    else:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
    if ending_triggered:
        return
    if event.is_action_pressed("debug_panel"):
        return # обрабатывает DebugPanel
    if event.is_action_pressed("pause_game"):
        if _debug_open:
            hud.debug_panel.set_open(false)
            return
        if hud.settings_panel.visible:
            hud.settings_panel.visible = false
            return
        if _phone_open:
            _set_phone_open(false)
            return
        if _inventory_open:
            _set_inventory_open(false)
            return
        if hud.dialogue.is_open:
            hud.dialogue.close_dialogue()
            _refresh_input_state()
            return
        _set_pause(not paused_game)
        return
    if paused_game:
        return
    if event.is_action_pressed("phone"):
        if _inventory_open:
            _set_inventory_open(false)
        _set_phone_open(not _phone_open)
        return
    if event.is_action_pressed("inventory_panel"):
        if _phone_open:
            _set_phone_open(false)
        _set_inventory_open(not _inventory_open)
        return
    if _phone_open or _inventory_open or _debug_open or hud.dialogue.is_open:
        return
    if event is InputEventMouseButton:
        var mb := event as InputEventMouseButton
        if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
            inventory.cycle_selection(-1)
            AudioManager.play_sfx("ui_click", -16.0)
            return
        if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            inventory.cycle_selection(1)
            AudioManager.play_sfx("ui_click", -16.0)
            return
    for i in 5:
        if event.is_action_pressed("slot_%d" % (i + 1)):
            inventory.set_selected(i)
            AudioManager.play_sfx("ui_click", -14.0)
            return
    if event.is_action_pressed("interact"):
        _handle_interact_key()
        return
    if event.is_action_pressed("drop_item"):
        drop_selected_item()
        return
    if event.is_action_pressed("use_item"):
        var target := player.look_target()
        if target != null and target.interaction_enabled:
            target.trigger_interaction()
        else:
            inventory.use_selected()
        return


func _handle_interact_key() -> void:
    if player.hidden:
        _exit_hide()
        return
    var target := player.look_target()
    if target != null and target.interaction_enabled:
        target.trigger_interaction()


func _set_phone_open(value: bool) -> void:
    _phone_open = value
    hud.phone.set_phone_open(value)
    if value:
        _phone_refresh_timer = 0.0
        _refresh_phone()
        AudioManager.play_sfx("phone_beep", -8.0)
    _refresh_input_state()


func _set_inventory_open(value: bool) -> void:
    _inventory_open = value
    hud.inventory_ui.set_inventory_open(value)
    if value:
        hud.inventory_ui.refresh(inventory)
    _refresh_input_state()


func _set_pause(value: bool) -> void:
    if ending_triggered:
        return
    paused_game = value
    get_tree().paused = value
    hud.set_pause_open(value)
    _refresh_input_state()


func _on_end_restart() -> void:
    get_tree().paused = false
    Engine.set_meta("hardcore_mode", hardcore)
    Engine.set_meta("new_game", true)
    get_tree().change_scene_to_file("res://scenes/main/game.tscn")


func _go_to_main_menu() -> void:
    get_tree().paused = false
    get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")


# ---------------------------------------------------------------- цикл
func _process(delta: float) -> void:
    if paused_game:
        return
    _elapsed += delta
    quest_manager.elapsed_time = _elapsed
    if ending_triggered:
        return
    _update_intro_toasts()
    _update_prompt()
    _update_hud_bars()
    _update_router_leds(delta)
    _update_lift(delta)
    _update_engineer_scheduler(delta)
    _update_courier_auto_drop()
    _update_periodic_noises(delta)
    _update_doors_for_actors()
    _update_warming_hud()
    _update_music_intensity()

    if _phone_open:
        _phone_refresh_timer -= delta
        if _phone_refresh_timer <= 0.0:
            _phone_refresh_timer = 0.3
            _refresh_phone()
    _autosave_timer += delta
    if _autosave_timer >= 25.0:
        _autosave_timer = 0.0
        save_game_now(true)
    if hud.debug_panel.is_open:
        _debug_info_timer -= delta
        if _debug_info_timer <= 0.0:
            _debug_info_timer = 0.25
            hud.debug_panel.update_info(_debug_text())


func _physics_process(delta: float) -> void:
    if paused_game or ending_triggered:
        return
    courier_manager.update_courier(delta, true)
    random_events.update_events(delta, _elapsed > 20.0)
    _update_signal(delta)
    _update_hallucination(delta)
    _update_breathing_noise(delta)


func _timer_text() -> String:
    var left := int(courier_manager.get_time_left())
    if courier_manager.arrived:
        return _status_line()
    return "Курьер через %d:%02d · Сэм: %s" % [left / 60, left % 60, sam.get_state_name() if sam != null else "—"]


func _status_line() -> String:
    return "DDR5: %s · Хардкор: %s" % [_ddr5_status_text(), "да" if hardcore else "нет"]


func _ddr5_status_text() -> String:
    var info := _get_ddr5_info()
    match str(info.get("state", "none")):
        "frozen":
            return "в морозилке (сигнала нет)"
        "pc_case":
            return "в корпусе ПК (−50%)"
        "shielded":
            return "в фольге (невидима)"
        "carried":
            return "у тебя в руках — её чует радар!"
        "dropped":
            return "лежит на земле"
        "installed":
            return "установлена в ПК"
        _:
            return "не найдена"


func _update_intro_toasts() -> void:
    if _intro_step == 0 and _elapsed > 6.0:
        _intro_step = 1
        hud.show_toast("Связь глючит. У подъезда — чёрный электрокар OpenAI.\nСэм ходит по дворам с планшетом-радаром.", 5.0, Color(0.6, 0.85, 1.0))
    elif _intro_step == 1 and _elapsed > 30.0:
        _intro_step = 2
        hud.show_toast("Курьер выехал. Материнская плата приедет через ~3 минуты.\nА пока — прячь память и собирай наличные по району.", 5.0, Color(1.0, 0.85, 0.55))


func _update_hud_bars() -> void:
    hud.update_bars(signal_manager.detection, hallucination_manager.value, player.stamina / 100.0, sam.get_state_name(), sam.awareness)
    hud.set_hallucination_intensity(hallucination_manager.get_shader_intensity(), bool(Settings.get("post_process_enabled")))
    hud.set_objective(quest_manager.get_objective_text(), _timer_text())


func _update_music_intensity() -> void:
    var target := 0.15
    match sam.get_state_name():
        "CHASE":
            target = 1.0
        "INVESTIGATE":
            target = 0.5
        "SEARCH":
            target = 0.6
        "DISTRACTED":
            target = 0.3
        "DELAYED":
            target = 0.35
    AudioManager.set_music_intensity(lerpf(AudioManager.get_music_intensity(), target, 0.08))


func _update_warming_hud() -> void:
    if player.is_warming():
        var frac := 1.0 - clampf(player.warming_remaining / 5.0, 0.0, 1.0)
        hud.set_progress("Отогреваешь DDR5 в руках… не беги", frac)
    else:
        hud.set_progress("", -1.0)


func _update_router_leds(delta: float) -> void:
    var det := signal_manager.detection
    var blink_speed := 2.0 + det * 0.14
    var phase := sin(Time.get_ticks_msec() / 1000.0 * blink_speed) > -0.2
    for mat_variant in world_builder.router_led_materials:
        var led_mat := mat_variant as StandardMaterial3D
        if led_mat != null:
            led_mat.emission_energy_multiplier = 2.6 if phase else 0.25
    _router_sound_timer -= delta
    if det > 35.0 and _router_sound_timer <= 0.0:
        _router_sound_timer = randf_range(1.2, 3.0) * lerpf(1.6, 0.5, det / 100.0)
        AudioManager.play_sfx_3d("router_static", world_builder.get_marker("router_pos", player.global_position), -14.0, 10.0)


func _update_periodic_noises(delta: float) -> void:
    if _tv_on:
        _rng.seed = int(_elapsed * 10.0)
        if randf() < delta * 0.08:
            noise_manager.emit_noise(world_builder.get_marker("tv_pos", player.global_position), 5.0, "tv", 0.7)
    if _radio_until > _elapsed and randf() < delta * 0.05:
        noise_manager.emit_noise(world_builder.get_marker("radio_pos", player.global_position), 9.0, "radio", 0.8)


func _update_doors_for_actors() -> void:
    var actors: Array[Node3D] = [sam]
    for eng in engineers:
        if hardcore:
            actors.append(eng as Node3D)
    for door_value in world_builder.doors.values():
        var door := door_value as Door
        if door == null or door.is_open or door.locked:
            continue
        for actor in actors:
            if actor.global_position.distance_to(door.global_position) < 1.9:
                _door_by_player = false
                door.set_open(true)
                break


func _update_lift(delta: float) -> void:
    if world_builder.lift_cabin == null:
        return
    var cabin := world_builder.lift_cabin
    if _lift_moving:
        var target_y := _lift_target_y + 0.15
        cabin.position.y = move_toward(cabin.position.y, target_y, delta * 1.5)
        if absf(cabin.position.y - target_y) < 0.05:
            _lift_moving = false
            AudioManager.play_sfx_3d("lift_ding", Vector3(12.6, _lift_target_y, -18), -8.0, 16.0)


func _update_engineer_scheduler(_delta: float) -> void:
    if not hardcore or ending_triggered:
        return
    # Глушилка каждые ~75 секунд.
    if _elapsed >= _next_jammer_at:
        _next_jammer_at = _elapsed + randf_range(65.0, 90.0)
        var any_jammer := false
        for eng in engineers:
            if (eng as EngineerAI).jammer_active:
                any_jammer = true
        if not any_jammer and not engineers.is_empty():
            var eng0 := engineers[0] as EngineerAI
            if eng0.task_id == "patrol":
                eng0.set_task("jammer", Vector3(18.7, 0, -11.0))
                hud.show_toast("Инженер в кожанке идёт ставить глушилку к электрощитку…", 4.0, Color(1.0, 0.55, 0.4))
    # Вскрытие двери, если Сэм встревожен, а квартира заперта.
    var apt_door := world_builder.get_door("apartment")
    if apt_door != null and apt_door.locked and _elapsed >= _lockpick_cooldown_until:
        var sam_interest := signal_manager.detection > 45.0 or sam.get_state_name() == "INVESTIGATE" or sam.get_state_name() == "SEARCH"
        if sam_interest and engineers.size() > 1:
            var eng1 := engineers[1] as EngineerAI
            if eng1.task_id == "patrol":
                _lockpick_cooldown_until = _elapsed + 50.0
                eng1.set_task("pick_lock", world_builder.get_marker("apartment_door_pos", Vector3(8.8, 3.2, -12.5)) + Vector3(0.9, 0, 0))


func _on_engineer_task_completed(task_id: String) -> void:
    if task_id == "pick_lock":
        var apt_door := world_builder.get_door("apartment")
        if apt_door != null:
            apt_door.locked = false
            hud.show_toast("Инженер вскрыл замок квартиры! Дверь больше не защищает.", 5.0, Color(1.0, 0.3, 0.25))
        _lockpick_cooldown_until = _elapsed + 40.0


func _update_courier_auto_drop() -> void:
    if courier_manager.arrived and _courier_arrived_at > 0.0 and not _drop_explicit:
        if quest_manager.current_stage == QuestManager.STAGE_CHOOSE_DROP and _elapsed - _courier_arrived_at > 25.0:
            _drop_explicit = true
            courier_manager.choose_drop(quest_manager.drop_point)
            _refresh_quest_progress()
            hud.show_toast("Курьер выбрал точку сам: %s." % ("крыша" if quest_manager.drop_point == "roof" else "за гаражами"), 4.0, Color(1.0, 0.85, 0.55))


func _debug_text() -> String:
    var lines := ""
    lines += "FPS: %d\n" % int(Engine.get_process_frames() / maxf(_elapsed, 0.01)) if _elapsed > 1.0 else "FPS: …\n"
    lines += "%s\n" % player.get_debug_text()
    lines += "%s\n" % sam.get_debug_text()
    lines += "%s\n" % signal_manager.get_debug_text()
    lines += "Шизофрениометр: %.0f%% (стадия %d)\n" % [hallucination_manager.value, hallucination_manager.get_stage()]
    lines += "%s\n" % courier_manager.get_debug_text()
    lines += "%s\n" % noise_manager.get_debug_text()
    lines += "%s\n" % world_builder.nav.get_debug_text(player.global_position)
    lines += "Квест: стадия %d · фейки %d · хардкор %s\n" % [quest_manager.current_stage, quest_manager.fake_decoy_successes, str(hardcore)]
    lines += "Событие: %s · инженеры %d · дроны %d" % [random_events.last_event, engineers.size(), drones.size()]
    return lines


# ---------------------------------------------------------------- сигнал и шиза
func _get_ddr5_info() -> Dictionary:
    var pc_pos: Vector3 = world_builder.get_marker("pc_case_pos", Vector3(7.3, 3.55, -11.3))
    var fridge_pos: Vector3 = world_builder.get_marker("fridge_pos", Vector3(7.15, 3.2, -18.2))
    if _ddr5_installed:
        return {"state": "installed", "pos": pc_pos}
    if _ddr5_in_freezer:
        return {"state": "frozen", "pos": fridge_pos + Vector3(0, 1.5, 0)}
    if _ddr5_in_pc_case:
        return {"state": "pc_case", "pos": pc_pos}
    var slot_info := inventory.find_ddr5_location()
    if not slot_info.is_empty():
        var state_name := "shielded" if str(slot_info.get("item_id", "")) == "shielded_ddr5" else "carried"
        return {"state": state_name, "pos": player.global_position + Vector3(0, 1.0, 0)}
    for node in get_tree().get_nodes_in_group("item_pickups"):
        var pickup := node as ItemPickup
        if pickup != null and (pickup.item_id == "ddr5" or pickup.item_id == "shielded_ddr5"):
            var st := "shielded" if pickup.item_id == "shielded_ddr5" else "dropped"
            return {"state": st, "pos": pickup.global_position}
    return {"state": "none", "pos": player.global_position}


func _room_factor_for_pos(pos: Vector3) -> float:
    if pos.y > 1.0 and pos.x > -21.0 and pos.x < 21.0 and pos.z > -21.0 and pos.z < -6.0:
        return 0.72
    return 1.0


func _jammer_any_active() -> bool:
    if not hardcore:
        return false
    for eng in engineers:
        if (eng as EngineerAI).jammer_active:
            return true
    return false


func _update_signal(delta: float) -> void:
    var info := _get_ddr5_info()
    var state_name := str(info.get("state", "none"))
    var pos: Vector3 = info.get("pos", player.global_position)
    signal_manager.update_signal(delta, sam.global_position, pos, state_name, _jammer_any_active(), _room_factor_for_pos(pos))
    _max_detection = maxf(_max_detection, signal_manager.detection)


func _on_signal_locked(pos: Vector3, from_decoy: bool) -> void:
    if ending_triggered:
        return
    if from_decoy and _active_decoy_kind != "":
        sam.alert_to_position(pos, _active_decoy_kind, signal_manager.decoy_remaining)
        hud.show_toast("Радар Сэма засёк сигнал! (Это может быть твоя приманка…)", 4.0, Color(1.0, 0.6, 0.3))
    else:
        sam.alert_to_position(pos, "scent", 0.0)
        hud.show_toast("Планшет Сэма нашёл твою DDR5! Сигнал тянут к тебе.", 4.5, Color(1.0, 0.35, 0.3))
        AudioManager.play_sfx("tablet_beep", -4.0)


func _compute_darkness() -> float:
    if player.hidden:
        var spot := _active_hide_spot()
        if spot != null and spot.spot_id == "wardrobe":
            return 0.98
        return 0.62
    if _power_off:
        return 0.88
    if player.global_position.y > 1.0 and player.global_position.x > -21.0 and player.global_position.x < 21.0 and player.global_position.z > -21.0 and player.global_position.z < -6.0:
        var best := 99.0
        for node in get_tree().get_nodes_in_group("all_lights"):
            var light := node as OmniLight3D
            if light != null and light.light_energy > 0.1:
                best = minf(best, light.global_position.distance_to(player.global_position))
        return clampf(1.0 - best / 8.0, 0.25, 1.0)
    return 0.35


func _update_hallucination(delta: float) -> void:
    var sam_dist := sam.global_position.distance_to(player.global_position) if sam != null else -1.0
    hallucination_manager.update_hallucination(delta, {
        "darkness": _compute_darkness(),
        "in_hide": player.hidden,
        "sam_distance": sam_dist,
        "jammer": _jammer_any_active(),
    })
    if hallucination_manager.tick_false_events(delta):
        _fire_false_hallucination_event()


func _on_hallucination_stage(stage: int) -> void:
    if stage == 1:
        hud.show_toast("Шёпот из вентиляции… Что-то не так с головой. Выпей чаю, посмотри телевизор.", 5.0, Color(0.85, 0.65, 1.0))
    elif stage == 2:
        hud.show_toast("Ложные шаги, звонки и сообщения. Не верь глазам. Чай. Телевизор. Свет.", 5.0, Color(0.9, 0.55, 1.0))
    elif stage == 3:
        hud.show_toast("Экран заполняется символами OpenAI…", 4.0, Color(0.9, 0.5, 1.0))


var _hologram: MeshInstance3D
var _hologram_until: float = -1.0


func _fire_false_hallucination_event() -> void:
    var stage := hallucination_manager.get_stage()
    var roll := randf()
    if stage >= 2 and roll < 0.35:
        _spawn_hologram()
        AudioManager.play_sfx("whisper", -6.0)
        hud.show_toast("Голограмма OpenAI мигнула перед глазами…", 3.0, Color(0.7, 0.85, 1.0))
    elif roll < 0.62:
        AudioManager.play_sfx_3d("whisper", player.global_position + Vector3(0, 0.4, 0), -8.0, 8.0)
        hud.show_toast("Шёпот: «…мегагерцы… токены…»", 3.0, Color(0.8, 0.7, 1.0))
    elif roll < 0.85:
        hud.phone.push_message("Неизвестный номер: ТЫ ОДИН ИЗ НАС. ТОКЕНЫ РЯДОМ.")
        hud.show_toast("Пришло странное сообщение. Проверь телефон (Tab).", 3.5, Color(0.85, 0.65, 1.0))
        AudioManager.play_sfx("phone_ring", -10.0)
    else:
        # Ложные шаги за спиной — Сэм может пойти туда проверить (шутка шизы).
        var behind := player.global_position - player.global_transform.basis.z * -4.0
        noise_manager.emit_noise(behind + Vector3(0, 0.5, 0), 8.0, "false_steps", 0.8)
        hud.show_toast("Шаги за спиной… Там никого. Наверное.", 3.0, Color(0.85, 0.65, 1.0))


func _spawn_hologram() -> void:
    if _hologram != null and is_instance_valid(_hologram):
        _hologram.queue_free()
    _hologram = MeshInstance3D.new()
    var tm := TorusMesh.new()
    tm.inner_radius = 0.35
    tm.outer_radius = 0.5
    var mat := StandardMaterial3D.new()
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color = Color(0.55, 0.9, 1.0, 0.55)
    mat.emission_enabled = true
    mat.emission = Color(0.55, 0.9, 1.0)
    mat.emission_energy_multiplier = 2.0
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    tm.material = mat
    _hologram.mesh = tm
    var forward_pos := player.global_position - player.global_transform.basis.z * 3.0 + Vector3(0, 1.5, 0)
    _hologram.global_position = forward_pos
    _hologram.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_hologram)
    _hologram_until = _elapsed + 2.2


func _update_breathing_noise(delta: float) -> void:
    if player.hidden and player.get_noise_radius() > 0.0:
        _breath_noise_timer -= delta
        if _breath_noise_timer <= 0.0:
            _breath_noise_timer = 0.9
            noise_manager.emit_noise(player.global_position + Vector3(0, 1.1, 0), 5.0, "breathing", 1.0)


# ---------------------------------------------------------------- шаги/поверхности
func _surface_at(pos: Vector3) -> String:
    var inside_building := pos.x > -21.0 and pos.x < 21.0 and pos.z > -21.0 and pos.z < -6.0 and pos.y < 11.0
    if inside_building and pos.y > 2.9:
        if pos.x > -13.0 and pos.x < 9.0 and pos.z > -21.0 and pos.z < -7.5:
            if pos.x > -1.0 and pos.z < -15.0:
                return "linoleum"
            if pos.x < -8.4 and pos.z < -15.4:
                return "tile"
            return "wood"
    if inside_building:
        return "concrete"
    if pos.z > 25.5:
        return "asphalt"
    if pos.x > -26.0 and pos.x < -3.0 and pos.z > 4.0 and pos.z < 19.0:
        return "grass"
    if pos.x > -23.0 and pos.x < -14.0 and pos.z > 5.0 and pos.z < 14.0:
        return "metal"
    return "asphalt"


func _on_player_stepped(surface_name: String, world_pos: Vector3) -> void:
    var stream_name := "step_" + surface_name
    AudioManager.play_sfx(stream_name, -9.0)
    var radius := player.get_noise_radius()
    if radius > 0.0:
        var factor := 1.0
        match surface_name:
            "wood":
                factor = 1.3
            "tile":
                factor = 1.1
            "grass":
                factor = 0.65
            "metal":
                factor = 1.15
        noise_manager.emit_noise(world_pos + Vector3(0, 0.4, 0), radius * factor, player.get_noise_kind(), 1.0)


func _on_player_landed(intensity: float) -> void:
    AudioManager.play_sfx("step_" + player.current_surface, -6.0)
    noise_manager.emit_noise(player.global_position, 9.0 * intensity, "landing", intensity)


func _on_noise_emitted(world_pos: Vector3, _radius: float, kind: String, _intensity: float) -> void:
    # Громкие шумы прерывают вскрытие замка инженером.
    if hardcore and (kind == "microwave_decoy" or kind == "alarm" or kind == "explosion" or kind == "landing"):
        for eng in engineers:
            var e := eng as EngineerAI
            if e.task_id == "pick_lock" and e.global_position.distance_to(world_pos) < 10.0:
                e.interrupt_pick()
                hud.show_toast("Инженер отвлёкся на шум и бросил замок!", 4.0, Color(0.7, 1.0, 0.7))


# ---------------------------------------------------------------- предметы
func spawn_pickup_public(item_id: String, pos: Vector3, state_name: String = "") -> ItemPickup:
    return _spawn_pickup(item_id, pos, state_name, 1)


func _spawn_pickup(item_id: String, pos: Vector3, state_name: String = "", count: int = 1) -> ItemPickup:
    var pickup := ItemPickup.new()
    pickup.position = pos
    pickup.add_to_group("item_pickups")
    add_child(pickup)
    pickup.setup(item_id, count, state_name)
    pickup.landed.connect(_on_pickup_landed)
    var area := pickup.get_node_or_null("Interactable") as InteractableObject
    if area != null:
        area.interacted.connect(_on_interactable_triggered)
    return pickup


func _on_pickup_landed(pickup: ItemPickup) -> void:
    if loading_save:
        return
    var pos := pickup.global_position
    AudioManager.play_sfx_3d("drop", pos, -10.0, 18.0)
    match pickup.item_id:
        "fake_ddr5":
            signal_manager.set_decoy(pos, 15.0)
            _active_decoy_kind = "fake_ddr5"
            noise_manager.emit_noise(pos, 28.0, "fake_ddr5", 1.0)
            hud.show_toast("Фейковая DDR5 блестит в темноте. Сэм уже смотрит планшет…", 4.0, Color(0.6, 0.85, 1.0))
        "hdd_decoy":
            signal_manager.set_decoy(pos, 20.0)
            _active_decoy_kind = "hdd_decoy"
            noise_manager.emit_noise(pos, 28.0, "hdd_decoy", 1.0)
            hud.show_toast("HDD с «весами» лежит на земле. Сэм не устоит.", 4.0, Color(0.6, 0.85, 1.0))
        "ddr5", "shielded_ddr5":
            noise_manager.emit_noise(pos, 7.0, "dropped_item", 1.0)
        _:
            noise_manager.emit_noise(pos, 4.5, "dropped_item", 0.8)


func pickup_item(pickup: ItemPickup) -> bool:
    if player.hidden:
        return false
    var data := pickup.collect_data()
    var remaining := inventory.add_item(str(data["item_id"]), int(data["count"]), str(data["state"]))
    if remaining >= int(data["count"]):
        hud.show_toast("Инвентарь полон (5 слотов). Выбрось что-нибудь (G) или скрафти (I).", 4.0, Color(1.0, 0.6, 0.4))
        return false
    _items_picked += 1
    if str(data["item_id"]) == "motherboard":
        quest_manager.board_picked_up = true
        _board_spawned = false
        hud.show_toast("Материнская плата у тебя! Теперь домой — к компьютеру.", 5.0, Color(0.5, 1.0, 0.6))
        AudioManager.play_sfx("success", -4.0)
        _refresh_quest_progress()
    if str(data["item_id"]) == "shielded_ddr5":
        signal_manager.activate_shield(30.0)
        hud.show_toast("Память в фольге: радар её не видит 30 секунд.", 4.0, Color(0.8, 0.85, 0.9))
    var item_data := ItemDatabase.get_item(str(data["item_id"]))
    if item_data != null:
        hud.show_toast("Взято: %s ×%d" % [item_data.display_name, int(data["count"]) - remaining], 3.0, Color(0.55, 0.95, 0.65))
    AudioManager.play_sfx_3d("pickup", pickup.global_position, -8.0, 12.0)
    if remaining > 0:
        pickup.item_count = remaining
    else:
        pickup.queue_free()
    # Подбор настоящей DDR5 снимает «морозильную» метку только через отогрев у ПК/ЛКМ.
    return true


func drop_selected_item() -> void:
    if _ui_blocking() or player.hidden or ending_triggered:
        return
    var data := inventory.take_selected(1)
    if data.is_empty():
        return
    var forward := -player.global_transform.basis.z
    var spawn_pos := player.global_position + forward * 0.85 + Vector3(0, 1.25, 0)
    var pickup := _spawn_pickup(str(data["item_id"]), spawn_pos, str(data["state"]), int(data["count"]))
    pickup.linear_velocity = forward * 1.4 + Vector3(0, 0.6, 0) + player.velocity * 0.25
    pickup.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
    AudioManager.play_sfx("drop", -8.0)


func _on_inventory_changed() -> void:
    hud.refresh_hotbar(inventory)
    player.set_viewmodel_item(inventory.selected_item_id())
    if _inventory_open:
        hud.inventory_ui.refresh(inventory)
    var cash_count := inventory.count_item("cash")
    quest_manager.cash_seen = cash_count
    if cash_count >= 3 and courier_manager.arrived and not _courier_paid:
        hud.show_toast("Все 3 пачки наличных собраны!", 4.0, Color(0.6, 1.0, 0.7))
    _refresh_quest_progress()


func _on_item_used(item_id: String) -> void:
    match item_id:
        "energy_drink":
            inventory.consume_selected_one()
            player.stamina = minf(100.0, player.stamina + 50.0)
            AudioManager.play_sfx_3d("pickup", player.global_position, -10.0, 6.0)
            hud.show_toast("Энергетик: выносливость восстановлена. Руки чуть трясутся — это шиза на минималках.", 4.0, Color(0.75, 1.0, 0.5))
        "hot_tea":
            inventory.consume_selected_one()
            hallucination_manager.apply_calm(24.0, 30.0)
            AudioManager.play_sfx("success", -10.0)
            hud.show_toast("Горячий чай. Голова проясняется, шёпот отступает.", 4.0, Color(1.0, 0.8, 0.6))
        "seeds":
            inventory.consume_selected_one()
            hallucination_manager.apply_calm(3.0, 8.0)
            noise_manager.emit_noise(player.global_position, 3.0, "crunch", 0.6)
            hud.show_toast("Щёлкаешь семечки. Бабушки одобряют.", 3.0, Color(0.9, 0.85, 0.6))
        "ddr5":
            var slot := inventory.get_selected_slot()
            if str(slot.get("state", "")) == "frozen":
                _thaw_pending = true
                player.start_warming(5.0)
                hud.show_toast("Отогреваешь ледяную DDR5 в руках… стой спокойно 5 секунд.", 5.0, Color(0.75, 0.9, 1.0))
            else:
                hud.show_toast("DDR5 в руках светится для радара Сэма. Спрячь её: морозилка, корпус ПК или фольга.", 5.0, Color(1.0, 0.55, 0.4))
        "shielded_ddr5":
            signal_manager.activate_shield(30.0)
            hud.show_toast("Фольга держит сигнал тихим ещё 30 секунд.", 3.5, Color(0.85, 0.9, 0.95))
        "fake_ddr5":
            hud.show_toast("Фейк нужно выбросить на землю (G) — Сэм поверит и зависнет на 15 секунд.", 4.5, Color(0.6, 0.85, 1.0))
        "hdd_decoy":
            hud.show_toast("Выброси HDD (G): Сэм подключит его к планшету на 20 секунд.", 4.5, Color(0.6, 0.85, 1.0))
        "motherboard":
            hud.show_toast("Материнская плата цела. Домой, к системному блоку!", 4.0, Color(0.6, 0.9, 0.7))
        "keys":
            var door := world_builder.get_door("apartment")
            var locked_txt := "заперта" if door != null and door.locked else "открыта/не заперта"
            hud.show_toast("Ключи при тебе. Дверь квартиры сейчас: %s. E у двери — открыть/запереть." % locked_txt, 4.0, Color(0.9, 0.9, 0.8))
        "kcas_psu":
            hud.show_toast("БП KCAS. Что-то в нём кричит «не включай». E у ПК установит его.", 4.5, Color(1.0, 0.6, 0.35))
        "tea":
            hud.show_toast("Пакетик чая сам не заварится: нужна кружка и кипяток (чайник на кухне, крафт — I).", 4.5, Color(1.0, 0.85, 0.6))
        "cash":
            hud.show_toast("Наличные — курьеру за материнскую плату. Не трать на энергетики.", 4.0, Color(0.8, 0.9, 0.7))
        "tape":
            hud.show_toast("Изолента + DDR2 = фейковая DDR5 в крафте (I).", 4.0, Color(0.6, 0.8, 1.0))
        "foil":
            hud.show_toast("Фольга: крафт экранированной DDR5 (I) или приманка в микроволновке.", 4.0, Color(0.85, 0.9, 0.95))
        _:
            var data := ItemDatabase.get_item(item_id)
            hud.show_toast("%s: %s" % [data.display_name if data != null else item_id, data.description if data != null else ""], 4.0, Color(0.85, 0.9, 0.95))


func _on_craft_requested(recipe: RecipeData) -> void:
    if recipe == null:
        return
    if recipe.result_id == "hot_tea" and _elapsed > _kettle_hot_until:
        hud.show_toast("Вода в чайнике остыла. Вскипяти чайник на кухне (E) и крафти сразу.", 4.5, Color(1.0, 0.7, 0.5))
        return
    if inventory.craft(recipe):
        var data := ItemDatabase.get_item(recipe.result_id)
        hud.show_toast("Скрафчено: %s" % (data.display_name if data != null else recipe.result_id), 4.0, Color(0.6, 1.0, 0.7))
        AudioManager.play_sfx("success", -8.0)
        if recipe.result_id == "shielded_ddr5":
            signal_manager.activate_shield(30.0)
            _on_ddr5_hidden()
            hud.show_toast("Фольга включена: 30 секунд полной невидимости для радара.", 4.0, Color(0.85, 0.9, 0.95))
        if recipe.result_id == "fake_ddr5":
            hud.show_toast("Выброси фейк (G) подальше от себя — Сэм изучит его 15 секунд.", 4.5, Color(0.6, 0.85, 1.0))
        hud.inventory_ui.refresh(inventory)
    else:
        hud.show_toast("Не хватает ингредиентов для крафта.", 3.5, Color(1.0, 0.6, 0.45))


func _on_warming_finished() -> void:
    if not _thaw_pending:
        return
    _thaw_pending = false
    for slot in inventory.slots:
        if str(slot.get("item_id", "")) == "ddr5" and str(slot.get("state", "")) == "frozen":
            slot["state"] = ""
    inventory.inventory_changed.emit()
    quest_manager.ddr5_frozen_now = false
    quest_manager.refresh_objective()
    AudioManager.play_sfx("success", -6.0)
    hud.show_toast("DDR5 отогрелась. Теперь её можно ставить в плату (E у ПК).", 5.0, Color(0.7, 0.95, 1.0))


# ---------------------------------------------------------------- квесты/курьер
func _refresh_quest_progress() -> void:
    if quest_manager == null:
        return
    var target_stage := quest_manager.current_stage
    if quest_manager.board_picked_up or quest_manager.motherboard_installed:
        target_stage = QuestManager.STAGE_INSTALL if quest_manager.motherboard_installed else QuestManager.STAGE_RETURN_HOME
        if quest_manager.current_stage == QuestManager.STAGE_BOOT:
            target_stage = QuestManager.STAGE_BOOT
    elif _board_spawned or _courier_paid:
        target_stage = QuestManager.STAGE_GET_BOARD
    elif courier_manager.arrived:
        if inventory.count_item("cash") >= 3:
            target_stage = QuestManager.STAGE_PAY_COURIER if _drop_explicit else QuestManager.STAGE_CHOOSE_DROP
        else:
            target_stage = QuestManager.STAGE_COLLECT_CASH
    else:
        target_stage = QuestManager.STAGE_WAIT_COURIER if quest_manager.intro_hide_done else QuestManager.STAGE_INTRO
    if target_stage != quest_manager.current_stage:
        quest_manager.set_stage(target_stage)
    else:
        quest_manager.refresh_objective()


func _on_ddr5_hidden() -> void:
    quest_manager.ddr5_hidden_once = true
    quest_manager.intro_hide_done = true
    _refresh_quest_progress()


func _on_courier_message(text: String) -> void:
    hud.phone.push_message(text)
    hud.show_toast("Сообщение: " + text, 5.5, Color(0.65, 0.9, 1.0))
    AudioManager.play_sfx("phone_ring", -8.0)


func _on_courier_arrived(drop_point: String) -> void:
    _courier_arrived_at = _elapsed
    quest_manager.drop_point = drop_point
    _place_courier_at_drop()
    _refresh_quest_progress()
    hud.show_toast("Курьер в точке сброса! Нужны 3 пачки наличных (карта в телефоне — Tab).", 6.0, Color(0.6, 1.0, 0.7))
    AudioManager.play_sfx("success", -6.0)


func _place_courier_at_drop() -> void:
    var point := courier_manager.drop_point
    quest_manager.drop_point = point
    if point == "roof":
        courier_npc.set_present(true, world_builder.get_marker("courier_roof_pos", Vector3(4.6, 9.6, -16.2)), -120.0)
        if world_builder.van_garage != null:
            world_builder.van_garage.visible = false
    else:
        courier_npc.set_present(true, world_builder.get_marker("courier_garage_pos", Vector3(36.2, 0, 8.2)), 120.0)
        if world_builder.van_garage != null:
            world_builder.van_garage.visible = true


func _on_drop_chosen(point_id: String) -> void:
    if point_id != "garage" and point_id != "roof":
        return
    if _board_spawned or _courier_paid:
        hud.show_toast("Плата уже в точке сброса — поздно менять.", 4.0, Color(1.0, 0.7, 0.5))
        return
    _drop_explicit = true
    courier_manager.choose_drop(point_id)
    quest_manager.drop_point = point_id
    if courier_manager.arrived:
        _place_courier_at_drop()
    _refresh_quest_progress()
    _refresh_phone()
    hud.show_toast("Точка сброса: %s." % ("крыша подъезда" if point_id == "roof" else "за гаражами"), 4.0, Color(0.65, 0.95, 0.75))


func _pay_courier() -> void:
    if not courier_manager.arrived:
        hud.show_toast("Курьер ещё не приехал.", 3.5, Color(1.0, 0.7, 0.5))
        return
    if inventory.count_item("cash") < 3:
        hud.show_toast("Курьер: «Три пачки. Не хватает %d. Ищи: тумбочка дома, почтовый ящик, техпомещение в подвале.»" % (3 - inventory.count_item("cash")), 6.0, Color(1.0, 0.75, 0.5))
        return
    _courier_paid = true
    inventory.remove_item("cash", 3)
    courier_manager.schedule_board_delivery(6.0)
    courier_npc.set_present(false, courier_npc.global_position, 0.0)
    if world_builder.van_garage != null and courier_manager.drop_point == "garage":
        world_builder.van_garage.visible = false
    hud.phone.push_message("Курьер: Деньги получены. Плата — в точке сброса через несколько секунд. Бывай, брат.")
    hud.show_toast("Оплачено! Курьер убежал. Плата появится в точке сброса через ~6 секунд.", 5.5, Color(0.6, 1.0, 0.7))
    AudioManager.play_sfx("cash", -6.0)
    _refresh_quest_progress()


func _on_board_delivered(drop_point: String) -> void:
    if _board_spawned:
        return
    _board_spawned = true
    var pos := world_builder.get_marker("drop_roof_pos", Vector3(3.5, 9.65, -16.5)) if drop_point == "roof" else world_builder.get_marker("drop_garage_pos", Vector3(37.5, 0.15, 9.5))
    pos.y += 0.35
    var pickup := _spawn_pickup("motherboard", pos, "", 1)
    pickup.linear_velocity = Vector3.ZERO
    noise_manager.emit_noise(pos, 8.0, "drop", 0.8)
    hud.phone.push_message("Курьер: Плата на месте. Удачи — и спрячься от лысого.")
    hud.show_toast("Материнская плата в точке сброса! Сэм может её учуять — быстро домой.", 6.0, Color(0.55, 1.0, 0.65))
    _refresh_quest_progress()


func _refresh_phone() -> void:
    if hud == null or hud.phone == null:
        return
    var jammed := _jammer_any_active()
    var status := courier_manager.get_status_text(jammed)
    if player.hidden:
        status += "\nТы в укрытии. Дыхание слышно, если не держать ПКМ."
    var timer_text := "DDR5: " + _ddr5_status_text()
    if not courier_manager.arrived:
        var left := int(courier_manager.get_time_left())
        timer_text += " · Курьер: %d:%02d" % [left / 60, left % 60]
    var courier_pos := Vector3(-100, -10, -100)
    if courier_manager.arrived:
        courier_pos = courier_npc.global_position if courier_npc.courier_present else (world_builder.get_marker("drop_roof_pos", Vector3.ZERO) if courier_manager.drop_point == "roof" else world_builder.get_marker("drop_garage_pos", Vector3.ZERO))
    var drop_pos := world_builder.get_marker("drop_roof_pos", Vector3(3.5, 9.6, -16.5)) if courier_manager.drop_point == "roof" else world_builder.get_marker("drop_garage_pos", Vector3(37.5, 0, 9.5))
    var sam_watched := sam.get_state_name() == "CHASE" or signal_manager.detection > 25.0 or sam.awareness > 40.0
    hud.phone.refresh_info(status, timer_text, player.global_position, sam.global_position, courier_pos, drop_pos, jammed or not sam_watched)


# ---------------------------------------------------------------- взаимодействия
func _on_interactable_triggered(interactable: InteractableObject) -> void:
    if ending_triggered or _ui_blocking():
        return
    if interactable is HideSpot:
        _enter_hide(interactable as HideSpot)
        return
    var iid := interactable.interaction_id
    if iid.begins_with("apartment_object:"):
        _inspect_courtyard_apartment_object(iid)
        return
    if iid.begins_with("district_enter_"):
        var enter_area_id := iid.trim_prefix("district_enter_")
        _district_transition("district_%s_inside" % enter_area_id)
        return
    if iid.begins_with("district_exit_"):
        var exit_area_id := iid.trim_prefix("district_exit_")
        _district_transition("district_%s_outside" % exit_area_id)
        return
    if iid == "district_shop_register":
        var register_pos := world_builder.get_marker("district_shop_inside", player.global_position)
        AudioManager.play_sfx_3d("cash", register_pos, -12.0, 8.0)
        hud.show_toast("Пятёрочка у дома: кассир шепчет — «после полуночи только наличные». На полках консервы, чай и батарейки.", 5.0, Color(1.0, 0.83, 0.55))
        return
    if iid.begins_with("district_shop_stock:"):
        _take_district_shop_stock(iid.trim_prefix("district_shop_stock:"))
        return
    if iid.begins_with("district_shop_aisle:") or iid in ["district_shop_cooler", "district_shop_produce", "district_shop_bakery", "district_shop_basket"]:
        _inspect_district_shop(iid)
        return
    if iid.begins_with("door:"):
        _interact_door(iid.substr(5))
        return
    if iid == "pickup":
        var pickup := _find_pickup_ancestor(interactable)
        if pickup != null:
            pickup_item(pickup)
        return
    match iid:
        "fridge":
            _interact_fridge()
        "pc_case":
            _interact_pc_case()
        "pc_old":
            _interact_pc()
        "microwave":
            _interact_microwave()
        "kettle":
            _kettle_hot_until = _elapsed + 45.0
            AudioManager.play_sfx_3d("microwave_hum", world_builder.get_marker("kettle_pos", player.global_position), -10.0, 8.0)
            noise_manager.emit_noise(player.global_position, 4.0, "kettle", 0.7)
            hud.show_toast("Чайник закипел. Теперь крафти горячий чай: чай + кружка (I).", 4.5, Color(1.0, 0.85, 0.6))
        "tv":
            _set_tv(not _tv_on)
        "router":
            hud.show_toast("Роутер: индикаторы мигают тем быстрее, чем ближе Сэм к сигналу DDR5. Сейчас запах %.0f%%." % signal_manager.detection, 4.5, Color(0.6, 0.9, 1.0))
            AudioManager.play_sfx_3d("router_static", world_builder.get_marker("router_pos", player.global_position), -12.0, 8.0)
        "cash_apartment", "cash_mailbox", "cash_basement":
            _take_cash(iid)
        "fusebox":
            _set_power_off(not _power_off)
        "intercom":
            var pos := world_builder.get_marker("intercom_pos", player.global_position)
            AudioManager.play_sfx_3d("phone_ring", pos, -6.0, 20.0)
            noise_manager.emit_noise(pos, 20.0, "intercom", 1.0)
            hud.show_toast("Домофон орёт на весь двор. Сэм услышал.", 4.0, Color(1.0, 0.6, 0.4))
        "toilet":
            var pos2: Vector3 = world_builder.get_marker("toilet_pos", player.global_position)
            AudioManager.play_sfx_3d("flush", pos2, -8.0, 12.0)
            noise_manager.emit_noise(pos2, 12.0, "flush", 1.0)
            hud.show_toast("Смыв слышит весь подъезд.", 3.5, Color(0.8, 0.9, 1.0))
        "radio":
            _radio_until = _elapsed + 20.0
            AudioManager.play_sfx_3d("radio_on", world_builder.get_marker("radio_pos", player.global_position), -8.0, 10.0)
            noise_manager.emit_noise(world_builder.get_marker("radio_pos", player.global_position), 10.0, "radio", 0.9)
            hud.show_toast("Радио включилось на 20 секунд. Хорошая приманка.", 4.0, Color(0.9, 0.85, 0.6))
        "lift_call":
            _call_lift()
        "neighbor_door":
            var floor_y: float = floorf(player.global_position.y / 3.2) * 3.2
            var npos := Vector3(10.5, floor_y + 1.2, -19.2)
            AudioManager.play_sfx_3d("knock", npos, -8.0, 12.0)
            noise_manager.emit_noise(npos, 8.0, "knock", 0.8)
            var lines := ["За дверью тишина. Сосед притворяется, что его нет.", "Соседка открывает на цепочку: «Мальчик, Сэм опять ходит?»", "Из-за двери: «Я ничего не знаю про мегагерцы!»"]
            hud.show_toast(lines[randi_range(0, lines.size() - 1)], 4.0, Color(0.85, 0.88, 0.95))
        "cat_pet":
            if cat != null:
                cat.meow_at_player()
            hallucination_manager.apply_calm(4.0, 10.0)
            hud.show_toast("Кот мурлычет. Голова проясняется.", 3.5, Color(0.8, 1.0, 0.8))
        "babushka":
            _start_babushka_dialogue()
        "courier":
            _start_courier_dialogue()
        "roof_sign":
            if quest_manager.current_stage == QuestManager.STAGE_GET_BOARD:
                hud.show_toast("На крыше, у вентиляции, что-то блестит платой…", 4.0, Color(0.6, 1.0, 0.7))
            else:
                hud.show_toast("Люк на крышу открыт. Отсюда виден весь район — и Сэм видит тебя.", 4.5, Color(0.8, 0.9, 1.0))
        _:
            if interactable.get_prompt_title() != "":
                hud.show_toast(interactable.get_prompt_title(), 3.5, Color(0.85, 0.9, 0.95))


func _take_district_shop_stock(item_id: String) -> void:
    if _district_shop_stock_collected.has(item_id):
        hud.show_toast("На кассе больше ничего не осталось. Найденные товары уже у тебя.", 3.0, Color(0.8, 0.85, 0.92))
        return
    if not ItemDatabase.ALL_IDS.has(item_id):
        hud.show_toast("На упаковке неразборчивый штрихкод.", 2.5, Color(0.8, 0.8, 0.8))
        return
    var leftover := inventory.add_item(item_id, 1)
    if leftover > 0:
        hud.show_toast("Инвентарь заполнен — освободь слот перед тем, как взять товар.", 3.0, Color(1.0, 0.72, 0.55))
        return
    _district_shop_stock_collected[item_id] = true
    var item_data := ItemDatabase.get_item(item_id)
    var item_name := item_data.display_name if item_data != null else item_id
    hud.show_toast("Забрал забытый товар: %s. Загляни в инвентарь (I)." % item_name, 3.8, Color(0.8, 1.0, 0.78))
    AudioManager.play_sfx_3d("pickup", player.global_position, -14.0, 7.0)


func _inspect_district_shop(interaction_id: String) -> void:
    match interaction_id:
        "district_shop_cooler":
            noise_manager.emit_noise(player.global_position, 3.0, "cooler_door", 0.45)
            hud.show_toast("Компрессор холодильника включается с дребезгом. Витрина полна дешёвых напитков и холодного воздуха.", 4.2, Color(0.75, 0.9, 1.0))
        "district_shop_produce":
            hud.show_toast("На ящиках мелом написано: «яблоки — 89, картошка — по договорённости». Один ценник перевёрнут.", 4.0, Color(0.85, 1.0, 0.78))
        "district_shop_bakery":
            hud.show_toast("Хлеб ещё тёплый. На дне корзины лежит записка: «после закрытия дверь не запирать».", 4.0, Color(1.0, 0.84, 0.62))
        "district_shop_basket":
            hud.show_toast("Пластиковая корзина скрипит. На ручке маркером выведено: «для своих — бесплатно».", 3.8, Color(0.92, 0.8, 0.55))
        _:
            var aisle_index := int(interaction_id.get_slice(":", 1))
            var aisle_messages := [
                "Крупы, макароны и пачка соли с датой производства из будущего.",
                "Чай, печенье и пустая коробка, изнутри которой доносится тихий звон.",
                "Консервы аккуратно выставлены этикетками наружу. На одной написано «не открывать».",
                "Батарейки, лампочки и изолента. На ценнике — номер квартиры, а не цена."
            ]
            if aisle_index >= 0 and aisle_index < aisle_messages.size():
                hud.show_toast(aisle_messages[aisle_index], 4.0, Color(1.0, 0.88, 0.62))


func _inspect_courtyard_apartment_object(interaction_id: String) -> void:
    var parts := interaction_id.split(":")
    if parts.size() != 3:
        return
    var home_key := parts[1]
    var object_index := int(parts[2])
    var profile: Dictionary = world_builder.markers.get("district_home_profile_%s" % home_key, {})
    var objects: Array = profile.get("objects", [])
    if object_index < 0 or object_index >= objects.size():
        return
    var item: Dictionary = objects[object_index]
    var clue_id := "%s:%02d" % [home_key, object_index]
    if _apartment_clues_seen.has(clue_id):
        hud.show_toast("Ты уже осматривал эту вещь. История жильца: %s" % str(profile.get("resident", "сосед")), 3.0, Color(0.75, 0.85, 0.95))
        return
    _apartment_clues_seen[clue_id] = true
    var kind := str(item.get("kind", ""))
    var p: Vector3 = player.global_position
    if kind == "radio" or kind == "computer":
        noise_manager.emit_noise(p, 7.0 if kind == "radio" else 4.0, "apartment_%s" % kind, 0.65)
        AudioManager.play_sfx_3d("router_static", p, -18.0, 8.0)
    elif kind == "tools":
        hallucination_manager.apply_calm(1.5, 4.0)
    var clue_text := str(item.get("text", "Обычная вещь соседей."))
    var resident := str(profile.get("resident", "Житель"))
    hud.show_toast("%s · %s: %s" % [resident, str(item.get("title", "Находка")), clue_text], 6.0, Color(0.88, 0.84, 0.68))
    hud.phone.push_message("Соседская история %s · %s: %s" % [home_key, str(item.get("title", "Находка")), clue_text])
    if _apartment_clues_seen.size() >= _courtyard_clue_total():
        hud.phone.push_message("Ты выслушал истории всего нового подъезда. Соседи знают, кому можно доверить ключи.")
        hud.show_toast("Все истории соседей собраны. В подъезде больше не кажется, что ты здесь чужой.", 6.0, Color(0.72, 1.0, 0.78))


func _courtyard_clue_total() -> int:
    var total := 0
    for marker_name in world_builder.markers:
        var marker_key := str(marker_name)
        if not marker_key.begins_with("district_home_profile_"):
            continue
        var profile: Dictionary = world_builder.markers.get(marker_key, {})
        var objects: Array = profile.get("objects", [])
        total += objects.size()
    return total


func _district_transition(marker_name: String) -> void:
    var destination: Vector3 = world_builder.get_marker(marker_name, player.global_position)
    var exit_yaw := float(world_builder.markers.get("%s_yaw" % marker_name, 180.0 if marker_name.ends_with("_outside") else 0.0))
    player.exit_hide(destination, exit_yaw)
    hud.set_hidden_ui(false)
    if marker_name.ends_with("_inside"):
        var home_suffix := marker_name.trim_prefix("district_").trim_suffix("_inside")
        var profile_key := "district_home_profile_%s" % home_suffix
        if world_builder.markers.has(profile_key):
            var resident_name := str(world_builder.markers.get("district_home_resident_%s" % home_suffix, "Сосед"))
            var resident_story := str(world_builder.markers.get("district_home_story_%s" % home_suffix, "В квартире тихо."))
            hud.show_toast("%s. %s" % [resident_name, resident_story], 5.5, Color(0.88, 0.82, 0.68))
        else:
            hud.show_toast("Вы вошли внутрь.", 2.2, Color(0.75, 0.9, 1.0))
    else:
        hud.show_toast("Вы вышли на улицу.", 2.2, Color(0.75, 0.9, 1.0))


func _find_pickup_ancestor(node: Node) -> ItemPickup:
    var current: Node = node
    var depth := 0
    while current != null and depth < 6:
        if current is ItemPickup:
            return current as ItemPickup
        current = current.get_parent()
        depth += 1
    return null


func _update_prompt() -> void:
    if _ui_blocking() or player == null or player.hidden or ending_triggered:
        hud.set_interact_prompt("", "")
        return
    var target := player.look_target()
    if target == null or not target.interaction_enabled:
        hud.set_interact_prompt("", "")
        return
    var title := target.get_prompt_title()
    var hint := target.get_prompt_hint()
    target.clear_custom_prompt()
    var iid := target.interaction_id
    if iid.begins_with("door:"):
        title = _door_prompt(iid.substr(5))[0]
        hint = _door_prompt(iid.substr(5))[1]
    elif iid == "fridge":
        if _ddr5_in_freezer:
            title = "Достать DDR5 из морозилки (заморожена)"
            hint = "E — взять ледяную память"
        elif inventory.find_ddr5_location().get("item_id", "") == "ddr5" or inventory.find_ddr5_location().get("item_id", "") == "shielded_ddr5":
            title = "Спрятать DDR5 в морозилке"
            hint = "E — сигнал упадёт до нуля. Потом отогрей в руках (5 сек)"
        else:
            title = "Морозилка"
            hint = "Здесь нет твоей DDR5"
    elif iid == "pc_case":
        if _ddr5_in_pc_case:
            title = "Забрать DDR5 из корпуса ПК"
            hint = "E — в инвентарь (сигнал снова полный)"
        elif not inventory.find_ddr5_location().is_empty() and _ddr5_in_freezer == false:
            title = "Спрятать DDR5 в старом корпусе"
            hint = "E — сигнал −50%, пока память внутри"
        else:
            title = "Старый системный блок"
            hint = "Пустой корпус. Сюда можно спрятать DDR5"
    elif iid == "pickup":
        var pickup := _find_pickup_ancestor(target)
        if pickup != null:
            var data := ItemDatabase.get_item(pickup.item_id)
            title = "Взять: " + (data.display_name if data != null else pickup.item_id)
            hint = "E — в инвентарь"
            if pickup.item_state == "frozen":
                hint = "E — взять (память ледяная, отогреешь у ПК)"
    elif iid == "courier":
        if inventory.count_item("cash") >= 3 and courier_manager.arrived and not _courier_paid:
            title = "Отдать курьеру 3 пачки наличных"
            hint = "E — получить материнскую плату"
        else:
            title = "Курьер"
            hint = "E — поговорить"
    elif target is HideSpot:
        title = (target as HideSpot).spot_title
        hint = "E — спрятаться (ПКМ — задержать дыхание)"
    hud.set_interact_prompt(title, hint)


func _door_prompt(door_id: String) -> Array:
    var door := world_builder.get_door(door_id)
    if door == null:
        return ["Дверь", "E — открыть"]
    if door.locked:
        if door_id == "apartment" and inventory.has_item("keys"):
            return ["Отпереть дверь квартиры (ключи)", "E — замок щёлкнет"]
        return ["Заперто", "Нет ключа"]
    if door.is_open:
        return ["Закрыть дверь", "E — закрыть (тихо!)"]
    return ["Открыть дверь", "E — открыть"]


func _interact_door(door_id: String) -> void:
    var door := world_builder.get_door(door_id)
    if door == null:
        return
    if door.locked and not door.is_open:
        if door_id == "apartment" and inventory.has_item("keys"):
            door.locked = false
            _door_by_player = true
            door.set_open(true)
            AudioManager.play_sfx_3d("pickup", door.global_position, -12.0, 8.0)
            hud.show_toast("Дверь квартиры отперта ключом.", 3.5, Color(0.8, 0.95, 0.8))
            # Сразу перезапираем для следующего закрытия: игрок запрёт повторным E на закрытой двери.
            return
        _on_door_locked_attempt(door)
        return
    # Закрытие запертой Сэмом/игроком двери квартиры повторным действием запирает её,
    # если у игрока есть ключи и дверь именно квартирная.
    _door_by_player = true
    var was_open := door.is_open
    door.toggle_by_player()
    if door_id == "apartment" and was_open and not door.is_open and inventory.has_item("keys"):
        door.locked = true
        hud.show_toast("Дверь квартиры заперта на ключ. Сэм повозится снаружи.", 4.0, Color(0.75, 0.95, 0.8))


func _on_door_moved(door: Door, is_open_now: bool) -> void:
    if loading_save:
        return
    var sound_name := "door_creak" if is_open_now else "door_close"
    AudioManager.play_sfx_3d(sound_name, door.global_position, -8.0, 18.0)
    var radius := 8.0
    if door.door_id == "apartment":
        radius = 13.0
    elif door.door_id == "entrance":
        radius = 11.0
    noise_manager.emit_noise(door.global_position + Vector3(0, 1.1, 0), radius, "door", 1.0)
    if door.door_id == "apartment" and is_open_now and not _door_by_player and not ending_triggered:
        hud.show_toast("Дверь квартиры открыта! Это не ты…", 4.5, Color(1.0, 0.35, 0.3))
    _door_by_player = false


func _on_door_locked_attempt(door: Door) -> void:
    AudioManager.play_sfx_3d("knock", door.global_position, -8.0, 14.0)
    noise_manager.emit_noise(door.global_position, 6.0, "locked_door", 0.8)
    if door.door_id == "apartment":
        hud.show_toast("Заперто. Нужны ключи (они у тебя в инвентаре — E отопрёт).", 4.0, Color(1.0, 0.75, 0.5))
    else:
        hud.show_toast("Заперто чужим замком. Трогать опасно.", 4.0, Color(0.85, 0.88, 0.95))


func _active_hide_spot() -> HideSpot:
    if world_builder == null or player == null:
        return null
    var nearest: HideSpot = null
    var best_distance := 1.8
    for node in get_tree().get_nodes_in_group("interactables"):
        if node is HideSpot:
            var candidate := node as HideSpot
            var distance := player.global_position.distance_to(candidate.hide_camera_pos)
            if distance < best_distance:
                nearest = candidate
                best_distance = distance
    return nearest


func _get_hide_spot_positions() -> Array:
    var out: Array = []
    for node in get_tree().get_nodes_in_group("interactables"):
        if node is HideSpot:
            out.append((node as HideSpot).hide_camera_pos)
    return out


func _enter_hide(spot: HideSpot) -> void:
    player.enter_hide(spot.hide_camera_pos, spot.hide_yaw_degrees, spot.hide_pitch_degrees)
    hud.set_hidden_ui(true)
    hud.show_toast("Укрытие: %s. Дыши тихо (ПКМ — задержать дыхание). E — выйти." % spot.spot_title, 4.5, Color(0.8, 0.9, 1.0))
    AudioManager.play_sfx_3d("door_close", player.global_position, -16.0, 6.0)


func _exit_hide() -> void:
    var spot := _active_hide_spot()
    if spot != null:
        player.exit_hide(spot.exit_pos, spot.exit_yaw_degrees)
    else:
        player.exit_hide(player.global_position + Vector3(0, 0, 1.2), 0.0)
    hud.set_hidden_ui(false)
    AudioManager.play_sfx_3d("door_close", player.global_position, -16.0, 6.0)


func _interact_fridge() -> void:
    var fridge_pos: Vector3 = world_builder.get_marker("fridge_pos", Vector3(7.15, 3.2, -18.2))
    if _ddr5_in_freezer:
        _ddr5_in_freezer = false
        inventory.add_item("ddr5", 1, "frozen")
        quest_manager.ddr5_frozen_now = true
        AudioManager.play_sfx_3d("door_close", fridge_pos, -10.0, 10.0)
        hud.show_toast("Достал ледяную DDR5 из морозилки. Перед установкой отогрей её в руках (ЛКМ с ней в слоте или E у ПК).", 5.5, Color(0.75, 0.9, 1.0))
        quest_manager.refresh_objective()
        return
    var slot_info := inventory.find_ddr5_location()
    if slot_info.is_empty():
        hud.show_toast("В морозилке только пельмени. DDR5 у тебя нет в инвентаре.", 4.0, Color(0.85, 0.9, 0.95))
        return
    var id := str(slot_info.get("item_id", "ddr5"))
    inventory.remove_item(id, 1)
    _ddr5_in_freezer = true
    quest_manager.ddr5_frozen_now = true
    AudioManager.play_sfx_3d("door_close", fridge_pos, -10.0, 10.0)
    noise_manager.emit_noise(fridge_pos, 4.0, "fridge", 0.6)
    hud.show_toast("DDR5 спрятана среди пельменей. Сигнал — ноль. Не забудь отогреть перед установкой!", 5.5, Color(0.6, 0.95, 0.8))
    _on_ddr5_hidden()
    _refresh_quest_progress()


func _interact_pc_case() -> void:
    var case_pos: Vector3 = world_builder.get_marker("pc_case_pos", Vector3(7.3, 3.55, -11.3))
    if _ddr5_in_pc_case:
        _ddr5_in_pc_case = false
        inventory.add_item("ddr5", 1, "")
        AudioManager.play_sfx_3d("pickup", case_pos, -10.0, 8.0)
        hud.show_toast("DDR5 вынута из старого корпуса. Сигнал снова во весь голос.", 4.5, Color(1.0, 0.7, 0.45))
        return
    if _ddr5_in_freezer:
        hud.show_toast("DDR5 сейчас в морозилке. Достань её оттуда (E у холодильника).", 4.0, Color(0.85, 0.9, 0.95))
        return
    var slot_info := inventory.find_ddr5_location()
    if slot_info.is_empty():
        hud.show_toast("Старый корпус пустой и пахнет пылью. Положи сюда DDR5 — сигнал упадёт вдвое.", 4.5, Color(0.85, 0.9, 0.95))
        return
    var id2 := str(slot_info.get("item_id", "ddr5"))
    if str(slot_info.get("state", "")) == "frozen":
        hud.show_toast("Ледяную планку сначала отогрей в руках (ЛКМ с DDR5 в выбранном слоте).", 4.5, Color(0.75, 0.9, 1.0))
        return
    inventory.remove_item(id2, 1)
    _ddr5_in_pc_case = true
    AudioManager.play_sfx_3d("door_close", case_pos, -12.0, 8.0)
    hud.show_toast("DDR5 внутри старого системника. Сигнал −50%, но Сэм всё равно может прийти проверить.", 5.0, Color(0.7, 0.95, 0.8))
    _on_ddr5_hidden()
    _refresh_quest_progress()


func _interact_pc() -> void:
    # KCAS-ветка имеет приоритет после установки блока.
    if quest_manager.kcas_installed:
        _trigger_ending("kcas")
        return
    if quest_manager.kcas_available and inventory.has_item("kcas_psu") and not quest_manager.motherboard_installed:
        inventory.remove_item("kcas_psu", 1)
        quest_manager.kcas_installed = true
        _set_pc_screen(true, Color(0.4, 0.15, 0.05))
        AudioManager.play_sfx_3d("knock", world_builder.get_marker("pc_pos", player.global_position), -8.0, 10.0)
        hud.show_toast("Ты установил БП KCAS в корпус. Пахнет… озоном и дешёвым пластиком. E ещё раз — включить?..", 5.5, Color(1.0, 0.55, 0.35))
        return
    if quest_manager.motherboard_installed:
        _set_pc_screen(true, Color(0.55, 0.95, 0.65))
        quest_manager.set_stage(QuestManager.STAGE_DONE)
        _trigger_ending("legalization")
        return
    var has_board := inventory.has_item("motherboard")
    var ddr_info := inventory.find_ddr5_location()
    var has_ddr := not ddr_info.is_empty()
    if has_board and has_ddr:
        if str(ddr_info.get("state", "")) == "frozen":
            _thaw_pending = true
            player.start_warming(5.0)
            hud.show_toast("Память ледяная! Отогреваешь её в руках — стой спокойно 5 секунд, потом нажми E у ПК снова.", 5.5, Color(0.75, 0.9, 1.0))
            return
        var ddr_id := str(ddr_info.get("item_id", "ddr5"))
        inventory.remove_item("motherboard", 1)
        inventory.remove_item(ddr_id, 1)
        quest_manager.motherboard_installed = true
        _ddr5_installed = true
        _ddr5_in_freezer = false
        _ddr5_in_pc_case = false
        _set_pc_screen(true, Color(0.5, 0.9, 0.6))
        AudioManager.play_sfx_3d("pc_boot", world_builder.get_marker("pc_pos", player.global_position), -6.0, 12.0)
        hud.show_toast("Плата и DDR5 установлены! Осталось включить компьютер (E у ПК ещё раз).", 5.5, Color(0.55, 1.0, 0.65))
        quest_manager.set_stage(QuestManager.STAGE_BOOT)
        return
    if has_board and not has_ddr:
        var where := "в морозилке" if _ddr5_in_freezer else "в корпусе ПК" if _ddr5_in_pc_case else "на земле/в инвентаре"
        hud.show_toast("Материнская плата есть, а DDR5 — %s. Принеси её сюда." % where, 5.0, Color(1.0, 0.75, 0.5))
        return
    if not has_board and has_ddr:
        hud.show_toast("DDR5 есть, а материнской платы нет. Курьер приедет через 3 минуты от старта (телефон — Tab).", 5.0, Color(0.85, 0.9, 0.95))
        _toggle_pc_screen_and_spam()
        return
    _toggle_pc_screen_and_spam()


func _toggle_pc_screen_and_spam() -> void:
    _pc_screen_on = not _pc_screen_on
    _set_pc_screen(_pc_screen_on, Color(0.5, 0.85, 0.9))
    var pc_pos: Vector3 = world_builder.get_marker("pc_pos", player.global_position)
    if _pc_screen_on:
        AudioManager.play_sfx_3d("pc_boot", pc_pos, -8.0, 10.0)
        noise_manager.emit_noise(pc_pos, 6.0, "pc", 0.8)
        if _elapsed >= _spam_cooldown_until and sam.get_state_name() != "CHASE":
            _spam_cooldown_until = _elapsed + 25.0
            sam.delay_at(sam.global_position, 10.0, "spam")
            hud.show_toast("Ты запустил генерацию картинки с шестью пальцами. Сэм завис на 10 секунд, разглядывая планшет.", 5.0, Color(0.7, 0.9, 1.0))
        else:
            hud.show_toast("Старый ПК гудит. «GPT-6_WEIGHTS_FINAL.bin» почти скачался…", 4.0, Color(0.8, 0.9, 0.95))
    else:
        hud.show_toast("Компьютер выключен.", 3.0, Color(0.8, 0.85, 0.9))


func _set_pc_screen(on: bool, color: Color) -> void:
    _pc_screen_on = on
    _set_screen_material("pc", on, color)


func _set_tv(on: bool) -> void:
    _tv_on = on
    _set_screen_material("tv", on, Color(0.65, 0.8, 0.95))
    var tv_pos: Vector3 = world_builder.get_marker("tv_pos", player.global_position)
    if on:
        AudioManager.play_sfx_3d("tv_static", tv_pos, -10.0, 10.0)
        hallucination_manager.apply_calm(8.0, 20.0)
        hud.show_toast("ЭЛТ мерцает статикой и старыми новостями. Голова отдыхает (−шиза).", 4.5, Color(0.8, 0.9, 1.0))
    else:
        hud.show_toast("Телевизор выключен.", 3.0, Color(0.8, 0.85, 0.9))


func _set_screen_material(screen_name: String, on: bool, color: Color) -> void:
    var node := world_builder.screen_nodes.get(screen_name, null) as MeshInstance3D
    if node == null or not (node.mesh is BoxMesh):
        return
    var mat := (node.mesh as BoxMesh).material as StandardMaterial3D
    if mat == null:
        return
    if on:
        mat.albedo_color = color
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = 1.4
    else:
        mat.albedo_color = Color(0.05, 0.08, 0.1)
        mat.emission_enabled = false


func _interact_microwave() -> void:
    var micro_pos: Vector3 = world_builder.get_marker("microwave_pos", Vector3(3.6, 4.3, -19.2))
    if _elapsed < _microwave_cooldown_until:
        hud.show_toast("Микроволновка ещё искрит после прошлого раза. Подожди.", 4.0, Color(1.0, 0.75, 0.5))
        return
    if not inventory.has_item("foil"):
        AudioManager.play_sfx_3d("microwave_hum", micro_pos, -10.0, 8.0)
        hud.show_toast("Микроволновка гудит, но пустая. Фольга внутри дала бы ложный сигнал радара Сэма.", 4.5, Color(0.9, 0.9, 0.85))
        return
    inventory.remove_item("foil", 1)
    _microwave_cooldown_until = _elapsed + 30.0
    AudioManager.play_sfx_3d("microwave_hum", micro_pos, -6.0, 12.0)
    AudioManager.play_sfx_3d("alarm", micro_pos, -12.0, 14.0)
    signal_manager.set_decoy(micro_pos, 15.0)
    _active_decoy_kind = "microwave_decoy"
    noise_manager.emit_noise(micro_pos, 30.0, "microwave_decoy", 1.0)
    hud.show_toast("Фольга в микроволновке искрит! Радар Сэма орёт про мегагерцы на кухне.", 5.5, Color(1.0, 0.6, 0.4))


func _take_cash(cash_id: String) -> void:
    if bool(_cash_taken.get(cash_id, false)):
        hud.show_toast("Здесь уже пусто.", 3.0, Color(0.8, 0.85, 0.9))
        return
    _cash_taken[cash_id] = true
    inventory.add_item("cash", 1, "")
    AudioManager.play_sfx_3d("cash", player.global_position, -8.0, 8.0)
    var total := inventory.count_item("cash")
    hud.show_toast("Пачка наличных! Всего: %d/3." % total, 4.0, Color(0.65, 1.0, 0.7))
    if total >= 3:
        hud.show_toast("Все пачки собраны. Теперь к курьеру (точка — в телефоне, Tab).", 5.0, Color(0.6, 1.0, 0.7))


func _set_power_off(value: bool) -> void:
    _power_off = value
    for node in get_tree().get_nodes_in_group("all_lights"):
        if node.has_method("set_power_off"):
            node.call("set_power_off", value)
        elif node is OmniLight3D:
            var omni := node as OmniLight3D
            omni.light_energy = 0.04 if value else float(omni.get_meta("base_energy", 1.0))
    sam.power_off_slow = value
    var fuse_pos: Vector3 = world_builder.get_marker("fuse_pos", Vector3(19.5, 1.5, -11))
    AudioManager.play_sfx_3d("jammer", fuse_pos, -8.0, 14.0)
    if value:
        hud.show_toast("Рубильник выключен! Темнота, Сэм включил фонарь и идёт медленнее.", 5.0, Color(0.75, 0.85, 1.0))
        noise_manager.emit_noise(fuse_pos, 8.0, "fusebox", 0.8)
    else:
        hud.show_toast("Электричество вернулось. Лампы снова мерцают как родные.", 4.0, Color(0.9, 0.9, 0.85))


func _call_lift() -> void:
    var levels := [0.0, 3.2, 6.4]
    var best := 0.0
    var best_dist := 999.0
    for lvl in levels:
        var d := absf(player.global_position.y - lvl)
        if d < best_dist:
            best_dist = d
            best = lvl
    _lift_target_y = best
    var shaft_pos := Vector3(12.6, best, -18)
    if absf(world_builder.lift_cabin.position.y - (best + 0.15)) < 0.1 and not _lift_moving:
        AudioManager.play_sfx_3d("lift_ding", shaft_pos, -8.0, 14.0)
        hud.show_toast("Лифт уже здесь. Двери не открываются — кабина только ездит в шахте.", 4.0, Color(0.85, 0.9, 0.95))
        return
    _lift_moving = true
    noise_manager.emit_noise(shaft_pos, 11.0, "lift", 1.0)
    AudioManager.play_sfx_3d("lift_ding", shaft_pos, -10.0, 14.0)
    hud.show_toast("Лифт поехал. Сэм услышал шахту.", 3.5, Color(0.85, 0.9, 0.95))


# ---------------------------------------------------------------- диалоги
func _start_babushka_dialogue() -> void:
    _dialogue_context = "babushka"
    var any_allied := false
    var any_angered := false
    for b in babushkas:
        if (b as BabushkaInformant).allied:
            any_allied = true
        if (b as BabushkaInformant).angered:
            any_angered = true
    var choices: Array = []
    if any_allied:
        hud.dialogue.show_text("Бабушки", "Милок, мы Сэма задержим тележкой, если что. Ты только это… не светись сильно.\n— Бабушка Зина", [{"id": "leave", "label": "Спасибо, бабушки!"}])
    elif any_angered:
        hud.dialogue.show_text("Бабушки", "Ой, какой грубиян. Лысый-то всё равно узнает, где ты живёшь.\n— Бабушка Валя", [{"id": "apologize", "label": "Извиниться"}, {"id": "leave", "label": "Уйти"}])
    else:
        var seed_txt := " (есть: %d)" % inventory.count_item("seeds")
        choices = [
            {"id": "bribe", "label": "Предложить семечки%s — задержат Сэма на 20 сек" % seed_txt},
            {"id": "bluff", "label": "Сблефовать: «Память у соседей сверху!» (50%)"},
            {"id": "rude", "label": "Нагрубить: «Вам какое дело?»"},
            {"id": "leave", "label": "Уйти молча"},
        ]
        hud.dialogue.start_dialogue("Бабушки у подъезда", [
            "Ой, милок, семечки есть? А то тут лысый с планшетом бродит, всех расспрашивает про мегагерцы.",
            "Мы всё видим, всё знаем. Только цена вопроса — разная.",
        ], choices)
    _refresh_input_state()


func _start_courier_dialogue() -> void:
    _dialogue_context = "courier"
    if _courier_paid:
        hud.dialogue.show_text("Курьер", "Плата уже там, где договаривались. Я пошёл, меня Сэм не ждёт.", [{"id": "leave", "label": "Бывай!"}])
    elif inventory.count_item("cash") >= 3:
        hud.dialogue.show_text("Курьер", "Три пачки? Показывай. Плата — тяжёлая, но целая, брат.", [
            {"id": "pay", "label": "Отдать 3 пачки наличных"},
            {"id": "leave", "label": "Подожди секунду…"},
        ])
    else:
        var need := 3 - inventory.count_item("cash")
        hud.dialogue.show_text("Курьер", "Слушай, без трёх пачек не отдам. Не хватает: %d. Тумбочка дома, почтовый ящик в холле, техпомещение в подвале." % need, [{"id": "leave", "label": "Понял, несу."}])
    _refresh_input_state()


func _on_dialogue_choice(choice_id: String) -> void:
    var context := _dialogue_context
    _dialogue_context = ""
    _refresh_input_state()
    if context == "babushka":
        _handle_babushka_choice(choice_id)
    elif context == "courier":
        if choice_id == "pay":
            _pay_courier()
    else:
        _refresh_input_state()


func _handle_babushka_choice(choice_id: String) -> void:
    match choice_id:
        "bribe":
            if not inventory.has_item("seeds"):
                hud.dialogue.show_text("Бабушки", "Семечки-то где? Принеси пакет с кухни, тогда и поговорим по-взрослому.", [{"id": "leave", "label": "Ладно…"}])
                _dialogue_context = "babushka"
                _refresh_input_state()
                return
            if sam.get_state_name() == "CHASE":
                hud.show_toast("Сейчас не до бабушек — Сэм за тобой!", 4.0, Color(1.0, 0.4, 0.35))
                return
            inventory.remove_item("seeds", 1)
            for b in babushkas:
                (b as BabushkaInformant).mark_allied()
            var bench_pos: Vector3 = world_builder.get_marker("bench_pos", Vector3(12, 0, -3.4))
            sam.delay_at(bench_pos + Vector3(0, 0, -1.2), 20.0, "babushki")
            AudioManager.play_sfx("success", -8.0)
            hud.show_toast("Бабушки взяли семечки и пошли задерживать Сэма тележкой на 20 секунд!", 5.5, Color(0.65, 1.0, 0.7))
        "bluff":
            if randf() < 0.5:
                if sam.get_state_name() != "CHASE":
                    sam.delay_at(sam.global_position, 10.0, "bluff")
                hud.show_toast("Сэм поверил и ушёл проверять соседей сверху. Выиграл 10 секунд!", 5.0, Color(0.65, 1.0, 0.7))
                AudioManager.play_sfx("success", -8.0)
            else:
                for b in babushkas:
                    (b as BabushkaInformant).mark_angered()
                signal_manager.detection = clampf(signal_manager.detection + 14.0, 0.0, 100.0)
                sam.alert_to_position(player.global_position, "babushka_tip", 0.0)
                hud.show_toast("Бабушки не поверили и сдали тебя Сэму! Тревога выросла.", 5.0, Color(1.0, 0.4, 0.35))
                AudioManager.play_sfx("fail", -6.0)
        "rude":
            for b in babushkas:
                (b as BabushkaInformant).mark_angered()
            sam.alert_to_position(player.global_position, "babushka_tip", 0.0)
            hud.show_toast("Бабушки обиделись и рассказали Сэму, где ты живёшь (примерно).", 5.0, Color(1.0, 0.45, 0.35))
        "apologize":
            for b in babushkas:
                (b as BabushkaInformant).angered = false
            hud.show_toast("Бабушки ворчат, но отмякли. Опять нейтральны.", 4.0, Color(0.85, 0.9, 0.95))


# ---------------------------------------------------------------- Сэм/приманки/дроны
func _on_sam_distraction(kind: String, _pos: Vector3) -> void:
    match kind:
        "fake_ddr5":
            quest_manager.fake_decoy_successes += 1
            var n := quest_manager.fake_decoy_successes
            hud.show_toast("Сэм изучает фейковую DDR2 в изоленте… (%d/3 до ярости Сэма)" % n, 5.0, Color(0.65, 0.9, 1.0))
            if n == 3 and not quest_manager.kcas_available:
                quest_manager.kcas_available = true
                var kcas_pos := Vector3(10.2, 3.45, -12.8)
                _spawn_pickup("kcas_psu", kcas_pos, "", 1)
                AudioManager.play_sfx_3d("knock", world_builder.get_marker("apartment_door_pos", Vector3(8, 3.2, -12.5)), -6.0, 14.0)
                hud.phone.push_message("Неизвестный номер: У твоей двери сюрприз. С уважением, С.")
                hud.show_toast("Третий фейк! У двери квартиры в коридоре что-то оставили…", 6.0, Color(1.0, 0.6, 0.4))
            elif n > 3:
                hud.show_toast("Сэм в ярости. Ещё один фейк — и он что-нибудь выкинет.", 4.5, Color(1.0, 0.55, 0.4))
        "hdd_decoy":
            hud.show_toast("Сэм подключил HDD к планшету и завис на 20 секунд, глядя в «GPT-6_WEIGHTS_FINAL.bin»…", 5.0, Color(0.65, 0.9, 1.0))
        "microwave_decoy":
            hud.show_toast("Сэм пришёл на кухню смотреть, как искрит фольга. У него 12 секунд задумчивости.", 5.0, Color(0.65, 0.9, 1.0))
        "babushki":
            hud.show_toast("Бабушки задержали Сэма тележкой. Он возмущён, но семечки уже съедены.", 5.0, Color(0.7, 1.0, 0.7))
        "cat":
            hud.show_toast("Сэм наступил на кота взглядом. Кот не оценил.", 4.0, Color(0.8, 1.0, 0.8))


func _on_drone_alarm(pos: Vector3) -> void:
    sam.alert_to_position(pos, "drone", 0.0)
    AudioManager.play_sfx_3d("alarm", pos, -6.0, 24.0)
    noise_manager.emit_noise(pos, 16.0, "alarm", 1.0)
    hud.show_toast("Дрон-пылесос засёк тебя и передал координаты Сэму!", 5.0, Color(1.0, 0.35, 0.3))


# ---------------------------------------------------------------- случайные события
func _on_random_event(event_id: String) -> void:
    match event_id:
        "neighbor":
            var floor_y: float = floorf(player.global_position.y / 3.2) * 3.2
            var npos := Vector3(10.5, floor_y + 1.2, -19.2)
            AudioManager.play_sfx_3d("knock", npos, -10.0, 12.0)
            noise_manager.emit_noise(npos, 7.0, "neighbor", 0.8)
            hud.show_toast("Сосед вышел на площадку, посмотрел в глазок и молча зашёл обратно.", 4.0, Color(0.85, 0.9, 0.95))
        "lift":
            _call_lift()
            hud.show_toast("Лифт сам поехал — шахта гудит.", 3.5, Color(0.85, 0.9, 0.95))
        "car_alarm":
            var car_pos: Vector3 = world_builder.get_marker("openai_car_pos", Vector3(8.5, 0, 1.5))
            AudioManager.play_sfx_3d("alarm", car_pos, -8.0, 26.0)
            noise_manager.emit_noise(car_pos, 17.0, "alarm", 1.0)
            hud.show_toast("Чёрный электрокар OpenAI завопил сигнализацией. Сэм идёт проверять машину.", 4.5, Color(0.7, 0.9, 1.0))
        "unknown_message":
            hud.phone.push_message("Неизвестный номер: МЕГАГЕРЦЫ БЛИЗКО. СЭМ УЖЕ ЗНАЕТ.")
            hud.show_toast("Пришло странное сообщение с неизвестного номера.", 4.0, Color(0.85, 0.7, 1.0))
            AudioManager.play_sfx("phone_ring", -10.0)
        "babushkas_move":
            for b in babushkas:
                (b as Node3D).rotation.y += deg_to_rad(randf_range(-35.0, 35.0))
            hud.show_toast("Бабушки сменили позицию и теперь наблюдают из другого угла двора.", 4.0, Color(0.9, 0.9, 0.85))
        "power_flicker":
            if not _power_off:
                AudioManager.play_sfx("jammer", -14.0)
                hud.show_toast("Свет моргнул. Где-то в подъезде чихнул щиток.", 3.5, Color(0.85, 0.9, 0.95))
        "tv_on":
            if player.global_position.distance_to(world_builder.get_marker("tv_pos", player.global_position)) < 14.0:
                _set_tv(true)
        "radio_on":
            _radio_until = _elapsed + 15.0
            hud.show_toast("Радио в квартире включилось само. Наверное.", 3.5, Color(0.85, 0.9, 0.95))
        "sam_rapid_loses_link":
            if hardcore:
                if sam.get_state_name() != "CHASE":
                    sam.delay_at(sam.global_position, 6.0, "link_lost")
                hud.show_toast("Сэм потерял связь с инженерами и завис на 6 секунд.", 4.0, Color(0.7, 0.95, 1.0))
            else:
                _on_random_event("car_alarm")
        "courier_change_drop":
            if courier_manager.arrived and not _courier_paid and not _board_spawned:
                var other := "roof" if courier_manager.drop_point == "garage" else "garage"
                _drop_explicit = true
                courier_manager.choose_drop(other)
                quest_manager.drop_point = other
                _place_courier_at_drop()
                _refresh_quest_progress()
                hud.phone.push_message("Курьер: Сэм перекрыл двор! Меняю точку сброса: %s. Иди туда." % ("крыша" if other == "roof" else "за гаражами"))
                hud.show_toast("Курьер поменял точку сброса в последний момент!", 5.0, Color(1.0, 0.7, 0.45))


# ---------------------------------------------------------------- концовки
func _trigger_ending(ending_id: String) -> void:
    if ending_triggered:
        return
    ending_triggered = true
    SaveManager.unlock_ending(ending_id)
    player.input_enabled = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    hud.set_interact_prompt("", "")
    hud.set_hidden_ui(false)
    match ending_id:
        "legalization":
            AudioManager.play_sfx("pc_boot", -2.0)
            AudioManager.play_sfx("success", -4.0)
            sam.flee_to(Vector3(30, 0, 31))
            hud.show_toast("Система загружается! Сигнал DDR5 тонет в шуме железа. Сэм бросает планшет и убегает!", 4.0, Color(0.5, 1.0, 0.65))
        "training":
            AudioManager.play_sfx("fail", -4.0)
            AudioManager.play_sfx_3d("alarm", player.global_position, -6.0, 18.0)
            hud.show_toast("Поймал. «Спасибо за вклад в развитие нейросетей»…", 3.0, Color(0.55, 0.8, 1.0))
            await get_tree().create_timer(1.1).timeout
            if is_inside_tree() and ending_triggered:
                ending_screen.show_ending(ending_id, _ending_stats_text())
            return
        "kcas":
            var pc_pos: Vector3 = world_builder.get_marker("pc_pos", player.global_position)
            AudioManager.play_sfx_3d("explosion", pc_pos, 0.0, 40.0)
            AudioManager.play_sfx("explosion", -2.0)
            await get_tree().create_timer(1.2).timeout
            if is_inside_tree() and ending_triggered:
                ending_screen.show_ending(ending_id, _ending_stats_text())
            return
        "token":
            AudioManager.play_sfx("whisper", -4.0)
            await get_tree().create_timer(1.4).timeout
            if is_inside_tree() and ending_triggered:
                ending_screen.show_ending(ending_id, _ending_stats_text())
            return
    await get_tree().create_timer(1.6).timeout
    if is_inside_tree() and ending_triggered:
        ending_screen.show_ending(ending_id, _ending_stats_text())


func _ending_stats_text() -> String:
    var mins := int(_elapsed) / 60
    var secs := int(_elapsed) % 60
    return "Время: %d:%02d · Фейковых DDR5: %d · Предметов подобрано: %d · Пиковый запах: %.0f%% · Хардкор: %s" % [
        mins, secs, quest_manager.fake_decoy_successes, _items_picked, _max_detection, "да" if hardcore else "нет",
    ]


# ---------------------------------------------------------------- сейвы
func save_game_now(silent: bool) -> bool:
    if ending_triggered:
        return false
    var door_states := {}
    for door_id in world_builder.doors.keys():
        var door := world_builder.doors[door_id] as Door
        if door != null:
            door_states[str(door_id)] = {"open": door.is_open, "locked": door.locked}
    var pickups_data: Array = []
    for node in get_tree().get_nodes_in_group("item_pickups"):
        var pickup := node as ItemPickup
        if pickup != null and is_instance_valid(pickup):
            pickups_data.append({
                "item_id": pickup.item_id,
                "count": pickup.item_count,
                "state": pickup.item_state,
                "pos": SaveManager.make_vector3_array(pickup.global_position),
            })
    var data := {
        "player_pos": SaveManager.make_vector3_array(player.global_position),
        "player_yaw": player.rotation.y,
        "inventory": inventory.serialize(),
        "selected_slot": inventory.selected_index,
        "quest_stage": quest_manager.current_stage,
        "quest": {
            "elapsed": _elapsed,
            "drop_point": quest_manager.drop_point,
            "board_delivered": quest_manager.board_delivered,
            "board_picked_up": quest_manager.board_picked_up,
            "ddr5_hidden_once": quest_manager.ddr5_hidden_once,
            "ddr5_frozen_now": quest_manager.ddr5_frozen_now,
            "motherboard_installed": quest_manager.motherboard_installed,
            "fake_decoy_successes": quest_manager.fake_decoy_successes,
            "kcas_available": quest_manager.kcas_available,
            "kcas_installed": quest_manager.kcas_installed,
            "intro_hide_done": quest_manager.intro_hide_done,
        },
        "courier": {
            "elapsed": courier_manager.elapsed,
            "arrived": courier_manager.arrived,
            "drop_point": courier_manager.drop_point,
            "board_timer": courier_manager.board_timer,
        },
        "hallucination": hallucination_manager.value,
        "detection": signal_manager.detection,
        "sam_pos": SaveManager.make_vector3_array(sam.global_position),
        "doors": door_states,
        "power_off": _power_off,
        "tv_on": _tv_on,
        "ddr5_in_freezer": _ddr5_in_freezer,
        "ddr5_in_pc_case": _ddr5_in_pc_case,
        "ddr5_installed": _ddr5_installed,
        "courier_paid": _courier_paid,
        "board_spawned": _board_spawned,
        "drop_explicit": _drop_explicit,
        "cash_taken": _cash_taken.duplicate(),
        "hardcore": hardcore,
        "items_picked": _items_picked,
        "max_detection": _max_detection,
        "pickups": pickups_data,
    }
    var ok := SaveManager.save_game(data)
    if not silent:
        hud.show_toast("Игра сохранена." if ok else "Ошибка сохранения: " + SaveManager.last_error, 3.5, Color(0.7, 1.0, 0.8) if ok else Color(1.0, 0.5, 0.4))
        AudioManager.play_sfx("pickup", -10.0)
    return ok


func _load_saved_game() -> void:
    var data := SaveManager.load_game()
    if data.is_empty():
        hud.show_toast("Сохранение не загружено: " + SaveManager.last_error, 5.0, Color(1.0, 0.55, 0.45))
        _setup_new_game()
        return
    loading_save = true
    _elapsed = 0.0
    # Пикапы мира заменяем сохранёнными.
    var existing_pickups: Array = get_tree().get_nodes_in_group("item_pickups")
    for node in existing_pickups:
        (node as Node).queue_free()
    var player_pos_arr: Array = data.get("player_pos", [])
    var spawn_pos := SaveManager.array_to_vector3(player_pos_arr, player.global_position)
    player.reset_player(spawn_pos, rad_to_deg(float(data.get("player_yaw", 0.0))))
    inventory.deserialize(data.get("inventory", []))
    inventory.set_selected(int(data.get("selected_slot", 0)))
    var q: Dictionary = data.get("quest", {})
    quest_manager.current_stage = int(data.get("quest_stage", 0))
    quest_manager.elapsed_time = float(q.get("elapsed", 0.0))
    _elapsed = quest_manager.elapsed_time
    quest_manager.drop_point = str(q.get("drop_point", "garage"))
    quest_manager.board_delivered = bool(q.get("board_delivered", false))
    quest_manager.board_picked_up = bool(q.get("board_picked_up", false))
    quest_manager.ddr5_hidden_once = bool(q.get("ddr5_hidden_once", false))
    quest_manager.ddr5_frozen_now = bool(q.get("ddr5_frozen_now", false))
    quest_manager.motherboard_installed = bool(q.get("motherboard_installed", false))
    quest_manager.fake_decoy_successes = int(q.get("fake_decoy_successes", 0))
    quest_manager.kcas_available = bool(q.get("kcas_available", false))
    quest_manager.kcas_installed = bool(q.get("kcas_installed", false))
    quest_manager.intro_hide_done = bool(q.get("intro_hide_done", false))
    var c: Dictionary = data.get("courier", {})
    courier_manager.elapsed = float(c.get("elapsed", 0.0))
    courier_manager.arrived = bool(c.get("arrived", false))
    courier_manager.drop_point = str(c.get("drop_point", "garage"))
    courier_manager.board_timer = float(c.get("board_timer", -1.0))
    if courier_manager.arrived:
        _courier_arrived_at = _elapsed
        _place_courier_at_drop()
    hallucination_manager.value = clampf(float(data.get("hallucination", 0.0)), 0.0, 100.0)
    signal_manager.detection = clampf(float(data.get("detection", 0.0)), 0.0, 100.0)
    hallucination_manager.hallucination_changed.emit(hallucination_manager.value, hallucination_manager.get_stage())
    _ddr5_in_freezer = bool(data.get("ddr5_in_freezer", false))
    _ddr5_in_pc_case = bool(data.get("ddr5_in_pc_case", false))
    _ddr5_installed = bool(data.get("ddr5_installed", false))
    _courier_paid = bool(data.get("courier_paid", false))
    _board_spawned = bool(data.get("board_spawned", false))
    _drop_explicit = bool(data.get("drop_explicit", false))
    _cash_taken = (data.get("cash_taken", {}) as Dictionary).duplicate()
    _items_picked = int(data.get("items_picked", 0))
    _max_detection = float(data.get("max_detection", 0.0))
    var saved_hardcore := bool(data.get("hardcore", false))
    if saved_hardcore != hardcore:
        hardcore = saved_hardcore
        _set_hardcore_actors_visible(hardcore)
    var sam_pos_arr: Array = data.get("sam_pos", [])
    if sam_pos_arr.size() == 3:
        sam.teleport_to(SaveManager.array_to_vector3(sam_pos_arr, sam.global_position))
    var door_states: Dictionary = data.get("doors", {})
    for door_id in door_states.keys():
        var door := world_builder.get_door(str(door_id))
        if door != null and door_states[door_id] is Dictionary:
            var ds: Dictionary = door_states[door_id]
            door.locked = bool(ds.get("locked", false))
            if bool(ds.get("open", false)) and not door.is_open:
                door.set_open(true)
    if bool(data.get("power_off", false)):
        _set_power_off(true)
    if bool(data.get("tv_on", false)):
        _tv_on = true
        _set_screen_material("tv", true, Color(0.65, 0.8, 0.95))
    if quest_manager.motherboard_installed:
        _set_pc_screen(true, Color(0.5, 0.9, 0.6))
    var pickups_data: Array = data.get("pickups", [])
    for entry in pickups_data:
        if entry is Dictionary:
            var pd: Dictionary = entry
            var ppos := SaveManager.array_to_vector3(pd.get("pos", []), Vector3.ZERO)
            _spawn_pickup(str(pd.get("item_id", "")), ppos, str(pd.get("state", "")), int(pd.get("count", 1)))
    var loaded_spot := _active_hide_spot()
    if loaded_spot != null:
        player.enter_hide(loaded_spot.hide_camera_pos, loaded_spot.hide_yaw_degrees, loaded_spot.hide_pitch_degrees)
        hud.set_hidden_ui(true)
    quest_manager.refresh_objective()
    hud.phone.push_message("Сохранение загружено. Курьер: %s" % courier_manager.get_status_text(false))
    hud.show_toast("Сохранение загружено. Продолжаем.", 4.5, Color(0.7, 1.0, 0.8))
    loading_save = false


# ---------------------------------------------------------------- дебаг
func execute_debug_command(raw: String) -> void:
    if not hud.debug_panel.tools_allowed:
        hud.show_toast("Дебаг недоступен в релизной сборке.", 3.0, Color(1.0, 0.6, 0.5))
        return
    var parts: PackedStringArray = raw.strip_edges().to_lower().split(" ", false)
    if parts.is_empty():
        return
    var cmd := str(parts[0])
    match cmd:
        "tp":
            var place := str(parts[1]) if parts.size() > 1 else "apartment"
            var pos := player.global_position
            var yaw := 0.0
            match place:
                "apartment":
                    pos = world_builder.get_marker("player_spawn", pos)
                    yaw = -35.0
                "yard":
                    pos = Vector3(0, 0.1, 14)
                    yaw = 180.0
                "roof":
                    pos = Vector3(10, 9.65, -13)
                    yaw = 90.0
                "garage", "garages":
                    pos = world_builder.get_marker("drop_garage_pos", pos)
                "lobby":
                    pos = Vector3(17.5, 0.1, -9.5)
                    yaw = 180.0
                "kitchen":
                    pos = Vector3(3.5, 3.3, -17)
                    yaw = 180.0
                _:
                    hud.show_toast("Неизвестное место: %s" % place, 3.0, Color(1.0, 0.7, 0.5))
                    return
            if player.hidden:
                hud.set_hidden_ui(false)
            player.reset_player(pos, yaw)
            hud.show_toast("Телепорт: %s" % place, 3.0, Color(0.6, 1.0, 0.7))
        "give":
            if parts.size() > 1:
                var left := inventory.add_item(str(parts[1]), 1)
                hud.show_toast("Выдано: %s (осталось %d)" % [str(parts[1]), left], 3.0, Color(0.6, 1.0, 0.7))
        "chase":
            sam.force_chase_debug()
            hud.show_toast("Сэм: погоня!", 3.0, Color(1.0, 0.45, 0.4))
        "schiza":
            var v := float(parts[1]) if parts.size() > 1 else 0.0
            hallucination_manager.value = clampf(v, 0.0, 100.0)
            hallucination_manager.hallucination_changed.emit(hallucination_manager.value, hallucination_manager.get_stage())
            hud.show_toast("Шиза = %.0f%%" % hallucination_manager.value, 3.0, Color(0.85, 0.7, 1.0))
        "skipcourier":
            courier_manager.elapsed = 179.5
            hud.show_toast("Курьер приедет сейчас.", 3.0, Color(0.7, 1.0, 0.8))
        "freeze":
            _sam_debug_frozen = not _sam_debug_frozen
            sam.set_physics_process(not _sam_debug_frozen)
            hud.show_toast("Сэм заморожен: %s" % str(_sam_debug_frozen), 3.0, Color(0.7, 0.95, 1.0))
        "ending1":
            _trigger_ending("legalization")
        "ending2":
            _trigger_ending("training")
        "ending3":
            _trigger_ending("kcas")
        "ending4":
            _trigger_ending("token")
        "resetall":
            hallucination_manager.reset_hallucination()
            signal_manager.reset_signal()
            sam.teleport_to(world_builder.get_marker("sam_spawn", Vector3(20, 0, 16)))
            sam.set_state(SamAltmanAI.State.PATROL)
            hud.show_toast("Сэм и шиза сброшены.", 3.0, Color(0.7, 0.95, 1.0))
        _:
            hud.show_toast("Неизвестная команда: %s" % cmd, 3.0, Color(1.0, 0.7, 0.5))
