extends Control

# Arms share the exact national hue used on the political globe. The charge and
# the division of the field vary independently to distinguish similar colours.
var nation := 0
var tint := Color.WHITE

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	paint(self,nation,tint,size*0.5,size.x)

static func paint(art: Control, index: int, color: Color, center: Vector2, span: float) -> void:
	art.draw_set_transform(center,0,Vector2.ONE*span/64.0)
	var ivory := Color("#fff1c7")
	var points := PackedVector2Array([Vector2(-26,-22),Vector2(0,-30),Vector2(26,-22),Vector2(24,4),Vector2(17,17),Vector2(0,29),Vector2(-17,17),Vector2(-24,4)])
	art.draw_colored_polygon(points,color.darkened(0.14))
	var partitions := [
		[Vector2(0,-30),Vector2(26,-22),Vector2(24,4),Vector2(17,17),Vector2(0,29)],
		[Vector2(-26,-22),Vector2(26,-22),Vector2(0,16)],
		[Vector2(-26,-22),Vector2(24,4),Vector2(17,17),Vector2(0,29)],
		[Vector2(-24,4),Vector2(0,-12),Vector2(24,4),Vector2(17,17),Vector2(0,29),Vector2(-17,17)]
	]
	art.draw_colored_polygon(PackedVector2Array(partitions[(index/6)%4]),color.darkened(0.38))
	points.append(points[0])
	art.draw_polyline(points,ivory,3.0,true)
	art.draw_circle(Vector2(0,19),2.0,ivory,true,-1,true)
	var f := Vector2(0,-4)
	match index % 6:
		0,1:
			var count := 10 if index%6 == 0 else 16
			var star := PackedVector2Array()
			for i in count:
				star.append(f + Vector2.UP.rotated(TAU*i/count)*(16 if i%2 == 0 else 7))
			art.draw_colored_polygon(star,ivory)
		2:
			art.draw_colored_polygon(PackedVector2Array([Vector2(-17,-12),Vector2(-7,-6),Vector2(0,-17),Vector2(7,-6),Vector2(17,-12),Vector2(12,4),Vector2(-12,4)]),ivory)
			art.draw_line(Vector2(-11,8),Vector2(11,8),ivory,3.0,true)
		3:
			art.draw_arc(f+Vector2(2,-2),11.0,-0.12,4.55,24,ivory,6.0,true)
			art.draw_circle(Vector2(9,-12),5.0,ivory,true,-1,true)
		4:
			art.draw_colored_polygon(PackedVector2Array([Vector2(-17,5),Vector2(-8,-10),Vector2(-3,-4),Vector2(6,-16),Vector2(17,5)]),ivory)
		5:
			art.draw_colored_polygon(PackedVector2Array([Vector2(0,-20),Vector2(-12,-6),Vector2(-6,-6),Vector2(-15,3),Vector2(15,3),Vector2(6,-6),Vector2(12,-6)]),ivory)
			art.draw_line(Vector2(0,0),Vector2(0,10),ivory,5.0,true)
	art.draw_set_transform(Vector2.ZERO)
