extends Node3D

const CAR_SCRIPT = preload("res://scripts/car_controller.gd")
const TRACK_RADIUS_X: float = 105.0
const TRACK_RADIUS_Z: float = 72.0
const ROAD_WIDTH: float = 13.0
const TRACK_SEGMENTS: int = 220

var car: RigidBody3D
var camera: Camera3D
var speed_label: Label
var throttle_value: float = 0.0
var steering_value: float = 0.0
var brake_value: float = 0.0
var steering_left: bool = false
var steering_right: bool = false

func _ready() -> void:
	_build_environment()
	_build_ground()
	_build_track()
	_build_scenery()
	_spawn_car()
	_build_camera()
	_build_hud()

func _process(delta: float) -> void:
	if is_instance_valid(car):
		var target := car.global_position + car.global_transform.basis.z * 13.0 + Vector3.UP * 6.2
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 3.2, 0.0, 1.0))
		camera.look_at(car.global_position + Vector3.UP * 1.1, Vector3.UP)
		var speed_kmh := int(round(car.linear_velocity.length() * 3.6))
		speed_label.text = "%03d KM/H" % speed_kmh
		var steer := 0.0
		if steering_left:
			steer -= 1.0
		if steering_right:
			steer += 1.0
		car.set_drive_input(throttle_value, steer, brake_value)

func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.12, 0.28, 0.48)
	sky_material.sky_horizon_color = Color(0.72, 0.82, 0.9)
	sky_material.ground_bottom_color = Color(0.12, 0.16, 0.13)
	sky_material.ground_horizon_color = Color(0.55, 0.62, 0.57)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.66, 0.72, 0.82)
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.glow_enabled = true
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(650.0, 650.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.29, 0.13)
	mat.roughness = 1.0
	ground.material_override = mat
	ground.position.y = -0.35
	add_child(ground)

func _track_point(t: float) -> Vector3:
	var angle := t * TAU
	var height := 1.3 + sin(angle * 3.0) * 1.15 + sin(angle * 7.0) * 0.32
	return Vector3(TRACK_RADIUS_X * cos(angle), height, -TRACK_RADIUS_Z * sin(angle))

func _track_side(t: float) -> Vector3:
	var tangent := (_track_point(t + 0.001) - _track_point(t - 0.001)).normalized()
	return tangent.cross(Vector3.UP).normalized()

func _build_track() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(TRACK_SEGMENTS):
		var t0 := float(i) / float(TRACK_SEGMENTS)
		var t1 := float(i + 1) / float(TRACK_SEGMENTS)
		var c0 := _track_point(t0)
		var c1 := _track_point(t1)
		var s0 := _track_side(t0) * ROAD_WIDTH * 0.5
		var s1 := _track_side(t1) * ROAD_WIDTH * 0.5
		var left0 := c0 + s0
		var right0 := c0 - s0
		var left1 := c1 + s1
		var right1 := c1 - s1
		_add_road_triangle(surface, left0, right0, left1)
		_add_road_triangle(surface, right0, right1, left1)
	var road_mesh := surface.commit()
	var road_material := StandardMaterial3D.new()
	road_material.albedo_color = Color(0.105, 0.115, 0.125)
	road_material.roughness = 0.92
	road_mesh.surface_set_material(0, road_material)
	var road_body := StaticBody3D.new()
	road_body.name = "RaceTrack"
	var road_instance := MeshInstance3D.new()
	road_instance.mesh = road_mesh
	road_body.add_child(road_instance)
	# Colisao segmentada: mais robusta que uma unica malha concava
	# para o RigidBody3D do carro, inclusive em curvas e mudancas de altura.
	for i in range(TRACK_SEGMENTS):
		var t0 := float(i) / float(TRACK_SEGMENTS)
		var t1 := float(i + 1) / float(TRACK_SEGMENTS)
		var p0 := _track_point(t0)
		var p1 := _track_point(t1)
		var midpoint := (p0 + p1) * 0.5
		var tangent := (p1 - p0).normalized()
		var road_collision := CollisionShape3D.new()
		var collision_box := BoxShape3D.new()
		collision_box.size = Vector3(ROAD_WIDTH, 0.5, p0.distance_to(p1) * 1.3)
		road_collision.shape = collision_box
		road_collision.position = midpoint - Vector3.UP * 0.22
		road_collision.look_at(midpoint + tangent, Vector3.UP)
		road_body.add_child(road_collision)
	add_child(road_body)

	_add_track_markings()
	_add_barriers()

func _add_road_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y < 0.0:
		var swap := b
		b = c
		c = swap
	surface.set_normal(Vector3.UP)
	surface.set_uv(Vector2(0, 0))
	surface.add_vertex(a)
	surface.set_normal(Vector3.UP)
	surface.set_uv(Vector2(1, 0))
	surface.add_vertex(b)
	surface.set_normal(Vector3.UP)
	surface.set_uv(Vector2(0, 1))
	surface.add_vertex(c)

func _add_track_markings() -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.88, 0.87, 0.72)
	line_mat.roughness = 0.85
	for i in range(0, TRACK_SEGMENTS, 5):
		var t0 := float(i) / float(TRACK_SEGMENTS)
		var t1 := float(i + 2) / float(TRACK_SEGMENTS)
		var p0 := _track_point(t0) + Vector3.UP * 0.035
		var p1 := _track_point(t1) + Vector3.UP * 0.035
		var mid := (p0 + p1) * 0.5
		var length := p0.distance_to(p1)
		var stripe := MeshInstance3D.new()
		var stripe_mesh := BoxMesh.new()
		stripe_mesh.size = Vector3(0.16, 0.035, length)
		stripe.mesh = stripe_mesh
		stripe.position = mid
		stripe.look_at(p1, Vector3.UP)
		stripe.material_override = line_mat
		add_child(stripe)

func _add_barriers() -> void:
	var barrier_mat := StandardMaterial3D.new()
	barrier_mat.albedo_color = Color(0.78, 0.79, 0.8)
	barrier_mat.metallic = 0.35
	barrier_mat.roughness = 0.55
	for i in range(TRACK_SEGMENTS):
		var t := float(i) / float(TRACK_SEGMENTS)
		var center := _track_point(t)
		var side := _track_side(t)
		for direction in [-1.0, 1.0]:
			var rail := MeshInstance3D.new()
			var rail_mesh := BoxMesh.new()
			rail_mesh.size = Vector3(0.34, 0.72, 3.1)
			rail.mesh = rail_mesh
			rail.position = center + side * direction * (ROAD_WIDTH * 0.5 + 1.25) + Vector3.UP * 0.62
			rail.look_at(rail.position + (_track_point(t + 0.002) - center), Vector3.UP)
			rail.material_override = barrier_mat
			add_child(rail)

func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12032026
	for i in range(115):
		var angle := rng.randf_range(0.0, TAU)
		var radius_x := rng.randf_range(125.0, 245.0)
		var radius_z := rng.randf_range(91.0, 205.0)
		var pos := Vector3(cos(angle) * radius_x, 0.0, -sin(angle) * radius_z)
		_add_tree(pos, rng.randf_range(0.75, 1.65), rng)
	for i in range(18):
		var angle := rng.randf_range(0.0, TAU)
		var pos := Vector3(cos(angle) * rng.randf_range(205.0, 280.0), 0.0, -sin(angle) * rng.randf_range(155.0, 235.0))
		_add_mountain(pos, rng.randf_range(18.0, 38.0), rng.randf_range(28.0, 58.0))

func _add_tree(pos: Vector3, scale_value: float, rng: RandomNumberGenerator) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22 * scale_value
	trunk_mesh.bottom_radius = 0.34 * scale_value
	trunk_mesh.height = 3.2 * scale_value
	trunk.mesh = trunk_mesh
	trunk.position = pos + Vector3.UP * 1.6 * scale_value
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.22, 0.12, 0.07)
	trunk.material_override = bark
	add_child(trunk)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.9 * scale_value
	crown_mesh.height = 4.0 * scale_value
	crown.mesh = crown_mesh
	crown.position = pos + Vector3.UP * 4.1 * scale_value
	var leaves := StandardMaterial3D.new()
	leaves.albedo_color = Color(rng.randf_range(0.045, 0.09), rng.randf_range(0.2, 0.34), rng.randf_range(0.055, 0.11))
	leaves.roughness = 1.0
	crown.material_override = leaves
	add_child(crown)

func _add_mountain(pos: Vector3, radius: float, height: float) -> void:
	var mountain := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.12
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 7
	mountain.mesh = mesh
	mountain.position = pos + Vector3.UP * height * 0.5 - Vector3.UP * 1.0
	mountain.rotation.y = randf() * TAU
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.31, 0.29)
	mat.roughness = 1.0
	mountain.material_override = mat
	add_child(mountain)

func _spawn_car() -> void:
	car = CAR_SCRIPT.new()
	car.name = "PlayerCar"
	car.position = _track_point(0.0) + Vector3.UP * 0.52
	car.rotation.y = 0.0
	add_child(car)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 72.0
	camera.near = 0.1
	camera.far = 650.0
	camera.position = car.global_position + Vector3(0, 6, 13)
	add_child(camera)
	camera.look_at(car.global_position, Vector3.UP)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	speed_label = Label.new()
	speed_label.text = "000 KM/H"
	speed_label.add_theme_font_size_override("font_size", 34)
	speed_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	speed_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	speed_label.add_theme_constant_override("shadow_offset_x", 2)
	speed_label.add_theme_constant_override("shadow_offset_y", 2)
	speed_label.anchor_left = 0.5
	speed_label.anchor_right = 0.5
	speed_label.offset_left = -110
	speed_label.offset_right = 110
	speed_label.offset_top = 24
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(speed_label)

	_make_hold_button(root, "◀", Vector2(0.035, 0.72), Vector2(0.13, 0.92), "left")
	_make_hold_button(root, "▶", Vector2(0.175, 0.72), Vector2(0.27, 0.92), "right")
	_make_hold_button(root, "FREIO", Vector2(0.72, 0.75), Vector2(0.84, 0.94), "brake")
	_make_hold_button(root, "ACELERAR", Vector2(0.855, 0.68), Vector2(0.98, 0.94), "throttle")

	var title := Label.new()
	title.text = "RACING WORLD 3D"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	title.position = Vector2(22, 18)
	root.add_child(title)

func _make_hold_button(parent: Control, caption: String, top_left: Vector2, bottom_right: Vector2, action: String) -> void:
	var button := Button.new()
	button.text = caption
	button.anchor_left = top_left.x
	button.anchor_top = top_left.y
	button.anchor_right = bottom_right.x
	button.anchor_bottom = bottom_right.y
	button.offset_left = 4
	button.offset_top = 4
	button.offset_right = -4
	button.offset_bottom = -4
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.025, 0.045, 0.065, 0.72)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(0.7, 0.82, 0.9, 0.75)
	normal.corner_radius_top_left = 18
	normal.corner_radius_top_right = 18
	normal.corner_radius_bottom_left = 18
	normal.corner_radius_bottom_right = 18
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("pressed", normal)
	parent.add_child(button)
	button.button_down.connect(func() -> void: _set_button(action, true))
	button.button_up.connect(func() -> void: _set_button(action, false))

func _set_button(action: String, pressed: bool) -> void:
	match action:
		"left":
			steering_left = pressed
		"right":
			steering_right = pressed
		"throttle":
			throttle_value = 1.0 if pressed else 0.0
		"brake":
			brake_value = 1.0 if pressed else 0.0
