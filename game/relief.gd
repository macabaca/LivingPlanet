extends RefCounted
# Thread-owned data. No reference to the planet on screen during a preview build.
var N:int
var H:int
var C:int
var stride:int
var bits:int
var radius:float
var climate:PackedByteArray
const G=preload("res://globe.gd")
var grounds:PackedFloat32Array
var rings:=PackedVector2Array()
var meridians:=PackedVector3Array()
var rivers:=PackedInt32Array()
var drainage:=PackedByteArray()
var tiled:=false
var centers:=PackedVector3Array()
var batches=[]
var cells:Image
var palette=[Color("6cacc5"),Color("f5d492"),Color("a0c959"),Color("68af4e"),Color("379354"),Color("e8ae65"),Color("cfc461"),Color("508c70"),Color("92ab93"),Color("e3f1f3"),Color("ac9c8a"),Color("76ae68")]

var pos = PackedVector3Array()
var normals = PackedVector3Array()
var col = PackedColorArray()
var sides = [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]

var hues = [Color("eac786"),Color("f8d894"),Color("acca63"),Color("90c754"),Color("76b556"),Color("78a75c"),Color("9ea38c"),Color("d3cdbc")]


func prepare(sim):
	N=sim.SIZE
	H=sim.ROWS
	tiled=N>=1024
	C=16 if N<=256 or tiled else 32
	stride=N/C
	bits=roundi(log(N)/log(2.))
	radius=N/TAU
	grounds=G.profile(N)
	climate=sim.geo.get("biomes",PackedByteArray()).duplicate()
	rivers=sim.geo.get("rivers",PackedInt32Array())
	var with_routes:=tiled and not rivers.is_empty()
	if with_routes:drainage.resize(N*H)
	var heights:PackedInt32Array=sim.elevation
	var depth:=PackedByteArray()
	depth.resize(heights.size()*2)
	var original:PackedInt32Array=sim.geo.get("elevation",heights)
	var palette_bytes:=PackedByteArray()
	for h in grounds:palette_bytes.append(roundi(h*12.75))
	for i in heights.size():
		var level:=heights[i]
		if with_routes and rivers[i]>=0:mark_course(i,rivers[i])
		depth[i*2]=roundi((level+3)*25.5)
		if level>0:
			depth[i*2+1]=palette_bytes[level] if level<6 else roundi(crest(i,heights)*12.75)
		if not climate.is_empty() and heights[i]!=original[i]: climate[i]=sim._biome(i)
	cells=Image.create_from_data(N,H,false,Image.FORMAT_RG8,depth)
	# 4096 x 2048 would require a 96 MiB grid of unit vectors. Keep
	# only the longitude and latitude factors, including a shared seam.
	for x in N+1:
		var lon=((x%N)-N*.5)/radius
		meridians.append(Vector3(sin(lon),0,cos(lon)))
	for z in H+1:
		var angle=(H*.5-z)/radius
		rings.append(Vector2(cos(angle),sin(angle)))
	for idx in stride*(H/C):
		if tiled:
			centers.append(direction((idx%stride)*C+(C>>1),int(idx/stride)*C+(C>>1)))
		else:
			batches.append(chunk(idx,heights))
	return self

func mark_course(i:int,k:int):
	# N/E/S/W bits encode both upstream and downstream half-segments.
	if k==i-N:
		drainage[i]|=1
		drainage[k]|=4
	elif k==i+N:
		drainage[i]|=4
		drainage[k]|=1
	elif (k-i+N)%N==1:
		drainage[i]|=2
		drainage[k]|=8
	else:
		drainage[i]|=8
		drainage[k]|=2

func direction(x:int,z:int)->Vector3:
	return meridians[x]*rings[z].x+Vector3.UP*rings[z].y

func summit(i:int,heights:PackedInt32Array)->bool:
	return heights[i]>=6 and (rivers.is_empty() or rivers[i]<0)

func crest(i:int,heights:PackedInt32Array)->float:
	# Peaks grow from their shoulders. A summit overlooking a cliff
	# tapers earlier than one surrounded by other mountain tiles.
	var level:=heights[i]
	var row:=i-i%N
	var west:=row+((i-1)&(N-1))
	var east:=row+((i+1)&(N-1))
	var weight:=0.
	for edge in [west-N,i-N,east-N,west,east,west+N,i+N,east+N]:
		if edge<0 or edge>=heights.size():continue
		if heights[edge]>=level:weight+=1.
		elif heights[edge]>=6:weight+=.55
	var amplitude:=.23+.77*smoothstep(1.,8.,weight)
	return lerpf(grounds[5],G.peak(i,N,level,grounds[level]),amplitude)

func altitude(i:int,heights:PackedInt32Array)->float:
	var h:=heights[i]
	if h<=0:return 0.
	return cells.get_pixel(i%N,i>>bits).g*20. if h>=6 else grounds[h]

func joint(x:int,z:int,heights:PackedInt32Array)->float:
	var west:=(x-1)&(N-1)
	var east:=x&(N-1)
	var north:=maxi(z-1,0)*N
	var south:=mini(z,H-1)*N
	var total:=0.
	var slopes:=0
	for cell in [north+west,north+east,south+west,south+east]:
		if summit(cell,heights):
			total+=altitude(cell,heights)
			slopes+=1
		elif heights[cell]>=6:return altitude(cell,heights)
	if slopes==0:return grounds[5]
	# The outermost edge of a rock face meets the terrace below. The
	# same four samples are used on both sides of a chunk boundary.
	return lerpf(grounds[5],total/slopes,[0.,.08,.25,.63,.98][slopes])

func facet(a:Vector3,b:Vector3,p:Vector3,base:Color,rock:Color):
	var normal:=(p-a).cross(b-a).normalized()
	if normal.dot(p)<0:normal=-normal
	var shade:=base.lerp(rock,1.-smoothstep(.18,.85,normal.dot(p.normalized())))
	pos.append_array(PackedVector3Array([a,b,p]))
	normals.append_array(PackedVector3Array([normal,normal,normal]))
	col.append_array(PackedColorArray([shade,shade,base]))

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,tint:Color,fade:float=1.):
	pos.append_array(PackedVector3Array([a,b,c,a,c,d]))
	normals.append_array(PackedVector3Array([normal,normal,normal,normal,normal,normal]))
	var other = tint.darkened(1.0-fade)
	col.append_array(PackedColorArray([tint,tint,other,tint,other,other]))




func chunk(idx:int,heights:PackedInt32Array):
	# Batches retain these arrays until the main thread uploads them.
	pos=PackedVector3Array()
	normals=PackedVector3Array()
	col=PackedColorArray()
	var left=(idx%stride)*C
	var top=int(idx/stride)*C
	for z in range(top,top+C):
		for x in range(left,left+C):
			var i=z*N+x
			var h=heights[i]
			if h<=0: continue
			var points=[direction(x,z),direction(x+1,z),direction(x+1,z+1),direction(x,z+1)]
			var y=radius+altitude(i,heights)
			var offsets=[i-N,z*N+((x+1)&(N-1)),i+N,z*N+((x-1)&(N-1))]
			var up=(points[0]+points[2]).normalized()
			var east=(points[2]-points[3]).normalized() if z<H-1 else (points[1]-points[0]).normalized()
			var axes=Basis(east,up,east.cross(up))
			var high=0
			var shade=sin(x*.35+sin(z*.57))*sin(z*.31)*.037+fmod(sin(i*333.23)*832.645,1.)*.038
			var latitude=absf(z-H*.5)*128./H
			var c:Color=hues[h]
			var zone=0 if climate.is_empty() else climate[i]
			if zone>0:
				c=palette[zone]
				if h>=6 and zone!=9: c=palette[10]
				if h==7 and zone!=5: c=c.lerp(palette[9],.76)
				if zone in [2,3,4,6,7,8]: c=c.darkened(.026*maxi(0,h-2))
			elif latitude>49: c=palette[9]
			if h==1 and zone not in [8,9,11]: c=palette[1]
			var alpine:=summit(i,heights)
			var joints:=[]
			if alpine:
				joints=[joint(x,z,heights),joint(x+1,z,heights),joint(x+1,z+1,heights),joint(x,z+1,heights)]
				c=Color("c1d5e6") if h==7 or zone==9 else Color("b7a48b")
				c=c.darkened(clampf(.58*(1.08-(y-radius)/grounds[h]),0.,.22))
			var crown:=Color("675e58") if h==6 else Color("7893aa")
			for j in 4:
				var k:int=offsets[j]
				var a:Vector3=points[j]
				var b:Vector3=points[(j+1)%4]
				if alpine:
					var first:float=radius+joints[j]
					var last:float=radius+joints[(j+1)%4]
					facet(a*first,b*last,up*y,c,crown.lerp(c,.15))
					if k>=0 and k<heights.size() and heights[k]<6:
						var base:=radius+altitude(k,heights)
						quad(b*last,a*first,a*base,b*base,axes*sides[j],Color("8a7b71"),.8)
					continue
				if k<0 or k>=heights.size() or summit(k,heights):continue
				var l=heights[k]
				if l>h: high+=1
				if l>=h and h<6: continue
				var depth=radius+altitude(k,heights)
				if depth>=y:continue
				var side=Color("b78455") if h<6 else Color("95847a")
				if l<=0: side=Color("dfaf70")
				if zone==9: side=Color("73a8bd")
				quad(b*y,a*y,a*(y-.09),b*(y-.09),axes*sides[j],c.darkened(.04),.91)
				quad(b*(y-.09),a*(y-.09),a*depth,b*depth,axes*sides[j],side,.76)
			if alpine:continue
			c=c.lightened(shade) if shade>0 else c.darkened(-shade)
			c=c.darkened(high*.047)
			quad(points[0]*y,points[1]*y,points[2]*y,points[3]*y,axes.y,c,.98)
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=col
	return arrays
