extends Node3D
## A section through the cylinder. All dimensions are local to the lock.
const Mechanism = preload("pin_mechanism.gd")
const ATLAS = preload("res://assets/textures/gradient/gradient1_material.tres")
const PITCH := 1.32
const REST := -1.02
const TRAVEL := 2.23
const CAP := 1.77
const SHAFT := 3.35
const STEEL := Vector2i(3, 7)
const EDGE := Vector2i(3, 0)
const DARK := Vector2i(6, 0)
const BLACK := Vector2i(7, 0)
const BRASS := Vector2i(6, 3)
const GOLD := Vector2i(5, 2)
const GRIP := Vector2i(2, 2)
const STRAIN := Vector2i(3, 2)
const SAFE := Vector2i(4, 7)

var _blocks := {}
var _wire := ArrayMesh.new()
var _materials := {}
var _shoes: Array[Node3D] = []
var _rims: Array[MeshInstance3D] = []
var _springs: Array[Node3D] = []
var _lamps: Array[MeshInstance3D] = []
var _target := Node3D.new()
var _tool := Node3D.new()
var _shaft := Node3D.new()
var _tip: Node3D
var _meter: MeshInstance3D
var _fill: MeshInstance3D
var _barrel := Node3D.new()
var _length: float


func _paint(cell: Vector2i) -> StandardMaterial3D:
	if not _materials.has(cell):
		var mat: StandardMaterial3D = ATLAS.duplicate()
		mat.uv1_scale = Vector3(0.001, 0.058, 1)
		mat.uv1_offset = Vector3((cell.x + 0.5) / 8, cell.y / 8.0 + 0.034, 0)
		mat.roughness = 1.0
		mat.metallic = 0.0
		if cell == SAFE or cell == STRAIN:
			mat.emission_enabled = true
			mat.emission = Color("#38e699") if cell == SAFE else Color("#ff3420")
			mat.emission_energy_multiplier = 0.32
		_materials[cell] = mat
	return _materials[cell]


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, cell: Vector2i) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _paint(cell)
	parent.add_child(part)
	part.position = pos
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, cell: Vector2i) -> MeshInstance3D:
	if not _blocks.has(size):
		_blocks[size] = _beveled_block(size)
	return _part(parent, _blocks[size], pos, cell)


# Project the perimeter of each face onto a rounded core. Adjacent faces
# share normals along the bevel, while the central planes stay flat.
func _beveled_block(size: Vector3) -> ArrayMesh:
	var half := size * 0.5
	var radius := minf(0.23, half[half.min_axis_index()] * 0.72)
	var core := half - Vector3.ONE * radius
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1, 1]:
			for y in [-half[v], -core[v], core[v], half[v]]:
				for x in [-half[u], -core[u], core[u], half[u]]:
					var point := Vector3.ZERO
					point[axis] = half[axis] * side
					point[u] = x * side
					point[v] = y
					var anchor := point.clamp(-core, core)
					var normal := (point - anchor).normalized()
					var vertex := anchor + normal * radius
					surface.set_normal(normal)
					surface.set_uv(Vector2(0.5, 0.5 - vertex.y / size.y))
					surface.add_vertex(vertex)
			for row in 3:
				for col in 3:
					var a := base + row * 4 + col
					for i in [a, a + 4, a + 1, a + 1, a + 4, a + 5]:
						surface.add_index(i)
			base += 16
	return surface.commit()


func build(m: Mechanism) -> void:
	_build_wire()
	_length = PITCH * m.targets.size()
	add_child(_barrel)
	add_child(_target)
	add_child(_tool)
	_box(_barrel, Vector3(0, 0, -0.64), Vector3(_length + 0.4, 4.2, 1.2), DARK)
	for side in [-1, 1]:
		var x: float = side * (_length / 2 + 0.28)
		_box(_barrel, Vector3(x, 0, -0.1), Vector3(0.79, 4.7, 2.45), BRASS)
		_box(_barrel, Vector3(x + side * 0.38, 0, -0.1), Vector3(0.42, 3.78, 1.96), STEEL)
		for y in [-1.76, 1.76]:
			_box(_barrel, Vector3(x, y, 1.13), Vector3(0.32, 0.32, 0.14), STEEL).rotation.z = PI / 4
	_box(_barrel, Vector3(0, 2.01, 0.26), Vector3(_length + 0.25, 0.6, 1.34), STEEL)
	_box(_barrel, Vector3(0, -1.74, 0.26), Vector3(_length + 0.25, 0.97, 1.34), STEEL)
	for i in m.targets.size():
		_pin(_x(i))
		if i > 0:
			_box(_barrel, Vector3(_x(i) - PITCH / 2, 0.28, 0.26), Vector3(0.23, 3.1, 0.91), STEEL)
	_marks(m)
	_pick()
	_light(Vector3(-4, 6, 5), Color("#ffedd6"), 1.08)
	_light(Vector3(4, 1, 3), Color("#bedcff"), 0.44)
	_light(Vector3(1, 4, -4), Color("#fff1da"), 0.9)


func _light(from: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	add_child(light)
	light.light_energy = energy
	light.light_color = color
	light.look_at_from_position(from, Vector3.ZERO)


func _x(i: int) -> float:
	return PITCH * (i + 0.5) - _length / 2


func _pin(x: float) -> void:
	_box(_barrel, Vector3(x, 0.28, -0.08), Vector3(1.14, 3.06, 0.12), BLACK)
	_box(_barrel, Vector3(x, 1.76, 0.3), Vector3(0.8, 0.23, 0.76), STEEL)
	var shoe := Node3D.new()
	_barrel.add_child(shoe)
	shoe.position = Vector3(x, REST, 0.32)
	_shoes.append(shoe)
	_box(shoe, Vector3(0, 0.24, 0), Vector3(0.81, 0.49, 0.72), BRASS)
	_rims.append(_box(shoe, Vector3.ZERO, Vector3(0.94, 0.17, 0.82), GOLD))
	_lamps.append(_box(_barrel, Vector3(x, 2.01, 0.94), Vector3(0.81, 0.21, 0.11), BLACK))
	_springs.append(_part(_barrel, _wire, Vector3(x, 0, 0.32), EDGE))


func _build_wire() -> void:
	# All chambers share one indexed helix. Only its axial scale changes.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 6
	const SEGMENTS := 64
	for j in SEGMENTS + 1:
		var angle := TAU * j / 16.0
		var radial := Vector3(cos(angle), 0, sin(angle))
		var center := radial * 0.265 + Vector3.UP * j / SEGMENTS
		for k in SIDES:
			var a := TAU * k / SIDES
			var normal := radial * cos(a) + Vector3.UP * sin(a)
			surface.set_normal(normal)
			surface.set_uv(Vector2(0.5, 0.5 - normal.y * 0.45))
			surface.add_vertex(center + normal * 0.068)
			if j > 0:
				var u := (j - 1) * SIDES + k
				var v := (j - 1) * SIDES + (k + 1) % SIDES
				for index in [u, u + SIDES, v, v, u + SIDES, v + SIDES]:
					surface.add_index(index)
	surface.commit(_wire)


func _marks(m: Mechanism) -> void:
	var half := m.width * TRAVEL / 2
	var shoulder := Mechanism.SHOULDER * TRAVEL
	for side in [-1, 1]:
		var x: float = side * 0.518
		_box(_target, Vector3(x, 0, 0.82), Vector3(0.12, half * 2, 0.12), SAFE)
		for y in [-half, half]:
			_box(_target, Vector3(x * 0.76, y, 0.83), Vector3(0.35, 0.06, 0.12), SAFE)
		_box(_target, Vector3(x, half + shoulder / 2, 0.82), Vector3(0.12, shoulder - 0.03, 0.07), GOLD)
		_box(_target, Vector3(x, half + shoulder + 0.055, 0.82), Vector3(0.12, 0.09, 0.1), STRAIN)
	_fill = _box(_barrel, Vector3(0, 2.01, 1.0), Vector3(0.73, 0.145, 0.07), SAFE)


func _pick() -> void:
	_tool.add_child(_shaft)
	_box(_shaft, Vector3(SHAFT / 2, 0, 0), Vector3(SHAFT, 0.155, 0.18), EDGE)
	_box(_tool, Vector3(-1.09, 0, 0), Vector3(2.58, 0.79, 0.68), GRIP)
	_box(_tool, Vector3(-0.02, 0, 0), Vector3(0.39, 0.85, 0.73), STEEL)
	_box(_tool, Vector3(-1.22, 0, 0.34), Vector3(1.7, 0.32, 0.13), DARK)
	_meter = _box(_tool, Vector3(-1.22, 0, 0.41), Vector3(1.55, 0.18, 0.08), EDGE)
	_tip = _box(_tool, Vector3.ZERO, Vector3(0.36, 0.16, 0.21), EDGE)


func pose(m: Mechanism, age: float, finish: float) -> void:
	var current := mini(m.pin, _shoes.size() - 1)
	var set_lock := m.pin == _shoes.size()
	var slide := smoothstep(0, Mechanism.TRANSFER * 0.65, m.transfer) if not set_lock else 0.0
	for i in _shoes.size():
		var lift := m.targets[i] if i < m.pin else m.tension if i == current else 0.0
		var y := REST + TRAVEL * lift
		_shoes[i].position.y = y
		_springs[i].position.y = y + 0.46
		_springs[i].scale.y = CAP - y - 0.46
		var rim := GOLD
		if i == m.pin:
			match m.zone:
				Mechanism.Zone.LOW: rim = GOLD
				Mechanism.Zone.IDEAL: rim = SAFE
				Mechanism.Zone.HIGH: rim = GRIP
				Mechanism.Zone.EXCESSIVE: rim = STRAIN
		_rims[i].material_override = _paint(rim)
		_lamps[i].material_override = _paint(SAFE if i < m.pin else BLACK)
	_target.visible = not m.finished()
	_target.position = Vector3(_x(current), REST + TRAVEL * m.targets[current], 0)
	_fill.visible = not m.finished() and m.progress > 0
	_fill.scale.x = maxf(m.progress, 0.001)
	_fill.position.x = _x(current) - 0.365 * (1 - m.progress)
	var wear := maxf(0.001, m.condition / 100)
	_meter.scale.x = wear
	_meter.position.x = -1.22 - 0.775 * (1 - wear)
	_meter.material_override = _paint(EDGE if wear > 0.35 else STRAIN)
	var lift := m.tension
	if m.pin > 0 and m.transfer > 0:
		var release := 1 - finish / Mechanism.TRANSFER if set_lock else m.transfer / Mechanism.TRANSFER
		lift = m.targets[m.pin - 1] * smoothstep(0.55, 1, release)
	var shake := sin(age * 85) * 0.025 if m.zone == Mechanism.Zone.EXCESSIVE else 0.0
	var exit := smoothstep(0, 0.5, finish)
	# Pivot the rigid shaft around the contact point. The small offset
	# accounts for parallax between the face of the lock and the tool.
	var height := REST + TRAVEL * lift + 1.79
	var angle := asin(height / SHAFT)
	var reach := SHAFT * cos(angle)
	var x := _x(current) - slide * PITCH + 0.09 + shake
	_tool.position = Vector3(x - reach - exit, -1.78 - exit, 1.86)
	_tool.rotation.z = angle * 0.34 + exit * 0.24
	_shaft.rotation.z = angle * 0.66
	_tip.position = Vector3(reach + 0.08, height, 0).rotated(Vector3.BACK, -angle * 0.34)
	_tip.rotation.z = -angle * 0.34
	if m.condition <= 0:
		_tip.position.y -= exit * 2.5
		_tip.rotation.z += exit * 5
	_tip.material_override = _paint(STRAIN if m.zone == Mechanism.Zone.EXCESSIVE else EDGE)
	_barrel.rotation.x = exit * 0.85 if set_lock else 0.0
