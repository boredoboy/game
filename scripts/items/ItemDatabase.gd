class_name ItemDatabase
extends RefCounted
## База предметов. Сначала пробует загрузить .tres из resources/items,
## если файл недоступен — собирает идентичные определения кодом (без внешних зависимостей).

const ALL_IDS: Array[String] = [
    "ddr5", "shielded_ddr5", "fake_ddr5", "ddr2", "foil", "tape", "cash",
    "seeds", "hdd", "hdd_decoy", "cable", "motherboard", "tea", "hot_tea",
    "mug", "energy_drink", "keys", "kcas_psu",
]

static var _cache: Dictionary = {}


static func get_item(item_id: String) -> ItemData:
    if _cache.has(item_id):
        return _cache[item_id]
    var data: ItemData = null
    var path := "res://resources/items/%s.tres" % item_id
    if ResourceLoader.exists(path):
        var loaded: Resource = load(path)
        if loaded is ItemData:
            data = loaded as ItemData
    if data == null:
        data = _make_code_definition(item_id)
    if data != null:
        _cache[item_id] = data
    return data


static func all_ids() -> Array[String]:
    return ALL_IDS.duplicate()


static func _make_code_definition(item_id: String) -> ItemData:
    var d := ItemData.new()
    d.item_id = item_id
    match item_id:
        "ddr5":
            d.display_name = "DDR5 32 ГБ"
            d.description = "Свежая память 32 ГБ / 6000+ МГц. Источник мегагерц, который ищет Сэм."
            d.mesh_kind = "ram"
            d.color = Color(0.12, 0.55, 0.25)
            d.usable = true
            d.mass = 0.08
        "shielded_ddr5":
            d.display_name = "DDR5 в фольге"
            d.description = "Экранированная фольгой память. Сигнал не виден радаром 30 секунд, потом фольга разрушается."
            d.mesh_kind = "ram_shielded"
            d.color = Color(0.75, 0.78, 0.82)
            d.usable = true
            d.mass = 0.1
        "fake_ddr5":
            d.display_name = "Фейковая DDR5"
            d.description = "DDR2, обмотанная синей изолентой. Пахнет мегагерцами. Почти."
            d.mesh_kind = "ram_fake"
            d.color = Color(0.2, 0.35, 0.8)
            d.usable = true
            d.mass = 0.11
        "ddr2":
            d.display_name = "DDR2 512 МБ"
            d.description = "Старая планка из соседнего системника. Честно старая."
            d.mesh_kind = "ram_old"
            d.color = Color(0.45, 0.4, 0.3)
            d.mass = 0.09
        "foil":
            d.display_name = "Фольга"
            d.description = "Рулон фольги с кухни. Экранирует сигнал и делает микроволновку счастливой."
            d.mesh_kind = "foil"
            d.color = Color(0.8, 0.82, 0.85)
            d.stackable = true
            d.max_stack = 5
            d.mass = 0.05
        "tape":
            d.display_name = "Изолента"
            d.description = "Синяя изолента. Универсальный ответ на любой вопрос."
            d.mesh_kind = "tape"
            d.color = Color(0.15, 0.25, 0.75)
            d.usable = true
            d.mass = 0.06
        "cash":
            d.display_name = "Пачка наличных"
            d.description = "Три пачки — честная цена материнской платы без документов и совести."
            d.mesh_kind = "cash"
            d.color = Color(0.55, 0.65, 0.45)
            d.stackable = true
            d.max_stack = 9
            d.usable = true
            d.mass = 0.3
        "seeds":
            d.display_name = "Семечки"
            d.description = "Пакет семечек. Валюта, которую уважают бабушки."
            d.mesh_kind = "seeds"
            d.color = Color(0.7, 0.55, 0.3)
            d.stackable = true
            d.max_stack = 9
            d.usable = true
            d.mass = 0.12
        "hdd":
            d.display_name = "Жёсткий диск"
            d.description = "Старый HDD на 500 ГБ. На нём что-то шумело, когда его трясли."
            d.mesh_kind = "hdd"
            d.color = Color(0.55, 0.57, 0.6)
            d.mass = 0.35
        "hdd_decoy":
            d.display_name = "HDD: GPT-6_WEIGHTS_FINAL.bin"
            d.description = "HDD с кабелем: Сэм подключит его к планшету и зависнет на 20 секунд."
            d.mesh_kind = "hdd"
            d.color = Color(0.6, 0.5, 0.2)
            d.usable = true
            d.mass = 0.4
        "cable":
            d.display_name = "Кабель SATA"
            d.description = "Кабель, без которого HDD — просто тяжёлая коробочка."
            d.mesh_kind = "cable"
            d.color = Color(0.8, 0.35, 0.2)
            d.mass = 0.05
        "motherboard":
            d.display_name = "Материнская плата"
            d.description = "Та самая плата под DDR5. Курьер обещал, что «всё цело, брат»."
            d.mesh_kind = "motherboard"
            d.color = Color(0.16, 0.3, 0.55)
            d.usable = true
            d.mass = 0.9
        "tea":
            d.display_name = "Чай (пакетик)"
            d.description = "Пакетик чая. С кружкой и кипятком превращается в успокоение."
            d.mesh_kind = "tea"
            d.color = Color(0.75, 0.6, 0.35)
            d.stackable = true
            d.max_stack = 9
            d.mass = 0.02
        "hot_tea":
            d.display_name = "Горячий чай"
            d.description = "Горячий и настоящий. Снижает тревогу и шизу."
            d.mesh_kind = "mug_full"
            d.color = Color(0.8, 0.5, 0.25)
            d.stackable = true
            d.max_stack = 9
            d.usable = true
            d.mass = 0.35
        "mug":
            d.display_name = "Кружка"
            d.description = "Кружка «ЛУЧШИЙ КОДЕР». Почти пустая, но с потенциалом."
            d.mesh_kind = "mug"
            d.color = Color(0.75, 0.3, 0.25)
            d.usable = true
            d.mass = 0.3
        "energy_drink":
            d.display_name = "Энергетик"
            d.description = "Банки хватит на рывок. Потом — тишина и руки трясутся."
            d.mesh_kind = "can"
            d.color = Color(0.6, 0.75, 0.25)
            d.stackable = true
            d.max_stack = 9
            d.usable = true
            d.mass = 0.25
        "keys":
            d.display_name = "Ключи от квартиры"
            d.description = "Ключи. С ними дверь квартиры можно запереть — Сэму это не понравится."
            d.mesh_kind = "keys"
            d.color = Color(0.85, 0.7, 0.3)
            d.mass = 0.08
        "kcas_psu":
            d.display_name = "Блок питания KCAS"
            d.description = "Дешёвый БП KCAS из коробки у двери. Что может пойти не так?"
            d.mesh_kind = "psu"
            d.color = Color(0.75, 0.2, 0.15)
            d.usable = true
            d.mass = 1.4
        _:
            d.display_name = item_id
            d.description = ""
            d.mesh_kind = "box"
            d.color = Color(0.7, 0.7, 0.7)
    return d
