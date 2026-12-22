class_name QuestManager
extends Node
## Сюжетные стадии и цели. Логику переходов выполняет GameManager, здесь — состояние и тексты целей.

signal quest_changed(stage: int, objective: String)

const STAGE_INTRO: int = 0
const STAGE_WAIT_COURIER: int = 1
const STAGE_COLLECT_CASH: int = 2
const STAGE_CHOOSE_DROP: int = 3
const STAGE_PAY_COURIER: int = 4
const STAGE_GET_BOARD: int = 5
const STAGE_RETURN_HOME: int = 6
const STAGE_INSTALL: int = 7
const STAGE_BOOT: int = 8
const STAGE_DONE: int = 9

var current_stage: int = STAGE_INTRO
var elapsed_time: float = 0.0
var cash_seen: int = 0
var drop_point: String = "garage" # garage = за гаражами, roof = крыша подъезда
var board_delivered: bool = false
var board_picked_up: bool = false
var ddr5_hidden_once: bool = false
var ddr5_frozen_now: bool = false
var motherboard_installed: bool = false
var fake_decoy_successes: int = 0
var kcas_available: bool = false
var kcas_installed: bool = false
var intro_hide_done: bool = false


func reset_quest() -> void:
    current_stage = STAGE_INTRO
    elapsed_time = 0.0
    cash_seen = 0
    drop_point = "garage"
    board_delivered = false
    board_picked_up = false
    ddr5_hidden_once = false
    ddr5_frozen_now = false
    motherboard_installed = false
    fake_decoy_successes = 0
    kcas_available = false
    kcas_installed = false
    intro_hide_done = false
    quest_changed.emit(current_stage, get_objective_text())


func set_stage(new_stage: int) -> void:
    if new_stage == current_stage:
        quest_changed.emit(current_stage, get_objective_text())
        return
    current_stage = new_stage
    quest_changed.emit(current_stage, get_objective_text())


func refresh_objective() -> void:
    quest_changed.emit(current_stage, get_objective_text())


func get_objective_text() -> String:
    match current_stage:
        STAGE_INTRO:
            if intro_hide_done:
                return "Пережить первые три минуты. Не попадайся Сэму на глаза."
            return "Спрячь DDR5 (морозилка, корпус ПК или фольга) и переживи первые минуты."
        STAGE_WAIT_COURIER:
            return "Дождаться курьера (телефон — Tab). Сэм уже обходит двор."
        STAGE_COLLECT_CASH:
            return "Собери 3 пачки наличных: квартира, почтовый ящик, подвал. Собрано: %d/3" % cash_seen
        STAGE_CHOOSE_DROP:
            return "Выбери точку сброса по телефону: за гаражами или на крыше."
        STAGE_PAY_COURIER:
            if drop_point == "roof":
                return "Встреть курьера на крыше и отдай 3 пачки наличных."
            return "Встреть курьера за гаражами и отдай 3 пачки наличных."
        STAGE_GET_BOARD:
            return "Забери материнскую плату в точке сброса и возвращайся домой."
        STAGE_RETURN_HOME:
            if ddr5_frozen_now:
                return "Вернись домой и отогрей DDR5 в руках (E на памяти — 5 секунд)."
            return "Вернись домой к компьютеру."
        STAGE_INSTALL:
            return "Установи материнскую плату и DDR5 в системный блок (E у ПК)."
        STAGE_BOOT:
            return "Включи компьютер. Мегагерцы скроются от радара."
        STAGE_DONE:
            return "История завершена."
        _:
            return ""
