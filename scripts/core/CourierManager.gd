class_name CourierManager
extends Node
## Курьер: прибывает через 3 минуты после старта, пишет в телефон, принимает точку сброса.
## В хардкоре GPS может глушиться инженерами (GameManager передаёт jammer_active).

signal courier_arrived(drop_point: String)
signal courier_message(text: String)
signal board_delivery_ready(drop_point: String)
signal timer_changed(seconds_left: float)

const TOTAL_WAIT: float = 180.0

var elapsed: float = 0.0
var arrived: bool = false
var drop_point: String = "garage"
var board_timer: float = -1.0
var _msg_30_sent: bool = false
var _msg_120_sent: bool = false
var _msg_170_sent: bool = false


func start_courier() -> void:
    elapsed = 0.0
    arrived = false
    drop_point = "garage"
    board_timer = -1.0
    _msg_30_sent = false
    _msg_120_sent = false
    _msg_170_sent = false


func update_courier(delta: float, track_time: bool = true) -> void:
    if board_timer > 0.0:
        board_timer -= delta
        if board_timer <= 0.0:
            board_timer = -1.0
            board_delivery_ready.emit(drop_point)
    if not track_time or arrived:
        timer_changed.emit(get_time_left())
        return
    elapsed += delta
    timer_changed.emit(get_time_left())
    if elapsed >= 30.0 and not _msg_30_sent:
        _msg_30_sent = true
        courier_message.emit("Курьер: Выехал. Только у вас там какой-то лысый с планшетом ходит, я боюсь.")
    if elapsed >= 120.0 and not _msg_120_sent:
        _msg_120_sent = true
        courier_message.emit("Курьер: Подъезжаю к району. Скажи, куда плату кинуть, чтобы меня не запалили.")
    if elapsed >= 155.0 and not _msg_170_sent:
        _msg_170_sent = true
        courier_message.emit("Курьер: Ещё ~25 секунд. Открой телефон (Tab) и выбери точку: гаражи или крыша.")
    if elapsed >= TOTAL_WAIT and not arrived:
        arrived = true
        courier_arrived.emit(drop_point)
        courier_message.emit("Курьер на связи. Ждёт тебя в точке сброса. Неси 3 пачки наличных.")


func choose_drop(point_id: String) -> void:
    drop_point = point_id
    if point_id == "roof":
        courier_message.emit("Курьер: Крыша? Ладно, залез через люк. Оставлю плату у вентиляции.")
    else:
        courier_message.emit("Курьер: За гаражами. Там тень и никого нет. Иду.")


func schedule_board_delivery(delay_seconds: float = 6.0) -> void:
    board_timer = delay_seconds


func get_time_left() -> float:
    return maxf(0.0, TOTAL_WAIT - elapsed)


func get_status_text(gps_jammed: bool) -> String:
    if gps_jammed:
        return "GPS недоступен: глушилка инженеров OpenAI."
    if arrived:
        var place := "на крыше" if drop_point == "roof" else "за гаражами"
        return "Курьер %s. Плата будет там после оплаты." % place
    var left := int(get_time_left())
    return "Курьер прибудет через %d:%02d. Точка сброса: %s." % [left / 60, left % 60, "крыша" if drop_point == "roof" else "за гаражами"]


func get_debug_text() -> String:
    return "Курьер: %s, осталось %.0fс, точка %s" % ["прибыл" if arrived else "в пути", get_time_left(), drop_point]
