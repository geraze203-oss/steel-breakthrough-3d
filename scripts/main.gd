extends Node3D

# Steel Breakthrough 3D — mobile third-person tank combat prototype.
const PLAYER_TANKS := [
    {"id":"is3","name":"ИС-3","cost":0,"hp":130,"speed":8.0,"damage":42,"reload":1.15,"kind":"is3"},
    {"id":"kv2","name":"КВ-2","cost":100,"hp":170,"speed":5.5,"damage":76,"reload":2.2,"kind":"kv2"},
    {"id":"smk","name":"СМК","cost":200,"hp":145,"speed":7.0,"damage":34,"reload":0.85,"kind":"smk"},
    {"id":"tg5","name":"ТГ-5","cost":300,"hp":150,"speed":7.5,"damage":39,"reload":1.0,"kind":"tg5"},
    {"id":"is7","name":"ИС-7","cost":500,"hp":190,"speed":9.0,"damage":55,"reload":1.25,"kind":"is7"}
]
const BOSSES := [
    {"name":"TIGER II","hp":400,"damage":15,"speed":2.0,"gold":50,"kind":"tiger","map":0},
    {"name":"JAGDTIGER","hp":700,"damage":22,"speed":1.5,"gold":100,"kind":"jagd","map":1},
    {"name":"STURMTIGER","hp":850,"damage":32,"speed":1.4,"gold":150,"kind":"sturm","map":2},
    {"name":"БРОНЕПОЕЗД","hp":1100,"damage":18,"speed":1.2,"gold":200,"kind":"train","map":3},
    {"name":"MAUS","hp":1300,"damage":24,"speed":1.5,"gold":250,"kind":"maus","map":4},
    {"name":"RATTE","hp":2200,"damage":30,"speed":0.9,"gold":400,"kind":"ratte","map":5}
]
const MAP_NAMES := ["Разрушенная деревня","Лесная высота","Промышленный район","Железнодорожный узел","Снежная равнина","Испытательный полигон"]
var save_data := {"gold":0,"owned":["is3"],"upgrades":{"armor":0,"damage":0,"reload":0},"completed":0}
var player_index := 0
var level_index := 0
var player: Node3D
var enemy: Node3D
var player_hp := 100.0
var enemy_hp := 100.0
var enemy_max_hp := 100.0
var fire_timer := 0.0
var enemy_timer := 2.0
var state := "hangar"
var move_axis := 0.0
var turn_axis := 0.0
var fire_held := false
var camera: Camera3D
var hud: CanvasLayer
var status_label: Label
var gold_label: Label
var player_bar: ProgressBar
var enemy_bar: ProgressBar
var arena_root: Node3D
var projectiles: Array[Dictionary] = []

func _ready() -> void:
    _load_save()
    _setup_camera()
    _setup_hud()
    _show_hangar()

func _process(delta: float) -> void:
    if state == "battle":
        _battle_tick(delta)
    _update_camera(delta)
    _update_hud()

func _load_save() -> void:
    var cfg := ConfigFile.new()
    if cfg.load("user://steel_breakthrough.cfg") == OK:
        save_data.gold = cfg.get_value("progress","gold",0)
        save_data.owned = cfg.get_value("progress","owned",["is3"])
        save_data.upgrades = cfg.get_value("progress","upgrades",{"armor":0,"damage":0,"reload":0})
        save_data.completed = cfg.get_value("progress","completed",0)

func _save() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("progress","gold",save_data.gold)
    cfg.set_value("progress","owned",save_data.owned)
    cfg.set_value("progress","upgrades",save_data.upgrades)
    cfg.set_value("progress","completed",save_data.completed)
    cfg.save("user://steel_breakthrough.cfg")

func _setup_camera() -> void:
    camera = Camera3D.new()
    camera.current = true
    camera.fov = 70
    add_child(camera)
    camera.position = Vector3(0, 9, 15)
    camera.look_at(Vector3.ZERO, Vector3.UP)

func _setup_hud() -> void:
    hud = CanvasLayer.new()
    add_child(hud)
    var panel := PanelContainer.new()
    panel.position = Vector2(18, 14)
    panel.custom_minimum_size = Vector2(360, 96)
    hud.add_child(panel)
    var vb := VBoxContainer.new()
    panel.add_child(vb)
    gold_label = Label.new()
    vb.add_child(gold_label)
    status_label = Label.new()
    status_label.text = "СТАЛЬНОЙ ПРОРЫВ 3D"
    vb.add_child(status_label)
    var bars := HBoxContainer.new()
    vb.add_child(bars)
    player_bar = ProgressBar.new()
    player_bar.custom_minimum_size = Vector2(150, 18)
    player_bar.max_value = 100
    bars.add_child(player_bar)
    enemy_bar = ProgressBar.new()
    enemy_bar.custom_minimum_size = Vector2(150, 18)
    enemy_bar.max_value = 100
    bars.add_child(enemy_bar)
    _make_button("◀", Vector2(24,-112), Vector2(76,76), func(): move_axis = -1.0, func(): _release_move(-1.0))
    _make_button("▶", Vector2(112,-112), Vector2(76,76), func(): move_axis = 1.0, func(): _release_move(1.0))
    _make_button("⟲", Vector2(210,-112), Vector2(76,76), func(): turn_axis = -1.0, func(): turn_axis = 0.0)
    _make_button("⟳", Vector2(298,-112), Vector2(76,76), func(): turn_axis = 1.0, func(): turn_axis = 0.0)
    _make_button("ОГОНЬ", Vector2(-190,-120), Vector2(150,92), func(): fire_held = true, func(): fire_held = false)

func _make_button(caption: String, offset: Vector2, size: Vector2, down: Callable, up: Callable) -> void:
    var b := Button.new()
    b.text = caption
    b.custom_minimum_size = size
    b.anchor_left = 0.0 if offset.x >= 0 else 1.0
    b.anchor_right = b.anchor_left
    b.anchor_top = 1.0
    b.anchor_bottom = 1.0
    b.position = offset
    b.add_theme_font_size_override("font_size", 22)
    hud.add_child(b)
    b.button_down.connect(down)
    b.button_up.connect(up)

func _update_hud() -> void:
    gold_label.text = "ЗОЛОТО: %d" % int(save_data.gold)
    if state == "battle":
        status_label.text = "%s  |  %s" % [BOSSES[level_index].name, MAP_NAMES[level_index]]
        player_bar.value = player_hp
        enemy_bar.max_value = enemy_max_hp
        enemy_bar.value = enemy_hp
    else:
        player_bar.value = 100
        enemy_bar.value = 0

func _clear_world() -> void:
    if arena_root and is_instance_valid(arena_root):
        arena_root.queue_free()
    arena_root = Node3D.new()
    arena_root.name = "Battlefield"
    add_child(arena_root)
    projectiles.clear()

func _show_hangar() -> void:
    state = "hangar"
    _clear_world()
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    e.sky = Sky.new()
    e.sky.sky_material = ProceduralSkyMaterial.new()
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.48,0.52,0.55)
    e.ambient_light_energy = 0.8
    env.environment = e
    arena_root.add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-48,-35,0)
    light.light_energy = 1.5
    arena_root.add_child(light)
    _ground(Color(0.22,0.27,0.20))
    player = _build_tank(PLAYER_TANKS[player_index].kind, true)
    arena_root.add_child(player)
    player.position = Vector3(0,0,0)
    camera.position = Vector3(0,7,13)
    camera.look_at(Vector3(0,1,0))
    _show_menu_panel()

func _show_menu_panel() -> void:
    var old := hud.get_node_or_null("MenuPanel")
    if old: old.queue_free()
    var panel := PanelContainer.new()
    panel.name = "MenuPanel"
    panel.anchor_left = 0.5
    panel.anchor_right = 0.5
    panel.anchor_top = 0.5
    panel.anchor_bottom = 0.5
    panel.position = Vector2(-230,-170)
    panel.custom_minimum_size = Vector2(460,340)
    hud.add_child(panel)
    var v := VBoxContainer.new()
    panel.add_child(v)
    var title := Label.new()
    title.text = "СТАЛЬНОЙ ПРОРЫВ"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size",28)
    v.add_child(title)
    var tank_label := Label.new()
    tank_label.text = "Танк: %s" % PLAYER_TANKS[player_index].name
    tank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(tank_label)
    var pick := OptionButton.new()
    for i in PLAYER_TANKS.size():
        var t: Dictionary = PLAYER_TANKS[i]
        pick.add_item("%s — %s золота" % [t.name, str(t.cost)], i)
        pick.set_item_disabled(i, not (save_data.owned as Array).has(t.id) and save_data.gold < t.cost)
    pick.select(player_index)
    pick.item_selected.connect(func(i): 
        var t: Dictionary = PLAYER_TANKS[i]
        if not (save_data.owned as Array).has(t.id):
            if save_data.gold >= t.cost:
                save_data.gold -= t.cost
                save_data.owned.append(t.id)
                _save()
        if (save_data.owned as Array).has(t.id):
            player_index = i
            tank_label.text = "Танк: %s" % t.name
            _show_hangar_preview()
    )
    v.add_child(pick)
    var level_pick := OptionButton.new()
    for i in BOSSES.size():
        level_pick.add_item("%d. %s — %s" % [i+1, BOSSES[i].name, MAP_NAMES[i]], i)
        level_pick.set_item_disabled(i, i > int(save_data.completed))
    level_pick.select(min(level_index, int(save_data.completed)))
    level_pick.item_selected.connect(func(i): level_index = i)
    v.add_child(level_pick)
    var upgrades := HBoxContainer.new()
    v.add_child(upgrades)
    for key in ["armor","damage","reload"]:
        var b := Button.new()
        b.text = "%s %d/5" % [{"armor":"Броня","damage":"Урон","reload":"Перезарядка"}[key], int(save_data.upgrades[key])]
        b.pressed.connect(func():
            var rank := int(save_data.upgrades[key])
            var cost := 50 * (rank + 1)
            if rank < 5 and save_data.gold >= cost:
                save_data.gold -= cost
                save_data.upgrades[key] = rank + 1
                _save()
                _show_menu_panel()
        )
        upgrades.add_child(b)
    var start := Button.new()
    start.text = "⚔ В БОЙ!"
    start.custom_minimum_size.y = 52
    start.pressed.connect(_start_battle)
    v.add_child(start)
    var hint := Label.new()
    hint.text = "Побеждай боссов, зарабатывай золото и открывай технику."
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    v.add_child(hint)

func _show_hangar_preview() -> void:
    if player and is_instance_valid(player):
        player.queue_free()
    player = _build_tank(PLAYER_TANKS[player_index].kind, true)
    arena_root.add_child(player)

func _start_battle() -> void:
    var menu := hud.get_node_or_null("MenuPanel")
    if menu: menu.queue_free()
    _clear_world()
    state = "battle"
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    env.sky.sky_material = ProceduralSkyMaterial.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.5,0.52,0.55)
    env.ambient_light_energy = 0.75
    world_env.environment = env
    arena_root.add_child(world_env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-50,-25,0)
    sun.light_energy = 1.45
    arena_root.add_child(sun)
    _build_map(level_index)
    player = _build_tank(PLAYER_TANKS[player_index].kind, true)
    arena_root.add_child(player)
    player.position = Vector3(-8,0,0)
    enemy = _build_tank(BOSSES[level_index].kind, false)
    arena_root.add_child(enemy)
    enemy.position = Vector3(8,0,0)
    player_hp = float(PLAYER_TANKS[player_index].hp)
    player_hp += float(save_data.upgrades.armor) * 12.0
    enemy_max_hp = float(BOSSES[level_index].hp)
    enemy_hp = enemy_max_hp
    fire_timer = 0.3
    enemy_timer = 2.0
    camera.position = Vector3(0,8,15)

func _build_map(index: int) -> void:
    var colors := [Color("#77715e"),Color("#3f5940"),Color("#55585a"),Color("#6a6256"),Color("#b9c3c8"),Color("#88745a")]
    _ground(colors[index])
    # Different skyline, cover silhouettes and terrain dressing per campaign mission.
    for i in 18:
        var x := float(i % 6) * 5.0 - 12.5
        var z := -float(i / 6) * 5.0 - 8.0
        if index == 0:
            _box(arena_root, Vector3(x,1.2,z), Vector3(2.4,2.4,2.2), Color("#75675a"))
            _roof(arena_root, Vector3(x,2.5,z), Color("#51443d"))
        elif index == 1:
            _tree(Vector3(x,0,z), 1.0 + float(i%3)*0.2)
        elif index == 2:
            _box(arena_root, Vector3(x,2,z), Vector3(3.0,4.0,2.5), Color("#55585b"))
            _box(arena_root, Vector3(x,4.2,z), Vector3(3.3,0.35,2.8), Color("#8a5939"))
        elif index == 3:
            _box(arena_root, Vector3(x,0.3,z), Vector3(4.0,0.3,0.25), Color("#292929"))
            _box(arena_root, Vector3(x,0.45,z+0.7), Vector3(4.0,0.15,0.12), Color("#a7a7a7"))
        elif index == 4:
            _tree(Vector3(x,0,z), 0.55, true)
            _box(arena_root, Vector3(x,0.2,z), Vector3(2.0,0.4,2.0), Color("#dfe5e7"))
        else:
            _box(arena_root, Vector3(x,0.4,z), Vector3(2.5,0.8,2.5), Color("#66513b"))
    for j in 10:
        var px := -14.0 + float(j)*3.1
        _box(arena_root, Vector3(px,0.2,9), Vector3(2.0,0.4,1.5), Color("#5d5141"))

func _ground(color: Color) -> void:
    var mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(52,52)
    mesh.mesh = plane
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 1.0
    mesh.material_override = mat
    mesh.position.y = -0.12
    arena_root.add_child(mesh)

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rotation: Vector3 = Vector3.ZERO) -> void:
    var m := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    m.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.92
    m.material_override = mat
    m.position = pos
    m.rotation_degrees = rotation
    parent.add_child(m)

func _roof(parent: Node3D, pos: Vector3, color: Color) -> void:
    _box(parent,pos,Vector3(2.8,0.35,2.6),color)

func _tree(pos: Vector3, scale_value: float, snow: bool = false) -> void:
    var trunk := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.18 * scale_value
    cyl.bottom_radius = 0.28 * scale_value
    cyl.height = 2.0 * scale_value
    trunk.mesh = cyl
    trunk.position = pos + Vector3(0,scale_value,0)
    trunk.material_override = _material(Color("#51402c"))
    arena_root.add_child(trunk)
    for k in 3:
        var crown := MeshInstance3D.new()
        var cone := CylinderMesh.new()
        cone.top_radius = 0.0
        cone.bottom_radius = (1.1 - float(k)*0.2) * scale_value
        cone.height = 1.7 * scale_value
        crown.mesh = cone
        crown.position = pos + Vector3(0,(2.0 + float(k)*0.8)*scale_value,0)
        crown.material_override = _material(Color("#dce3e5") if snow else Color("#294b2e"))
        arena_root.add_child(crown)

func _material(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = 0.72
    m.metallic = metallic
    return m

func _build_tank(kind: String, is_player: bool) -> Node3D:
    var root := Node3D.new()
    root.name = kind.to_upper()
    var green := Color("#526b3a") if is_player else Color("#8a8060")
    var dark := Color("#202322")
    var track_mat := _material(dark,0.25)
    var wheel_mat := _material(Color("#4b4d43"),0.25)
    var hull_mat := _material(green,0.18)
    var steel := _material(Color("#777d79"),0.55)
    var hull_len := 4.8
    var hull_w := 2.7
    var turret_scale := 1.0
    var barrel_len := 3.2
    var wheel_count := 7
    if kind in ["kv2","sturm"]:
        hull_len = 5.0
        turret_scale = 1.3 if kind == "kv2" else 0.8
        barrel_len = 2.5 if kind == "sturm" else 2.7
    elif kind in ["smk","train"]:
        hull_len = 5.8
        wheel_count = 8
    elif kind in ["tg5","jagd"]:
        hull_len = 5.3
        turret_scale = 0.9
    elif kind in ["is7","maus"]:
        hull_len = 5.5
        hull_w = 3.1
        barrel_len = 4.0
        wheel_count = 8
    elif kind == "ratte":
        hull_len = 8.0
        hull_w = 4.2
        turret_scale = 1.5
        barrel_len = 5.0
        wheel_count = 11
    # Twin track belts, individual road wheels and track links.
    for side in [-1,1]:
        _box(root,Vector3(0,0.52,side*hull_w*0.43),Vector3(hull_len,0.72,0.48),track_mat.albedo_color)
        for i in wheel_count:
            var x: float = -hull_len*0.42 + float(i)*hull_len*0.84/max(1,wheel_count-1)
            _cylinder(root,Vector3(x,0.52,side*(hull_w*0.43+0.02)),0.34 if kind != "ratte" else 0.48,0.22,wheel_mat,Vector3(90,0,0))
        for link in 18:
            var x2 := -hull_len*0.48 + float(link)*hull_len*0.96/17.0
            _box(root,Vector3(x2,0.92,side*hull_w*0.43),Vector3(0.16,0.08,0.5),Color("#77766b"))
    # Main hull and upper glacis.
    _box(root,Vector3(0,1.05,0),Vector3(hull_len*0.88,0.95,hull_w*0.78),hull_mat.albedo_color)
    _box(root,Vector3(-0.15,1.55,0),Vector3(hull_len*0.70,0.52,hull_w*0.68),green.lightened(0.08))
    # Nose armor plate.
    _box(root,Vector3(hull_len*0.38,1.36,0),Vector3(0.55,0.78,hull_w*0.72),green.darkened(0.08),Vector3(0,0,-12))
    # Turret ring and turret body vary by vehicle class.
    _cylinder(root,Vector3(-0.1,1.86,0),0.95*turret_scale,0.22,hull_mat,Vector3.ZERO)
    if kind == "kv2":
        _box(root,Vector3(-0.2,2.35,0),Vector3(1.9,1.25,1.8),green.lightened(0.1))
    elif kind in ["jagd","sturm"]:
        _box(root,Vector3(0.15,2.12,0),Vector3(2.7,0.95,2.0),green.lightened(0.05))
        _box(root,Vector3(1.35,2.15,0),Vector3(0.6,0.85,1.7),green)
    elif kind == "ratte":
        _cylinder(root,Vector3(-0.4,2.4,0),1.6,0.95,hull_mat,Vector3.ZERO)
        _cylinder(root,Vector3(-0.4,2.4,0),1.0,1.0,steel,Vector3.ZERO)
    elif kind == "train":
        _box(root,Vector3(0,2.0,0),Vector3(2.3,1.0,2.3),Color("#555c61"))
        _box(root,Vector3(-2.0,1.65,0),Vector3(1.4,0.5,2.3),Color("#353a3d"))
        _box(root,Vector3(2.0,1.65,0),Vector3(1.4,0.5,2.3),Color("#353a3d"))
    else:
        _cylinder(root,Vector3(-0.15,2.15,0),1.0*turret_scale,0.75,hull_mat,Vector3.ZERO)
        _box(root,Vector3(-0.15,2.15,0),Vector3(1.6*turret_scale,0.62,1.65*turret_scale),green.lightened(0.04))
    # Gun mantlet and long cannon. Boss Sturmtiger uses a chunky mortar.
    _cylinder(root,Vector3(0.9,2.2,0),0.34 if kind!="sturm" else 0.55,0.55,steel,Vector3(0,0,90))
    _box(root,Vector3(1.85+barrel_len*0.5,2.2,0),Vector3(barrel_len,0.18 if kind!="sturm" else 0.55,0.18 if kind!="sturm" else 0.55),steel.albedo_color)
    # Hatches, lamps and rear fuel drums.
    for side in [-1,1]:
        _cylinder(root,Vector3(-hull_len*0.30,1.84,side*0.48),0.22,0.10,steel,Vector3.ZERO)
        _cylinder(root,Vector3(hull_len*0.34,1.45,side*0.86),0.13,0.12,_material(Color("#d7c58a")),Vector3(90,0,0))
    if kind == "tiger":
        for i in 5:
            _box(root,Vector3(-1.5+float(i)*0.55,1.64,1.12),Vector3(0.12,0.7,0.12),Color("#25251e"))
    root.scale = Vector3.ONE * (1.3 if kind=="ratte" else 1.0)
    return root

func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, rotation: Vector3) -> void:
    var mesh := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = radius
    cyl.bottom_radius = radius
    cyl.height = height
    mesh.mesh = cyl
    mesh.material_override = mat
    mesh.position = pos
    mesh.rotation_degrees = rotation
    parent.add_child(mesh)

func _battle_tick(delta: float) -> void:
    if not player or not enemy: return
    var spec: Dictionary = PLAYER_TANKS[player_index]
    player.translate(Vector3(0,0,-move_axis * float(spec.speed) * delta))
    player.rotate_y(turn_axis * 1.2 * delta)
    fire_timer -= delta
    if fire_held and fire_timer <= 0.0:
        _fire_player()
        fire_timer = max(0.28,float(spec.reload) * (1.0 - float(save_data.upgrades.reload)*0.08))
    enemy_timer -= delta
    if enemy_timer <= 0.0:
        enemy_timer = 2.5
        _fire_enemy()
    # Walk backwards so removing a shell never skips the next array entry.
    for i in range(projectiles.size() - 1, -1, -1):
        var shell_data: Dictionary = projectiles[i]
        var shell_node: Node3D = shell_data.node
        shell_node.position += shell_data.velocity * delta
        shell_data.life = float(shell_data.life) - delta
        var remove_shell := false
        if float(shell_data.life) <= 0.0:
            remove_shell = true
        elif shell_data.target == "enemy" and shell_node.global_position.distance_to(enemy.global_position) < 3.5:
            enemy_hp -= float(shell_data.damage)
            remove_shell = true
        elif shell_data.target == "player" and shell_node.global_position.distance_to(player.global_position) < 3.5:
            player_hp -= float(shell_data.damage) * (1.0 - float(save_data.upgrades.armor)*0.1)
            remove_shell = true
        if remove_shell:
            shell_node.queue_free()
            projectiles.remove_at(i)
        else:
            projectiles[i] = shell_data
    enemy.look_at(Vector3(player.position.x,enemy.position.y,player.position.z),Vector3.UP)
    enemy.position.z = move_toward(enemy.position.z, 0.0, float(BOSSES[level_index].speed)*delta*0.2)
    if enemy_hp <= 0:
        _win_battle()
    elif player_hp <= 0:
        _end_battle(false)

func _fire_player() -> void:
    var origin := player.global_position + Vector3(0,2.0,-2.5).rotated(Vector3.UP,player.rotation.y)
    var direction := (enemy.global_position + Vector3(0,1.5,0) - origin).normalized()
    _spawn_shell(origin,direction,"enemy",float(PLAYER_TANKS[player_index].damage) * (1.0 + float(save_data.upgrades.damage)*0.15))

func _fire_enemy() -> void:
    var origin := enemy.global_position + Vector3(0,2.0,2.2)
    var direction := (player.global_position + Vector3(0,1.0,0) - origin).normalized()
    _spawn_shell(origin,direction,"player",float(BOSSES[level_index].damage))

func _spawn_shell(pos: Vector3, direction: Vector3, target: String, damage: float) -> void:
    var shell := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.22
    sphere.height = 0.44
    shell.mesh = sphere
    shell.material_override = _material(Color("#ffb13b") if target=="enemy" else Color("#d8e0e5"),0.4)
    arena_root.add_child(shell)
    shell.global_position = pos
    projectiles.append({"node":shell,"velocity":direction*28.0,"target":target,"damage":damage,"life":3.0})

func _win_battle() -> void:
    state = "win"
    save_data.gold += int(BOSSES[level_index].gold)
    save_data.completed = max(int(save_data.completed),level_index+1)
    _save()
    _show_result(true)

func _end_battle(won: bool) -> void:
    state = "result"
    _show_result(won)

func _show_result(won: bool) -> void:
    var panel := hud.get_node_or_null("ResultPanel")
    if panel: panel.queue_free()
    var box := PanelContainer.new()
    box.name = "ResultPanel"
    box.anchor_left = 0.5
    box.anchor_right = 0.5
    box.anchor_top = 0.5
    box.anchor_bottom = 0.5
    box.position = Vector2(-180,-90)
    box.custom_minimum_size = Vector2(360,180)
    hud.add_child(box)
    var v := VBoxContainer.new()
    box.add_child(v)
    var label := Label.new()
    label.text = ("ПОБЕДА! +%d золота" % BOSSES[level_index].gold) if won else "ТАНК УНИЧТОЖЕН"
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    v.add_child(label)
    var again := Button.new()
    again.text = "Следующий бой" if won and level_index < BOSSES.size()-1 else "В ангар"
    again.pressed.connect(func():
        box.queue_free()
        if won and level_index < BOSSES.size()-1:
            level_index += 1
            _start_battle()
        else:
            _show_hangar()
    )
    v.add_child(again)
    var retry := Button.new()
    retry.text = "Повторить"
    retry.pressed.connect(func():
        box.queue_free()
        _start_battle()
    )
    v.add_child(retry)

func _update_camera(delta: float) -> void:
    if player and is_instance_valid(player) and state == "battle":
        var target := player.global_position + Vector3(0,7,13).rotated(Vector3.UP,player.rotation.y)
        camera.global_position = camera.global_position.lerp(target,delta*3.0)
        camera.look_at(player.global_position + Vector3(0,1.2,-4),Vector3.UP)

func _release_move(axis: float) -> void:
    if is_equal_approx(move_axis,axis):
        move_axis = 0.0
