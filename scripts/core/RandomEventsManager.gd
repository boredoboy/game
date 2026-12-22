class_name RandomEventsManager
extends Node
## Случайные события с контролируемыми вероятностями. Эффекты применяет GameManager;
## события намеренно не могут сломать прохождение (например, точка курьера меняется
## только до фактической доставки платы).

signal random_event(event_id: String)

const EVENT_IDS: Array[String] = [
    "neighbor", "lift", "car_alarm", "unknown_message", "babushkas_move",
    "power_flicker", "tv_on", "radio_on", "sam_rapid_loses_link", "courier_change_drop",
]

var next_event_in: float = 50.0
var events_fired: int = 0
var last_event: String = ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    _rng.randomize()


func reset_events() -> void:
    next_event_in = randf_range(40.0, 70.0)
    events_fired = 0
    last_event = ""


func update_events(delta: float, can_fire: bool) -> void:
    if not can_fire:
        return
    next_event_in -= delta
    if next_event_in > 0.0:
        return
    next_event_in = randf_range(45.0, 90.0)
    var event_id := EVENT_IDS[_rng.randi_range(0, EVENT_IDS.size() - 1)]
    last_event = event_id
    events_fired += 1
    random_event.emit(event_id)
