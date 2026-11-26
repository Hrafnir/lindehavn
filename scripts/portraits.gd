extends Node

const Architecture = preload("res://scripts/architecture.gd")
const TILE := 144
const COLUMNS := 5

func bake(kinds: Array, interface: Control) -> void:
	var atlas := SubViewport.new()
	var rows := ceili(float(kinds.size())/COLUMNS)
	atlas.size = Vector2i(COLUMNS,rows)*TILE
	atlas.transparent_bg = true
	atlas.own_world_3d = true
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(atlas)
	var stage := Node3D.new()
	atlas.add_child(stage)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#fff1d7")
	env.ambient_light_energy = 0.64
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45,-28,0)
	light.light_energy = 0.57
	stage.add_child(light)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.position = Vector3(18,14,25)
	cam.look_at(Vector3.ZERO,Vector3.UP)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	const CELL := 6.0
	cam.size = rows*CELL
	var pictures := {}
	for index in kinds.size():
		var col := index % COLUMNS
		var row := floori(float(index)/COLUMNS)
		var model := Architecture.make(kinds[index],0)
		var center := cam.basis.x*((col-0.5*(COLUMNS-1))*CELL) + cam.basis.y*((0.5*(rows-1)-row)*CELL)
		model.position = center - Vector3.UP*1.35
		stage.add_child(model)
		var region := AtlasTexture.new()
		region.atlas = atlas.get_texture()
		region.region = Rect2(col*TILE,row*TILE,TILE,TILE)
		pictures[kinds[index]] = region
	interface.pictures = pictures
	interface.queue_redraw()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		stage.process_mode = Node.PROCESS_MODE_DISABLED
		stage.visible = false
