extends Node3D

## One vertex-coloured mesh per building. Identical buildings share their mesh.

const TIMBER := Color("#684531")
const DARK_WOOD := Color("#473a31")
const PALE_WOOD := Color("#b88550")
const CUT_WOOD := Color("#d4ac70")
const WALL := Color("#efd4a5")
const STONE := Color("#a79d85")
const SLATE := Color("#546874")
const IRON := Color("#444b48")
const DARK := Color("#343b38")
const GOLD := Color("#e9ae49")
const RED := Color("#a64e37")
const TURF := Color("#a2966d")

static var _meshes: Dictionary = {}
static var _mat: StandardMaterial3D
static var _rotor: ArrayMesh


class MeshBatch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		# Godot renders clockwise winding. The authoring order gives outward normals.
		for p: Vector3 in [a, c, b]:
			points.append(p)
			normals.append(n)
			colors.append(tint)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
		tri(a, b, c, tint)
		tri(a, c, d, tint)

	func box(center: Vector3, size: Vector3, tint: Color, basis: Basis = Basis.IDENTITY) -> void:
		var sides := size * 0.5
		var x := basis.x * sides.x
		var y := basis.y * sides.y
		var z := basis.z * sides.z
		var a := center - x - y - z
		var b := center + x - y - z
		var c := center + x + y - z
		var d := center - x + y - z
		var e := center - x - y + z
		var f := center + x - y + z
		var g := center + x + y + z
		var h := center - x + y + z
		quad(a, d, c, b, tint)
		quad(e, f, g, h, tint)
		quad(a, e, h, d, tint)
		quad(b, c, g, f, tint)
		quad(d, h, g, c, tint)
		quad(a, b, f, e, tint)

	func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color) -> void:
		var axis := (b - a).normalized()
		if axis.is_zero_approx():
			return
		var ref := Vector3.BACK if absf(axis.z) < 0.93 else Vector3.RIGHT
		var x := axis.cross(ref).normalized()
		var z := x.cross(axis)
		box((a + b) * 0.5, Vector3(width, a.distance_to(b), depth), tint, Basis(x, axis, z))

	func drum(at: Vector3, bottom: float, top: float, height: float, tint: Color, sides := 8, stretch := Vector2.ONE, phase := 0.0) -> void:
		for i in sides:
			var t1 := TAU * i / sides + phase
			var t2 := TAU * (i + 1) / sides + phase
			var r1 := Vector3(cos(t1) * stretch.x, 0, sin(t1) * stretch.y)
			var r2 := Vector3(cos(t2) * stretch.x, 0, sin(t2) * stretch.y)
			var a := at + r1 * bottom
			var b := at + r2 * bottom
			var c := at + Vector3.UP * height + r2 * top
			var d := at + Vector3.UP * height + r1 * top
			var side_tint := tint.darkened((i % 3) * 0.018)
			if top > 0.0001:
				quad(a, d, c, b, side_tint)
				tri(at + Vector3.UP * height, c, d, tint)
			else:
				tri(a, d, b, side_tint)

	func build(mat: Material) -> ArrayMesh:
		var array := []
		array.resize(Mesh.ARRAY_MAX)
		array[Mesh.ARRAY_VERTEX] = points
		array[Mesh.ARRAY_NORMAL] = normals
		array[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, array)
		mesh.surface_set_material(0, mat)
		return mesh


class MillSails extends MeshInstance3D:
	func _process(delta: float) -> void:
		rotation.z = fmod(rotation.z + delta * 0.35, TAU)


static func make(kind: String, variant: int = 0) -> Node3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 1.0
	var n := posmod(variant, 4) if kind == "house" else 0
	var key := "%s_%d" % [kind, n]
	if not _meshes.has(key):
		var draft := MeshBatch.new()
		_model(draft, kind, n)
		_meshes[key] = draft.build(_mat)
	var root := MeshInstance3D.new()
	root.name = kind.capitalize()
	root.mesh = _meshes[key]
	if kind == "mill":
		if not _rotor:
			_rotor = _make_sails().build(_mat)
		var sails := MillSails.new()
		sails.mesh = _rotor
		sails.position = Vector3(0, 2.38, 0.92)
		sails.rotation.z = 0.5
		root.add_child(sails)
	return root


static func _box(b: MeshBatch, x: float, y: float, z: float, w: float, h: float, d: float, col: Color) -> void:
	b.box(Vector3(x, y, z), Vector3(w, h, d), col)


static func _variation(col: Color, i: int) -> Color:
	var tone := posmod(i * 31 + (i * i) * 7, 17) - 8
	return col.lightened(tone * 0.013) if tone >= 0 else col.darkened(-tone * 0.018)


static func _gable(b: MeshBatch, p: Vector3, w: float, d: float, eave: float, rise: float, col: Color, shingled := true) -> void:
	var left := p + Vector3(-w * 0.5, eave, -d * 0.5)
	var right := left + Vector3.RIGHT * w
	var ridge := left + Vector3(w * 0.5, rise, 0)
	var along := Vector3.BACK * d
	b.quad(left, left + along, ridge + along, ridge, col)
	b.quad(ridge, ridge + along, right + along, right, col)
	# Bargeboards outline the roof against the sky, and hide shingle ends.
	for z in [-d * 0.5, d * 0.5]:
		for s in [-1.0, 1.0]:
			b.beam(p + Vector3(s * w * 0.5, eave + 0.015, z), p + Vector3(0, eave + rise + 0.025, z), 0.069, 0.085, col.darkened(0.24))
	b.beam(ridge - Vector3.BACK * 0.04, ridge + along + Vector3.BACK * 0.04, 0.09, 0.11, col.darkened(0.14))
	if not shingled:
		return
	var rows := maxi(3, roundi(w * 1.8))
	var strips := maxi(3, roundi(d * 2.65))
	for side in [-1.0, 1.0]:
		for row in rows:
			var t0 := (row + 0.04) / rows
			var t1 := (row + 0.99) / rows
			var shift := 0.5 * (row % 2)
			for piece in range(-1, strips):
				var z0 := maxf(-d * 0.5 + 0.025, d * (-0.5 + (piece + shift) / strips) + 0.01)
				var z1 := minf(d * 0.5 - 0.025, d * (-0.5 + (piece + shift + 1.0) / strips) - 0.005)
				if z1 - z0 < 0.02:
					continue
				var low := Vector3(side * (w * 0.5 * (1 - t0) + 0.014), eave + rise * t0 + 0.016, 0) + p
				var high := Vector3(side * (w * 0.5 * (1 - t1) + 0.007), eave + rise * t1 + 0.019, 0) + p
				var a := low + Vector3.BACK * z0
				var c := high + Vector3.BACK * z1
				var shade := _variation(col, piece + row * strips + int(side))
				if side > 0:
					b.quad(a, high + Vector3.BACK * z0, c, low + Vector3.BACK * z1, shade)
				else:
					b.quad(a, low + Vector3.BACK * z1, c, high + Vector3.BACK * z0, shade)


static func _cottage(b: MeshBatch, p: Vector3, w: float, d: float, h: float, rise: float, plaster: Color, roof: Color, chimney := true) -> void:
	var front := d * 0.5
	var half := w * 0.5
	b.box(p + Vector3.UP * 0.12, Vector3(w + 0.09, 0.24, d + 0.09), STONE)
	b.box(p + Vector3.UP * (h + 0.2) * 0.5, Vector3(w, h - 0.2, d), plaster)
	var bottom := p + Vector3(0, h - 0.02, 0)
	for s: int in [-1, 1]:
		var z := s * front
		var a := bottom + Vector3(-half, 0, z)
		var c := bottom + Vector3(half, 0, z)
		var peak := bottom + Vector3(0, rise, z)
		if s > 0:
			b.tri(a, c, peak, plaster)
		else:
			b.tri(a, peak, c, plaster)
		for x in [-half, half]:
			b.box(p + Vector3(x, h * 0.5 + 0.04, z), Vector3(0.095, h, 0.095), TIMBER)
		b.box(p + Vector3(0, h * 0.985, z), Vector3(w + 0.07, 0.1, 0.085), TIMBER)
		b.box(p + Vector3(0, h + rise * 0.44, z + s * 0.017), Vector3(0.075, rise * 0.84, 0.085), TIMBER)
		for x in [-half * 0.65, half * 0.65]:
			b.beam(p + Vector3(x, h + 0.04, z + s * 0.015), p + Vector3(0, h + rise * 0.6, z + s * 0.015), 0.055, 0.06, TIMBER)
		var side_x := s * half
		for y in [0.25, h * 0.98]:
			b.box(p + Vector3(side_x, y, 0), Vector3(0.08, 0.08, d), TIMBER)
		b.box(p + Vector3(side_x, h * 0.5 + 0.065, 0), Vector3(0.085, h - 0.15, 0.10), TIMBER)
		b.beam(p + Vector3(side_x, 0.28, -front * 0.92), p + Vector3(side_x, h - 0.07, -0.04), 0.075, 0.075, TIMBER)
		_side_window(b, p + Vector3(side_x + s * 0.035, h * 0.62, front * 0.5), s)
	_gable(b, p, w + 0.29, d + 0.28, h - 0.045, rise + 0.15, roof)
	_door(b, p + Vector3(-w * 0.19, 0.13, front + 0.02), minf(0.48, w * 0.31), minf(0.89, h * 0.72))
	if w > 1.2:
		_window(b, p + Vector3(w * 0.25, h * 0.6, front + 0.043))
	if chimney:
		var ch := p + Vector3(w * 0.26, h + rise * 0.49, -d * 0.25)
		_chimney(b, ch, 0.26, rise * 0.55 + 0.34)


static func _chimney(b: MeshBatch, p: Vector3, w: float, h: float) -> void:
	b.box(p + Vector3.UP * h * 0.5, Vector3(w, h, w * 0.86), Color("#958573"))
	b.box(p + Vector3.UP * h, Vector3(w + 0.09, 0.10, w * 0.86 + 0.09), Color("#b49e84"))
	b.box(p + Vector3.UP * (h + 0.053), Vector3(w * 0.59, 0.012, w * 0.48), DARK)
	for i in 3:
		b.box(p + Vector3((i % 2 - 0.5) * w * 0.38, h * (0.28 + 0.23 * i), w * 0.43), Vector3(w * 0.48, 0.045, 0.025), Color("#b3a18a"))


static func _door(b: MeshBatch, p: Vector3, w: float, h: float) -> void:
	b.box(p + Vector3.UP * h * 0.5, Vector3(w + 0.105, h + 0.09, 0.09), DARK_WOOD)
	b.box(p + Vector3(0, h * 0.48, 0.052), Vector3(w, h * 0.94, 0.026), PALE_WOOD.darkened(0.20))
	for k in 2:
		b.box(p + Vector3(0, h * (0.27 + k * 0.44), 0.075), Vector3(w * 0.94, 0.047, 0.025), TIMBER)
	b.box(p + Vector3(w * 0.29, h * 0.45, 0.09), Vector3(0.043, 0.048, 0.025), IRON)
	b.box(p + Vector3(0, -0.025, 0.11), Vector3(w + 0.20, 0.12, 0.28), STONE)


static func _window(b: MeshBatch, p: Vector3) -> void:
	b.box(p, Vector3(0.34, 0.41, 0.07), TIMBER)
	b.box(p + Vector3.BACK * 0.041, Vector3(0.255, 0.325, 0.016), DARK)
	b.box(p + Vector3.BACK * 0.055, Vector3(0.034, 0.32, 0.021), CUT_WOOD)
	b.box(p + Vector3.BACK * 0.055, Vector3(0.255, 0.033, 0.021), CUT_WOOD)
	b.box(p + Vector3(0, -0.214, 0.016), Vector3(0.425, 0.055, 0.13), PALE_WOOD)


static func _side_window(b: MeshBatch, p: Vector3, side: int) -> void:
	b.box(p, Vector3(0.055, 0.36, 0.31), TIMBER)
	b.box(p + Vector3.RIGHT * side * 0.031, Vector3(0.016, 0.28, 0.235), DARK)
	b.box(p + Vector3.RIGHT * side * 0.046, Vector3(0.025, 0.28, 0.038), CUT_WOOD)


static func _barrel(b: MeshBatch, p: Vector3, scale := 1.0) -> void:
	var w := 0.215 * scale
	b.drum(p, w * 0.8, w, 0.21 * scale, PALE_WOOD, 9)
	b.drum(p + Vector3.UP * 0.21 * scale, w, w * 0.8, 0.26 * scale, PALE_WOOD, 9)
	for t in [0.21, 0.70]:
		b.drum(p + Vector3.UP * (0.47 * scale * t), w * 0.961, w * 0.976, 0.039 * scale, IRON, 9)


static func _log_pile(b: MeshBatch, p: Vector3, count: int) -> void:
	for i in count:
		var top := i >= 3
		var x := (float(i - 3) + 0.5 if top else float(i)) * 0.21
		var y := 0.32 if top else 0.12
		var c := p + Vector3(x, y, (i % 3) * 0.035)
		b.beam(c - Vector3.BACK * 0.39, c + Vector3.BACK * 0.41, 0.205, 0.20, TIMBER)
		b.box(c + Vector3.BACK * 0.413, Vector3(0.17, 0.165, 0.016), CUT_WOOD)


static func _fence(b: MeshBatch, a: Vector3, c: Vector3, spans: int) -> void:
	for n in spans + 1:
		var p := a.lerp(c, float(n) / spans)
		b.box(p + Vector3.UP * 0.245, Vector3(0.10, 0.49, 0.11), PALE_WOOD)
	for h in [0.18, 0.36]:
		b.beam(a + Vector3.UP * h, c + Vector3.UP * h, 0.060, 0.068, TIMBER)


static func _sack(b: MeshBatch, p: Vector3, s := 1.0) -> void:
	var col := Color("#c1a880")
	b.drum(p, 0.135 * s, 0.18 * s, 0.22 * s, col, 7)
	b.drum(p + Vector3.UP * 0.22 * s, 0.18 * s, 0.074 * s, 0.095 * s, col, 7)
	b.drum(p + Vector3.UP * 0.315 * s, 0.065 * s, 0.091 * s, 0.06 * s, CUT_WOOD, 7)


static func _awning(b: MeshBatch, p: Vector3, w: float, depth: float, height: float, col: Color) -> void:
	for x in [-w * 0.48, w * 0.48]:
		b.box(p + Vector3(x, height * 0.5, depth * 0.9), Vector3(0.065, height, 0.065), TIMBER)
	var stripes := 7
	for i in stripes:
		var a := p + Vector3(-w * 0.5 + i * w / stripes, height + 0.22, 0)
		var e := a + Vector3(0, -0.22, depth)
		var across := Vector3.RIGHT * w / stripes
		var cloth := col if i % 2 == 0 else Color("#eed4a2")
		b.quad(a, e, e + across, a + across, cloth)
		b.quad(e + Vector3.DOWN * 0.11, e + across + Vector3.DOWN * 0.11, e + across, e, cloth)


static func _rock(b: MeshBatch, p: Vector3, r: float, h: float, col: Color, seed: int) -> void:
	var s := Vector2(1.0, 0.66 + posmod(seed, 4) * 0.1)
	var phase := seed * 0.78
	var rad := r * (0.61 + posmod(seed, 3) * 0.08)
	b.drum(p, r, rad, h * 0.78, col, 6, s, phase)
	b.drum(p + Vector3.UP * h * 0.78, rad, r * 0.25, h * 0.22, col.lightened(0.05), 6, s, phase)


static func _yard(b: MeshBatch, w: float, d: float, col: Color) -> void:
	b.drum(Vector3(0, 0.005, 0), 1, 1, 0.035, col, 8, Vector2(w, d), PI / 8)


static func _tree(b: MeshBatch, p: Vector3, s: float, seed: int) -> void:
	b.drum(p, 0.14 * s, 0.09 * s, 0.72 * s, TIMBER, 6)
	var crown := p + Vector3.UP * s * 0.61
	var col := _variation(Color("#799050"), seed)
	b.drum(crown, s * 0.28, s * 0.54, s * 0.31, col, 7, Vector2(1, 0.88), seed)
	b.drum(crown + Vector3.UP * s * 0.31, s * 0.54, s * 0.22, s * 0.48, col, 7, Vector2(1, 0.88), seed)
	b.drum(crown + Vector3.UP * s * 0.79, s * 0.22, 0.01, s * 0.11, col, 7, Vector2(1, 0.88), seed)
	for i in 7:
		var angle := i * TAU / 7 + seed
		var fruit := crown + Vector3(cos(angle) * s * 0.46, s * (0.29 + i % 2 * 0.10), sin(angle) * s * 0.41)
		b.drum(fruit, 0.050 * s, 0.062 * s, 0.075 * s, RED.lightened(0.08), 5)


static func _model(b: MeshBatch, kind: String, variant: int) -> void:
	match kind:
		"tent":
			_founders_tent(b)
		"house":
			_yard(b, 1.32, 1.31, TURF)
			var roofs := [Color("#af6546"), Color("#b68d4d"), Color("#718178"), Color("#95563f")]
			var heights := [1.13, 1.33, 1.18, 1.27]
			_cottage(b, Vector3(-0.09, 0.03, -0.08), 1.56, 1.64 + variant % 2 * 0.14, heights[variant], 0.77, WALL, roofs[variant])
			_log_pile(b, Vector3(0.83, 0.04, -0.22), 2)
			_barrel(b, Vector3(-0.78, 0.04, 0.91), 0.73)
			_flowerbox(b, Vector3(0.34, 0.34, 0.86))
		"storehouse", "store":
			_yard(b, 1.57, 1.56, STONE.darkened(0.07))
			_cottage(b, Vector3(0, 0.03, -0.14), 1.99, 2.02, 1.53, 0.84, WALL.darkened(0.02), SLATE, false)
			_box(b, -0.03, 0.53, 0.935, 0.86, 0.96, 0.12, DARK_WOOD)
			for side in [-1, 1]:
				_box(b, side * 0.19 - 0.03, 0.50, 1.004, 0.345, 0.85, 0.045, PALE_WOOD.darkened(0.13))
				b.beam(Vector3(side * 0.04 - 0.03, 0.19, 1.031), Vector3(side * 0.35 - 0.03, 0.83, 1.031), 0.048, 0.046, TIMBER)
			_awning(b, Vector3(0, 0.03, 0.91), 1.56, 0.49, 1.08, Color("#8e5541"))
			_turret(b, Vector3(0, 2.30, -0.43))
			_barrel(b, Vector3(1.12, 0.04, 0.82), 0.87)
			_sack(b, Vector3(1.16, 0.04, 0.44))
			_crate(b, Vector3(-1.12, 0.04, 0.74))
		"woodcutter", "forester", "woodpile", "sawmill":
			_timberyard(b, kind)
		"farm":
			_farm(b)
		"mill":
			_mill(b)
		"bakery":
			_yard(b, 1.50, 1.44, TURF)
			_cottage(b, Vector3(-0.23, 0.03, -0.14), 1.41, 1.76, 1.30, 0.76, Color("#f0d4a1"), Color("#bd7250"), false)
			_bakeoven(b, Vector3(0.91, 0.04, 0.02))
			_awning(b, Vector3(-0.21, 0.04, 0.83), 1.22, 0.43, 0.91, Color("#bd8950"))
			b.box(Vector3(-0.19, 0.35, 1.10), Vector3(0.97, 0.08, 0.30), PALE_WOOD)
			for i in 4:
				b.drum(Vector3(-0.52 + i * 0.2, 0.39, 1.10), 0.10, 0.077, 0.11, Color("#dba75f"), 7, Vector2(0.72, 1.1))
			_sack(b, Vector3(-1.06, 0.04, 0.74))
		"brewery":
			_yard(b, 1.51, 1.49, TURF)
			_cottage(b, Vector3(-0.18, 0.03, -0.15), 1.61, 1.84, 1.39, 0.86, Color("#d9c193"), Color("#78827b"), false)
			_kiln(b, Vector3(0.89, 0.04, -0.32), 0.45, 2.15, Color("#b48464"), Color("#824f3c"))
			for i in 3:
				_barrel(b, Vector3(0.45 + (i % 2) * 0.40, 0.04, 0.78 + float(i >> 1) * 0.40))
		"tavern", "inn":
			_yard(b, 1.54, 1.52, TURF)
			_cottage(b, Vector3(-0.16, 0.03, -0.15), 1.93, 1.84, 1.68, 0.83, Color("#e6be8d"), Color("#8b5246"))
			_box(b, -0.16, 1.09, -0.15, 1.99, 0.12, 1.90, TIMBER)
			_window(b, Vector3(-0.50, 1.36, 0.785))
			b.beam(Vector3(0.58, 1.33, 0.78), Vector3(0.58, 1.33, 1.30), 0.065, 0.08, TIMBER)
			_box(b, 0.58, 1.10, 1.24, 0.080, 0.4, 0.34, Color("#486d59"))
			_box(b, 0.626, 1.10, 1.25, 0.024, 0.17, 0.16, GOLD)
			_barrel(b, Vector3(-1.10, 0.04, 0.97))
			_bench(b, Vector3(-0.15, 0.04, 1.24))
		"quarry", "ironmine", "mine":
			_mine(b, kind == "quarry")
		"smelter", "smithy", "smith":
			_forge(b, kind == "smelter")
		"tailor":
			_yard(b, 1.41, 1.41, TURF)
			_cottage(b, Vector3(-0.12, 0.03, -0.13), 1.61, 1.64, 1.42, 0.80, Color("#e3c4a5"), Color("#647a81"))
			_awning(b, Vector3(-0.15, 0.03, 0.76), 1.57, 0.58, 1.05, Color("#4c8783"))
			_box(b, -0.20, 0.30, 1.11, 0.98, 0.12, 0.27, PALE_WOOD)
			for i in 4:
				b.drum(Vector3(-0.53 + i * 0.20, 0.36, 1.10), 0.09, 0.09, 0.18, [RED, WALL, SLATE, GOLD][i], 8)
			_barrel(b, Vector3(1.00, 0.04, 0.28), 0.77)
		"sheepfold", "sheep":
			_sheepfold(b)
		"fishery", "fisher":
			_fishery(b)
		"orchard":
			_yard(b, 1.48, 1.45, Color("#a2a570"))
			_tree(b, Vector3(-0.69, 0.04, -0.49), 1.19, 1)
			_tree(b, Vector3(0.57, 0.04, -0.55), 1.26, 2)
			_tree(b, Vector3(0.33, 0.04, 0.63), 1.06, 3)
			_fence(b, Vector3(-1.15, 0.04, -1.09), Vector3(1.14, 0.04, -1.09), 4)
			_fence(b, Vector3(-1.15, 0.04, -1.09), Vector3(-1.15, 0.04, 0.86), 3)
			_crate(b, Vector3(-0.77, 0.04, 0.66), true)
		"well":
			_well(b)
		_:
			_cottage(b, Vector3.ZERO, 1.6, 1.7, 1.25, 0.8, WALL, SLATE)


## Interpolate the ridge sag and sloping linen panels between the two poles.
static func _linen_point(side: float, down: float, along: float) -> Vector3:
	var sag := sin(PI * along)
	var width := 1.24 * down - 0.09 * sin(down * PI)
	var height := lerpf(1.85 - 0.13 * sag, 0.11 + 0.035 * sag, down)
	return Vector3(side * width, height, lerpf(-1.34, 0.92, along))


static func _founders_tent(b: MeshBatch) -> void:
	var linen := Color("#dfcda4")
	var trim := Color("#a96744")
	var cord := Color("#bd9d6a")
	b.drum(Vector3(0, 0.006, 0.09), 1.0, 1.0, 0.024, Color("#9b906a"), 11, Vector2(1.77, 1.72), 0.16)
	var levels := [0.0, 0.39, 0.80, 0.86, 1.0]
	for side: float in [-1.0, 1.0]:
		for panel in 4:
			var start := panel / 4.0
			var end := (panel + 1) / 4.0
			for band in levels.size() - 1:
				var top := _linen_point(side, levels[band], start)
				var next_top := _linen_point(side, levels[band], end)
				var hem := _linen_point(side, levels[band + 1], start)
				var next_hem := _linen_point(side, levels[band + 1], end)
				var cloth := trim if band == 2 else linen
				cloth = cloth.darkened(0.022 * (panel % 3))
				if side > 0:
					b.quad(top, next_top, next_hem, hem, cloth)
				else:
					b.quad(top, hem, next_hem, next_top, cloth)
		for along: float in [0.0, 0.5, 1.0]:
			var hem := _linen_point(side, 0.97, along)
			var peg := Vector3(side * 1.58, 0.16, hem.z + (along - 0.5) * 0.32)
			b.beam(_linen_point(side, 0.62, along), peg, 0.028, 0.030, cord)
			b.beam(peg + Vector3(-side * 0.07, -0.14, 0), peg + Vector3(side * 0.045, 0.085, 0), 0.07, 0.07, TIMBER)
			b.beam(hem, _linen_point(side, 0.39, along), 0.024, 0.030, linen.darkened(0.15))
			b.beam(_linen_point(side, 0.39, along), _linen_point(side, 0, along), 0.024, 0.030, linen.darkened(0.15))
	var front := _linen_point(1, 0, 1)
	var rear := _linen_point(1, 0, 0)
	b.beam(rear + Vector3(0, -0.04, -0.14), front + Vector3(0, -0.04, 0.13), 0.10, 0.10, CUT_WOOD)
	for tip: Vector3 in [front, rear]:
		b.beam(Vector3(0, 0.03, tip.z), tip + Vector3.UP * 0.12, 0.075, 0.075, TIMBER)
	b.tri(_linen_point(-1, 1, 0), rear, _linen_point(1, 1, 0), linen.darkened(0.10))
	# Shadow inside the open end and two triangular flaps lashed to the sides.
	b.tri(Vector3(-1.15, 0.075, 0.23), Vector3(1.15, 0.075, 0.23), Vector3(0, 1.70, 0.23), Color("#524b3b"))
	for side: float in [-1.0, 1.0]:
		var tip := front + Vector3(0, -0.04, -0.01)
		var corner := _linen_point(side, 1, 1)
		var flap := Vector3(side * 0.64, 0.20, 1.05)
		var tie := Vector3(side * 0.62, 0.82, 1.06)
		if side < 0:
			b.tri(tip, corner, tie, linen.lightened(0.04))
			b.tri(corner, flap, tie, linen.darkened(0.11))
		else:
			b.tri(tip, tie, corner, linen.lightened(0.04))
			b.tri(corner, tie, flap, linen.darkened(0.11))
		b.beam(tip, tie, 0.075, 0.080, linen.darkened(0.07))
		b.beam(tie, flap, 0.064, 0.065, linen.lightened(0.03))
		b.beam(tie - Vector3.RIGHT * 0.055, tie + Vector3.RIGHT * 0.055, 0.06, 0.075, trim)
	var rucksack := Vector3(-1.13, 0.045, 1.10)
	b.drum(rucksack, 0.20, 0.23, 0.30, Color("#8a6848"), 6, Vector2(1, 0.72))
	b.box(rucksack + Vector3(0, 0.31, 0), Vector3(0.49, 0.14, 0.23), Color("#698379"))
	for x in [-0.14, 0.14]:
		b.box(rucksack + Vector3(x, 0.31, 0), Vector3(0.037, 0.15, 0.24), DARK_WOOD)
	_sack(b, Vector3(-1.37, 0.03, 0.82), 0.73)
	var fire := Vector3(1.16, 0.035, 1.38)
	b.drum(fire, 0.32, 0.30, 0.035, Color("#4d453a"), 9)
	for i in 8:
		var angle := TAU * i / 8
		var rock := fire + Vector3(cos(angle), 0, sin(angle)) * 0.31
		_rock(b, rock, 0.12, 0.11 + (i % 3) * 0.017, STONE.darkened((i % 4) * 0.04), i)
	for side: float in [-1.0, 1.0]:
		b.beam(fire + Vector3(-0.22, 0.065, -side * 0.14), fire + Vector3(0.22, 0.072, side * 0.14), 0.08, 0.09, DARK_WOOD)
	b.drum(fire + Vector3(0.03, 0.10, 0), 0.13, 0, 0.33, Color("#d97739"), 5)
	b.drum(fire + Vector3(-0.05, 0.10, 0.045), 0.085, 0, 0.20, Color("#f4bd62"), 5)


static func _flowerbox(b: MeshBatch, p: Vector3) -> void:
	b.box(p, Vector3(0.47, 0.10, 0.15), PALE_WOOD)
	for i in 4:
		b.drum(p + Vector3(-0.17 + i * 0.11, 0.04, 0), 0.044, 0.066, 0.095, Color("#78854c"), 5)
		b.drum(p + Vector3(-0.17 + i * 0.11, 0.13, 0), 0.033, 0.040, 0.043, GOLD if i % 2 else RED, 5)


static func _turret(b: MeshBatch, p: Vector3) -> void:
	b.box(p, Vector3(0.58, 0.14, 0.56), TIMBER)
	b.box(p + Vector3.UP * 0.25, Vector3(0.46, 0.52, 0.44), WALL)
	b.box(p + Vector3(0, 0.28, 0.225), Vector3(0.23, 0.27, 0.028), DARK)
	b.box(p + Vector3(0.235, 0.28, 0), Vector3(0.024, 0.27, 0.22), DARK)
	b.drum(p + Vector3.UP * 0.49, 0.48, 0.059, 0.46, SLATE.darkened(0.10), 4, Vector2.ONE, PI / 4)
	_flag(b, p + Vector3.UP * 0.89)


static func _flag(b: MeshBatch, p: Vector3) -> void:
	b.drum(p, 0.03, 0.022, 0.59, TIMBER, 6)
	var a := p + Vector3(0, 0.53, 0)
	var c := a + Vector3(0.47, -0.07, 0.06)
	var d := a + Vector3(0, -0.19, 0)
	b.tri(a, d, c, RED)
	b.tri(c, d, a, RED)


static func _crate(b: MeshBatch, p: Vector3, apples := false) -> void:
	b.box(p + Vector3.UP * 0.19, Vector3(0.44, 0.38, 0.39), PALE_WOOD)
	for s in [-1, 1]:
		b.box(p + Vector3(s * 0.17, 0.20, 0.203), Vector3(0.05, 0.36, 0.034), CUT_WOOD)
	b.box(p + Vector3.UP * 0.38, Vector3(0.35, 0.019, 0.31), DARK_WOOD)
	if apples:
		for i in 6:
			b.drum(p + Vector3(-0.12 + (i % 3) * 0.12, 0.38, -0.07 + floori(i / 3.0) * 0.13), 0.053, 0.041, 0.08, RED, 6)


static func _bench(b: MeshBatch, p: Vector3) -> void:
	b.box(p + Vector3.UP * 0.29, Vector3(1.08, 0.09, 0.25), PALE_WOOD)
	for s in [-1, 1]:
		b.box(p + Vector3(s * 0.38, 0.14, 0), Vector3(0.11, 0.28, 0.20), TIMBER)


static func _timberyard(b: MeshBatch, kind: String) -> void:
	_yard(b, 1.50, 1.43, Color("#aa946e"))
	if kind == "woodpile":
		for x in [-0.74, 0.74]:
			for z in [-0.57, 0.37]:
				_box(b, x, 0.61, z, 0.105, 1.16, 0.105, TIMBER)
		_gable(b, Vector3(0, 0, -0.10), 1.77, 1.21, 1.12, 0.50, Color("#8b7152"))
		for i in 3:
			_log_pile(b, Vector3(-0.62 + i * 0.43, 0.04, -0.12), 5)
		_log_pile(b, Vector3(-0.66, 0.04, 0.85), 4)
		_stump(b, Vector3(0.72, 0.04, 0.78), true)
	elif kind == "sawmill":
		_cottage(b, Vector3(-0.39, 0.04, -0.25), 1.34, 1.64, 1.32, 0.65, CUT_WOOD.darkened(0.14), Color("#7e6551"), false)
		_log_pile(b, Vector3(-0.98, 0.04, 0.99), 5)
		var center := Vector3(0.72, 0.77, -0.22)
		b.beam(center - Vector3.RIGHT * 0.50, center + Vector3.RIGHT * 0.24, 0.18, 0.18, DARK_WOOD)
		for i in 10:
			var v := Vector3(0, cos(TAU * i / 10), sin(TAU * i / 10))
			var nxt := Vector3(0, cos(TAU * (i + 1) / 10), sin(TAU * (i + 1) / 10))
			b.beam(center, center + v * 0.64, 0.059, 0.078, TIMBER)
			for side in [-0.12, 0.12]:
				b.beam(center + v * 0.60 + Vector3.RIGHT * side, center + nxt * 0.60 + Vector3.RIGHT * side, 0.09, 0.085, PALE_WOOD)
			b.box(center + v * 0.67, Vector3(0.40, 0.095, 0.18), PALE_WOOD, Basis(Vector3.RIGHT, TAU * i / 10))
		for i in 4:
			_box(b, 0.77, 0.10 + i * 0.10, 0.94, 0.78, 0.084, 0.44, _variation(CUT_WOOD, i))
	else:
		_cottage(b, Vector3(-0.30, 0.04, -0.32), 1.34, 1.48, 1.09, 0.62, Color("#c6aa78"), Color("#8c704c"), false)
		_log_pile(b, Vector3(0.55, 0.04, 0.10), 5)
		_stump(b, Vector3(0.20, 0.04, 0.98), true)
		_log_pile(b, Vector3(-0.97, 0.04, 0.94), 3)


static func _stump(b: MeshBatch, p: Vector3, axe: bool) -> void:
	b.drum(p, 0.28, 0.23, 0.30, TIMBER, 7)
	b.drum(p + Vector3.UP * 0.30, 0.225, 0.215, 0.023, CUT_WOOD, 7)
	if axe:
		b.beam(p + Vector3(0.06, 0.37, 0), p + Vector3(-0.24, 0.73, 0), 0.049, 0.06, PALE_WOOD)
		b.box(p + Vector3(0.07, 0.39, 0), Vector3(0.16, 0.13, 0.052), IRON, Basis(Vector3.BACK, -0.2))


static func _farm(b: MeshBatch) -> void:
	_yard(b, 1.53, 1.52, Color("#ba9d65"))
	_cottage(b, Vector3(-0.60, 0.03, -0.35), 1.12, 1.43, 1.0, 0.69, Color("#d9bc88"), Color("#b79452"), false)
	# Ripened rows step down toward the lane.
	for ix in 6:
		for iz in 7:
			var x := 0.15 + ix * 0.185
			var z := -1.10 + iz * 0.31
			var v := posmod(ix * 17 + iz * 13, 7)
			var h := 0.34 + v * 0.023
			var color := _variation(Color("#d7aa47"), v)
			b.drum(Vector3(x, 0.03, z), 0.035, 0.054, h, color, 4)
			b.drum(Vector3(x, 0.03 + h, z), 0.072, 0.016, 0.15, color.lightened(0.08), 5, Vector2(0.75, 1.05))
			b.beam(Vector3(x, 0.19, z), Vector3(x + 0.08, h * 0.87, z + 0.05), 0.026, 0.035, color)
	_fence(b, Vector3(-1.15, 0.04, 1.01), Vector3(-0.24, 0.04, 1.01), 2)
	_sack(b, Vector3(-0.53, 0.04, 0.62))


static func _mill(b: MeshBatch) -> void:
	_yard(b, 1.25, 1.27, TURF)
	b.drum(Vector3.UP * 0.03, 0.86, 0.73, 0.55, STONE, 8, Vector2.ONE, PI / 8)
	b.drum(Vector3.UP * 0.58, 0.74, 0.58, 1.47, WALL, 8, Vector2.ONE, PI / 8)
	b.drum(Vector3.UP * 1.17, 0.69, 0.68, 0.10, TIMBER, 8, Vector2.ONE, PI / 8)
	b.drum(Vector3.UP * 2.03, 0.62, 0.67, 0.41, PALE_WOOD.darkened(0.12), 8, Vector2.ONE, PI / 8)
	b.drum(Vector3.UP * 2.40, 0.83, 0.32, 0.55, Color("#9f5943"), 8, Vector2.ONE, PI / 8)
	b.drum(Vector3.UP * 2.95, 0.33, 0.07, 0.18, Color("#84503e"), 8, Vector2.ONE, PI / 8)
	for i in 8:
		var theta := TAU * i / 8 + PI / 8
		var v := Vector3(cos(theta), 0, sin(theta))
		b.beam(v * 0.736 + Vector3.UP * 0.58, v * 0.585 + Vector3.UP * 2.03, 0.058, 0.061, TIMBER)
	_door(b, Vector3(0, 0.13, 0.75), 0.4, 0.71)
	b.beam(Vector3(0, 2.38, 0.45), Vector3(0, 2.38, 0.94), 0.16, 0.16, DARK_WOOD)
	_sack(b, Vector3(0.78, 0.04, 0.44))
	_sack(b, Vector3(0.53, 0.04, 0.68), 0.82)


static func _make_sails() -> MeshBatch:
	var b := MeshBatch.new()
	for i in 4:
		var basis := Basis(Vector3.BACK, TAU * i / 4)
		b.beam(Vector3.ZERO, basis * Vector3(0, 1.57, 0), 0.073, 0.076, TIMBER)
		var cloth := Color("#efdab0")
		var a := basis * Vector3(0.026, 0.53, 0.012)
		var c := basis * Vector3(0.32, 1.49, -0.04)
		var d := basis * Vector3(0.038, 1.49, 0.012)
		var e := basis * Vector3(0.23, 0.53, -0.04)
		b.quad(a, e, c, d, cloth)
		b.quad(d, c, e, a, cloth)
		b.beam(e, c, 0.038, 0.037, PALE_WOOD)
		for k in 5:
			var t := k / 4.0
			b.beam(a.lerp(d, t) + Vector3.BACK * 0.022, e.lerp(c, t) + Vector3.BACK * 0.022, 0.027, 0.027, PALE_WOOD)
	b.box(Vector3(0, 0, 0.04), Vector3(0.19, 0.19, 0.17), TIMBER)
	return b


static func _kiln(b: MeshBatch, p: Vector3, w: float, h: float, col: Color, cap: Color) -> void:
	b.drum(p, w, w * 0.87, h * 0.69, col, 8)
	b.drum(p + Vector3.UP * h * 0.69, w, w * 0.36, h * 0.21, cap, 8)
	b.drum(p + Vector3.UP * h * 0.9, w * 0.33, w * 0.35, h * 0.10, DARK_WOOD, 8)
	b.drum(p + Vector3.UP * h, w * 0.49, 0.026, h * 0.10, cap, 8)


static func _bakeoven(b: MeshBatch, p: Vector3) -> void:
	b.drum(p, 0.50, 0.51, 0.56, STONE.darkened(0.11), 8)
	b.drum(p + Vector3.UP * 0.56, 0.55, 0.40, 0.40, Color("#c48e67"), 8)
	b.drum(p + Vector3.UP * 0.96, 0.40, 0.15, 0.14, Color("#c48e67"), 8)
	_chimney(b, p + Vector3(0, 0.86, -0.12), 0.25, 0.66)
	b.box(p + Vector3(0, 0.37, 0.48), Vector3(0.38, 0.34, 0.07), DARK)
	b.box(p + Vector3(0, 0.24, 0.523), Vector3(0.25, 0.055, 0.018), Color("#d98a48"))


static func _mine(b: MeshBatch, quarry: bool) -> void:
	_yard(b, 1.53, 1.50, Color("#a09881"))
	var stone := Color("#919087") if quarry else Color("#716e64")
	for i in 8:
		var theta := 2.85 + i * 0.47
		var p := Vector3(cos(theta) * 0.79, 0.04, sin(theta) * 0.65 - 0.14)
		_rock(b, p, 0.61 - (i % 3) * 0.055, 0.70 + (i % 4) * 0.22 + (0.50 if not quarry else 0.0), _variation(stone, i), i)
	if quarry:
		for i in 5:
			var p := Vector3(-0.91 + (i % 3) * 0.47, 0.18 + floori(i / 3.0) * 0.3, 0.75 + floori(i / 3.0) * 0.08)
			b.box(p, Vector3(0.43, 0.28, 0.44), _variation(STONE, i))
		b.beam(Vector3(0.85, 0.04, 0.32), Vector3(0.85, 1.59, 0.32), 0.13, 0.14, TIMBER)
		b.beam(Vector3(0.83, 1.55, 0.32), Vector3(-0.17, 1.55, 0.32), 0.105, 0.105, TIMBER)
		b.beam(Vector3(0.83, 1.01, 0.32), Vector3(0.34, 1.51, 0.32), 0.082, 0.082, PALE_WOOD)
		b.beam(Vector3(-0.13, 1.55, 0.32), Vector3(-0.13, 0.82, 0.32), 0.025, 0.025, DARK_WOOD)
		b.box(Vector3(-0.13, 0.71, 0.32), Vector3(0.31, 0.21, 0.26), STONE)
	else:
		var mouth := Vector3(0.03, 0.04, 0.22)
		b.box(mouth + Vector3.UP * 0.55, Vector3(1.15, 1.10, 0.52), DARK)
		for side in [-1.0, 1.0]:
			b.beam(mouth + Vector3(side * 0.64, 0, 0.31), mouth + Vector3(side * 0.50, 1.19, 0.31), 0.17, 0.18, TIMBER)
			b.beam(mouth + Vector3(side * 0.27, 0.034, -0.06), mouth + Vector3(side * 0.27, 0.034, 1.06), 0.039, 0.043, IRON)
		b.box(mouth + Vector3(0, 1.17, 0.31), Vector3(1.43, 0.18, 0.24), PALE_WOOD)
		for i in 4:
			b.box(mouth + Vector3(0, 0.009, 0.31 + i * 0.21), Vector3(0.74, 0.038, 0.094), TIMBER)
		_crate(b, Vector3(-1.02, 0.04, 0.62))
		_rock(b, Vector3(0.92, 0.04, 0.73), 0.33, 0.24, Color("#a46e50"), 3)


static func _forge(b: MeshBatch, smelter: bool) -> void:
	_yard(b, 1.52, 1.48, Color("#a19376"))
	_cottage(b, Vector3(-0.51, 0.03, -0.22), 1.14, 1.53, 1.1, 0.58, Color("#c3aa89"), Color("#626e71"), false)
	var furnace := Vector3(0.58, 0.04, -0.23)
	var h := 2.42 if smelter else 1.38
	b.drum(furnace, 0.68, 0.45, h * 0.58, STONE.darkened(0.17), 8, Vector2.ONE, PI / 8)
	b.drum(furnace + Vector3.UP * h * 0.58, 0.45, 0.31, h * 0.42, Color("#9f8270"), 8, Vector2.ONE, PI / 8)
	b.drum(furnace + Vector3.UP * h, 0.36, 0.36, 0.12, IRON, 8, Vector2.ONE, PI / 8)
	b.drum(furnace + Vector3.UP * (h + 0.12), 0.20, 0.19, 0.011, DARK, 8)
	b.box(furnace + Vector3(0, 0.34, 0.56), Vector3(0.43, 0.43, 0.11), DARK)
	b.box(furnace + Vector3(0, 0.29, 0.63), Vector3(0.30, 0.15, 0.034), Color("#e28744"))
	b.box(furnace + Vector3(0, 0.255, 0.653), Vector3(0.23, 0.062, 0.018), Color("#ffd478"))
	_log_pile(b, Vector3(-0.94, 0.04, 0.91), 3)
	if smelter:
		for i in 5:
			var p := Vector3(0.44 + (i % 3) * 0.22, 0.04 + floori(i / 3.0) * 0.09, 0.96)
			b.drum(p, 0.16, 0.135, 0.09, IRON, 4, Vector2(0.87, 1.46), PI / 4)
	else:
		_stump(b, Vector3(0.44, 0.04, 0.96), false)
		_box(b, 0.45, 0.48, 0.96, 0.23, 0.21, 0.19, IRON)
		_box(b, 0.44, 0.615, 0.96, 0.57, 0.11, 0.20, IRON)


static func _sheepfold(b: MeshBatch) -> void:
	_yard(b, 1.55, 1.52, Color("#a2a274"))
	var a := Vector3(-1.18, 0.04, -1.10)
	var c := Vector3(1.18, 0.04, -1.10)
	var e := Vector3(1.18, 0.04, 1.10)
	var f := Vector3(-1.18, 0.04, 1.10)
	_fence(b, a, c, 4)
	_fence(b, c, e, 4)
	_fence(b, f, a, 4)
	_fence(b, f, Vector3(-0.35, 0.04, 1.1), 2)
	_fence(b, Vector3(0.29, 0.04, 1.1), e, 2)
	_cottage(b, Vector3(-0.44, 0.04, -0.48), 0.97, 0.84, 0.70, 0.44, CUT_WOOD, Color("#a18a5d"), false)
	for p: Vector3 in [Vector3(0.56, 0.04, -0.43), Vector3(-0.51, 0.04, 0.58), Vector3(0.47, 0.04, 0.42)]:
		for x in [-0.102, 0.102]:
			for z in [-0.11, 0.11]:
				b.box(p + Vector3(x, 0.10, z), Vector3(0.054, 0.18, 0.053), DARK_WOOD)
		b.drum(p + Vector3.UP * 0.15, 0.14, 0.20, 0.09, WALL, 7, Vector2(0.87, 1.22))
		b.drum(p + Vector3.UP * 0.24, 0.20, 0.14, 0.13, Color("#f3e6c8"), 7, Vector2(0.87, 1.22))
		b.box(p + Vector3(0, 0.24, 0.24), Vector3(0.145, 0.15, 0.14), DARK_WOOD)
		b.box(p + Vector3(0, 0.28, 0.20), Vector3(0.24, 0.04, 0.061), DARK_WOOD)


static func _fishery(b: MeshBatch) -> void:
	_yard(b, 1.38, 1.35, TURF)
	for i in 9:
		_box(b, -0.09, 0.117, -0.96 + i * 0.25, 2.13, 0.11, 0.23, _variation(PALE_WOOD, i))
	for x in [-1.09, 0.90]:
		for z in [-0.87, 1.11]:
			b.drum(Vector3(x, 0, z), 0.080, 0.071, 0.35, TIMBER, 6)
	_cottage(b, Vector3(-0.34, 0.18, -0.30), 1.29, 1.22, 0.89, 0.52, Color("#c0ae88"), Color("#627975"), false)
	var a := Vector3(0.51, 0.18, 0.18)
	var c := Vector3(0.91, 0.18, 1.04)
	for p: Vector3 in [a, c]:
		b.beam(p, p + Vector3.UP * 1.11, 0.059, 0.065, TIMBER)
	for i in 6:
		var u := i / 5.0
		var high := 1.05 - sin(PI * u) * 0.15
		var p := a.lerp(c, u)
		b.beam(p + Vector3.UP * high, p + Vector3.UP * (high - 0.47), 0.023, 0.025, CUT_WOOD)
		if i < 5:
			var v := (i + 1) / 5.0
			var next := a.lerp(c, v)
			var next_high := 1.05 - sin(PI * v) * 0.15
			for j in 4:
				var down := j * 0.152
				b.beam(p + Vector3.UP * (high - down), next + Vector3.UP * (next_high - down), 0.025, 0.025, CUT_WOOD)
	_barrel(b, Vector3(-0.72, 0.18, 0.76), 0.77)
	_crate(b, Vector3(-0.07, 0.18, 0.88))


static func _well(b: MeshBatch) -> void:
	_yard(b, 1.02, 1.04, Color("#b4aa8e"))
	var center := Vector3.UP * 0.04
	b.drum(center + Vector3.UP * 0.44, 0.51, 0.51, 0.01, DARK, 10)
	for row in 3:
		for i in 10:
			var angle := (i + 0.5 * (row % 2)) * TAU / 10
			var v := Vector3(sin(angle), 0, cos(angle))
			b.box(center + v * 0.52 + Vector3.UP * (0.10 + row * 0.186), Vector3(0.33, 0.181, 0.18), _variation(STONE, i + 2 * row), Basis(Vector3.UP, angle))
	for x in [-0.57, 0.57]:
		b.box(Vector3(x, 0.98, 0), Vector3(0.12, 1.48, 0.12), TIMBER)
	b.beam(Vector3(-0.71, 1.28, 0), Vector3(0.72, 1.28, 0), 0.09, 0.09, TIMBER)
	b.beam(Vector3(0, 1.28, 0), Vector3(0, 0.65, 0), 0.025, 0.025, CUT_WOOD)
	b.drum(Vector3(0, 0.58, 0), 0.1, 0.13, 0.15, PALE_WOOD, 7)
	_gable(b, Vector3.ZERO, 1.65, 0.98, 1.54, 0.53, Color("#84918a"))
