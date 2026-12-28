extends CharacterBody3D

@export var acceleration := 27.0
@export var brake_power := 38.0
@export var max_speed := 32.0
@export var steering := 1.9
var nitro := 100.0
var speed := 0.0
var drift_score := 0.0
var drifting := false
var nitro_on := false

func _physics_process(delta: float) -> void:
    var throttle := Input.get_action_strength("accelerate")
    var brake := Input.get_action_strength("brake")
    var steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    var forward := -global_transform.basis.z
    var right := global_transform.basis.x
    var fwd_speed := velocity.dot(forward)
    var side_speed := velocity.dot(right)

    drifting = Input.is_action_pressed("drift") and absf(fwd_speed) > 6.0
    nitro_on = Input.is_action_pressed("nitro") and nitro > 0.0 and throttle > 0.0
    if nitro_on:
        nitro = maxf(0.0, nitro - 30.0 * delta)
    else:
        nitro = minf(100.0, nitro + 4.0 * delta)

    if throttle > 0.0:
        fwd_speed += throttle * acceleration * (1.25 if nitro_on else 1.0) * delta
    elif brake > 0.0:
        fwd_speed = move_toward(fwd_speed, -8.0 if fwd_speed < 0.0 else 0.0, brake_power * delta)
    else:
        fwd_speed = move_toward(fwd_speed, 0.0, 6.0 * delta)

    fwd_speed = clampf(fwd_speed, -8.0, max_speed * (1.25 if nitro_on else 1.0))
    if absf(fwd_speed) > 0.3:
        rotation.y -= steer * steering * clampf(absf(fwd_speed) / 10.0, 0.15, 1.0) * signf(fwd_speed) * delta

    forward = -global_transform.basis.z
    right = global_transform.basis.x
    side_speed = move_toward(side_speed, 0.0, (3.0 if drifting else 13.0) * delta)
    if drifting:
        side_speed += steer * absf(fwd_speed) * 0.18 * delta
        drift_score += absf(fwd_speed) * absf(steer) * delta * 2.0

    velocity.x = forward.x * fwd_speed + right.x * side_speed
    velocity.z = forward.z * fwd_speed + right.z * side_speed
    velocity.y = 0.0
    move_and_slide()
    speed = absf(fwd_speed)

func reset_car(at: Vector3, yaw: float) -> void:
    global_position = at
    rotation = Vector3(0, yaw, 0)
    velocity = Vector3.ZERO
    speed = 0.0
    nitro = 100.0
    drift_score = 0.0
