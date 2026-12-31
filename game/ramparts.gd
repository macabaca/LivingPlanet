extends Node3D
## One draw call per component, independent of wall count. Render the
## masonry in the tangent frame with the true local longitude scale.
const G=preload("res://globe.gd")
const Art=preload("res://art/cityscape.gd")
var batches:Array[MultiMesh]=[]
var revision:=-1
var terrain:=-1
var last:=Vector3.ZERO
var field:=-1

func setup(material:Material):
	for j in 4:
		var node:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.use_colors=true
		mm.mesh=Art.rampart(j).finish(material)
		node.multimesh=mm
		batches.append(mm)
		add_child(node)

func refresh(s,direction:Vector3,distance:float,palette:PackedColorArray):
	var radius:=0 if distance>122. else (52 if distance<37. else (95 if distance<72. else 154))
	if radius==field and (not radius or (revision==s.urban.revision and terrain==s.terrain_rev and last.distance_squared_to(direction)*G.R*G.R<64.)):return
	field=radius
	revision=s.urban.revision
	terrain=s.terrain_rev
	last=direction
	var chunks:=[[],[],[],[]]
	var tints:=[[],[],[],[]]
	if radius:
		for h:int in s.urban.sites:
			var c:Dictionary=s.urban.sites[h]
			if c.tier<1 or G.world(h,0).distance_squared_to(direction*G.R)>radius*radius:continue
			var owner:int=s.owners[h]
			if owner<0 or owner>=palette.size():continue
			_district(s,h,c,chunks,tints,palette[owner])
	for j in 4:
		var mm:=batches[j]
		var count:int=chunks[j].size()
		if mm.instance_count<count:mm.instance_count=nearest_po2(count)
		mm.visible_instance_count=count
		for i in count:
			mm.set_instance_transform(i,chunks[j][i])
			mm.set_instance_color(i,Color.WHITE)
			mm.set_instance_custom_data(i,tints[j][i])

func _district(s,h:int,c:Dictionary,chunks:Array,tints:Array,tint:Color):
	var radius:=3 if c.tier>=2 else 2
	for j in 4:
		var out:Vector2i=[Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT][j]
		var side:=Vector2i(out.y,-out.x)
		var turn:=Basis(Vector3.UP,j*PI/2)
		# Leave roads as bare gaps when they run into a natural obstacle.
		for step in range(1,radius+1):
			var d:=out*step
			var i:int=s._offset(h,d.x,d.y)
			if not _ground(s,i):break
			_place(chunks,tints,3,h,d,G.surface(s.elevation[i],i)+.029,Basis(Vector3.UP,(1+j)*PI/2),tint)
		if not c.wall:continue
		for a in range(-radius,radius+1):
			var d:=out*radius+side*a
			var i:int=s._offset(h,d.x,d.y)
			if not _ground(s,i):continue
			var y:=G.surface(s.elevation[i],i)
			_place(chunks,tints,1 if a==0 else 0,h,Vector2(d)+Vector2(out)*.48,y,turn,tint)
			if a==radius:_place(chunks,tints,2,h,Vector2(out+side)*(radius+.48),y,turn,tint)

func _ground(s,i:int)->bool:
	return i>=0 and s.elevation[i]>0 and s.elevation[i]<5 and not s.is_river(i) and not s.navy.ports.has(i)

func _place(chunks:Array,tints:Array,j:int,h:int,offset:Vector2,y:float,turn:Basis,tint:Color):
	var uv:=G.at(h)+offset
	var sx:=maxf(.12,cos((G.MID_Z-uv.y)*G.A))
	var axes:=G.frame(uv.x,uv.y)
	var xf:=Transform3D(axes*turn.scaled(Vector3(sx,1.,1.)),axes.y*(G.R+y))
	chunks[j].append(xf)
	tints[j].append(tint)
