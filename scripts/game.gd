extends Node3D

const PORT := 24567
const MAX_PEERS := 4
const ARENA_SIZE := 70.0
const TANK_SPEED := 10.0
const TURN_SPEED := 1.65
const SHOT_COOLDOWN := 0.65

var peer: ENetMultiplayerPeer
var players: Dictionary = {}
var enemies: Dictionary = {}
var next_enemy_id := 1
var local_shot_timer := 0.0
var hud: CanvasLayer
var status_label: Label
var score_label: Label
var menu: Control
var score := 0
var wave := 1
var game_started := false
var camera: Camera3D
var world_root: Node3D
var last_sync := 0.0

func _ready() -> void:
	_build_world()
	_build_ui()
	_set_status("Создай комнату или подключись по IP. Порт: %d" % PORT)

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_energy = 1.25
	world_root.add_child(sun)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55,0.62,0.72)
	environment.ambient_light_energy = 0.65
	env.environment = environment
	world_root.add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(ARENA_SIZE, ARENA_SIZE)
	floor.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24,0.31,0.25)
	mat.roughness = 1.0
	floor.material_override = mat
	world_root.add_child(floor)
	for i in range(24):
		var block := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(2.0,5.0), randf_range(1.0,3.0), randf_range(2.0,5.0))
		block.mesh = box
		block.position = Vector3(randf_range(-30,30), box.size.y/2, randf_range(-30,30))
		var bm := StandardMaterial3D.new()
		bm.albedo_color = [Color("#625d4c"),Color("#4b5548"),Color("#6b6656")].pick_random()
		block.material_override = bm
		world_root.add_child(block)
	camera = Camera3D.new()
	camera.current = true
	camera.position = Vector3(0, 9, 14)
	camera.rotation_degrees = Vector3(-28,0,0)
	world_root.add_child(camera)

func _build_ui() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(menu)
	var panel := PanelContainer.new()
	panel.position = Vector2(24,24)
	panel.size = Vector2(380,310)
	menu.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",10)
	panel.add_child(col)
	var title := Label.new()
	title.text = "СТАЛЬНОЙ ПРОРЫВ 3D — КООПЕРАТИВ"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size",19)
	col.add_child(title)
	var host_btn := Button.new()
	host_btn.text = "Создать комнату"
	host_btn.pressed.connect(host_game)
	col.add_child(host_btn)
	var ip_row := HBoxContainer.new()
	col.add_child(ip_row)
	var ip_input := LineEdit.new()
	ip_input.name = "IPInput"
	ip_input.placeholder_text = "IP хоста (например 192.168.1.5)"
	ip_input.text = "127.0.0.1"
	ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(ip_input)
	var join_btn := Button.new()
	join_btn.text = "Войти"
	join_btn.pressed.connect(func(): join_game(ip_input.text.strip_edges()))
	ip_row.add_child(join_btn)
	status_label = Label.new()
	status_label.text = "Ожидание подключения"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status_label)
	var help := Label.new()
	help.text = "Управление: WASD — движение, мышь/стрелки — башня, пробел — огонь. На телефоне доступны экранные кнопки."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(help)
	score_label = Label.new()
	score_label.position = Vector2(24,350)
	score_label.add_theme_font_size_override("font_size",20)
	hud.add_child(score_label)
	var controls := HBoxContainer.new()
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_top = -92
	controls.offset_bottom = -18
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	hud.add_child(controls)
	for spec in [["◀","left"],["▲","forward"],["▼","back"],["▶","right"],["ОГОНЬ","fire"]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(75,65)
		var action: String = spec[1]
		b.button_down.connect(func(): _touch_action(action,true))
		b.button_up.connect(func(): _touch_action(action,false))
		controls.add_child(b)

func _set_status(s: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = s

func host_game() -> void:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PEERS)
	if err != OK:
		_set_status("Не удалось создать комнату: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_start_local_session()
	_set_status("Комната создана. Передай друзьям свой локальный IP и порт %d." % PORT)

func join_game(ip: String) -> void:
	if ip.is_empty():
		_set_status("Введи IP хоста.")
		return
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		_set_status("Не удалось подключиться: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _set_status("Подключение не удалось. Проверь IP и Wi-Fi."))
	multiplayer.server_disconnected.connect(func(): _set_status("Хост отключился."))
	_set_status("Подключаемся к %s..." % ip)

func _on_connected() -> void:
	_start_local_session()
	_request_world.rpc_id(1)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_spawn_player_for(id)
		for pid in players.keys():
			if int(pid) != 1 and int(pid) != id:
				_receive_player.rpc_id(id, int(pid), players[pid]["position"], players[pid]["rotation"], players[pid]["color"])
		_receive_player.rpc_id(id, 1, players[1]["position"], players[1]["rotation"], players[1]["color"])
		_sync_world.rpc_id(id, score, wave, _enemy_snapshot())

func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		var n: Node = players[id]["node"]
		if is_instance_valid(n): n.queue_free()
		players.erase(id)
		_remove_player.rpc(id)

func _start_local_session() -> void:
	if game_started: return
	game_started = true
	menu.visible = false
	var id := multiplayer.get_unique_id()
	_create_player(id, Vector3(randf_range(-5,5),0,randf_range(5,10)), Color("#4b8c55") if id == 1 else Color("#4d78a8"))
	if multiplayer.is_server():
		for i in range(4): _spawn_enemy()
		_set_status("Ты хост. Игроков: 1/%d" % MAX_PEERS)
	else:
		_set_status("Подключено к комнате.")

func _spawn_player_for(id: int) -> void:
	if players.has(id): return
	var p := Vector3(randf_range(-8,8),0,randf_range(4,12))
	_create_player(id,p,Color("#4d78a8"))
	_receive_player.rpc(id,p,0.0,Color("#4d78a8"))

func _create_player(id: int, pos: Vector3, tint: Color) -> void:
	if players.has(id): return
	var tank := _make_tank(tint)
	tank.name = "Player_%d" % id
	world_root.add_child(tank)
	tank.position = pos
	players[id] = {"node":tank,"position":pos,"rotation":0.0,"color":tint}
	if id == multiplayer.get_unique_id():
		camera.position = pos + Vector3(0,8,13)
		camera.look_at(pos + Vector3(0,1,0), Vector3.UP)

func _make_tank(tint: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4,0.8,3.4)
	body.mesh = bm
	body.position.y = 0.75
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	body.material_override = material
	root.add_child(body)
	for side in [-1,1]:
		var track := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.55,0.65,3.5)
		track.mesh = tm
		track.position = Vector3(side*1.35,0.55,0)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color("#252725")
		track.material_override = tmat
		root.add_child(track)
	var turret := Node3D.new()
	turret.position.y = 1.25
	root.add_child(turret)
	var top := MeshInstance3D.new()
	var topmesh := BoxMesh.new()
	topmesh.size = Vector3(1.5,0.55,1.6)
	top.mesh = topmesh
	top.material_override = material
	turret.add_child(top)
	var barrel := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.22,0.22,2.1)
	barrel.mesh = bar
	barrel.position.z = -1.2
	barrel.material_override = material
	turret.add_child(barrel)
	turret.name = "Turret"
	return root

func _touch_action(action: String, down: bool) -> void:
	if action == "fire":
		if down:
			_fire()
		return
	var input_action := "ui_up" if action == "forward" else "ui_down" if action == "back" else "ui_left" if action == "left" else "ui_right"
	if down:
		Input.action_press(input_action)
	else:
		Input.action_release(input_action)

func _process(delta: float) -> void:
	if not game_started: return
	local_shot_timer = maxf(0.0, local_shot_timer-delta)
	var id := multiplayer.get_unique_id()
	if not players.has(id): return
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"): move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"): move.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"): move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"): move.x += 1
	var tank: Node3D = players[id]["node"]
	if move.length() > 0:
		tank.rotate_y(-move.x * TURN_SPEED * delta)
		tank.translate(Vector3(0,0,move.y*TANK_SPEED*delta))
		tank.position.x = clampf(tank.position.x,-ARENA_SIZE/2,ARENA_SIZE/2)
		tank.position.z = clampf(tank.position.z,-ARENA_SIZE/2,ARENA_SIZE/2)
		players[id]["position"] = tank.position
		players[id]["rotation"] = tank.rotation.y
	if Input.is_key_pressed(KEY_SPACE): _fire()
	camera.position = camera.position.lerp(tank.position+Vector3(0,8,13).rotated(Vector3.UP,tank.rotation.y),delta*3.0)
	camera.look_at(tank.position+Vector3(0,1,0),Vector3.UP)
	last_sync += delta
	if last_sync > 0.06:
		last_sync = 0
		if multiplayer.is_server():
			_relay_player.rpc(id,tank.position,tank.rotation.y)
		else:
			_sync_player.rpc_id(1,tank.position,tank.rotation.y)
	if multiplayer.is_server():
		_update_enemies(delta)
	score_label.text = "Команда: %d   Волна: %d   Игроки: %d" % [score,wave,players.size()]

func _fire() -> void:
	if local_shot_timer > 0 or not players.has(multiplayer.get_unique_id()): return
	local_shot_timer = SHOT_COOLDOWN
	var tank: Node3D = players[multiplayer.get_unique_id()]["node"]
	var origin := tank.global_position + Vector3(0,1.2,0) + (-tank.global_transform.basis.z*2.0)
	var dir := -tank.global_transform.basis.z
	if multiplayer.is_server():
		_server_shot(origin,dir,multiplayer.get_unique_id())
	else:
		_request_shot.rpc_id(1,origin,dir)

@rpc("any_peer","call_remote","reliable")
func _request_shot(origin: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server(): return
	_server_shot(origin,dir,multiplayer.get_remote_sender_id())

func _server_shot(origin: Vector3, dir: Vector3, shooter: int) -> void:
	# Простая серверная проверка попадания по геометрии танка:
	# не требует CollisionShape и одинаково работает на всех клиентах.
	var best_id := -1
	var best_along := 46.0
	for eid in enemies.keys():
		var target_pos: Vector3 = enemies[eid]["node"].global_position + Vector3(0,1.0,0)
		var offset := target_pos - origin
		var along := offset.dot(dir.normalized())
		if along < 0.0 or along > 45.0:
			continue
		var closest := origin + dir.normalized() * along
		var distance := closest.distance_to(target_pos)
		if distance < 2.2 and along < best_along:
			best_along = along
			best_id = int(eid)
	if best_id > 0 and enemies.has(best_id):
		enemies[best_id]["hp"] -= 35
		if enemies[best_id]["hp"] <= 0:
			var n: Node = enemies[best_id]["node"]
			if is_instance_valid(n): n.queue_free()
			enemies.erase(best_id)
			score += 100
			_enemy_removed.rpc(best_id,score)
			if enemies.is_empty():
				wave += 1
				for i in range(mini(3+wave,8)): _spawn_enemy()
				_world_score.rpc(score,wave)
	_spawn_tracer.rpc(origin,origin+dir*3.0)

@rpc("any_peer","call_remote","unreliable")
func _sync_player(pos: Vector3, rot: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if players.has(sender):
		players[sender]["node"].position = pos
		players[sender]["node"].rotation.y = rot
		players[sender]["position"] = pos
		players[sender]["rotation"] = rot
		if multiplayer.is_server() and sender != 1:
			_relay_player.rpc(sender,pos,rot)

@rpc("authority","call_remote","unreliable")
func _relay_player(id: int,pos: Vector3,rot: float) -> void:
	if players.has(id):
		players[id]["node"].position = pos
		players[id]["node"].rotation.y = rot
		players[id]["position"] = pos
		players[id]["rotation"] = rot

@rpc("authority","call_remote","reliable")
func _receive_player(id: int,pos: Vector3,rot: float,tint: Color) -> void:
	_create_player(id,pos,tint)
	if players.has(id):
		players[id]["node"].rotation.y = rot

@rpc("any_peer","call_remote","reliable")
func _request_world() -> void:
	if multiplayer.is_server():
		var sender := multiplayer.get_remote_sender_id()
		for pid in players.keys():
			_receive_player.rpc_id(sender,int(pid),players[pid]["position"],players[pid]["rotation"],players[pid]["color"])
		_sync_world.rpc_id(sender,score,wave,_enemy_snapshot())

@rpc("authority","call_remote","reliable")
func _sync_world(new_score: int,new_wave: int,snapshot: Array) -> void:
	score = new_score
	wave = new_wave
	for item in snapshot:
		_receive_enemy(int(item[0]),item[1],int(item[2]))

func _spawn_enemy() -> void:
	var eid := next_enemy_id
	next_enemy_id += 1
	var pos := Vector3(randf_range(-28,28),0,randf_range(-28,-15))
	var enemy := _make_tank(Color("#9a5142"))
	enemy.name = "Enemy_%d" % eid
	world_root.add_child(enemy)
	enemy.position = pos
	enemy.set_meta("enemy_id",eid)
	enemies[eid] = {"node":enemy,"position":pos,"hp":70}
	_receive_enemy.rpc(eid,pos,70)

func _enemy_snapshot() -> Array:
	var result: Array = []
	for eid in enemies:
		result.append([eid,enemies[eid]["position"],enemies[eid]["hp"]])
	return result

@rpc("authority","call_remote","reliable")
func _receive_enemy(eid: int,pos: Vector3,hp: int) -> void:
	if enemies.has(eid):
		enemies[eid]["position"] = pos
		enemies[eid]["hp"] = hp
		return
	var enemy := _make_tank(Color("#9a5142"))
	enemy.name = "Enemy_%d" % eid
	world_root.add_child(enemy)
	enemy.position = pos
	enemy.set_meta("enemy_id",eid)
	enemies[eid] = {"node":enemy,"position":pos,"hp":hp}

func _update_enemies(delta: float) -> void:
	for eid in enemies.keys():
		var data: Dictionary = enemies[eid]
		var enemy: Node3D = data["node"]
		var closest: Node3D = null
		var best := INF
		for p in players.values():
			var candidate: Node3D = p["node"]
			var d := enemy.global_position.distance_squared_to(candidate.global_position)
			if d < best: best=d; closest=candidate
		if closest:
			var direction := closest.global_position-enemy.global_position
			direction.y = 0
			if direction.length() > 5:
				enemy.look_at(enemy.global_position+direction,Vector3.UP)
				enemy.translate(Vector3(0,0,-3.0*delta))
			data["position"] = enemy.position
			enemy.position.x = clampf(enemy.position.x,-30,30)
			if randi_range(0,100) == 0:
				_enemy_state.rpc(eid,enemy.position,enemy.rotation.y,int(data["hp"]))

@rpc("authority","call_remote","unreliable")
func _enemy_state(eid: int,pos: Vector3,rot: float,hp: int) -> void:
	if enemies.has(eid):
		enemies[eid]["node"].position = pos
		enemies[eid]["node"].rotation.y = rot
		enemies[eid]["hp"] = hp

@rpc("authority","call_remote","reliable")
func _enemy_removed(eid: int,new_score: int) -> void:
	if enemies.has(eid):
		enemies[eid]["node"].queue_free()
		enemies.erase(eid)
	score = new_score

@rpc("authority","call_remote","reliable")
func _world_score(new_score: int,new_wave: int) -> void:
	score = new_score
	wave = new_wave

@rpc("authority","call_remote","unreliable")
func _spawn_tracer(a: Vector3,b: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINES)
	line.surface_add_vertex(a)
	line.surface_add_vertex(b)
	line.surface_end()
	mesh.mesh = line
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffd27a")
	mesh.material_override = m
	world_root.add_child(mesh)
	get_tree().create_timer(0.12).timeout.connect(mesh.queue_free)

@rpc("authority","call_remote","reliable")
func _remove_player(id: int) -> void:
	if players.has(id):
		var node: Node = players[id]["node"]
		if is_instance_valid(node):
			node.queue_free()
		players.erase(id)
