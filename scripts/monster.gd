extends CharacterBody3D
# O Cão. Se existir res://models/cao.glb ele usa o seu modelo; senão usa o modelo de blocos.

enum S { WAIT, PATROL, CHASE, SEARCH, CHECK, CATCH }

const PATROL_SPEED := 2.5
const CHASE_SPEED := 4.2

var main
var state := S.WAIT
var path: Array = []
var target = null
var last_seen := Vector3.ZERO
var lost_t := 0.0
var repath_t := 0.0
var wait_t := 0.0
var check_t := 0.0
var check_locker = null
var anim_t := 0.0
var legs: Array = []
var head: Node3D
var jaw: Node3D
var jaw_open := 0.0
var jaw_goal := 0.0
var growl_p: AudioStreamPlayer3D
var step_p: AudioStreamPlayer3D
var step_t := 0.0
var moving := false

func _init() -> void:
	collision_layer = 2
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.5
	cs.shape = cap
	cs.position.y = 0.8
	add_child(cs)
	_build_model()
	growl_p = AudioStreamPlayer3D.new()
	growl_p.unit_size = 10.0
	growl_p.max_distance = 60.0
	growl_p.volume_db = 6.0
	add_child(growl_p)
	step_p = AudioStreamPlayer3D.new()
	step_p.unit_size = 8.0
	step_p.max_distance = 45.0
	step_p.volume_db = 8.0
	add_child(step_p)

func _mat(c: Color, emit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 3.0
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color, emit := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, emit)
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_model() -> void:
	if ResourceLoader.exists("res://models/cao.glb"):
		var ps = load("res://models/cao.glb")
		if ps is PackedScene:
			add_child(ps.instantiate())
			return
	var dark := Color(0.07, 0.06, 0.06)
	var skin := Color(0.45, 0.4, 0.36)
	var bone := Color(0.85, 0.82, 0.74)
	_box(self, Vector3(0.7, 0.75, 1.5), Vector3(0, 1.15, 0.1), dark)
	for i in 5:
		_box(self, Vector3(0.12, 0.14, 0.2), Vector3(0, 1.58, -0.4 + i * 0.28), bone)
	_box(self, Vector3(0.35, 0.4, 0.6), Vector3(0, 1.4, -0.8), dark)
	head = Node3D.new()
	head.position = Vector3(0, 1.5, -1.15)
	add_child(head)
	_box(head, Vector3(0.55, 0.42, 0.75), Vector3(0, 0, -0.2), skin)
	_box(head, Vector3(0.34, 0.24, 0.5), Vector3(0, -0.04, -0.7), skin)
	for sx in [-1.0, 1.0]:
		_box(head, Vector3(0.1, 0.1, 0.06), Vector3(sx * 0.2, 0.1, -0.58), Color(1, 0.1, 0.05), true)
		var ear := _box(head, Vector3(0.1, 0.4, 0.12), Vector3(sx * 0.22, 0.4, -0.05), dark)
		ear.rotation.z = -sx * 0.25
		for k in 3:
			_box(head, Vector3(0.05, 0.1, 0.05), Vector3(sx * 0.12, -0.2, -0.6 - k * 0.12), bone)
	jaw = Node3D.new()
	jaw.position = Vector3(0, -0.12, -0.45)
	head.add_child(jaw)
	_box(jaw, Vector3(0.3, 0.1, 0.62), Vector3(0, 0, -0.3), skin)
	for k in 4:
		_box(jaw, Vector3(0.05, 0.1, 0.05), Vector3(0.1 * (1 if k % 2 == 0 else -1), 0.08, -0.15 - k * 0.12), bone)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.1, 0.05)
	light.light_energy = 0.7
	light.omni_range = 6.0
	light.position = Vector3(0, 1.6, -1.6)
	add_child(light)
	for z in [-0.5, 0.75]:
		for sx in [-0.3, 0.3]:
			var leg := Node3D.new()
			leg.position = Vector3(sx, 1.0, z)
			add_child(leg)
			_box(leg, Vector3(0.14, 1.0, 0.14), Vector3(0, -0.5, 0), skin)
			legs.append(leg)
	var tail := _box(self, Vector3(0.1, 0.1, 0.9), Vector3(0, 1.3, 1.1), dark)
	tail.rotation.x = 0.4

func start_hunt() -> void:
	_to_patrol()
	growl_p.stream = main.sfx_growl
	growl_p.play()

func _to_patrol() -> void:
	state = S.PATROL
	target = null
	path = []
	wait_t = 0.5
	var c: Vector2i = main.random_floor_cell()
	if randf() < 0.35 and main.lockers.size() > 0:
		c = main.lockers[randi() % main.lockers.size()]["cell"]
	path = main.find_path(main.world_to_cell(global_position), c)

func _to_search(p: Vector3) -> void:
	state = S.SEARCH
	target = null
	wait_t = 0.0
	path = main.find_path(main.world_to_cell(global_position), main.world_to_cell(p))
	if path.is_empty():
		wait_t = 1.5

func _start_chase(t) -> void:
	if state != S.CHASE:
		growl_p.stream = main.sfx_growl
		growl_p.play()
	state = S.CHASE
	target = t
	last_seen = t.global_position
	lost_t = 0.0
	repath_t = 0.0

func state_catch() -> void:
	state = S.CATCH
	jaw_goal = 0.9
	velocity = Vector3.ZERO

func _look_for_target():
	var best = null
	var best_d := 1e9
	var cands: Array = [main.player]
	cands.append_array(main.bots)
	for c in cands:
		if c == null or not is_instance_valid(c) or c.hidden:
			continue
		var d := global_position.distance_to(c.global_position)
		if d > 20.0 or d >= best_d:
			continue
		if c == main.player and not main.player.light_on and d > 7.0:
			continue
		var to: Vector3 = c.global_position - global_position
		to.y = 0.0
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if d > 3.0 and fwd.normalized().dot(to.normalized()) < 0.2:
			continue
		if not main.has_los(global_position + Vector3(0, 1.3, 0), c.global_position + Vector3(0, 1.2, 0)):
			continue
		best = c
		best_d = d
	return best

func _steer(dir: Vector3, spd: float, delta: float) -> void:
	dir.y = 0.0
	if dir.length() < 0.01:
		velocity = Vector3.ZERO
		moving = false
		return
	dir = dir.normalized()
	velocity = dir * spd
	move_and_slide()
	moving = true
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 7.0 * delta)

func _follow(delta: float, spd: float) -> bool:
	if path.is_empty():
		moving = false
		return true
	var tgt: Vector3 = main.cell_to_world(path[0])
	var to := tgt - global_position
	to.y = 0.0
	if to.length() < 0.6:
		path.pop_front()
		return path.is_empty()
	_steer(to, spd, delta)
	return false

func _physics_process(delta: float) -> void:
	anim_t += delta
	moving = false
	match state:
		S.WAIT:
			pass
		S.PATROL:
			_do_patrol(delta)
		S.CHASE:
			_do_chase(delta)
		S.SEARCH:
			_do_search(delta)
		S.CHECK:
			_do_check(delta)
		S.CATCH:
			pass
	_animate(delta)

func _do_patrol(delta: float) -> void:
	var t = _look_for_target()
	if t != null:
		_start_chase(t)
		return
	var p = main.player
	if not p.hidden and p.noise > 0.7 and global_position.distance_to(p.global_position) < 14.0:
		_to_search(p.global_position)
		return
	if wait_t > 0.0:
		wait_t -= delta
		return
	if _follow(delta, PATROL_SPEED):
		var c: Vector2i = main.world_to_cell(global_position)
		var l = main.locker_at(c)
		if l != null:
			check_locker = l
			check_t = 1.6
			jaw_goal = 0.5
			state = S.CHECK
		else:
			_to_patrol()
			wait_t = randf_range(0.5, 2.0)

func _do_chase(delta: float) -> void:
	if target == null or not is_instance_valid(target) or target.hidden:
		_to_search(last_seen)
		return
	var d := global_position.distance_to(target.global_position)
	var seen: bool = main.has_los(global_position + Vector3(0, 1.3, 0), target.global_position + Vector3(0, 1.2, 0))
	if seen:
		last_seen = target.global_position
		lost_t = 0.0
	else:
		lost_t += delta
		if lost_t > 4.0:
			_to_search(last_seen)
			return
	if d < 1.5:
		if target == main.player:
			main.on_caught(self)
		else:
			target.die()
			_to_patrol()
		return
	if seen and d < 10.0:
		_steer(target.global_position - global_position, CHASE_SPEED, delta)
	else:
		repath_t -= delta
		if repath_t <= 0.0 or path.is_empty():
			path = main.find_path(main.world_to_cell(global_position), main.world_to_cell(last_seen))
			repath_t = 0.4
		_follow(delta, CHASE_SPEED)

func _do_search(delta: float) -> void:
	var t = _look_for_target()
	if t != null:
		_start_chase(t)
		return
	if wait_t > 0.0:
		wait_t -= delta
		if wait_t <= 0.0:
			_to_patrol()
		return
	if _follow(delta, PATROL_SPEED + 0.8):
		# chegou onde viu/ouviu o jogador: olha os armários perto
		var best = null
		var best_d := 1e9
		for l in main.lockers:
			var d := global_position.distance_to(l["node"].global_position)
			if d < 9.0 and d < best_d:
				best = l
				best_d = d
		if best != null and randf() < 0.6:
			check_locker = best
			path = main.find_path(main.world_to_cell(global_position), best["cell"])
			state = S.PATROL
			wait_t = 0.0
		else:
			wait_t = 2.0

func _do_check(delta: float) -> void:
	var t = _look_for_target()
	if t != null:
		jaw_goal = 0.0
		_start_chase(t)
		return
	check_t -= delta
	if check_t <= 0.0:
		jaw_goal = 0.0
		var l = check_locker
		check_locker = null
		if l != null and l["occ"] != null:
			var o = l["occ"]
			if o == main.player:
				main.on_caught_in_locker(self, l)
			else:
				o.die()
				_to_patrol()
		else:
			_to_patrol()

func _animate(delta: float) -> void:
	jaw_open = lerpf(jaw_open, jaw_goal, 6.0 * delta)
	if jaw != null:
		jaw.rotation.x = -jaw_open
	if head != null:
		head.rotation.y = sin(anim_t * 1.7) * (0.35 if not moving else 0.1)
		head.rotation.x = sin(anim_t * 2.3) * 0.05
	if moving:
		var sp := 9.0 if state == S.CHASE else 5.0
		for i in legs.size():
			var ph := 0.0 if i == 0 or i == 3 else PI
			legs[i].rotation.x = sin(anim_t * sp + ph) * 0.6
		step_t -= delta
		if step_t <= 0.0:
			step_t = 0.28 if state == S.CHASE else 0.55
			step_p.stream = main.sfx_step
			step_p.play()
	else:
		for l in legs:
			l.rotation.x = lerpf(l.rotation.x, 0.0, 6.0 * delta)
