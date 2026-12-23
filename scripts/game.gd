extends Node3D

enum ScreenState { LOBBY, PLAYING, SETTINGS, STORY, GARAGE }

const SAVE_PATH := "user://lvbus_save.cfg"

var state: ScreenState = ScreenState.LOBBY

var buses := [
	{"id": "city_12", "name": "LvzhCity 12M", "speed": 80.0, "price": 0, "color": Color(0.14, 0.45, 0.90)},
	{"id": "inter_15", "name": "LvzhCoach 15M", "speed": 108.0, "price": 1200, "color": Color(0.92, 0.72, 0.14)},
	{"id": "artic_18", "name": "LvzhArtic 18M", "speed": 96.0, "price": 2600, "color": Color(0.16, 0.72, 0.44)},
	{"id": "night_vip", "name": "LvzhAero VIP", "speed": 120.0, "price": 4500, "color": Color(0.78, 0.24, 0.32)},
]

var owned_buses := [true, false, false, false]
var selected_bus := 0
var money := 300
var reputation := 100
var level := 1
var story_chapter := 1
var stops_done := 0
var stops_target := 3

var weather_modes := ["DAY", "SUNSET", "NIGHT", "RAIN"]
var weather_idx := 0

var traffic_light_state := "GREEN"
var light_timer := 0.0
var fine_cooldown := 0.0
var key_cooldown := 0.0

var settings := {
	"shadows": false,
	"traffic_density": 14,
	"master_volume": 0.8,
}

var world_env: WorldEnvironment
var sun: DirectionalLight3D
var rain_particles: GPUParticles3D
var bus_root: Node3D
var bus_body: MeshInstance3D
var bus_mat: StandardMaterial3D
var door_mesh: MeshInstance3D
var headlight_l: SpotLight3D
var headlight_r: SpotLight3D
var blinker_l: MeshInstance3D
var blinker_r: MeshInstance3D
var camera: Camera3D
var traffic_container: Node3D
var stops_container: Node3D
var stop_positions := []
var stop_done := []
var hud_label: Label
var status_toast := "Добро пожаловать в LvBus"

var speed := 0.0
var doors_open := false
var headlights_on := true
var blinker_dir := 0
var cabin_view := true

func _ready() -> void:
	_load_save()
	_setup_environment()
	_setup_road_and_props()
	_setup_bus()
	_setup_traffic()
	_build_stops()
	_setup_hud()
	_apply_settings()
	_apply_weather()

func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	money = int(cfg.get_value("player", "money", 300))
	reputation = int(cfg.get_value("player", "reputation", 100))
	level = int(cfg.get_value("player", "level", 1))
	story_chapter = int(cfg.get_value("player", "story_chapter", 1))
	selected_bus = clampi(int(cfg.get_value("player", "selected_bus", 0)), 0, buses.size() - 1)
	var saved_owned = cfg.get_value("player", "owned_buses", owned_buses)
	if saved_owned is Array and saved_owned.size() == buses.size():
		for i in range(buses.size()):
			owned_buses[i] = bool(saved_owned[i])
	owned_buses[0] = true
	settings["traffic_density"] = clampi(int(cfg.get_value("settings", "traffic_density", 14)), 6, 24)
	settings["master_volume"] = clampf(float(cfg.get_value("settings", "master_volume", 0.8)), 0.0, 1.0)

func _save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "money", money)
	cfg.set_value("player", "reputation", reputation)
	cfg.set_value("player", "level", level)
	cfg.set_value("player", "story_chapter", story_chapter)
	cfg.set_value("player", "selected_bus", selected_bus)
	cfg.set_value("player", "owned_buses", owned_buses)
	cfg.set_value("settings", "traffic_density", settings["traffic_density"])
	cfg.set_value("settings", "master_volume", settings["master_volume"])
	cfg.save(SAVE_PATH)

func _setup_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.55, 0.68)
	env.fog_density = 0.0025

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36, 28, 0)
	sun.shadow_enabled = settings["shadows"]
	add_child(sun)

	rain_particles = GPUParticles3D.new()
	rain_particles.emitting = false
	rain_particles.amount = 450
	rain_particles.lifetime = 1.2
	var p_mat := ParticleProcessMaterial.new()
	p_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p_mat.emission_box_extents = Vector3(32, 1, 55)
	p_mat.gravity = Vector3(0, -38, 0)
	rain_particles.process_material = p_mat
	var drop := BoxMesh.new()
	drop.size = Vector3(0.05, 0.9, 0.05)
	rain_particles.draw_pass_1 = drop
	add_child(rain_particles)

func _setup_road_and_props() -> void:
	var ground := MeshInstance3D.new()
	var g_mesh := BoxMesh.new()
	g_mesh.size = Vector3(900, 0.4, 3200)
	ground.mesh = g_mesh
	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color(0.18, 0.30, 0.20)
	ground.material_override = g_mat
	ground.position = Vector3(0, -0.35, -1400)
	add_child(ground)

	var road := MeshInstance3D.new()
	var r_mesh := BoxMesh.new()
	r_mesh.size = Vector3(26.0, 0.16, 3200.0)
	road.mesh = r_mesh
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.13, 0.14, 0.17)
	r_mat.roughness = 0.55
	road.material_override = r_mat
	road.position = Vector3(0, -0.05, -1400)
	add_child(road)

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.92, 0.94, 0.96)
	line_mat.emission_enabled = true
	line_mat.emission = Color(0.6, 0.65, 0.7)

	for i in range(140):
		var z := -i * 22.0
		for lane_x in [-6.5, 0.0, 6.5]:
			var dash := MeshInstance3D.new()
			var d_mesh := BoxMesh.new()
			d_mesh.size = Vector3(0.28, 0.04, 7.5)
			dash.mesh = d_mesh
			dash.material_override = line_mat
			dash.position = Vector3(lane_x, 0.05, z)
			add_child(dash)

		if i % 4 == 0:
			for side_x in [-15.5, 15.5]:
				var pole := MeshInstance3D.new()
				var p_mesh := CylinderMesh.new()
				p_mesh.top_radius = 0.14
				p_mesh.bottom_radius = 0.18
				p_mesh.height = 8.0
				pole.mesh = p_mesh
				pole.position = Vector3(side_x, 4.0, z)
				add_child(pole)

				var lamp := OmniLight3D.new()
				lamp.position = Vector3(side_x * 0.82, 7.5, z)
				lamp.light_energy = 2.2
				lamp.omni_range = 24.0
				lamp.light_color = Color(1.0, 0.78, 0.45)
				add_child(lamp)

func _setup_bus() -> void:
	bus_root = Node3D.new()
	bus_root.position = Vector3(6.5, 0.0, 0.0)
	add_child(bus_root)

	bus_body = MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(3.1, 3.3, 12.0)
	bus_body.mesh = b_mesh
	bus_mat = StandardMaterial3D.new()
	bus_mat.albedo_color = buses[selected_bus]["color"]
	bus_mat.metallic = 0.25
	bus_mat.roughness = 0.32
	bus_body.material_override = bus_mat
	bus_body.position = Vector3(0, 1.9, 0)
	bus_root.add_child(bus_body)

	var glass := MeshInstance3D.new()
	var gl_mesh := BoxMesh.new()
	gl_mesh.size = Vector3(2.92, 1.0, 0.25)
	glass.mesh = gl_mesh
	var gl_mat := StandardMaterial3D.new()
	gl_mat.albedo_color = Color(0.55, 0.82, 0.96)
	gl_mat.emission_enabled = true
	gl_mat.emission = Color(0.12, 0.2, 0.3)
	glass.material_override = gl_mat
	glass.position = Vector3(0, 2.55, -5.98)
	bus_root.add_child(glass)

	door_mesh = MeshInstance3D.new()
	var d_mesh := BoxMesh.new()
	d_mesh.size = Vector3(0.25, 2.4, 1.8)
	door_mesh.mesh = d_mesh
	door_mesh.material_override = gl_mat
	door_mesh.position = Vector3(1.62, 1.65, 2.2)
	bus_root.add_child(door_mesh)

	blinker_l = _make_light_box(Color(1.0, 0.65, 0.05), Vector3(-1.1, 1.0, -6.08))
	blinker_r = _make_light_box(Color(1.0, 0.65, 0.05), Vector3(1.1, 1.0, -6.08))
	bus_root.add_child(blinker_l)
	bus_root.add_child(blinker_r)

	headlight_l = SpotLight3D.new()
	headlight_l.position = Vector3(-1.05, 1.15, -6.1)
	headlight_l.rotation_degrees = Vector3(-6, 0, 0)
	headlight_l.spot_range = 65.0
	headlight_l.spot_angle = 42.0
	headlight_l.light_energy = 5.5
	bus_root.add_child(headlight_l)

	headlight_r = SpotLight3D.new()
	headlight_r.position = Vector3(1.05, 1.15, -6.1)
	headlight_r.rotation_degrees = Vector3(-6, 0, 0)
	headlight_r.spot_range = 65.0
	headlight_r.spot_angle = 42.0
	headlight_r.light_energy = 5.5
	bus_root.add_child(headlight_r)

	camera = Camera3D.new()
	camera.fov = 68.0
	bus_root.add_child(camera)
	_update_camera_mount()

func _make_light_box(color: Color, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.45, 0.25, 0.15)
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.2
	m.material_override = mat
	m.position = pos
	return m

func _setup_traffic() -> void:
	traffic_container = Node3D.new()
	add_child(traffic_container)
	var count: int = settings["traffic_density"]
	for i in range(count):
		var is_truck := (i % 3 == 0)
		var car := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.2, 4.1, 15.0) if is_truck else Vector3(2.2, 1.6, 4.8)
		car.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.88, 0.90, 0.94) if is_truck else Color(0.84, 0.26, 0.24)
		car.material_override = mat
		var lane := -9.5 if i % 2 == 0 else -3.2
		car.position = Vector3(lane, mesh.size.y * 0.5, -90.0 - i * 115.0)
		car.set_meta("speed", 13.5 if is_truck else 23.0)
		car.set_meta("lane", lane)
		traffic_container.add_child(car)

func _build_stops() -> void:
	if stops_container != null:
		stops_container.queue_free()
	stops_container = Node3D.new()
	add_child(stops_container)
	stop_positions.clear()
	stop_done.clear()
	stops_done = 0
	stops_target = 2 + level

	for i in range(stops_target):
		var z := -160.0 - i * 260.0
		stop_positions.append(z)
		stop_done.append(false)

		var pad := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.8, 0.22, 14.0)
		pad.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.72, 0.12)
		mat.emission_enabled = true
		mat.emission = Color(0.65, 0.45, 0.05)
		pad.material_override = mat
		pad.position = Vector3(9.5, 0.12, z)
		pad.set_meta("index", i)
		stops_container.add_child(pad)

func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	layer.add_child(panel)
	hud_label = Label.new()
	hud_label.add_theme_font_size_override("font_size", 16)
	panel.add_child(hud_label)

func _apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(max(settings["master_volume"], 0.001)))
	if sun != null:
		sun.shadow_enabled = settings["shadows"]

func _apply_weather() -> void:
	var mode := weather_modes[weather_idx]
	var env := world_env.environment
	match mode:
		"DAY":
			sun.light_energy = 1.35
			sun.light_color = Color(1.0, 0.98, 0.92)
			env.fog_light_color = Color(0.56, 0.68, 0.80)
			env.fog_density = 0.0015
			rain_particles.emitting = false
		"SUNSET":
			sun.light_energy = 0.85
			sun.light_color = Color(1.0, 0.55, 0.32)
			env.fog_light_color = Color(0.75, 0.42, 0.34)
			env.fog_density = 0.003
			rain_particles.emitting = false
		"NIGHT":
			sun.light_energy = 0.12
			sun.light_color = Color(0.35, 0.48, 0.78)
			env.fog_light_color = Color(0.08, 0.11, 0.18)
			env.fog_density = 0.0045
			rain_particles.emitting = false
		"RAIN":
			sun.light_energy = 0.45
			sun.light_color = Color(0.68, 0.76, 0.86)
			env.fog_light_color = Color(0.32, 0.38, 0.46)
			env.fog_density = 0.007
			rain_particles.emitting = true

func _update_camera_mount() -> void:
	if cabin_view:
		camera.position = Vector3(0.75, 2.55, -3.9)
		camera.rotation_degrees = Vector3(-4, 0, 0)
	else:
		camera.position = Vector3(0.0, 6.2, 16.5)
		camera.rotation_degrees = Vector3(-14, 0, 0)

func _process(delta: float) -> void:
	key_cooldown = max(0.0, key_cooldown - delta)
	fine_cooldown = max(0.0, fine_cooldown - delta)
	light_timer += delta

	var cycle := fmod(light_timer, 24.0)
	if cycle < 11.0:
		traffic_light_state = "GREEN"
	elif cycle < 14.0:
		traffic_light_state = "YELLOW"
	else:
		traffic_light_state = "RED"

	_handle_hotkeys()
	_update_lights_visuals()

	if state == ScreenState.PLAYING:
		_update_driving(delta)
		_update_traffic(delta)
		_check_stops()

	rain_particles.global_position = bus_root.global_position + Vector3(0, 18, -12)
	_render_hud()

func _handle_hotkeys() -> void:
	if key_cooldown > 0.0:
		return

	if Input.is_key_pressed(KEY_1):
		state = ScreenState.LOBBY
		key_cooldown = 0.25
	elif Input.is_key_pressed(KEY_2):
		state = ScreenState.GARAGE
		key_cooldown = 0.25
	elif Input.is_key_pressed(KEY_3):
		state = ScreenState.STORY
		key_cooldown = 0.25
	elif Input.is_key_pressed(KEY_4):
		state = ScreenState.SETTINGS
		key_cooldown = 0.25
	elif Input.is_key_pressed(KEY_ENTER):
		if state == ScreenState.GARAGE:
			_buy_or_select_bus()
		else:
			state = ScreenState.PLAYING
			status_toast = "Рейс начат. Остановки: жёлтые зоны справа."
		key_cooldown = 0.25
	elif Input.is_key_pressed(KEY_ESCAPE):
		state = ScreenState.LOBBY
		key_cooldown = 0.25

	if state == ScreenState.GARAGE:
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			selected_bus = (selected_bus + 1) % buses.size()
			bus_mat.albedo_color = buses[selected_bus]["color"]
			key_cooldown = 0.2
		elif Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			selected_bus = (selected_bus - 1 + buses.size()) % buses.size()
			bus_mat.albedo_color = buses[selected_bus]["color"]
			key_cooldown = 0.2

	if state == ScreenState.SETTINGS:
		if Input.is_key_pressed(KEY_T):
			settings["traffic_density"] = 24 if settings["traffic_density"] < 20 else 12
			_save_game()
			status_toast = "Плотность трафика обновлена (перезапуск для пересчёта)."
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_V):
			settings["master_volume"] = 0.2 if settings["master_volume"] > 0.6 else 0.9
			_apply_settings()
			_save_game()
			key_cooldown = 0.25

	if state == ScreenState.PLAYING:
		if Input.is_key_pressed(KEY_E) and abs(speed) < 1.5:
			doors_open = !doors_open
			door_mesh.position.z = 3.2 if doors_open else 2.2
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_C):
			cabin_view = !cabin_view
			_update_camera_mount()
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_L):
			headlights_on = !headlights_on
			headlight_l.visible = headlights_on
			headlight_r.visible = headlights_on
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_Q):
			blinker_dir = -1 if blinker_dir != -1 else 0
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_R):
			blinker_dir = 1 if blinker_dir != 1 else 0
			key_cooldown = 0.25
		if Input.is_key_pressed(KEY_F):
			weather_idx = (weather_idx + 1) % weather_modes.size()
			_apply_weather()
			key_cooldown = 0.25

func _buy_or_select_bus() -> void:
	var bus := buses[selected_bus]
	if owned_buses[selected_bus]:
		status_toast = "Выбран автобус: %s" % bus["name"]
		_save_game()
		return
	var price: int = bus["price"]
	if money >= price:
		money -= price
		owned_buses[selected_bus] = true
		status_toast = "Куплен автобус: %s!" % bus["name"]
		_save_game()
	else:
		status_toast = "Не хватает денег на %s (нужно %d грн)" % [bus["name"], price]

func _update_lights_visuals() -> void:
	var blink_on := fmod(light_timer, 1.0) < 0.5
	var mat_l: StandardMaterial3D = blinker_l.material_override
	var mat_r: StandardMaterial3D = blinker_r.material_override
	mat_l.emission_energy_multiplier = 3.0 if (blink_on and blinker_dir == -1) else 0.15
	mat_r.emission_energy_multiplier = 3.0 if (blink_on and blinker_dir == 1) else 0.15

func _update_driving(delta: float) -> void:
	var max_spd: float = buses[selected_bus]["speed"] / 3.6
	if Input.is_key_pressed(KEY_W) and not doors_open:
		speed = move_toward(speed, max_spd, 14.0 * delta)
	elif Input.is_key_pressed(KEY_S):
		speed = move_toward(speed, -9.0, 18.0 * delta)
	else:
		speed = move_toward(speed, 0.0, 7.0 * delta)

	if Input.is_key_pressed(KEY_SPACE):
		speed = move_toward(speed, 0.0, 36.0 * delta)

	var steer := 0.0
	if Input.is_key_pressed(KEY_A):
		steer += 1.0
	if Input.is_key_pressed(KEY_D):
		steer -= 1.0
	bus_root.rotate_y(steer * 0.65 * delta * sign(speed if abs(speed) > 0.6 else 1.0))
	bus_root.position -= bus_root.global_transform.basis.z * speed * delta
	bus_root.position.x = clamp(bus_root.position.x, -11.0, 11.0)

	if traffic_light_state == "RED" and abs(bus_root.position.z + 240.0) < 5.0 and abs(speed) > 6.0 and fine_cooldown <= 0.0:
		money = max(0, money - 150)
		reputation = max(0, reputation - 10)
		fine_cooldown = 3.0
		status_toast = "Штраф -150 грн за проезд на красный!"

func _update_traffic(delta: float) -> void:
	for child in traffic_container.get_children():
		var car := child as MeshInstance3D
		var spd: float = car.get_meta("speed")
		if traffic_light_state == "RED" and car.position.z < -225.0 and car.position.z > -265.0:
			continue
		car.position.z += spd * delta
		if car.position.z > 140.0:
			car.position.z = -1200.0
		if bus_root.position.distance_to(car.position) < 6.2 and abs(speed) > 4.0 and fine_cooldown <= 0.0:
			speed *= 0.35
			money = max(0, money - 250)
			reputation = max(0, reputation - 15)
			fine_cooldown = 3.0
			status_toast = "ДТП! Штраф -250 грн"

func _check_stops() -> void:
	for i in range(stop_positions.size()):
		if stop_done[i]:
			continue
		var z: float = stop_positions[i]
		if abs(bus_root.position.z - z) < 9.5 and doors_open and abs(speed) < 0.8:
			stop_done[i] = true
			stops_done += 1
			var reward := 250 * level
			money += reward
			reputation = min(100, reputation + 5)
			status_toast = "Остановка пройдена! +%d грн" % reward
			_save_game()

			if stops_done >= stops_target:
				level += 1
				story_chapter += 1
				money += 500
				bus_root.position = Vector3(6.5, 0.0, 0.0)
				speed = 0.0
				doors_open = false
				door_mesh.position.z = 2.2
				_build_stops()
				_save_game()
				status_toast = "Уровень пройден! Бонус +500 грн, глава %d" % story_chapter

func _render_hud() -> void:
	var bus := buses[selected_bus]
	var owned_txt := "В ГАРАЖЕ" if owned_buses[selected_bus] else ("Цена: %d грн" % bus["price"])
	match state:
		ScreenState.LOBBY:
			hud_label.text = "LVBUS LOBBY | [Enter] В рейс | [2] Гараж | [3] Сюжет | [4] Настройки\nАвтобус: %s (%s) | Баланс: %d грн | Репутация: %d%%\n%s" % [
				bus["name"], owned_txt, money, reputation, status_toast
			]
		ScreenState.GARAGE:
			hud_label.text = "ГАРАЖ | [A/D] Выбор | [Enter] Купить/Выбрать | [1] Лобби\n%s | Макс. скорость: %.0f км/ч | %s | Баланс: %d грн\n%s" % [
				bus["name"], bus["speed"], owned_txt, money, status_toast
			]
		ScreenState.STORY:
			hud_label.text = "СЮЖЕТ — Глава %d | Трасса с фурами, ночные экспрессы и штрафы\nУровень: %d | Остановок: %d/%d | [Enter] Продолжить | [1] Лобби" % [
				story_chapter, level, stops_done, stops_target
			]
		ScreenState.SETTINGS:
			hud_label.text = "НАСТРОЙКИ | [T] Трафик: %d | [V] Звук: %.0f%% | [1] Лобби\n%s" % [
				settings["traffic_density"], settings["master_volume"] * 100.0, status_toast
			]
		ScreenState.PLAYING:
			var doors_txt := "ОТКР" if doors_open else "ЗАКР"
			var blink_txt := "ЛЕВО" if blinker_dir == -1 else ("ПРАВО" if blinker_dir == 1 else "ВЫКЛ")
			hud_label.text = "%.0f км/ч | %s | Двери: %s | Свет: %s | Поворот: %s | Погода: %s\nОстановки: %d/%d | Баланс: %d грн | [E] Двери [F] Погода [C] Камера [Esc] Лобби\n%s" % [
				abs(speed) * 3.6, traffic_light_state, doors_txt, "ВКЛ" if headlights_on else "ВЫКЛ",
				blink_txt, weather_modes[weather_idx], stops_done, stops_target, money, status_toast
			]
