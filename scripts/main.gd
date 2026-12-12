extends Node3D

const Sfx = preload("res://scripts/sfx.gd")
const PlayerScript = preload("res://scripts/player.gd")
const MonsterScript = preload("res://scripts/monster.gd")
const BotScript = preload("res://scripts/bot.gd")
const HudScript = preload("res://scripts/hud.gd")

const CS := 4.0
const WALL_H := 3.2
const FUSES_NEEDED := 3

const MAP := [
"#########################",
"#P...#.........#.......K#",
"#....#...L.....#........#",
"#....#.........#...L....#",
"#..L.....###.........####",
"#....#...#K#.....#......#",
"###.##...#.#.....#..B...#",
"#....#...#.#.....#......#",
"#.K..............##.###.#",
"#....#...#.##.##.#......#",
"#....#.L.#.#...#.#...L..#",
"##.###...#.#.M.#.#......#",
"#....#...#.#...#.####.###",
"#.B..#...#.##.##......K.#",
"#....#.L.#..............#",
"#..L.#...#......L.....E.#",
"#########################",
]

enum State { HIDE, HUNT, WON, LOST }

var state := State.HIDE
var hide_time := 30.0
var grid: Array = []
var W := 0
var H := 0
var lockers: Array = []
var fuses: Array = []
var bots: Array = []
var player
var monster
var hud
var exit_cell := Vector2i.ZERO
var exit_node: MeshInstance3D
var exit_mat: StandardMaterial3D
var fuses_got := 0
var floor_cells: Array = []
var msg_t := 0.0
var heart_t := 0.0
var current_locker = null
var sfx_growl: AudioStreamWAV
var sfx_step: AudioStreamWAV
var sfx_scream: AudioStreamWAV
var sfx_chime: AudioStreamWAV
var sfx_creak: AudioStreamWAV
var sfx_heart: AudioStreamWAV
var heart_p: AudioStreamPlayer
var autotest := false
var test_t := 0.0

func _ready() -> void:
	randomize()
	var args := OS.get_cmdline_user_args()
	if "fast" in args:
		hide_time = 1.0
	autotest = "autotest" in args
	_make_sounds()
	_parse_map()
	_build_env()
	_build_world()
	_spawn_actors()
	hud = HudScript.new()
	add_child(hud)
	hud.interact_pressed.connect(_on_interact)
	hud.light_pressed.connect(func(): player.toggle_light())
	hud.restart_pressed.connect(func(): get_tree().reload_current_scene())
	hud.set_fuses(0, FUSES_NEEDED)
	player.footstep.connect(_on_footstep)
	for b in bots:
		b.begin()
	hud.set_msg("Esconda-se! O Cão chega em 30s")

# ---------------- som ----------------
func _make_sounds() -> void:
	sfx_growl = Sfx.growl()
	sfx_step = Sfx.step()
	sfx_scream = Sfx.scream()
	sfx_chime = Sfx.chime()
	sfx_creak = Sfx.creak()
	sfx_heart = Sfx.heartbeat()
	var amb := AudioStreamPlayer.new()
	amb.stream = Sfx.drone()
	amb.volume_db = -10.0
	add_child(amb)
	amb.play()
	heart_p = AudioStreamPlayer.new()
	heart_p.stream = sfx_heart
	add_child(heart_p)

func play_sfx(s: AudioStream, db := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func _on_footstep(loud: bool) -> void:
	play_sfx(sfx_step, -6.0 if loud else -16.0)

# ---------------- mapa ----------------
func _parse_map() -> void:
	H = MAP.size()
	W = 0
	for r in MAP:
		W = maxi(W, r.length())
	grid = []
	for y in H:
		var row := []
		for x in W:
			var ch := "#"
			if x < MAP[y].length():
				ch = MAP[y][x]
			row.append(ch)
		grid.append(row)

func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CS, 0.0, (c.y + 0.5) * CS)

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / CS)), int(floor(p.z / CS)))

func is_wall(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H:
		return true
	return grid[c.y][c.x] == "#"

func random_floor_cell() -> Vector2i:
	return floor_cells[randi() % floor_cells.size()]

func find_path(from: Vector2i, to: Vector2i) -> Array:
	if from == to or is_wall(to) or is_wall(from):
		return []
	var prev := {from: from}
	var q: Array = [from]
	var qi := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == to:
			break
		for d in dirs:
			var n: Vector2i = c + d
			if is_wall(n) or prev.has(n):
				continue
			prev[n] = c
			q.append(n)
	if not prev.has(to):
		return []
	var path: Array = []
	var cur: Vector2i = to
	while cur != from:
		path.push_front(cur)
		cur = prev[cur]
	return path

func has_los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func locker_at(c: Vector2i):
	for l in lockers:
		if l["cell"] == c:
			return l
	return null

func find_free_locker(from: Vector3):
	var best = null
	var best_d := 1e9
	for l in lockers:
		if l["occ"] != null or l["reserved"] != null:
			continue
		var d: float = from.distance_to(l["node"].global_position)
		if d < best_d:
			best = l
			best_d = d
	return best

# ---------------- construção ----------------
func _tex_mat(base: Color, seed_i: int) -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	for y in 64:
		for x in 64:
			var n := rng.randf_range(0.65, 1.0)
			if x % 32 == 0 or y % 32 == 0:
				n *= 0.6
			img.set_pixel(x, y, Color(base.r * n, base.g * n, base.b * n))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	return m

func _plain_mat(c: Color, emit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.5
	return m

func _mesh_box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi

func _static_box(size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	_mesh_box(size, Vector3.ZERO, mat, sb)
	add_child(sb)
	return sb

func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.28, 0.4)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.02, 0.03)
	env.fog_density = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _build_world() -> void:
	var wall_mat := _tex_mat(Color(0.42, 0.45, 0.40), 7)
	var floor_mat := _tex_mat(Color(0.30, 0.25, 0.22), 11)
	var ceil_mat := _tex_mat(Color(0.2, 0.2, 0.22), 5)
	_static_box(Vector3(W * CS, 0.2, H * CS), Vector3(W * CS / 2.0, -0.1, H * CS / 2.0), floor_mat)
	_mesh_box(Vector3(W * CS, 0.2, H * CS), Vector3(W * CS / 2.0, WALL_H + 0.1, H * CS / 2.0), ceil_mat)
	for y in H:
		var x := 0
		while x < W:
			if grid[y][x] == "#":
				var x0 := x
				while x < W and grid[y][x] == "#":
					x += 1
				var run := x - x0
				_static_box(Vector3(run * CS, WALL_H, CS), Vector3((x0 + run / 2.0) * CS, WALL_H / 2.0, (y + 0.5) * CS), wall_mat)
			else:
				x += 1
	var locker_mat := _plain_mat(Color(0.22, 0.28, 0.3))
	var door_mat := _plain_mat(Color(0.12, 0.15, 0.17))
	var fuse_mat := _plain_mat(Color(1.0, 0.85, 0.2), true)
	for y in H:
		for x in W:
			var ch: String = grid[y][x]
			var c := Vector2i(x, y)
			if ch != "#":
				floor_cells.append(c)
			match ch:
				"L":
					_make_locker(c, locker_mat, door_mat)
				"K":
					var f := _mesh_box(Vector3(0.18, 0.5, 0.18), cell_to_world(c) + Vector3(0, 1.0, 0), fuse_mat)
					fuses.append(f)
				"E":
					exit_cell = c
					exit_mat = _plain_mat(Color(0.9, 0.1, 0.1), true)
					exit_node = _mesh_box(Vector3(1.6, 2.6, 0.3), cell_to_world(c) + Vector3(0, 1.3, 0), exit_mat)

func _make_locker(c: Vector2i, mat: Material, door_mat: Material) -> void:
	var center := cell_to_world(c)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var dir := Vector3.ZERO
	for d in dirs:
		if is_wall(c + d):
			dir = Vector3(d.x, 0, d.y)
			break
	var pos := center + dir * (CS / 2.0 - 0.55)
	var sb := _static_box(Vector3(1.0, 2.1, 1.0), pos + Vector3(0, 1.05, 0), mat)
	sb.position = pos
	sb.get_child(0).position.y = 1.05
	sb.get_child(1).position.y = 1.05
	var face := -dir if dir != Vector3.ZERO else Vector3(0, 0, 1)
	# a porta fica na face -Z local; -Z local deve apontar para "face"
	sb.rotation.y = atan2(-face.x, -face.z)
	_mesh_box(Vector3(0.8, 1.9, 0.05), Vector3(0, 1.05, -0.5), door_mat, sb)
	var front := center + face * 0.9
	front.y = 0.0
	lockers.append({"node": sb, "cell": c, "occ": null, "reserved": null, "front": front})

func _spawn_actors() -> void:
	player = PlayerScript.new()
	add_child(player)
	monster = MonsterScript.new()
	monster.main = self
	add_child(monster)
	for y in H:
		for x in W:
			var ch: String = grid[y][x]
			var c := Vector2i(x, y)
			if ch == "P":
				player.global_position = cell_to_world(c)
				player.yaw = 0.0
				player.rotation.y = 0.0
			elif ch == "M":
				monster.global_position = cell_to_world(c)
			elif ch == "B":
				var b = BotScript.new()
				b.main = self
				add_child(b)
				b.global_position = cell_to_world(c)
				bots.append(b)

# ---------------- jogo ----------------
func _on_interact() -> void:
	if state == State.WON or state == State.LOST:
		return
	if player.hidden:
		_exit_locker()
		return
	var l = _nearest_locker(2.3)
	if l != null:
		_enter_locker(l)

func _nearest_locker(maxd: float):
	var best = null
	var best_d := maxd
	for l in lockers:
		var d: float = player.global_position.distance_to(l["node"].global_position)
		if d < best_d and l["occ"] == null:
			best = l
			best_d = d
	return best

func _enter_locker(l) -> void:
	l["occ"] = player
	current_locker = l
	player.hidden = true
	var p: Vector3 = l["node"].global_position
	player.global_position = Vector3(p.x, 0.0, p.z)
	player.yaw = l["node"].rotation.y
	player.pitch = 0.0
	hud.set_hidden(true)
	play_sfx(sfx_creak, -8.0)

func _exit_locker() -> void:
	if current_locker == null:
		player.hidden = false
		return
	var l = current_locker
	l["occ"] = null
	current_locker = null
	player.global_position = l["front"]
	player.hidden = false
	hud.set_hidden(false)
	play_sfx(sfx_creak, -8.0)

func start_hunt() -> void:
	state = State.HUNT
	monster.start_hunt()
	hud.set_msg("O CÃO ESTÁ CAÇANDO!")
	msg_t = 4.0
	print("[teste] caça começou")

func bot_died(b) -> void:
	bots.erase(b)
	play_sfx(sfx_scream, -4.0)
	hud.set_msg("Um sobrevivente foi pego!")
	msg_t = 3.0

func on_caught_in_locker(m, l) -> void:
	l["occ"] = null
	current_locker = null
	hud.set_hidden(false)
	player.global_position = l["front"]
	play_sfx(sfx_creak, -2.0)
	on_caught(m)

func on_caught(m) -> void:
	if state != State.HUNT:
		return
	state = State.LOST
	print("[teste] jogador pego")
	player.frozen = true
	player.hidden = false
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	m.global_position = player.global_position + fwd * 1.3
	m.rotation.y = atan2(fwd.x, fwd.z)
	m.state_catch()
	player.pitch = 0.05
	hud.jumpscare()
	hud.set_prompt("")
	hud.set_msg("")
	play_sfx(sfx_scream, 2.0)
	Input.vibrate_handheld(600)
	await get_tree().create_timer(2.2).timeout
	hud.show_end(false, "Tente se esconder longe de onde ele te viu.")

func _win() -> void:
	state = State.WON
	print("[teste] vitória")
	player.frozen = true
	play_sfx(sfx_chime, 0.0)
	hud.set_prompt("")
	hud.set_msg("")
	hud.show_end(true, "Sobreviventes vivos: %d" % bots.size())

func _process(delta: float) -> void:
	# entrada
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	player.move_input = (hud.move_vec + kb).limit_length(1.0)
	player.sprint = hud.sprint_held or Input.is_key_pressed(KEY_SHIFT)
	if hud.look_accum != Vector2.ZERO:
		player.apply_look(hud.look_accum)
		hud.look_accum = Vector2.ZERO
	hud.batt = player.battery
	hud.stam = player.stamina
	if autotest:
		_autotest(delta)
	if state == State.HIDE:
		hide_time -= delta
		hud.set_msg("Esconda-se! O Cão chega em %d s" % int(ceil(maxf(hide_time, 0.0))))
		if hide_time <= 0.0:
			start_hunt()
	elif state == State.HUNT:
		if msg_t > 0.0:
			msg_t -= delta
			if msg_t <= 0.0:
				hud.set_msg("Ache %d fusíveis e fuja pela saída" % FUSES_NEEDED)
		_hunt_tick(delta)
	if state == State.HIDE or state == State.HUNT:
		_prompt_tick()

func _hunt_tick(delta: float) -> void:
	# fusíveis
	for f in fuses.duplicate():
		f.rotation.y += delta * 2.0
		if player.global_position.distance_to(f.global_position - Vector3(0, 1.0, 0)) < 1.4 and not player.hidden:
			fuses.erase(f)
			f.queue_free()
			fuses_got += 1
			hud.set_fuses(fuses_got, FUSES_NEEDED)
			play_sfx(sfx_chime, -2.0)
			if fuses_got >= FUSES_NEEDED:
				exit_mat.albedo_color = Color(0.1, 0.9, 0.2)
				exit_mat.emission = Color(0.1, 0.9, 0.2)
				hud.set_msg("A saída abriu! Corra!")
				msg_t = 5.0
	# saída
	if player.global_position.distance_to(cell_to_world(exit_cell)) < 2.0 and not player.hidden:
		if fuses_got >= FUSES_NEEDED:
			_win()
		else:
			hud.set_msg("Faltam fusíveis (%d/%d)" % [fuses_got, FUSES_NEEDED])
			msg_t = 2.0
	# coração e luz
	var d: float = player.global_position.distance_to(monster.global_position)
	var near := clampf(1.0 - d / 25.0, 0.0, 1.0)
	player.panic = clampf(1.0 - d / 12.0, 0.0, 1.0)
	heart_t -= delta
	if heart_t <= 0.0 and near > 0.0:
		heart_p.volume_db = lerpf(-20.0, 0.0, near)
		heart_p.play()
		heart_t = lerpf(1.2, 0.42, near)

func _prompt_tick() -> void:
	if state == State.WON or state == State.LOST:
		return
	if player.hidden:
		hud.set_prompt("Toque em AGIR (ou E) para sair do armário")
	elif _nearest_locker(2.3) != null:
		hud.set_prompt("Toque em AGIR (ou E) para se esconder")
	else:
		hud.set_prompt("")

func _autotest(delta: float) -> void:
	test_t += delta
	if test_t > 40.0 or state == State.LOST or state == State.WON:
		print("[teste] fim do autotest, estado=", state)
		get_tree().quit()
