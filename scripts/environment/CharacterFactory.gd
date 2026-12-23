class_name CharacterFactory
extends RefCounted
## Процедурные модели людей, кота, дрона и автомобилей из MeshInstance3D.
## У гуманоидов именованные пивоты рук/ног/головы — анимации ходьбы процедурные в скриптах ИИ.
## Лицо Сэма — отдельная голова (можно заменить материал/текстуру головы texture_sam_face).

static func mat(color: Color, roughness: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m


static func emissive_mat(color: Color, energy: float = 2.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.emission_enabled = true
    m.emission = color
    m.emission_energy_multiplier = energy
    return m


static func add_box(parent: Node, box_name: String, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.name = box_name
    var bm := BoxMesh.new()
    bm.size = size
    bm.material = material
    mi.mesh = bm
    mi.position = pos
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    parent.add_child(mi)
    return mi


static func add_sphere(parent: Node, sph_name: String, radius: float, pos: Vector3, material: Material, scale_vec: Vector3 = Vector3.ONE) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.name = sph_name
    var sm := SphereMesh.new()
    sm.radius = radius
    sm.height = radius * 2.0
    sm.radial_segments = 20
    sm.rings = 12
    sm.material = material
    mi.mesh = sm
    mi.position = pos
    mi.scale = scale_vec
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    parent.add_child(mi)
    return mi


static func add_cylinder(parent: Node, cyl_name: String, radius_top: float, radius_bottom: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.name = cyl_name
    var cm := CylinderMesh.new()
    cm.top_radius = radius_top
    cm.bottom_radius = radius_bottom
    cm.height = height
    cm.radial_segments = 18
    cm.material = material
    mi.mesh = cm
    mi.position = pos
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    parent.add_child(mi)
    return mi


## options: skin, clothes, pants, shoes, long_coat, hat ("kerchief"/"cap"/"none"),
## backpack_color ("" = нет), tablet (bool), tool_box (bool), skirt (bool)
static func build_humanoid(options: Dictionary) -> Dictionary:
    var root := Node3D.new()
    root.name = "Visual"
    var skin: Color = options.get("skin", Color(0.85, 0.65, 0.52))
    var clothes: Color = options.get("clothes", Color(0.25, 0.25, 0.3))
    var pants: Color = options.get("pants", Color(0.16, 0.16, 0.2))
    var skin_mat := mat(skin, 0.65)
    var clothes_mat := mat(clothes, 0.85)
    if bool(options.get("leather_jacket", false)):
        clothes_mat = mat(clothes, 0.34, 0.12)
    var pants_mat := mat(pants, 0.9)
    var shoe_mat := mat(Color(0.1, 0.09, 0.09), 0.5)

    # Ноги: пивот в бедре, mesh свисает вниз.
    var leg_l := Node3D.new()
    leg_l.name = "LegL"
    leg_l.position = Vector3(-0.11, 0.95, 0)
    root.add_child(leg_l)
    add_box(leg_l, "LegMesh", Vector3(0.16, 0.82, 0.19), Vector3(0, -0.44, 0), pants_mat)
    add_box(leg_l, "Shoe", Vector3(0.16, 0.09, 0.3), Vector3(0, -0.9, 0.05), shoe_mat)
    var leg_r := Node3D.new()
    leg_r.name = "LegR"
    leg_r.position = Vector3(0.11, 0.95, 0)
    root.add_child(leg_r)
    add_box(leg_r, "LegMesh", Vector3(0.16, 0.82, 0.19), Vector3(0, -0.44, 0), pants_mat)
    add_box(leg_r, "Shoe", Vector3(0.16, 0.09, 0.3), Vector3(0, -0.9, 0.05), shoe_mat)

    var skirt_enabled := bool(options.get("skirt", false))
    if skirt_enabled:
        add_cylinder(root, "Skirt", 0.2, 0.34, 0.62, Vector3(0, 0.78, 0), clothes_mat)

    # Торс.
    var torso_height := 0.62
    if bool(options.get("long_coat", false)):
        torso_height = 0.85
    add_box(root, "Torso", Vector3(0.46, torso_height, 0.24), Vector3(0, 1.0 + torso_height * 0.5, 0), clothes_mat)
    if bool(options.get("leather_jacket", false)):
        var seam_mat := mat(Color(0.24, 0.25, 0.28), 0.42, 0.08)
        add_box(root, "JacketLeftLap", Vector3(0.1, 0.48, 0.025), Vector3(-0.105, 1.67, 0.135), seam_mat)
        add_box(root, "JacketRightLap", Vector3(0.1, 0.48, 0.025), Vector3(0.105, 1.67, 0.135), seam_mat)
        add_box(root, "JacketZip", Vector3(0.012, 0.57, 0.012), Vector3(0, 1.42, 0.145), mat(Color(0.5, 0.48, 0.4), 0.3, 0.7))
        for seam_y in [1.2, 1.32, 1.44, 1.56, 1.68]:
            add_box(root, "Stitch", Vector3(0.008, 0.02, 0.008), Vector3(-0.17, seam_y, 0.14), seam_mat)
    if bool(options.get("shirt_front", false)):
        add_box(root, "Shirt", Vector3(0.2, torso_height * 0.8, 0.02), Vector3(0, 1.0 + torso_height * 0.5, 0.13), mat(Color(0.9, 0.9, 0.88), 0.7))
    if bool(options.get("tie", false)):
        add_box(root, "Tie", Vector3(0.05, 0.34, 0.015), Vector3(0, 1.45, 0.145), mat(Color(0.55, 0.12, 0.12), 0.7))

    # Руки: пивот в плече.
    var arm_l := Node3D.new()
    arm_l.name = "ArmL"
    arm_l.position = Vector3(-0.3, 1.52, 0)
    root.add_child(arm_l)
    add_box(arm_l, "ArmMesh", Vector3(0.13, 0.58, 0.15), Vector3(0, -0.28, 0), clothes_mat)
    add_sphere(arm_l, "Hand", 0.055, Vector3(0, -0.6, 0), skin_mat)
    var arm_r := Node3D.new()
    arm_r.name = "ArmR"
    arm_r.position = Vector3(0.3, 1.52, 0)
    root.add_child(arm_r)
    add_box(arm_r, "ArmMesh", Vector3(0.13, 0.58, 0.15), Vector3(0, -0.28, 0), clothes_mat)
    add_sphere(arm_r, "Hand", 0.055, Vector3(0, -0.6, 0), skin_mat)

    if bool(options.get("tablet", false)):
        arm_r.rotation_degrees = Vector3(-72, 0, -8)
        var tablet := add_box(arm_r, "Tablet", Vector3(0.3, 0.22, 0.02), Vector3(0, -0.66, 0.06), mat(Color(0.07, 0.08, 0.1), 0.35, 0.4))
        tablet.rotation_degrees = Vector3(18, 0, 0)
        var screen := add_box(arm_r, "TabletScreen", Vector3(0.26, 0.18, 0.005), Vector3(0, -0.66, 0.075), emissive_mat(Color(0.35, 0.85, 1.0), 1.6))
        screen.rotation_degrees = Vector3(18, 0, 0)

    if bool(options.get("tool_box", false)):
        add_box(arm_l, "ToolBox", Vector3(0.34, 0.2, 0.16), Vector3(0, -0.72, 0), mat(Color(0.12, 0.12, 0.14), 0.5, 0.3))

    var backpack_color: Color = options.get("backpack_color", Color(0, 0, 0, 0))
    if backpack_color.a > 0.01:
        add_box(root, "Backpack", Vector3(0.36, 0.5, 0.18), Vector3(0, 1.32, -0.22), mat(backpack_color, 0.8))
        if bool(options.get("jammer_pack", false)):
            add_cylinder(root, "Antenna", 0.008, 0.008, 0.5, Vector3(0.12, 1.75, -0.22), mat(Color(0.2, 0.2, 0.2), 0.4, 0.7))
            add_sphere(root, "AntennaTip", 0.03, Vector3(0.12, 2.0, -0.22), emissive_mat(Color(1.0, 0.25, 0.2), 2.5))

    # Голова с лицом (отдельный узел: текстуру лица Сэма можно заменить здесь).
    var head := Node3D.new()
    head.name = "Head"
    head.position = Vector3(0, 1.86, 0)
    root.add_child(head)
    var head_mat := skin_mat
    if options.has("face_texture") and options["face_texture"] is Texture2D:
        head_mat = StandardMaterial3D.new()
        (head_mat as StandardMaterial3D).albedo_texture = options["face_texture"] as Texture2D
        (head_mat as StandardMaterial3D).roughness = 0.65
    add_sphere(head, "Skull", 0.145, Vector3(0, 0, 0), head_mat, Vector3(0.92, 1.08, 0.98))
    # Лицо из отдельных объёмных анатомических форм: челюсть, скулы, уши,
    # переносье, кончик носа, белки глаз/радужки и объёмные губы — не эмодзи.
    add_sphere(head, "Jaw", 0.105, Vector3(0, -0.075, 0.045), skin_mat, Vector3(0.88, 0.62, 0.78))
    add_sphere(head, "CheekL", 0.048, Vector3(-0.082, -0.035, 0.091), skin_mat, Vector3(1.0, 0.72, 0.58))
    add_sphere(head, "CheekR", 0.048, Vector3(0.082, -0.035, 0.091), skin_mat, Vector3(1.0, 0.72, 0.58))
    add_sphere(head, "EarL", 0.041, Vector3(-0.137, -0.005, 0.005), skin_mat, Vector3(0.48, 0.82, 0.7))
    add_sphere(head, "EarR", 0.041, Vector3(0.137, -0.005, 0.005), skin_mat, Vector3(0.48, 0.82, 0.7))
    add_sphere(head, "NoseBridge", 0.037, Vector3(0, 0.005, 0.128), skin_mat, Vector3(0.66, 1.5, 0.82))
    add_sphere(head, "NoseTip", 0.035, Vector3(0, -0.045, 0.151), skin_mat, Vector3(1.08, 0.76, 0.82))
    var eye_white := mat(Color(0.88, 0.84, 0.76), 0.38)
    var iris_mat := mat(Color(0.28, 0.2, 0.13), 0.32)
    var pupil_mat := mat(Color(0.025, 0.023, 0.02), 0.22)
    for side in [-1.0, 1.0]:
        var ex: float = side * 0.055
        add_sphere(head, "EyeSocket", 0.034, Vector3(ex, 0.018, 0.121), mat(Color(0.58, 0.41, 0.32), 0.72), Vector3(1.1, 0.72, 0.45))
        add_sphere(head, "Eye", 0.026, Vector3(ex, 0.016, 0.137), eye_white, Vector3(1.0, 0.76, 0.42))
        add_sphere(head, "Iris", 0.013, Vector3(ex, 0.015, 0.148), iris_mat, Vector3(1.0, 1.0, 0.52))
        add_sphere(head, "Pupil", 0.007, Vector3(ex, 0.015, 0.154), pupil_mat, Vector3(1.0, 1.0, 0.5))
        add_sphere(head, "Brow", 0.027, Vector3(ex, 0.057, 0.123), mat(Color(0.19, 0.14, 0.11), 0.88), Vector3(1.5, 0.36, 0.5))
    add_sphere(head, "UpperLip", 0.024, Vector3(0, -0.087, 0.127), mat(Color(0.38, 0.2, 0.18), 0.58), Vector3(1.15, 0.46, 0.45))
    add_sphere(head, "LowerLip", 0.022, Vector3(0, -0.103, 0.123), mat(Color(0.48, 0.27, 0.24), 0.58), Vector3(1.0, 0.42, 0.42))
    var hair_mat := mat(Color(0.13, 0.11, 0.095), 0.86)
    if str(options.get("hair", "short_dark")) != "none":
        add_sphere(head, "HairCap", 0.15, Vector3(0, 0.074, -0.012), hair_mat, Vector3(1.02, 0.52, 1.0))
        add_sphere(head, "SideburnL", 0.035, Vector3(-0.12, -0.015, 0.015), hair_mat, Vector3(0.52, 1.35, 0.6))
        add_sphere(head, "SideburnR", 0.035, Vector3(0.12, -0.015, 0.015), hair_mat, Vector3(0.52, 1.35, 0.6))

    var hat := str(options.get("hat", "none"))
    if hat == "kerchief":
        var kerchief := mat(Color(0.45, 0.18, 0.3), 0.9)
        add_sphere(head, "Kerchief", 0.155, Vector3(0, 0.055, -0.015), kerchief, Vector3(1.02, 0.82, 1.02))
        add_box(head, "KerchiefKnot", Vector3(0.07, 0.05, 0.04), Vector3(0.13, -0.06, 0.06), kerchief)
    elif hat == "cap":
        add_cylinder(head, "CapTop", 0.15, 0.155, 0.07, Vector3(0, 0.1, 0), mat(Color(0.1, 0.1, 0.12), 0.8))
        add_box(head, "CapBrim", Vector3(0.2, 0.015, 0.12), Vector3(0, 0.075, 0.16), mat(Color(0.1, 0.1, 0.12), 0.8))
    elif hat == "hood":
        add_sphere(head, "Hood", 0.17, Vector3(0, 0.03, -0.02), clothes_mat, Vector3(1.05, 1.1, 1.05))

    # Модель построена лицом в +Z; разворачиваем корень, чтобы персонаж смотрел в -Z тела.
    root.rotation.y = PI
    return {
        "root": root,
        "head": head,
        "arm_l": arm_l,
        "arm_r": arm_r,
        "leg_l": leg_l,
        "leg_r": leg_r,
        "torso": root.get_node("Torso"),
    }


static func build_cat() -> Dictionary:
    var root := Node3D.new()
    root.name = "Visual"
    var fur := mat(Color(0.42, 0.4, 0.42), 0.95)
    var dark := mat(Color(0.22, 0.21, 0.23), 0.95)
    var body := add_sphere(root, "Body", 0.18, Vector3(0, 0.3, 0), fur, Vector3(0.9, 0.85, 1.7))
    body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    var head := Node3D.new()
    head.name = "Head"
    head.position = Vector3(0, 0.38, 0.3)
    root.add_child(head)
    add_sphere(head, "Skull", 0.115, Vector3.ZERO, fur)
    add_cylinder(head, "EarL", 0.005, 0.045, 0.09, Vector3(-0.07, 0.1, 0), dark)
    add_cylinder(head, "EarR", 0.005, 0.045, 0.09, Vector3(0.07, 0.1, 0), dark)
    add_sphere(head, "EyeL", 0.016, Vector3(-0.045, 0.02, 0.1), emissive_mat(Color(0.7, 1.0, 0.4), 1.5))
    add_sphere(head, "EyeR", 0.016, Vector3(0.045, 0.02, 0.1), emissive_mat(Color(0.7, 1.0, 0.4), 1.5))
    add_box(root, "Stripe1", Vector3(0.24, 0.03, 0.06), Vector3(0, 0.45, 0.02), dark)
    add_box(root, "Stripe2", Vector3(0.24, 0.03, 0.06), Vector3(0, 0.44, -0.16), dark)
    var legs: Array[Node3D] = []
    for i in 4:
        var leg := Node3D.new()
        leg.name = "Leg%d" % i
        var lx := -0.1 if i % 2 == 0 else 0.1
        var lz := 0.18 if i < 2 else -0.2
        leg.position = Vector3(lx, 0.24, lz)
        root.add_child(leg)
        add_cylinder(leg, "LegMesh", 0.028, 0.032, 0.24, Vector3(0, -0.12, 0), fur)
        legs.append(leg)
    var tail := Node3D.new()
    tail.name = "Tail"
    tail.position = Vector3(0, 0.36, -0.32)
    tail.rotation_degrees = Vector3(-38, 0, 0)
    root.add_child(tail)
    add_cylinder(tail, "TailMesh", 0.02, 0.03, 0.42, Vector3(0, 0.2, 0), dark)
    return {"root": root, "head": head, "legs": legs, "tail": tail, "body": body}


static func build_drone() -> Dictionary:
    var root := Node3D.new()
    root.name = "Visual"
    var body_mat := mat(Color(0.12, 0.12, 0.15), 0.4, 0.5)
    add_box(root, "Body", Vector3(0.52, 0.18, 0.52), Vector3.ZERO, body_mat)
    add_sphere(root, "Eye", 0.07, Vector3(0, -0.05, 0.26), emissive_mat(Color(1.0, 0.15, 0.1), 3.0))
    var rotors: Array[Node3D] = []
    var offsets := [Vector3(-0.38, 0.08, -0.38), Vector3(0.38, 0.08, -0.38), Vector3(-0.38, 0.08, 0.38), Vector3(0.38, 0.08, 0.38)]
    for i in offsets.size():
        var rotor := Node3D.new()
        rotor.name = "Rotor%d" % i
        rotor.position = offsets[i]
        root.add_child(rotor)
        add_cylinder(rotor, "Disc", 0.19, 0.19, 0.012, Vector3.ZERO, mat(Color(0.5, 0.52, 0.55, 0.55), 0.4))
        add_box(rotor, "BladeA", Vector3(0.36, 0.008, 0.045), Vector3.ZERO, body_mat)
        add_box(rotor, "BladeB", Vector3(0.045, 0.008, 0.36), Vector3.ZERO, body_mat)
        rotors.append(rotor)
    var spot := SpotLight3D.new()
    spot.name = "ScanLight"
    spot.light_color = Color(1.0, 0.2, 0.15)
    spot.light_energy = 2.2
    spot.spot_range = 14.0
    spot.spot_angle = 24.0
    spot.rotation_degrees = Vector3(-88, 0, 0)
    spot.position = Vector3(0, -0.1, 0.1)
    root.add_child(spot)
    return {"root": root, "rotors": rotors, "scan_light": spot}


static func build_car(body_color: Color, is_openai: bool = false, is_zhiguli: bool = false) -> Node3D:
    var root := Node3D.new()
    root.name = "CarVisual"
    var paint := StandardMaterial3D.new()
    paint.albedo_color = body_color
    paint.roughness = 0.45 if is_openai else 0.7
    paint.metallic = 0.55
    var glass := mat(Color(0.07, 0.1, 0.14), 0.2, 0.4)
    var length := 4.6 if is_openai else (3.9 if is_zhiguli else 4.2)
    var height := 0.62
    add_box(root, "BodyLow", Vector3(1.75, height, length), Vector3(0, 0.62, 0), paint)
    add_box(root, "Hood", Vector3(1.68, 0.22, length * 0.28), Vector3(0, 0.95, length * 0.34), paint)
    var cabin_z := -length * 0.05
    add_box(root, "CabinGlass", Vector3(1.58, 0.52, length * 0.44), Vector3(0, 1.18, cabin_z), glass)
    add_box(root, "Roof", Vector3(1.62, 0.09, length * 0.4), Vector3(0, 1.47, cabin_z), paint)
    add_box(root, "BumperF", Vector3(1.8, 0.18, 0.12), Vector3(0, 0.5, length * 0.5 + 0.04), mat(Color(0.25, 0.25, 0.27), 0.6, 0.4))
    add_box(root, "BumperR", Vector3(1.8, 0.18, 0.12), Vector3(0, 0.5, -length * 0.5 - 0.04), mat(Color(0.25, 0.25, 0.27), 0.6, 0.4))
    var wheel_mat := mat(Color(0.05, 0.05, 0.06), 0.9)
    var hub_mat := mat(Color(0.6, 0.62, 0.65), 0.35, 0.7)
    var wheel_positions := [Vector3(-0.82, 0.32, length * 0.32), Vector3(0.82, 0.32, length * 0.32), Vector3(-0.82, 0.32, -length * 0.32), Vector3(0.82, 0.32, -length * 0.32)]
    for i in wheel_positions.size():
        var wheel := add_cylinder(root, "Wheel%d" % i, 0.32, 0.32, 0.2, wheel_positions[i], wheel_mat)
        wheel.rotation_degrees = Vector3(0, 0, 90)
        var hub := add_cylinder(root, "Hub%d" % i, 0.14, 0.14, 0.22, wheel_positions[i], hub_mat)
        hub.rotation_degrees = Vector3(0, 0, 90)
    add_box(root, "HeadlightL", Vector3(0.32, 0.11, 0.04), Vector3(-0.55, 0.78, length * 0.5 + 0.01), emissive_mat(Color(1.0, 0.9, 0.6), 1.4) if not is_openai else emissive_mat(Color(0.8, 0.95, 1.0), 2.0))
    add_box(root, "HeadlightR", Vector3(0.32, 0.11, 0.04), Vector3(0.55, 0.78, length * 0.5 + 0.01), emissive_mat(Color(1.0, 0.9, 0.6), 1.4) if not is_openai else emissive_mat(Color(0.8, 0.95, 1.0), 2.0))
    if is_openai:
        var logo := MeshInstance3D.new()
        logo.name = "OpenAIHoodLogo"
        var tm := TorusMesh.new()
        tm.inner_radius = 0.16
        tm.outer_radius = 0.24
        tm.material = emissive_mat(Color(0.95, 0.97, 1.0), 0.9)
        logo.mesh = tm
        logo.rotation_degrees = Vector3(90, 0, 0)
        logo.position = Vector3(0, 1.08, length * 0.34)
        root.add_child(logo)
        add_box(root, "SensorBar", Vector3(1.2, 0.08, 0.1), Vector3(0, 0.96, length * 0.48), mat(Color(0.08, 0.08, 0.1), 0.3, 0.5))
    if is_zhiguli:
        add_box(root, "RustPatch", Vector3(0.5, 0.12, 0.7), Vector3(0.6, 0.72, -0.8), mat(Color(0.4, 0.22, 0.12), 0.95))
    return root
