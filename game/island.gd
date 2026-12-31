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
var country_tex:ImageTexture
var territory_image:Image
var climate_tex:ImageTexture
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

const STEP = 0.38

var sea = MeshInstance3D.new()
var mat = ShaderMaterial.new()
var cells = Image.create(N,H,false,Image.FORMAT_RF)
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
	province_stamp=-1
	territory_image=Image.create(N,H,false,Image.FORMAT_RGBA8)
	country_tex=ImageTexture.create_from_image(territory_image)
	region.set_shader_parameter("states",country_tex)
	mat.set_shader_parameter("states",country_tex)
	mat.set_shader_parameter("tiled",pack.tiled)
	mat.set_shader_parameter("chart",false)
	mat.set_shader_parameter("political",false)
	mat.set_shader_parameter("solo",false)
	province_enabled=false
	resident.clear()
	pending_tiles.clear()
	tile_center=Vector3.ZERO
	tile_radius=-1.
	planet_view=false
	climate_tex=null
	if pack.tiled:
		var data:PackedByteArray=pack.climate
		if data.is_empty(): data.resize(N*H)
		climate_tex=ImageTexture.create_from_image(Image.create_from_data(N,H,false,Image.FORMAT_R8,data))
		mat.set_shader_parameter("habitat",climate_tex)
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
	plane.radial_segments=mini(N,512)
	plane.rings=mini(H,256)-1
	sea.mesh=plane
	
	sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image_tex=ImageTexture.create_from_image(cells)
	mat.set_shader_parameter("relief",image_tex)

# The globe shader always covers every cell. Only nearby cliffs and
# plateaus need explicit geometry. Use chord distance to cross seams and
# approach either pole without discontinuities in the set of resident tiles.
func detail(focus:Vector2,distance:float):
	if not builder or not builder.tiled or last.is_empty():return
	if distance>145.:
		if planet_view:return
		planet_view=true
		tile_radius=-1.
		pending_tiles.clear()
		for node in resident.values():node.queue_free()
		resident.clear()
		return
	planet_view=false
	var normal:Vector3=G.normal(focus.x,focus.y)
	var radius:=13.+distance*.87
	if tile_radius<0. or tile_center.distance_squared_to(normal)*G.R*G.R>16. or absf(radius-tile_radius)>5.:
		tile_center=normal
		tile_radius=radius
		var include:=cos((radius+13.)/G.R)
		var exclude:=cos((radius+27.)/G.R)
		var sorted:Array[Vector2]=[]
		var centers:PackedVector3Array=builder.centers
		for idx in centers.size():
			var dot:=centers[idx].dot(normal)
			if dot>=include and not resident.has(idx):sorted.append(Vector2(dot,idx))
			elif dot<exclude and resident.has(idx):
				resident[idx].queue_free()
				resident.erase(idx)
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
		if Time.get_ticks_usec()>=stop:break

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
	var c:int=builder.C
	var stride:int=builder.stride
	var indices=edits if not edits.is_empty() else range(heights.size())
	for i in indices:
		if i<0 or last[i]==heights[i]: continue
		last[i]=heights[i]
		var x=i%N
		var z=i>>index_bits
		if not builder.climate.is_empty(): builder.climate[i]=sim._biome(i)
		cells.set_pixel(x,z,Color((heights[i]+3.)*.1,0.,0.))
		var row=int(z/c)*stride
		var chunk=int(x/c)+row
		dirty[chunk]=true
		if x%c==0: dirty[row+posmod(chunk-1,stride)]=true
		if x%c==c-1: dirty[row+posmod(chunk+1,stride)]=true
		if z%c==0 and z!=0: dirty[chunk-stride]=true
		if z%c==c-1 and z!=H-1: dirty[chunk+stride]=true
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

func _political_pixel(sim,i:int,k:int):
	var owner:int=sim.territory[i]
	var tint:Color=sim.villages[owner].color if owner>=0 else Color.TRANSPARENT
	if owner>=0 and owner==k:tint.a=.5
	territory_image.set_pixel(i%N,i>>index_bits,tint)

func borders(sim,enabled:bool,distance:float,k:int=-1):
	if province_enabled!=enabled:
		province_enabled=enabled
		mat.set_shader_parameter("political",enabled)
		change_material()
	if not enabled or chart or not country_tex: return
	region.set_shader_parameter("weight",smoothstep(16.,88.,distance))
	var changed:bool=focused_state!=k
	if province_stamp==sim.border_rev and not changed:return
	region.set_shader_parameter("solo",k>=0)
	mat.set_shader_parameter("solo",k>=0)
	if province_stamp<0 or (not sim.changed_borders.is_empty() and sim.changed_borders[0]==-1):
		territory_image.fill(Color.TRANSPARENT)
		for i in sim._claimed:_political_pixel(sim,i,k)
	else:
		if changed:
			for id in [focused_state,k]:
				if id<0:continue
				for i in sim._regions.get(id,[]):_political_pixel(sim,i,k)
		for i in sim.changed_borders:_political_pixel(sim,i,k)
	focused_state=k
	province_stamp=sim.border_rev
	sim.changed_borders.clear()
	country_tex.update(territory_image)

func pick(cam: Camera3D, cursor: Vector2, sim)->int:
	var origin=cam.project_ray_origin(cursor)
	var dir=cam.project_ray_normal(cursor)
	var b=origin.dot(dir)
	var a=b*b-origin.length_squared()
	for h in range(7,-1,-1):
		var r=G.R+maxf(G.SEA,h*G.STEP)
		var disc=a+r*r
		if disc<0.: break
		var hit=origin-dir*(b+sqrt(disc))
		var i=G.id(hit.normalized())
		if sim.elevation[i]>=h or h==0: return i
	return -1


# A ribbon follows each drainage edge. Stepped falls are split at the exact
# boundary; the tiny apron beyond it prevents depth fighting on vertical walls.
func streams(sim):
	watercourses.mesh=null
	if sim.geo.is_empty(): return
	pos.clear()
	normals.clear()
	col.clear()
	var links:PackedInt32Array=sim.geo.rivers
	var flow:PackedFloat32Array=sim.geo.flow
	var incoming=PackedByteArray()
	incoming.resize(links.size())
	for edge in links:
		if edge>=0: incoming[edge]+=1
	for i in links.size():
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
		var y=G.R+sim.elevation[i]*STEP+.023
		var y2=G.R+maxf(.11,sim.elevation[k]*STEP)+.023
		var color=Color("249cce").lerp(Color("1478b9"),minf(.6,flow[i]*.004))
		if y>y2:
			middle+=down*.028
			_strip(middle,middle,side,r,y,y2,Color("9eebef"))
		_strip(a,middle,side,r,y,y,color)
		_strip(middle,b,side,r,y2,y2,color)
		# Round tributary junctions and the pools at springs and river mouths.
		var pool=r*1.08 if incoming[i]==1 else r*1.4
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
	watercourses.mesh=mesh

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

