extends Node3D

const Art = preload("res://scripts/architecture.gd")
const B = Art.MeshBatch
const SOIL := Color("#977654")
const DEEP_SOIL := Color("#80684c")
const GRASS := Color("#96a16a")
const LEAF := Color("#627b4f")
const WHEAT := Color("#d6a54b")
const RIPE := Color("#e6bf65")
const GREEN_GRAIN := Color("#a6a65d")
const STONE := Color("#b0a38c")
const TIMBER := Art.TIMBER
const WOOD := Art.PALE_WOOD
const CREAM := Color("#ecd6ad")
const TEAL := Color("#48827c")
const RUST := Color("#b25a42")

var _meshes := {}
var _material := StandardMaterial3D.new()
var _pieces := {}


## Decorative outfields and the market give way when a neighbour is built.
## Only newly exposed or removed lots require a scene-tree change.
func build(sim) -> void:
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 1.0
	var occupied := {}
	var wanted := {}
	for building in sim.buildings:
		occupied[building.pos] = true
	for site in sim.get_gather_sites():
		occupied[site.pos] = true
	for building in sim.buildings:
		var pos: Vector2 = building.pos
		if not building.active:
			continue
		match String(building.type):
			"house":
				wanted[pos] = "home%d" % (int(building.id) % 4)
			"storehouse":
				wanted[pos] = "warehouse"
				if pos == Vector2.ZERO:
					_add_empty(wanted, occupied, Vector2(0, -5), "market")
			"farm":
				wanted[pos] = "farmyard"
				if pos == Vector2(10,-5):
					_add_empty(wanted, occupied, pos + Vector2(0,-5), "wheat")
					_add_empty(wanted, occupied, pos + Vector2(5,0), "barley")
					_add_empty(wanted, occupied, pos + Vector2(5,-5), "oats")
			"woodcutter":
				wanted[pos] = "timberyard"
				if pos == Vector2(-10,-5):
					_add_empty(wanted, occupied, pos + Vector2(0,-5), "copse")
			"orchard":
				wanted[pos] = "orchard"
			"well":
				wanted[pos] = "villagegreen"
			"quarry":
				wanted[pos] = "stones"
	# These glades are cleared as their lots become part of the settlement.
	for pos: Vector2 in [Vector2(-10,-5),Vector2(5,-10),Vector2(15,5)]:
		_add_empty(wanted,occupied,pos,"woodland")
	for pos: Vector2 in [Vector2(0,-10),Vector2(-10,5),Vector2(10,0)]:
		_add_empty(wanted,occupied,pos,"outcrop")
	for pos in _pieces.keys():
		var existing: MeshInstance3D = _pieces[pos]
		if not wanted.has(pos) or existing.get_meta("detail") != wanted[pos]:
			remove_child(existing)
			existing.queue_free()
			_pieces.erase(pos)
	for pos: Vector2 in wanted:
		if _pieces.has(pos):
			continue
		var key: String = wanted[pos]
		if not _meshes.has(key):
			var batch := B.new()
			_draw(batch, key)
			_meshes[key] = batch.build(_material)
		var piece := MeshInstance3D.new()
		piece.name = "%s_%d_%d" % [key, int(pos.x), int(pos.y)]
		piece.mesh = _meshes[key]
		piece.position = Vector3(pos.x, 0.012, pos.y)
		piece.set_meta("detail", key)
		add_child(piece)
		_pieces[pos] = piece


func _add_empty(wanted: Dictionary, occupied: Dictionary, pos: Vector2, kind: String) -> void:
	if not occupied.has(pos):
		wanted[pos] = kind


func _draw(b: B, kind: String) -> void:
	match kind:
		"woodland":
			_pine(b,Vector3(-1.42,0,-0.75),3.13,4)
			_linden(b,Vector3(1.1,0,-1.1),2.52,8)
			_pine(b,Vector3(0.05,0,0.72),1.84,2)
			_bush(b,Vector3(-0.75,0,1.37),0.47,1)
		"outcrop":
			Art._rock(b,Vector3(0.57,0,-0.67),0.62,0.60,Color("#929582"),7)
			Art._rock(b,Vector3(-0.27,0,-0.52),0.36,0.34,Color("#aba899"),1)
			_linden(b,Vector3(-1.14,0,-1.29),1.76,3)
			_bush(b,Vector3(0,0,0.18),0.39,4)
		"home0", "home1", "home2", "home3":
			_home(b, int(kind.right(1)))
		"farmyard":
			_vegetables(b, Vector3(-1.58, 0, -0.27), 0.60, 2.85, 1)
			_haystack(b, Vector3(1.56, 0.025, -1.23), 0.55)
			Art._fence(b, Vector3(-1.95, 0, -1.76), Vector3(1.82, 0, -1.76), 5)
		"wheat", "barley", "oats":
			_farmland(b, kind)
		"warehouse":
			_cobbles(b, Vector3(-1.52, 0, 0.08), 1.02, 3.09, 3)
			_handcart(b, Vector3(-1.56, 0.06, -0.31), true)
			Art._barrel(b, Vector3(-1.61, 0.05, 1.25), 0.94)
			Art._barrel(b, Vector3(-1.85, 0.05, 0.93), 0.75)
			Art._crate(b, Vector3(1.05, 0.04, -1.44), true)
			Art._crate(b, Vector3(0.52, 0.04, -1.59))
			_sign(b, Vector3(-1.03, 0.04, 1.57))
		"market":
			_market(b)
		"villagegreen":
			_cobbles(b, Vector3(0,0,-0.10), 3.49, 3.29, 9)
			_linden(b, Vector3(1.43, 0.04, -0.84), 1.65, 5)
			Art._bench(b, Vector3(0.99, 0.05, 0.93))
			Art._bench(b, Vector3(-0.93, 0.05, -1.19))
			_bush(b, Vector3(-1.32, 0.045, 0.85), 0.40, 2)
			_bush(b, Vector3(-1.33, 0.045, 0.38), 0.35, 4)
		"timberyard":
			_pine(b, Vector3(-1.51, 0, -1.35), 2.33, 1)
			_pine(b, Vector3(0.99, 0, -1.52), 2.75, 4)
			_pine(b, Vector3(1.63, 0, -0.87), 1.36, 9)
			Art._stump(b, Vector3(-1.61, 0, 0.61), false)
			Art._log_pile(b, Vector3(0.95, 0.02, 0.92), 3)
		"copse":
			_pine(b, Vector3(-1.12,0,-1.04),3.05,2)
			_pine(b, Vector3(0.95,0,-0.82),2.70,6)
			_pine(b, Vector3(0.15,0,0.22),2.07,7)
			_linden(b, Vector3(-1.05,0,0.98),1.60,3)
			Art._stump(b, Vector3(1.43,0,0.88), false)
			_bush(b, Vector3(0.41, 0, 1.48), 0.55, 6)
		"orchard":
			Art._fence(b, Vector3(-1.83, 0, -1.72), Vector3(1.80, 0, -1.72), 5)
			Art._fence(b, Vector3(1.80, 0, -1.72), Vector3(1.80, 0, 1.50), 5)
			Art._tree(b, Vector3(-1.38,0,0.71), 1.23, 4)
			Art._tree(b, Vector3(1.32,0,-1.12), 1.31, 7)
			Art._tree(b, Vector3(1.37,0,0.68), 1.11, 9)
			Art._crate(b, Vector3(-1.20,0.03,1.43), true)
		"stones":
			Art._rock(b, Vector3(-1.31,0,-1.20),0.61,0.78,Color("#96948b"),3)
			Art._rock(b, Vector3(-1.58,0,-0.51),0.43,0.38,Color("#bcb3a0"),7)
			Art._rock(b, Vector3(1.28,0,-1.17),0.51,0.46,Color("#a8a69a"),4)
			Art._rock(b, Vector3(1.56,0,-0.72),0.32,0.31,Color("#999387"),6)


func _home(b: B, variant: int) -> void:
	var side := -1.0 if variant % 2 == 0 else 1.0
	_vegetables(b, Vector3(side * 1.54, 0, -0.22), 0.72, 2.41, variant)
	var back := Vector3(0, 0.03, -1.74)
	Art._fence(b, back + Vector3.LEFT * 1.85, back + Vector3.RIGHT * 1.86, 5)
	Art._fence(b, Vector3(side * 1.90,0.02,-1.73), Vector3(side * 1.90,0.02,1.21), 4)
	_linden(b, Vector3(-side * 1.39, 0.01, -1.19), 1.44 + 0.14 * variant, variant + 1)
	_bush(b, Vector3(-side * 1.47, 0.005, 0.35), 0.37, variant)
	_bush(b, Vector3(-side * 1.52, 0.005, 0.75), 0.29, variant + 2)
	if variant == 0 or variant == 3:
		_clothesline(b, Vector3(-0.88,0,-1.40), Vector3(0.87,0,-1.40), variant)
	else:
		Art._sack(b, Vector3(side * 1.34,0.01,1.24), 0.75)
		Art._crate(b, Vector3(side * 1.61,0.01,1.20), variant == 2)


func _clothesline(b: B, a: Vector3, c: Vector3, v: int) -> void:
	for p: Vector3 in [a, c]:
		b.beam(p, p + Vector3.UP * 1.22, 0.055, 0.052, WOOD)
	b.beam(a + Vector3.UP * 1.14, c + Vector3.UP * 1.14, 0.021, 0.022, TIMBER)
	for i in 4:
		var p := a.lerp(c, (i + 0.52) / 4.0) + Vector3.UP * 0.96
		var col: Color = [CREAM, TEAL, CREAM, RUST][(i + v) % 4]
		b.box(p, Vector3(0.25 + (i % 2) * 0.055, 0.33 + (i % 3) * 0.055, 0.026), col, Basis(Vector3.RIGHT, 0.08 * i))


func _soil(b: B, p: Vector3, w: float, d: float, col: Color) -> void:
	# A shallow, bevelled patch lets the tilled edge catch the afternoon light.
	var cut := 0.13
	var outline := PackedVector2Array([Vector2(-w/2+cut,-d/2), Vector2(w/2-cut,-d/2),
		Vector2(w/2,-d/2+cut), Vector2(w/2,d/2-cut), Vector2(w/2-cut,d/2),
		Vector2(-w/2+cut,d/2), Vector2(-w/2,d/2-cut), Vector2(-w/2,-d/2+cut)])
	for i in outline.size():
		var a := Vector3(outline[i].x, 0.045, outline[i].y) + p
		var c2 := outline[(i+1)%outline.size()]
		var c := Vector3(c2.x, 0.045, c2.y) + p
		b.tri(p + Vector3.UP * 0.045, c, a, col)
		b.quad(a + Vector3.DOWN * 0.043, a, c, c + Vector3.DOWN * 0.043, col.darkened(0.17))


func _vegetables(b: B, p: Vector3, w: float, d: float, variant: int) -> void:
	_soil(b, p, w, d, DEEP_SOIL)
	var palette := [Color("#74905b"), Color("#89974c"), Color("#657e52"), Color("#976251")]
	var col: Color = palette[variant % palette.size()]
	for line in 2:
		for i in 7:
			var c := p + Vector3((line - 0.5)*w*0.43, 0.045, -d * 0.42 + d * 0.84 * i / 6.0)
			var radius := 0.105 + 0.022 * ((line+i+variant)%3)
			b.drum(c, radius * 0.78, radius, 0.103, col, 5, Vector2.ONE, i)
			b.drum(c + Vector3.UP * 0.103, radius, radius * 0.42, 0.079, col.lightened(0.10), 5, Vector2.ONE, i)
			if variant == 2 and i % 2 == 0:
				b.drum(c + Vector3.UP * 0.18, 0.039, 0.048, 0.043, CREAM, 5)


func _farmland(b: B, kind: String) -> void:
	var wheat := kind == "wheat"
	var green := kind == "oats"
	var crop := GREEN_GRAIN if green else (WHEAT if wheat else Color("#bca459"))
	var p := Vector3(0,0,-0.08)
	_soil(b, p, 4.55, 3.82, Color("#aa8c55") if not green else Color("#97895c"))
	var strips := 7
	# The crop mass is single-sided ridges. Their irregular edges read at overview scale.
	for row in strips:
		var x := -1.88 + row * 0.625
		var color := Art._variation(crop, row*3+2)
		for i in 8:
			var z0 := -1.78 + i * 0.417
			var z1 := z0 + 0.417
			var h0 := 0.22 + ((row*7 + i*3)%5) * 0.031
			var h1 := 0.22 + ((row*7 + (i+1)*3)%5) * 0.031
			var a := Vector3(x-0.232,0.06,z0)
			var e := Vector3(x+0.232,0.06,z0)
			var left := Vector3(x-0.17,h0,z0)
			var right := Vector3(x+0.15,h0*1.03,z0)
			var left1 := Vector3(x-0.17,h1,z1)
			var right1 := Vector3(x+0.15,h1*1.03,z1)
			b.quad(a, Vector3(a.x,a.y,z1), left1, left, color.darkened(0.08))
			b.quad(left, left1, right1, right, Art._variation(color,i*13+row))
			b.quad(right, right1, Vector3(e.x,e.y,z1), e, color)
			if i == 0:
				b.quad(a, left, right, e, color.darkened(0.15))
			if i == 7:
				b.quad(Vector3(a.x,a.y,z1), Vector3(e.x,e.y,z1), right1, left1, color.darkened(0.12))
			for j in 2:
				var head := Vector3(x - 0.09 + j * 0.17, (h0+h1)*0.5, z0 + 0.13 + j*0.17)
				b.drum(head, 0.045, 0.007, 0.16 + ((row + i + j)%3)*0.03, color.lightened(0.12), 4)
	if wheat:
		Art._fence(b, Vector3(-2.15,0,-1.99), Vector3(2.16,0,-1.99), 5)
		_scarecrow(b, Vector3(1.65,0.04,0.87))
	elif green:
		Art._fence(b, Vector3(-2.16,0,-1.99), Vector3(2.13,0,-1.99), 5)
		Art._fence(b, Vector3(2.14,0,-1.98), Vector3(2.14,0,1.64), 4)
	else:
		_haystack(b, Vector3(1.75,0.05,1.10), 0.66)


func _haystack(b: B, p: Vector3, s: float) -> void:
	b.drum(p,0.59*s,0.60*s,0.42*s,WHEAT,9,Vector2(1,0.86))
	b.drum(p+Vector3.UP*0.42*s,0.61*s,0.23*s,0.55*s,RIPE,9,Vector2(1,0.86))
	b.drum(p+Vector3.UP*0.97*s,0.23*s,0.01,0.13*s,WHEAT,9,Vector2(1,0.86))
	b.drum(p+Vector3.UP*0.33*s,0.605*s,0.605*s,0.036*s,SOIL,9,Vector2(1,0.86))


func _scarecrow(b: B, p: Vector3) -> void:
	b.beam(p,p+Vector3.UP*1.50,0.069,0.075,WOOD)
	b.beam(p+Vector3(-0.38,1.01,0),p+Vector3(0.36,1.09,0),0.061,0.065,WOOD)
	b.drum(p+Vector3.UP*0.64,0.175,0.125,0.49,TEAL,6)
	b.drum(p+Vector3.UP*1.13,0.112,0.13,0.18,CREAM,6)
	b.drum(p+Vector3.UP*1.31,0.22,0.15,0.045,WOOD,8)
	b.drum(p+Vector3.UP*1.35,0.13,0.076,0.13,WOOD,8)


static func _linden(b: B, p: Vector3, h: float, seed: int) -> void:
	var green := Art._variation(Color("#829459"),seed)
	b.drum(p,0.085*h,0.054*h,0.58*h,TIMBER,6)
	for i in 3:
		var angle := TAU * i/3.0 + seed
		var offset := Vector3(cos(angle)*h*0.18, h*(0.53+i*0.056), sin(angle)*h*0.17)
		b.beam(p+Vector3.UP*h*0.30,p+offset,0.061*h,0.064*h,TIMBER)
		_crown(b,p+offset,h*0.30,h*(0.31+i*0.027), Art._variation(green,i+seed),i)
	_crown(b,p+Vector3.UP*h*0.76, h*0.27,h*0.31, green.lightened(0.04),seed)


static func _crown(b: B, p: Vector3, r: float, h: float, col: Color, seed: int) -> void:
	b.drum(p-Vector3.UP*h*0.27, r*0.54, r, h*0.43, col, 7, Vector2(1,0.87), seed)
	b.drum(p+Vector3.UP*h*0.16, r, r*0.58, h*0.54, col, 7, Vector2(1,0.87), seed)
	b.drum(p+Vector3.UP*h*0.70, r*0.58, r*0.23, h*0.16, col.lightened(0.055), 7, Vector2(1,0.87), seed)


static func _pine(b: B, p: Vector3, h: float, seed: int) -> void:
	b.drum(p, 0.042*h, 0.030*h, 0.49*h, TIMBER, 6)
	for i in 3:
		var at := p + Vector3.UP * (0.23+i*0.194)*h
		var rad := (0.25-i*0.043)*h
		var col := Art._variation(Color("#557a59"), seed+i*3)
		b.drum(at, rad*0.51, rad, h*0.047, col.darkened(0.11), 7, Vector2(1,0.95), seed+i*0.13)
		b.drum(at+Vector3.UP*h*0.047, rad, 0.01, h*0.38, col, 7, Vector2(1,0.95), seed+i*0.13)


static func _bush(b: B, p: Vector3, r: float, s: int) -> void:
	_crown(b,p+Vector3.UP*r*0.19,r,r*0.78,Art._variation(LEAF,s),s)


func _cobbles(b: B, p: Vector3, w: float, d: float, columns: int) -> void:
	_soil(b,p,w,d,STONE.darkened(0.18))
	var rows := maxi(4,roundi(d/0.38))
	var cw := (w-0.13)/columns
	var cd := (d-0.14)/rows
	for j in rows:
		for i in range(-1,columns):
			var shift := (j%2)*cw*0.5
			var x0 := maxf(-w*0.5+0.07,-w*0.5+0.07+cw*i+shift)
			var x1 := minf(w*0.5-0.07,-w*0.5+0.07+cw*(i+1)+shift)
			if x1-x0 < 0.07:
				continue
			var center := p+Vector3((x0+x1)*0.5,0.057,-d*0.5+0.07+cd*(j+0.5))
			var col := Art._variation(STONE, i*3+j)
			b.box(center,Vector3(x1-x0-0.026,0.024,cd-0.025),col)


func _stall(b: B, p: Vector3, w: float, col: Color, produce: Color) -> void:
	# Peaked cloth, scalloped front edge and a narrow market counter.
	var d := 0.92
	for x in [-w*0.46,w*0.46]:
		for z in [-d*0.40,d*0.40]:
			b.box(p+Vector3(x,0.60,z),Vector3(0.069,1.18,0.069),TIMBER)
	for i in 7:
		var cloth := col if i%2==0 else CREAM
		var a := p+Vector3(-w*0.5+i*w/7,1.10,-d*0.59)
		var ridge := a+Vector3(0,0.30,d*0.55)
		var e := a+Vector3(0,0,d*1.18)
		var across := Vector3.RIGHT*(w/7)
		b.quad(a,ridge,ridge+across,a+across,cloth)
		b.quad(ridge,e,e+across,ridge+across,cloth)
		b.quad(e+Vector3.DOWN*0.13,e+across+Vector3.DOWN*0.13,e+across,e,cloth)
	b.box(p+Vector3(0,0.35,0.04),Vector3(w*0.89,0.55,0.54),WOOD.darkened(0.04))
	b.box(p+Vector3(0,0.27,0.324),Vector3(w*0.90,0.085,0.059),TIMBER)
	b.box(p+Vector3(0,0.65,0.05),Vector3(w*0.96,0.075,0.63),WOOD)
	for tray in 3:
		var at := p+Vector3((tray-1)*w*0.30,0.71,0.075)
		b.box(at,Vector3(w*0.25,0.065,0.36),TIMBER)
		for i in 4:
			var fruit := at+Vector3(-0.06+(i%2)*0.12,0.044,-0.07+floori(i/2.0)*0.13)
			b.drum(fruit,0.068,0.046,0.096,Art._variation(produce,tray+i),6)


func _market(b: B) -> void:
	_cobbles(b,Vector3(0,0,-0.07),3.90,3.65,10)
	_stall(b,Vector3(-0.83,0.06,-0.80),1.62,TEAL,Color("#a95d40"))
	_stall(b,Vector3(1.03,0.06,-0.32),1.35,RUST,Color("#a3a256"))
	_handcart(b,Vector3(-1.47,0.06,0.80),false)
	Art._barrel(b,Vector3(1.39,0.07,1.05),0.90)
	Art._crate(b,Vector3(0.95,0.07,1.15),true)
	Art._crate(b,Vector3(0.93,0.07,0.75))
	Art._sack(b,Vector3(-0.87,0.07,0.17),0.93)
	Art._sack(b,Vector3(-0.60,0.07,0.27),0.73)
	_bunting(b,Vector3(-1.63,0.05,-1.45),Vector3(1.65,0.05,-1.40))


func _bunting(b: B, a: Vector3, c: Vector3) -> void:
	for p: Vector3 in [a,c]:
		b.beam(p,p+Vector3.UP*2.13,0.05,0.059,TIMBER)
	for i in 9:
		var t0 := i/9.0
		var t1 := (i+1)/9.0
		var start := a.lerp(c,t0)+Vector3.UP*(2.09-sin(PI*t0)*0.22)
		var finish := a.lerp(c,t1)+Vector3.UP*(2.09-sin(PI*t1)*0.22)
		b.beam(start,finish,0.018,0.021,TIMBER)
		var col: Color = [RUST,CREAM,TEAL,Art.GOLD][i%4]
		var tip := start.lerp(finish,0.55)+Vector3(0,-0.205,0.042)
		b.tri(start,tip,finish,col)
		b.tri(finish,tip,start,col)


func _handcart(b: B, p: Vector3, loaded: bool) -> void:
	b.box(p+Vector3.UP*0.35,Vector3(0.58,0.10,0.89),TIMBER)
	for s in [-1,1]:
		b.box(p+Vector3(s*0.27,0.51,0),Vector3(0.07,0.28,0.87),WOOD)
		b.beam(p+Vector3(s*0.20,0.34,0.27),p+Vector3(s*0.20,0.16,0.94),0.062,0.062,TIMBER)
		var wheel := p+Vector3(s*0.35,0.27,-0.05)
		for i in 8:
			var u := Vector3(0,cos(TAU*i/8),sin(TAU*i/8))*0.26
			var next := Vector3(0,cos(TAU*(i+1)/8),sin(TAU*(i+1)/8))*0.26
			b.beam(wheel+u,wheel+next,0.053,0.052,TIMBER)
			if i%2==0:
				b.beam(wheel,wheel+u,0.042,0.048,WOOD)
	b.box(p+Vector3(0,0.51,-0.41),Vector3(0.52,0.28,0.065),WOOD)
	if loaded:
		Art._sack(b,p+Vector3(0,0.40,0.11),0.94)
		Art._sack(b,p+Vector3(0.02,0.40,-0.21),0.86)


func _sign(b: B, p: Vector3) -> void:
	b.beam(p,p+Vector3.UP*1.18,0.075,0.079,TIMBER)
	b.box(p+Vector3(0.09,0.94,0),Vector3(0.48,0.14,0.068),WOOD,Basis(Vector3.BACK,0.055))
	b.box(p+Vector3(-0.06,0.73,0),Vector3(0.35,0.102,0.068),WOOD.darkened(0.08),Basis(Vector3.BACK,-0.05))
