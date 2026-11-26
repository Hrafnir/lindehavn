extends Node3D

const Simulation = preload("res://scripts/simulation.gd")
const Architecture = preload("res://scripts/architecture.gd")
const Landscape = preload("res://scripts/landscape.gd")
const VillageDetails = preload("res://scripts/village_details.gd")
const Interface = preload("res://scripts/interface.gd")
const Portraits = preload("res://scripts/portraits.gd")
const Townsfolk = preload("res://scripts/townsfolk.gd")
const GatheringSites = preload("res://scripts/gathering_sites.gd")

var sim = Simulation.new()
var land = Landscape.new()
var details = VillageDetails.new()
var gathering_sites = GatheringSites.new()
var hud = Interface.new()
var camera := Camera3D.new()
var focus := Vector3(-3, 0, 2.5)
var heading := 0.52
var zoom := 32.5
var speed := 1
var resume_speed := 1
var building_models := {}
var people_models := {}
var worksites := {}
var selected_id := -1
var tool := ""
var ghost: Node3D
var marker: MeshInstance3D
var plot_guides: MeshInstance3D
var good_material := StandardMaterial3D.new()
var bad_material := StandardMaterial3D.new()
var pan_anchor := Vector2.ZERO
var panning := false
var tap_origin := Vector2.ZERO
var dragged := false
var elapsed_ui := 0.0
var saved_day := 1
var last_site := Vector2.INF
var turn := 0.0
var catalog := {}

func _ready() -> void:
	_setup_light()
	add_child(land)
	land.build()
	add_child(details)
	add_child(gathering_sites)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 260
	camera.current = true
	if not sim.load_game():
		sim.new_game()
	camera_action("home")
	saved_day = sim.day
	land.set_season(sim.season_index())
	catalog = sim.get_catalog()
	_setup_marker()
	_sync_buildings()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(hud)
	hud.setup(self)
	var portraits := Portraits.new()
	add_child(portraits)
	portraits.bake(catalog.keys(), hud)
	get_viewport().size_changed.connect(_update_camera)

func _setup_light() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#b9d2cc")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e1e7df")
	environment.ambient_light_energy = 0.50
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -37, 0)
	sun.light_color = Color("#fff4e3")
	sun.light_energy = 0.53
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 115
	sun.shadow_bias = 0.07
	add_child(sun)

func _process(delta: float) -> void:
	sim.advance(minf(delta, 0.25) * speed)
	turn += delta * speed
	if building_models.size() != sim.buildings.size():
		_sync_buildings()
	var finished_site := false
	for site_id in worksites.keys():
		var state: Dictionary = worksites[site_id][0]
		var shell: Node3D = building_models[site_id]
		shell.scale.y = lerpf(0.12,1.0,state.progress)
		if state.active:
			shell.scale.y = 1
			worksites[site_id][1].queue_free()
			worksites.erase(site_id)
			finished_site = true
	if finished_site:
		_sync_buildings()
		sim.save_game()
	_sync_people(delta)
	if is_zero_approx(delta):
		return
	var movement := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	if Input.is_key_pressed(KEY_A): movement.x -= 1
	if Input.is_key_pressed(KEY_D): movement.x += 1
	if Input.is_key_pressed(KEY_W): movement.y -= 1
	if Input.is_key_pressed(KEY_S): movement.y += 1
	if movement.length_squared() > 0.01:
		_move_view(movement.normalized() * delta * zoom * 0.56)
	if not tool.is_empty():
		_update_ghost(get_viewport().get_mouse_position())
	elapsed_ui += delta
	if elapsed_ui >= 0.25:
		elapsed_ui = 0
		gathering_sites.sync(sim.get_gather_sites(), sim.buildings)
		hud.refresh()
	if sim.day != saved_day:
		saved_day = sim.day
		land.set_season(sim.season_index())
		sim.save_game()

func _sync_buildings() -> void:
	var present := {}
	var warehouse: Dictionary = {}
	for b in sim.buildings:
		present[b.id] = true
		if warehouse.is_empty() and b.type=="storehouse" and b.active:
			warehouse = b
		if building_models.has(b.id): continue
		var model: Node3D = Architecture.make(b.type, int(b.id) % 4)
		var p: Vector2 = b.pos
		model.position = Vector3(p.x, 0.015, p.y)
		add_child(model)
		building_models[b.id] = model
		if not b.active:
			var frame := _scaffolding(p)
			worksites[b.id] = [b,frame]
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var h := 3.3 if b.type == "mill" else 1.9
		box.size = Vector3(3, h, 3)
		collision.shape = box
		collision.position.y = h * 0.5
		body.set_meta("building_id", b.id)
		body.add_child(collision)
		model.add_child(body)
	for id in building_models.keys():
		if present.has(id): continue
		var old_model: Node3D = building_models[id]
		remove_child(old_model)
		old_model.queue_free()
		building_models.erase(id)
		if selected_id == id: select_building(-1)
	var roads: Array = sim.road_segments()
	land.set_bridge_visible(not warehouse.is_empty())
	if not warehouse.is_empty():
		var door: Vector2 = warehouse.pos + Vector2(0,2.5)
		roads.append([Vector2(-14.5,3), Vector2(-12.5,2.5),Vector2(-12.5,door.y),door])
	land.set_roads(roads)
	details.build(sim)
	gathering_sites.sync(sim.get_gather_sites(), sim.buildings)

func _scaffolding(p: Vector2) -> Node3D:
	var frame := Node3D.new()
	add_child(frame)
	frame.position = Vector3(p.x,0,p.y)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color("#8f6c49")
	for x in [-1.36,1.36]:
		for z in [-1.36,1.36]:
			var post := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.11,1.7,0.11)
			post.mesh = box
			post.material_override = timber
			post.position = Vector3(x,0.85,z)
			frame.add_child(post)
		var rail := MeshInstance3D.new()
		var plank := BoxMesh.new()
		plank.size = Vector3(.22,.12,3)
		rail.mesh = plank
		rail.material_override = timber
		rail.position = Vector3(x,1.25,0)
		frame.add_child(rail)
	return frame

func _sync_people(delta: float) -> void:
	for c in sim.citizens:
		var p: Vector2 = c.pos
		var dest := Vector3(p.x, 0.04, p.y)
		if not people_models.has(c.id):
			var resident := Townsfolk.make(c.id)
			add_child(resident)
			resident.position = dest
			people_models[c.id] = resident
		var actor: Node3D = people_models[c.id]
		var diff := dest - actor.position
		diff.y = 0
		var moving := diff.length_squared() > 0.0003
		if moving:
			actor.rotation.y = lerp_angle(actor.rotation.y, atan2(diff.x,diff.z), minf(1,delta*14))
			actor.position = actor.position.lerp(dest, minf(1, delta * 13 * maxf(1,speed)))
		actor.position.y = 0.045 + (absf(sin(turn*9.0 + c.id))*0.065 if moving and speed > 0 else 0.0)
		Townsfolk.update_activity(actor,c,turn,sim.get_gather_sites())

func _update_camera() -> void:
	camera.size = zoom
	camera.position = focus + Vector3(sin(heading)*48.0,40,cos(heading)*48.0)
	camera.look_at(focus, Vector3.UP)
	if is_instance_valid(hud): hud.queue_redraw()

func _move_view(displacement: Vector2) -> void:
	focus += camera.global_basis.x * displacement.x + Vector3(sin(heading),0,cos(heading))*displacement.y
	focus.x = clampf(focus.x,-19,23)
	focus.z = clampf(focus.z,-16,19)
	_update_camera()

func camera_action(action: String) -> void:
	match action:
		"in": zoom = clampf(zoom - 3.0,11,53)
		"out": zoom = clampf(zoom + 3.0,11,53)
		"left": heading -= PI/4.0
		"right": heading += PI/4.0
		"home":
			heading = 0.52
			if sim.buildings.size() == 1 and sim.buildings[0].type=="tent":
				var p: Vector2 = sim.buildings[0].pos
				focus = Vector3(p.x-0.8,0,p.y+0.7)
				zoom = 18.0
			else:
				focus = Vector3(-3,0,2.5)
				zoom = 32.5
	_update_camera()

func _ground_point(screen: Vector2) -> Vector2:
	var hit = Plane(Vector3.UP,0).intersects_ray(camera.project_ray_origin(screen),camera.project_ray_normal(screen))
	if hit == null: return Vector2.INF
	return Vector2(hit.x,hit.z)

func _select_at(screen: Vector2) -> void:
	var origin := camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen)*220)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		select_building(-1)
	elif hit.collider.has_meta("gather_kind"):
		select_building(-1)
		hud.set_gather_priority(hit.collider.get_meta("gather_kind"))
	else:
		select_building(hit.collider.get_meta("building_id",-1))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: toggle_pause()
			KEY_ESCAPE:
				if not hud.dismiss():
					select_tool("")
					select_building(-1)
			KEY_Q: camera_action("left")
			KEY_E: camera_action("right")
			KEY_HOME: camera_action("home")
			KEY_B: hud.toggle_catalog()
			_: return
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
			panning = false
	if event is InputEventMouseMotion and panning:
		_move_view(Vector2(-event.relative.x,-event.relative.y*1.45)*zoom/get_viewport().get_visible_rect().size.y)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed: camera_action("in")
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed: camera_action("out")
		if event.button_index in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT] and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT and not tool.is_empty():
				select_tool("")
				return
			panning = true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				tap_origin = event.position
				dragged = false
			elif not dragged:
				if not tool.is_empty():
					_place(event.position)
				else:
					_select_at(event.position)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if event.position.distance_to(tap_origin)>6: dragged = true
		if dragged:
			_move_view(Vector2(-event.relative.x,-event.relative.y*1.45)*zoom/get_viewport().get_visible_rect().size.y)
	elif event is InputEventMagnifyGesture:
		zoom = clampf(zoom / event.factor,11,53)
		_update_camera()

func toggle_pause() -> void:
	if speed > 0:
		resume_speed = speed
		speed = 0
	else: speed = resume_speed
	hud.refresh()

func cycle_speed() -> void:
	speed = 1 if speed >= 3 else speed + 1
	resume_speed = speed
	hud.refresh()

func start_again() -> void:
	select_tool("")
	for nodes in [building_models,people_models]:
		for node in nodes.values(): node.queue_free()
		nodes.clear()
	for site in worksites.values(): site[1].queue_free()
	worksites.clear()
	sim.new_game()
	speed = 1
	resume_speed = 1
	saved_day = sim.day
	land.set_season(0)
	camera_action("home")
	_sync_buildings()
	sim.save_game()
	hud.refresh()

func select_tool(kind: String) -> void:
	tool = kind
	selected_id = -1
	if is_instance_valid(ghost):
		ghost.queue_free()
		ghost = null
	if is_instance_valid(plot_guides):
		plot_guides.queue_free()
		plot_guides = null
	marker.visible = false
	if not kind.is_empty():
		_show_plots()
		ghost = Architecture.make(kind,0)
		add_child(ghost)
		last_site = Vector2.INF
		_update_ghost(get_viewport().get_mouse_position())
	hud.refresh()

func _show_plots() -> void:
	var lines := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98,0.98,0.77,0.94)
	lines.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	var count := 0
	for row in range(-10,11,5):
		for col in range(-15,21,5):
			var p := Vector2(col,row)
			if tool=="fishery" and col != -15: continue
			if tool!="fishery" and not land.is_buildable(p,1.6): continue
			var occupied := false
			for b in sim.buildings:
				if p.distance_squared_to(b.pos)<10:
					occupied = true
					break
			if occupied: continue
			for dx in [-1.0,1.0]:
				for dz in [-1.0,1.0]:
					var corner := Vector3(col+dx*1.75,.10,row+dz*1.75)
					lines.surface_add_vertex(corner+Vector3(-dx*.64,0,0))
					lines.surface_add_vertex(corner)
					lines.surface_add_vertex(corner)
					lines.surface_add_vertex(corner+Vector3(0,0,-dz*.64))
					count += 4
	if count == 0:
		# ImmediateMesh requires at least one vertex pair when ending a surface.
		lines.surface_add_vertex(Vector3(0,-8,0))
		lines.surface_add_vertex(Vector3(.01,-8,0))
	lines.surface_end()
	plot_guides = MeshInstance3D.new()
	plot_guides.mesh = lines
	plot_guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plot_guides)

func select_building(id: int) -> void:
	selected_id = id
	marker.visible = id >= 0
	if marker.visible:
		var p: Vector3 = building_models[id].position
		marker.position = Vector3(p.x,0.09,p.z)
		marker.material_override = good_material
	hud.refresh()

func _site(screen: Vector2) -> Vector2:
	return _ground_point(screen).snapped(Vector2(5,5))

func _site_problem(p: Vector2) -> String:
	if tool == "fishery":
		if p.x != -15 or absf(p.y)>10: return "Plasser fiskerbua ved den østre elvebredden."
	elif not land.is_buildable(p,1.6): return "Velg en flat tomt i dalen."
	return sim.can_build(tool,p)

func _update_ghost(screen: Vector2) -> void:
	if not is_instance_valid(ghost): return
	var over_ui: bool = hud.blocks(screen)
	ghost.visible = not over_ui
	marker.visible = not over_ui
	if over_ui: return
	var p := _site(screen)
	if p == last_site: return
	last_site = p
	var mat := good_material if _site_problem(p).is_empty() else bad_material
	ghost.position = Vector3(p.x,0.06,p.y)
	marker.position = Vector3(p.x,0.095,p.y)
	marker.material_override = mat
	if ghost is MeshInstance3D:
		ghost.material_overlay = mat
	for mesh in ghost.find_children("*","MeshInstance3D",true,false):
		mesh.material_overlay = mat

func _place(screen: Vector2) -> void:
	var p := _site(screen)
	var problem := _site_problem(p)
	if problem.is_empty():
		problem = sim.build(tool,p)
	if not problem.is_empty():
		hud.notice(problem)
		return
	hud.notice("%s er grunnlagt." % catalog[tool].name)
	_sync_buildings()
	select_tool("")
	select_building(sim.buildings.back().id)
	sim.save_game()

func _setup_marker() -> void:
	for material in [good_material,bad_material]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	good_material.albedo_color = Color(0.84,0.94,0.50,0.37)
	bad_material.albedo_color = Color(0.97,0.32,0.22,0.48)
	var square := BoxMesh.new()
	square.size = Vector3(3.95,0.035,3.95)
	marker = MeshInstance3D.new()
	marker.mesh = square
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)
