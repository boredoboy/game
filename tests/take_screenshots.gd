extends SceneTree
## Deterministic screenshot capture: Godot SceneTree async lifecycle, fixed camera marks.
var scene_path := "res://scenes/main/game.tscn"
var prefix := "game"
var requested_view := "all"


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() > 0:
        scene_path = str(args[0])
    if args.size() > 1:
        prefix = str(args[1])
    if args.size() > 2:
        requested_view = str(args[2])
    await process_frame
    var packed := load(scene_path) as PackedScene
    if packed == null:
        printerr("Could not load scene: ", scene_path)
        quit(1)
        return
    var instance: Node = packed.instantiate()
    root.add_child(instance)
    # Let _ready, deferred layout and camera rendering settle.
    for _i in 20:
        await process_frame
    if scene_path.contains("main_menu"):
        _capture("menu")
        quit(0)
        return

    var player := get_first_node_in_group("player") as Node3D
    if player == null:
        printerr("Player node/group missing; screenshot run cannot continue")
        quit(1)
        return
    player.set_physics_process(false)
    player.set_process(false)
    var sam_nodes := get_nodes_in_group("sam")
    for node in sam_nodes:
        node.set_physics_process(false)
        node.set_process(false)
    for group_name in ["babushkas", "cat", "drones", "engineers"]:
        for actor in get_nodes_in_group(group_name):
            actor.set_physics_process(false)
            actor.set_process(false)
    var world_builder: Node = instance.get("world_builder")
    var spawn_pos := Vector3.ZERO
    if world_builder != null and world_builder.has_method("get_marker"):
        spawn_pos = world_builder.call("get_marker", "player_spawn", Vector3.ZERO)
    var sam_pos := Vector3(16, 0.4, 12)
    if not sam_nodes.is_empty():
        sam_pos = (sam_nodes[0] as Node3D).global_position
    var sam_cam_pos: Vector3 = sam_pos + Vector3(2.6, 1.5, 2.6)
    var to_sam: Vector3 = sam_pos - sam_cam_pos
    var views: Array[Dictionary] = [
        {"name": "apartment", "pos": spawn_pos + Vector3(0, 0.2, 0), "yaw": -0.6, "pitch": -0.05},
        {"name": "yard", "pos": Vector3(2, 3.4, 17), "yaw": 0.0, "pitch": -0.28},
        {"name": "roof", "pos": Vector3(3.5, 11.4, -15.5), "yaw": PI, "pitch": -0.42},
        {"name": "entrance", "pos": Vector3(16.5, 1.7, -8.6), "yaw": PI * 0.5, "pitch": 0.0},
        {"name": "garages", "pos": Vector3(27, 2.2, 3), "yaw": -PI * 0.5, "pitch": -0.12},
        {"name": "district_street", "pos": Vector3(46.5, 1.8, 7.5), "yaw": -PI * 0.5, "pitch": -0.05},
        {"name": "district_apartment_blocks", "pos": Vector3(84.0, 1.8, -11.5), "yaw": 0.0, "pitch": -0.05},
        {"name": "district_flat", "pos": Vector3(79, 0.1, -5.0), "yaw": 0.1, "pitch": -0.05},
        {"name": "district_shop", "pos": Vector3(78, 0.1, 11), "yaw": 0.0, "pitch": -0.05},
        {"name": "district_garage", "pos": Vector3(78, 0.1, 30.2), "yaw": 0.0, "pitch": -0.02},
        {"name": "garage_car_interior", "pos": Vector3(77.66, 0.0, 26.1), "yaw": PI, "pitch": -0.04},
        {"name": "sam_closeup", "pos": sam_cam_pos, "yaw": atan2(-to_sam.x, -to_sam.z), "pitch": -0.08},
        {"name": "entry_hall", "pos": Vector3(5.8, 3.0, -12.8), "yaw": -0.45, "pitch": -0.04},
        {"name": "kitchen", "pos": Vector3(2.7, 3.0, -16.9), "yaw": 0.75, "pitch": -0.04},
        {"name": "computer_room", "pos": Vector3(5.4, 3.0, -10.2), "yaw": -1.25, "pitch": -0.06},
        {"name": "bathroom", "pos": Vector3(-10.4, 3.0, -16.7), "yaw": 0.1, "pitch": -0.03},
        {"name": "balcony", "pos": Vector3(-9.8, 3.0, -7.9), "yaw": PI, "pitch": -0.06},
        {"name": "stairwell", "pos": Vector3(14.7, 4.6, -13.2), "yaw": 0.2, "pitch": -0.13},
        {"name": "grandmothers", "pos": Vector3(12, 1.65, -1.2), "yaw": PI, "pitch": -0.08},
        {"name": "cat", "pos": Vector3(17.5, 1.2, -8.2), "yaw": PI, "pitch": -0.08},
        {"name": "drones", "pos": Vector3(12.0, 8.4, -7.0), "yaw": -0.8, "pitch": -0.16},
        {"name": "inventory", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "phone", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "dialogue", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "chase", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "ending_legalization", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "ending_kcas", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "ending_token", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
        {"name": "ending_training", "pos": spawn_pos, "yaw": -0.6, "pitch": -0.05},
    ]
    var head: Node3D = player.get("head")
    var gm: Node = instance
    for view in views:
        if requested_view != "all" and requested_view != str(view["name"]):
            continue
        var shot_pos: Vector3 = view["pos"]
        if head != null:
            head.position.y = 1.02 if str(view["name"]) == "garage_car_interior" else 1.62
        var shot_yaw: float = float(view["yaw"])
        var shot_pitch: float = float(view["pitch"])
        var target_node: Node3D = null
        if view["name"] == "grandmothers":
            target_node = get_first_node_in_group("babushkas") as Node3D
        elif view["name"] == "cat":
            target_node = get_first_node_in_group("cat") as Node3D
        elif view["name"] == "drones":
            gm.call("_set_hardcore_actors_visible", true)
            target_node = get_first_node_in_group("drones") as Node3D
        elif view["name"] == "sam_closeup":
            target_node = get_first_node_in_group("sam") as Node3D
        if target_node != null:
            if view["name"] == "sam_closeup":
                shot_pos = target_node.global_position + Vector3(-0.6, 1.1, -2.8)
            else:
                shot_pos = target_node.global_position + Vector3(0.8, 1.25, 2.8)
            var camera_pos: Vector3 = shot_pos + Vector3(0, 1.62, 0)
            var target_delta: Vector3 = target_node.global_position + Vector3(0, 1.0, 0) - camera_pos
            shot_yaw = atan2(-target_delta.x, -target_delta.z)
            shot_pitch = atan2(target_delta.y, Vector2(target_delta.x, target_delta.z).length())
        player.global_position = shot_pos
        player.set("hidden", str(view["name"]) == "garage_car_interior")
        player.rotation = Vector3(0, shot_yaw, 0)
        if head != null:
            head.rotation = Vector3(shot_pitch, 0, 0)
        var viewmodel: Node3D = player.get("viewmodel") as Node3D
        if viewmodel != null:
            viewmodel.visible = false # unobstructed environment and character review
        var hud: HUD = gm.get("hud") as HUD
        if hud != null:
            if view["name"] == "inventory":
                hud.inventory_ui.refresh(gm.get("inventory") as InventoryManager)
                hud.inventory_ui.set_inventory_open(true)
            elif view["name"] == "phone":
                hud.phone.set_phone_open(true)
            elif view["name"] == "dialogue":
                hud.dialogue.start_dialogue("Бабушка Зина", ["Сынок, у подъезда человек с планшетом ищет оперативку. Не шуми и спрячь её."], ["Спасибо!"])
        if str(view["name"]).begins_with("ending_"):
            var ending_id: String = str(view["name"]).trim_prefix("ending_")
            # Render the same built-in final card on its production CanvasLayer.
            # Use the exact production ending screen and its dedicated layer.
            var final_card: EndingScreen = gm.get("ending_screen") as EndingScreen
            final_card.show_ending(ending_id, "Время: 03:42 · Предметов: 12 · DDR5 сохранена")
            print("ENDING_SCREEN_VISIBLE: ", final_card.visible, " id=", ending_id)
        if view["name"] == "chase" and gm.get("sam") != null:
            (gm.get("sam") as SamAltmanAI).state = SamAltmanAI.State.CHASE
        for _frame in 3:
            await process_frame
        _capture(str(view["name"]))
    quit(0)


func _capture(suffix: String) -> void:
    var dir := ProjectSettings.globalize_path("res://Screenshots")
    if not DirAccess.dir_exists_absolute(dir):
        DirAccess.make_dir_absolute(dir)
    var image := root.get_texture().get_image()
    var path := dir.path_join("%s_%s.jpg" % [prefix, suffix])
    var err := image.save_jpg(path, 0.9)
    if err != OK:
        printerr("Screenshot failed: ", path, " error=", err)
        return
    print("SCREENSHOT_SAVED: ", path, " ", image.get_width(), "x", image.get_height())
