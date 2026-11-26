extends RefCounted

const Art = preload("res://scripts/architecture.gd")
const Batch = Art.MeshBatch
const COATS := ["#924d35","#3e6469","#b58839","#82647b","#586e42","#ab7352"]
const SKIN := Color("#d4a077")
static var _meshes := {}
static var _material: StandardMaterial3D

class Resident extends Node3D:
	var variant: int
	var working_on := ""
	var work_heading := 0.0
	var carrying := ""
	var figure := MeshInstance3D.new()
	var parcel := MeshInstance3D.new()
	var arm := MeshInstance3D.new()

static func make(id: int) -> Node3D:
	if not _material:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 1.0
	var actor := Resident.new()
	actor.variant = posmod(id,COATS.size())
	actor.figure.mesh = _body(actor.variant,false)
	actor.add_child(actor.figure)
	actor.add_child(actor.parcel)
	actor.add_child(actor.arm)
	actor.arm.position = Vector3(0.17,0.43,0.01)
	actor.parcel.visible = false
	actor.arm.visible = false
	return actor

static func update_activity(node: Node3D, citizen: Dictionary, sim_time: float, sites: Array) -> void:
	var actor := node as Resident
	var work := ""
	if citizen.phase == "gather_work":
		work = sites[citizen.gather_id].kind
	if work != actor.working_on:
		actor.working_on = work
		actor.figure.mesh = _body(actor.variant,not work.is_empty())
		actor.arm.visible = not work.is_empty()
		actor.figure.rotation.x = 0.0
		if actor.arm.visible:
			actor.arm.mesh = _work_arm(actor.variant,work)
			var toward: Vector2 = sites[citizen.gather_id].pos-citizen.pos
			actor.work_heading = atan2(toward.x,toward.y) if toward.length_squared()>0.01 else actor.rotation.y
	if not work.is_empty():
		actor.rotation.y = actor.work_heading
		var wave := 0.5 + 0.5*sin(sim_time*5.0+citizen.id*2.7)
		if work=="logs":
			actor.arm.rotation.x = lerpf(-1.5,0.91,wave*wave)
			actor.figure.rotation.x = lerpf(-0.055,0.12,wave)
		else:
			actor.arm.rotation.x = lerpf(0.23,1.07,wave)
			actor.figure.rotation.x = lerpf(0.15,0.36,wave)
	var load_kind := ""
	if not citizen.carry.is_empty():
		load_kind = "parcel"
		if citizen.carry.size()==1:
			if citizen.carry.has("logs"): load_kind = "logs"
			elif citizen.carry.has("fruit"): load_kind = "fruit"
			elif citizen.carry.has("stone"): load_kind = "stone"
	if load_kind != actor.carrying:
		actor.carrying = load_kind
		actor.parcel.visible = not load_kind.is_empty()
		if actor.parcel.visible:
			actor.parcel.mesh = _load_mesh(load_kind)

static func _body(variant: int, working: bool) -> ArrayMesh:
	var key := "body%d_%s" % [variant,working]
	if _meshes.has(key): return _meshes[key]
	var b := Batch.new()
	var coat := Color(COATS[variant])
	b.box(Vector3(-0.066,0.12,0),Vector3(.105,.24,.13),Color("#4b433b"))
	b.box(Vector3(0.066,0.12,0),Vector3(.105,.24,.13),Color("#4b433b"))
	b.box(Vector3(0,.33,0),Vector3(.29,.29,.18),coat)
	b.box(Vector3(0,.29,0),Vector3(.30,.045,.19),Color("#544338"))
	b.box(Vector3(-.175,.345,.01),Vector3(.075,.22,.09),coat.lightened(.10))
	if not working:
		b.box(Vector3(.175,.345,.01),Vector3(.075,.22,.09),coat.lightened(.10))
	b.box(Vector3(0,.54,.01),Vector3(.18,.19,.16),SKIN)
	b.box(Vector3(0,.65,-.015),Vector3(.23,.08,.20),Color("#6c533c") if variant%2==0 else Color("#d7c5a4"))
	_meshes[key] = b.build(_material)
	return _meshes[key]

static func _work_arm(variant: int, kind: String) -> ArrayMesh:
	var key := "arm%d_%s" % [variant,kind]
	if _meshes.has(key): return _meshes[key]
	var b := Batch.new()
	var elbow := Vector3(0.04,-0.065,0.11)
	var wrist := Vector3(0.015,-0.06,0.23)
	b.beam(Vector3.ZERO,elbow,0.087,0.096,Color(COATS[variant]).lightened(.10))
	b.beam(elbow,wrist,0.065,0.065,SKIN)
	if kind=="logs":
		var head := wrist+Vector3(0.01,0.21,0.19)
		b.beam(wrist+Vector3(0,-0.055,-0.05),head,0.04,0.04,Art.PALE_WOOD)
		b.box(head,Vector3(0.066,0.09,0.11),Color("#596360"))
		b.box(head+Vector3(0,-0.015,0.062),Vector3(0.047,0.12,0.045),Color("#aab8af"))
	_meshes[key] = b.build(_material)
	return _meshes[key]

static func _load_mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind): return _meshes[kind]
	var b := Batch.new()
	match kind:
		"logs":
			for i in 2:
				var center := Vector3(0,.325+i*.096,.18+i*.032)
				b.beam(center+Vector3.LEFT*.28,center+Vector3.RIGHT*.28,.106,.102,Art.TIMBER)
				for side in [-1.0,1.0]:
					b.box(center+Vector3.RIGHT*(side*.282),Vector3(.012,.089,.084),Art.CUT_WOOD)
		"fruit":
			var p := Vector3(0,.23,.165)
			b.drum(p,.115,.155,.145,Color("#956c40"),8,Vector2(1.18,.83))
			b.drum(p+Vector3.UP*.14,.16,.16,.028,Art.CUT_WOOD,8,Vector2(1.18,.83))
			for i in 5:
				var berry := p+Vector3(cos(i*1.26)*.10,.169,sin(i*1.26)*.055)
				b.drum(berry,.038,.049,.049,Color("#b2474c"),6)
		"stone":
			Art._rock(b,Vector3(-.044,.23,.177),.137,.144,Color("#899396"),2)
			Art._rock(b,Vector3(.078,.324,.165),.113,.139,Color("#b2b2a1"),4)
		_:
			b.box(Vector3(0,.33,.17),Vector3(.28,.19,.19),Color("#b5844d"))
			b.box(Vector3(0,.33,.17),Vector3(.045,.2,.2),Color("#67563b"))
	_meshes[kind] = b.build(_material)
	return _meshes[kind]
