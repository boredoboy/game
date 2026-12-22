class_name HallucinationManager
extends Node
## Шкала галлюцинаций («шиза») 0..100%. Растёт в темноте, в укрытиях, рядом с Сэмом
## и от глушилок; снижается чаем и ЭЛТ-телевизором. При 100% — секретная концовка.

signal hallucination_changed(value: float, stage: int)
signal reached_maximum
signal stage_changed(stage: int)

var value: float = 0.0
var calm_remaining: float = 0.0
var _stage: int = 0
var _max_sent: bool = false
var _false_event_timer: float = 14.0


func get_stage() -> int:
    if value >= 100.0:
        return 3
    if value >= 75.0:
        return 2
    if value >= 50.0:
        return 1
    return 0


## context: {darkness: 0..1, in_hide: bool, sam_distance: float (-1 если неизвестно), jammer: bool}
func update_hallucination(delta: float, context: Dictionary) -> void:
    if calm_remaining > 0.0:
        calm_remaining = maxf(0.0, calm_remaining - delta)
    var darkness := clampf(float(context.get("darkness", 0.0)), 0.0, 1.0)
    var in_hide := bool(context.get("in_hide", false))
    var sam_distance := float(context.get("sam_distance", -1.0))
    var jammer := bool(context.get("jammer", false))

    var rate := 0.0
    rate += darkness * 0.85
    if in_hide:
        rate += 2.1
    if sam_distance >= 0.0 and sam_distance < 9.0:
        rate += (9.0 - sam_distance) * 0.35
    if jammer:
        rate += 0.9

    if calm_remaining > 0.0:
        rate -= 2.4

    value = clampf(value + rate * delta, 0.0, 100.0)
    var new_stage := get_stage()
    if new_stage != _stage:
        _stage = new_stage
        stage_changed.emit(new_stage)
    hallucination_changed.emit(value, new_stage)

    if value >= 100.0 and not _max_sent:
        _max_sent = true
        reached_maximum.emit()
    if value < 88.0:
        _max_sent = false


func apply_calm(amount: float, calm_seconds: float = 25.0) -> void:
    value = clampf(value - amount, 0.0, 100.0)
    calm_remaining = maxf(calm_remaining, calm_seconds)
    hallucination_changed.emit(value, get_stage())


func tick_false_events(delta: float) -> bool:
    ## Возвращает true, когда GameManager должен устроить ложное событие (шаги/звонок/шёпот).
    if get_stage() < 1:
        _false_event_timer = 14.0
        return false
    _false_event_timer -= delta
    if _false_event_timer <= 0.0:
        _false_event_timer = lerpf(18.0, 7.0, float(get_stage()) / 3.0)
        return true
    return false


func get_shader_intensity() -> float:
    if value < 38.0:
        return 0.0
    return clampf((value - 38.0) / 62.0, 0.0, 1.0)


func reset_hallucination() -> void:
    value = 0.0
    calm_remaining = 0.0
    _stage = 0
    _max_sent = false
    hallucination_changed.emit(0.0, 0)
