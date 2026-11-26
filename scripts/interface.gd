extends Control

const Icon = preload("res://scripts/glyphs.gd")
const SERIF = preload("res://art/CormorantGaramond.ttf")
const CREST = preload("res://art/crest.svg")
const INK := Color("#192e29")
const PANEL := Color("#213b33")
const EDGE := Color("#65705a")
const GOLD := Color("#d7b478")
const PALE := Color("#f1ebd8")
const MUTED := Color("#b9c5ae")
const GREEN := Color("#a3c593")
const LINE := Color("#526555")
const TILE := Color("#30483b")
const GROUPS := ["Utvalgte","Byliv","Mat og drikke","Råstoff","Håndverk"]
const PICK := ["house","fishery","woodcutter","woodpile","storehouse","well"]
const NEEDS := {"food":"Matforsyning","variety":"Variert kost","heat":"Fyringsved","clothing":"Klær","water":"Brønnvann","entertainment":"Underholdning"}
const GATHER_OPTIONS := {"auto":"Auto","logs":"Tømmer","fruit":"Bær","stone":"Stein"}
const GATHER_HINTS := {
	"auto":"La ledige innbyggere velge hva de skal sanke.",
	"logs":"Prioriter å felle trær og bære tømmer til lageret.",
	"fruit":"Prioriter å plukke bær til matlageret.",
	"stone":"Prioriter å hente byggestein fra bergknausene."
}

var game
var font: Font
var pictures := {}
var summary := {}
var regions: Array = []
var solid: Array[Rect2] = []
var styles := {}
var group := "Utvalgte"
var opened := true
var overview := true
var modal := ""
var family_index := 0
var hovered := ""
var toast := ""
var toast_until := 0
var coords := Vector2.ZERO

func setup(owner_game) -> void:
	game = owner_game
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): hovered = ""; queue_redraw())
	refresh()

func refresh() -> void:
	if game:
		summary = game.sim.get_summary()
		game.catalog = game.sim.get_catalog()
	queue_redraw()

func notice(message: String) -> void:
	toast = message
	toast_until = Time.get_ticks_msec() + 3300
	queue_redraw()

func toggle_catalog() -> void:
	opened = not opened
	modal = ""
	queue_redraw()

func dismiss() -> bool:
	if modal.is_empty(): return false
	modal = ""
	queue_redraw()
	return true

func blocks(p: Vector2) -> bool:
	if not modal.is_empty(): return true
	for rect in solid:
		if rect.has_point(p): return true
	return false

func _has_point(p: Vector2) -> bool:
	return blocks(p)

func _entry(p: Vector2) -> String:
	for i in range(regions.size()-1,-1,-1):
		if regions[i][0].has_point(p): return regions[i][1]
	return ""

func _get_tooltip(at_position: Vector2) -> String:
	var key := _entry(at_position)
	if key.begins_with("gather/"):
		return GATHER_HINTS.get(key.trim_prefix("gather/"),"")
	if key.begins_with("build/"):
		var b: Dictionary = game.catalog[key.trim_prefix("build/")]
		var message := str(b.name)+"\n"+str(b.description)+"\nByggekostnad: "+_goods(b.cost)
		if not b.inputs.is_empty(): message += "\nForbruk: "+_goods(b.inputs)
		if not b.outputs.is_empty(): message += "\nProduksjon: "+_goods(b.outputs)
		return message
	return {"cam/in":"Zoom inn","cam/out":"Zoom ut","cam/left":"Roter mot venstre (Q)","cam/right":"Roter mot høyre (E)","cam/home":"Vis hele landsbyen (Home)","pause":"Pause eller fortsett (mellomrom)","speed":"Endre spillhastighet","help":"Hjelp og lagring","stock":"Åpne byens varelager","families":"Se familienes trivsel"}.get(key,"")

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		coords = event.position
		var next := _entry(coords)
		if next != hovered:
			hovered = next
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not next.is_empty() else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var cmd := _entry(event.position)
		if cmd != "": _activate(cmd)
		accept_event()

func _activate(cmd: String) -> void:
	if cmd.begins_with("gather/"):
		set_gather_priority(cmd.trim_prefix("gather/"))
		return
	elif cmd.begins_with("group/"):
		group = cmd.trim_prefix("group/")
		game.select_tool("")
	elif cmd.begins_with("build/"):
		var kind := cmd.trim_prefix("build/")
		game.select_tool("" if game.tool == kind else kind)
	elif cmd.begins_with("cam/"):
		game.camera_action(cmd.trim_prefix("cam/"))
	else:
		match cmd:
			"pause": game.toggle_pause()
			"speed": game.cycle_speed()
			"overview": overview = not overview
			"catalog": toggle_catalog()
			"close": modal = ""
			"restart": modal = "restart"
			"confirm_restart":
				modal = ""
				game.start_again()
			"cancel": game.select_tool("")
			"deselect": game.select_building(-1)
			"work":
				var data: Dictionary = game.sim.inspect_building(game.selected_id)
				game.sim.set_enabled(game.selected_id,not data.enabled)
				game.sim.save_game()
			"stock","families","house_family","help":
				modal = cmd
				family_index = 0
				if cmd=="house_family":
					modal = "families"
					for i in game.sim.households.size():
						if game.sim.households[i].id == game.selected_id:
							family_index = i
							break
				game.select_tool("")
			"prev": family_index = maxi(0,family_index-1)
			"next": family_index = mini(game.sim.households.size()-1,family_index+1)
			"save":
				modal = ""
				notice("Landsbyen er lagret." if game.sim.save_game() else "Nettleseren kunne ikke lagre byen.")
	refresh()

func set_gather_priority(kind: String) -> void:
	if not GATHER_OPTIONS.has(kind): return
	game.sim.set_gather_focus(kind)
	game.sim.save_game()
	refresh()

func _box(r: Rect2, fill: Color, border := Color.TRANSPARENT, radius := 5) -> void:
	var key := "%s-%s-%d" % [fill.to_html(),border.to_html(),radius]
	if not styles.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = fill
		s.border_color = border
		s.set_border_width_all(1 if border.a else 0)
		s.set_corner_radius_all(radius)
		s.corner_detail = 5
		styles[key] = s
	draw_style_box(styles[key],r)

func _panel(r: Rect2) -> void:
	_box(Rect2(r.position+Vector2(0,3),r.size),Color(0.04,.09,.07,.27),Color.TRANSPARENT,6)
	_box(r,PANEL,EDGE,6)
	solid.append(r)

func _text(pos: Vector2, value: String, fs := 15, color := PALE, fancy := false, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(SERIF if fancy else font,pos,value,align,width,fs,color)

func _center(r: Rect2, txt: String, fs := 16, color := PALE, fancy := false) -> void:
	var face: Font = SERIF if fancy else font
	_text(Vector2(r.position.x,r.get_center().y+(face.get_ascent(fs)-face.get_descent(fs))*.5),txt,fs,color,fancy,r.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func _rule(a: Vector2,b: Vector2) -> void:
	draw_line(a,b,LINE,1,true)

func _hit(r: Rect2, key: String) -> void:
	regions.append([r,key])

func _icon_button(r: Rect2, key: String, glyph: String, frame := true) -> void:
	if frame or hovered == key: _box(r,TILE.lightened(.09) if hovered == key else TILE,LINE)
	Icon.paint(self,glyph,r.get_center(),16,GOLD)
	_hit(r,key)

func _draw() -> void:
	if not game or summary.is_empty(): return
	regions.clear()
	solid.clear()
	_top()
	_overview()
	_compass()
	_catalog()
	if game.selected_id>=0: _inspection()
	if not game.tool.is_empty(): _placement()
	if Time.get_ticks_msec() < toast_until and modal.is_empty():
		var length := font.get_string_size(toast,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+36
		var r := Rect2((size.x-length)*.5,88,length,35)
		_box(r,INK,EDGE)
		_center(r,toast,15,PALE)
	if not modal.is_empty():
		regions.clear()
		_dialog()

func _top() -> void:
	var r := Rect2(0,0,size.x,72)
	_box(r,INK,Color.TRANSPARENT,0)
	solid.append(r)
	draw_rect(Rect2(0,70,size.x,2),Color("#a18d60"))
	draw_texture_rect(CREST,Rect2(22,9,45,51),false)
	_text(Vector2(79,48),"Lindehavn",39,PALE,true)
	_rule(Vector2(252,15),Vector2(252,55))
	var space := minf(119.0,(size.x-570)/5.0)
	var x := 274.0
	for stat in [["food","Matlager",summary.food,"#deb96b"],["logs","Tømmer",summary.stock.logs,"#c99a66"],["planks","Planker",summary.stock.planks,"#d3af78"],["stone","Stein",summary.stock.stone,"#b0bcb5"],["firewood","Ved",summary.firewood,"#da9b66"]]:
		var area := Rect2(x-8,8,space-1,54)
		Icon.paint(self,stat[0],Vector2(x+13,37),27,Color(stat[3]))
		_text(Vector2(x+35,29),stat[1],12,MUTED)
		_text(Vector2(x+35,53),str(stat[2]),23,PALE)
		_hit(area,"stock")
		x += space
	var dx := size.x-322
	_rule(Vector2(dx,15),Vector2(dx,55))
	Icon.paint(self,"sun",Vector2(dx+31,36),25,GOLD)
	_text(Vector2(dx+53,30),"%s · År %d" % [summary.season,summary.year],13,MUTED)
	_text(Vector2(dx+53,52),"Dag %d" % summary.day,20,PALE)
	_icon_button(Rect2(size.x-165,19,37,35),"pause","play" if game.speed==0 else "pause")
	var speed_rect := Rect2(size.x-123,19,46,35)
	_box(speed_rect,TILE.lightened(.08) if hovered=="speed" else TILE,LINE)
	_center(speed_rect,"%d×" % maxi(game.speed,1),17,GOLD)
	_hit(speed_rect,"speed")
	_icon_button(Rect2(size.x-59,19,37,35),"help","help",false)

func _overview() -> void:
	var p := Vector2(20,92)
	var show_supplies: bool = summary.camp_population>0
	if show_supplies:
		for b in game.sim.buildings:
			if b.type=="house":
				show_supplies = false
				break
	var controls_y := 299 if show_supplies else 271
	var r := Rect2(p,Vector2(244,controls_y+68 if overview else 44))
	_panel(r)
	Icon.paint(self,"leaf",p+Vector2(24,23),19,GOLD)
	_text(p+Vector2(42,31),"Leiren" if summary.camp_population>0 else "Landsbyen",28,PALE,true)
	Icon.paint(self,"up" if overview else "down",p+Vector2(222,22),13,MUTED)
	_hit(Rect2(p,Vector2(244,44)),"overview")
	if not overview: return
	_rule(p+Vector2(14,47),p+Vector2(230,47))
	Icon.paint(self,"pop",p+Vector2(24,74),18,MUTED)
	_text(p+Vector2(41,83),str(summary.population),25,PALE)
	_text(p+Vector2(16,103),"Innbyggere",12,MUTED)
	_rule(p+Vector2(116,61),p+Vector2(116,103))
	var thriving: bool = summary.happiness >= summary.immigration_threshold
	Icon.paint(self,"heart",p+Vector2(139,74),17,GREEN if thriving else GOLD)
	_text(p+Vector2(156,83),"%s%%" % summary.happiness,24,PALE)
	_text(p+Vector2(131,103),"Trivsel",12,MUTED)
	_hit(Rect2(p+Vector2(8,50),Vector2(230,62)),"families")
	_rule(p+Vector2(14,117),p+Vector2(230,117))
	_text(p+Vector2(16,138),"Ledige senger i stuehus",13,MUTED)
	_text(p+Vector2(177,138),str(summary.free_beds),14,GREEN if summary.free_beds>0 else GOLD,false,51,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(p+Vector2(16,159),"Trivsel for innflytting",13,MUTED)
	_text(p+Vector2(165,159),"%d %%" % summary.immigration_threshold,14,GREEN if thriving else GOLD,false,63,HORIZONTAL_ALIGNMENT_RIGHT)
	var status := "Innflytting ved neste daggry"
	if summary.camp_population>0:
		status = "Nybyggerne bor i teltet"
	elif summary.free_beds==0:
		status = "Alle sengeplassene er opptatt"
	elif not thriving:
		status = "Trivselen må øke før noen flytter inn"
	_text(p+Vector2(16,179),status,12,MUTED)
	_rule(p+Vector2(14,192),p+Vector2(230,192))
	Icon.paint(self,"flag",p+Vector2(24,212),14,GOLD)
	_text(p+Vector2(40,217),"NESTE MILEPÆL",11,GOLD)
	var milestone := _next_milestone()
	_text(p+Vector2(16,241),milestone[0],24,PALE,true)
	_text(p+Vector2(16,260),milestone[1],12,MUTED)
	if show_supplies:
		_house_materials(p+Vector2(16,280))
	_gather_controls(p+Vector2(0,controls_y))

func _house_materials(p: Vector2) -> void:
	var x := p.x
	var cost: Dictionary = game.catalog.house.cost
	for kind in cost:
		var amount: int = mini(summary.stock.get(kind,0),cost[kind])
		var tint := GREEN if amount==cost[kind] else GOLD
		Icon.paint(self,kind,Vector2(x+7,p.y),15,tint)
		var label := "%d/%d %s" % [amount,cost[kind],game.sim.resource_name(kind).to_lower()]
		_text(Vector2(x+20,p.y+4),label,12,tint)
		x += 109

func _gather_controls(p: Vector2) -> void:
	_rule(p+Vector2(14,0),p+Vector2(230,0))
	_text(p+Vector2(16,22),"Prioriter sanking",14,PALE)
	var active: int = summary.gatherers
	_text(p+Vector2(125,22),"%d på sanketur" % active,12,MUTED,false,103,HORIZONTAL_ALIGNMENT_RIGHT)
	var x := p.x+15
	for kind in GATHER_OPTIONS:
		var label: String = GATHER_OPTIONS[kind]
		var cmd := "gather/"+str(kind)
		var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+15
		var btn := Rect2(x,p.y+30,w,27)
		var selected: bool = game.sim.gather_focus==kind
		_box(btn,TILE.lightened(.12) if selected or hovered==cmd else TILE,GOLD if selected else LINE,4)
		_center(btn,label,13,GOLD if selected else PALE)
		_hit(btn,cmd)
		x += w+4

func _next_milestone() -> PackedStringArray:
	var built: Dictionary = summary.buildings
	if summary.camp_population>0:
		for b in game.sim.buildings:
			if b.type=="house" and not b.active:
				return ["Stuehuset reises","Byggmesteren gjør huset klart."]
		for kind in game.catalog.house.cost:
			if int(summary.stock.get(kind,0))<int(game.catalog.house.cost[kind]):
				return ["Fra telt til stuehus","Samle materialene ved teltet."]
		return ["Fra telt til stuehus","Velg Stuehus og plasser det i leiren."]
	if not (built.has("fishery") or built.has("orchard") or built.has("bakery")):
		return ["Mat til landsbyen","Bygg ei fiskerbu ved elven."]
	if not built.has("woodcutter"):
		return ["Tømmer til nye hus","Bygg en tømmerhogger."]
	if not built.has("woodpile"):
		return ["Varme i stuene","Bygg en vedkløyver før vinteren."]
	if not built.has("storehouse"):
		return ["Et fast lager","Bygg et lagerhus til varene i teltet."]
	if not built.has("well"):
		return ["Rent vann","Bygg en brønn nær stuehusene."]
	if int(built.get("house",0))<2:
		return ["Plass til nye naboer","Bygg et stuehus til innflytterne."]
	if not built.has("bakery"):
		return ["Brød på bordet","Reis kornåker, vindmølle og bakeri."]
	if not (built.has("tavern") and built.has("brewery")):
		return ["Liv på vertshuset","Reis et bryggeri og et vertshus."]
	if not built.has("smithy"):
		return ["Byens første smed","Bygg gruve, smeltehytte og smie."]
	return ["En voksende by","%d innbyggere bor i Lindehavn." % summary.population]

func _compass() -> void:
	var p := Vector2(size.x-52,130)
	draw_circle(p,28,Color("#223a30e8"),true,-1,true)
	draw_arc(p,28,0,TAU,48,EDGE,1,true)
	var a: float = game.heading
	draw_set_transform(p,a,Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-15),Vector2(5,6),Vector2(0,2)]),GOLD)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-15),Vector2(0,2),Vector2(-5,6)]),Color("#f2deaf"))
	draw_colored_polygon(PackedVector2Array([Vector2(0,14),Vector2(-4,3),Vector2(0,5),Vector2(4,3)]),MUTED.darkened(.28))
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	var north_rect := Rect2(p-Vector2(27,27),Vector2(54,54))
	solid.append(north_rect)
	_hit(north_rect,"cam/home")
	var north := p+Vector2.UP.rotated(a)*38
	_center(Rect2(north-Vector2(8,9),Vector2(16,18)),"N",14,PALE)
	var bar := Rect2(size.x-118,171,98,31)
	_panel(bar)
	for i in 4:
		var key: String = ["left","out","in","right"][i]
		var glyph: String = ["left","minus","plus","right"][i]
		_icon_button(Rect2(bar.position+Vector2(2+i*24,3),Vector2(23,24)),"cam/"+key,glyph,false)

func _catalog() -> void:
	var r := Rect2(18,size.y-(182 if opened else 58),size.x-36,165 if opened else 41)
	_panel(r)
	var p := r.position
	if not opened:
		Icon.paint(self,"build",p+Vector2(24,20),19,GOLD)
		_text(p+Vector2(42,28),"Byggemeny",24,PALE,true)
		_hit(Rect2(p,Vector2(192,41)),"catalog")
		_text(Vector2(r.end.x-171,p.y+26),"Husholdninger",14,MUTED)
		_hit(Rect2(r.end.x-185,p.y,150,41),"families")
		return
	var nav := 177.0
	_rule(p+Vector2(nav,12),p+Vector2(nav,r.size.y-12))
	var nav_items := [["catalog","build","Byggverk"],["families","pop","Husholdninger"],["stock","ledger","Varelager"]]
	for j in nav_items.size():
		var item: Array = nav_items[j]
		var box := Rect2(p+Vector2(10,14+j*46),Vector2(nav-20,41))
		if j==0 or hovered==item[0]:
			_box(box,Color("#3e5140") if j==0 else TILE,LINE if j==0 else Color.TRANSPARENT)
			if j==0: draw_rect(Rect2(box.position+Vector2(0,6),Vector2(3,29)),GOLD)
		Icon.paint(self,item[1],box.position+Vector2(19,20),18,GOLD if j==0 else MUTED)
		_text(box.position+Vector2(37,28 if j==0 else 26),item[2],24 if j==0 else 14,PALE if j==0 else MUTED,j==0)
		_hit(box,item[0])
	var start := p.x+nav+16
	var xx := start
	for cat in GROUPS:
		var w := font.get_string_size(cat,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+28
		var tab := Rect2(xx,p.y+4,w,35)
		if group==cat:
			draw_line(Vector2(xx+10,p.y+37),Vector2(xx+w-10,p.y+37),GOLD,2)
		_center(tab,cat,15,GOLD if group==cat or hovered=="group/"+cat else MUTED)
		_hit(tab,"group/"+cat)
		xx+=w+2
	_icon_button(Rect2(r.end.x-42,p.y+6,29,27),"catalog","down",false)
	var items: Array = PICK.duplicate() if group=="Utvalgte" else []
	if items.is_empty():
		for k in game.catalog:
			if k!="tent" and game.catalog[k].category==group: items.append(k)
	var span := r.end.x-15-start
	var card_w := minf(178, (span-(items.size()-1)*7)/items.size())
	for i in items.size():
		var k: String = items[i]
		var card := Rect2(start+i*(card_w+7),p.y+45,card_w,106)
		_card(card,k)

func _card(r: Rect2, kind: String) -> void:
	var cmd := "build/"+kind
	var selected: bool = game.tool==kind
	var hot := hovered==cmd
	_box(r,Color("#465c44") if hot or selected else TILE,GOLD if hot or selected else LINE,4)
	var picture := Rect2(r.get_center().x-44,r.position.y-12,88,85)
	if pictures.has(kind): draw_texture_rect(pictures[kind],picture,false)
	_center(Rect2(r.position.x,r.position.y+59,r.size.x,24),game.catalog[kind].name,19,PALE,true)
	var cost: Dictionary = game.catalog[kind].cost
	var gap := 33
	var x := r.get_center().x-(cost.size()*gap)*.5+7
	for item in cost:
		Icon.paint(self,item,Vector2(x,r.end.y-13),13,GOLD)
		_text(Vector2(x+9,r.end.y-9),str(cost[item]),11,MUTED if game.sim.stock[item]>=cost[item] else Color("#e3a080"))
		x += gap
	_hit(r,cmd)

func _placement() -> void:
	var b: Dictionary = game.catalog[game.tool]
	var y := size.y-(231 if opened else 106)
	var r := Rect2(size.x*.5-228,y,456,38)
	_panel(r)
	Icon.paint(self,"build",r.position+Vector2(20,19),17,GOLD)
	_text(r.position+Vector2(35,25),"Plasser %s på en ledig tomt" % b.name.to_lower(),15)
	_text(r.position+Vector2(359,25),"Avbryt",13,MUTED)
	_icon_button(Rect2(r.end.x-35,y+6,24,25),"cancel","close",false)
	_hit(Rect2(r.end.x-100,y,100,38),"cancel")

func _wrap(origin: Vector2, value: String, width: float, fs: int, color: Color, spacing := 19) -> float:
	var line := ""
	var y := origin.y
	for word in value.split(" "):
		var next := word if line.is_empty() else line+" "+word
		if not line.is_empty() and font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x > width:
			_text(Vector2(origin.x,y),line,fs,color)
			y += spacing
			line = word
		else: line = next
	if not line.is_empty(): _text(Vector2(origin.x,y),line,fs,color)
	return y+spacing

func _goods(items: Dictionary) -> String:
	var parts := PackedStringArray()
	for item in items:
		parts.append("%d %s" % [int(items[item]),game.sim.resource_name(item).to_lower()])
	return ", ".join(parts)

func _inspection() -> void:
	var b: Dictionary = game.sim.inspect_building(game.selected_id)
	if b.is_empty(): return
	var p := Vector2(size.x-302,218)
	var r := Rect2(p,Vector2(282,245))
	_panel(r)
	_text(p+Vector2(16,24),b.category.to_upper(),11,GOLD)
	_text(p+Vector2(16,57),b.name,31,PALE,true)
	_icon_button(Rect2(p+Vector2(244,11),Vector2(26,25)),"deselect","close",false)
	_rule(p+Vector2(15,69),p+Vector2(267,69))
	var y := _wrap(p+Vector2(16,91),b.description,249,13,MUTED)
	var detail := b.status as String
	if b.has("household"):
		if b.type=="house":
			detail = "%d av %d senger i bruk" % [b.household.members,game.sim.HOME_CAPACITY]
			if b.household.members>0: detail += "  ·  %d %% trivsel" % b.household.happiness
		else:
			detail = "%d beboere  ·  %d %% trivsel" % [b.household.members,b.household.happiness]
	elif b.capacity>0:
		detail = "%d/%d i arbeid  ·  %s" % [b.workers,b.capacity,b.status]
	_wrap(Vector2(p.x+16,y+8),detail,248,13,PALE)
	var recipe := _goods(b.inputs)
	if not b.outputs.is_empty():
		if not recipe.is_empty(): recipe += "  gir  "
		recipe += _goods(b.outputs)
	_wrap(p+Vector2(16,175),recipe,249,12,GOLD)
	if b.capacity>0 and b.active:
		var btn := Rect2(p+Vector2(14,201),Vector2(254,31))
		_box(btn,TILE,LINE)
		_center(btn,"Stans arbeidet" if b.enabled else "Gjenoppta arbeidet",13)
		_hit(btn,"work")
	elif b.has("household") or b.type in ["storehouse","tent"]:
		var btn := Rect2(p+Vector2(14,201),Vector2(254,31))
		var household: bool = b.has("household")
		_box(btn,TILE,LINE)
		_center(btn,"Åpne husholdninger" if household else "Se alle varer",13)
		_hit(btn,"house_family" if household else "stock")

func _dialog() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.045,0.08,0.065,.48))
	_hit(Rect2(Vector2.ZERO,size),"close")
	var h := 230.0 if modal=="restart" else (422.0 if modal=="stock" else 432.0)
	var r := Rect2((size.x-582)*.5,(size.y-h)*.5,582,h)
	_panel(r)
	_hit(r,"noop")
	var p := r.position
	var title: String = {"stock":"Byens varelager","families":"Husholdninger","help":"Slik styrer du byen","restart":"Grunn en ny landsby?"}[modal]
	var glyph: String = {"stock":"ledger","families":"house","help":"help","restart":"house"}[modal]
	Icon.paint(self,glyph,p+Vector2(32,43),23,GOLD)
	_text(p+Vector2(57,55),title,36,PALE,true)
	_icon_button(Rect2(r.end.x-52,p.y+21,31,31),"close","close")
	_rule(p+Vector2(23,73),p+Vector2(559,73))
	match modal:
		"stock": _inventory(p)
		"families": _families(p)
		"help": _help(p)
		"restart":
			_wrap(p+Vector2(26,109),"Den lagrede byen erstattes. Fire nybyggere slår leir ved elven med ett telt og forsyninger til den første tiden.",524,15,PALE,22)
			for i in 2:
				var btn := Rect2(p+Vector2(25+i*191,163),Vector2(180,38))
				_box(btn,TILE,EDGE)
				_center(btn,"Behold byen" if i==0 else "Start på nytt",15)
				_hit(btn,"close" if i==0 else "confirm_restart")

func _inventory(p: Vector2) -> void:
	var categories := [["MAT OG DRIKKE",["fish","fruit","bread","grain","flour","ale"]],["BYGGEVARER",["logs","planks","stone","ore","iron"]],["FORBRUKSVARER",["firewood","wool","clothes","tools"]]]
	for i in categories.size():
		var data: Array = categories[i]
		var x := p.x+25+i*181
		_text(Vector2(x,p.y+107),data[0],12,GOLD)
		for j in range(data[1].size()):
			var item: String = data[1][j]
			var y := p.y+145+j*37
			_text(Vector2(x,y),game.sim.resource_name(item),15,MUTED)
			_text(Vector2(x+90,y),str(summary.stock.get(item,0)),16,PALE,false,66,HORIZONTAL_ALIGNMENT_RIGHT)
			_rule(Vector2(x,y+9),Vector2(x+156,y+9))
	_text(p+Vector2(25,393),"Beholdningen oppdateres når innbyggerne henter og leverer varer.",13,MUTED)

func _families(p: Vector2) -> void:
	var families: Array = game.sim.get_households()
	if families.is_empty(): return
	family_index = clampi(family_index,0,families.size()-1)
	var f: Dictionary = families[family_index]
	_text(p+Vector2(25,111),f.name,28,PALE,true)
	_text(p+Vector2(25,135),"%d beboere  ·  Trivsel %d %%" % [f.members,f.happiness],14,MUTED)
	_text(p+Vector2(423,119),"%d / %d" % [family_index+1,families.size()],14,MUTED)
	_icon_button(Rect2(p+Vector2(477,93),Vector2(32,31)),"prev","left")
	_icon_button(Rect2(p+Vector2(515,93),Vector2(32,31)),"next","right")
	var i := 0
	for key in NEEDS:
		var x := p.x+25+(i%2)*277
		var y := p.y+173+floori(i/2.0)*56
		_text(Vector2(x,y),NEEDS[key],14,PALE)
		var score := int(f.needs.get(key,0))
		_text(Vector2(x+180,y),"%d %%" % score,13,MUTED,false,55,HORIZONTAL_ALIGNMENT_RIGHT)
		_box(Rect2(x,y+9,235,5),INK,Color.TRANSPARENT,2)
		if score>0: _box(Rect2(x,y+9,235*score*.01,5),GREEN if score>=60 else GOLD,Color.TRANSPARENT,2)
		i += 1
	_rule(p+Vector2(25,325),p+Vector2(556,325))
	_text(p+Vector2(25,352),"I spiskammeret",23,PALE,true)
	_wrap(p+Vector2(25,379),_goods(f.pantry) if not f.pantry.is_empty() else "Familien venter på forsyninger.",525,14,MUTED)

func _help(p: Vector2) -> void:
	_wrap(p+Vector2(26,105),"Nybyggerne henter tømmer, bær og stein til teltet. Velg prioritet i leiroversikten eller klikk på en ressurs i kartet.",530,15,PALE,21)
	_wrap(p+Vector2(26,176),"Velg Stuehus når materialene er levert. En ledig seng og minst %d %% trivsel gir plass til en ny innbygger ved daggry." % summary.immigration_threshold,530,15,MUTED,21)
	var keys := [["Flytt kartet","Dra i kartet eller bruk WASD"],["Zoom og roter","Rullehjul · Q og E"],["Pause og byggemeny","Mellomrom · B"],["Avbryt plassering","Esc eller høyreklikk"]]
	for j in keys.size():
		var y := p.y+242+j*29
		_text(Vector2(p.x+26,y),keys[j][0],14,PALE)
		_text(Vector2(p.x+260,y),keys[j][1],14,GOLD)
	var save := Rect2(p+Vector2(26,365),Vector2(139,37))
	_box(save,TILE,EDGE)
	Icon.paint(self,"save",save.position+Vector2(21,18),16,GOLD)
	_text(save.position+Vector2(39,24),"Lagre byen",14)
	_hit(save,"save")
	_text(p+Vector2(180,389),"Autolagring hver spilledag",12,MUTED)
	var restart := Rect2(p+Vector2(435,365),Vector2(120,37))
	_box(restart,TILE,EDGE)
	_center(restart,"Ny landsby",14)
	_hit(restart,"restart")
