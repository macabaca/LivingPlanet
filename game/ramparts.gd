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
var paths:={}
var _cache:={}
var _openings:={}
var _rings:=[]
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
			visible_now[h]=Vector3i(owner,c.tier*2+int(c.wall),c.get("street_version",0))
			near.append(h)
	if not force and visible_now==shown and ((radius<=99 and radius>0)==(not paths.is_empty())):return
	shown=visible_now
	paths.clear()
	for h in _cache.keys():
		if not shown.has(h):_cache.erase(h)
	var all_chunks:=[[],[],[],[],[]]
	var all_tints:=[[],[],[],[],[]]
	chunks=[[],[],[],[],[]]
	tints=[[],[],[],[],[]]
	for h in near:
		var layout=s.urban.plan(s,h)
		if radius<=99:paths.merge(layout.anchors)
		if force or not _cache.has(h) or _cache[h].version!=shown[h]:
			chunks=[[],[],[],[],[]]
			tints=[[],[],[],[],[]]
			_openings.clear()
			_rings.clear()
			if s.urban.sites[h].wall:
				_rings.append(_perimeter(s,layout,false))
				if layout.tier==4:_rings.append(_perimeter(s,layout,true))
			_streets(s,layout)
			for n in _rings.size():_ring(s,layout,_rings[n],palette[s.owners[h]],n==1)
			_cache[h]={"version":shown[h],"meshes":chunks,"inks":tints}
		for j in 5:
			all_chunks[j].append_array(_cache[h].meshes[j])
			all_tints[j].append_array(_cache[h].inks[j])
	chunks=all_chunks
	tints=all_tints
	for j in 5:
		var mm:=batches[j]
		var count:int=chunks[j].size()
		if mm.instance_count<count:mm.instance_count=nearest_po2(count)
		mm.visible_instance_count=count
		for i in count:
			mm.set_instance_transform(i,chunks[j][i])
			mm.set_instance_color(i,white)
			mm.set_instance_custom_data(i,tints[j][i])

# Follow built streets and yards within the surveyed district. Keep
# the historical centre inside, leave undeveloped outskirts outside.
func _perimeter(s,layout,inner:bool)->Dictionary:
	var limit:Dictionary=layout.core if inner else layout.plots
	var mask:={}
	var influence:={}
	for i in limit:
		if s.objects[i]<4 or s.urban.lots.get(i,-1)!=layout.h:continue
		influence[i]=true
		for j in s._neighbors(i):influence[j]=true
	var min_radius:float=2.1 if inner else layout.radius*.66
	for i in limit:
		var q:Vector2=layout.delta_to(s,layout.h,i)
		if q.length()<=min_radius or influence.has(i) or layout.streets.get(i,0)==2:
			mask[i]=true
	# Close notches and include a setback where a roof reaches a boundary.
	for i in limit:
		if mask.has(i):continue
		var n:=0
		for j in s._neighbors(i):
			if mask.has(j):n+=1
		if n>=2:mask[i]=true
	for i in mask.keys():
		if not s.urban.fronts.has(i):continue
		for j in s._neighbors(i):
			if mask.has(j) or s.objects[j]==3:continue
			var dir:Vector2=layout.delta_to(s,i,j)
			for a:Vector3 in s.urban.fronts[i]:
				if dir.dot(Vector2(a.x,a.y))>.18:
					mask[j]=true
					break
	return mask

func _streets(s,layout):
	var access:={}
	for i in layout.plots:
		if s.objects[i]<4 or i==layout.h:continue
		access[i]=true
		for n in s._neighbors(i):access[n]=true
		if not s.urban.fronts.has(i):continue
		for a:Vector3 in s.urban.fronts[i]:
			var q:=Vector2(a.x,a.y)
			var point:=Vector2.INF
			for pair in layout.curbs(s,i):
				if pair[0]==pair[1]:continue
				var near:=Geometry2D.get_closest_point_to_segment(q,pair[0],pair[1])
				if q.distance_squared_to(near)<q.distance_squared_to(point):point=near
			if point==Vector2.INF or q.distance_to(point)>.89:continue
			var delta:=point-q
			var next:int=s._offset(i,roundi(point.x),roundi(point.y))
			if next<0 or s.elevation[next]!=s.elevation[i]:continue
			_line(LANE,_offset_point(s,i,q+.14*delta.normalized(),.026),_offset_point(s,i,point,.026),white,.63)
	# Desire lines without a planned lane need repeated actual crossings.
	# A newly occupied yard closes the shortcut instead of cutting a roof.
	var trails:Dictionary=s.urban.sites[layout.h].get("trails",{})
	for link:Vector2i in trails:
		if trails[link]<4 or link.y in layout.links.get(link.x,[]):continue
		if not layout.plots.has(link.x) or not layout.plots.has(link.y):continue
		if s.objects[link.x]!=0 or s.objects[link.y]!=0:continue
		_segment(s,layout,link.x,link.y,LANE if trails[link]<12 else AVENUE)
	for pair in layout.edges:
		var traffic:=maxi(s.urban.walking.get(pair.x,0),s.urban.walking.get(pair.y,0))
		var main:bool=layout.streets[pair.x]==2 and layout.streets[pair.y]==2
		if not main and traffic<4 and not access.has(pair.x) and not access.has(pair.y):continue
		var broad:bool=layout.tier>=2 and ((main and traffic>=4) or traffic>=12)
		_segment(s,layout,pair.x,pair.y,AVENUE if broad else LANE)

func _offset_point(s,i:int,offset:Vector2,y:float)->Vector3:
	return G.normal(i%s.SIZE+offset.x,i/s.SIZE+offset.y)*(G.R+G.surface(s.elevation[i],i)+y)

func _segment(s,layout,a:int,b:int,j:int):
	if not _ground(s,a) or not _ground(s,b) or not s._edge(a,b):return
	if s.is_river(a) or s.is_river(b) or s.navy.ports.has(a) or s.navy.ports.has(b):return
	if layout.streets.get(a,0)!=2 or layout.streets.get(b,0)!=2:
		for ring in _rings:
			if ring.has(a)!=ring.has(b):return
	var height:=.053 if j==AVENUE else .038
	# Place a gate exactly where this segment crosses the common cell
	# boundary. Unused side alleys do not punch holes in the wall.
	var dir:Vector2=layout.delta_to(s,a,b)
	var start:Vector2=layout.anchors.get(a,Vector2.ZERO)
	var end:Vector2=dir+layout.anchors.get(b,Vector2.ZERO)
	var t:float=(.5-dir.dot(start))/dir.dot(end-start)
	var cross_at:Vector2=start.lerp(end,t)
	var gate:=G.normal(a%s.SIZE+cross_at.x,a/s.SIZE+cross_at.y)
	_openings[Vector2i(a,b)]=gate
	_openings[Vector2i(b,a)]=gate
	var u:=_offset_point(s,a,start,height)
	var v:=_offset_point(s,b,end-dir,height)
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
	var width:=G.model_factor*(sy*.80 if j>=LANE else 1.)
	chunks[j].append(Transform3D(Basis(x,y*height,z*width),(a+b)*.5))
	tints[j].append(tint)

func _ground(s,i:int)->bool:
	return i>=0 and s.elevation[i]>0 and s.elevation[i]<6

# March unit squares on the dual grid. The same inside / outside
# predicate controls construction, farm relocation and wall contours.
func _ring(s,layout,mask:Dictionary,tint:Color,inner:bool):
	var placed:={}
	var r:int=6 if inner else layout.radius+2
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
				var gate:=_openings.has(Vector2i(a,b))
				if gate:pos=_openings[Vector2i(a,b)]*(G.R+y)
				cuts.append(pos)
				openings.append(gate)
				var slot:=Vector2i(a,b)
				if placed.has(slot):continue
				placed[slot]=true
				var up:=pos.normalized()
				var x:=up.cross(G.world(b,0)-G.world(a,0)).normalized()
				var axis:=Basis(x,up,x.cross(up))
				if gate:
					chunks[GATE].append(Transform3D(axis.scaled_local(Vector3(.94,tall,1)*G.model_factor),pos))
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
