extends Control

# Longitude and latitude are measured in simulation cells, with integer corners.
# Only the visible region is shaded. These two integer fields are uploaded once
# per paused world and shared by every chart, zoom level and page of settlements.
signal locate(cell:int)
signal selection(index:int)
signal zoom_changed(factor:float)
var coordinates: Array[Vector2] = []
var locations := PackedInt32Array()
var capital := -1
var focus := -1
var highlighted := -1
var selected := -1
var label: Font
var width := 256
var middle := Vector2.ZERO
var span := Vector2.ZERO
var expanded := false
var region_center := Vector2.ZERO
var region_width := 0.0
var dragging := false
var pressed_at := Vector2.ZERO
var press_center := Vector2.ZERO
var drag_key := 0
var surface: ShaderMaterial
var visible_ids := PackedInt32Array()
var markers := PackedInt32Array()
var groups := {}
const HOME := Color("#48cfac")
const OTHER := Color("#71879c")
const FREE := Color("#b0bd89")
const WATER := Color("#16546e")
const GOLD := Color("#ffce62")
const INK := Color("#072336")

# Interpolate the four adjacent cell centres instead of stretching square
# terrain tiles. Keep the coast, national borders and relief independent.
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D owners : filter_nearest, repeat_disable;
uniform vec2 world_size;
uniform vec2 origin;
uniform vec2 span;
uniform vec2 chart_size;
uniform int country;

vec4 sample_cell(vec2 cell) {
	vec2 uv = (vec2(mod(cell.x,world_size.x),clamp(cell.y,0.,world_size.y-1.))+.5)/world_size;
	vec4 alt = texture(heights, uv);
	float h = floor(alt.r*255.+.5) - step(.5,alt.a)*256.;
	vec4 bytes = texture(owners,uv);
	int owner = int(dot(floor(bytes.rgb*255.+.5),vec3(1.,256.,65536.)));
	float occupied = (1.-step(.5,bytes.a)) * step(.5,h);
	float muted = .83 + .34*fract(.618034*float(owner));
	return vec4(h, step(.5,h),occupied*muted,(owner==country)?occupied:0.);
}

void fragment() {
	vec2 cell = origin+UV*span-.5;
	vec2 base = floor(cell);
	vec2 t = fract(cell);
	vec4 a = sample_cell(base);
	vec4 b = sample_cell(base+vec2(1.,0.));
	vec4 c = sample_cell(base+vec2(0.,1.));
	vec4 d = sample_cell(base+vec2(1.,1.));
	vec4 data = mix(mix(a,b,t.x),mix(c,d,t.x),t.y);
	float px = span.x/chart_size.x;
	float aa = clamp(px*.68,.022,.48);
	float coast = smoothstep(.5-aa,.5+aa,data.y);
	float country_mask = smoothstep(.5-aa,.5+aa,data.w);
	float foreign = smoothstep(.5-aa,.5+aa,data.z);
	float depth = smoothstep(-3.7,.65,data.x);
	vec3 water = mix(vec3(.032,.145,.253), vec3(.102,.37,.46),depth);
	float shelf = smoothstep(.03,.47,data.y);
	water += shelf*vec3(.09,.19,.17);
	vec3 neighbors = vec3(.44,.53,.61)+vec3(.48,.03,-.16)*clamp(data.z-1.,-.17,.17);
	vec3 land = mix(vec3(.69,.74,.54),neighbors,foreign);
	land = mix(land,vec3(.28,.81,.67),country_mask);
	vec2 gradient = 4.*t*(1.-t);
	float slope = mix(b.x-a.x,d.x-c.x,t.y)*gradient.x*.5 + mix(c.x-a.x,d.x-b.x,t.x)*gradient.y;
	land *= clamp(.98+slope*.035,.86,1.11);
	land = mix(land,vec3(.90,.88,.75),smoothstep(3.5,7.8,data.x)*.58);
	vec3 rgb = mix(water,land,coast);
	float beach = 1.-smoothstep(0.,clamp(px*1.4,.036,.49),abs(data.y-.5));
	float edge = 1.-smoothstep(0.,clamp(px*1.95,.06,.5),abs(data.w-.5));
	rgb = mix(rgb,vec3(.91,.91,.77),beach*.57);
	rgb = mix(rgb,vec3(1.,.88,.47),edge*.97);
	COLOR = vec4(rgb,1.);
}
"""

static func _field(data:PackedInt32Array, w:int) -> Texture2D:
	# Preserve all bits of each signed cell id. No GDScript per-pixel loop.
	var image := Image.create_from_data(w,w>>1,false,Image.FORMAT_RGBA8,data.to_byte_array())
	return ImageTexture.create_from_image(image)

func setup(sim, id:int, font:Font, complete:bool, shared:Dictionary = {}, large:bool = false) -> void:
	var v:Dictionary = sim.villages[id]
	width = sim.SIZE
	label = font
	expanded = large
	capital = v.center
	locations = PackedInt32Array(v.hubs)
	if locations.is_empty(): return
	_find_region()
	if shared.is_empty():
		shared.elevation = _field(sim.elevation,width)
		shared.territory = _field(sim.territory,width)
		shared.program = Shader.new()
		shared.program.code = SHADER
	surface = ShaderMaterial.new()
	surface.shader = shared.program
	surface.set_shader_parameter("world_size",Vector2(width,width>>1))
	surface.set_shader_parameter("chart_size",size)
	surface.set_shader_parameter("country",id)
	surface.set_shader_parameter("heights",shared.elevation)
	surface.set_shader_parameter("owners",shared.territory)
	var water := ColorRect.new()
	water.size=size
	water.material=surface
	water.mouse_filter=Control.MOUSE_FILTER_IGNORE
	water.show_behind_parent=true
	add_child(water)
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events=false
	mouse_default_cursor_shape=Control.CURSOR_MOVE
	mouse_exited.connect(func(): focus=-1; queue_redraw())
	selected=locations.find(capital) if expanded else -1
	reset_view(complete)

func _find_region() -> void:
	# Cut the map in the largest uninhabited longitude gap. A nation spanning
	# columns 0 and width-1 thus fits the same narrow window as any other.
	var xs := PackedInt32Array()
	var top := width>>1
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
	var diameter := width-widest
	region_width = minf(width,maxf(diameter+18.,(bottom-top+18.)*2.))
	region_center = Vector2(start+(diameter+1)*.5,(top+bottom+1)*.5)

func reset_view(global:bool) -> void:
	_view(Vector2(capital%width+.5,width*.25) if global else region_center,width if global else region_width)

func _view(center:Vector2,extent:float) -> void:
	var cells := clampf(extent,16.,width)
	span = Vector2(cells,cells*.5)
	middle=Vector2(fposmod(center.x,width),clampf(center.y,span.y*.5,width*.5-span.y*.5))
	surface.set_shader_parameter("origin",middle-span*.5)
	surface.set_shader_parameter("span",span)
	coordinates.clear()
	visible_ids.clear()
	for i in locations.size():
		var cell := locations[i]
		var delta := Vector2(cell%width+.5,cell/width+.5)-middle
		delta.x=wrapf(delta.x,-width*.5,width*.5)
		var pos := (delta/span+Vector2(.5,.5))*size
		coordinates.append(pos)
		if Rect2(Vector2.ZERO,size).has_point(pos):
			visible_ids.append(i)
	_filter_markers()
	focus=-1
	zoom_changed.emit(width/span.x)
	queue_redraw()

func _filter_markers() -> void:
	# Give the capital and current selection priority at wide zooms. Use
	# screen bins so a dense archipelago does not become a solid blob.
	groups.clear()
	if size.x/span.x>=9. or visible_ids.size()<2:
		markers=visible_ids
		return
	var bins := {}
	var sequence := visible_ids.duplicate()
	var seat := locations.find(capital)
	for chosen in [seat,selected]:
		if visible_ids.has(chosen):
			sequence.erase(chosen)
			sequence.insert(0,chosen)
	markers=PackedInt32Array()
	var stride := 22. if expanded else 15.
	for id in sequence:
		var p := coordinates[id]
		var bin := Vector2i((p/stride).floor())
		var group := -1
		for y in range(-1,2):
			for x in range(-1,2):
				var near:int = bins.get(bin+Vector2i(x,y),-1)
				if near<0:continue
				var distance := stride if near==seat or near==selected or id==seat else stride*.68
				if p.distance_squared_to(coordinates[near])<distance*distance:
					group=near
					break
			if group>=0:break
		if group>=0:
			if group!=id: groups[group]=groups.get(group,1)+1
			continue
		bins[bin]=id
		markers.append(id)

func zoom(factor:float, anchor := Vector2(-1,-1)) -> void:
	if anchor.x<0: anchor=size*.5
	var extent := clampf(span.x/factor,16.,width)
	var shift := (anchor/size-Vector2(.5,.5))*(span.x-extent)*Vector2(1,.5)
	_view(middle+shift,extent)

func select(index:int, center := false) -> void:
	if index<0 or index>=locations.size(): return
	selected=index
	if center:
		var at := locations[index]
		_view(Vector2(at%width+.5,at/width+.5),minf(64.,span.x))
	elif expanded:
		_filter_markers()
	selection.emit(index)
	queue_redraw()

func _nearest(at:Vector2) -> int:
	var distance := 196.
	var found := -1
	for i in (markers if expanded else visible_ids):
		var d := coordinates[i].distance_squared_to(at)
		if d < distance:
			distance=d
			found=i
	return found

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if drag_key!=0 and (dragging or event.position.distance_to(pressed_at)>4.):
			dragging=true
			mouse_default_cursor_shape=Control.CURSOR_DRAG
			_view(press_center-(event.position-pressed_at)/size*span,span.x)
			return
		var nearest := _nearest(event.position)
		if nearest!=focus:
			focus=nearest
			queue_redraw()
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if focus>=0 else Control.CURSOR_MOVE
	if not event is InputEventMouseButton: return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
		zoom(1.28 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.28,event.position)
		accept_event()
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]: return
	if event.pressed:
		drag_key=event.button_index
		dragging=false
		press_center=middle
		pressed_at=event.position
	elif event.button_index==drag_key:
		drag_key=0
		mouse_default_cursor_shape=Control.CURSOR_MOVE
		if dragging or event.button_index!=MOUSE_BUTTON_LEFT: return
		var hit := _nearest(event.position)
		if hit<0: return
		if expanded:
			select(hit,groups.has(hit))
		else:
			locate.emit(locations[hit])

func _draw() -> void:
	if not surface:return
	var capital_index := locations.find(capital)
	var radius := 4.5 if expanded else 3.7
	if visible_ids.size()>50: radius-=1.25
	var active := focus if focus>=0 else highlighted
	for i in markers:
		if i==capital_index: continue
		var p := coordinates[i]
		draw_circle(p,radius+2.,INK,true,-1,true)
		draw_circle(p,radius,Color("#fffbe7"),true,-1,true)
	if markers.has(capital_index):
		var point := coordinates[capital_index]
		draw_circle(point,12,INK,true,-1,true)
		var star := PackedVector2Array()
		for i in 10:
			star.append(point+Vector2.UP.rotated(i*TAU/10.)*(10 if i%2==0 else 5))
		draw_colored_polygon(star,GOLD)
	if expanded and visible_ids.has(selected):
		var point := coordinates[selected]
		draw_arc(point,15,0,TAU,48,INK,4.,true)
		draw_arc(point,15,0,TAU,48,GOLD,2.5,true)
		if active<0:active=selected
	if not visible_ids.has(active): return
	var p := coordinates[active]
	var cell := locations[active]
	if active!=selected:
		draw_arc(p,13,0,TAU,44,Color("#fff1b0"),2.,true)
	var title := ("首都" if cell==capital else "聚落 %d"%(active+1))+"    %d, %d"%[cell%width,cell/width]
	if expanded and groups.has(active):
		title="附近 %d 处聚落    ·    点击展开"%groups[active]
	var w := label.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+26
	var origin := Vector2(clampf(p.x-w/2,2,size.x-w-2),p.y-54 if p.y>55 else p.y+21)
	var pill := StyleBoxFlat.new()
	pill.bg_color=Color("#092536ee")
	pill.set_corner_radius_all(8)
	draw_style_box(pill,Rect2(origin,Vector2(w,32)))
	draw_string(label,origin+Vector2(13,22),title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#fff6df"))
