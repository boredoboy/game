extends SceneTree
## Автоматические скриншоты игры для визуальной ревизии в CI:
##   godot --path . --rendering-driver opengl3 --resolution 640x360 \
##       --script tests/take_screenshots.gd -- res://scenes/main/game.tscn game
##   godot ... --script tests/take_screenshots.gd -- res://scenes/main/main_menu.tscn menu
## Сохраняет JPEG в res://shots/. Игрок и Сэм замораживаются, камера ставится
## в контрольные точки (квартира, двор, крыша, подъезд, гаражи, Сэм крупным планом).

var _stage: int = 0
var _wait: int = 0
var _scene_path: String = "res://scenes/main/game.tscn"
var _prefix: String = "game"
var _instance: Node = null
var _player: Node3D = null
var _views: Array = []
var _view_index: int = 0


func _init() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() >= 1:
        _scene_path = str(args[0])
    if args.size() >= 2:
        _prefix = str(args[1])


func _process(_delta: float) -> bool:
    match _stage:
        0:
            var packed := load(_scene_path) as PackedScene
            if packed == null:
                printerr("Не удалось загрузить сцену: ", _scene_path)
                quit(1)
                return true
            _instance = packed.instantiate()
            root.add_child(_instance)
            _stage = 1
            _wait = 50 if _scene_path.contains("main_menu") else 8
        1:
            _wait -= 1
            if _wait <= 0:
                if _scene_path.contains("main_menu"):
                    _capture("menu")
                    quit(0)
                    return true
                _setup_game_views()
                _stage = 2
                _wait = 0
        2:
            _wait -= 1
            if _wait > 0:
                return false
            if _view_index >= _views.size():
                quit(0)
                return true
            var view: Dictionary = _views[_view_index]
            _apply_view(view)
            _capture(str(view["name"]))
            _view_index += 1
            _wait = 3
    return false


func _setup_game_views() -> void:
    _player = get_first_node_in_group("player") as Node3D
    if _player == null:
        printerr("Игрок не найден в игровой сцене")
        quit(1)
        return
    _player.set_physics_process(false)
    _player.set_process(false)
    for node in get_nodes_in_group("sam"):
        (node as Node).set_physics_process(false)
        (node as Node).set_process(false)
    var world_builder: Node = _instance.get("world_builder")
    var spawn_pos: Vector3 = Vector3(0, 0, 0)
    if world_builder != null and world_builder.has_method("get_marker"):
        spawn_pos = world_builder.call("get_marker", "player_spawn", Vector3.ZERO)
    var sam_pos := Vector3(16, 0.4, 12)
    var sam_nodes := get_nodes_in_group("sam")
    if not sam_nodes.is_empty():
        sam_pos = (sam_nodes[0] as Node3D).global_position
    var sam_cam_pos: Vector3 = sam_pos + Vector3(2.6, 1.5, 2.6)
    var to_sam: Vector3 = sam_pos - sam_cam_pos
    var sam_yaw: float = atan2(-to_sam.x, -to_sam.z)
    _views = [
        {"name": "apartment", "pos": spawn_pos + Vector3(0, 0.2, 0), "yaw": -0.6, "pitch": -0.05},
        {"name": "yard", "pos": Vector3(2, 3.4, 17), "yaw": 0.0, "pitch": -0.28},
        {"name": "roof", "pos": Vector3(3.5, 11.4, -15.5), "yaw": PI, "pitch": -0.42},
        {"name": "entrance", "pos": Vector3(16.5, 1.7, -8.6), "yaw": PI * 0.5, "pitch": 0.0},
        {"name": "garages", "pos": Vector3(27, 2.2, 3), "yaw": -PI * 0.5, "pitch": -0.12},
        {"name": "sam_closeup", "pos": sam_cam_pos, "yaw": sam_yaw, "pitch": -0.08},
    ]


func _apply_view(view: Dictionary) -> void:
    var pos: Vector3 = view["pos"]
    _player.global_position = pos
    _player.rotation = Vector3(0, float(view["yaw"]), 0)
    var head: Node3D = _player.get("head")
    if head != null:
        head.rotation = Vector3(float(view["pitch"]), 0, 0)


func _capture(name_suffix: String) -> void:
    var shots_dir: String = ProjectSettings.globalize_path("res://shots")
    if not DirAccess.dir_exists_absolute(shots_dir):
        DirAccess.make_dir_absolute(shots_dir)
    var img: Image = root.get_texture().get_image()
    var file_name: String = "%s_%s.jpg" % [_prefix, name_suffix]
    var path: String = shots_dir.path_join(file_name)
    img.save_jpg(path, 0.62)
    print("SCREENSHOT_SAVED: ", path, " size=", img.get_width(), "x", img.get_height())
