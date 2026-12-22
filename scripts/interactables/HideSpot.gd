class_name HideSpot
extends InteractableObject
## Укрытие (шкаф, место под диваном): хранит точку камеры игрока внутри укрытия,
## направление взгляда и точку выхода. Само укрытие не является абсолютной защитой:
## дыхание игрока слышно Сэму, а задержка дыхания (ПКМ) тратит выносливость.

@export var spot_id: String = "wardrobe"
@export var spot_title: String = "Спрятаться"
@export var hide_camera_pos: Vector3 = Vector3.ZERO
@export var hide_yaw_degrees: float = 0.0
@export var hide_pitch_degrees: float = 0.0
@export var exit_pos: Vector3 = Vector3.ZERO
@export var exit_yaw_degrees: float = 0.0
@export var noise_radius: float = 7.0
