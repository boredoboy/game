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
        {"name": "sam_closeup", "pos": sam_cam_pos, "yaw": atan2(-to_sam.x, -to_sam.z), "pitch": -0.08},
    ]
    var head: Node3D = player.get("head")
    for view in views:
        if requested_view != "all" and requested_view != str(view["name"]):
            continue
        player.global_position = view["pos"]
        player.rotation = Vector3(0, view["yaw"], 0)
        if head != null:
            head.rotation = Vector3(view["pitch"], 0, 0)
        for _frame in 3:
            await process_frame
        _capture(str(view["name"]))
    quit(0)


func _capture(suffix: String) -> void:
    var dir := ProjectSettings.globalize_path("res://shots")
    if not DirAccess.dir_exists_absolute(dir):
        DirAccess.make_dir_absolute(dir)
    var image := root.get_texture().get_image()
    var path := dir.path_join("%s_%s.jpg" % [prefix, suffix])
    var err := image.save_jpg(path, 0.62)
    if err != OK:
        printerr("Screenshot failed: ", path, " error=", err)
        return
    print("SCREENSHOT_SAVED: ", path, " ", image.get_width(), "x", image.get_height())
