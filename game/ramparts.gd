extends Node3D
## Draw static sections in batches. Cache the set of relevant districts
## so development on another continent cannot rebuild this view.
const G=preload("res://globe.gd")
const Art=preload("res://art/cityscape.gd")
const SEGMENT=0
const GATE=1
const TOWER=2
const LANE=3
const AVENUE=4
var batches:Array[MultiMesh]=[]
var revision:=-1
var terrain:=-1
var last:=Vector3.ZERO
var field:=-1
var shown:={}
var chunks:=[]
var tints:=[]
var white:=Color.WHITE

func setup(material:Material):
	for j in 5:
		var node:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.use_colors=true
		mm.mesh=(Art.rampart(j) if j<3 else Art.street(j==AVENUE)).finish(material)
		node.multimesh=mm
		batches.append(mm)
		add_child(node)

# Bound the spherical cap by rows of 64-cell sectors. At a pole
# every longitude is eligible. The final chord check remains exact.
func _nearby(s,direction:Vector3,reach:int)->Array:
	var span:int=s.SIZE>>6
	var pos:=G.coords(direction)
	var arc:=ceili(2.*G.R*asin(minf(1.,reach/(2.*G.R))))+2
	var limit:float=absf(pos.y-G.MID_Z)+arc
	var strip:int=s.SIZE/2 if limit>=s.SIZE*.25 else ceili(arc/cos(limit*G.A))
	var left:=floori(pos.x-strip)>>6
	var right:=mini(left+span-1,ceili(pos.x+strip)>>6)
	var hubs:=[]
	for row in range(maxi(0,floori(pos.y-arc))>>6,(mini(s.ROWS-1,ceili(pos.y+arc))>>6)+1):
		for col in range(left,right+1):
			var sector:=row*span+posmod(col,span)
			if s.urban.districts.has(sector):hubs.append_array(s.urban.districts[sector].keys())
	return hubs

func refresh(s,direction:Vector3,distance:float,palette:PackedColorArray):
	var radius:=0 if distance>150. else (52 if distance<37. else (99 if distance<72. else 164))
	if radius==field and (not radius or (revision==s.urban.revision and terrain==s.terrain_rev and last.distance_squared_to(direction)*G.R*G.R<64.)):return
	var force:bool=field<0 or terrain!=s.terrain_rev
	field=radius
	revision=s.urban.revision
	terrain=s.terrain_rev
	last=direction
	var visible_now:={}
	var near:=[]
	if radius:
		var center:Vector3=direction*G.R
		for h:int in _nearby(s,direction,radius):
			var d:=G.world(h,0).distance_squared_to(center)
			if d>radius*radius:continue
			var c:Dictionary=s.urban.sites[h]
			if c.tier==0:continue
			var owner:int=s.owners[h]
			if owner<0 or owner>=palette.size():continue
			visible_now[h]=owner*16+c.tier*2+int(c.wall)
			near.append(h)
	if not force and visible_now==shown:return
	shown=visible_now
	chunks=[[],[],[],[],[]]
	tints=[[],[],[],[],[]]
	for h in near:
		var layout=s.urban.plan(s,h)
		for pair in layout.edges:
			var main:bool=layout.streets[pair.x]==2 and layout.streets[pair.y]==2
			_segment(s,pair.x,pair.y,AVENUE if main and layout.tier>=2 else LANE)
		if s.urban.sites[h].wall:
			_ring(s,layout,layout.plots,palette[s.owners[h]],false)
			if layout.tier==4:_ring(s,layout,layout.core,palette[s.owners[h]],true)
	for j in 5:
		var mm:=batches[j]
		var count:int=chunks[j].size()
		if mm.instance_count<count:mm.instance_count=nearest_po2(count)
		mm.visible_instance_count=count
		for i in count:
			mm.set_instance_transform(i,chunks[j][i])
			mm.set_instance_color(i,white)
			mm.set_instance_custom_data(i,tints[j][i])

func _point(s,i:int,raise_by:float)->Vector3:
	return G.world(i,G.surface(s.elevation[i],i)+raise_by)

func _segment(s,a:int,b:int,j:int):
	if not _ground(s,a) or not _ground(s,b) or not s._edge(a,b):return
	if s.is_river(a) or s.is_river(b) or s.navy.ports.has(a) or s.navy.ports.has(b):return
	var height:=.053 if j==AVENUE else .038
	var u:=_point(s,a,height)
	var v:=_point(s,b,height)
	var diff:=u.length()-v.length()
	if absf(diff)>.075:
		# Keep a sloping span visible above stepped terrain.
		var top:=maxf(u.length(),v.length())
		var mid:=(u+v).normalized()*(top+.022)
		_line(j,u,mid,white)
		_line(j,mid,v,white)
	else:_line(j,u,v,white)

func _line(j:int,a:Vector3,b:Vector3,tint:Color,sy:=1.):
	var x:=b-a
	if x.length_squared()<.0001:return
	var up:=(a+b).normalized()
	var z:=x.cross(up).normalized()
	var y:=z.cross(x).normalized()
	# Spans still connect the original endpoints. Only the cross-section
	# shrinks. The street surface keeps its original ground clearance.
	var height:=sy*G.model_factor if j==SEGMENT else sy
	chunks[j].append(Transform3D(Basis(x,y*height,z*G.model_factor),(a+b)*.5))
	tints[j].append(tint)

func _ground(s,i:int)->bool:
	return i>=0 and s.elevation[i]>0 and s.elevation[i]<6

# March unit squares on the dual grid. The same inside / outside
# predicate controls construction, farm relocation and wall contours.
func _ring(s,layout,mask:Dictionary,tint:Color,inner:bool):
	var placed:={}
	var r:int=4 if inner else layout.radius+2
	var h:int=layout.h
	var tall:=1.4 if inner else 1.
	var last_tower:=Vector3.ZERO
	for dz in range(-r,r):
		for dx in range(-r,r):
			var tiles:=[s._offset(h,dx,dz),s._offset(h,dx+1,dz),s._offset(h,dx+1,dz+1),s._offset(h,dx,dz+1)]
			var cuts:=[]
			var openings:=[]
			for k in 4:
				var a:int=tiles[k]
				var b:int=tiles[(k+1)%4]
				if mask.has(a)==mask.has(b):continue
				if not mask.has(a):
					var old:=a
					a=b
					b=old
				if not _ground(s,a) or s.is_river(a) or s.navy.ports.has(a) or b<0:continue
				var y:=G.surface(s.elevation[a],a)
				if _ground(s,b) and s.elevation[b]<=4:y=maxf(y,G.surface(s.elevation[b],b))
				var pos:Vector3=(G.world(a,0)+G.world(b,0)).normalized()*(G.R+y)
				var gate:bool=(layout.streets.get(a,0)==2 and layout.streets.get(b,0)==2 and (Vector2i(a,b) in layout.edges or Vector2i(b,a) in layout.edges))
				cuts.append(pos)
				openings.append(gate)
				var slot:=Vector2i(a,b)
				if placed.has(slot):continue
				placed[slot]=true
				var up:=pos.normalized()
				var x:=up.cross(G.world(b,0)-G.world(a,0)).normalized()
				var axis:=Basis(x,up,x.cross(up))
				if gate:
					chunks[GATE].append(Transform3D(axis.scaled_local(Vector3(.89,tall,1)*G.model_factor),pos))
					tints[GATE].append(tint)
				elif pos.distance_squared_to(last_tower)>5. and (a+b+layout.key)%4==0 and not layout.streets.has(a):
					last_tower=pos
					chunks[TOWER].append(Transform3D(axis.scaled_local(Vector3(1,tall,1)*G.model_factor),pos))
					tints[TOWER].append(tint)
			for i in range(0,cuts.size()-1,2):
				var p:Vector3=cuts[i]
				var q:Vector3=cuts[i+1]
				var along:=(q-p).normalized()
				if openings[i]:p+=along*(.32*G.model_factor)
				if openings[i+1]:q-=along*(.32*G.model_factor)
				_line(SEGMENT,p,q,tint,tall)
