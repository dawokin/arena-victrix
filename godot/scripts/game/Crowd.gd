extends MultiMeshInstance3D
## The stands: hundreds of instanced spectators that bob and jump with excitement.

var bases: Array = []
var phases: Array = []
var time: float = 0.0
var excite: float = 0.25


func setup(instances: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.16
	capsule.height = 0.72
	capsule.radial_segments = 6
	capsule.rings = 2
	mm.mesh = capsule
	mm.instance_count = instances.size()
	multimesh = mm
	var i := 0
	for inst in instances:
		var d: Dictionary = inst
		var pos: Vector3 = d["pos"]
		var scl: float = float(d["scale"])
		var yaw: float = float(d["yaw"])
		var tr := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scl), pos)
		mm.set_instance_transform(i, tr)
		mm.set_instance_color(i, d["color"])
		bases.append(tr)
		phases.append(randf() * TAU)
		i += 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	capsule.material = mat


func set_excite(value: float) -> void:
	excite = clampf(value, 0.0, 1.0)


func _process(delta: float) -> void:
	time += delta
	excite = maxf(0.18, excite - delta * 0.35)
	if multimesh == null:
		return
	var amp := 0.02 + excite * 0.16
	var speed := 1.4 + excite * 3.2
	var i := 0
	var count := bases.size()
	while i < count:
		var tr: Transform3D = bases[i]
		var ph: float = phases[i]
		tr.origin.y += sin(time * speed + ph) * amp + maxf(0.0, excite - 0.4) * 0.25 * absf(sin(time * 2.0 + ph))
		multimesh.set_instance_transform(i, tr)
		i += 1
