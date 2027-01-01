extends RefCounted
## Local map generated from one permanent site seed. The central grid
## survives growth. Outer quarters add connecting streets around it.
var plots:={}
var core:={}
var streets:={}
var links:={}
var anchors:={}
var _curbs:={}
var edges:Array[Vector2i]=[]
var districts:={}
var gates:={}
var h:int
var tier:int
var radius:int
var key:int
var center:=Vector2.ZERO

func _init(s,hub:int,stage:int):
	h=hub
	tier=stage
	key=abs(hash(Vector2i(s.seed_value,h)))
	radius=[3,3,4,5,7][tier]
	var yaw:=float(key%180)*PI/180.
	var skew:=.07+.12*((key>>6)%13)/12.
	var phase:=float((key>>8)%31)*.2
	var delta:=Vector2.from_angle(phase)
	var scale:float=[2.65,2.95,3.49,4.58,6.67][tier]
	center=delta*(scale-2.)*.24
	for z in range(-radius-1,radius+2):
		for x in range(-radius-1,radius+2):
			var i:int=s._offset(h,x,z)
			if i<0:continue
			var q:=Vector2(x,z)
			var v:=(q-center).rotated(yaw)
			var a:=v.angle()
			var border:=scale*(1.+.12*sin(3.*a+phase)+.067*cos(5.*a-phase)+.04*sin(7.*a+yaw))
			v.y*=1.+skew
			v.x*=1.-skew*.52
			var inner:=Vector2(q.rotated(yaw)*Vector2(.96,1.05)).length()<=2.96+.34*sin(3.*a+phase)
			if inner and tier==4:core[i]=true
			if v.length()>border and q.length()>2.14 and not (inner and tier==4):continue
			plots[i]=Vector2i(x,z)
			# Street offsets and plot clusters share the same grid.
			var bx:=floori((x+_bend(z,0))*.33334)
			var bz:=floori((z+_bend(x,1))*.33334)
			districts[i]=absi(hash(Vector3i(key,bx,bz)))%4
	# A bent road runs from each of four gates to the center.
	for j in 4:
		var out:Vector2i=[Vector2i.DOWN,Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT][j]
		var side:=Vector2i(out.y,-out.x)
		var current:=h
		var turn:=1+((key>>(j*3))&1)
		var shift:=1 if key&(2<<(j*3)) else -1
		for n in range(1,radius+4):
			if n==turn+1 or (n==5 and key&(4<<(j*3))):
				var elbow:int=s._offset(current,side.x*shift,side.y*shift)
				if plots.has(elbow) and plots.has(s._offset(elbow,out.x,out.y)):
					_join(current,elbow,2)
					current=elbow
					shift=-shift
			var next:int=s._offset(current,out.x,out.y)
			if next<0:break
			_join(current,next,2)
			if not plots.has(next):
				gates[next]=current
				break
			current=next
	# Add short lanes from through-streets, without drawing unused
	# extensions across the countryside.
	if tier>=2:
		for j in 4:
			var row:=2+((key>>(j+8))&1)
			if tier==2 and ((key>>j)&1)==0:continue
			if j%2:row=-row
			_lane(s,row,j>=2)
			if tier==4:_lane(s,row+signi(row)*3,j>=2)

	# Shift the centreline off the coarse cell centres. Smooth bends while
	# keeping the four gate crossings and the market in their original cells.
	for i in streets:
		var v:=Vector2.ZERO
		for j in links[i]:v+=delta_to(s,i,j)
		var q:=delta_to(s,h,i)
		var drift:=Vector2(sin(q.y*1.27+phase),cos(q.x*.94+phase))*.136
		anchors[i]=Vector2.ZERO if i==h or not plots.has(i) else (v*.22+drift).limit_length(.32)

func delta_to(s,a:int,b:int)->Vector2:
	var w:int=s.SIZE
	return Vector2(posmod(b%w-a%w+w/2,w)-w/2,b/w-a/w)

# Street segments in the parcel's own tangent plane, also at the seam.
func curbs(s,i:int)->Array:
	if _curbs.has(i):return _curbs[i]
	var parts:=[]
	for n in [i,s._offset(i,0,1),s._offset(i,-1,0),s._offset(i,0,-1),s._offset(i,1,0)]:
		if not links.has(n):continue
		var a:Vector2=delta_to(s,i,n)+anchors[n]
		for j in links[n]:
			if j==i or (n!=i and delta_to(s,i,j).length_squared()>2.):continue
			var b:Vector2=delta_to(s,i,j)+anchors[j]
			parts.append([a,b])
	if parts.is_empty():
		var toward:=delta_to(s,i,h).normalized()
		parts.append([toward,toward])
	_curbs[i]=parts
	return parts

func _bend(n:int,axis:int)->int:
	return (1 if key&(1<<(15+axis)) else -1)*int(n>0)

func _lane(s,row:int,vertical:bool):
	var chain:=[]
	var connected:=false
	var shift:=0
	for n in range(-radius,radius+1):
		var q:=Vector2i(row+shift,n) if vertical else Vector2i(n,row+shift)
		var i:int=s._offset(h,q.x,q.y)
		if not plots.has(i):continue
		if not chain.is_empty() and s._distance_sq(chain.back(),i)>1:break
		if streets.has(i):connected=true
		chain.append(i)
		if n==1 and key&(1<<(absi(row)+12)):
			shift=-signi(row)
			var at:int=s._offset(i,shift if vertical else 0,0 if vertical else shift)
			if not plots.has(at):break
			if streets.has(at):connected=true
			chain.append(at)
	if not connected or chain.size()<3:return
	for j in range(1,chain.size()):_join(chain[j-1],chain[j],1)

func _join(a:int,b:int,grade:int):
	if streets.has(a) and streets.has(b) and (Vector2i(a,b) in edges or Vector2i(b,a) in edges):return
	streets[a]=maxi(streets.get(a,0),grade)
	streets[b]=maxi(streets.get(b,0),grade)
	edges.append(Vector2i(a,b))
	if not links.has(a):links[a]=[]
	if not links.has(b):links[b]=[]
	links[a].append(b)
	links[b].append(a)

func frontage(s,i:int)->bool:
	for j in s._neighbors(i):
		if streets.has(j):return true
	return false
