extends Node
## Автозагрузка Settings: регистрация Input Map кодом (без хрупкой ручной сериализации
## project.godot), хранение настроек в user://altman_settings.cfg и их применение.
## Имя автозагрузки — Settings, поэтому классовое имя здесь не объявляем.

const SETTINGS_PATH: String = "user://altman_settings.cfg"

var mouse_sensitivity: float = 0.0022
var fov: float = 75.0
var master_volume: float = 0.9
var music_volume: float = 0.7
var sfx_volume: float = 0.9
var ambience_volume: float = 0.7
var voice_volume: float = 0.9
var quality_preset: String = "medium" # very_low / low / medium / high
var fullscreen: bool = false
var vsync: bool = true
var post_process_enabled: bool = true
var fps_limit: int = 0 # 0 = без ограничения
var shadow_quality: String = "medium"
var texture_quality: String = "medium"
var window_resolution: String = "1280x720" # формат "WxH", применяется в оконном режиме


func _init() -> void:
    register_input_actions()


func _ready() -> void:
    load_settings()
    apply_settings()


func _add_key_action(action: String, physical_key: Key) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var ev := InputEventKey.new()
    ev.physical_keycode = physical_key
    InputMap.action_add_event(action, ev)


func _add_mouse_action(action: String, button: MouseButton) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var ev := InputEventMouseButton.new()
    ev.button_index = button
    InputMap.action_add_event(action, ev)


func register_input_actions() -> void:
    _add_key_action("move_forward", KEY_W)
    _add_key_action("move_forward", KEY_UP)
    _add_key_action("move_back", KEY_S)
    _add_key_action("move_back", KEY_DOWN)
    _add_key_action("move_left", KEY_A)
    _add_key_action("move_left", KEY_LEFT)
    _add_key_action("move_right", KEY_D)
    _add_key_action("move_right", KEY_RIGHT)
    _add_key_action("sprint", KEY_SHIFT)
    _add_key_action("crouch", KEY_CTRL)
    _add_key_action("jump", KEY_SPACE)
    _add_key_action("interact", KEY_E)
    _add_key_action("drop_item", KEY_G)
    _add_key_action("phone", KEY_TAB)
    _add_key_action("inventory_panel", KEY_I)
    _add_key_action("pause_game", KEY_ESCAPE)
    _add_key_action("debug_panel", KEY_F1)
    _add_key_action("slot_1", KEY_1)
    _add_key_action("slot_2", KEY_2)
    _add_key_action("slot_3", KEY_3)
    _add_key_action("slot_4", KEY_4)
    _add_key_action("slot_5", KEY_5)
    _add_mouse_action("use_item", MOUSE_BUTTON_LEFT)
    _add_mouse_action("alt_use", MOUSE_BUTTON_RIGHT)
    if not InputMap.has_action("wheel_up"):
        InputMap.add_action("wheel_up")
    if not InputMap.has_action("wheel_down"):
        InputMap.add_action("wheel_down")


func load_settings() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SETTINGS_PATH) != OK:
        return
    mouse_sensitivity = float(cfg.get_value("control", "mouse_sensitivity", mouse_sensitivity))
    fov = clampf(float(cfg.get_value("control", "fov", fov)), 65.0, 110.0)
    master_volume = clampf(float(cfg.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
    music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
    sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
    ambience_volume = clampf(float(cfg.get_value("audio", "ambience_volume", ambience_volume)), 0.0, 1.0)
    voice_volume = clampf(float(cfg.get_value("audio", "voice_volume", voice_volume)), 0.0, 1.0)
    quality_preset = str(cfg.get_value("graphics", "quality_preset", quality_preset))
    fullscreen = bool(cfg.get_value("graphics", "fullscreen", fullscreen))
    vsync = bool(cfg.get_value("graphics", "vsync", vsync))
    post_process_enabled = bool(cfg.get_value("graphics", "post_process_enabled", post_process_enabled))
    fps_limit = int(cfg.get_value("graphics", "fps_limit", fps_limit))
    shadow_quality = str(cfg.get_value("graphics", "shadow_quality", shadow_quality))
    texture_quality = str(cfg.get_value("graphics", "texture_quality", texture_quality))
    window_resolution = str(cfg.get_value("graphics", "window_resolution", window_resolution))


func save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("control", "mouse_sensitivity", mouse_sensitivity)
    cfg.set_value("control", "fov", fov)
    cfg.set_value("audio", "master_volume", master_volume)
    cfg.set_value("audio", "music_volume", music_volume)
    cfg.set_value("audio", "sfx_volume", sfx_volume)
    cfg.set_value("audio", "ambience_volume", ambience_volume)
    cfg.set_value("audio", "voice_volume", voice_volume)
    cfg.set_value("graphics", "quality_preset", quality_preset)
    cfg.set_value("graphics", "fullscreen", fullscreen)
    cfg.set_value("graphics", "vsync", vsync)
    cfg.set_value("graphics", "post_process_enabled", post_process_enabled)
    cfg.set_value("graphics", "fps_limit", fps_limit)
    cfg.set_value("graphics", "shadow_quality", shadow_quality)
    cfg.set_value("graphics", "texture_quality", texture_quality)
    cfg.set_value("graphics", "window_resolution", window_resolution)
    cfg.save(SETTINGS_PATH)


func apply_settings() -> void:
    Engine.max_fps = fps_limit
    if DisplayServer.get_name() != "headless":
        var vsync_mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
        DisplayServer.window_set_vsync_mode(vsync_mode)
        var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
        DisplayServer.window_set_mode(mode)
        if not fullscreen:
            var parts := window_resolution.split("x")
            if parts.size() == 2:
                var rx := int(parts[0])
                var ry := int(parts[1])
                if rx > 0 and ry > 0:
                    DisplayServer.window_set_size(Vector2i(rx, ry))
    if has_node("/root/AudioManager"):
        var am: Node = get_node("/root/AudioManager")
        if am.has_method("apply_volumes"):
            am.call("apply_volumes", master_volume, music_volume, sfx_volume, ambience_volume, voice_volume)
    save_settings()


## Профиль качества: GameManager применяет его к свету/туману/частицам мира.
func shadows_enabled() -> bool:
    if quality_preset == "very_low":
        return false
    return shadow_quality != "off"


func view_distance() -> float:
    match quality_preset:
        "very_low":
            return 45.0
        "low":
            return 70.0
        "high":
            return 160.0
        _:
            return 110.0


func particle_amount() -> int:
    match quality_preset:
        "very_low":
            return 0
        "low":
            return 24
        "medium":
            return 64
        _:
            return 128
