class_name NoiseManager
extends Node
## Источник всех игровых шумов: шаги, двери, техника, домофон и приманки.
## Сэм подписан на сигнал noise_emitted и реагирует по радиусу и типу шума.

signal noise_emitted(world_pos: Vector3, radius: float, kind: String, intensity: float)

var last_noise_pos: Vector3 = Vector3.ZERO
var last_noise_kind: String = ""
var last_noise_time: float = -100.0
var total_noises: int = 0


func emit_noise(world_pos: Vector3, radius: float, kind: String, intensity: float = 1.0) -> void:
    last_noise_pos = world_pos
    last_noise_kind = kind
    last_noise_time = Time.get_ticks_msec() / 1000.0
    total_noises += 1
    noise_emitted.emit(world_pos, radius, kind, intensity)


func get_debug_text() -> String:
    return "Шум: %s @ %s (всего %d)" % [last_noise_kind, str(last_noise_pos), total_noises]
