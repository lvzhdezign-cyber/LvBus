extends Node3D

enum ScreenState { LOBBY, PLAYING, SETTINGS, STORY }

var state: ScreenState = ScreenState.LOBBY
var buses := [
	{"id": "city_12", "name": "LvzhCity 12M", "speed": 78.0, "price": 0},
	{"id": "inter_15", "name": "LvzhCoach 15M", "speed": 102.0, "price": 1500},
	{"id": "artic_18", "name": "LvzhArtic 18M", "speed": 90.0, "price": 3200},
]
var selected_bus := 0
var money := 0
var level := 1
var story_chapter := 1
var traffic_light_state := "GREEN" # GREEN, YELLOW, RED
var light_timer := 0.0

var settings := {
	"shadows": true,
	"traffic_density": 12,
	"master_volume": 0.8,
}

var bus_body: MeshInstance3D
var camera: Camera3D
var traffic_container: Node3D
var hud_label: Label
var speed := 0.0
var doors_open := false
var cabin_view := true

func _ready() -> void:
	_setup_environment()
	_setup_road_and_lights()
	_setup_bus()
	_setup_traffic()
	_setup_hud()
	_apply_settings()

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONEMAP_ACES
	env.glow_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 32, 0)
	sun.shadow_enabled = settings["shadows"]
	add_child(sun)

func _setup_road_and_lights() -> void:
	var road := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(24.0, 0.2, 2400.0)
	road.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.15, 0.18)
	mat.roughness = 0.65
	road.material_override = mat
	add_child(road)

func _setup_bus() -> void:
	bus_body = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(3.0, 3.2, 11.5)
	bus_body.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.42, 0.88)
	mat.metallic = 0.2
	mat.roughness = 0.35
	bus_body.material_override = mat
	bus_body.position = Vector3(4.5, 1.8, 0)
	add_child(bus_body)

	camera = Camera3D.new()
	camera.fov = 68.0
	bus_body.add_child(camera)
	_update_camera_mount()

func _setup_traffic() -> void:
	traffic_container = Node3D.new()
	add_child(traffic_container)
	for i in range(settings["traffic_density"]):
		var is_truck := (i % 3 == 0)
		var car := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.1, 4.0, 14.0) if is_truck else Vector3(2.2, 1.6, 4.8)
		car.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.85, 0.9) if is_truck else Color(0.82, 0.24, 0.22)
		car.material_override = mat
		car.position = Vector3(-4.5 if i % 2 == 0 else 10.5, mesh.size.y * 0.5, -80.0 - i * 95.0)
		car.set_meta("speed", 14.0 if is_truck else 22.0)
		traffic_container.add_child(car)

func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_label = Label.new()
	hud_label.position = Vector2(20, 20)
	layer.add_child(hud_label)

func _apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(max(settings["master_volume"], 0.001)))

func _update_camera_mount() -> void:
	if cabin_view:
		camera.position = Vector3(0.7, 1.1, -3.6)
		camera.rotation_degrees = Vector3(-4, 0, 0)
	else:
		camera.position = Vector3(0.0, 5.2, 14.0)
		camera.rotation_degrees = Vector3(-14, 0, 0)

func _process(delta: float) -> void:
	_update_traffic_light(delta)
	_handle_hotkeys()
	if state == ScreenState.PLAYING:
		_update_driving(delta)
		_update_traffic(delta)
	_render_hud_text()

func _update_traffic_light(delta: float) -> void:
	light_timer += delta
	var cycle := fmod(light_timer, 24.0)
	if cycle < 11.0:
		traffic_light_state = "GREEN"
	elif cycle < 14.0:
		traffic_light_state = "YELLOW"
	else:
		traffic_light_state = "RED"

func _handle_hotkeys() -> void:
	if Input.is_key_pressed(KEY_1) and state == ScreenState.LOBBY:
		selected_bus = (selected_bus + 1) % buses.size()
	if Input.is_key_pressed(KEY_ENTER) and state != ScreenState.PLAYING:
		state = ScreenState.PLAYING
	if Input.is_key_pressed(KEY_ESCAPE) and state == ScreenState.PLAYING:
		state = ScreenState.LOBBY
	if Input.is_key_pressed(KEY_F1):
		state = ScreenState.SETTINGS
	if Input.is_key_pressed(KEY_F2):
		state = ScreenState.STORY

func _update_driving(delta: float) -> void:
	var max_spd: float = buses[selected_bus]["speed"] / 3.6
	if Input.is_key_pressed(KEY_W) and not doors_open:
		speed = move_toward(speed, max_spd, 12.0 * delta)
	elif Input.is_key_pressed(KEY_S):
		speed = move_toward(speed, -8.0, 16.0 * delta)
	else:
		speed = move_toward(speed, 0.0, 6.0 * delta)

	if Input.is_key_pressed(KEY_SPACE):
		speed = move_toward(speed, 0.0, 32.0 * delta)

	var steer := 0.0
	if Input.is_key_pressed(KEY_A):
		steer += 1.0
	if Input.is_key_pressed(KEY_D):
		steer -= 1.0
	bus_body.rotate_y(steer * 0.7 * delta * sign(speed if abs(speed) > 0.5 else 1.0))
	bus_body.position -= bus_body.global_transform.basis.z * speed * delta
	bus_body.position.x = clamp(bus_body.position.x, -9.0, 9.0)

	if traffic_light_state == "RED" and abs(bus_body.position.z + 220.0) < 4.0 and abs(speed) > 5.0:
		money = max(0, money - 100)

func _update_traffic(delta: float) -> void:
	for child in traffic_container.get_children():
		var car := child as MeshInstance3D
		var spd: float = car.get_meta("speed")
		if traffic_light_state == "RED" and car.position.z < -210.0 and car.position.z > -250.0:
			continue
		car.position.z += spd * delta
		if car.position.z > 120.0:
			car.position.z = -900.0

func _render_hud_text() -> void:
	match state:
		ScreenState.LOBBY:
			hud_label.text = "LVBUS LOBBY | Автобус: %s | Баланс: %d грн | [1] Сменить | [Enter] В рейс | [F1] Настройки | [F2] Сюжет" % [
				buses[selected_bus]["name"], money
			]
		ScreenState.SETTINGS:
			hud_label.text = "НАСТРОЙКИ | Тени: %s | Трафик: %d | Звук: %.0f%% | [Enter] Назад" % [
				str(settings["shadows"]), settings["traffic_density"], settings["master_volume"] * 100.0
			]
		ScreenState.STORY:
			hud_label.text = "СЮЖЕТ (Глава %d) | Ночной экспресс через трассу с фурами | [Enter] В рейс" % story_chapter
		ScreenState.PLAYING:
			hud_label.text = "%.0f км/ч | Светофор: %s | Баланс: %d грн | [Esc] Лобби" % [
				abs(speed) * 3.6, traffic_light_state, money
			]
