extends Control
## Painted in card coordinates so the badge scales with canvas_items and controller zoom.
const KEYS := ["block_recovery", "rage_damage", "revenge", "rally", "move_speed", "attack_speed", "crit", "power", "heal"]
const GOLD := Color("ffda88")
const PEARL := Color("fff4d2")
const INK := Color("0b1423")
var symbol := ""
var accent := Color.WHITE


func select(key: String, color: Color) -> void:
	symbol = key
	accent = color
	queue_redraw()


func _facet(xy: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		points.append(Vector2(xy[i], xy[i+1]))
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, Color(PEARL, 0.46), 0.9, true)


func _star(p: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 8:
		points.append(p + Vector2.UP.rotated(i * PI / 4.0) * radius * (0.29 if i%2 else 1.0))
	draw_colored_polygon(points, color)


func _draw() -> void:
	draw_set_transform(size * 0.5, 0.0, size / 100.0)
	draw_rect(Rect2(-50,-50,100,100), INK)
	var dark := accent.darkened(0.53)
	for i in 20:
		draw_circle(Vector2.ZERO, 49-i*2, Color(accent,0.032))
	for i in 16:
		var v := Vector2.UP.rotated(i*PI/8.0)
		draw_line(v*22,v*45,Color(accent,0.31),1.0,true)
	draw_arc(Vector2.ZERO,41,0,TAU,64,Color(accent,0.51),1.5,true)
	draw_arc(Vector2.ZERO,38,0,TAU,64,Color(GOLD,0.29),1.0,true)
	match symbol:
		"block_recovery":
			_facet([-30,-22,0,-33,30,-22,25,10,0,35,-25,10],GOLD)
			_facet([-24,-18,0,-27,24,-18,20,7,0,27,-20,7],dark)
			_facet([0,-27,24,-18,20,7,0,27],accent)
			draw_line(Vector2(0,-17),Vector2(0,13),PEARL,7,true)
			draw_line(Vector2(-13,-3),Vector2(13,-3),PEARL,7,true)
		"rage_damage":
			_facet([-27,12,-24,-17,-13,-6,0,-36,9,-8,22,-19,28,9,17,26,0,34,-18,26],Color("ec5a37"))
			_facet([-17,15,-12,0,-3,8,5,-15,18,12,10,26,0,32,-11,26],GOLD)
			_star(Vector2(2,16),12,PEARL)
		"revenge", "attack_speed":
			if symbol == "revenge":
				_facet([-35,-27,-15,-20,26,23,20,30,-25,-11],accent)
				draw_line(Vector2(4,24),Vector2(24,4),GOLD,5,true)
			else:
				for i in 3:
					draw_line(Vector2(-34,3-i*8),Vector2(-16+i*7,3-i*8),GOLD,3,true)
			_facet([-28,21,15,-27,34,-34,27,-13,-21,29],PEARL)
			_facet([-21,29,27,-13,34,-34],accent)
			draw_line(Vector2(-33,9),Vector2(-8,33),GOLD,6,true)
			_star(Vector2(24,-24),11,Color.WHITE)
		"rally":
			draw_line(Vector2(-19,31),Vector2(-19,-30),GOLD,5,true)
			_facet([-16,-26,27,-17,16,-5,22,13,-16,8],accent)
			_facet([-16,-26,-7,1,-16,8],dark)
			_star(Vector2(2,-7),12,PEARL)
			_star(Vector2(-19,-29),8,GOLD)
		"move_speed":
			for i in 3:
				var y := i*13
				_facet([-30+i*5,-31+y,11,-19+y,20,-9+y,-14,-11+y],PEARL if i==0 else accent)
			_facet([-13,18,14,-19,27,-27,21,0,8,20,-5,32],GOLD)
			_facet([-13,18,19,-11,-5,32],accent)
		"crit":
			for i in [14,27]:
				draw_arc(Vector2.ZERO,i,0,TAU,64,PEARL if i==14 else accent,3,true)
			for i in 4:
				var v := Vector2.UP.rotated(i*PI*0.5)
				draw_line(v*21,v*36,GOLD,4,true)
			_star(Vector2.ZERO,13,GOLD)
		"power":
			draw_line(Vector2(-23,28),Vector2(10,-11),GOLD,9,true)
			_facet([-13,-28,-3,-35,33,-6,30,10,19,15,-19,-14],accent)
			_facet([-13,-28,22,1,19,15,-19,-14],dark)
			_facet([22,1,33,-6,30,10,19,15],PEARL)
			_star(Vector2(21,-25),12,GOLD)
			_star(Vector2(-29,-5),7,PEARL)
		"heal":
			_facet([0,33,-29,2,-30,-15,-17,-27,-4,-24,0,-17,11,-26,24,-21,31,-7,26,6],accent)
			_facet([0,33,-29,2,-30,-15,0,9],dark)
			draw_line(Vector2(0,-11),Vector2(0,14),PEARL,7,true)
			draw_line(Vector2(-12,1),Vector2(12,1),PEARL,7,true)
		_:
			_star(Vector2.ZERO,32,GOLD)
	for i in 4:
		_star(Vector2(37,37).rotated(i*PI*0.5),4,PEARL)
