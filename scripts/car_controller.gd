extends RigidBody3D

var throttle_input: float = 0.0
var steering_input: float = 0.0
var brake_input: float = 0.0

const ENGINE_FORCE: float = 11500.0
const STEER_TORQUE: float = 5200.0
const MAX_SPEED: float = 48.0
const BRAKE_FORCE: float = 15500.0

func _ready() -> void:
	mass = 1150.0
	linear_damp = 0.22
	angular_damp = 2.8
	gravity_scale = 1.0
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	continuous_cd = true
	_build_car_visuals()

func set_drive_input(throttle: float, steering: float, braking: float) -> void:
	throttle_input = clampf(throttle, -1.0, 1.0)
	steering_input = clampf(steering, -1.0, 1.0)
	brake_input = clampf(braking, 0.0, 1.0)

func _physics_process(_delta: float) -> void:
	var forward: Vector3 = -global_transform.basis.z
	var speed: float = linear_velocity.dot(forward)
	if absf(speed) < MAX_SPEED or signf(throttle_input) != signf(speed):
		apply_central_force(forward * throttle_input * ENGINE_FORCE)
	if brake_input > 0.0:
		apply_central_force(-linear_velocity.normalized() * BRAKE_FORCE * brake_input)
	var speed_factor: float = clampf(absf(speed) / 9.0, 0.18, 1.0)
	apply_torque(Vector3.UP * steering_input * STEER_TORQUE * speed_factor)
	if linear_velocity.length() < 0.35 and throttle_input == 0.0:
		linear_velocity *= 0.985

func _build_car_visuals() -> void:
	var body_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.95, 0.82, 4.15)
	body_shape.shape = box
	body_shape.position.y = 0.92
	add_child(body_shape)

	var paint := _material(Color(0.78, 0.035, 0.025), 0.28, 0.35)
	var dark := _material(Color(0.035, 0.045, 0.055), 0.18, 0.25)
	var glass := _material(Color(0.035, 0.12, 0.17), 0.12, 0.12)
	var metal := _material(Color(0.58, 0.62, 0.66), 0.22, 0.7)
	var light_mat := _material(Color(0.92, 0.96, 1.0), 0.15, 0.2, true)

	_add_box("LowerBody", Vector3(1.9, 0.48, 4.0), Vector3(0, 0.82, 0), paint)
	_add_box("Hood", Vector3(1.82, 0.28, 1.18), Vector3(0, 1.12, -1.25), paint)
	_add_box("Cabin", Vector3(1.52, 0.72, 1.78), Vector3(0, 1.42, 0.12), glass)
	_add_box("Roof", Vector3(1.48, 0.12, 1.52), Vector3(0, 1.83, 0.12), paint)
	_add_box("FrontBumper", Vector3(1.94, 0.22, 0.22), Vector3(0, 0.62, -2.02), dark)
	_add_box("RearBumper", Vector3(1.94, 0.22, 0.22), Vector3(0, 0.62, 2.02), dark)
	_add_box("FrontGrille", Vector3(0.72, 0.18, 0.035), Vector3(0, 0.91, -2.145), dark)
	_add_box("HeadlightL", Vector3(0.38, 0.13, 0.06), Vector3(-0.62, 1.02, -1.92), light_mat)
	_add_box("HeadlightR", Vector3(0.38, 0.13, 0.06), Vector3(0.62, 1.02, -1.92), light_mat)
	_add_box("TailLightL", Vector3(0.42, 0.14, 0.06), Vector3(-0.62, 1.0, 2.04), _material(Color(0.9, 0.015, 0.01), 0.2, 0.2, true))
	_add_box("TailLightR", Vector3(0.42, 0.14, 0.06), Vector3(0.62, 1.0, 2.04), _material(Color(0.9, 0.015, 0.01), 0.2, 0.2, true))

	for x in [-1.02, 1.02]:
		for z in [-1.34, 1.34]:
			_add_wheel(Vector3(x, 0.48, z), dark, metal)

func _add_box(node_name: String, dimensions: Vector3, at: Vector3, mat: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = dimensions
	mesh_instance.mesh = box_mesh
	mesh_instance.position = at
	mesh_instance.material_override = mat
	add_child(mesh_instance)

func _add_wheel(at: Vector3, rubber: Material, rim: Material) -> void:
	var wheel := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.48
	cylinder.bottom_radius = 0.48
	cylinder.height = 0.32
	cylinder.radial_segments = 20
	wheel.mesh = cylinder
	wheel.position = at
	wheel.rotation.z = PI / 2.0
	wheel.material_override = rubber
	add_child(wheel)

	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.22
	hub_mesh.bottom_radius = 0.22
	hub_mesh.height = 0.335
	hub_mesh.radial_segments = 16
	hub.mesh = hub_mesh
	hub.position = at
	hub.rotation.z = PI / 2.0
	hub.material_override = rim
	add_child(hub)

func _material(color: Color, metallic: float, roughness: float, emission: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.7
	return mat
