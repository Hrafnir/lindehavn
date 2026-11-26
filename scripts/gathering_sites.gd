extends Node3D

const Art = preload("res://scripts/architecture.gd")
const Trees = preload("res://scripts/village_details.gd")
const Batch = Art.MeshBatch
const STAGES := 4

var _patches := {}
var _meshes := {}
var _material := StandardMaterial3D.new()

func _init() -> void:
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 1.0

func sync(sites: Array, buildings: Array) -> void:
	var occupied := {}
	for building in buildings:
		occupied[building.pos] = true
	var present := {}
	for site in sites:
		var point: Vector2 = site.pos
		if occupied.has(point):
			continue
		present[site.id] = true
		var body: StaticBody3D = _patches.get(site.id)
		if body == null:
			body = StaticBody3D.new()
			body.name = "Sankested_%s" % site.id
			body.collision_mask = 0
			body.set_meta("gather_site", site.id)
			body.add_child(MeshInstance3D.new())
			var bounds := CollisionShape3D.new()
			bounds.shape = BoxShape3D.new()
			body.add_child(bounds)
			add_child(body)
			_patches[site.id] = body
		body.position = Vector3(point.x,0.025,point.y)
		var level := clampi(ceili(float(site.amount) * STAGES / maxi(1,site.capacity)),0,STAGES)
		var key := "%s_%d" % [site.kind,level]
		if body.get_meta("mesh_key","") == key:
			continue
		body.set_meta("gather_kind", site.kind)
		body.set_meta("mesh_key", key)
		if not _meshes.has(key):
			var batch := Batch.new()
			match site.kind:
				"logs": _grove(batch,level)
				"fruit": _berry_patch(batch,level)
				"stone": _scree(batch,level)
			_meshes[key] = batch.build(_material)
		var surface: MeshInstance3D = body.get_child(0)
		surface.mesh = _meshes[key]
		var bounds: CollisionShape3D = body.get_child(1)
		var box := surface.mesh.get_aabb()
		bounds.shape.size = box.size.max(Vector3(1.4,0.45,1.4))
		bounds.position = box.get_center()
	for id in _patches.keys():
		if not present.has(id):
			var body: StaticBody3D = _patches[id]
			remove_child(body)
			body.queue_free()
			_patches.erase(id)

func _grove(batch: Batch, level: int) -> void:
	# The trees at the forest edge are cut first. Their stumps mark the clearing.
	var roots := [Vector3(-0.76,0,-0.78), Vector3(0.93,0,-0.68), Vector3(-1.18,0,0.75), Vector3(0.80,0,0.93)]
	for i in roots.size():
		var p: Vector3 = roots[i]
		if i >= level:
			Art._stump(batch,p,false)
			for j in 3:
				var chip := Vector3(cos(i+j*2.2),0,sin(i+j*2.2))
				batch.box(p+chip*(0.36+j*0.09)+Vector3.UP*0.026,Vector3(0.12,0.045,0.06),Art.CUT_WOOD,Basis(Vector3.UP,i+j))
		elif i%2==0:
			Trees._pine(batch,p,3.05-i*0.23,i+2)
		else:
			Trees._linden(batch,p,2.34+i*0.04,i+2)
	Trees._bush(batch,Vector3(0.05,0,-1.04),0.34,3)
	var end := Vector3(-0.31,0.12,0.57)
	batch.beam(end+Vector3(-0.39,-0.04,0.32),end+Vector3(0.18,-0.02,-0.37),0.10,0.09,Art.TIMBER)
	batch.beam(end,end+Vector3(0.36,-0.025,0.14),0.05,0.06,Art.TIMBER)

func _berry_patch(batch: Batch, level: int) -> void:
	var roots := [Vector3(-0.65,0,-0.82),Vector3(0.76,0,-0.53),Vector3(-0.83,0,0.61),Vector3(0.55,0,0.84)]
	for i in roots.size():
		var p: Vector3 = roots[i]
		var radius := 0.76 - i*0.054
		var top := p + Vector3.UP*0.39
		batch.beam(p,top,0.09,0.1,Art.TIMBER)
		Trees._crown(batch,top,radius,0.76,Art._variation(Color("#587b4a"),i+4),i)
		for j in 6:
			var angle := j*TAU/6.0 + 0.51*i
			var side := Vector3(cos(angle),0,sin(angle))
			var cluster := top+side*radius*0.84+Vector3.UP*(0.16+(j%2)*0.12)
			if level == 0 or (i+j)%STAGES >= level:
				continue
			for k in 3:
				var offset := Vector3((k-1)*0.10,k%2*0.075,0.015*k)
				var berry := cluster+offset
				var color := Art._variation(Color("#b43f45"),k+j)
				batch.drum(berry,0.07,0.114,0.09,color,6,Vector2.ONE,angle)
				batch.drum(berry+Vector3.UP*0.09,0.114,0.047,0.071,color.lightened(.12),6,Vector2.ONE,angle)

func _scree(batch: Batch, level: int) -> void:
	var origin := Vector3(-0.08,0.004,-0.04)
	batch.drum(origin,1.31,1.39,0.036,Color("#998e71"),9,Vector2(1.07,0.80),0.27)
	for i in 12:
		var angle := i*2.39996
		var dist := 0.92+(i%4)*0.16
		var p := origin+Vector3(cos(angle)*dist,0.045,sin(angle)*dist*0.79)
		Art._rock(batch,p,0.10+(i%3)*0.046,0.08+(i%4)*0.025,Art._variation(Color("#b2ac96"),i),i)
	var points := [Vector3(-0.55,0.041,-0.43),Vector3(0.73,0.041,-0.22),Vector3(-0.72,0.041,0.57),Vector3(0.22,0.041,0.62)]
	for i in level:
		var radius := 0.79-i*0.081
		var height := 0.92-i*0.13
		var p: Vector3 = points[i]
		Art._rock(batch,p,radius,height,Art._variation(Color("#9da5a2"),i+3),i+2)
		var c := p+Vector3.UP*(height+0.008)
		batch.tri(c+Vector3(-radius*0.19,0,-0.035),c+Vector3(0.01,0,0.061),c+Vector3(radius*0.18,0,0.067),Color("#d6d4bc"))
