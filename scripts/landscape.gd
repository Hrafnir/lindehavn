extends Node3D

## All terrain details are batched into a handful of meshes for the web renderer.
## Map positions are (world X, world Z). The river runs along the western edge.

const WATER_LEVEL := -0.41
const BRIDGE_Z := 3.0
const MAP_MIN := Vector2(-14.0, -13.0)
const MAP_MAX := Vector2(20.0, 13.0)
const GRASS_DARK := Color("#64845a")
const GRASS_LIGHT := Color("#96aa72")
const BANK_SAND := Color("#c2b18a")
const TIMBER := Color("#806340")
const STONE := Color("#979a87")
# Alpha in the opaque vertex colors identifies plants, independently of bark,
# rocks and farm props that share their batched meshes.
const MEADOW_TAG := 0.10
const LEAF_TAG := 0.35
const NEEDLE_TAG := 0.65
const SEASON_SHADER := """
shader_type spatial;
uniform int season = 1;
varying vec3 tint;

void vertex() {
	vec3 src = COLOR.rgb;
	float tag = COLOR.a;
	float lightness = dot(src, vec3(0.25, 0.56, 0.19));
	tint = src;
	if (tag < 0.85) {
		bool grass = tag < 0.20;
		bool leaf = tag >= 0.20 && tag < 0.50;
		float vegetation = grass ? smoothstep(-0.01, 0.055, src.g - src.r) : 1.0;
		if (season == 1) {
			tint = mix(src, src * vec3(0.80, 0.99, 0.81), vegetation);
		} else if (season == 2) {
			if (grass) {
				vec3 straw = vec3(0.73, 0.59, 0.33) * (0.53 + lightness);
				tint = mix(src, straw, 0.81 * vegetation);
			} else if (leaf) {
				float warm = smoothstep(-0.13, 0.07, src.r - src.g);
				vec3 autumn = mix(vec3(0.79, 0.60, 0.24), vec3(0.72, 0.35, 0.16), warm);
				tint = autumn * (0.52 + lightness);
			}
		} else {
			float drift = 0.53 + 0.26 * sin(VERTEX.x * 0.36 + VERTEX.z * 0.15)
				+ 0.22 * cos(VERTEX.z * 0.43 - VERTEX.x * 0.19);
			vec3 snow = vec3(0.78, 0.84, 0.85) * (0.93 + 0.10 * drift);
			if (grass) {
				vec3 stubble = vec3(0.53, 0.54, 0.45) * (0.56 + lightness);
				float cover = smoothstep(0.04, 0.71, drift) * smoothstep(-0.54, -0.08, VERTEX.y);
				tint = mix(stubble, snow, cover);
			} else {
				vec3 crown = leaf ? vec3(0.46, 0.45, 0.38) * (0.55 + lightness) : src * vec3(0.74, 0.83, 0.87);
				float cap = smoothstep(0.12, 0.73, NORMAL.y) * (0.35 + 0.58 * drift);
				tint = mix(crown, snow, cap);
			}
		}
	}
	if (!OUTPUT_IS_SRGB) {
		tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), tint));
	}
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
"""
const WATER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 p;
float hash(vec2 n) { return fract(sin(dot(n, vec2(41.23, 68.71))) * 19495.47); }
void vertex() { p = VERTEX; }
void fragment() {
	vec2 q = vec2(p.x + .14 * sin(p.z * .46), p.z);
	vec2 g = q * vec2(1.75, .72);
	g.y -= TIME * .29;
	vec2 cell = floor(g);
	float seed = hash(cell);
	vec2 f = fract(g) - vec2(.5 + .17 * sin(seed * 12.), .5);
	float arc = f.x + .032 * cos(f.y * 11.0 + seed * 6.28);
	float aa = clamp(fwidth(arc), .015, .15);
	float dash = (1.0 - smoothstep(.019, .019 + aa, abs(arc))) *
		(1.0 - smoothstep(.16, .32, abs(f.y))) * smoothstep(.63, .84, seed);
	float fleck = sin(q.y * .78 - TIME * .30 + 1.7 * cos(q.x * .60));
	vec3 c = COLOR.rgb * (1. + .026 * fleck);
	ALBEDO = mix(c, vec3(.60, .82, .73), .30 * dash);
}
"""

class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color, outward: Vector3) -> void:
		gradient(a, b, c, tint, tint, tint, outward)

	func gradient(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 0.000000001:
			return
		n = n.normalized()
		if n.dot(outward) < 0.0:
			points.append(a)
			points.append(c)
			points.append(b)
			colors.append(ca)
			colors.append(cc)
			colors.append(cb)
			n = -n
		else:
			points.append(a)
			points.append(b)
			points.append(c)
			colors.append(ca)
			colors.append(cb)
			colors.append(cc)
		for i in 3:
			normals.append(n)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, outward: Vector3) -> void:
		tri(a, b, c, tint, outward)
		tri(a, c, d, tint, outward)

	func mesh() -> ArrayMesh:
		var result := ArrayMesh.new()
		if points.is_empty():
			return result
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return result

var _rng := RandomNumberGenerator.new()
var _mat: StandardMaterial3D
var _seasonal_meshes: Array[MeshInstance3D] = []
var _season_material: ShaderMaterial
var _season := 0
var _road_mesh: MeshInstance3D
var _bridge_parts: Array[MeshInstance3D] = []
var _bridge_visible := false
var _built := false

func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 481391
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 1.0
	var ground := Batch.new()
	var water := Batch.new()
	_valley(ground, water)
	_seasonal_meshes.append(_install("Eng og elvebredder", ground, _mat, false))
	var shader := Shader.new()
	shader.code = WATER_SHADER
	var water_mat := ShaderMaterial.new()
	water_mat.shader = shader
	_install("Elv", water, water_mat, false)
	_bridge_and_tracks()
	_woodland()
	_meadow()
	if _season != 0:
		_apply_season()

func set_season(index: int) -> void:
	var requested := clampi(index, 0, 3)
	if _season == requested:
		return
	_season = requested
	if _built:
		_apply_season()

func set_bridge_visible(enabled: bool) -> void:
	_bridge_visible = enabled
	for part in _bridge_parts:
		part.visible = enabled

func _apply_season() -> void:
	var material: Material = _mat
	if _season != 0:
		if not _season_material:
			var shader := Shader.new()
			shader.code = SEASON_SHADER
			_season_material = ShaderMaterial.new()
			_season_material.shader = shader
		_season_material.set_shader_parameter("season", _season)
		material = _season_material
	for plant_mesh in _seasonal_meshes:
		if plant_mesh.material_override != material:
			plant_mesh.material_override = material

func _river_x(z: float) -> float:
	return -20.2 + 1.95 * sin(0.105 * z + 0.32) + 0.42 * sin(0.246 * z - 0.4)

func _river_radius(z: float) -> float:
	return 3.05 + 0.3 * cos(z * 0.17) + 0.27 * sin(z * 0.096)

func ground_height(x: float, z: float) -> float:
	var river_edge := absf(x - _river_x(z)) - _river_radius(z)
	var shore := lerpf(-1.12, 0.0, smoothstep(-1.25, 1.02, river_edge))
	var clearing := maxf(maxf(-14.0 - x, x - 20.0), absf(z) - 13.0)
	var hill := smoothstep(0.0, 14.0, clearing) * maxf(0.0, 1.10 + 0.85 * sin(x * 0.19 - z * 0.072) + 0.76 * cos(z * 0.22 + x * 0.12))
	var highland := smoothstep(31.0, 67.0, maxf(absf(x), absf(z))) * (4.7 + 2.4 * sin(0.134 * x + 0.086 * z) + 1.3 * cos(z * 0.18))
	return shore + (hill + highland) * smoothstep(0.65, 6.0, river_edge)

func is_buildable(pos: Vector2, radius: float = 1.4) -> bool:
	var away := absf(pos.x - _river_x(pos.y)) - _river_radius(pos.y)
	return pos.x >= MAP_MIN.x and pos.x <= MAP_MAX.x and pos.y >= MAP_MIN.y and pos.y <= MAP_MAX.y and away >= radius + 0.9

func _land_color(x: float, z: float) -> Color:
	var bank := absf(x - _river_x(z)) - _river_radius(z)
	var value := 0.48 + 0.17 * sin(0.34 * x + 0.15 * z) + 0.12 * sin(0.70 * z - 0.21 * x) + 0.15 * cos(0.17 * x - 0.2 * z)
	var col := GRASS_DARK.lerp(GRASS_LIGHT, value)
	var surface := BANK_SAND.lerp(col, smoothstep(-0.10, 1.75, bank))
	surface.a = MEADOW_TAG
	return surface

func _valley(ground: Batch, water: Batch) -> void:
	var last_row := PackedVector3Array()
	var last_color := PackedColorArray()
	var water_prev := PackedVector3Array()
	var palette := [Color("#b1c19a"), Color("#78adb0"), Color("#508d96"), Color("#487f8c"), Color("#5a989d"), Color("#80afb0"), Color("#b1c19a")]
	for row_i in 93:
		var z := -92.0 + row_i * 2.0
		var center := _river_x(z)
		var radius := _river_radius(z)
		var left := center - radius
		var right := center + radius
		var xx := PackedFloat32Array()
		for col in 17:
			xx.append(lerpf(-93.0, left - 1.7, col / 17.0))
		for offset in [-1.7, -0.65, 0.0, 0.7]:
			xx.append(left + offset)
		xx.append(center)
		for offset in [-0.7, 0.0, 0.65, 1.7]:
			xx.append(right + offset)
		for col in range(1, 41):
			var t := col / 40.0
			xx.append(lerpf(right + 1.7, 93.0, t))
		var current := PackedVector3Array()
		var colors := PackedColorArray()
		for i in xx.size():
			var x := xx[i]
			var stagger := 0.38 * sin(float(i * 756 + row_i * 201)) if ((i < 16) or (i > 26 and i < xx.size() - 1)) else 0.0
			var vz := z + stagger
			current.append(Vector3(x, ground_height(x, vz), vz))
			colors.append(_land_color(x, vz))
		if row_i > 0:
			for i in range(1, current.size()):
				ground.gradient(last_row[i-1], last_row[i], current[i], last_color[i-1], last_color[i], colors[i], Vector3.UP)
				ground.gradient(last_row[i-1], current[i], current[i-1], last_color[i-1], colors[i], colors[i-1], Vector3.UP)
		last_row = current
		last_color = colors
		var water_row := PackedVector3Array()
		for f in [-1.04, -0.80, -0.40, 0.0, 0.43, 0.8, 1.04]:
			water_row.append(Vector3(center + radius * f, WATER_LEVEL, z))
		if row_i > 0:
			for i in range(1, water_row.size()):
				water.gradient(water_prev[i-1], water_prev[i], water_row[i], palette[i-1], palette[i], palette[i], Vector3.UP)
				water.gradient(water_prev[i-1], water_row[i], water_row[i-1], palette[i-1], palette[i], palette[i-1], Vector3.UP)
		water_prev = water_row

func _install(title: String, batch: Batch, material: Material, casts_shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	if not batch.points.is_empty():
		node.mesh = batch.mesh()
		node.material_override = material
	if not casts_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _at(pos: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(pos.x, ground_height(pos.x, pos.y) + lift, pos.y)

func _point(x: float, z: float, lift: float = 0.0) -> Vector3:
	return Vector3(x, ground_height(x, z) + lift, z)

## A tapered polygon, used for branches, bridge posts and handrails.
func _pole(batch: Batch, start: Vector3, end: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
	var axis := (end - start).normalized()
	var e := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.85 else Vector3.UP).normalized()
	var other := axis.cross(e)
	for i in sides:
		var angle := TAU * i / sides
		var next := TAU * (i + 1) / sides
		var d1 := e * cos(angle) + other * sin(angle)
		var d2 := e * cos(next) + other * sin(next)
		batch.quad(start + d1*r0, start + d2*r0, end + d2*r1, end + d1*r1, col, d1 + d2)
		if r1 > 0.02:
			batch.tri(end, end + d1*r1, end + d2*r1, col.lightened(0.04), axis)

func _stone(batch: Batch, at: Vector3, size: Vector3, col: Color) -> void:
	_crown(batch, at, size, col, 6, 0.10)

## Four irregular rings form chipped stone or a rounded, faceted tree crown.
func _crown(batch: Batch, base: Vector3, size: Vector3, col: Color, sides: int, irregularity: float) -> void:
	var old := PackedVector3Array()
	var spin := _rng.randf_range(0, TAU)
	for ring in 3:
		var factor: float = [0.64, 1.0, 0.68][ring]
		var y: float = [0.05, 0.45, 0.81][ring]
		var ring_points := PackedVector3Array()
		for k in sides:
			var f := factor * _rng.randf_range(1.0 - irregularity, 1.0 + irregularity)
			var angle := spin + TAU * (k + ring * 0.21) / sides
			ring_points.append(base + Vector3(cos(angle)*size.x*f, size.y*(y + _rng.randf_range(-0.055, 0.055)), sin(angle)*size.z*f))
		for k in sides:
			var nxt := (k + 1) % sides
			var outward := ((ring_points[k] + ring_points[nxt]) * 0.5) - base
			outward.y = 0
			if ring == 0:
				batch.tri(base - Vector3.UP * size.y * 0.09, ring_points[k], ring_points[nxt], col.darkened(0.10), Vector3.DOWN)
			else:
				var tint := col.lightened(_rng.randf_range(-0.035, 0.04) + (ring-1)*0.045)
				batch.quad(old[k], old[nxt], ring_points[nxt], ring_points[k], tint, outward)
			if ring == 2:
				batch.tri(base + Vector3.UP * size.y, ring_points[nxt], ring_points[k], col.lightened(_rng.randf_range(0.06, 0.12)), Vector3.UP)
		old = ring_points

func _conifer(batch: Batch, foot: Vector3, h: float) -> void:
	var bark := Color("#665e4c")
	_pole(batch, foot, foot + Vector3.UP * h * 0.6, 0.055 * h, 0.025 * h, 5, bark)
	var shade := Color("#476f59").lerp(Color("#739169"), _rng.randf_range(0.0, 0.65))
	shade.a = NEEDLE_TAG
	var spin := _rng.randf_range(0, TAU)
	for layer in 3:
		var edges := PackedVector3Array()
		var y := h * (0.22 + layer * 0.225)
		var r := h * (0.285 - layer * 0.065)
		var summit := foot + Vector3(0.02, minf(h, y + h * (0.445 - layer * 0.035)), -0.05)
		for j in 8:
			var angle := spin + TAU * (j + layer * 0.29) / 8.0
			edges.append(foot + Vector3(cos(angle)*r, y + _rng.randf_range(-0.13,0.13), sin(angle)*r))
		for j in 8:
			var k := (j + 1) % 8
			var face := shade.lightened(0.044 * layer + _rng.randf_range(-0.022,0.02))
			batch.tri(edges[j], edges[k], summit, face, (edges[j] + edges[k])*0.5 - foot)
			batch.tri(edges[k], edges[j], foot + Vector3.UP * (y - 0.15), shade.darkened(0.10), Vector3.DOWN)

func _broadleaf(batch: Batch, ground: Vector3, h: float, birch: bool) -> void:
	var bark := Color("#d7d3b6") if birch else Color("#746447")
	var green := Color("#62835b").lerp(Color("#a8ac65"), _rng.randf_range(0.12, 0.8))
	if _rng.randf() < 0.12:
		green = Color("#a5a05c").lerp(Color("#bba060"), _rng.randf())
	green.a = LEAF_TAG
	var twin := ground + Vector3(0.12, h * 0.54, 0.03)
	_pole(batch, ground, twin + Vector3.UP * 0.25, h * 0.048, h * 0.03, 6, bark)
	var direction := Vector3(cos(h * 11.8), 0, sin(h * 11.8))
	for sign_i in [-1.0, 1.0]:
		var arm: Vector3 = direction * float(sign_i) * h * 0.175
		var end := twin + arm + Vector3.UP * h * 0.075
		_pole(batch, ground.lerp(twin, 0.65), end, h * 0.032, h * 0.017, 4, bark)
		_crown(batch, end - Vector3.UP * h * 0.14, Vector3(h * 0.255, h * 0.39, h * 0.25), green, 7, 0.12)
	var r := h * (0.21 if birch else 0.28)
	_crown(batch, twin + Vector3.UP * h * 0.054, Vector3(r, h * 0.43, r * 0.98), green.lightened(0.045), 7, 0.13)

func _woodland() -> void:
	# Irregular groves preserve view corridors. Near-side trees are shorter.
	var groves := [
		[Vector2(-29,-14), Vector2(5,10), 30], [Vector2(-31,7), Vector2(6,8), 31],
		[Vector2(-28,23), Vector2(7,6), 20], [Vector2(-16,-23), Vector2(6,5), 17],
		[Vector2(3,-24), Vector2(8,6), 24], [Vector2(19,-22), Vector2(8,6), 23],
		[Vector2(29,-9), Vector2(5,6), 17], [Vector2(34,11), Vector2(5,9), 24],
		[Vector2(15,27), Vector2(7,3), 13], [Vector2(-7,26), Vector2(7,4), 17],
		[Vector2(-45,-38), Vector2(15,8), 50], [Vector2(-8,-44), Vector2(16,8), 55],
		[Vector2(29,-42), Vector2(16,8), 49], [Vector2(-46,9), Vector2(8,22), 42]
	]
	for group_i in groves.size():
		var g: Array = groves[group_i]
		var geom := Batch.new()
		var placed: Array[Vector2] = []
		var center: Vector2 = g[0]
		var spread: Vector2 = g[1]
		for attempt in int(g[2]) * 4:
			if placed.size() >= int(g[2]):
				break
			var p := center + Vector2.from_angle(_rng.randf_range(0,TAU)) * sqrt(_rng.randf()) * spread
			if absf(p.x - _river_x(p.y)) < _river_radius(p.y) + 1.2 or absf(p.y - BRIDGE_Z) < 2.0 and p.x < -13.0:
				continue
			if p.x >= -14.6 and p.x <= 21.0 and absf(p.y) < 15.6:
				continue
			var crowded := false
			for peer in placed:
				if p.distance_squared_to(peer) < 1.45:
					crowded = true
					break
			if crowded:
				continue
			placed.append(p)
			var h := _rng.randf_range(2.1,4.65)
			if p.y > 12.0 or p.x > 20.0:
				h *= 0.83
			if _rng.randf() < 0.43:
				_conifer(geom, _at(p), h*1.16)
			else:
				_broadleaf(geom, _at(p), h, _rng.randf() < 0.25)
		_seasonal_meshes.append(_install("Treklynge %d" % group_i, geom, _mat))

func _meadow() -> void:
	var soft := Batch.new()
	var detail := Batch.new()
	for i in 340:
		var p := Vector2(_rng.randf_range(-34,35), _rng.randf_range(-31,31))
		var bank := absf(p.x - _river_x(p.y)) - _river_radius(p.y)
		if bank < 0.85 or (p.x < -13.0 and absf(p.y - BRIDGE_Z) < 1.5):
			continue
		var inside := is_buildable(p, 0.0)
		var col := Color("#81935c").lerp(Color("#a6a568"), _rng.randf())
		col.a = MEADOW_TAG
		for j in _rng.randi_range(2,6):
			var q := p + Vector2(_rng.randf_range(-0.48,0.48),_rng.randf_range(-0.32,0.32))
			var pt := _at(q, 0.007)
			var scale := _rng.randf_range(0.40,1.0) if inside else _rng.randf_range(0.65,1.4)
			for k in 3:
				var yaw := TAU * k/3.0 + i*1.6
				var gap := Vector3(cos(yaw), 0, sin(yaw))*0.055*scale
				var tip := pt + Vector3(gap.z, _rng.randf_range(0.14,0.33)*scale, -gap.x)
				detail.tri(pt - gap, pt+gap, tip, col, Vector3(0.2,0.3,0.9))
				# The back of each blade is visible when the player rotates the view.
				detail.tri(pt - gap, pt+gap, tip, col, Vector3(-0.2,-0.3,-0.9))
		if not inside and _rng.randf() < 0.22:
			_stone(soft, _at(p, -0.03), Vector3(.22,.21,.19), STONE)
	for i in 165:
		var z := _rng.randf_range(-47,47)
		if absf(z - BRIDGE_Z) < 1.8:
			continue
		var sign_x := -1.0 if i % 2 == 0 else 1.0
		var x := _river_x(z) + sign_x * (_river_radius(z) + _rng.randf_range(-0.7,0.82))
		var foot := _point(x,z,-0.015)
		if i % 6 == 0:
			var s := _rng.randf_range(0.17,0.40)
			_stone(soft, foot, Vector3(s*1.5,s,s), STONE.lightened(_rng.randf_range(0,0.14)))
		else:
			_reeds(soft, foot)
	_install("Siv og stein", soft, _mat)
	_seasonal_meshes.append(_install("Enggress", detail, _mat, false))

func _reeds(batch: Batch, origin: Vector3) -> void:
	for j in 5:
		var v := Vector3(_rng.randf_range(-0.16,0.16),0,_rng.randf_range(-0.16,0.16))
		var a := origin + v
		var end := a + Vector3.UP * _rng.randf_range(0.32,0.68) + v * 0.65
		var color := Color("#8c9661").lerp(Color("#b1a669"), _rng.randf())
		_pole(batch, a, end, 0.021, 0.014, 3, color)
		if j % 2 == 0:
			_pole(batch, end-Vector3.UP*0.06, end+Vector3.UP*0.05, 0.034, 0.026, 4, Color("#8a7251"))

func _bridge_and_tracks() -> void:
	var bridge := Batch.new()
	var approach := Batch.new()
	var mid := _river_x(BRIDGE_Z)
	var radius := _river_radius(BRIDGE_Z) + 0.94
	var start := mid - radius
	var end := mid + radius
	var top_height := func(f: float) -> float: return 0.105 + 0.39 * sin(PI * f)
	for i in 32:
		var f := i/32.0
		var nx := (i+0.957)/32.0
		var a := Vector3(lerpf(start,end,f), top_height.call(f), BRIDGE_Z)
		var b := Vector3(lerpf(start,end,nx), top_height.call(nx), BRIDGE_Z)
		var side := Vector3.BACK * (0.86 + _rng.randf_range(-0.02,0.02))
		var tint := TIMBER.lightened(_rng.randf_range(0.10,0.22))
		bridge.quad(a-side, b-side, b+side, a+side, tint, Vector3.UP)
		for dir in [-1.0,1.0]:
			var edge: Vector3 = side * float(dir)
			bridge.quad(a+edge,b+edge,b+edge-Vector3.UP*.12,a+edge-Vector3.UP*.12,tint.darkened(0.12),edge)
	for sign_z in [-1.0, 1.0]:
		var old := Vector3.ZERO
		for i in 7:
			var f := i/6.0
			var pt := Vector3(lerpf(start,end,f), top_height.call(f), BRIDGE_Z+0.82*float(sign_z))
			var lower := pt - Vector3.UP * 0.16
			if i in [1,3,5]:
				lower.y = -1.3
			_pole(bridge,lower,pt+Vector3.UP*0.65,0.078,0.066,5,TIMBER.darkened(0.09))
			if i > 0:
				for rail in [-0.15,0.29,0.57]:
					_pole(bridge,old+Vector3.UP*rail,pt+Vector3.UP*rail,0.068 if rail<0 else 0.043,0.05,4,TIMBER)
			old = pt
	var west := PackedVector2Array([Vector2(start,BRIDGE_Z),Vector2(start-2.1,BRIDGE_Z), Vector2(-28.2,3.45), Vector2(-32.4,6.3),Vector2(-36,7.8)])
	var east := PackedVector2Array([Vector2(end,BRIDGE_Z),Vector2(-13.8,BRIDGE_Z)])
	_add_road(approach, west, 1.43, 0.034)
	_add_road(approach, east, 1.43, 0.034)
	_bridge_parts.append(_install("Lindebrua", bridge, _mat))
	_bridge_parts.append(_install("Bruvegen", approach, _mat, false))
	set_bridge_visible(_bridge_visible)

## Roads can be re-supplied when buildings change. Individual segments and
## longer polylines can be mixed in the array.
func set_roads(segments: Array, width: float = 1.15) -> void:
	if not _built:
		build()
	var batch := Batch.new()
	for segment in segments:
		var line := PackedVector2Array(segment)
		if line.size() > 1:
			_add_road(batch, line, width, 0.053)
	if not is_instance_valid(_road_mesh):
		_road_mesh = _install("Bygater", batch, _mat, false)
	else:
		_road_mesh.mesh = batch.mesh() if not batch.points.is_empty() else null
		_road_mesh.material_override = _mat

func _add_road(batch: Batch, line: PackedVector2Array, width: float, lift: float) -> void:
	var edge_color := Color("#a49676")
	var road_color := Color("#b8a784")
	for k in range(1,line.size()):
		var a := line[k-1]
		var b := line[k]
		var length := a.distance_to(b)
		if length < 0.025:
			continue
		var orth := (b-a).normalized().orthogonal()
		var steps := maxi(1, ceili(length))
		var prev := PackedVector3Array()
		for i in steps+1:
			var p := a.lerp(b,i/float(steps))
			var phase := p.dot(Vector2(4.37,2.78))
			var row := PackedVector3Array()
			for offset in [-0.50,-0.36,0.36,0.50]:
				var edge := float(offset) * width * (1.0 + 0.042*sin(phase+3.2*float(offset)))
				row.append(_at(p + orth*edge, lift))
			if i > 0:
				for j in 3:
					var ca := edge_color if j == 0 else road_color
					var cb := edge_color if j == 2 else road_color
					batch.gradient(prev[j],prev[j+1],row[j+1],ca,cb,cb,Vector3.UP)
					batch.gradient(prev[j],row[j+1],row[j],ca,cb,ca,Vector3.UP)
			prev = row
	for p in line:
		var center := _at(p,lift+0.004)
		for i in 10:
			var a := _at(p + Vector2.from_angle(TAU*i/10.0)*width*.48, lift+.003)
			var b := _at(p + Vector2.from_angle(TAU*(i+1)/10.0)*width*.48,lift+.003)
			batch.gradient(center,a,b,road_color,road_color,road_color,Vector3.UP)
