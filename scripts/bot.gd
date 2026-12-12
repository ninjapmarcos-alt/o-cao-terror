extends CharacterBody3D

var main
var hidden := false
var alive := true
var locker = null
var path: Array = []
var wait_t := 0.0
var hide_t := 0.0
var flee := false
var model: Node3D
var _t := 0.0

func _init() -> void:
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	var col := Color.from_hsv(randf(), 0.5, 0.55)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.5
	body.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	body.material_override = m
	body.position.y = 0.85
	model.add_child(body)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	head.mesh = sm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.85, 0.7, 0.6)
	head.material_override = hm
	head.position.y = 1.75
	model.add_child(head)

func begin() -> void:
	_go_hide()

func _go_hide() -> void:
	var l = main.find_free_locker(global_position)
	if l == null:
		locker = null
		return
	locker = l
	l["reserved"] = self
	path = main.find_path(main.world_to_cell(global_position), l["cell"])

func _enter_locker() -> void:
	if locker == null:
		return
	if locker["occ"] != null:
		locker = null
		_go_hide()
		return
	locker["occ"] = self
	locker["reserved"] = null
	hidden = true
	flee = false
	model.visible = false
	global_position = Vector3(locker["node"].global_position.x, 0.0, locker["node"].global_position.z)
	hide_t = randf_range(10.0, 25.0)

func _leave_locker() -> void:
	if locker != null:
		locker["occ"] = null
		global_position = locker["front"]
	locker = null
	hidden = false
	model.visible = true
	path = []
	wait_t = randf_range(0.5, 2.0)

func die() -> void:
	if not alive:
		return
	alive = false
	if locker != null and locker["occ"] == self:
		locker["occ"] = null
	main.bot_died(self)
	queue_free()

func _physics_process(delta: float) -> void:
	if not alive or main.state == main.State.WON or main.state == main.State.LOST:
		return
	_t += delta
	if hidden:
		hide_t -= delta
		if hide_t <= 0.0 and main.state == main.State.HUNT:
			_leave_locker()
		return
	if main.state == main.State.HUNT and not flee and main.monster != null:
		var mp: Vector3 = main.monster.global_position
		if global_position.distance_to(mp) < 9.0 and main.has_los(global_position + Vector3(0, 1.3, 0), mp + Vector3(0, 1.3, 0)):
			flee = true
			_go_hide()
	if wait_t > 0.0:
		wait_t -= delta
		return
	if path.is_empty():
		if locker != null:
			_enter_locker()
			return
		var c: Vector2i = main.random_floor_cell()
		path = main.find_path(main.world_to_cell(global_position), c)
		wait_t = randf_range(1.0, 4.0)
		if path.is_empty():
			return
	var tgt: Vector3 = main.cell_to_world(path[0])
	var to := tgt - global_position
	to.y = 0.0
	if to.length() < 0.5:
		path.pop_front()
		return
	var spd := 4.0 if flee else 2.0
	var d := to.normalized()
	velocity = d * spd
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 8.0 * delta)
	model.position.y = absf(sin(_t * 8.0)) * 0.05
