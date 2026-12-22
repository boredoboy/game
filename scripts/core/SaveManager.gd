extends Node
## Автозагрузка SaveManager: JSON-сейвы user://altman_save.json (версия формата),
## отдельный профиль user://altman_profile.json с разблокированными концовками.
## Проверяет повреждённые файлы и не падает на них.

const SAVE_PATH: String = "user://altman_save.json"
const PROFILE_PATH: String = "user://altman_profile.json"
const SAVE_VERSION: int = 3

var last_error: String = ""
var save_path: String = SAVE_PATH
var profile_path: String = PROFILE_PATH
var _profile_cache: Dictionary = {}


func has_save() -> bool:
    return FileAccess.file_exists(save_path)


func save_game(data: Dictionary) -> bool:
    var payload := data.duplicate(true)
    payload["save_version"] = SAVE_VERSION
    payload["saved_at_unix"] = int(Time.get_unix_time_from_system())
    var text := JSON.stringify(payload, "\t")
    var file := FileAccess.open(save_path, FileAccess.WRITE)
    if file == null:
        last_error = "Не удалось открыть файл сохранения на запись."
        return false
    file.store_string(text)
    file.close()
    return true


func load_game() -> Dictionary:
    last_error = ""
    if not FileAccess.file_exists(save_path):
        last_error = "Файл сохранения отсутствует."
        return {}
    var file := FileAccess.open(save_path, FileAccess.READ)
    if file == null:
        last_error = "Не удалось открыть файл сохранения."
        return {}
    var text := file.get_as_text()
    file.close()
    var parsed: Variant = JSON.parse_string(text)
    if not (parsed is Dictionary):
        last_error = "Повреждённый файл сохранения (не JSON-объект)."
        return {}
    var data: Dictionary = parsed
    if int(data.get("save_version", -1)) != SAVE_VERSION:
        last_error = "Несовместимая версия сохранения: %s (нужна %s)." % [str(data.get("save_version", "?")), str(SAVE_VERSION)]
        return {}
    if not validate_save(data):
        return {}
    return data


func validate_save(data: Dictionary) -> bool:
    var pos: Variant = data.get("player_pos", null)
    if not (pos is Array) or (pos as Array).size() != 3:
        last_error = "Сейв повреждён: нет корректной позиции игрока."
        return false
    if not (data.get("inventory", null) is Array):
        last_error = "Сейв повреждён: нет инвентаря."
        return false
    if not data.has("quest_stage"):
        last_error = "Сейв повреждён: нет стадии квеста."
        return false
    return true


func delete_save() -> void:
    if FileAccess.file_exists(save_path):
        DirAccess.remove_absolute(save_path)


func load_profile() -> Dictionary:
    if not _profile_cache.is_empty():
        return _profile_cache
    _profile_cache = {"unlocked_endings": [], "hardcore_completed": false}
    if FileAccess.file_exists(profile_path):
        var file := FileAccess.open(profile_path, FileAccess.READ)
        if file != null:
            var parsed: Variant = JSON.parse_string(file.get_as_text())
            file.close()
            if parsed is Dictionary:
                _profile_cache = parsed
    if not (_profile_cache.get("unlocked_endings", null) is Array):
        _profile_cache["unlocked_endings"] = []
    return _profile_cache


func save_profile() -> void:
    var file := FileAccess.open(profile_path, FileAccess.WRITE)
    if file == null:
        return
    file.store_string(JSON.stringify(load_profile(), "\t"))
    file.close()


func unlock_ending(ending_id: String) -> void:
    var profile := load_profile()
    var endings: Array = profile.get("unlocked_endings", [])
    if not endings.has(ending_id):
        endings.append(ending_id)
        profile["unlocked_endings"] = endings
    if ending_id == "legalization" or ending_id == "kcas":
        profile["hardcore_completed"] = bool(profile.get("completed_any", false))
    profile["completed_any"] = true
    save_profile()


func is_ending_unlocked(ending_id: String) -> bool:
    var endings: Array = load_profile().get("unlocked_endings", [])
    return endings.has(ending_id)


func unlocked_endings() -> Array:
    return load_profile().get("unlocked_endings", [])


func make_vector3_array(v: Vector3) -> Array:
    return [v.x, v.y, v.z]


func array_to_vector3(a: Array, fallback: Vector3) -> Vector3:
    if a.size() != 3:
        return fallback
    return Vector3(float(a[0]), float(a[1]), float(a[2]))
