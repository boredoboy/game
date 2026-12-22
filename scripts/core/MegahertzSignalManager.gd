class_name MegahertzSignalManager
extends Node
## Главная механика «Запах мегагерц»: шкала обнаружения DDR5 0..100%.
## Рост зависит от расстояния до Сэма, состояния памяти (морозилка, фольга, корпус ПК,
## глушилка), а ложная цель-приманка может перехватить сигнал.

signal detection_changed(value: float)
signal signal_locked(world_pos: Vector3, from_decoy: bool)

const LOCK_THRESHOLD: float = 72.0

var detection: float = 0.0
var decoy_pos: Vector3 = Vector3.ZERO
var decoy_remaining: float = 0.0
var shield_remaining: float = 0.0
var _locked_sent: bool = false


func set_decoy(pos: Vector3, duration: float) -> void:
    decoy_pos = pos
    decoy_remaining = duration


func activate_shield(seconds: float = 30.0) -> void:
    shield_remaining = maxf(shield_remaining, seconds)


func get_tracked_position(real_pos: Vector3) -> Vector3:
    if decoy_remaining > 0.0:
        return decoy_pos
    return real_pos


func is_decoy_active() -> bool:
    return decoy_remaining > 0.0


## ddr5_state: none / carried / frozen / pc_case / shielded / dropped / installed.
## room_factor: 1.0 на улице, ~0.7 внутри здания.
func update_signal(delta: float, sam_pos: Vector3, ddr5_pos: Vector3, ddr5_state: String, jammer_active: bool, room_factor: float = 1.0) -> void:
    if decoy_remaining > 0.0:
        decoy_remaining = maxf(0.0, decoy_remaining - delta)
    if shield_remaining > 0.0:
        shield_remaining = maxf(0.0, shield_remaining - delta)

    var tracked := get_tracked_position(ddr5_pos)
    var effective_state := ddr5_state
    if shield_remaining > 0.0 and (ddr5_state == "carried" or ddr5_state == "dropped"):
        effective_state = "shielded"
    if ddr5_state == "shielded":
        # Предмет shielded_ddr5 сам по себе даёт 30 секунд: GameManager активирует щит при подборе/крафте.
        effective_state = "shielded" if shield_remaining > 0.0 else "carried"

    var rate := 0.0
    var distance := sam_pos.distance_to(tracked)
    if effective_state != "none" and effective_state != "installed" and effective_state != "frozen" and effective_state != "shielded":
        var proximity := clampf((30.0 - distance) / 30.0, 0.0, 1.0)
        rate = proximity * proximity * 26.0 + clampf((18.0 - distance) * 0.45, 0.0, 8.0)
        rate *= room_factor
        if effective_state == "pc_case":
            rate *= 0.5
        if jammer_active:
            rate *= 0.4

    if rate > 0.05:
        detection = clampf(detection + (rate - 1.5) * delta, 0.0, 100.0)
    else:
        var decay := 9.0
        if effective_state == "frozen" or effective_state == "shielded":
            decay = 16.0
        if effective_state == "installed":
            decay = 40.0
        detection = clampf(detection - decay * delta, 0.0, 100.0)

    detection_changed.emit(detection)

    if detection >= LOCK_THRESHOLD and not _locked_sent and effective_state != "none" and effective_state != "installed":
        _locked_sent = true
        signal_locked.emit(tracked, decoy_remaining > 0.0)
    if detection < 35.0:
        _locked_sent = false


func reset_signal() -> void:
    detection = 0.0
    decoy_remaining = 0.0
    shield_remaining = 0.0
    _locked_sent = false
    detection_changed.emit(0.0)


func get_debug_text() -> String:
    return "Запах %.0f%% | приманка %.0fс | фольга %.0fс" % [detection, decoy_remaining, shield_remaining]
