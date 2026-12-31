extends Control

# Equirectangular map in simulation coordinates. Keep the capital near the centre
# across the longitude seam, then crop the sheet to all inhabited districts.
signal locate(cell:int)
var coordinates: Array[Vector2] = []
var locations := PackedInt32Array()
var capital := -1
var texture: Texture2D
var sea := Color("#0b3a52")
var tint := Color.WHITE
var focus := -1
var highlighted := -1
var label: Font
var width := 256

func setup(sim, id:int, font:Font, complete:bool) -> void:
	var v: Dictionary = sim.villages[id]
	width = sim.SIZE
	var rows := width >> 1
	tint = v.color
	label = font
	capital = v.center
	locations = PackedInt32Array(v.hubs)
	if locations.is_empty(): return
	var xs := PackedInt32Array()
	var top := rows
	var bottom := 0
	for i in locations:
		xs.append(i%width)
		top = mini(top,i/width)
		bottom = maxi(bottom,i/width)
	xs.sort()
	var start := xs[0]
	var widest := 0
	for j in xs.size():
		var gap := xs[j]-xs[j-1]+(width if j==0 else 0)
		if gap>widest:
			widest=gap
			start=xs[j]
	var ratio := size.x/size.y
	var extent := maxi(width-widest+20,ceili((bottom-top+20)*ratio))
	var span_x := width if complete else mini(width,extent)
	var span_y := rows if complete else mini(rows,ceili(extent/ratio))
	var x0 := start + floori((width-widest-span_x)*0.5)
	if complete: x0=capital%width- (width>>1)
	var y0 := clampi((top+bottom-span_y)/2,0,rows-span_y)
	var stride := maxi(1,ceili(span_x/520.0))
	var pixels_x := ceili(float(span_x)/stride)
	var pixels_y := ceili(float(span_y)/stride)
	var raster := Image.create(pixels_x,pixels_y,false,Image.FORMAT_RGB8)
	var heights: PackedInt32Array = sim.elevation
	var owners: PackedInt32Array = sim.territory
	var soils := [Color("#0a324c"),Color("#0c405a"),Color("#10536a"),Color("#15667a"),
		Color("#89a688"),Color("#528c78"),Color("#44786f"),Color("#366665"),Color("#355c5e"),Color("#7b8c88"),Color("#cadbd0")]
	var shades := []
	for n in 8:
		shades.append(tint.lightened(.22-n*.018))
	for py in pixels_y:
		var row := (y0+py*stride)*width
		for px in pixels_x:
			var at := row+posmod(x0+px*stride,width)
			var h := clampi(heights[at],-3,7)
			var color: Color = soils[h+3]
			if h>0 and owners.size()>at:
				var owner := owners[at]
				if owner==id:
					color=shades[h]
				elif owner>=0: color = color.darkened(.36)
			raster.set_pixel(px,py,color)
	texture = ImageTexture.create_from_image(raster)
	for i in locations:
		coordinates.append(Vector2((posmod(i%width-x0,width)+.5)*size.x/span_x,(i/width-y0+.5)*size.y/span_y))
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): focus=-1; queue_redraw())
	queue_redraw()

func _nearest(at: Vector2) -> int:
	var distance := 196.
	var found := -1
	for i in coordinates.size():
		var d := coordinates[i].distance_squared_to(at)
		if d < distance:
			distance=d
			found=i
	return found

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var nearest := _nearest(event.position)
		if nearest!=focus:
			focus=nearest
			mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if focus>=0 else Control.CURSOR_ARROW
			queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var hit := _nearest(event.position)
		if hit>=0: locate.emit(locations[hit])

func _draw() -> void:
	if not texture:return
	draw_texture_rect(texture,Rect2(Vector2.ZERO,size),false)
	for i in 11:
		var x := (i+1)*size.x/12.0
		draw_line(Vector2(x,0),Vector2(x,size.y),Color("#defff028"))
	for i in 4:
		var y := (i+1)*size.y/5.0
		draw_line(Vector2(0,y),Vector2(size.x,y),Color("#defff028"))
	var capital_index := locations.find(capital)
	var radius := 4. if locations.size()<48 else 2.75
	for i in coordinates.size():
		var p := coordinates[i]
		draw_circle(p,radius+2,Color("#092536"),true,-1,true)
		draw_circle(p,radius,Color("#fffbe4"),true,-1,true)
	if capital_index>=0:
		var point := coordinates[capital_index]
		draw_circle(point,12,Color("#092536"),true,-1,true)
		var star := PackedVector2Array()
		for i in 10:
			star.append(point+Vector2.UP.rotated(i*TAU/10.)*(10 if i%2==0 else 5))
		draw_colored_polygon(star,Color("#ffce62"))
	var current := focus if focus>=0 else highlighted
	if current<0 or current>=coordinates.size(): return
	var p := coordinates[current]
	var cell := locations[current]
	draw_arc(p,14,0,TAU,44,Color("#fff1b0"),2.,true)
	var title := ("首都" if cell==capital else "聚落 %d"%(current+1))+"    %d, %d"%[cell%width,cell/width]
	var w := label.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+26
	var origin := Vector2(clampf(p.x-w/2,2,size.x-w-2),p.y-51 if p.y>52 else p.y+18)
	draw_rect(Rect2(origin,Vector2(w,32)),Color("#092536ed"))
	draw_string(label,origin+Vector2(13,22),title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#fff6df"))
