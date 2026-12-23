class_name ItemPickup
extends RigidBody3D
## Выпавший на землю предмет: RigidBody3D с моделью, собранной по mesh_kind из ItemData.
## Реально падает, отскакивает и стучит (contact_monitor -> сигнал в GameManager).

signal landed(pickup: ItemPickup)

var item_id: String = ""
var item_count: int = 1
var item_state: String = ""
var is_settled: bool = false
var _landed_sent: bool = false
var _physics_ready: bool = false


func _ready() -> void:
    _ensure_physics()


func _ensure_physics() -> void:
    if _physics_ready:
        return
    _physics_ready = true
    collision_layer = 8 # слой 4 «Item»
    collision_mask = 1 # сталкивается с миром
    contact_monitor = true
    max_contacts_reported = 4
    can_sleep = true
    body_entered.connect(_on_body_entered)


func setup(p_item_id: String, p_count: int, p_state: String) -> void:
    _ensure_physics()
    item_id = p_item_id
    item_count = p_count
    item_state = p_state
    var data := ItemDatabase.get_item(item_id)
    if data != null:
        mass = data.mass
    var physics_mat := PhysicsMaterial.new()
    physics_mat.friction = 0.85
    physics_mat.bounce = 0.12
    physics_material_override = physics_mat
    linear_damp = 0.05
    angular_damp = 0.4

    var visual := build_visual(item_id)
    visual.name = "Visual"
    add_child(visual)

    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = _collision_size_for(item_id)
    shape.shape = box
    shape.position.y = box.size.y * 0.5
    add_child(shape)

    var area := InteractableObject.new()
    area.name = "Interactable"
    area.interaction_id = "pickup"
    var data_name := item_id
    if data != null:
        data_name = data.display_name
    area.prompt_title = "Взять: " + data_name
    area.prompt_hint = "E — в инвентарь"
    var area_shape := CollisionShape3D.new()
    var area_box := BoxShape3D.new()
    area_box.size = Vector3(0.7, 0.7, 0.7)
    area_shape.shape = area_box
    area_shape.position.y = 0.25
    area.add_child(area_shape)
    add_child(area)


func _collision_size_for(p_item_id: String) -> Vector3:
    match p_item_id:
        "motherboard":
            return Vector3(0.32, 0.06, 0.26)
        "ddr5", "shielded_ddr5", "fake_ddr5", "ddr2":
            return Vector3(0.18, 0.05, 0.07)
        "hdd", "hdd_decoy":
            return Vector3(0.12, 0.04, 0.09)
        "kcas_psu":
            return Vector3(0.2, 0.16, 0.16)
        "cash":
            return Vector3(0.18, 0.06, 0.09)
        _:
            return Vector3(0.12, 0.12, 0.12)


func _on_body_entered(_body: Node) -> void:
    if not _landed_sent:
        _landed_sent = true
        is_settled = true
        landed.emit(self)
    # Небольшая задержка: предмет должен осмысленно лечь, после чего его можно поднять.
    await get_tree().create_timer(0.25).timeout
    is_settled = true


func collect_data() -> Dictionary:
    return {"item_id": item_id, "count": item_count, "state": item_state}


static func _mat(color: Color, roughness: float = 0.65, metallic: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    bm.material = material
    mi.mesh = bm
    mi.position = pos
    parent.add_child(mi)
    return mi


static func build_visual(p_item_id: String) -> Node3D:
    var root := Node3D.new()
    var data := ItemDatabase.get_item(p_item_id)
    var main_color := Color(0.75, 0.75, 0.75)
    var kind := "box"
    if data != null:
        main_color = data.color
        kind = data.mesh_kind
    var mat := _mat(main_color, 0.55, 0.15)
    var dark := _mat(Color(0.08, 0.08, 0.1), 0.5, 0.2)
    var gold := _mat(Color(0.85, 0.65, 0.25), 0.35, 0.8)
    var silver := _mat(Color(0.78, 0.8, 0.84), 0.3, 0.85)
    match kind:
        "ram", "ram_shielded", "ram_old", "ram_fake":
            _box(root, Vector3(0.17, 0.012, 0.055), Vector3(0, 0.03, 0), mat)
            _box(root, Vector3(0.05, 0.014, 0.03), Vector3(-0.04, 0.045, 0), dark)
            _box(root, Vector3(0.04, 0.014, 0.03), Vector3(0.03, 0.045, 0), dark)
            _box(root, Vector3(0.17, 0.008, 0.012), Vector3(0, 0.022, 0.028), gold)
            if kind == "ram_shielded":
                _box(root, Vector3(0.185, 0.03, 0.07), Vector3(0, 0.038, 0), silver)
            if kind == "ram_fake":
                _box(root, Vector3(0.05, 0.02, 0.065), Vector3(-0.05, 0.04, 0), _mat(Color(0.15, 0.3, 0.9), 0.8))
                _box(root, Vector3(0.05, 0.02, 0.065), Vector3(0.05, 0.04, 0), _mat(Color(0.15, 0.3, 0.9), 0.8))
        "motherboard":
            _box(root, Vector3(0.31, 0.014, 0.25), Vector3(0, 0.03, 0), mat)
            _box(root, Vector3(0.09, 0.016, 0.09), Vector3(-0.06, 0.045, 0), dark)
            _box(root, Vector3(0.16, 0.012, 0.018), Vector3(0.04, 0.042, -0.08), dark)
            _box(root, Vector3(0.16, 0.012, 0.018), Vector3(0.04, 0.042, -0.045), dark)
            _box(root, Vector3(0.05, 0.03, 0.05), Vector3(0.1, 0.05, 0.07), silver)
            for i in 4:
                _box(root, Vector3(0.012, 0.01, 0.012), Vector3(-0.12 + float(i) * 0.06, 0.04, 0.1), gold)
        "cash":
            _box(root, Vector3(0.17, 0.055, 0.085), Vector3(0, 0.04, 0), mat)
            _box(root, Vector3(0.175, 0.058, 0.025), Vector3(0, 0.04, 0), _mat(Color(0.92, 0.9, 0.82), 0.7))
        "hdd":
            _box(root, Vector3(0.11, 0.018, 0.08), Vector3(0, 0.025, 0), silver)
            _box(root, Vector3(0.09, 0.006, 0.06), Vector3(0, 0.037, 0), _mat(Color(0.2, 0.22, 0.25), 0.4, 0.4))
        "cable":
            var torus := MeshInstance3D.new()
            var tm := TorusMesh.new()
            tm.inner_radius = 0.045
            tm.outer_radius = 0.075
            tm.material = mat
            torus.mesh = tm
            torus.rotation_degrees = Vector3(90, 0, 0)
            torus.position.y = 0.05
            root.add_child(torus)
        "foil":
            var cyl := MeshInstance3D.new()
            var cm := CylinderMesh.new()
            cm.top_radius = 0.035
            cm.bottom_radius = 0.035
            cm.height = 0.3
            cm.material = silver
            cyl.mesh = cm
            cyl.rotation_degrees = Vector3(0, 0, 90)
            cyl.position.y = 0.04
            root.add_child(cyl)
        "tape":
            var torus2 := MeshInstance3D.new()
            var tm2 := TorusMesh.new()
            tm2.inner_radius = 0.025
            tm2.outer_radius = 0.055
            tm2.material = mat
            torus2.mesh = tm2
            torus2.rotation_degrees = Vector3(90, 0, 0)
            torus2.position.y = 0.045
            root.add_child(torus2)
        "seeds":
            var cone := MeshInstance3D.new()
            var cm2 := CylinderMesh.new()
            cm2.top_radius = 0.045
            cm2.bottom_radius = 0.06
            cm2.height = 0.13
            cm2.material = mat
            cone.mesh = cm2
            cone.position.y = 0.065
            root.add_child(cone)
            _box(root, Vector3(0.07, 0.02, 0.07), Vector3(0, 0.125, 0), _mat(Color(0.3, 0.22, 0.12), 0.9))
        "tea":
            _box(root, Vector3(0.07, 0.09, 0.03), Vector3(0, 0.045, 0), mat)
            _box(root, Vector3(0.072, 0.02, 0.032), Vector3(0, 0.07, 0), _mat(Color(0.95, 0.85, 0.6), 0.7))
        "mug", "mug_full":
            var mug := MeshInstance3D.new()
            var cm3 := CylinderMesh.new()
            cm3.top_radius = 0.045
            cm3.bottom_radius = 0.04
            cm3.height = 0.09
            cm3.material = mat
            mug.mesh = cm3
            mug.position.y = 0.045
            root.add_child(mug)
            var handle := MeshInstance3D.new()
            var tm3 := TorusMesh.new()
            tm3.inner_radius = 0.02
            tm3.outer_radius = 0.035
            tm3.material = mat
            handle.mesh = tm3
            handle.position = Vector3(0.055, 0.045, 0)
            root.add_child(handle)
            if kind == "mug_full":
                var tea_top := MeshInstance3D.new()
                var cm4 := CylinderMesh.new()
                cm4.top_radius = 0.04
                cm4.bottom_radius = 0.04
                cm4.height = 0.006
                cm4.material = _mat(Color(0.45, 0.25, 0.1), 0.25)
                tea_top.mesh = cm4
                tea_top.position.y = 0.088
                root.add_child(tea_top)
        "can":
            var can := MeshInstance3D.new()
            var cm5 := CylinderMesh.new()
            cm5.top_radius = 0.032
            cm5.bottom_radius = 0.032
            cm5.height = 0.115
            cm5.material = mat
            can.mesh = cm5
            can.position.y = 0.058
            root.add_child(can)
            _box(root, Vector3(0.066, 0.03, 0.066), Vector3(0, 0.075, 0), silver)
        "keys":
            var ring := MeshInstance3D.new()
            var tm4 := TorusMesh.new()
            tm4.inner_radius = 0.018
            tm4.outer_radius = 0.032
            tm4.material = gold
            ring.mesh = tm4
            ring.rotation_degrees = Vector3(90, 0, 0)
            ring.position.y = 0.035
            root.add_child(ring)
            _box(root, Vector3(0.09, 0.012, 0.02), Vector3(0.06, 0.03, 0), gold)
        "psu":
            _box(root, Vector3(0.19, 0.15, 0.15), Vector3(0, 0.08, 0), _mat(Color(0.16, 0.16, 0.18), 0.5, 0.4))
            _box(root, Vector3(0.15, 0.07, 0.005), Vector3(0, 0.09, 0.078), mat)
        _:
            _box(root, Vector3(0.12, 0.1, 0.12), Vector3(0, 0.05, 0), mat)
    return root
