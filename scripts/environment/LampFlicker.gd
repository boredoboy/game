class_name LampFlicker
extends OmniLight3D
## Мерцание подъездных и дворовых ламп. Отключение электричества ставит power_off
## у всех ламп через группу "flicker_lights" (GameManager при рубильнике).

var base_energy: float = 1.4
var flicker_enabled: bool = true
var power_off: bool = false
var _timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    base_energy = light_energy
    _rng.randomize()
    add_to_group("flicker_lights")


func set_power_off(value: bool) -> void:
    power_off = value
    if power_off:
        light_energy = 0.03
    else:
        light_energy = base_energy


func _process(delta: float) -> void:
    if power_off:
        light_energy = 0.02 if _rng.randf() > 0.08 else 0.12
        return
    if not flicker_enabled:
        light_energy = base_energy
        return
    _timer -= delta
    if _timer <= 0.0:
        _timer = _rng.randf_range(0.06, 0.9)
        if _rng.randf() < 0.22:
            light_energy = base_energy * _rng.randf_range(0.35, 0.75)
        else:
            light_energy = base_energy * _rng.randf_range(0.92, 1.08)
