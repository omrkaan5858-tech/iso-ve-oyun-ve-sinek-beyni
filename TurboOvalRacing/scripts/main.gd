extends Node3D

const RX := 30.0
const RZ := 48.0
const ROAD := 6.0
const LAPS := 3
const SEGMENTS := 120

var player: CharacterBody3D
var rivals: Array[Dictionary] = []
var camera: Camera3D
var hud: Label
var lap_label: Label
var message: Label
var nitro_bar: ProgressBar
var race_time := 0.0
var lap := 1
var last_angle := 0.0
var started := false
var finished := false
var countdown := 3.0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _setup_input()
    _make_world()
    _make_track()
    player = _make_car(Color(0.88, 0.035, 0.025), true)
    player.position = Vector3(0, 0.65, RZ)
    player.rotation.y = -PI / 2.0
    player.set_physics_process(false)
    player.process_mode = Node.PROCESS_MODE_PAUSABLE
    _make_rivals()
    _make_camera()
    _make_hud()
    message.text = "3  -  HAZIRLAN!"
    last_angle = _angle_of(player.position)

func _process(delta: float) -> void:
    if Input.is_action_just_pressed("pause_game") and started and not finished:
        get_tree().paused = not get_tree().paused
        message.text = "DURAKLATILDI" if get_tree().paused else ""
    if Input.is_action_just_pressed("reset_race"):
        get_tree().paused = false
        get_tree().reload_current_scene()

    if not started:
        countdown -= delta
        if countdown <= 0.0:
            started = true
            player.set_physics_process(true)
            message.text = "YARIS!"
        else:
            message.text = str(ceili(countdown))
    elif not finished:
        race_time += delta
        _move_rivals(delta)
        _check_lap()
        if lap > LAPS:
            finished = true
            message.text = "BITIS!  ZAMAN: %.2f" % race_time

    if player:
        camera.global_position = camera.global_position.lerp(player.global_position + Vector3(0, 13, 18).rotated(Vector3.UP, player.rotation.y), delta * 4.0)
        camera.look_at(player.global_position + Vector3(0, 0.7, 0), Vector3.UP)
        hud.text = "HIZ: %03d km/h     DRIFT: %04d     ZAMAN: %.1f" % [int(float(player.get("speed")) * 5.0), int(float(player.get("drift_score"))), race_time]
        lap_label.text = "TUR: %d / %d" % [mini(lap, LAPS), LAPS]
        nitro_bar.value = float(player.get("nitro"))

func _setup_input() -> void:
    _bind("accelerate", KEY_W)
    _bind("accelerate", KEY_UP)
    _bind("brake", KEY_S)
    _bind("brake", KEY_DOWN)
    _bind("steer_left", KEY_A)
    _bind("steer_left", KEY_LEFT)
    _bind("steer_right", KEY_D)
    _bind("steer_right", KEY_RIGHT)
    _bind("drift", KEY_SPACE)
    _bind("nitro", KEY_SHIFT)
    _bind("pause_game", KEY_ESCAPE)
    _bind("reset_race", KEY_R)

func _bind(action: String, key: int) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var ev := InputEventKey.new()
    ev.physical_keycode = key
    InputMap.action_add_event(action, ev)

func _make_world() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color(0.39, 0.62, 0.76)
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.8, 0.84, 0.9)
    e.ambient_light_energy = 0.8
    env.environment = e
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-50, -25, 0)
    sun.shadow_enabled = false
    add_child(sun)
    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(170, 170)
    ground.mesh = plane
    ground.position.y = -0.2
    ground.material_override = _mat(Color(0.12, 0.29, 0.15))
    add_child(ground)

func _make_track() -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(SEGMENTS):
        var a := TAU * float(i) / SEGMENTS
        var b := TAU * float(i + 1) / SEGMENTS
        var i0 := Vector3((RX - ROAD) * sin(a), 0.05, (RZ - ROAD) * cos(a))
        var o0 := Vector3((RX + ROAD) * sin(a), 0.05, (RZ + ROAD) * cos(a))
        var i1 := Vector3((RX - ROAD) * sin(b), 0.05, (RZ - ROAD) * cos(b))
        var o1 := Vector3((RX + ROAD) * sin(b), 0.05, (RZ + ROAD) * cos(b))
        st.add_vertex(i0); st.add_vertex(o0); st.add_vertex(i1)
        st.add_vertex(i1); st.add_vertex(o0); st.add_vertex(o1)
    st.generate_normals()
    var mesh := st.commit()
    var road := MeshInstance3D.new()
    road.mesh = mesh
    road.material_override = _mat(Color(0.095, 0.105, 0.12))
    add_child(road)
    var body := StaticBody3D.new()
    var col := CollisionShape3D.new()
    col.shape = mesh.create_trimesh_shape()
    body.add_child(col)
    add_child(body)
    var infield := MeshInstance3D.new()
    var disc := CylinderMesh.new()
    disc.top_radius = RX - ROAD - 0.2
    disc.bottom_radius = RX - ROAD - 0.2
    disc.height = 0.12
    infield.mesh = disc
    infield.scale.z = (RZ - ROAD - 0.2) / (RX - ROAD - 0.2)
    infield.position.y = -0.08
    infield.material_override = _mat(Color(0.18, 0.38, 0.18))
    add_child(infield)
    _make_rails()

func _make_rails() -> void:
    for radius in [1.0, -1.0]:
        var rail := MeshInstance3D.new()
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_LINES)
        for i in range(SEGMENTS + 1):
            var a := TAU * float(i) / SEGMENTS
            var radius_value: float = float(radius)
            var x: float = (RX + radius_value * ROAD) * sin(a)
            var z: float = (RZ + radius_value * ROAD) * cos(a)
            st.add_vertex(Vector3(x, 0.2, z))
        rail.mesh = st.commit()
        var material := StandardMaterial3D.new()
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        material.albedo_color = Color(0.95, 0.8, 0.18)
        rail.material_override = material
        add_child(rail)

func _make_car(colour: Color, is_player: bool) -> CharacterBody3D:
    var car := CharacterBody3D.new()
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.8, 0.8, 3.5)
    collision.shape = shape
    collision.position.y = 0.35
    car.add_child(collision)
    var body := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(1.8, 0.65, 3.5)
    body.mesh = box
    body.position.y = 0.45
    body.material_override = _mat(colour)
    car.add_child(body)
    var cabin := MeshInstance3D.new()
    var cab := BoxMesh.new()
    cab.size = Vector3(1.25, 0.55, 1.55)
    cabin.mesh = cab
    cabin.position = Vector3(0, 0.95, -0.15)
    cabin.material_override = _mat(Color(0.08, 0.12, 0.16))
    car.add_child(cabin)
    for xi in range(2):
        var wheel_x: float = -0.95 if xi == 0 else 0.95
        for zi in range(2):
            var wheel_z: float = -1.1 if zi == 0 else 1.1
            var wheel := MeshInstance3D.new()
            var cyl := CylinderMesh.new()
            cyl.top_radius = 0.38
            cyl.bottom_radius = 0.38
            cyl.height = 0.22
            wheel.mesh = cyl
            wheel.rotation_degrees.z = 90
            wheel.position = Vector3(wheel_x, 0.28, wheel_z)
            wheel.material_override = _mat(Color(0.035, 0.035, 0.04))
            car.add_child(wheel)
    if is_player:
        car.set_script(load("res://scripts/player_car.gd"))
    add_child(car)
    return car

func _make_rivals() -> void:
    var colours := [Color(0.08, 0.32, 0.9), Color(0.95, 0.72, 0.05), Color(0.12, 0.72, 0.32)]
    for i in range(3):
        var car := _make_car(colours[i], false)
        var angle := -0.18 - i * 0.11
        car.position = _track_pos(angle, 2.5 + i * 2.0)
        car.rotation.y = -PI / 2.0
        rivals.append({"car": car, "angle": angle, "speed": 0.38 + i * 0.025, "lane": 2.5 + i * 2.0})

func _move_rivals(delta: float) -> void:
    for rival in rivals:
        rival.angle = fposmod(float(rival.angle) + float(rival.speed) * delta, TAU)
        var car: CharacterBody3D = rival.car
        car.position = _track_pos(float(rival.angle), float(rival.lane))
        var tangent := Vector3(RX * cos(float(rival.angle)), 0, -RZ * sin(float(rival.angle))).normalized()
        car.rotation.y = atan2(-tangent.x, -tangent.z)

func _track_pos(angle: float, lane: float) -> Vector3:
    var nx := RX - lane
    var nz := RZ - lane
    return Vector3(nx * sin(angle), 0.55, nz * cos(angle))

func _angle_of(pos: Vector3) -> float:
    return fposmod(atan2(pos.x / RX, pos.z / RZ), TAU)

func _check_lap() -> void:
    var now := _angle_of(player.global_position)
    if last_angle > 5.5 and now < 0.7 and float(player.get("speed")) > 5.0:
        lap += 1
        if lap > LAPS:
            finished = true
    last_angle = now

func _make_camera() -> void:
    camera = Camera3D.new()
    camera.current = true
    camera.fov = 72
    camera.position = Vector3(0, 13, 18)
    add_child(camera)

func _make_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    hud = Label.new()
    hud.position = Vector2(18, 14)
    hud.add_theme_font_size_override("font_size", 20)
    layer.add_child(hud)
    lap_label = Label.new()
    lap_label.position = Vector2(18, 44)
    lap_label.add_theme_font_size_override("font_size", 18)
    layer.add_child(lap_label)
    nitro_bar = ProgressBar.new()
    nitro_bar.position = Vector2(18, 76)
    nitro_bar.size = Vector2(210, 18)
    nitro_bar.max_value = 100
    layer.add_child(nitro_bar)
    message = Label.new()
    message.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    message.position = Vector2(-170, -60)
    message.size = Vector2(340, 80)
    message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message.add_theme_font_size_override("font_size", 32)
    layer.add_child(message)

func _mat(colour: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = colour
    m.roughness = 0.9
    return m
