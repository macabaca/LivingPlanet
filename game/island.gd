extends Node3D

const G=preload("res://globe.gd")
const Surface=preload("res://relief.gd")
var N=256
var H=128
var builder
var prepared
var index_bits=8
var region=ShaderMaterial.new()
var province_stamp=-1
var focused_state=-1
var chart=false
var province_enabled=false
var country_tex:Texture2DArray
var country_side:=128
var country_columns:=1
var country_dirty:={}
var territory_image:Image
var climate_tex:ImageTexture
var tiles_tex:ImageTexture
var tile_mask:Image
var watershed:ImageTexture
var river_world
var river_tiles:={}
var resident:={}
var pending_tiles:Array[int]=[]
var tile_center:=Vector3.ZERO
var tile_radius:=-1.
var planet_view:=false
var survey_texture:ImageTexture

var blocks=[]
var last=PackedInt32Array()
var watercourses=MeshInstance3D.new()
var fresh=StandardMaterial3D.new()

var survey=ShaderMaterial.new()
const SCALES=[
	[],
	["306940","8cb64b","e6d377","b88143","79584a","edeee7"],
	["505aa7","50b6d9","aee4c1","fff593","f8974e","b92338"],
	["b55b30","eca959","ffe592","98dbac","329ea9","28529b"],
	["9b9276","9b9276","9b9276","9b9276","9b9276","9b9276"]]
func view_metric(which:int,sim):
	if sim.geo.is_empty(): which=0
	if which>0:
		var tex=Image.create(N,H,false,Image.FORMAT_RGB8)
		var tones=SCALES[which]
		for i in sim.elevation.size():
			if sim.elevation[i]<=0: continue
			var f=clampf((sim.elevation[i]-1.)/6.,0.,1.)
			if which==2: f=clampf((sim.geo.temperature[i]+20.)/60.,0.,1.)
			if which==3: f=sim.geo.moisture[i]
			var idx=mini(4,int(f*5.))
			var c=Color(tones[idx]).lerp(Color(tones[idx+1]),f*5.-idx)
			if which==4:
				c=Color("698065").lerp(Color("eee6c9"),f)
				if sim.geo.rivers[i]>=0: c=Color("1a95df")
			tex.set_pixel(i%N,i>>index_bits,c)
		survey.shader=preload("res://survey.gdshader")
		survey_texture=ImageTexture.create_from_image(tex)
		survey.set_shader_parameter("data_map",survey_texture)
		mat.set_shader_parameter("metric",survey_texture)
	chart=which!=0
	mat.set_shader_parameter("chart",chart)
	change_material()
	watercourses.visible=which==0 or which==4
	for node in river_tiles.values():node.visible=watercourses.visible

var sea = MeshInstance3D.new()
var mat = ShaderMaterial.new()
var cells = Image.create(N,H,false,Image.FORMAT_RG8)
var image_tex:ImageTexture
var ground_mat = StandardMaterial3D.new()
var pos = PackedVector3Array()
var normals = PackedVector3Array()
var col = PackedColorArray()
var clock = 0.0

func _ready():
	region.shader=preload("res://province.gdshader")
	ground_mat.vertex_color_use_as_albedo = true
	ground_mat.roughness = .95
	ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(watercourses)
	fresh.vertex_color_use_as_albedo=true
	fresh.cull_mode=BaseMaterial3D.CULL_DISABLED
	fresh.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	watercourses.material_override=fresh
	watercourses.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	mat.shader=preload("res://lagoon.gdshader")
	sea.material_override=mat

func configure(pack):
	builder=pack
	N=pack.N
	H=pack.H
	index_bits=pack.bits
	cells=pack.cells
	G.raster=cells
	province_stamp=-1
	territory_image=Image.create(N,H,false,Image.FORMAT_RGBA8)
	# Up to 128 independently updatable texture layers. Changing a single
	# frontier on a 4096 x 2048 globe uploads 256 KiB instead of 32 MiB.
	country_side=mini(H,maxi(128,N>>4))
	country_columns=N/country_side
	var rows:int=H/country_side
	var empty:=Image.create(country_side,country_side,false,Image.FORMAT_RGBA8)
	var layers:Array[Image]=[]
	layers.resize(country_columns*rows)
	layers.fill(empty)
	country_tex=Texture2DArray.new()
	country_tex.create_from_images(layers)
	country_dirty.clear()
	var layout_size:=Vector2(country_columns,rows)
	region.set_shader_parameter("state_grid",layout_size)
	mat.set_shader_parameter("state_grid",layout_size)
	region.set_shader_parameter("states",country_tex)
	mat.set_shader_parameter("states",country_tex)
	mat.set_shader_parameter("tiled",pack.tiled)
	mat.set_shader_parameter("chart",false)
	mat.set_shader_parameter("political",false)
	mat.set_shader_parameter("solo",false)
	mat.set_shader_parameter("flowing",false)
	province_enabled=false
	for node in resident.values():node.queue_free()
	river_tiles.clear()
	river_world=null
	resident.clear()
	pending_tiles.clear()
	tile_center=Vector3.ZERO
	tile_radius=-1.
	planet_view=false
	climate_tex=null
	if pack.tiled:
		tile_mask=Image.create(pack.stride,H/pack.C,false,Image.FORMAT_R8)
		tiles_tex=ImageTexture.create_from_image(tile_mask)
		mat.set_shader_parameter("tiles",tiles_tex)
		var data:PackedByteArray=pack.climate
		if data.is_empty(): data.resize(N*H)
		climate_tex=ImageTexture.create_from_image(Image.create_from_data(N,H,false,Image.FORMAT_R8,data))
		mat.set_shader_parameter("habitat",climate_tex)
	else:
		for name in ["tiles","habitat","drainage"]:mat.set_shader_parameter(name,null)
	chart=false
	while blocks.size()>pack.batches.size():
		blocks.pop_back().queue_free()
	while blocks.size()<pack.batches.size():
		var inst=MeshInstance3D.new()
		add_child(inst)
		blocks.append(inst)
	change_material()
	for idx in blocks.size():
		put(idx,pack.batches[idx])
	pack.batches.clear()
	var plane=SphereMesh.new()
	plane.radius=G.R + G.SEA
	plane.height=plane.radius*2.
	plane.radial_segments=mini(N,1024)
	plane.rings=mini(H,512)-1
	sea.mesh=plane
	sea.extra_cull_margin=20.
	
	sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image_tex=ImageTexture.create_from_image(cells)
	mat.set_shader_parameter("relief",image_tex)

# The globe shader always covers every cell. Only nearby cliffs and
# plateaus need explicit geometry. Use chord distance to cross seams and
# approach either pole without discontinuities in the set of resident tiles.
func detail(focus:Vector2,distance:float):
	if not builder or not builder.tiled or last.is_empty():return
	mat.set_shader_parameter("view_distance",distance)
	if distance>145.:
		if planet_view:return
		planet_view=true
		tile_radius=-1.
		pending_tiles.clear()
		for node in resident.values():node.queue_free()
		resident.clear()
		river_tiles.clear()
		tile_mask.fill(Color.BLACK)
		tiles_tex.update(tile_mask)
		return
	planet_view=false
	var redraw:=false
	var normal:Vector3=G.normal(focus.x,focus.y)
	var radius:=minf(13.+distance*.87,(145.-distance)*3.8)
	if tile_radius<0. or tile_center.distance_squared_to(normal)*G.R*G.R>16. or absf(radius-tile_radius)>5.:
		tile_center=normal
		tile_radius=radius
		var include:=cos((radius+13.)/G.R)
		var exclude:=cos((radius+27.)/G.R)
		var sorted:Array[Vector2]=[]
		var centers:PackedVector3Array=builder.centers
		# Restrict candidate rows to the visible latitude band even at 4K.
		var begin:=maxi(0,floori((focus.y-radius-28.)/builder.C))*int(builder.stride)
		var end:=mini(centers.size(),ceili((focus.y+radius+28.)/builder.C)*int(builder.stride))
		for idx in range(begin,end):
			var dot:=centers[idx].dot(normal)
			if dot>=include and not resident.has(idx):sorted.append(Vector2(dot,idx))
		for idx in resident.keys():
			if centers[idx].dot(normal)<exclude:
				resident[idx].queue_free()
				resident.erase(idx)
				river_tiles.erase(idx)
				tile_mask.set_pixel(idx%builder.stride,idx/builder.stride,Color.BLACK)
				redraw=true
		sorted.sort()
		pending_tiles.clear()
		for entry in sorted:pending_tiles.append(int(entry.y))
	var stop:=Time.get_ticks_usec()+3200
	while not pending_tiles.is_empty():
		var idx:int=pending_tiles.pop_back()
		var node=MeshInstance3D.new()
		add_child(node)
		resident[idx]=node
		node.material_override=survey if chart else (region if province_enabled else ground_mat)
		put(idx,builder.chunk(idx,last))
		tile_mask.set_pixel(idx%builder.stride,idx/builder.stride,Color.WHITE)
		redraw=true
		if river_world:_stream_tile(idx)
		if Time.get_ticks_usec()>=stop:break
	if redraw:tiles_tex.update(tile_mask)

func advance(delta):
	clock+=delta
	mat.set_shader_parameter("clock",fmod(clock,10000.))

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,tint:Color,fade:float=1.):
	pos.append_array(PackedVector3Array([a,b,c,a,c,d]))
	normals.append_array(PackedVector3Array([normal,normal,normal,normal,normal,normal]))
	var other = tint.darkened(1.0-fade)
	col.append_array(PackedColorArray([tint,tint,other,tint,other,other]))



func put(idx:int,arrays:Array):
	var mesh=ArrayMesh.new()
	if not arrays[Mesh.ARRAY_VERTEX].is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if builder.tiled:resident[idx].mesh=mesh
	else:blocks[idx].mesh=mesh

func build(sim,edits:PackedInt32Array=PackedInt32Array()):
	var heights:PackedInt32Array=sim.elevation
	if last.size()!=heights.size() or not builder or prepared:
		configure(prepared if prepared else Surface.new().prepare(sim))
		prepared=null
		last=heights.duplicate()
		return
	var dirty={}
	var shoulders:={}
	var c:int=builder.C
	var stride:int=builder.stride
	for n in (edits.size() if not edits.is_empty() else heights.size()):
		var i:=edits[n] if not edits.is_empty() else n
		if i<0 or last[i]==heights[i]: continue
		last[i]=heights[i]
		var x=i%N
		var z=i>>index_bits
		if not builder.climate.is_empty(): builder.climate[i]=sim._biome(i)
		var y:float=builder.crest(i,heights) if heights[i]>=6 else maxf(0.,G.surface(heights[i]))
		cells.set_pixel(x,z,Color((heights[i]+3.)*.1,y*.05,0.))
		for dz in range(-1,2):
			for dx in range(-1,2):
				var j:int=(z+dz)*N+((x+dx)&(N-1))
				if j>=0 and j<heights.size() and heights[j]>=6 and j!=i:shoulders[j]=true
		var row=int(z/c)*stride
		var chunk=int(x/c)+row
		dirty[chunk]=true
		if x%c==0: dirty[row+posmod(chunk-1,stride)]=true
		if x%c==c-1: dirty[row+posmod(chunk+1,stride)]=true
		if z%c==0 and z!=0: dirty[chunk-stride]=true
		if z%c==c-1 and z!=H-1: dirty[chunk+stride]=true
		if x%c in [0,c-1] and z%c in [0,c-1]:
			var neighbor:int=row+posmod(chunk+(-1 if x%c==0 else 1),stride)+(-stride if z%c==0 else stride)
			if neighbor>=0 and neighbor<stride*H/c:dirty[neighbor]=true
	if dirty.is_empty():return
	for i in shoulders:
		cells.set_pixel(i%N,i>>index_bits,Color((heights[i]+3.)*.1,builder.crest(i,heights)*.05,0.))
		sim.dirty_cells.append(i)
		# The four mesh corners depend on the neighbouring summit too.
		for dz in [-1,1]:
			for dx in [-1,1]:
				var j:int=i-i%N+dz*N+((i+dx)&(N-1))
				if j>=0 and j<heights.size():dirty[(j/N/c)*stride+(j%N)/c]=true
	image_tex.update(cells)
	if builder.tiled and not builder.climate.is_empty():
		climate_tex.update(Image.create_from_data(N,H,false,Image.FORMAT_R8,builder.climate))
	for idx in dirty:
		if not builder.tiled or resident.has(idx):put(idx,builder.chunk(idx,heights))

func change_material():
	for block in resident.values():
		block.material_override=survey if chart else (region if province_enabled else ground_mat)
	for block in blocks:
		block.material_override=survey if chart else (region if province_enabled else ground_mat)

func _political_pixel(sim,i:int,k:int)->bool:
	var owner:int=sim.territory[i]
	var tint:Color=sim.villages[owner].color if owner>=0 else Color.TRANSPARENT
	if owner>=0 and owner==k:tint.a=.5
	var old:=territory_image.get_pixel(i%N,i>>index_bits)
	if absf(old.a-tint.a)<.004 and absf(old.r-tint.r)<.004 and absf(old.g-tint.g)<.004 and absf(old.b-tint.b)<.004:return false
	territory_image.set_pixel(i%N,i>>index_bits,tint)
	country_dirty[(i%N)/country_side+((i>>index_bits)/country_side)*country_columns]=true
	return true

func borders(sim,enabled:bool,distance:float,k:int=-1):
	if province_enabled!=enabled:
		province_enabled=enabled
		mat.set_shader_parameter("political",enabled)
		change_material()
	if not enabled or chart or not country_tex: return
	region.set_shader_parameter("weight",smoothstep(16.,88.,distance))
	var changed:bool=focused_state!=k
	if province_stamp==sim.border_rev and not changed:return
	if province_stamp>=0 and not changed and sim.changed_borders.is_empty():
		province_stamp=sim.border_rev
		return
	var upload:=changed
	region.set_shader_parameter("solo",k>=0)
	mat.set_shader_parameter("solo",k>=0)
	if province_stamp<0 or (not sim.changed_borders.is_empty() and sim.changed_borders[0]==-1):
		if province_stamp>=0:
			for layer in country_tex.get_layers():country_dirty[layer]=true
		territory_image.fill(Color.TRANSPARENT)
		for i in sim._claimed:_political_pixel(sim,i,k)
		upload=true
	else:
		if changed:
			for id in [focused_state,k]:
				if id<0:continue
				for i in sim._regions.get(id,[]):_political_pixel(sim,i,k)
		for i in sim.changed_borders:
			if _political_pixel(sim,i,k):upload=true
	focused_state=k
	province_stamp=sim.border_rev
	sim.changed_borders.clear()
	if upload:
		for layer:int in country_dirty:
			var area:=Rect2i((layer%country_columns)*country_side,(layer/country_columns)*country_side,country_side,country_side)
			country_tex.update_layer(territory_image.get_region(area),layer)
		country_dirty.clear()

func pick(cam: Camera3D, cursor: Vector2, sim)->int:
	var origin=cam.project_ray_origin(cursor)
	var dir=cam.project_ray_normal(cursor)
	var b=origin.dot(dir)
	var a=b*b-origin.length_squared()
	# Advance through the corrugated summit layer before intersecting the
	# exact terraced lowland surfaces. A lower hit can be behind a cliff.
	for n in range(36,-1,-1):
		var h:float=lerpf(G.surface(5),G.surface(7)*1.42,(n-5)/31.) if n>5 else maxf(G.SEA,G.surface(n))
		var r=G.R+h
		var disc=a+r*r
		if disc<0.: break
		var hit=origin-dir*(b+sqrt(disc))
		var i=G.id(hit.normalized())
		if G.surface(sim.elevation[i],i)>=h or n==0:return i
	return -1


# A ribbon follows each drainage edge. Stepped falls are split at the exact
# boundary; the tiny apron beyond it prevents depth fighting on vertical walls.
func streams(sim):
	watercourses.mesh=null
	if sim.geo.is_empty():
		watershed=null
		mat.set_shader_parameter("drainage",null)
		mat.set_shader_parameter("flowing",false)
		return
	var updated:PackedInt32Array=sim.geo.rivers
	if river_world:
		# New channels need flat beds; drained peaks regain their facets.
		var dirty:={}
		var size:int=builder.C
		var stride:int=builder.stride
		for i in sim.dirty_cells:
			if i<0 or sim.elevation[i]<6 or (builder.rivers[i]<0)==(updated[i]<0):continue
			for dz in [-1,1]:
				for dx in [-1,1]:
					var j:int=i-i%N+dz*N+((i+dx)&(N-1))
					if j>=0 and j<updated.size():dirty[(j/N/size)*stride+(j%N)/size]=true
		builder.rivers=updated
		for idx in dirty:
			if not builder.tiled or resident.has(idx):put(idx,builder.chunk(idx,last))
		if builder.tiled:
			builder.drainage.resize(N*H)
			builder.drainage.fill(0)
			for i in updated.size():
				if updated[i]>=0:builder.mark_course(i,updated[i])
	river_world=sim
	if builder.tiled:
		# Initial encoding was done by the terrain worker in its height pass.
		watershed=ImageTexture.create_from_image(Image.create_from_data(N,H,false,Image.FORMAT_R8,builder.drainage))
		builder.drainage=PackedByteArray()
		mat.set_shader_parameter("drainage",watershed)
		mat.set_shader_parameter("flowing",true)
		for idx in resident:_stream_tile(idx)
		return
	watercourses.mesh=_ribbons(sim,-1)

func _stream_tile(idx:int):
	var geometry=_ribbons(river_world,idx)
	if not geometry:
		if river_tiles.has(idx):
			river_tiles[idx].queue_free()
			river_tiles.erase(idx)
		return
	if not river_tiles.has(idx):
		var node:=MeshInstance3D.new()
		node.material_override=fresh
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible=watercourses.visible
		resident[idx].add_child(node)
		river_tiles[idx]=node
	river_tiles[idx].mesh=geometry

func _ribbons(sim,idx:int):
	pos.clear()
	normals.clear()
	col.clear()
	var links:PackedInt32Array=sim.geo.rivers
	var flow:PackedFloat32Array=sim.geo.flow
	var width:int=builder.C
	var base:int=(idx/builder.stride)*width*N+(idx%builder.stride)*width
	for n in (links.size() if idx<0 else width*width):
		var i:int=n if idx<0 else base+(n/width)*N+n%width
		var k=links[i]
		if k<0 or sim.elevation[i]<=0: continue
		var start=G.at(i)
		var end=G.at(k)
		end.x=start.x+wrapf(end.x-start.x,-N*.5,N*.5)
		var down=end-start
		var side=Vector2(-down.y,down.x)
		var middle=start+down*.5+side*(.11*sin(i*2.569))
		var a=start+Vector2(.115*cos(i*2.48),.096*sin(i*7.02))
		var b=end+Vector2(.115*cos(k*2.48),.096*sin(k*7.02))
		var r=clampf(.046+.021*sqrt(flow[i]),.08,.32)
		var y=G.R+G.surface(sim.elevation[i],i)+.023
		var y2=G.R+maxf(.11,G.surface(sim.elevation[k],k))+.023
		var color=Color("249cce").lerp(Color("1478b9"),minf(.6,flow[i]*.004))
		if absf(y-y2)>.001:
			middle+=down*(.028 if y>y2 else -.028)
			_strip(middle,middle,side,r,y,y2,Color("9eebef"))
		_strip(a,middle,side,r,y,y,color)
		_strip(middle,b,side,r,y2,y2,color)
		# Round tributary junctions and the pools at springs and river mouths.
		var pool=r*1.18
		var center=G.normal(a.x,a.y)*(y+.006)
		for j in 9:
			var t1=Vector2.from_angle(TAU*j/9.)*pool
			var t2=Vector2.from_angle(TAU*(j+1)/9.)*pool
			var left=G.normal(a.x+t1.x,a.y+t1.y)*(y+.006)
			var right=G.normal(a.x+t2.x,a.y+t2.y)*(y+.006)
			pos.append_array(PackedVector3Array([center,left,right]))
			normals.append_array(PackedVector3Array([center.normalized(),left.normalized(),right.normalized()]))
			col.append_array(PackedColorArray([color,color,color]))
	if pos.is_empty():return
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=col
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _strip(a:Vector2,b:Vector2,axis:Vector2,r:float,y:float,y2:float,c:Color):
	var t=axis*r
	var u=G.normal(a.x-t.x,a.y-t.y)*y
	var v=G.normal(a.x+t.x,a.y+t.y)*y
	var w=G.normal(b.x+t.x,b.y+t.y)*y2
	var z=G.normal(b.x-t.x,b.y-t.y)*y2
	var lip=u.lerp(v,.09)
	var tip=z.lerp(w,.09)
	quad(lip,v,w,tip,u.normalized(),c,.975)
	quad(u,lip,tip,z,u.normalized(),Color("68cfe1"))

