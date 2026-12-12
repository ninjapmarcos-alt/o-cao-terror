extends CharacterBody3D

signal footstep(loud: bool)

var yaw := 0.0
var pitch := 0.0
var move_input := Vector2.ZERO
var sprint := false
var hidden := false
var frozen := false
var battery := 100.0
var light_on := true
var stamina := 100.0
var noise := 0.0
var panic := 0.0
var cam: Camera3D
var light: SpotLight3D
var _bob := 0.0
var _step_t := 0.0
var _sens := 0.0035

func _init() -> void:
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 60.0
	add_child(cam)
	light = SpotLight3D.new()
	light.spot_range = 18.0
	light.spot_angle = 32.0
	light.spot_attenuation = 0.8
	light.light_energy = 2.2
	light.light_color = Color(1.0, 0.93, 0.75)
	cam.add_child(light)

func apply_look(d: Vector2) -> void:
	if frozen:
		return
	yaw -= d.x * _sens
	pitch = clampf(pitch - d.y * _sens, -1.3, 1.3)

func toggle_light() -> void:
	if hidden or frozen:
		return
	if not light_on and battery < 5.0:
		return
	light_on = not light_on

func _physics_process(delta: float) -> void:
	rotation.y = yaw
	cam.rotation.x = pitch
	# bateria da lanterna: gasta ligada, recarrega desligada
	if light_on and not hidden:
		battery = maxf(0.0, battery - 0.5 * delta)
		if battery <= 0.0:
			light_on = false
	else:
		battery = minf(100.0, battery + 3.0 * delta)
	var energy := 2.2
	if battery < 15.0 or panic > 0.0:
		var chance := maxf(0.0, (15.0 - battery) / 15.0) * 0.5 + panic * 0.5
		if randf() < chance:
			energy = randf_range(0.0, 1.0)
	light.light_energy = energy
	light.visible = light_on and not hidden
	if frozen or hidden:
		velocity = Vector3.ZERO
		noise = lerpf(noise, 0.0, 5.0 * delta)
		return
	var mi := move_input.limit_length(1.0)
	var moving := mi.length() > 0.1
	var speed := 3.0
	if sprint and moving and stamina > 0.0:
		speed = 5.2
		stamina = maxf(0.0, stamina - 25.0 * delta)
	else:
		stamina = minf(100.0, stamina + 12.0 * delta)
	var dir := (global_transform.basis * Vector3(mi.x, 0.0, mi.y))
	velocity = Vector3(dir.x * speed, 0.0, dir.z * speed)
	move_and_slide()
	var target_noise := 0.0
	if moving:
		target_noise = 1.0 if speed > 4.0 else 0.35
		_bob += delta * speed * 2.2
		_step_t -= delta * speed
		if _step_t <= 0.0:
			_step_t = 2.4
			footstep.emit(speed > 4.0)
	noise = lerpf(noise, target_noise, 6.0 * delta)
	cam.position.y = 1.6 + sin(_bob) * 0.04 * (1.0 if moving else 0.0)
