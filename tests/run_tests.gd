extends SceneTree
## Автоматические тесты (headless):
##   godot --headless --path . --script tests/run_tests.gd
## Проверяют базу предметов, инвентарь/крафт, сигнал мегагерц, шизу, квест, курьера,
## навигацию, процедурный звук, сейвы и загрузку сцен (включая полную сцену игры).

var _passed: int = 0
var _failed: int = 0
var _stage: int = 0
var _game_instance: Node = null

const ItemDatabaseScript := preload("res://scripts/items/ItemDatabase.gd")
const InventoryScript := preload("res://scripts/items/InventoryManager.gd")
const SignalScript := preload("res://scripts/core/MegahertzSignalManager.gd")
const HallucinationScript := preload("res://scripts/core/HallucinationManager.gd")
const QuestScript := preload("res://scripts/core/QuestManager.gd")
const CourierScript := preload("res://scripts/core/CourierManager.gd")
const NavScript := preload("res://scripts/ai/NavigationWaypoints.gd")
const AudioScript := preload("res://scripts/audio/ProceduralAudio.gd")
const SaveScript := preload("res://scripts/core/SaveManager.gd")
const SettingsScript := preload("res://scripts/core/SettingsManager.gd")


func _check(condition: bool, message: String) -> void:
    if condition:
        _passed += 1
        print("PASS: ", message)
    else:
        _failed += 1
        printerr("FAIL: ", message)


func _process(_delta: float) -> bool:
    if _stage == 0:
        _stage = 1
        _run_all()
        return false
    # Вторая кадра: _ready игровой сцены уже отработал, проверяем состав мира.
    _check(get_first_node_in_group("player") != null, "игрок появился в игровой сцене")
    var player_node := get_first_node_in_group("player")
    _check(player_node != null and player_node.has_method("set_touch_move") and player_node.has_method("apply_look_pixels"), "сенсорное управление игрока доступно (Android)")
    _check(get_first_node_in_group("sam") != null, "Сэм появился в игровой сцене")
    _check(get_first_node_in_group("navigation") != null, "граф навигации построен")
    if _game_instance != null:
        var built_world := _game_instance.get("world_builder") as WorldBuilder
        _check(built_world != null, "WorldBuilder доступен тестам после полной сборки")
        if built_world != null:
            for district_marker in ["district_flat_1_inside", "district_flat_2_inside", "district_flat_3_inside", "district_tower_0_1_inside", "district_tower_0_2_inside", "district_tower_0_3_inside", "district_tower_1_1_inside", "district_tower_1_2_inside", "district_tower_2_1_inside", "district_tower_2_2_inside", "district_shop_inside", "district_garage_inside"]:
                _check(built_world.markers.has(district_marker), "новый городской интерьер имеет точку входа: %s" % district_marker)
            var courtyard_residents: Dictionary = {}
            for apartment_number in range(1, 13):
                var apartment_suffix := "courtyard_%02d" % apartment_number
                _check(built_world.markers.has("district_%s_inside" % apartment_suffix), "новый квартал: интерьер квартиры %02d существует" % apartment_number)
                _check(built_world.markers.has("district_%s_outside" % apartment_suffix), "новый квартал: обратный портал квартиры %02d существует" % apartment_number)
                var home_profile: Dictionary = built_world.markers.get("district_home_profile_%s" % apartment_suffix, {})
                var resident_name := str(home_profile.get("resident", ""))
                _check(not resident_name.is_empty(), "квартира %02d имеет собственное имя жильца" % apartment_number)
                courtyard_residents[resident_name] = true
                var home_objects: Array = home_profile.get("objects", [])
                _check(home_objects.size() == 4, "квартира %02d содержит четыре интерактивные истории" % apartment_number)
            _check(courtyard_residents.size() == 12, "у каждого нового дома уникальная история жильца")
            var all_home_count := 0
            var all_resident_names: Dictionary = {}
            for marker_name in built_world.markers:
                var marker_key := str(marker_name)
                if marker_key.begins_with("district_home_profile_"):
                    all_home_count += 1
                    var profile: Dictionary = built_world.markers[marker_key]
                    all_resident_names[str(profile.get("resident", ""))] = true
            _check(all_home_count == 22, "все 22 доступные квартиры получают отдельные профили жильцов")
            _check(all_resident_names.size() == 22, "у всех квартир разные жильцы")
            var apartment_object_count := 0
            for node in _game_instance.get_tree().get_nodes_in_group("interactables"):
                if node is InteractableObject and (node as InteractableObject).interaction_id.begins_with("apartment_object:"):
                    apartment_object_count += 1
            _check(apartment_object_count == 88, "в 22 квартирах доступны 88 интерактивных предметов")
            var shop_aisles := 0
            var shop_stock := 0
            for node in _game_instance.get_tree().get_nodes_in_group("interactables"):
                if node is InteractableObject:
                    var interaction_id := (node as InteractableObject).interaction_id
                    if interaction_id.begins_with("district_shop_aisle:"):
                        shop_aisles += 1
                    elif interaction_id.begins_with("district_shop_stock:"):
                        shop_stock += 1
            _check(shop_aisles == 4, "расширенная Пятёрочка содержит четыре интерактивных товарных ряда")
            _check(shop_stock == 3, "в магазине доступны три разных расходника")
            _check(built_world.nav.points.has(156), "граф навигации продолжается до новых гаражей")
            var car_hide := built_world.markers.get("garage_car_hide_spot", null) as HideSpot
            _check(car_hide != null and car_hide.spot_id == "garage_car", "в гараже создано укрытие для салона автомобиля")
            if car_hide != null:
                _check(car_hide.hide_camera_pos.distance_to(car_hide.exit_pos) > 1.0, "укрытие в машине имеет разные точки посадки и выхода")
                var game_manager: Node = _game_instance
                var active_player := get_first_node_in_group("player") as Player
                game_manager.call("_district_transition", "district_shop_inside")
                _check(active_player.global_position.distance_to(built_world.get_marker("district_shop_inside")) < 0.1, "портал магазина переносит игрока в интерьер")
                game_manager.call("_district_transition", "district_shop_outside")
                _check(active_player.global_position.distance_to(built_world.get_marker("district_shop_outside")) < 0.1, "выход из магазина возвращает игрока на улицу")
                game_manager.call("_enter_hide", car_hide)
                _check(active_player.hidden and active_player.global_position.distance_to(car_hide.hide_camera_pos) < 0.1, "укрытие переносит камеру в салон автомобиля")
                game_manager.call("_exit_hide")
                _check(not active_player.hidden and active_player.global_position.distance_to(car_hide.exit_pos) < 0.1, "выход из машины возвращает игрока рядом с водительской дверью")
    if _game_instance != null:
        var final_card: EndingScreen = _game_instance.get("ending_screen") as EndingScreen
        _check(final_card != null, "production EndingScreen создан на отдельном CanvasLayer")
        if final_card != null:
            final_card.show_ending("training", "Тестовый кадр финала")
            _check(final_card.visible and final_card.size.x > 0.0 and final_card.size.y > 0.0, "карточка концовки видима и имеет ненулевой размер viewport")
    print("ИТОГО: пройдено %d, провалено %d" % [_passed, _failed])
    quit(1 if _failed > 0 else 0)
    return true


func _run_all() -> void:
    _test_items()
    _test_inventory()
    _test_signal()
    _test_hallucination()
    _test_quest_and_courier()
    _test_navigation()
    _test_audio()
    _test_save()
    _test_settings_inputs()
    _test_scene_resources()
    # Полная игровая сцена: ловит ошибки сборки мира и связей.
    var game_scene := load("res://scenes/main/game.tscn") as PackedScene
    _check(game_scene != null, "сцена игры загружается")
    if game_scene != null:
        _game_instance = game_scene.instantiate()
        root.add_child(_game_instance)


func _test_items() -> void:
    for item_id in ItemDatabaseScript.all_ids():
        var item = ItemDatabaseScript.get_item(item_id)
        _check(item != null and str(item.get("display_name")) != "", "предмет %s имеет определение" % item_id)


func _test_inventory() -> void:
    var inv = InventoryScript.new()
    _check(inv.add_item("ddr5", 1) == 0, "DDR5 помещается в инвентарь")
    _check(inv.count_item("ddr5") == 1, "DDR5 учтена")
    _check(not inv.find_ddr5_location().is_empty(), "находится слот DDR5 для радара")
    inv.add_item("ddr2", 1)
    inv.add_item("tape", 1)
    var fake_recipe = null
    var shield_recipe = null
    for recipe in inv.recipes:
        if recipe.result_id == "fake_ddr5":
            fake_recipe = recipe
        if recipe.result_id == "shielded_ddr5":
            shield_recipe = recipe
    _check(inv.craft(fake_recipe), "крафт DDR2+изолента = фейк")
    _check(inv.has_item("fake_ddr5"), "фейковая DDR5 создана")
    _check(not inv.craft(shield_recipe), "крафт DDR5+фольга без фольги запрещён")
    inv.add_item("foil", 1)
    _check(inv.craft(shield_recipe), "крафт экранированной DDR5")
    _check(inv.has_item("shielded_ddr5") and not inv.has_item("ddr5"), "DDR5 превратилась в экранированную")
    # Переполнение: 5 слотов непохожих предметов.
    var inv2 = InventoryScript.new()
    for id in ["ddr5", "ddr2", "hdd", "cable", "motherboard"]:
        inv2.add_item(id, 1)
    _check(inv2.add_item("keys", 1) == 1, "переполненный инвентарь возвращает остаток")
    inv2.move_slot(0, 1)
    _check(str(inv2.slots[1].get("item_id", "")) == "ddr5", "перемещение между слотами")
    var saved = inv2.serialize()
    var inv3 = InventoryScript.new()
    inv3.deserialize(saved)
    _check(inv3.count_item("ddr5") == 1 and inv3.count_item("keys") == 0, "сериализация инвентаря")


func _test_signal() -> void:
    var sig = SignalScript.new()
    sig.update_signal(5.0, Vector3(20, 0, 0), Vector3(0, 0, 0), "frozen", false, 1.0)
    _check(sig.detection == 0.0, "морозилка: сигнал не растёт")
    sig.update_signal(30.0, Vector3(20, 0, 0), Vector3(0, 0, 0), "carried", false, 1.0)
    _check(sig.detection > 20.0, "носимая DDR5 рядом с Сэмом растит запах")
    sig.reset_signal()
    sig.activate_shield(30.0)
    sig.update_signal(10.0, Vector3(2, 0, 0), Vector3(0, 0, 0), "carried", false, 1.0)
    _check(sig.detection == 0.0, "фольга: сигнал не растёт")
    sig.reset_signal()
    sig.set_decoy(Vector3(9, 0, 9), 15.0)
    _check(sig.get_tracked_position(Vector3.ZERO) == Vector3(9, 0, 9), "приманка перехватывает отслеживаемую позицию")
    sig.update_signal(40.0, Vector3(19, 0, 9), Vector3(0, 0, 0), "pc_case", true, 1.0)
    _check(sig.detection < 100.0, "корпус ПК + глушилка замедляют рост")


func _test_hallucination() -> void:
    var h = HallucinationScript.new()
    h.update_hallucination(60.0, {"darkness": 1.0, "in_hide": true, "sam_distance": 3.0, "jammer": false})
    _check(h.value > 50.0 and h.get_stage() >= 1, "темнота+укрытие+Сэм растит шизу")
    var before = h.value
    h.apply_calm(10.0, 20.0)
    _check(h.value < before, "чай/телевизор снижают шизу")
    _check(h.get_shader_intensity() >= 0.0 and h.get_shader_intensity() <= 1.0, "интенсивность шейдера в диапазоне")


func _test_quest_and_courier() -> void:
    var q = QuestScript.new()
    q.reset_quest()
    _check(q.get_objective_text().contains("Спрячь DDR5"), "стартовая цель про укрытие DDR5")
    q.set_stage(QuestScript.STAGE_COLLECT_CASH)
    q.cash_seen = 1
    _check(q.get_objective_text().contains("1/3"), "цель со счётчиком наличных")
    var courier = CourierScript.new()
    var arrived_box: Array = [false]
    courier.courier_arrived.connect(func(_point: String) -> void: arrived_box[0] = true)
    courier.start_courier()
    for i in 37:
        courier.update_courier(5.0)
    _check(bool(arrived_box[0]) and courier.arrived, "курьер прибывает через 3 минуты")
    courier.choose_drop("roof")
    _check(courier.drop_point == "roof", "выбор точки сброса")


func _test_navigation() -> void:
    var nav = NavScript.new()
    nav.register_point(1, Vector3(0, 0, 0))
    nav.register_point(2, Vector3(5, 0, 0))
    nav.register_point(3, Vector3(10, 0, 0))
    nav.connect_points(1, 2)
    nav.connect_points(2, 3)
    var path = nav.find_path(Vector3(0, 0, 0), Vector3(10, 0, 0))
    _check(path.size() >= 2 and path[path.size() - 1] == Vector3(10, 0, 0), "Дейкстра находит маршрут")
    _check(nav.nearest_point(Vector3(4.8, 0, 0)) == 2, "ближайший узел навигации")


func _test_audio() -> void:
    for stream_name in ["step_wood", "door_creak", "meow", "explosion", "music_calm", "pc_boot"]:
        var stream = AudioScript.named_stream(stream_name)
        _check(stream != null and stream.data.size() > 0, "процедурный звук %s" % stream_name)


func _test_save() -> void:
    var saver = SaveScript.new()
    saver.save_path = "user://test_altman_save.json"
    saver.profile_path = "user://test_altman_profile.json"
    var data = {
        "player_pos": [1.0, 2.0, 3.0],
        "inventory": [{"item_id": "ddr5", "count": 1, "state": ""}],
        "quest_stage": 2,
    }
    _check(saver.save_game(data), "сейв записывается")
    var loaded = saver.load_game()
    _check(int(loaded.get("quest_stage", -1)) == 2, "сейв загружается обратно")
    saver.unlock_ending("token")
    _check(saver.is_ending_unlocked("token"), "профиль помнит разблокировку концовки шизы")
    var bad = FileAccess.open("user://test_altman_save.json", FileAccess.WRITE)
    bad.store_string("{это не json")
    bad.close()
    _check(saver.load_game().is_empty() and saver.last_error != "", "повреждённый сейв отклоняется с ошибкой")
    saver.delete_save()


func _test_settings_inputs() -> void:
    var settings = SettingsScript.new()
    for action in ["move_forward", "interact", "phone", "drop_item", "slot_3", "use_item", "pause_game"]:
        _check(InputMap.has_action(action), "Input Map: %s" % action)
    _check(float(settings.get("fov")) >= 65.0, "FOV по умолчанию в диапазоне 65–110")


func _test_scene_resources() -> void:
    var paths = [
        "res://scenes/main/main_menu.tscn", "res://scenes/main/game.tscn",
        "res://scenes/player/player.tscn", "res://scenes/enemies/sam.tscn",
        "res://scenes/enemies/engineer.tscn", "res://scenes/enemies/drone.tscn",
        "res://scenes/npc/babushka.tscn", "res://scenes/npc/cat.tscn",
        "res://scenes/npc/courier.tscn", "res://scenes/ui/ending_screen.tscn",
        "res://shaders/hallucination.gdshader", "res://resources/items/ddr5.tres",
        "res://resources/recipes/recipe_fake_ddr5.tres", "res://materials/concrete_panel.tres",
    ]
    for path in paths:
        _check(ResourceLoader.exists(path), "ресурс существует: %s" % path)
