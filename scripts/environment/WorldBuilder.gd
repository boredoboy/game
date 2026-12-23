class_name WorldBuilder
extends Node3D
## Процедурная локация «DDR5: Сэм уже близко»: квартира игрока (2 этаж), трёхэтажный подъезд
## с рамповыми лестницами и лифтом, двор, гаражи, крыша и граф навигации для ИИ.
## Вся геометрия собирается из MeshInstance3D + один общий StaticBody мира.

signal world_built

const ApartmentCatalog = preload("res://scripts/environment/ApartmentCatalog.gd")
const FLOOR_H: float = 3.2
const BLD_X1: float = -20.0
const BLD_X2: float = 20.0
const BLD_Z1: float = -20.0 # север
const BLD_Z2: float = -8.0 # юг (фасад во двор)

var markers: Dictionary = {}
var doors: Dictionary = {}
var screen_nodes: Dictionary = {}
var router_led_materials: Array = []
var nav: NavigationWaypoints
var lift_cabin: Node3D
var van_garage: Node3D
var van_roof_marker: Vector3 = Vector3(4, 9.65, -17)

var _visual_root: Node3D
var _body: StaticBody3D
var _mats: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _apartment_profile_cursor: int = 0
var _built: bool = false


func _ready() -> void:
    _build_all_once()


## Явная сборка мира (GameManager вызывает сразу после add_child, не дожидаясь _ready).
func _build_all_once() -> void:
    if _built:
        return
    _built = true
    _rng.seed = 42
    _make_materials()
    _visual_root = Node3D.new()
    _visual_root.name = "WorldVisual"
    add_child(_visual_root)
    _body = StaticBody3D.new()
    _body.name = "WorldBody"
    _body.collision_layer = 1
    _body.collision_mask = 0
    _body.set_meta("surface", "concrete")
    add_child(_body)

    nav = NavigationWaypoints.new()
    nav.name = "NavigationWaypoints"
    add_child(nav)
    nav.add_to_group("navigation")

    _build_sky_and_lights()
    _build_ground_and_yard()
    _build_extended_district()
    _build_main_building()
    _build_stairs_and_lift()
    _build_apartment()
    _build_ground_floor_rooms()
    _build_roof()
    _build_background_panel_houses()
    _build_navigation_graph()
    _set_default_markers()
    world_built.emit()


# ---------------------------------------------------------------- материалы
func _make_materials() -> void:
    _mats["panel_ext"] = _tex_mat(ProceduralTextures.concrete(3), Color(0.52, 0.58, 0.66), 0.95)
    _mats["panel_band"] = _tex_mat(ProceduralTextures.concrete(4), Color(0.4, 0.46, 0.54), 0.95)
    _mats["plaster_in"] = _tex_mat(ProceduralTextures.plaster(5), Color(0.72, 0.68, 0.6), 0.95)
    _mats["wallpaper_main"] = _tex_mat(ProceduralTextures.wallpaper(Color(0.45, 0.52, 0.42), Color(0.58, 0.6, 0.5)), Color(1, 1, 1), 0.95)
    _mats["wallpaper_kitchen"] = _tex_mat(ProceduralTextures.wallpaper(Color(0.62, 0.58, 0.42), Color(0.7, 0.68, 0.58)), Color(1, 1, 1), 0.95)
    _mats["tile_bath"] = _tex_mat(ProceduralTextures.linoleum(), Color(0.62, 0.72, 0.72), 0.55)
    _mats["linoleum"] = _tex_mat(ProceduralTextures.linoleum(), Color(0.95, 0.9, 0.85), 0.7)
    _mats["wood_floor"] = _tex_mat(ProceduralTextures.wood_planks(), Color(0.95, 0.9, 0.85), 0.75)
    _mats["concrete_stair"] = _tex_mat(ProceduralTextures.concrete(6), Color(0.55, 0.55, 0.57), 0.95)
    _mats["asphalt"] = _tex_mat(ProceduralTextures.asphalt(7), Color(0.9, 0.9, 0.95), 0.98)
    _mats["wet_ground"] = _tex_mat(ProceduralTextures.wet_ground(9), Color(0.85, 0.84, 0.8), 0.9)
    _mats["grass"] = _mat(Color(0.13, 0.22, 0.11), 1.0)
    _mats["leaf_dark"] = _mat(Color(0.1, 0.18, 0.1), 1.0)
    _mats["trunk"] = _mat(Color(0.23, 0.17, 0.12), 0.95)
    _mats["wood_dark"] = _mat(Color(0.32, 0.22, 0.14), 0.8)
    _mats["wood_light"] = _mat(Color(0.52, 0.38, 0.24), 0.8)
    _mats["metal_rusty"] = _mat(Color(0.42, 0.3, 0.22), 0.85, 0.35)
    _mats["metal_grey"] = _mat(Color(0.5, 0.52, 0.55), 0.55, 0.6)
    _mats["plastic_white"] = _mat(Color(0.78, 0.78, 0.75), 0.6)
    _mats["plastic_dark"] = _mat(Color(0.14, 0.14, 0.16), 0.55)
    _mats["sofa_fabric"] = _mat(Color(0.32, 0.24, 0.2), 0.95)
    _mats["curtain"] = _mat(Color(0.5, 0.42, 0.32), 0.95)
    _mats["roof_dark"] = _mat(Color(0.16, 0.16, 0.18), 0.95)
    _mats["window_lit_warm"] = CharacterFactory.emissive_mat(Color(1.0, 0.72, 0.38), 1.5)
    _mats["window_lit_cool"] = CharacterFactory.emissive_mat(Color(0.75, 0.85, 1.0), 1.1)
    _mats["window_dark"] = _mat(Color(0.08, 0.1, 0.14), 0.35, 0.3)
    var ext_path := "res://materials/concrete_panel.tres"
    if ResourceLoader.exists(ext_path):
        var ext_mat := load(ext_path) as Material
        if ext_mat != null:
            _mats["panel_ext"] = ext_mat


func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m


func _tex_mat(tex: Texture2D, tint: Color, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.albedo_texture = tex
    m.roughness = roughness
    m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    m.uv1_scale = Vector3(2.2, 2.2, 2.2)
    return m


# ---------------------------------------------------------------- примитивы
func _box(size: Vector3, pos: Vector3, material: Material, collision: bool = true, rotation_deg: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
    # Защита от вырожденных сегментов стен (отрицательные размеры недопустимы для BoxShape3D).
    size = Vector3(maxf(size.x, 0.02), maxf(size.y, 0.02), maxf(size.z, 0.02))
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    bm.material = material
    mi.mesh = bm
    mi.position = pos
    mi.rotation_degrees = rotation_deg
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _visual_root.add_child(mi)
    if collision:
        _collider_box(size, pos, rotation_deg)
    return mi


func _collider_box(size: Vector3, pos: Vector3, rotation_deg: Vector3 = Vector3.ZERO) -> void:
    var shape := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = size
    shape.shape = bs
    shape.position = pos
    shape.rotation_degrees = rotation_deg
    _body.add_child(shape)


func _cylinder(radius: float, height: float, pos: Vector3, material: Material, collision: bool = true, radius_top: float = -1.0) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = radius if radius_top < 0.0 else radius_top
    cm.bottom_radius = radius
    cm.height = height
    cm.radial_segments = 16
    cm.material = material
    mi.mesh = cm
    mi.position = pos
    _visual_root.add_child(mi)
    if collision:
        _collider_box(Vector3(radius * 2.0, height, radius * 2.0), pos)
    return mi


func _sphere(radius: float, pos: Vector3, material: Material, scale_vec: Vector3 = Vector3.ONE, collision: bool = false) -> MeshInstance3D:
    var mi := CharacterFactory.add_sphere(_visual_root, "Sphere", radius, pos, material, scale_vec)
    if collision:
        var shape := CollisionShape3D.new()
        var ss := SphereShape3D.new()
        ss.radius = radius * maxf(scale_vec.x, scale_vec.z)
        shape.shape = ss
        shape.position = pos
        _body.add_child(shape)
    return mi


func _interact(parent: Node, pos: Vector3, size: Vector3, interaction_id: String, title: String, hint: String) -> InteractableObject:
    var area := InteractableObject.new()
    area.position = pos
    area.interaction_id = interaction_id
    area.prompt_title = title
    area.prompt_hint = hint
    var shape := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = size
    shape.shape = bs
    area.add_child(shape)
    parent.add_child(area)
    return area


func _omni(pos: Vector3, color: Color, energy: float, range_m: float, flicker: bool, parent: Node = null) -> OmniLight3D:
    var light: OmniLight3D
    if flicker:
        light = LampFlicker.new()
    else:
        light = OmniLight3D.new()
    light.position = pos
    light.light_color = color
    light.light_energy = energy
    light.omni_range = range_m
    light.omni_attenuation = 1.15
    light.shadow_enabled = false
    light.set_meta("base_energy", energy)
    light.add_to_group("all_lights")
    (parent if parent != null else _visual_root).add_child(light)
    return light


func _door(door_id: String, hinge_pos: Vector3, yaw_deg: float, width: float, color: Color, is_locked: bool = false) -> Door:
    var door := Door.new()
    door.position = hinge_pos
    door.rotation.y = deg_to_rad(yaw_deg)
    add_child(door)
    door.setup(door_id, width, 2.15, color, true, is_locked)
    doors[door_id] = door
    door.add_to_group("doors")
    return door


# ---------------------------------------------------------------- небо и свет
func _build_sky_and_lights() -> void:
    var we := WorldEnvironment.new()
    we.name = "WorldEnvironment"
    var env := Environment.new()
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.1, 0.15, 0.24)
    sky_mat.sky_horizon_color = Color(0.36, 0.38, 0.42)
    sky_mat.sky_curve = 0.12
    sky_mat.ground_bottom_color = Color(0.05, 0.06, 0.07)
    sky_mat.ground_horizon_color = Color(0.24, 0.26, 0.3)
    sky_mat.sun_angle_max = 18.0
    sky_mat.sun_curve = 0.06
    sky.sky_material = sky_mat
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.4, 0.43, 0.5)
    env.ambient_light_energy = 0.72
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.fog_enabled = true
    env.fog_light_color = Color(0.34, 0.39, 0.47)
    env.fog_light_energy = 0.62
    env.fog_sun_scatter = 0.1
    env.fog_density = 0.007
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.adjustment_enabled = true
    env.adjustment_saturation = 0.92
    env.adjustment_contrast = 1.04
    env.adjustment_brightness = 1.0
    we.environment = env
    add_child(we)

    var sun := DirectionalLight3D.new()
    sun.name = "DuskLight"
    sun.rotation_degrees = Vector3(-38, -52, 0)
    sun.light_color = Color(0.55, 0.65, 0.82)
    sun.light_energy = 0.5
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 120.0
    add_child(sun)
    markers["sun"] = sun


# ---------------------------------------------------------------- двор
func _build_ground_and_yard() -> void:
    _box(Vector3(130, 1, 130), Vector3(2, -0.5, 8), _mats["wet_ground"])
    _box(Vector3(120, 0.08, 14), Vector3(2, 0.04, 33), _mats["asphalt"], false) # дорога поверх (коллизия у земли)
    _box(Vector3(120, 0.12, 3.4), Vector3(2, 0.06, 27.5), _mats["concrete_stair"], true)
    # Тротуар и дорожка от подъезда.
    _box(Vector3(4.5, 0.1, 22), Vector3(17.5, 0.05, 6), _mats["concrete_stair"], true)
    _box(Vector3(34, 0.1, 4), Vector3(-2, 0.05, -4.2), _mats["concrete_stair"], true)
    # Газоны.
    var grass_zones := [
        [Vector3(22, 0.09, 30), Vector3(-14, 0.05, 12)],
        [Vector3(22, 0.09, 18), Vector3(30, 0.05, 16)],
        [Vector3(16, 0.09, 18), Vector3(-22, 0.05, 18)],
    ]
    for zone in grass_zones:
        _box(zone[0], zone[1], _mats["grass"], true)
    # Разметка дороги.
    for i in 12:
        _box(Vector3(3.2, 0.02, 0.22), Vector3(-30 + float(i) * 6.0, 0.1, 33), _mats["plastic_white"], false, Vector3.ZERO, false)
    _build_yard_furniture()
    _build_hedge_perimeter()


func _build_yard_furniture() -> void:
    # Детская площадка (запад).
    var play_x := -19.0
    var play_z := 9.0
    _box(Vector3(6, 0.14, 5), Vector3(play_x, 0.07, play_z), _mats["wet_ground"], true)
    # Горка.
    _ramp_generic(Vector3(play_x - 1.5, 0.1, play_z - 1.8), Vector3(play_x - 1.5, 1.5, play_z + 0.4), 1.1, _mats["metal_rusty"])
    _box(Vector3(1.2, 1.5, 0.9), Vector3(play_x - 1.5, 0.75, play_z - 2.1), _mats["wood_dark"])
    _box(Vector3(1.3, 0.08, 1.0), Vector3(play_x - 1.5, 1.56, play_z - 2.1), _mats["wood_dark"])
    # Качели.
    var swing_pos := Vector3(play_x + 2.2, 0, play_z)
    for sx in [-1.7, 1.7]:
        _box(Vector3(0.12, 2.6, 0.12), swing_pos + Vector3(sx, 1.3, -0.5), _mats["metal_grey"])
        _box(Vector3(0.12, 2.6, 0.12), swing_pos + Vector3(sx, 1.3, 0.5), _mats["metal_grey"], true, Vector3(18, 0, 0))
    _box(Vector3(3.8, 0.1, 0.1), swing_pos + Vector3(0, 2.62, 0), _mats["metal_grey"])
    for sx in [-0.9, 0.9]:
        _box(Vector3(0.05, 1.2, 0.05), swing_pos + Vector3(sx, 2.0, 0), _mats["plastic_dark"], false)
        _box(Vector3(0.55, 0.06, 0.25), swing_pos + Vector3(sx, 1.38, 0), _mats["wood_light"], false)
    # Песочница и карусель.
    _box(Vector3(2.4, 0.3, 2.4), Vector3(play_x + 0.5, 0.15, play_z + 3.2), _mats["wood_light"])
    _box(Vector3(2.0, 0.1, 2.0), Vector3(play_x + 0.5, 0.28, play_z + 3.2), _mat(Color(0.72, 0.62, 0.42), 1.0), false)
    _cylinder(1.1, 0.12, Vector3(play_x - 3.4, 0.35, play_z + 2.6), _mat(Color(0.5, 0.2, 0.18), 0.7))
    _cylinder(0.08, 0.5, Vector3(play_x - 3.4, 0.2, play_z + 2.6), _mats["metal_grey"])
    _omni(Vector3(play_x, 3.4, play_z), Color(1.0, 0.78, 0.45), 0.9, 13.0, true)

    # Скамейка бабушек у подъезда.
    var bench_pos := Vector3(12.0, 0, -3.4)
    _box(Vector3(2.6, 0.1, 0.55), bench_pos + Vector3(0, 0.48, 0), _mats["wood_dark"])
    _box(Vector3(2.6, 0.5, 0.08), bench_pos + Vector3(0, 0.82, 0.32), _mats["wood_dark"])
    for bx in [-1.05, 1.05]:
        _box(Vector3(0.12, 0.48, 0.5), bench_pos + Vector3(bx, 0.24, 0), _mats["metal_grey"])
    _box(Vector3(0.7, 0.45, 0.45), bench_pos + Vector3(2.2, 0.22, 0.4), _mats["plastic_dark"]) # сумка-тележка
    markers["bench_pos"] = bench_pos + Vector3(0, 0, -0.15)

    # Мусорные контейнеры (запад у дома).
    for i in 3:
        var dump_pos := Vector3(-16.5 + float(i) * 1.5, 0, -5.2)
        _box(Vector3(1.3, 1.15, 0.95), dump_pos + Vector3(0, 0.58, 0), _mat(Color(0.16, 0.3, 0.2), 0.8, 0.3))
        _box(Vector3(1.36, 0.08, 1.0), dump_pos + Vector3(0, 1.2, 0), _mats["metal_rusty"], true, Vector3(-8, 0, 0) if i == 1 else Vector3.ZERO)
        _box(Vector3(0.7, 0.25, 0.5), dump_pos + Vector3(0.8, 0.12, 0.7), _mat(Color(0.55, 0.5, 0.4), 1.0), false)
    markers["dumpster_pos"] = Vector3(-15, 0, -5.2)

    # Гаражи (восток), переулок за ними — точка сброса курьера.
    for i in 5:
        var gx := 27.0
        var gz := -3.5 + float(i) * 3.4
        _box(Vector3(5.5, 2.7, 3.1), Vector3(gx + 2.75, 1.35, gz), _mats["panel_band"])
        _box(Vector3(5.8, 0.14, 3.4), Vector3(gx + 2.75, 2.78, gz), _mats["roof_dark"], false)
        _box(Vector3(0.08, 1.9, 2.2), Vector3(gx - 0.02, 0.98, gz), _mats["metal_grey"])
        for rib in 5:
            _box(Vector3(0.05, 1.9, 0.08), Vector3(gx - 0.08, 0.98, gz - 0.9 + float(rib) * 0.45), _mats["metal_rusty"], false)
    markers["drop_garage_pos"] = Vector3(37.5, 0, 9.5)
    markers["courier_garage_pos"] = Vector3(36.2, 0, 8.2)
    _box(Vector3(3.2, 0.5, 2.2), Vector3(37.5, 0.25, 12.5), _mats["wood_dark"]) # ящики за гаражами
    _box(Vector3(2.4, 0.4, 1.8), Vector3(38.4, 0.7, 12.2), _mats["wood_light"], true, Vector3(0, 18, 0))

    # Парковка: Жигули и «Фольксвагены жизни».
    _park_car(Vector3(-8, 0, 21.5), 4.0, Color(0.45, 0.18, 0.16), true)
    _park_car(Vector3(-2, 0, 21.5), -3.0, Color(0.2, 0.3, 0.45), false)
    _park_car(Vector3(6, 0, 21.5), 2.0, Color(0.55, 0.5, 0.42), true)
    _park_car(Vector3(24, 0, 21.0), 178.0, Color(0.3, 0.38, 0.3), false)
    _park_car(Vector3(-24, 0, 20.5), 91.0, Color(0.18, 0.22, 0.3), false)
    # Чёрный электрокар OpenAI у подъезда.
    var openai_car := CharacterFactory.build_car(Color(0.05, 0.05, 0.07), true, false)
    openai_car.position = Vector3(8.5, 0.02, 1.5)
    openai_car.rotation_degrees = Vector3(0, 14, 0)
    _visual_root.add_child(openai_car)
    _collider_box(Vector3(1.9, 1.5, 4.8), Vector3(8.5, 0.75, 1.5), Vector3(0, 14, 0))
    markers["openai_car_pos"] = Vector3(8.5, 0, 1.5)
    # Курьерский фургон за гаражами (появляется с курьером).
    van_garage = CharacterFactory.build_car(Color(0.85, 0.5, 0.15), false, false)
    van_garage.name = "CourierVan"
    van_garage.position = Vector3(35.2, 0.02, 13.5)
    van_garage.rotation_degrees = Vector3(0, -70, 0)
    van_garage.visible = false
    _visual_root.add_child(van_garage)
    _collider_box(Vector3(1.9, 1.6, 4.4), Vector3(35.2, 0.8, 13.5), Vector3(0, -70, 0))

    # Деревья и кусты.
    var tree_spots := [Vector3(-26, 0, -2), Vector3(-8, 0, 14), Vector3(14, 0, 16), Vector3(24, 0, -4), Vector3(-30, 0, 16), Vector3(2, 0, -5), Vector3(32, 0, 18), Vector3(-14, 0, 24)]
    for tp in tree_spots:
        _cylinder(0.16, 2.6, tp + Vector3(0, 1.3, 0), _mats["trunk"])
        _sphere(1.5, tp + Vector3(0, 3.4, 0), _mats["leaf_dark"], Vector3(1.15, 0.9, 1.15), true)
        _sphere(1.0, tp + Vector3(0.8, 2.7, 0.3), _mats["leaf_dark"], Vector3.ONE)
    var bush_spots := [Vector3(-12, 0, -6.8), Vector3(-4, 0, -6.8), Vector3(4, 0, -6.8), Vector3(20, 0, -6.8), Vector3(-22, 0, 6), Vector3(22, 0, 14), Vector3(30, 0, -9)]
    for bp in bush_spots:
        _sphere(0.65, bp + Vector3(0, 0.45, 0), _mats["leaf_dark"], Vector3(1.5, 0.75, 1.0), true)

    # Уличные фонари.
    var lamp_spots := [Vector3(-14, 0, 4), Vector3(4, 0, 12), Vector3(20, 0, -2), Vector3(-24, 0, 20), Vector3(30, 0, 12)]
    for lp in lamp_spots:
        _cylinder(0.07, 4.2, lp + Vector3(0, 2.1, 0), _mats["metal_grey"])
        _box(Vector3(0.5, 0.08, 0.08), lp + Vector3(0.25, 4.18, 0), _mats["metal_grey"], false)
        _sphere(0.13, lp + Vector3(0.48, 4.05, 0), CharacterFactory.emissive_mat(Color(1.0, 0.8, 0.5), 2.2))
        _omni(lp + Vector3(0.48, 4.0, 0), Color(1.0, 0.78, 0.48), 1.1, 15.0, true)
    markers["lamp_spots"] = lamp_spots


func _park_car(pos: Vector3, yaw_deg: float, color: Color, zhiguli: bool) -> void:
    var car := CharacterFactory.build_car(color, false, zhiguli)
    car.position = pos + Vector3(0, 0.02, 0)
    car.rotation_degrees = Vector3(0, yaw_deg, 0)
    _visual_root.add_child(car)
    _collider_box(Vector3(1.85, 1.45, 4.1), pos + Vector3(0, 0.72, 0), Vector3(0, yaw_deg, 0))


# ---------------------------------------------------------------- новый городской квартал
func _build_extended_district() -> void:
    # Улица физически соединена с двором через восточный проём в живой изгороди.
    _box(Vector3(25, 0.08, 5.2), Vector3(55.0, 0.04, 7.5), _mats["asphalt"], false)
    _box(Vector3(25, 0.12, 1.8), Vector3(55.0, 0.06, 3.95), _mats["concrete_stair"], true)
    _box(Vector3(25, 0.12, 1.8), Vector3(55.0, 0.06, 11.05), _mats["concrete_stair"], true)
    for i in range(8):
        _box(Vector3(1.2, 0.025, 0.12), Vector3(44.5 + float(i) * 3.0, 0.10, 7.5), _mats["plastic_white"], false, Vector3.ZERO, false)

    # Трёхквартирный дом: разные подъездные двери ведут в отдельные меблированные планировки.
    var apt_centers := [52.0, 58.0, 64.0]
    _box(Vector3(18.0, 0.45, 9.0), Vector3(58.0, 0.23, -5.0), _mats["panel_band"])
    _box(Vector3(18.0, 5.8, 0.22), Vector3(58.0, 3.35, -0.45), _mats["panel_ext"], true)
    _box(Vector3(0.22, 5.8, 8.8), Vector3(49.0, 3.35, -5.0), _mats["panel_ext"], true)
    _box(Vector3(0.22, 5.8, 8.8), Vector3(67.0, 3.35, -5.0), _mats["panel_ext"], true)
    _box(Vector3(18.0, 0.24, 9.0), Vector3(58.0, 6.12, -5.0), _mats["roof_dark"], false)
    for i in range(3):
        var ax: float = apt_centers[i]
        var frame := _mat(Color(0.68, 0.56, 0.38) if i == 0 else (Color(0.37, 0.48, 0.56) if i == 1 else Color(0.55, 0.42, 0.38)), 0.72)
        _box(Vector3(1.35, 2.25, 0.08), Vector3(ax, 1.12, -0.29), frame, false)
        _box(Vector3(0.08, 1.75, 0.04), Vector3(ax + 0.45, 1.0, -0.22), _mats["metal_grey"], false)
        for floor_y in [3.15, 4.65]:
            _box(Vector3(2.0, 1.1, 0.07), Vector3(ax, floor_y, -0.28), _mats["window_lit_warm"] if (i + int(floor_y)) % 2 == 0 else _mats["window_dark"], false)
            _box(Vector3(2.18, 0.07, 0.14), Vector3(ax, floor_y - 0.6, -0.18), _mats["metal_grey"], false)
        var entry_id := "district_enter_flat_%d" % (i + 1)
        _interact(_visual_root, Vector3(ax, 1.0, 0.55), Vector3(1.55, 2.2, 1.4), entry_id, "Подъезд №%d — войти" % (i + 1), "E — зайти в квартиру")
        var room_center := Vector3(79.0 + float(i) * 13.0, 0.0, -7.0)
        markers["district_flat_%d_inside" % (i + 1)] = room_center + Vector3(0, 0.1, 2.1)
        markers["district_flat_%d_outside" % (i + 1)] = Vector3(ax, 0.1, 1.4)
        _build_district_flat(room_center, i, "flat_%d" % (i + 1))

    # Магазин у перекрёстка: вывеска, витрина, вход и интерьер с рядами товара.
    _box(Vector3(13.0, 0.4, 8.0), Vector3(58.0, 0.2, 15.2), _mats["panel_band"])
    _box(Vector3(13.0, 4.6, 0.22), Vector3(58.0, 2.7, 11.25), _mats["panel_ext"], true)
    _box(Vector3(0.22, 4.6, 8.0), Vector3(51.5, 2.7, 15.2), _mats["panel_ext"], true)
    _box(Vector3(0.22, 4.6, 8.0), Vector3(64.5, 2.7, 15.2), _mats["panel_ext"], true)
    _box(Vector3(10.0, 0.95, 0.12), Vector3(58.0, 4.65, 11.1), _mat(Color(0.82, 0.12, 0.13), 0.7), false)
    var shop_sign := Label3D.new()
    shop_sign.text = "ПЯТЁРОЧКА"
    shop_sign.font_size = 58
    shop_sign.pixel_size = 0.012
    shop_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    shop_sign.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    shop_sign.modulate = Color(1.0, 0.96, 0.9)
    shop_sign.outline_size = 5
    shop_sign.outline_modulate = Color(0.22, 0.04, 0.04)
    shop_sign.position = Vector3(58.0, 4.65, 11.015)
    _visual_root.add_child(shop_sign)
    for k in range(5):
        _box(Vector3(0.12, 0.7, 0.03), Vector3(54.0 + float(k) * 2.0, 4.65, 11.02), _mats["plastic_white"], false)
    _box(Vector3(4.0, 1.3, 0.05), Vector3(53.5, 2.25, 11.05), _mats["window_lit_warm"], false)
    _box(Vector3(4.0, 1.3, 0.05), Vector3(62.5, 2.25, 11.05), _mats["window_lit_warm"], false)
    _interact(_visual_root, Vector3(58.0, 1.0, 10.55), Vector3(1.8, 2.2, 1.4), "district_enter_shop", "Магазин «Пятёрочка у дома»", "E — зайти в магазин")
    markers["district_shop_inside"] = Vector3(78.0, 0.1, 8.0)
    markers["district_shop_outside"] = Vector3(58.0, 0.1, 9.3)
    markers["district_shop_outside_yaw"] = 0.0
    _build_district_shop(Vector3(78.0, 0.0, 8.0))

    # Гаражный кооператив и доступная машина с интерактивным укрытием в салоне.
    _box(Vector3(13.0, 0.35, 8.0), Vector3(58.0, 0.18, 27.0), _mats["panel_band"])
    _box(Vector3(13.0, 3.7, 0.22), Vector3(58.0, 2.25, 23.0), _mats["panel_ext"], true)
    _box(Vector3(0.22, 3.7, 8.0), Vector3(51.5, 2.25, 27.0), _mats["panel_ext"], true)
    _box(Vector3(0.22, 3.7, 8.0), Vector3(64.5, 2.25, 27.0), _mats["panel_ext"], true)
    for bay in range(2):
        var bx := 55.0 + float(bay) * 6.0
        _box(Vector3(4.8, 2.65, 0.1), Vector3(bx, 1.35, 22.82), _mats["metal_rusty"], false)
        for rib in range(8):
            _box(Vector3(4.55, 0.045, 0.025), Vector3(bx, 0.22 + float(rib) * 0.32, 22.73), _mats["metal_grey"], false)
    _interact(_visual_root, Vector3(58.0, 1.0, 22.35), Vector3(1.8, 2.2, 1.3), "district_enter_garage", "Гаражный кооператив", "E — зайти в гараж")
    markers["district_garage_inside"] = Vector3(78.0, 0.1, 27.0)
    markers["district_garage_outside"] = Vector3(58.0, 0.1, 21.3)
    markers["district_garage_outside_yaw"] = 0.0
    _build_district_garage(Vector3(78.0, 0.0, 27.0))

    # Новая жилая улица: два дома, 12 отдельных дверей и 12 полностью меблированных квартир.
    _build_apartment_courtyard_block(Vector3(84.0, 0.0, -22.0), 1)
    _build_apartment_courtyard_block(Vector3(112.0, 0.0, -22.0), 2)
    _box(Vector3(54.0, 0.08, 5.0), Vector3(94.0, 0.04, -10.0), _mats["asphalt"], false)
    for i in range(5):
        _box(Vector3(0.12, 0.02, 0.8), Vector3(70.0 + float(i) * 11.0, 0.1, -10.0), _mats["plastic_white"], false, Vector3.ZERO, false)

    # Уличные мелочи и ориентиры.
    for i in range(4):
        var lx := 45.0 + float(i) * 8.0
        _cylinder(0.06, 4.2, Vector3(lx, 2.1, 5.0), _mats["metal_grey"], false)
        _box(Vector3(0.5, 0.08, 0.08), Vector3(lx + 0.2, 4.12, 5.0), _mats["metal_grey"], false)
        _sphere(0.12, Vector3(lx + 0.45, 4.0, 5.0), CharacterFactory.emissive_mat(Color(1.0, 0.75, 0.42), 1.8))
        _omni(Vector3(lx + 0.45, 3.9, 5.0), Color(1.0, 0.68, 0.38), 0.75, 11.0, true)


func _build_apartment_courtyard_block(center: Vector3, block_index: int) -> void:
    # Небольшой кирпичный дом с двумя подъездными фасадами; каждая дверь имеет свой интерьер.
    var width := 22.0
    var depth := 11.0
    var wall_color := Color(0.62, 0.48, 0.36) if block_index == 1 else Color(0.47, 0.55, 0.58)
    var wall_mat := _mat(wall_color, 0.94)
    var floor_mat: Material = _mats["panel_band"]
    _box(Vector3(width, 0.38, depth), center + Vector3(0, 0.19, 0), floor_mat)
    _box(Vector3(width, 4.8, 0.25), center + Vector3(0, 2.6, -depth * 0.5), wall_mat)
    _box(Vector3(width, 4.8, 0.25), center + Vector3(0, 2.6, depth * 0.5), wall_mat)
    _box(Vector3(0.25, 4.8, depth), center + Vector3(-width * 0.5, 2.6, 0), wall_mat)
    _box(Vector3(0.25, 4.8, depth), center + Vector3(width * 0.5, 2.6, 0), wall_mat)
    _box(Vector3(width + 0.5, 0.28, depth + 0.5), center + Vector3(0, 5.05, 0), _mats["roof_dark"], false)
    for side in range(2):
        var face_z := center.z + (-depth * 0.5 - 0.14 if side == 0 else depth * 0.5 + 0.14)
        var facing := -1.0 if side == 0 else 1.0
        for door_index in range(3):
            var unit_index := (block_index - 1) * 6 + side * 3 + door_index + 1
            var dx := center.x + float(door_index - 1) * 6.7
            var door_color: Color = [Color(0.43, 0.27, 0.18), Color(0.27, 0.34, 0.38), Color(0.48, 0.38, 0.25)][(unit_index - 1) % 3]
            _box(Vector3(1.35, 2.25, 0.08), Vector3(dx, 1.13, face_z), _mat(door_color, 0.78), false)
            _box(Vector3(0.13, 0.13, 0.04), Vector3(dx + 0.45, 1.08, face_z + facing * 0.06), _mats["metal_grey"], false)
            _box(Vector3(1.65, 1.15, 0.06), Vector3(dx, 3.15, face_z), _mats["window_lit_warm"] if unit_index % 2 == 0 else _mats["window_dark"], false)
            var suffix := "courtyard_%02d" % unit_index
            var door_pos := Vector3(dx, 1.0, face_z + facing * 0.4)
            _interact(_visual_root, door_pos, Vector3(1.65, 2.2, 1.3), "district_enter_%s" % suffix, "Дом %d, квартира %d" % [block_index, door_index + 1 + side * 3], "E — войти в отдельную меблированную квартиру")
            var room_center := Vector3(220.0 + float(unit_index - 1) * 13.0, 0.0, -7.0)
            markers["district_%s_inside" % suffix] = room_center + Vector3(0, 0.1, 2.1)
            markers["district_%s_outside" % suffix] = door_pos + Vector3(0, 0, facing * 0.8)
            _build_district_flat(room_center, (unit_index + block_index) % 3, suffix)
    for window_index in range(5):
        var wx := center.x - 8.0 + float(window_index) * 4.0
        _box(Vector3(1.55, 1.35, 0.05), Vector3(wx, 3.15, center.z - depth * 0.5 - 0.16), _mats["window_lit_cool"] if window_index % 2 == 0 else _mats["window_dark"], false)
        _box(Vector3(1.55, 1.35, 0.05), Vector3(wx, 3.15, center.z + depth * 0.5 + 0.16), _mats["window_lit_warm"] if window_index % 2 == 1 else _mats["window_dark"], false)
    _omni(center + Vector3(0, 3.8, 0), Color(1.0, 0.76, 0.54), 1.3, 14.0, true)


func _district_room_shell(center: Vector3, floor_material: Material, wall_material: Material) -> void:
    _box(Vector3(9.0, 0.16, 8.0), center + Vector3(0, -0.08, 0), floor_material, true)
    _box(Vector3(9.0, 2.8, 0.16), center + Vector3(0, 1.4, -4.0), wall_material, true)
    _box(Vector3(0.16, 2.8, 8.0), center + Vector3(-4.5, 1.4, 0), wall_material, true)
    _box(Vector3(0.16, 2.8, 8.0), center + Vector3(4.5, 1.4, 0), wall_material, true)
    _box(Vector3(9.0, 0.16, 8.0), center + Vector3(0, 2.88, 0), wall_material, true, Vector3.ZERO, false)
    # Южная стена с центральным проходом.
    _box(Vector3(3.3, 2.8, 0.16), center + Vector3(-2.85, 1.4, 4.0), wall_material, true)
    _box(Vector3(3.3, 2.8, 0.16), center + Vector3(2.85, 1.4, 4.0), wall_material, true)
    _box(Vector3(2.4, 0.45, 0.16), center + Vector3(0, 2.58, 4.0), wall_material, true)
    _box(Vector3(1.6, 0.08, 0.5), center + Vector3(-1.9, 0.65, 2.8), _mats["metal_grey"], false)
    _box(Vector3(0.035, 1.0, 0.03), center + Vector3(0.82, 1.0, 3.48), CharacterFactory.emissive_mat(Color(0.3, 0.85, 0.45), 0.7), false)


func _decorate_courtyard_apartment(center: Vector3, profile: Dictionary, apartment_key: String) -> void:
    var resident := str(profile.get("resident", "Житель"))
    var story := str(profile.get("story", "В квартире живут соседи."))
    var nameplate := Label3D.new()
    nameplate.name = "ApartmentResidentNameplate_%s" % apartment_key
    nameplate.text = resident
    nameplate.font_size = 30
    nameplate.pixel_size = 0.006
    nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    nameplate.modulate = Color(0.92, 0.84, 0.65)
    nameplate.outline_size = 4
    nameplate.position = center + Vector3(0, 2.35, 3.88)
    _visual_root.add_child(nameplate)
    var objects: Array = profile.get("objects", [])
    for object_index in range(objects.size()):
        var item: Dictionary = objects[object_index]
        var kind := str(item.get("kind", "box"))
        var local_pos: Vector3 = item.get("pos", Vector3.ZERO)
        var p := center + local_pos
        var tint: Color = item.get("color", Color(0.42, 0.34, 0.24))
        var material := _mat(tint, 0.78)
        match kind:
            "radio":
                _box(Vector3(0.72, 0.42, 0.34), p + Vector3(0, 0.28, 0), material, false)
                _box(Vector3(0.42, 0.18, 0.025), p + Vector3(0, 0.33, 0.18), _mats["window_lit_warm"], false)
                for speaker_x in [-0.25, 0.25]:
                    _cylinder(0.09, 0.025, p + Vector3(speaker_x, 0.3, 0.2), _mats["plastic_dark"], false)
                _cylinder(0.035, 0.22, p + Vector3(0.28, 0.65, -0.08), _mats["metal_grey"], false)
            "computer":
                _box(Vector3(0.72, 0.5, 0.14), p + Vector3(0, 0.62, 0), _mats["plastic_dark"], false)
                _box(Vector3(0.58, 0.34, 0.025), p + Vector3(0, 0.65, 0.085), _mats["window_lit_cool"], false)
                _box(Vector3(0.48, 0.04, 0.2), p + Vector3(0, 0.27, 0.25), material, false)
                _box(Vector3(0.12, 0.32, 0.24), p + Vector3(-0.48, 0.18, -0.08), _mats["plastic_dark"], false)
            "bookcase":
                _box(Vector3(0.82, 1.35, 0.24), p + Vector3(0, 0.68, 0), material, false)
                for shelf_y in [0.28, 0.62, 0.96, 1.28]:
                    _box(Vector3(0.76, 0.045, 0.28), p + Vector3(0, shelf_y, 0.06), _mats["wood_light"], false)
                for book_index in range(5):
                    var book_color: Color = [Color(0.58, 0.18, 0.12), Color(0.16, 0.32, 0.44), Color(0.68, 0.52, 0.24), Color(0.26, 0.4, 0.24)][posmod(book_index + apartment_key.hash(), 4)]
                    _box(Vector3(0.09, 0.25 + float(book_index % 2) * 0.06, 0.16), p + Vector3(-0.3 + float(book_index) * 0.14, 0.45, 0.08), _mat(book_color, 0.94), false)
            "plant":
                _cylinder(0.18, 0.3, p + Vector3(0, 0.15, 0), _mats["wood_dark"], false, 0.14)
                _cylinder(0.025, 0.52, p + Vector3(0, 0.48, 0), _mats["trunk"], false)
                for leaf_index in range(5):
                    var angle := TAU * float(leaf_index) / 5.0
                    _sphere(0.15, p + Vector3(cos(angle) * 0.14, 0.58 + float(leaf_index % 2) * 0.12, sin(angle) * 0.14), material, Vector3(0.8, 1.5, 0.8))
            "clock":
                _cylinder(0.27, 0.06, p + Vector3(0, 0.35, 0), material, false)
                _cylinder(0.19, 0.018, p + Vector3(0, 0.36, 0.04), _mats["plastic_white"], false)
                _box(Vector3(0.035, 0.14, 0.02), p + Vector3(0, 0.4, 0.06), _mats["plastic_dark"], false)
                _box(Vector3(0.11, 0.025, 0.02), p + Vector3(0.04, 0.36, 0.06), _mats["plastic_dark"], false)
            "toy":
                _box(Vector3(0.52, 0.18, 0.2), p + Vector3(0, 0.14, 0), material, false)
                for wheel_x in [-0.18, 0.18]:
                    _cylinder(0.09, 0.035, p + Vector3(wheel_x, 0.06, 0.12), _mats["plastic_dark"], false)
                _sphere(0.12, p + Vector3(0.08, 0.3, 0), _mat(Color(0.85, 0.72, 0.4), 0.8))
            "tools":
                _box(Vector3(0.65, 0.24, 0.46), p + Vector3(0, 0.18, 0), material, false)
                _box(Vector3(0.48, 0.055, 0.05), p + Vector3(0, 0.34, 0.24), _mats["metal_grey"], false)
                for tool_index in range(3):
                    _cylinder(0.025, 0.38, p + Vector3(-0.18 + float(tool_index) * 0.18, 0.49, 0.12), _mats["metal_grey"], false)
            "knit":
                _box(Vector3(0.48, 0.2, 0.4), p + Vector3(0, 0.12, 0), material, false)
                for thread_index in range(4):
                    _cylinder(0.035, 0.45, p + Vector3(-0.16 + float(thread_index) * 0.1, 0.38, 0.08), _mats["curtain"], false)
            "note":
                _box(Vector3(0.62, 0.48, 0.035), p, material, false, Vector3(0, 0, -3.0), false)
                for line_index in range(4):
                    _box(Vector3(0.42 - float(line_index % 2) * 0.08, 0.018, 0.012), p + Vector3(-0.02, 0.12 - float(line_index) * 0.075, 0.025), _mats["metal_grey"], false)
            _:
                _box(Vector3(0.6, 0.45, 0.35), p + Vector3(0, 0.22, 0), material, false)
        var interaction_id := "apartment_object:%s:%02d" % [apartment_key, object_index]
        _interact(_visual_root, p + Vector3(0, 0.48, 0.15), Vector3(1.0, 1.15, 0.9), interaction_id, str(item.get("title", "Осмотреть вещь")), "E — осмотреть; жильцы: %s" % resident)
    markers["district_home_profile_%s" % apartment_key] = profile
    markers["district_home_resident_%s" % apartment_key] = resident
    markers["district_home_story_%s" % apartment_key] = story


func _build_district_flat(center: Vector3, variant: int, portal_suffix: String) -> void:
    var wall_colors := [Color(0.64, 0.57, 0.43), Color(0.43, 0.55, 0.58), Color(0.61, 0.48, 0.42)]
    var walls := _mat(wall_colors[variant], 0.95)
    var floor_mat: Material = _mats["wood_floor"] if variant != 1 else _mats["linoleum"]
    _district_room_shell(center, floor_mat, walls)
    # Гостиная: диван, столик, ТВ, ковёр, торшер и полка с книгами.
    _box(Vector3(2.9, 0.14, 1.5), center + Vector3(-2.3, 0.09, -1.0), _mat(Color(0.43, 0.24 + float(variant) * 0.07, 0.18), 0.95), false)
    _box(Vector3(2.9, 0.62, 0.32), center + Vector3(-2.3, 0.45, -1.55), _mats["sofa_fabric"], false)
    for sx in [-3.55, -1.05]:
        _box(Vector3(0.32, 0.72, 1.0), center + Vector3(sx, 0.45, -1.0), _mats["sofa_fabric"], false)
    _box(Vector3(1.35, 0.12, 0.75), center + Vector3(0.0, 0.48, -0.4), _mats["wood_light"], false)
    for sx in [-0.48, 0.48]:
        _box(Vector3(0.06, 0.45, 0.06), center + Vector3(sx, 0.23, -0.4), _mats["wood_dark"], false)
    _box(Vector3(1.5, 1.1, 0.14), center + Vector3(3.3, 1.5, -3.6), _mats["plastic_dark"], false)
    _box(Vector3(1.25, 0.76, 0.04), center + Vector3(3.3, 1.56, -3.49), _mats["window_dark"], false)
    _box(Vector3(1.8, 1.1, 0.3), center + Vector3(3.15, 0.58, -3.3), _mats["wood_dark"], false)
    for i in range(5):
        _box(Vector3(0.72, 0.08, 0.35), center + Vector3(-4.25 + float(i % 2) * 0.4, 0.35 + float(i) * 0.24, 2.8), _mats["wood_light"], false)
    # Кухонная зона с мойкой, плитой, вытяжкой, шкафами и холодильником.
    var kitchen_x := 1.9
    _box(Vector3(3.6, 0.12, 0.72), center + Vector3(kitchen_x, 0.9, 2.0), _mats["wood_light"], false)
    _box(Vector3(3.4, 0.85, 0.64), center + Vector3(kitchen_x, 0.43, 2.02), _mats["wood_dark"], false)
    for i in range(3):
        _box(Vector3(0.82, 0.7, 0.38), center + Vector3(0.75 + float(i) * 1.1, 2.0, 2.55), _mats["wood_light"], false)
    _box(Vector3(0.76, 1.85, 0.65), center + Vector3(4.0, 0.93, 1.7), _mats["plastic_white"], false)
    _box(Vector3(0.8, 0.025, 0.68), center + Vector3(2.15, 0.99, 1.95), _mats["metal_grey"], false)
    _cylinder(0.045, 0.28, center + Vector3(0.95, 1.12, 2.1), _mats["metal_grey"], false)
    # Спальная зона ширмой: кровать, тумба, лампа, шкаф, чемоданы и комнатные растения.
    _box(Vector3(2.4, 0.28, 1.5), center + Vector3(-1.9, 0.32, -2.85), _mats["wood_dark"], false)
    _box(Vector3(2.3, 0.18, 1.42), center + Vector3(-1.9, 0.54, -2.85), _mat(Color(0.37, 0.43 + float(variant) * 0.05, 0.48), 0.98), false)
    _box(Vector3(0.75, 0.22, 0.52), center + Vector3(-2.35, 0.72, -3.25), _mats["plastic_white"], false)
    _box(Vector3(0.75, 0.72, 0.65), center + Vector3(-3.8, 0.36, 1.55), _mats["wood_dark"], false)
    _box(Vector3(0.7, 0.7, 0.05), center + Vector3(0.0, 1.6, -3.88), _mat(Color(0.28, 0.32, 0.35), 0.9), false)
    _box(Vector3(0.12, 1.9, 0.08), center + Vector3(-4.2, 1.1, -1.9), _mats["curtain"], false)
    _cylinder(0.14, 0.4, center + Vector3(3.85, 0.22, -2.8), _mats["wood_dark"], false)
    _sphere(0.24, center + Vector3(3.85, 0.72, -2.8), _mats["leaf_dark"], Vector3(0.8, 1.4, 0.8))
    _omni(center + Vector3(0, 2.45, 0), Color(1.0, 0.76, 0.52) if variant != 1 else Color(0.68, 0.82, 1.0), 1.25, 10.0, true)
    _interact(_visual_root, center + Vector3(0, 1.0, 3.2), Vector3(1.8, 2.2, 1.4), "district_exit_%s" % portal_suffix, "Выйти из квартиры", "E — обратно на улицу")
    var profile_index := posmod(_apartment_profile_cursor, ApartmentCatalog.home_count())
    var home_profile := ApartmentCatalog.home(profile_index)
    _apartment_profile_cursor += 1
    _decorate_courtyard_apartment(center, home_profile, portal_suffix)


func _build_district_shop_shell(center: Vector3) -> void:
    var wall_mat: Material = _mat(Color(0.76, 0.72, 0.62), 0.94)
    _box(Vector3(14.0, 0.16, 12.0), center + Vector3(0, -0.08, 0), _mats["tile_bath"])
    _box(Vector3(14.0, 2.8, 0.16), center + Vector3(0, 1.4, -6.0), wall_mat)
    _box(Vector3(0.16, 2.8, 12.0), center + Vector3(-7.0, 1.4, 0), wall_mat)
    _box(Vector3(0.16, 2.8, 12.0), center + Vector3(7.0, 1.4, 0), wall_mat)
    _box(Vector3(5.2, 2.8, 0.16), center + Vector3(-4.4, 1.4, 6.0), wall_mat)
    _box(Vector3(5.2, 2.8, 0.16), center + Vector3(4.4, 1.4, 6.0), wall_mat)
    _box(Vector3(3.6, 0.45, 0.16), center + Vector3(0, 2.58, 6.0), wall_mat)
    _box(Vector3(14.0, 0.16, 12.0), center + Vector3(0, 2.88, 0), wall_mat, false)


func _build_district_shop(center: Vector3) -> void:
    _build_district_shop_shell(center)
    var aisle_names: Array[String] = ["БАКАЛЕЯ", "ЧАЙ И СЛАДОСТИ", "КОНСЕРВЫ", "ХОЗТОВАРЫ"]
    var package_colors: Array[Color] = [Color(0.72, 0.14, 0.1), Color(0.85, 0.69, 0.18), Color(0.16, 0.38, 0.21), Color(0.32, 0.45, 0.72), Color(0.78, 0.38, 0.13)]
    var aisle_xs: Array[float] = [-4.25, -1.42, 1.42, 4.25]
    for aisle in range(aisle_xs.size()):
        var ax: float = aisle_xs[aisle]
        _box(Vector3(0.5, 1.95, 4.65), center + Vector3(ax, 1.0, -0.35), _mats["metal_grey"], false)
        _box(Vector3(0.62, 1.95, 0.08), center + Vector3(ax, 1.0, -2.68), _mats["metal_rusty"], false)
        _box(Vector3(0.62, 1.95, 0.08), center + Vector3(ax, 1.0, 1.98), _mats["metal_rusty"], false)
        for shelf in range(4):
            var shelf_y := 0.3 + float(shelf) * 0.48
            _box(Vector3(0.68, 0.065, 4.55), center + Vector3(ax, shelf_y, -0.35), _mats["plastic_white"], false)
            for product in range(5):
                var product_color: Color = package_colors[(product + shelf + aisle) % package_colors.size()]
                var product_z := -2.0 + float(product) * 0.82
                var product_height := 0.22 + float((product + aisle) % 3) * 0.035
                _box(Vector3(0.27, product_height, 0.34), center + Vector3(ax + (-0.12 if product % 2 == 0 else 0.12), shelf_y + 0.12, product_z), _mat(product_color, 0.7), false)
                _box(Vector3(0.045, product_height * 0.65, 0.018), center + Vector3(ax + (-0.12 if product % 2 == 0 else 0.12), shelf_y + 0.12, product_z + 0.18), _mats["plastic_white"], false)
        var aisle_sign := Label3D.new()
        aisle_sign.text = aisle_names[aisle]
        aisle_sign.font_size = 24
        aisle_sign.pixel_size = 0.008
        aisle_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        aisle_sign.modulate = Color(0.92, 0.88, 0.72)
        aisle_sign.position = center + Vector3(ax, 2.25, -2.72)
        _visual_root.add_child(aisle_sign)
        _interact(_visual_root, center + Vector3(ax, 1.0, 2.42), Vector3(0.9, 2.0, 0.9), "district_shop_aisle:%d" % aisle, "Ряд «%s»" % aisle_names[aisle].to_lower(), "E — осмотреть полки")

    # Холодильная витрина и напитки: стеклянные секции, полки и яркие этикетки.
    _box(Vector3(1.05, 1.95, 4.5), center + Vector3(-5.9, 1.0, -0.25), _mats["plastic_dark"], false)
    _box(Vector3(0.035, 1.62, 4.15), center + Vector3(-5.34, 1.12, -0.25), _mat(Color(0.42, 0.7, 0.78, 0.28), 0.18), false)
    for shelf in range(3):
        var cold_y := 0.52 + float(shelf) * 0.55
        _box(Vector3(0.92, 0.045, 4.25), center + Vector3(-5.86, cold_y, -0.25), _mats["metal_grey"], false)
        for bottle in range(7):
            var bottle_color: Color = package_colors[(bottle + shelf) % package_colors.size()]
            var bottle_z := -2.0 + float(bottle) * 0.58
            _cylinder(0.095, 0.32, center + Vector3(-5.85, cold_y + 0.18, bottle_z), _mat(bottle_color, 0.35), false, 0.065)
            _cylinder(0.045, 0.07, center + Vector3(-5.85, cold_y + 0.37, bottle_z), _mats["plastic_white"], false)
    _interact(_visual_root, center + Vector3(-4.85, 1.0, 2.0), Vector3(1.0, 2.0, 1.1), "district_shop_cooler", "Холодильник с напитками", "E — открыть витрину")

    # Овощные ящики, хлебная корзина, тележка и рекламные таблички.
    for crate_index in range(3):
        var crate_x := -4.7 + float(crate_index) * 1.1
        _box(Vector3(0.9, 0.48, 0.8), center + Vector3(crate_x, 0.26, -4.65), _mats["wood_dark"], false)
        for fruit in range(5):
            var fruit_color: Color = [Color(0.78, 0.16, 0.08), Color(0.84, 0.58, 0.12), Color(0.28, 0.56, 0.16)][(fruit + crate_index) % 3]
            _sphere(0.16, center + Vector3(crate_x - 0.3 + float(fruit % 3) * 0.28, 0.55 + float(fruit / 3) * 0.16, -4.65 - float(fruit % 2) * 0.18), _mat(fruit_color, 0.45))
    _box(Vector3(1.15, 0.3, 0.85), center + Vector3(5.35, 0.18, -4.65), _mats["wood_light"], false)
    for loaf in range(4):
        _box(Vector3(0.28, 0.2, 0.42), center + Vector3(4.95 + float(loaf % 2) * 0.42, 0.42, -4.88 + float(loaf / 2) * 0.38), _mat(Color(0.62, 0.38, 0.18), 0.9), false)
    _interact(_visual_root, center + Vector3(-3.7, 0.85, -3.8), Vector3(2.2, 1.5, 1.4), "district_shop_produce", "Овощной развал", "E — проверить ценники и ящики")
    _interact(_visual_root, center + Vector3(5.2, 0.8, -3.7), Vector3(1.8, 1.4, 1.4), "district_shop_bakery", "Корзина свежего хлеба", "E — осмотреть хлеб")

    # Кассовая линия: лента, сканер, терминал, чековая бумага и корзины.
    _box(Vector3(2.8, 0.95, 0.85), center + Vector3(3.9, 0.48, 3.65), _mats["wood_dark"], false)
    _box(Vector3(2.3, 0.08, 0.68), center + Vector3(3.9, 1.0, 3.52), _mats["metal_grey"], false)
    _box(Vector3(0.52, 0.23, 0.36), center + Vector3(3.15, 1.15, 3.58), _mats["plastic_dark"], false)
    _box(Vector3(0.36, 0.27, 0.04), center + Vector3(3.15, 1.17, 3.78), _mats["window_lit_cool"], false)
    _cylinder(0.12, 0.22, center + Vector3(4.8, 1.1, 3.45), _mats["plastic_white"], false)
    _box(Vector3(0.55, 0.32, 0.55), center + Vector3(5.6, 0.18, 4.1), _mat(Color(0.72, 0.1, 0.12), 0.75), false)
    _interact(_visual_root, center + Vector3(3.9, 1.0, 4.25), Vector3(2.2, 1.7, 1.0), "district_shop_register", "Касса «Пятёрочки»", "E — поговорить с кассиром")
    _interact(_visual_root, center + Vector3(5.6, 0.7, 3.8), Vector3(1.0, 1.2, 1.0), "district_shop_basket", "Корзина у кассы", "E — заглянуть внутрь")

    # Бесплатные забытые покупки — расходники для выживания, каждый товар выдаётся один раз.
    var stock_items := ["tea", "seeds", "energy_drink"]
    var stock_titles := ["Пакетик чая", "Семечки", "Энергетик"]
    var stock_colors: Array[Color] = [Color(0.66, 0.38, 0.18), Color(0.72, 0.54, 0.2), Color(0.16, 0.42, 0.72)]
    for stock_index in range(stock_items.size()):
        var stock_pos := center + Vector3(-5.3 + float(stock_index) * 0.72, 0.32, 3.8)
        _box(Vector3(0.42, 0.52, 0.25), stock_pos, _mat(stock_colors[stock_index], 0.72), false)
        _interact(_visual_root, stock_pos + Vector3(0, 0.42, 0.2), Vector3(0.75, 0.9, 0.8), "district_shop_stock:%s" % stock_items[stock_index], stock_titles[stock_index], "E — забрать забытый товар")

    # Плакат о скидках, часы и вывеска внутри торгового зала.
    _box(Vector3(1.2, 1.55, 0.05), center + Vector3(6.82, 1.55, -2.6), _mat(Color(0.85, 0.18, 0.12), 0.7), false)
    var promo := Label3D.new()
    promo.text = "АКЦИЯ\nЧАЙ + ПЕЧЕНЬЕ"
    promo.font_size = 24
    promo.pixel_size = 0.008
    promo.position = center + Vector3(6.76, 1.65, -2.6)
    promo.rotation_degrees.y = 90.0
    promo.modulate = Color(1.0, 0.9, 0.65)
    _visual_root.add_child(promo)
    _cylinder(0.3, 0.06, center + Vector3(6.72, 2.3, 0.0), _mats["plastic_dark"], false)
    _omni(center + Vector3(0, 2.4, 0), Color(1.0, 0.82, 0.62), 1.8, 14.0, false)
    _omni(center + Vector3(-4.8, 2.2, -3.8), Color(0.8, 0.9, 1.0), 0.8, 7.0, false)
    _omni(center + Vector3(4.8, 2.2, -3.8), Color(1.0, 0.72, 0.42), 0.7, 7.0, false)
    _interact(_visual_root, center + Vector3(0, 1.0, 5.2), Vector3(2.2, 2.2, 1.2), "district_exit_shop", "Выйти из магазина", "E — обратно на улицу")


func _build_district_garage(center: Vector3) -> void:
    _district_room_shell(center, _mat(Color(0.27, 0.28, 0.28), 0.95), _mat(Color(0.38, 0.37, 0.33), 0.94))
    for i in range(6):
        _box(Vector3(9.0, 0.06, 0.08), center + Vector3(0, 2.75, -3.1 + float(i) * 0.48), _mats["metal_rusty"], false)
    var car_pos := center + Vector3(0, 0, -0.45)
    var car := CharacterFactory.build_car(Color(0.43, 0.12, 0.09), false, true)
    car.name = "GarageCar"
    car.position = car_pos
    _visual_root.add_child(car)
    var glass := car.get_node_or_null("CabinGlass") as MeshInstance3D
    if glass != null:
        glass.visible = false # Не помещаем камеру внутрь тёмного сплошного блока остекления.
    var glazing := _mat(Color(0.08, 0.14, 0.18, 0.16), 0.2, 0.3)
    glazing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _box(Vector3(1.48, 0.42, 0.04), car_pos + Vector3(0, 1.2, 0.78), glazing, false, Vector3(-18, 0, 0))
    _box(Vector3(1.35, 0.38, 0.04), car_pos + Vector3(0, 1.2, -0.92), glazing, false, Vector3(18, 0, 0))
    for side in [-1.0, 1.0]:
        _box(Vector3(0.035, 0.42, 1.25), car_pos + Vector3(side * 0.78, 1.2, -0.08), glazing, false)
    # Салон: сиденья, приборная панель, руль и рычаг передач хорошо видны из укрытия.
    for seat_z in [-0.7, -1.45]:
        for seat_x in [-0.42, 0.42]:
            _box(Vector3(0.54, 0.7, 0.48), car_pos + Vector3(seat_x, 0.95, seat_z), _mats["sofa_fabric"], false)
            _box(Vector3(0.54, 0.12, 0.55), car_pos + Vector3(seat_x, 0.6, seat_z + 0.12), _mats["sofa_fabric"], false)
    _box(Vector3(1.35, 0.16, 0.3), car_pos + Vector3(0, 0.84, 0.72), _mats["plastic_dark"], false)
    _box(Vector3(0.52, 0.24, 0.035), car_pos + Vector3(0, 0.97, 0.91), _mats["window_lit_cool"], false)
    var steering_wheel := _cylinder(0.24, 0.04, car_pos + Vector3(-0.42, 1.0, 0.55), _mats["metal_grey"], false)
    steering_wheel.rotation_degrees = Vector3(90, 0, 0)
    _box(Vector3(0.1, 0.24, 0.1), car_pos + Vector3(-0.42, 0.86, 0.42), _mats["plastic_dark"], false)
    _box(Vector3(0.12, 0.3, 0.16), car_pos + Vector3(0.25, 0.82, 0.2), _mats["plastic_dark"], false)
    # Meshes stay visible but the car body has no solid blocking collider so the hidden player camera can occupy the cabin.
    var hide := HideSpot.new()
    hide.name = "GarageCarHideSpot"
    hide.position = car_pos + Vector3(-1.3, 0.75, 0.1)
    hide.spot_id = "garage_car"
    hide.spot_title = "Спрятаться в салоне старых «Жигулей»"
    hide.prompt_title = hide.spot_title
    hide.prompt_hint = "E — нырнуть за руль; камера окажется внутри салона"
    hide.hide_camera_pos = car_pos + Vector3(0.05, 0.0, -0.45)
    hide.hide_yaw_degrees = 180.0
    hide.hide_pitch_degrees = -4.0
    hide.exit_pos = car_pos + Vector3(-1.75, 0.0, 0.2)
    hide.exit_yaw_degrees = -90.0
    hide.noise_radius = 5.0
    var hshape := CollisionShape3D.new()
    var hbox := BoxShape3D.new()
    hbox.size = Vector3(1.7, 1.5, 1.4)
    hshape.shape = hbox
    hide.add_child(hshape)
    _visual_root.add_child(hide)
    markers["garage_car_hide_spot"] = hide
    markers["garage_car_pos"] = car_pos
    _omni(center + Vector3(0, 2.45, 0), Color(1.0, 0.72, 0.48), 2.0, 12.0, false)
    _omni(center + Vector3(-3.2, 2.1, 2.2), Color(0.7, 0.8, 1.0), 1.0, 9.0, false)
    _interact(_visual_root, center + Vector3(0, 1.0, 3.2), Vector3(1.8, 2.2, 1.4), "district_exit_garage", "Выйти из гаража", "E — вернуться во двор")


func _build_hedge_perimeter() -> void:
    var hedge_mat: Material = _mats["leaf_dark"] as Material
    # Север за домом.
    _box(Vector3(84, 1.5, 1.0), Vector3(2, 0.75, -24.5), hedge_mat)
    # Запад и восток — сплошные до южной границы (переулок за гаражами внутри периметра).
    _box(Vector3(1.0, 1.5, 66), Vector3(-38, 0.75, 7), hedge_mat)
    # Проход на восток в новый городской квартал; открытый проём 6 м у Z=7.5.
    _box(Vector3(1.0, 1.5, 29.0), Vector3(43, 0.75, -10.5), hedge_mat)
    _box(Vector3(1.0, 1.5, 29.0), Vector3(43, 0.75, 25.5), hedge_mat)
    # Юг у дороги: единственный разрыв — заезд для машин x 20..30.
    _box(Vector3(58, 1.5, 1.0), Vector3(-9, 0.75, 39.5), hedge_mat)
    _box(Vector3(13, 1.5, 1.0), Vector3(36.5, 0.75, 39.5), hedge_mat)
    # Внешняя граница за фоновыми домами напротив дороги.
    _box(Vector3(92, 2.0, 1.2), Vector3(2, 1.0, 62), hedge_mat)


func _ramp_generic(from_pos: Vector3, to_pos: Vector3, width: float, material: Material) -> void:
    var mid := (from_pos + to_pos) * 0.5
    var dz := to_pos.z - from_pos.z
    var dy := to_pos.y - from_pos.y
    var length := sqrt(dz * dz + dy * dy)
    var angle_deg := rad_to_deg(atan2(-dy, dz))
    _box(Vector3(width, 0.12, length), mid, material, true, Vector3(angle_deg, 0, 0))
    var steps := int(length / 0.55)
    for i in steps:
        var t := (float(i) + 0.5) / float(maxi(steps, 1))
        var p := from_pos.lerp(to_pos, t)
        _box(Vector3(width * 0.96, 0.045, 0.3), p + Vector3(0, 0.085, 0), _mats["metal_rusty"], false, Vector3(angle_deg, 0, 0), false)


# ---------------------------------------------------------------- главный дом
func _build_main_building() -> void:
    _box(Vector3(42, 0.7, 13.6), Vector3(0, -0.32, -14), _mats["panel_band"]) # цоколь
    for floor_idx in 3:
        var base_y := float(floor_idx) * FLOOR_H
        _build_floor_walls(base_y, floor_idx)
    # Межэтажные пояса фасада.
    for belt in [0.0, FLOOR_H, FLOOR_H * 2.0]:
        _box(Vector3(40.6, 0.32, 12.6), Vector3(0, belt + 3.02, -14), _mats["panel_band"], false)
    # Козырёк подъезда.
    _box(Vector3(4.6, 0.16, 2.0), Vector3(17.5, 2.75, -7.1), _mats["concrete_stair"], false, Vector3(-10, 0, 0))
    _box(Vector3(3.2, 0.18, 1.1), Vector3(17.5, 0.09, -7.2), _mats["concrete_stair"])
    _omni(Vector3(17.5, 2.55, -7.6), Color(1.0, 0.76, 0.45), 1.2, 9.0, true)
    # Домофон у входа.
    _box(Vector3(0.32, 0.5, 0.12), Vector3(15.9, 1.45, -7.85), _mats["plastic_dark"], false)
    _sphere(0.035, Vector3(15.9, 1.52, -7.77), CharacterFactory.emissive_mat(Color(1, 0.3, 0.2), 2.0))
    _interact(_visual_root, Vector3(15.9, 1.45, -7.6), Vector3(0.7, 0.9, 0.7), "intercom", "Домофон", "E — позвонить (шум!)")
    markers["intercom_pos"] = Vector3(15.9, 1.4, -7.6)
    markers["entrance_porch_pos"] = Vector3(17.5, 0, -6.8)


func _build_floor_walls(base_y: float, floor_idx: int) -> void:
    var mat_out: Material = _mats["panel_ext"]
    var south_z := BLD_Z2 - 0.18
    var north_z := BLD_Z1 + 0.18
    var win_y := base_y + 1.7
    var win_h := 1.5
    var sill_y := base_y + 0.95
    var is_player_floor := floor_idx == 1

    # Южная стена с окнами (проёмы + стекло).
    var south_centers: Array[float] = []
    if is_player_floor:
        south_centers = [-16.0, -12.0, -5.5, -1.5, 2.5, 6.5, 10.5]
    else:
        south_centers = [-18.0, -14.0, -10.0, -6.0, -2.0, 2.0, 6.0, 10.0, 13.5]
    var cursor := BLD_X1
    for cx in south_centers:
        var left_edge := cx - 0.85
        var seg_start := cursor
        if is_player_floor and absf(cx - (-5.5)) < 0.01:
            # Балконный проём x -10.5..-9.3: стена до него и перемычка над дверью.
            if -10.5 > cursor:
                _box(Vector3(-10.5 - cursor, FLOOR_H, 0.36), Vector3((cursor + -10.5) * 0.5, base_y + FLOOR_H * 0.5, south_z), mat_out)
            _box(Vector3(1.2, FLOOR_H - 2.3, 0.36), Vector3(-9.9, base_y + 2.3 + (FLOOR_H - 2.3) * 0.5, south_z), mat_out)
            seg_start = -9.3
        if left_edge > seg_start:
            _box(Vector3(left_edge - seg_start, FLOOR_H, 0.36), Vector3((seg_start + left_edge) * 0.5, base_y + FLOOR_H * 0.5, south_z), mat_out)
        # Подоконная и надоконная части.
        _box(Vector3(1.7, sill_y - base_y, 0.36), Vector3(cx, base_y + (sill_y - base_y) * 0.5, south_z), mat_out)
        _box(Vector3(1.7, FLOOR_H - (win_y + win_h * 0.5), 0.36), Vector3(cx, (win_y + win_h * 0.5 + base_y + FLOOR_H) * 0.5, south_z), mat_out)
        _window_glass(Vector3(cx, win_y, south_z), floor_idx, cx)
        cursor = cx + 0.85
    # Балконная дверь игрока (этап этажа 2, запад).
    var right_edge := BLD_X2
    if is_player_floor:
        right_edge = 12.5
    if floor_idx == 0:
        # Проём подъездной двери x 16.4..18.1 заменяет хвост стены.
        if right_edge > cursor and cursor < 16.4:
            _box(Vector3(16.4 - cursor, FLOOR_H, 0.36), Vector3((cursor + 16.4) * 0.5, base_y + FLOOR_H * 0.5, south_z), mat_out)
        _box(Vector3(1.7, FLOOR_H - 2.35, 0.36), Vector3(17.25, base_y + 2.35 + (FLOOR_H - 2.35) * 0.5, south_z), mat_out)
        _box(Vector3(1.9, FLOOR_H, 0.36), Vector3(19.05, base_y + FLOOR_H * 0.5, south_z), mat_out)
    elif right_edge > cursor:
        _box(Vector3(right_edge - cursor, FLOOR_H, 0.36), Vector3((cursor + right_edge) * 0.5, base_y + FLOOR_H * 0.5, south_z), mat_out)

    # Северная стена: окна с коллизией стекла (выйти нельзя).
    cursor = BLD_X1
    for cx in [-16.0, -10.0, -4.0, 2.0, 8.0, 14.0]:
        var le: float = float(cx) - 0.8
        if le > cursor:
            _box(Vector3(le - cursor, FLOOR_H, 0.36), Vector3((cursor + le) * 0.5, base_y + FLOOR_H * 0.5, north_z), mat_out)
        _box(Vector3(1.6, sill_y - base_y, 0.36), Vector3(cx, base_y + (sill_y - base_y) * 0.5, north_z), mat_out)
        _box(Vector3(1.6, FLOOR_H - (win_y + win_h * 0.5), 0.36), Vector3(cx, (win_y + win_h * 0.5 + base_y + FLOOR_H) * 0.5, north_z), mat_out)
        var glass_mat: Material = _mats["window_dark"] if (int(absf(cx)) + floor_idx) % 3 == 0 else _mats["window_lit_cool"]
        _box(Vector3(1.6, win_h, 0.06), Vector3(cx, win_y, north_z), glass_mat, true, Vector3.ZERO, false)
        cursor = cx + 0.8
    if BLD_X2 > cursor:
        _box(Vector3(BLD_X2 - cursor, FLOOR_H, 0.36), Vector3((cursor + BLD_X2) * 0.5, base_y + FLOOR_H * 0.5, north_z), mat_out)

    # Боковые стены — глухие, окна только снаружи наклеены.
    _box(Vector3(0.36, FLOOR_H, 12.0), Vector3(BLD_X1 + 0.18, base_y + FLOOR_H * 0.5, -14), mat_out)
    _box(Vector3(0.36, FLOOR_H, 12.0), Vector3(BLD_X2 - 0.18, base_y + FLOOR_H * 0.5, -14), mat_out)
    for wx in [-17.0, -14.0]:
        _box(Vector3(0.08, 1.3, 1.6), Vector3(BLD_X1 - 0.04, win_y, wx), _mats["window_lit_warm"] if floor_idx != 1 else _mats["window_dark"], false, Vector3.ZERO, false)
        _box(Vector3(0.08, 1.3, 1.6), Vector3(BLD_X2 + 0.04, win_y, wx), _mats["window_dark"], false, Vector3.ZERO, false)


func _window_glass(center: Vector3, floor_idx: int, cx: float) -> void:
    var lit := (int(absf(cx) * 7.0) + floor_idx * 3) % 4 != 0
    var glass_mat: Material = _mats["window_lit_warm"] if lit else _mats["window_dark"]
    if (int(absf(cx)) + floor_idx) % 5 == 0:
        glass_mat = _mats["window_lit_cool"]
    # Стекло без коллизии на южном фасаде: дрон видит квартиру через окно, игрок может рискнуть.
    _box(Vector3(1.66, 1.46, 0.05), center, glass_mat, false, Vector3.ZERO, false)
    # Рама-крест.
    _box(Vector3(0.07, 1.46, 0.09), center, _mats["plastic_white"], false, Vector3.ZERO, false)
    _box(Vector3(1.66, 0.07, 0.09), center, _mats["plastic_white"], false, Vector3.ZERO, false)


func _build_stairs_and_lift() -> void:
    var shaft_x1 := 14.8
    # Плиты перекрытий с шахтой лестницы.
    for level in [FLOOR_H, FLOOR_H * 2.0]:
        _box(Vector3(shaft_x1 - BLD_X1, 0.24, 12.0), Vector3((BLD_X1 + shaft_x1) * 0.5, level - 0.12, -14), _mats["concrete_stair"])
        _box(Vector3(BLD_X2 - shaft_x1, 0.24, 1.4), Vector3((shaft_x1 + BLD_X2) * 0.5, level - 0.12, -8.7), _mats["concrete_stair"], true, Vector3.ZERO, false)
    # Стены шахты на каждом этаже (запад с проёмом коридора, восток глухая).
    for floor_idx in 3:
        var base_y := float(floor_idx) * FLOOR_H
        _box(Vector3(0.24, FLOOR_H, 4.2), Vector3(19.85, base_y + FLOOR_H * 0.5, -15.5), _mats["plaster_in"])
        # Западная стена шахты: проём у южной площадки z -10.6..-9.0
        _box(Vector3(0.24, FLOOR_H, 8.6), Vector3(14.9, base_y + FLOOR_H * 0.5, -15.4), _mats["plaster_in"])
        # Поручни вдоль пролётов добавим ниже как рампы.
    # Лестничные рампы: восток вверх на север, запад вверх на юг.
    for pair_idx in 3:
        var fy := float(pair_idx) * FLOOR_H
        _ramp_generic(Vector3(18.25, fy, -10.2), Vector3(18.25, fy + 1.6, -18.4), 2.0, _mats["concrete_stair"])
        _ramp_generic(Vector3(16.1, fy + 1.6, -18.4), Vector3(16.1, fy + FLOOR_H, -10.2), 1.9, _mats["concrete_stair"])
        # Площадка севера (середина этажа).
        _box(Vector3(4.6, 0.22, 1.9), Vector3(17.2, fy + 1.49, -18.9), _mats["concrete_stair"])
        # Поручни.
        _box(Vector3(0.07, 0.07, 8.4), Vector3(17.15, fy + 1.75, -14.3), _mats["metal_grey"], false, Vector3(11, 0, 0), false)
        _box(Vector3(0.07, 0.07, 8.4), Vector3(17.15, fy + 3.35, -14.3), _mats["metal_grey"], false, Vector3(-11, 0, 0), false)
    _build_lift_shaft()


func _build_lift_shaft() -> void:
    # Лифтовая шахта у северной стены коридора, кабина ездит при вызове (GameManager двигает узел).
    var shaft_pos := Vector3(12.6, 0, -18.4)
    _box(Vector3(2.6, FLOOR_H * 3.0, 0.14), shaft_pos + Vector3(0, FLOOR_H * 1.5, -0.85), _mats["concrete_stair"], false)
    _box(Vector3(0.14, FLOOR_H * 3.0, 1.8), shaft_pos + Vector3(-1.28, FLOOR_H * 1.5, 0), _mats["concrete_stair"], false)
    _box(Vector3(0.14, FLOOR_H * 3.0, 1.8), shaft_pos + Vector3(1.28, FLOOR_H * 1.5, 0), _mats["concrete_stair"], false)
    lift_cabin = Node3D.new()
    lift_cabin.name = "LiftCabin"
    lift_cabin.position = shaft_pos + Vector3(0, 0.15, 0)
    _visual_root.add_child(lift_cabin)
    var cab_mat := _mat(Color(0.55, 0.5, 0.42), 0.7, 0.3)
    CharacterFactory.add_box(lift_cabin, "CabinFloor", Vector3(1.7, 0.1, 1.2), Vector3(0, 0.05, 0), cab_mat)
    CharacterFactory.add_box(lift_cabin, "CabinBack", Vector3(1.7, 2.1, 0.08), Vector3(0, 1.1, -0.55), cab_mat)
    CharacterFactory.add_box(lift_cabin, "CabinSideL", Vector3(0.08, 2.1, 1.2), Vector3(-0.85, 1.1, 0), cab_mat)
    CharacterFactory.add_box(lift_cabin, "CabinSideR", Vector3(0.08, 2.1, 1.2), Vector3(0.85, 1.1, 0), cab_mat)
    CharacterFactory.add_box(lift_cabin, "CabinRoof", Vector3(1.7, 0.08, 1.2), Vector3(0, 2.12, 0), cab_mat)
    for floor_idx in 3:
        var base_y := float(floor_idx) * FLOOR_H
        _box(Vector3(0.48, 2.15, 0.08), Vector3(12.6 - 0.51, base_y + 1.08, -17.45), _mats["metal_grey"], true, Vector3.ZERO, false)
        _box(Vector3(0.48, 2.15, 0.08), Vector3(12.6 + 0.51, base_y + 1.08, -17.45), _mats["metal_grey"], true, Vector3.ZERO, false)
        _sphere(0.045, Vector3(12.6, base_y + 1.65, -17.38), CharacterFactory.emissive_mat(Color(1.0, 0.6, 0.25), 1.8))
        _interact(_visual_root, Vector3(11.65, base_y + 1.35, -17.3), Vector3(0.8, 1.0, 0.8), "lift_call", "Вызвать лифт", "E — лифт приедет (шумно)")
    markers["lift_shaft_pos"] = shaft_pos


func _build_roof() -> void:
    var roof_y := FLOOR_H * 3.0
    # Плита крыши с отверстием шахты (x 14.8..20, z -19.8..-9.2 остаётся открытым).
    _box(Vector3(14.8 - BLD_X1, 0.26, 12.0), Vector3((BLD_X1 + 14.8) * 0.5, roof_y - 0.13, -14), _mats["roof_dark"])
    _box(Vector3(5.2, 0.26, 1.1), Vector3(17.4, roof_y - 0.13, -8.55), _mats["roof_dark"], true, Vector3.ZERO, false)
    # Мост с южной площадки на крышу.
    _box(Vector3(2.4, 0.18, 1.6), Vector3(14.2, roof_y - 0.06, -9.9), _mats["concrete_stair"])
    # Парапет.
    _box(Vector3(40.4, 0.55, 0.3), Vector3(0, roof_y + 0.27, BLD_Z2 + 0.05), _mats["panel_band"])
    _box(Vector3(40.4, 0.55, 0.3), Vector3(0, roof_y + 0.27, BLD_Z1 - 0.05), _mats["panel_band"])
    _box(Vector3(0.3, 0.55, 12.2), Vector3(BLD_X1 - 0.05, roof_y + 0.27, -14), _mats["panel_band"])
    _box(Vector3(0.3, 0.55, 12.2), Vector3(BLD_X2 + 0.05, roof_y + 0.27, -14), _mats["panel_band"])
    # Вентиляция, антенны, трубы, лужи.
    _cylinder(0.55, 1.3, Vector3(2, roof_y + 0.65, -17), _mats["metal_grey"])
    _cylinder(0.4, 1.0, Vector3(-6, roof_y + 0.5, -12), _mats["metal_rusty"])
    _box(Vector3(2.2, 0.9, 1.6), Vector3(-12, roof_y + 0.45, -15), _mats["concrete_stair"])
    _cylinder(0.05, 4.5, Vector3(6, roof_y + 2.25, -18), _mats["metal_grey"], false)
    _box(Vector3(1.8, 0.05, 0.05), Vector3(6, roof_y + 4.2, -18), _mats["metal_grey"], false)
    _box(Vector3(1.4, 0.05, 0.05), Vector3(6, roof_y + 3.7, -18), _mats["metal_grey"], false)
    for puddle in [Vector3(-3, roof_y + 0.02, -13), Vector3(9, roof_y + 0.02, -16), Vector3(-14, roof_y + 0.02, -10)]:
        _box(Vector3(2.6, 0.03, 1.6), puddle, _mat(Color(0.16, 0.2, 0.28), 0.15, 0.2), false, Vector3.ZERO, false)
    markers["drop_roof_pos"] = Vector3(3.5, roof_y + 0.05, -16.5)
    markers["courier_roof_pos"] = Vector3(4.6, roof_y, -16.2)
    markers["roof_y"] = roof_y
    # Люк открыт и прислонён к стене шахты.
    _box(Vector3(1.6, 0.08, 1.0), Vector3(18.6, roof_y + 0.75, -10.6), _mats["metal_rusty"], false, Vector3(-68, 0, 8), false)
    _interact(_visual_root, Vector3(17.2, roof_y + 0.8, -10.2), Vector3(1.6, 1.6, 1.2), "roof_sign", "Люк на крышу", "E — осмотреть выход на крышу")


func _build_background_panel_houses() -> void:
    _background_house(Vector3(-36, 0, -30), 12.0, 5)
    _background_house(Vector3(34, 0, -32), -8.0, 6)
    _background_house(Vector3(-24, 0, 52), 178.0, 5)
    _background_house(Vector3(16, 0, 54), 186.0, 4)


func _background_house(pos: Vector3, yaw_deg: float, floors_count: int) -> void:
    var root := Node3D.new()
    root.position = pos
    root.rotation_degrees = Vector3(0, yaw_deg, 0)
    _visual_root.add_child(root)
    var body_mat := _mat(Color(0.24, 0.27, 0.33), 1.0)
    CharacterFactory.add_box(root, "Body", Vector3(30, float(floors_count) * 3.0, 9), Vector3(0, float(floors_count) * 1.5, 0), body_mat)
    var rng := RandomNumberGenerator.new()
    rng.seed = int(pos.x * 10.0 + pos.z)
    for f in floors_count:
        for w in 10:
            if rng.randf() < 0.45:
                var win_mat: Material = _mats["window_lit_warm"] if rng.randf() < 0.7 else _mats["window_dark"]
                var win := CharacterFactory.add_box(root, "Win", Vector3(1.5, 1.3, 0.06), Vector3(-13.5 + float(w) * 3.0, 1.6 + float(f) * 3.0, 4.53), win_mat)
                win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # Коллизия фона — невидимым телом в мире.
    _collider_box(Vector3(30, float(floors_count) * 3.0, 9), pos + Vector3(0, float(floors_count) * 1.5, 0), Vector3(0, yaw_deg, 0))


# ---------------------------------------------------------------- квартира
func _build_apartment() -> void:
    var fy := FLOOR_H
    var apt_x1 := -12.0
    var apt_x2 := 8.0
    var apt_z1 := BLD_Z1 + 0.35
    var apt_z2 := BLD_Z2 - 0.35
    # Пол: дерево в комнатах, линолеум на кухне/в прихожей, плитка в ванной.
    _box(Vector3(13.5, 0.06, 7.2), Vector3(-5.2, fy + 0.03, -12.6), _mats["wood_floor"], false, Vector3.ZERO, false)
    _box(Vector3(9.0, 0.07, 4.3), Vector3(3.5, fy + 0.035, -17.3), _mats["linoleum"], false, Vector3.ZERO, false)
    _box(Vector3(3.5, 0.07, 4.0), Vector3(-10.2, fy + 0.035, -17.5), _mats["tile_bath"], false, Vector3.ZERO, false)
    _box(Vector3(20, 0.06, 10.6), Vector3(-2, fy + 0.02, -14.4), _mats["concrete_stair"], false, Vector3.ZERO, false)

    # Восточная стена квартиры (x=8) с дверным проёмом z -13..-12.
    _box(Vector3(0.18, FLOOR_H, 6.4), Vector3(apt_x2, fy + FLOOR_H * 0.5, -16.0), _mats["wallpaper_main"])
    _box(Vector3(0.18, FLOOR_H, 3.1), Vector3(apt_x2, fy + FLOOR_H * 0.5, -10.35), _mats["wallpaper_main"])
    _box(Vector3(0.18, FLOOR_H - 2.2, 1.0), Vector3(apt_x2, fy + 2.2 + (FLOOR_H - 2.2) * 0.5, -12.5), _mats["wallpaper_main"], true, Vector3.ZERO, false)
    var apt_door := _door("apartment", Vector3(apt_x2, fy, -13.0), -90.0, 1.0, Color(0.42, 0.3, 0.2))
    markers["apartment_door"] = apt_door
    markers["apartment_door_pos"] = Vector3(apt_x2, fy, -12.5)
    markers["apartment_inside_pos"] = Vector3(6.4, fy, -12.5)

    # Коридор этажа: от двери квартиры (x=8) до лестничной шахты и лифта.
    _build_corridor_floor(fy, 1)
    _build_corridor_floor(FLOOR_H * 2.0, 2)

    # Ванная: перегородки с проёмом.
    var bath_wall: Material = _mats["tile_bath"] as Material
    # Восточная стена ванной с дверным проёмом z -17.2..-16.2.
    _box(Vector3(0.16, FLOOR_H, 2.3), Vector3(-8.5, fy + FLOOR_H * 0.5, -18.35), bath_wall)
    _box(Vector3(0.16, FLOOR_H, 0.7), Vector3(-8.5, fy + FLOOR_H * 0.5, -15.85), bath_wall)
    _box(Vector3(3.5, FLOOR_H, 0.16), Vector3(-10.25, fy + FLOOR_H * 0.5, -15.5), bath_wall)
    _bathroom_fixtures(fy)

    # Кухня: южная перегородка z=-15.2 с проходом x 0.2..1.4.
    _box(Vector3(6.6, FLOOR_H, 0.16), Vector3(4.7, fy + FLOOR_H * 0.5, -15.2), _mats["wallpaper_kitchen"], true, Vector3.ZERO, false)
    _box(Vector3(1.2, FLOOR_H, 0.16), Vector3(-0.4, fy + FLOOR_H * 0.5, -15.2), _mats["wallpaper_kitchen"], true, Vector3.ZERO, false)
    # Западная перегородка кухни x -1 (между кухней и комнатой) — сплошная до ванной.
    _box(Vector3(0.16, FLOOR_H, 4.3), Vector3(-1.0, fy + FLOOR_H * 0.5, -17.35), _mats["wallpaper_kitchen"], true, Vector3.ZERO, false)

    _build_balcony(fy)
    _apartment_furniture(fy)
    _omni(Vector3(3.5, fy + 2.75, -17.2), Color(1.0, 0.82, 0.6), 1.5, 9.0, false)
    _omni(Vector3(-4, fy + 2.75, -12.5), Color(1.0, 0.85, 0.68), 1.4, 10.0, true)
    _omni(Vector3(6.8, fy + 2.75, -12.0), Color(1.0, 0.8, 0.58), 1.2, 8.0, false)
    _omni(Vector3(-10.2, fy + 2.6, -17.5), Color(0.85, 0.92, 1.0), 1.0, 6.0, false)
    markers["player_spawn"] = Vector3(-4.5, fy + 0.05, -11.0)
    markers["player_spawn_yaw"] = -35.0


func _build_corridor_floor(fy: float, floor_idx: int) -> void:
    # Коридор этажа x 8..14.8, z -19.6..-9.2: лампы, батареи, двери соседей, объявления.
    _omni(Vector3(11.5, fy + 2.8, -11.5), Color(1.0, 0.78, 0.5), 1.1, 8.0, true)
    _omni(Vector3(11.5, fy + 2.8, -17.0), Color(1.0, 0.72, 0.42), 0.8, 7.0, true)
    # Двери соседей на северной стене коридора; каждая ведёт в отдельную квартиру.
    var door_xs: Array[float] = [9.8, 13.2]
    for door_index in range(2):
        var dx: float = door_xs[door_index]
        _box(Vector3(1.05, 2.15, 0.1), Vector3(dx, fy + 1.08, -19.55), _mat(Color(0.36, 0.28, 0.2), 0.8), false, Vector3.ZERO, false)
        _sphere(0.04, Vector3(dx + 0.38, fy + 1.05, -19.45), _mats["metal_grey"])
        var unit_suffix := "tower_%d_%d" % [floor_idx, door_index + 1]
        _interact(_visual_root, Vector3(dx, fy + 1.1, -19.2), Vector3(1.3, 2.2, 0.9), "district_enter_%s" % unit_suffix, "Квартира %d-%d — войти" % [floor_idx + 1, door_index + 1], "E — зайти к соседям")
        var room_center := Vector3(118.0 + float((floor_idx - 1) * 2 + door_index) * 13.0, 0.0, -7.0)
        markers["district_%s_inside" % unit_suffix] = room_center + Vector3(0, 0.1, 2.1)
        markers["district_%s_outside" % unit_suffix] = Vector3(dx, fy, -18.5)
        _build_district_flat(room_center, (floor_idx + door_index) % 3, unit_suffix)
    # Объявления у лифта.
    for i in 3:
        _box(Vector3(0.34, 0.46, 0.02), Vector3(10.9 + float(i) * 0.42, fy + 1.7, -17.5), _mat(Color(0.82, 0.8, 0.72), 0.9), false, Vector3(0, 0, randf_range(-5, 5)), false)
    # Батарея на южной стене коридора.
    for i in 6:
        _box(Vector3(0.16, 0.55, 0.1), Vector3(9.2 + float(i) * 0.24, fy + 0.55, -9.35), _mats["plastic_white"], false, Vector3.ZERO, false)


func _build_balcony(fy: float) -> void:
    var bal_x := -9.9
    _box(Vector3(3.2, 0.18, 1.9), Vector3(bal_x, fy - 0.06, -7.15), _mats["concrete_stair"])
    _box(Vector3(3.2, 0.85, 0.08), Vector3(bal_x, fy + 0.55, -6.25), _mats["metal_grey"], true, Vector3.ZERO, false)
    _box(Vector3(0.08, 0.85, 1.9), Vector3(bal_x - 1.56, fy + 0.55, -7.15), _mats["metal_grey"], true, Vector3.ZERO, false)
    _box(Vector3(0.08, 0.85, 1.9), Vector3(bal_x + 1.56, fy + 0.55, -7.15), _mats["metal_grey"], true, Vector3.ZERO, false)
    for rib in 7:
        _box(Vector3(0.05, 0.8, 0.05), Vector3(bal_x - 1.4 + float(rib) * 0.46, fy + 0.5, -6.28), _mats["metal_grey"], false, Vector3.ZERO, false)
    _box(Vector3(3.3, 0.16, 2.0), Vector3(bal_x, fy + 2.45, -7.15), _mats["panel_band"], false)
    # Балконная дверь (стеклянная дверь-“дверь” с inset).
    var balc_door := _door("balcony", Vector3(-10.5, fy, BLD_Z2 - 0.18), 0.0, 1.2, Color(0.55, 0.62, 0.68))
    markers["balcony_door"] = balc_door
    # Хлам на балконе.
    _box(Vector3(0.7, 0.9, 0.5), Vector3(bal_x - 1.1, fy + 0.55, -7.5), _mats["wood_dark"])
    _cylinder(0.16, 0.7, Vector3(bal_x + 1.2, fy + 0.45, -7.8), _mats["metal_rusty"])
    _box(Vector3(0.6, 0.35, 0.4), Vector3(bal_x + 0.7, fy + 0.28, -7.0), _mat(Color(0.5, 0.42, 0.3), 0.95))


func _bathroom_fixtures(fy: float) -> void:
    # Ванна, унитаз, раковина. Проход в ванную — через южную стену (-15.5): там разрыв
    # между ванной и комнатой сделан мебелью-экран не нужен: ставим экран-ширму сбоку.
    _box(Vector3(1.7, 0.55, 0.75), Vector3(-11.1, fy + 0.32, -18.9), _mats["plastic_white"])
    _box(Vector3(1.55, 0.1, 0.6), Vector3(-11.1, fy + 0.56, -18.9), _mat(Color(0.75, 0.85, 0.9), 0.4), false)
    _cylinder(0.22, 0.4, Vector3(-9.2, fy + 0.2, -18.9), _mats["plastic_white"])
    _box(Vector3(0.45, 0.5, 0.18), Vector3(-9.2, fy + 0.62, -19.3), _mats["plastic_white"], false)
    _interact(_visual_root, Vector3(-9.2, fy + 0.7, -18.9), Vector3(0.9, 1.0, 0.9), "toilet", "Унитаз", "E — смыть (шум для Сэма)")
    markers["toilet_pos"] = Vector3(-9.2, fy, -18.9)
    _box(Vector3(0.6, 0.8, 0.45), Vector3(-9.0, fy + 0.4, -16.2), _mats["plastic_white"])
    _box(Vector3(0.55, 0.7, 0.03), Vector3(-9.0, fy + 1.55, -16.45), _mat(Color(0.65, 0.78, 0.85), 0.15, 0.4), false, Vector3.ZERO, false)
    _box(Vector3(0.55, 0.85, 0.55), Vector3(-11.5, fy + 0.43, -16.0), _mats["plastic_white"]) # стиральная машина
    _cylinder(0.2, 0.06, Vector3(-11.5, fy + 0.45, -15.7), _mats["plastic_dark"], false)
    var stirl := _visual_root.get_child(_visual_root.get_child_count() - 1) as MeshInstance3D
    if stirl != null:
        stirl.rotation_degrees = Vector3(90, 0, 0)


func _apartment_furniture(fy: float) -> void:
    # --- Кухня (север-восток квартиры)
    var counter_mat := _mat(Color(0.42, 0.34, 0.26), 0.8)
    _box(Vector3(7.6, 0.9, 0.65), Vector3(3.8, fy + 0.45, -19.1), counter_mat)
    _box(Vector3(7.7, 0.06, 0.72), Vector3(3.8, fy + 0.93, -19.1), _mats["wood_light"], false)
    _box(Vector3(4.5, 0.75, 0.4), Vector3(2.2, fy + 1.75, -19.35), counter_mat, false)
    for i in 4:
        _box(Vector3(0.9, 0.65, 0.04), Vector3(0.6 + float(i) * 1.1, fy + 1.75, -19.13), _mats["wood_dark"], false, Vector3.ZERO, false)
    # Плита и раковина.
    _box(Vector3(0.65, 0.04, 0.55), Vector3(1.4, fy + 0.98, -19.1), _mats["plastic_dark"], false)
    _box(Vector3(0.85, 0.12, 0.5), Vector3(5.6, fy + 0.95, -19.1), _mats["metal_grey"], false)
    # Холодильник с морозилкой (главное укрытие DDR5).
    var fridge_pos := Vector3(7.15, fy, -18.2)
    _box(Vector3(0.95, 2.0, 0.85), fridge_pos + Vector3(0, 1.0, 0), _mats["plastic_white"])
    _box(Vector3(0.97, 0.05, 0.87), fridge_pos + Vector3(0, 1.42, 0), _mat(Color(0.62, 0.62, 0.6), 0.6), false)
    # Two separate enamelled doors, dark rubber seals, long handles and a small control panel.
    var enamel := _mat(Color(0.79, 0.81, 0.8), 0.34, 0.04)
    var gasket := _mat(Color(0.19, 0.21, 0.2), 0.82)
    _box(Vector3(0.88, 0.49, 0.035), fridge_pos + Vector3(0, 1.73, 0.438), enamel, false)
    _box(Vector3(0.88, 1.28, 0.035), fridge_pos + Vector3(0, 0.72, 0.438), enamel, false)
    _box(Vector3(0.9, 0.018, 0.012), fridge_pos + Vector3(0, 1.43, 0.46), gasket, false)
    for door_y in [1.73, 0.72]:
        _box(Vector3(0.025, 0.34, 0.045), fridge_pos + Vector3(-0.35, door_y, 0.478), _mats["metal_grey"], false)
    _box(Vector3(0.16, 0.12, 0.018), fridge_pos + Vector3(0.25, 1.82, 0.46), _mat(Color(0.16, 0.21, 0.22), 0.25), false)
    for status_i in 3:
        _sphere(0.012, fridge_pos + Vector3(0.21 + float(status_i) * 0.04, 1.82, 0.475), CharacterFactory.emissive_mat(Color(0.3, 0.75, 1.0), 0.45))
    # Small magnets and paper note break up the blank appliance front.
    _box(Vector3(0.1, 0.075, 0.008), fridge_pos + Vector3(0.21, 1.18, 0.463), _mat(Color(0.91, 0.82, 0.57), 0.92), false)
    _sphere(0.018, fridge_pos + Vector3(0.21, 1.23, 0.478), CharacterFactory.emissive_mat(Color(0.7, 0.14, 0.12), 0.3))
    var fridge_area := _interact(_visual_root, fridge_pos + Vector3(0, 1.0, 0.55), Vector3(1.2, 2.1, 1.0), "fridge", "Морозилка", "E — спрятать DDR5 среди пельменей")
    markers["fridge_pos"] = fridge_pos
    markers["fridge_interactable"] = fridge_area
    # Микроволновка на столешнице.
    var micro_pos := Vector3(3.6, fy + 1.12, -19.2)
    _box(Vector3(0.62, 0.34, 0.42), micro_pos, _mats["plastic_white"])
    _box(Vector3(0.4, 0.24, 0.03), micro_pos + Vector3(-0.06, 0, 0.22), _mat(Color(0.1, 0.12, 0.14), 0.3), false, Vector3.ZERO, false)
    _interact(_visual_root, micro_pos + Vector3(0, 0.1, 0.4), Vector3(0.9, 0.7, 0.8), "microwave", "Микроволновка", "E — включить (нужна фольга для приманки)")
    markers["microwave_pos"] = micro_pos
    # Чайник.
    var kettle_pos := Vector3(2.4, fy + 1.05, -19.0)
    _cylinder(0.11, 0.22, kettle_pos, _mats["metal_grey"], false)
    _interact(_visual_root, kettle_pos + Vector3(0, 0.1, 0.35), Vector3(0.7, 0.6, 0.7), "kettle", "Чайник", "E — вскипятить воду")
    markers["kettle_pos"] = kettle_pos
    # Кухонный стол, стулья, радио.
    _box(Vector3(1.7, 0.08, 1.0), Vector3(3.4, fy + 0.78, -16.8), _mats["wood_light"])
    for sx in [-0.7, 0.7]:
        for sz in [-0.38, 0.38]:
            _box(Vector3(0.09, 0.74, 0.09), Vector3(3.4 + sx, fy + 0.37, -16.8 + sz), _mats["wood_dark"], false)
    for cx in [2.6, 4.2]:
        _box(Vector3(0.45, 0.05, 0.45), Vector3(cx, fy + 0.48, -16.0), _mats["wood_dark"])
        _box(Vector3(0.45, 0.55, 0.05), Vector3(cx, fy + 0.8, -15.78), _mats["wood_dark"], false)
    var radio_pos := Vector3(6.9, fy + 1.1, -19.25)
    _box(Vector3(0.55, 0.3, 0.18), radio_pos, _mat(Color(0.45, 0.3, 0.18), 0.7), false)
    _cylinder(0.012, 0.6, radio_pos + Vector3(0.2, 0.4, 0), _mats["metal_grey"], false)
    _interact(_visual_root, radio_pos + Vector3(0, 0, 0.35), Vector3(0.8, 0.6, 0.7), "radio", "Радио", "E — включить (шум)")
    markers["radio_pos"] = radio_pos
    # Фольга и изолента на кухне (стартовые предметы лежат рядом — GameManager спавнит пикапы).
    markers["foil_spawn"] = Vector3(5.0, fy + 1.0, -18.9)
    markers["tape_spawn"] = Vector3(0.5, fy + 0.98, -18.8)
    markers["seeds_spawn"] = Vector3(3.4, fy + 0.85, -16.8)
    markers["mug_spawn"] = Vector3(3.9, fy + 0.85, -17.0)
    markers["tea_spawn"] = Vector3(2.9, fy + 0.85, -16.6)

    # --- Комната: диван, шкаф-укрытие, ТВ, ПК-стол, тумбочка с наличными
    # Диван у южной стены, укрытие — за спинкой между диваном и стеной.
    var sofa_pos := Vector3(-3.2, fy, -10.1)
    _box(Vector3(2.5, 0.45, 0.95), sofa_pos + Vector3(0, 0.38, 0), _mats["sofa_fabric"])
    _box(Vector3(2.5, 0.65, 0.22), sofa_pos + Vector3(0, 0.72, 0.42), _mats["sofa_fabric"])
    _box(Vector3(0.24, 0.3, 0.95), sofa_pos + Vector3(-1.32, 0.62, 0), _mats["sofa_fabric"])
    _box(Vector3(0.24, 0.3, 0.95), sofa_pos + Vector3(1.32, 0.62, 0), _mats["sofa_fabric"])
    _box(Vector3(0.55, 0.28, 0.6), sofa_pos + Vector3(-0.5, 0.68, -0.05), _mat(Color(0.55, 0.42, 0.3), 0.95), false)
    _box(Vector3(0.5, 0.25, 0.55), sofa_pos + Vector3(0.45, 0.66, 0.0), _mat(Color(0.3, 0.38, 0.42), 0.95), false)
    _box(Vector3(1.6, 0.04, 0.8), Vector3(-3.2, fy + 0.1, -11.6), _mat(Color(0.45, 0.22, 0.2), 1.0), false, Vector3.ZERO, false)
    var sofa_spot := HideSpot.new()
    sofa_spot.position = sofa_pos + Vector3(0, 0, 0.78)
    sofa_spot.spot_id = "sofa"
    sofa_spot.spot_title = "Лечь за диваном"
    sofa_spot.prompt_title = "Спрятаться за диваном"
    sofa_spot.prompt_hint = "E — укрытие (ПКМ — задержать дыхание)"
    sofa_spot.hide_camera_pos = sofa_pos + Vector3(0, 0.05, 0.62)
    sofa_spot.hide_yaw_degrees = 0.0
    sofa_spot.hide_pitch_degrees = 12.0
    sofa_spot.exit_pos = sofa_pos + Vector3(1.8, 0, -0.6)
    sofa_spot.exit_yaw_degrees = -90.0
    var sofa_shape := CollisionShape3D.new()
    var sofa_bs := BoxShape3D.new()
    sofa_bs.size = Vector3(2.6, 1.6, 1.4)
    sofa_shape.shape = sofa_bs
    sofa_shape.position.y = 0.7
    sofa_spot.add_child(sofa_shape)
    _visual_root.add_child(sofa_spot)
    markers["sofa_hide_spot"] = sofa_spot
    markers["sofa_pos"] = sofa_pos

    # Шкаф с одеждой (северная стена комнаты) — полый, со щелью между дверцами.
    var wardrobe_pos := Vector3(-6.2, fy, -18.9)
    _box(Vector3(2.6, 2.25, 0.12), wardrobe_pos + Vector3(0, 1.12, -0.42), _mats["wood_dark"], true, Vector3.ZERO, false)
    _box(Vector3(0.1, 2.25, 0.9), wardrobe_pos + Vector3(-1.3, 1.12, 0), _mats["wood_dark"])
    _box(Vector3(0.1, 2.25, 0.9), wardrobe_pos + Vector3(1.3, 1.12, 0), _mats["wood_dark"])
    _box(Vector3(2.7, 0.1, 0.95), wardrobe_pos + Vector3(0, 2.28, 0), _mats["wood_dark"], false)
    _box(Vector3(1.18, 2.15, 0.06), wardrobe_pos + Vector3(-0.66, 1.1, 0.46), _mats["wood_light"], true, Vector3.ZERO, false)
    _box(Vector3(1.18, 2.15, 0.06), wardrobe_pos + Vector3(0.66, 1.1, 0.46), _mats["wood_light"], true, Vector3.ZERO, false)
    for cx in [2.55, 2.75]:
        _box(Vector3(0.22, 0.8, 0.3), wardrobe_pos + Vector3(cx - 1.95, 1.45, 0), _mat(Color(0.4, 0.36, 0.5), 0.95), false)
    var wardrobe_spot := HideSpot.new()
    wardrobe_spot.position = wardrobe_pos + Vector3(0, 0, 0.55)
    wardrobe_spot.spot_id = "wardrobe"
    wardrobe_spot.spot_title = "Спрятаться в шкафу"
    wardrobe_spot.prompt_title = "Спрятаться в шкафу"
    wardrobe_spot.prompt_hint = "E — укрытие (ПКМ — задержать дыхание)"
    wardrobe_spot.hide_camera_pos = wardrobe_pos + Vector3(0, 0.05, 0.05)
    wardrobe_spot.hide_yaw_degrees = 180.0
    wardrobe_spot.exit_pos = wardrobe_pos + Vector3(0, 0, 1.25)
    wardrobe_spot.exit_yaw_degrees = 180.0
    var w_shape := CollisionShape3D.new()
    var w_bs := BoxShape3D.new()
    w_bs.size = Vector3(2.4, 2.2, 1.1)
    w_shape.shape = w_bs
    w_shape.position.y = 1.1
    wardrobe_spot.add_child(w_shape)
    _visual_root.add_child(wardrobe_spot)
    markers["wardrobe_hide_spot"] = wardrobe_spot
    markers["wardrobe_pos"] = wardrobe_pos
    # Одежда внутри шкафа по бокам (видна из щели).
    _box(Vector3(0.35, 1.15, 0.4), wardrobe_pos + Vector3(-0.95, 1.35, -0.05), _mat(Color(0.35, 0.3, 0.45), 0.95), false)
    _box(Vector3(0.35, 1.0, 0.4), wardrobe_pos + Vector3(0.95, 1.28, -0.05), _mat(Color(0.45, 0.35, 0.3), 0.95), false)

    # ЭЛТ-телевизор на тумбе (западная стена, смотрит на восток).
    var tv_pos := Vector3(-11.4, fy, -12.8)
    _box(Vector3(0.55, 0.75, 1.6), tv_pos + Vector3(-0.2, 0.38, 0), _mats["wood_dark"])
    var tv_body := _box(Vector3(0.62, 0.52, 0.78), tv_pos + Vector3(0, 1.05, 0), _mats["plastic_dark"], false)
    tv_body.rotation_degrees = Vector3(0, 90, 0)
    var tv_screen := _box(Vector3(0.04, 0.38, 0.5), tv_pos + Vector3(0.33, 1.05, 0), _mat(Color(0.06, 0.1, 0.12), 0.35), false, Vector3.ZERO, false)
    screen_nodes["tv"] = tv_screen
    _box(Vector3(0.04, 0.35, 0.04), tv_pos + Vector3(0.1, 1.5, -0.2), _mats["metal_grey"], false, Vector3.ZERO, false)
    _interact(_visual_root, tv_pos + Vector3(0.55, 1.0, 0), Vector3(0.9, 1.2, 1.1), "tv", "ЭЛТ-телевизор", "E — включить (успокаивает)")
    markers["tv_pos"] = tv_pos
    markers["tv_remote_spawn"] = tv_pos + Vector3(0.9, 0.85, 0.4)

    # Компьютерный стол у восточной стены (старый ПК), системный блок на полу.
    var pc_pos := Vector3(7.1, fy, -10.6)
    _box(Vector3(0.85, 0.06, 1.9), pc_pos + Vector3(-0.35, 0.76, 0), _mats["wood_light"])
    for lx in [-0.68, -0.05]:
        for lz in [-0.82, 0.82]:
            _box(Vector3(0.08, 0.74, 0.08), pc_pos + Vector3(lx, 0.37, lz), _mats["wood_dark"], false)
    var pc_case_pos := pc_pos + Vector3(0.25, 0, -0.75)
    # Открытый боковой срез корпуса: видны материнская плата, видеокарта и охлаждение.
    var case_mat: Material = _mats["plastic_dark"]
    var case_edge := _mat(Color(0.22, 0.24, 0.27), 0.48, 0.58)
    _box(Vector3(0.5, 0.62, 0.85), pc_case_pos + Vector3(0, 0.33, 0), case_mat)
    # Стороны корпуса оставлены тонкими рамками, чтобы окно не перекрывало начинку.
    _box(Vector3(0.035, 0.62, 0.85), pc_case_pos + Vector3(-0.25, 0.33, 0), case_edge, false)
    _box(Vector3(0.035, 0.62, 0.85), pc_case_pos + Vector3(0.25, 0.33, 0), case_edge, false)
    _box(Vector3(0.46, 0.045, 0.85), pc_case_pos + Vector3(0, 0.62, 0), case_edge, false)
    _box(Vector3(0.46, 0.045, 0.85), pc_case_pos + Vector3(0, 0.04, 0), case_edge, false)
    # Плата, сокет, планки памяти и PCIe-видеокарта с собственными вентиляторами.
    var pcb := _mat(Color(0.045, 0.19, 0.13), 0.72, 0.18)
    _box(Vector3(0.025, 0.46, 0.65), pc_case_pos + Vector3(-0.19, 0.34, 0), pcb, false)
    _box(Vector3(0.018, 0.17, 0.17), pc_case_pos + Vector3(-0.165, 0.46, -0.08), _mat(Color(0.16, 0.18, 0.2), 0.42, 0.6), false)
    for ram_i in 3:
        _box(Vector3(0.035, 0.27, 0.045), pc_case_pos + Vector3(-0.14, 0.37, 0.13 + float(ram_i) * 0.07), _mat(Color(0.08, 0.13, 0.18), 0.35, 0.5), false)
    _box(Vector3(0.07, 0.12, 0.49), pc_case_pos + Vector3(-0.09, 0.2, -0.12), _mat(Color(0.12, 0.13, 0.16), 0.5, 0.6), false)
    for fan_z in [-0.26, 0.02]:
        var fan := _cylinder(0.085, 0.025, pc_case_pos + Vector3(0.02, 0.34, fan_z), _mat(Color(0.055, 0.065, 0.08), 0.38, 0.35), false)
        fan.rotation_degrees = Vector3(0, 0, 90)
        _sphere(0.022, pc_case_pos + Vector3(0.045, 0.34, fan_z), CharacterFactory.emissive_mat(Color(0.14, 0.65, 0.8), 0.8))
    _box(Vector3(0.52, 0.07, 0.87), pc_case_pos + Vector3(0, 0.68, 0), case_edge, false)
    _sphere(0.025, pc_case_pos + Vector3(-0.26, 0.5, 0.2), CharacterFactory.emissive_mat(Color(0.4, 1.0, 0.5), 1.8))
    markers["pc_case_pos"] = pc_case_pos + Vector3(0, 0.35, 0)
    _interact(_visual_root, pc_case_pos + Vector3(-0.35, 0.35, 0), Vector3(0.9, 0.9, 1.1), "pc_case", "Старый системный блок", "E — спрятать DDR5 в корпусе (−50% сигнала)")
    # Монитор ЭЛТ, клавиатура, мышь, кресло.
    var mon_pos := pc_pos + Vector3(0.05, 1.12, -0.25)
    _box(Vector3(0.45, 0.42, 0.55), mon_pos, _mat(Color(0.72, 0.7, 0.66), 0.6), false)
    var pc_screen := _box(Vector3(0.04, 0.32, 0.42), mon_pos + Vector3(-0.24, 0.02, 0), _mat(Color(0.05, 0.12, 0.14), 0.3), false, Vector3.ZERO, false)
    screen_nodes["pc"] = pc_screen
    _box(Vector3(0.42, 0.035, 0.55), pc_pos + Vector3(-0.5, 0.81, -0.1), _mat(Color(0.72, 0.7, 0.66), 0.6), false, Vector3.ZERO, false)
    _box(Vector3(0.16, 0.05, 0.22), pc_pos + Vector3(-0.5, 0.82, 0.62), _mats["plastic_dark"], false)
    _box(Vector3(0.6, 0.08, 0.6), pc_pos + Vector3(-0.85, 0.5, 0), _mat(Color(0.25, 0.3, 0.42), 0.9))
    _box(Vector3(0.6, 0.75, 0.08), pc_pos + Vector3(-1.12, 0.9, 0), _mat(Color(0.25, 0.3, 0.42), 0.9), false)
    _interact(_visual_root, pc_pos + Vector3(-0.6, 0.9, 0), Vector3(1.1, 1.2, 1.7), "pc_old", "Старый компьютер", "E — включить / запустить генерацию")
    markers["pc_pos"] = pc_pos
    markers["pc_screen_pos"] = mon_pos

    # Тумбочка с наличными у западной стены (комната).
    var drawer_pos := Vector3(-11.3, fy, -17.6)
    _box(Vector3(0.9, 0.85, 1.5), drawer_pos + Vector3(0, 0.43, 0), _mats["wood_dark"])
    _box(Vector3(0.04, 0.3, 1.2), drawer_pos + Vector3(0.47, 0.62, 0), _mats["wood_light"], false)
    _box(Vector3(0.04, 0.3, 1.2), drawer_pos + Vector3(0.47, 0.25, 0), _mats["wood_light"], false)
    _interact(_visual_root, drawer_pos + Vector3(0.5, 0.5, 0), Vector3(0.8, 1.0, 1.6), "cash_apartment", "Тумбочка", "E — открыть ящик")
    markers["drawer_pos"] = drawer_pos
    markers["cash_apartment_spawn"] = drawer_pos + Vector3(0.7, 0.5, 0)

    # Роутер на полке у входа.
    var router_pos := Vector3(7.75, fy + 1.55, -14.6)
    _box(Vector3(0.28, 0.08, 0.9), Vector3(7.85, fy + 1.42, -14.6), _mats["wood_light"], false)
    # Домашний роутер: скруглённый (с фасками через декоративные элементы) корпус,
    # две шарнирные антенны, передняя панель, вентиляция и задние LAN-порты.
    var router_shell := _mat(Color(0.105, 0.12, 0.14), 0.42, 0.16)
    var router_face := _mat(Color(0.19, 0.21, 0.22), 0.36, 0.12)
    _box(Vector3(0.3, 0.085, 0.66), router_pos, router_shell, false)
    _box(Vector3(0.018, 0.043, 0.52), router_pos + Vector3(-0.153, -0.008, 0), router_face, false)
    for antenna_z in [-0.25, 0.25]:
        _cylinder(0.014, 0.34, router_pos + Vector3(0.1, 0.19, antenna_z), _mat(Color(0.075, 0.08, 0.09), 0.4, 0.24), false)
        _sphere(0.018, router_pos + Vector3(0.1, 0.36, antenna_z), router_face)
    for vent_i in 5:
        _box(Vector3(0.006, 0.004, 0.035), router_pos + Vector3(0.151, 0.035, -0.14 + float(vent_i) * 0.07), _mat(Color(0.025, 0.03, 0.035), 0.9), false)
    for port_i in 4:
        _box(Vector3(0.012, 0.025, 0.052), router_pos + Vector3(0.12, -0.025, -0.19 + float(port_i) * 0.12), _mat(Color(0.015, 0.02, 0.023), 0.6, 0.3), false)
    for i in 3:
        var led_mat := CharacterFactory.emissive_mat(Color(0.3, 1.0, 0.45), 1.5)
        router_led_materials.append(led_mat)
        _sphere(0.016, router_pos + Vector3(-0.13, 0.01, -0.12 + float(i) * 0.12), led_mat)
    _interact(_visual_root, router_pos + Vector3(-0.2, 0, 0), Vector3(0.6, 0.5, 0.8), "router", "Wi-Fi роутер", "E — посмотреть индикаторы")
    markers["router_pos"] = router_pos

    # Радиаторы, шторы, плакаты, ковёр в прихожей, полка с обувью.
    for wx in [-5.5, -1.5, 2.5, 6.5]:
        for i in 6:
            _box(Vector3(0.2, 0.55, 0.12), Vector3(wx - 0.6 + float(i) * 0.24, fy + 0.55, -8.55), _mats["plastic_white"], false, Vector3.ZERO, false)
        _box(Vector3(0.35, 1.7, 0.06), Vector3(wx - 1.0, fy + 1.85, -8.5), _mats["curtain"], false, Vector3.ZERO, false)
        _box(Vector3(0.35, 1.7, 0.06), Vector3(wx + 1.0, fy + 1.85, -8.5), _mats["curtain"], false, Vector3.ZERO, false)
    _box(Vector3(0.9, 1.25, 0.03), Vector3(-7.5, fy + 1.75, -19.55), _mat(Color(0.55, 0.3, 0.25), 0.9), false, Vector3.ZERO, false)
    _box(Vector3(1.15, 0.8, 0.03), Vector3(0.5, fy + 1.7, -19.55), _mat(Color(0.25, 0.38, 0.5), 0.9), false, Vector3.ZERO, false)
    _box(Vector3(1.5, 0.5, 0.35), Vector3(6.2, fy + 0.25, -9.4), _mats["wood_dark"])
    _box(Vector3(0.62, 1.5, 0.08), Vector3(4.2, fy + 0.95, -19.58), _mat(Color(0.8, 0.78, 0.7), 0.9), false, Vector3.ZERO, false)
    markers["energy_spawn"] = Vector3(3.4, fy + 0.86, -16.35)
    markers["ddr2_spawn"] = Vector3(7.35, fy + 0.85, -11.15)
    markers["hdd_spawn"] = Vector3(6.9, fy + 0.85, -9.95)
    markers["cable_spawn"] = Vector3(7.5, fy + 0.85, -10.3)


func _build_ground_floor_rooms() -> void:
    var fy := 0.0
    # Пол первого этажа.
    _box(Vector3(40, 0.22, 12), Vector3(0, -0.11, -14), _mats["concrete_stair"], true, Vector3.ZERO, false)
    # Коридор первого этажа: южная полоса и западный поворот к техпомещению.
    # Горизонтальная стена z=-12.5 отделяет южный коридор от северных комнат;
    # западный вертикальный коридор (x -18..-16) ведёт к техпомещению.
    _box(Vector3(30.8, FLOOR_H, 0.18), Vector3(-0.6, fy + FLOOR_H * 0.5, -12.5), _mats["plaster_in"], true, Vector3.ZERO, false)
    _box(Vector3(0.18, FLOOR_H, 2.3), Vector3(-16.0, fy + FLOOR_H * 0.5, -18.35), _mats["plaster_in"], true, Vector3.ZERO, false)
    _box(Vector3(0.18, FLOOR_H, 1.5), Vector3(-16.0, fy + FLOOR_H * 0.5, -13.25), _mats["plaster_in"], true, Vector3.ZERO, false)
    # Северные комнаты первого этажа отделены стеной z=-12; каждая дверь ведёт в свою квартиру.
    var ground_door_xs: Array[float] = [-11.0, -2.0, 7.0]
    for door_index in range(3):
        var dx: float = ground_door_xs[door_index]
        _box(Vector3(1.05, 2.15, 0.1), Vector3(dx, fy + 1.08, -12.35), _mat(Color(0.34, 0.27, 0.2), 0.8), false, Vector3.ZERO, false)
        var unit_suffix := "tower_0_%d" % (door_index + 1)
        _interact(_visual_root, Vector3(dx, fy + 1.1, -12.0), Vector3(1.3, 2.2, 0.9), "district_enter_%s" % unit_suffix, "Квартира 1-%d — войти" % (door_index + 1), "E — зайти к соседям")
        var room_center := Vector3(118.0 + float(door_index + 4) * 13.0, 0.0, -7.0)
        markers["district_%s_inside" % unit_suffix] = room_center + Vector3(0, 0.1, 2.1)
        markers["district_%s_outside" % unit_suffix] = Vector3(dx, fy, -11.2)
        _build_district_flat(room_center, door_index % 3, unit_suffix)
    _omni(Vector3(-4, fy + 2.8, -10.2), Color(1.0, 0.78, 0.5), 1.0, 9.0, true)
    _omni(Vector3(-16.5, fy + 2.8, -14), Color(1.0, 0.72, 0.45), 0.8, 7.0, true)
    _omni(Vector3(17.2, fy + 2.8, -12), Color(1.0, 0.79, 0.5), 1.2, 9.0, true)
    # Почтовые ящики в холле у лестницы.
    var mailbox_pos := Vector3(14.4, fy, -9.3)
    _box(Vector3(1.7, 1.15, 0.22), mailbox_pos + Vector3(0, 0.85, 0), _mats["metal_grey"], false)
    for i in 6:
        _box(Vector3(0.22, 0.3, 0.03), mailbox_pos + Vector3(-0.65 + float(i % 3) * 0.55, 1.08 - float(i / 3) * 0.45, 0.13), _mats["plastic_dark"], false, Vector3.ZERO, false)
    _interact(_visual_root, mailbox_pos + Vector3(0, 0.9, 0.4), Vector3(1.8, 1.3, 0.8), "cash_mailbox", "Почтовые ящики", "E — проверить ящик №13")
    markers["mailbox_pos"] = mailbox_pos
    markers["cash_mailbox_spawn"] = mailbox_pos + Vector3(0, 0.7, 0.45)
    # Электрощиток в холле (рубильник).
    var fuse_pos := Vector3(19.55, fy + 1.55, -11.0)
    _box(Vector3(0.14, 0.95, 0.7), fuse_pos, _mats["metal_grey"], false)
    _box(Vector3(0.08, 0.22, 0.1), fuse_pos + Vector3(-0.1, -0.1, 0.2), _mat(Color(0.7, 0.15, 0.12), 0.6), false, Vector3.ZERO, false)
    _interact(_visual_root, fuse_pos + Vector3(-0.3, 0, 0), Vector3(0.7, 1.1, 0.9), "fusebox", "Электрощиток", "E — рубильник (темнота и тишина дома)")
    markers["fuse_pos"] = fuse_pos
    # Дверь в техпомещение/подвал (западный коридор).
    var tech_door := _door("basement", Vector3(-16.1, fy, -15.0), -90.0, 1.0, Color(0.3, 0.34, 0.3))
    markers["basement_door"] = tech_door
    # Техпомещение: котлы, трубы, третья пачка наличных на полке.
    _cylinder(0.55, 1.7, Vector3(-12, fy + 0.85, -18.3), _mats["metal_rusty"])
    _cylinder(0.4, 1.4, Vector3(-9.5, fy + 0.7, -18.6), _mats["metal_grey"])
    _box(Vector3(2.6, 0.08, 0.5), Vector3(-13.5, fy + 1.15, -13.4), _mats["wood_dark"], false)
    for i in 3:
        _cylinder(0.09, 3.0, Vector3(-15 + float(i) * 0.35, fy + 1.6, -19.2), _mats["metal_rusty"], false)
    _box(Vector3(5.5, 0.12, 0.14), Vector3(-12, fy + 2.6, -19.2), _mats["metal_grey"], false)
    _interact(_visual_root, Vector3(-13.2, fy + 1.2, -13.2), Vector3(1.2, 0.9, 0.9), "cash_basement", "Полка в техпомещении", "E — посмотреть на полке")
    markers["cash_basement_spawn"] = Vector3(-13.2, fy + 1.25, -13.3)
    markers["tech_room_pos"] = Vector3(-12, fy, -16)
    _omni(Vector3(-12, fy + 2.7, -16), Color(1.0, 0.8, 0.55), 0.9, 8.0, true)
    # Главная входная дверь подъезда.
    var ent_door := _door("entrance", Vector3(16.4, 0, BLD_Z2 - 0.18), 0.0, 1.7, Color(0.25, 0.3, 0.34))
    markers["entrance_door"] = ent_door
    markers["entrance_door_pos"] = Vector3(17.25, 0, -8.2)
    # Котёл/батареи у входной группы.
    for i in 5:
        _box(Vector3(0.22, 0.6, 0.12), Vector3(15.2 + float(i) * 0.28, fy + 0.55, -8.55), _mats["plastic_white"], false, Vector3.ZERO, false)


func _set_default_markers() -> void:
    markers["sam_spawn"] = Vector3(20, 0, 16)
    markers["engineer1_spawn"] = Vector3(-20, 0, 20)
    markers["engineer2_spawn"] = Vector3(17.2, FLOOR_H * 2.0, -9.8)
    markers["cat_spawn"] = Vector3(17.5, 0, -10.5)
    markers["drone_patrol"] = [
        Vector3(-14, 4.2, -4.5), Vector3(2, 4.6, -4.5), Vector3(14, 4.4, -4.5),
        Vector3(-6, 7.4, -4.8), Vector3(8, 7.6, -4.8), Vector3(-18, 3.2, 8),
        Vector3(24, 3.4, 10), Vector3(36, 3.0, 10),
    ] as Array


# ---------------------------------------------------------------- навигация
func _nav_point(pid: int, pos: Vector3) -> void:
    nav.register_point(pid, pos)


func _build_navigation_graph() -> void:
    var fy2 := FLOOR_H
    var fy3 := FLOOR_H * 2.0
    var roof_y := FLOOR_H * 3.0
    _nav_point(100, Vector3(0, 0, 14))
    _nav_point(101, Vector3(-18, 0, 10))
    _nav_point(102, Vector3(20, 0, 10))
    _nav_point(103, Vector3(17.5, 0, -5))
    _nav_point(104, Vector3(17.2, 0, -9.8))
    _nav_point(110, Vector3(18.25, 0.8, -14.3))
    _nav_point(111, Vector3(17.2, 1.6, -18.6))
    _nav_point(112, Vector3(16.1, 2.4, -14.3))
    _nav_point(113, Vector3(17.2, fy2, -9.8))
    _nav_point(114, Vector3(12, fy2, -9.8))
    _nav_point(115, Vector3(9.6, fy2, -12.2))
    _nav_point(116, Vector3(5.5, fy2, -12.5))
    _nav_point(117, Vector3(-4, fy2, -13))
    _nav_point(118, Vector3(3.5, fy2, -17.2))
    _nav_point(119, Vector3(-6, fy2, -11.5))
    _nav_point(120, Vector3(18.25, fy2 + 0.8, -14.3))
    _nav_point(121, Vector3(17.2, fy2 + 1.6, -18.6))
    _nav_point(122, Vector3(16.1, fy2 + 2.4, -14.3))
    _nav_point(123, Vector3(17.2, fy3, -9.8))
    _nav_point(124, Vector3(12, fy3, -9.8))
    _nav_point(125, Vector3(18.25, fy3 + 0.8, -14.3))
    _nav_point(126, Vector3(17.2, fy3 + 1.6, -18.6))
    _nav_point(127, Vector3(16.1, fy3 + 2.4, -14.3))
    _nav_point(128, Vector3(17.2, roof_y, -9.8))
    _nav_point(129, Vector3(12, roof_y + 0.05, -10.5))
    _nav_point(130, Vector3(3.5, roof_y + 0.05, -16.5))
    _nav_point(131, Vector3(-8, 0, -10.2))
    _nav_point(132, Vector3(-17, 0, -12))
    _nav_point(133, Vector3(-12, 0, -16))
    _nav_point(134, Vector3(38, 0, 9.5))
    _nav_point(135, Vector3(26, 0, 6))
    _nav_point(136, Vector3(12, 0, -3.2))
    _nav_point(137, Vector3(0, 0, -5))
    _nav_point(138, Vector3(-16, 0, -3))
    _nav_point(139, Vector3(17.5, 0, -10.8))
    _nav_point(140, Vector3(-10.2, fy2, -17.5))
    _nav_point(141, Vector3(-16.7, 0, -14.5))
    _nav_point(142, Vector3(-8.0, fy2, -16.7))
    _nav_point(150, Vector3(25, 0, 36))
    _nav_point(151, Vector3(25, 0, 45))
    _nav_point(152, Vector3(43.5, 0, 7.5)) # проход через изгородь
    _nav_point(153, Vector3(50.0, 0, 7.5)) # новый перекрёсток
    _nav_point(154, Vector3(58.0, 0, 1.4)) # подъезды нового дома
    _nav_point(155, Vector3(58.0, 0, 9.3)) # магазин
    _nav_point(156, Vector3(58.0, 0, 21.3)) # гаражный кооператив
    var edges := [
        [100, 101], [100, 102], [100, 136], [100, 137], [102, 135], [135, 134],
        [136, 103], [137, 136], [137, 101], [138, 101], [138, 131], [103, 104],
        [104, 139], [104, 110], [139, 132], [132, 141], [141, 133], [131, 139],
        [110, 111], [111, 112], [112, 113], [113, 114], [113, 120], [114, 115],
        [115, 116], [116, 117], [117, 119], [117, 118], [119, 142], [142, 140],
        [120, 121], [121, 122], [122, 123], [123, 124], [123, 125], [125, 126],
        [126, 127], [127, 128], [128, 129], [129, 130], [102, 150], [150, 151],
        [134, 152], [152, 153], [153, 154], [153, 155], [155, 156],
    ]
    for e in edges:
        nav.connect_points(int(e[0]), int(e[1]))


func get_marker(marker_name: String, fallback: Vector3 = Vector3.ZERO) -> Vector3:
    var v: Variant = markers.get(marker_name, fallback)
    return v if v is Vector3 else fallback


func get_door(door_id: String) -> Door:
    var d: Variant = doors.get(door_id, null)
    return d as Door
