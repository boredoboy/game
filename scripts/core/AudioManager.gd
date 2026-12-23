extends Node
## Автозагрузка AudioManager: шины Master/Music/SFX/Ambience/Voice, процедурные звуки,
## пространственные эффекты и адаптивная музыка (спокойная/тревожная подложки).

const BUS_NAMES: Array[String] = ["Master", "Music", "SFX", "Ambience", "Voice"]

var _streams: Dictionary = {}
var _music_calm: AudioStreamPlayer
var _music_tense: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _music_intensity: float = 0.0


func _init() -> void:
    _ensure_buses()


func _ready() -> void:
    _music_calm = _make_bus_player("Music")
    _music_tense = _make_bus_player("Music")
    _ambience_player = _make_bus_player("Ambience")
    _music_calm.stream = get_stream("music_calm")
    _music_tense.stream = get_stream("music_tense")
    _ambience_player.stream = get_stream("ambience_wind")
    _music_calm.volume_db = -14.0
    _music_tense.volume_db = -40.0
    _ambience_player.volume_db = -18.0
    _music_calm.play()
    _music_tense.play()
    _ambience_player.play()
    set_music_intensity(0.0)


func _ensure_buses() -> void:
    for bus_name in BUS_NAMES:
        if AudioServer.get_bus_index(bus_name) < 0:
            var idx := AudioServer.bus_count
            AudioServer.add_bus(idx)
            AudioServer.set_bus_name(idx, bus_name)
            if bus_name != "Master":
                AudioServer.set_bus_send(idx, "Master")


func _make_bus_player(bus_name: String) -> AudioStreamPlayer:
    var player := AudioStreamPlayer.new()
    player.bus = bus_name
    add_child(player)
    return player


func apply_volumes(master: float, music: float, sfx: float, ambience: float, voice: float) -> void:
    _set_bus_linear("Master", master)
    _set_bus_linear("Music", music)
    _set_bus_linear("SFX", sfx)
    _set_bus_linear("Ambience", ambience)
    _set_bus_linear("Voice", voice)


func _set_bus_linear(bus_name: String, linear_value: float) -> void:
    var idx := AudioServer.get_bus_index(bus_name)
    if idx < 0:
        return
    var clamped := clampf(linear_value, 0.0, 1.0)
    if clamped <= 0.001:
        AudioServer.set_bus_volume_db(idx, -60.0)
    else:
        AudioServer.set_bus_volume_db(idx, linear_to_db(clamped))


func get_stream(stream_name: String) -> AudioStreamWAV:
    if _streams.has(stream_name):
        return _streams[stream_name]
    var stream := ProceduralAudio.named_stream(stream_name)
    _streams[stream_name] = stream
    return stream


func play_sfx(stream_name: String, volume_db: float = 0.0, bus_name: String = "SFX") -> void:
    var player := AudioStreamPlayer.new()
    player.bus = bus_name
    player.stream = get_stream(stream_name)
    player.volume_db = volume_db
    add_child(player)
    player.finished.connect(func() -> void: player.queue_free())
    player.play()


func play_sfx_3d(stream_name: String, world_pos: Vector3, volume_db: float = 0.0, max_distance: float = 32.0) -> void:
    var player := AudioStreamPlayer3D.new()
    player.bus = "SFX"
    player.stream = get_stream(stream_name)
    player.volume_db = volume_db
    player.max_distance = max_distance
    player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
    add_child(player)
    player.global_position = world_pos # только после добавления в дерево, иначе позиция игнорируется
    player.finished.connect(func() -> void: player.queue_free())
    player.play()


func play_voice(stream_name: String, volume_db: float = 0.0) -> void:
    play_sfx(stream_name, volume_db, "Voice")


func set_music_intensity(intensity: float) -> void:
    _music_intensity = clampf(intensity, 0.0, 1.0)
    if _music_calm == null or _music_tense == null:
        return
    _music_calm.volume_db = lerpf(-13.0, -26.0, _music_intensity)
    _music_tense.volume_db = lerpf(-40.0, -12.0, _music_intensity)


func get_music_intensity() -> float:
    return _music_intensity
