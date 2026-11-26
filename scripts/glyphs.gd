extends RefCounted

static func _poly(c: Control, pts: Array, color: Color) -> void:
	var p := PackedVector2Array()
	for i in range(0,pts.size(),2): p.append(Vector2(pts[i],pts[i+1]))
	c.draw_colored_polygon(p,color)

static func _line(c: Control, pts: Array, col: Color, width: float = 1.7) -> void:
	var p := PackedVector2Array()
	for i in range(0,pts.size(),2): p.append(Vector2(pts[i],pts[i+1]))
	c.draw_polyline(p,col,width,true)

static func paint(c: Control, kind: String, center: Vector2, size: float, tint := Color("#dfc795")) -> void:
	c.draw_set_transform(center-Vector2.ONE*size*.5,0,Vector2.ONE*size/24.0)
	var dark := tint.darkened(.35)
	match kind:
		"food","grain":
			_line(c,[4,22,18,5],tint)
			for j in 3:
				var x := 6+j*3
				var y := 17-j*4
				_poly(c,[x,y+2,x-3,y-1,x-2,y-6,x+1,y-3],tint)
				_poly(c,[x+1,y+2,x+6,y+1,x+9,y-3,x+4,y-3],tint.darkened(.10))
			_poly(c,[16,7,17,2,21,0,21,4],tint)
		"logs","firewood":
			for p in [Vector2(2,15), Vector2(9,17),Vector2(7,10)]:
				_poly(c,[p.x,p.y-2,p.x+11,p.y-8,p.x+14,p.y-6,p.x+13,p.y-2,p.x+3,p.y+3],dark)
				c.draw_circle(p,3.3,tint,true,-1,true)
				c.draw_circle(p,1.5,dark,false,0.8,true)
		"planks":
			for j in 3:
				var y := 13+j*3
				_poly(c,[1,y,16,y-8,23,y-5,8,y+3],tint.darkened(j*.09))
				_line(c,[7,y+1,18,y-5],dark,.65)
		"stone","ore","iron":
			_poly(c,[1,17,4,12,10,10,15,15,12,20,4,20],dark)
			_poly(c,[8,13,10,6,16,4,22,9,20,15,15,17],tint)
			_poly(c,[15,17,15,10,22,9,20,15],dark)
		"pop":
			c.draw_circle(Vector2(10,7),3.0,tint,true,-1,true)
			c.draw_circle(Vector2(17,8),2.5,dark,true,-1,true)
			_poly(c,[3,20,3,17,5,12,9,11,13,12,16,16,16,20],tint)
			_poly(c,[15,12,19,12,22,17,22,20,18,20,17,16],dark)
		"heart":
			_poly(c,[12,21,3,13,2,8,4,5,7,4,10,5,12,8,15,5,18,4,21,6,22,9,21,13],tint)
		"sun":
			c.draw_circle(Vector2(12,12),4.5,tint,false,1.8,true)
			for j in 8:
				var d := Vector2.RIGHT.rotated(j*PI/4)
				c.draw_line(Vector2(12,12)+d*7,Vector2(12,12)+d*10.5,tint,1.7,true)
		"build":
			_poly(c,[3,20,6,22,17,9,14,7],tint)
			_poly(c,[9,6,12,3,17,4,21,8,19,12,16,11,14,8,12,6],tint)
		"ledger","stock":
			_line(c,[2,6,7,4,12,6,17,4,22,6,22,20,17,18,12,20,7,18,2,20,2,6],tint)
			_line(c,[12,6,12,20],tint,1.4)
		"house":
			_line(c,[2,12,12,3,22,12],tint,2)
			_line(c,[5,10,5,21,19,21,19,10],tint,1.6)
			_poly(c,[10,20,10,14,14,14,14,20],tint)
		"leaf":
			_poly(c,[3,16,5,7,12,4,22,3,19,13,12,18,6,18],tint)
			_line(c,[3,22,17,8],dark,1.5)
		"flag":
			_line(c,[5,22,5,3],tint)
			_poly(c,[6,4,13,2,20,5,17,9,20,12,13,10,6,12],tint)
		"pause":
			c.draw_rect(Rect2(6,4,4,16),tint)
			c.draw_rect(Rect2(14,4,4,16),tint)
		"play": _poly(c,[6,3,21,12,6,21],tint)
		"plus": 
			_line(c,[4,12,20,12],tint)
			_line(c,[12,4,12,20],tint)
		"minus": _line(c,[4,12,20,12],tint)
		"close":
			_line(c,[5,5,19,19],tint)
			_line(c,[19,5,5,19],tint)
		"check": _line(c,[3,12,9,18,21,5],tint,2.3)
		"down": _line(c,[5,9,12,16,19,9],tint)
		"up": _line(c,[5,15,12,8,19,15],tint)
		"left": _line(c,[15,4,7,12,15,20],tint,2)
		"right": _line(c,[9,4,17,12,9,20],tint,2)
		"help":
			c.draw_arc(Vector2(12,12),9,0,TAU,32,tint,1.6,true)
			_line(c,[9,9,10,7,14,7,16,9,15,12,12,14],tint,1.7)
			c.draw_circle(Vector2(12,17.5),1,tint)
		"save":
			_line(c,[4,3,18,3,21,6,21,21,4,21,4,3],tint)
			_line(c,[8,3,8,10,17,10,17,3],tint)
			_line(c,[8,21,8,14,17,14,17,21],tint)
		_: c.draw_circle(Vector2(12,12),4,tint,true,-1,true)
	c.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
