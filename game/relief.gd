extends RefCounted
# Thread-owned data. No reference to the planet on screen during a preview build.
var N:int
var H:int
var C:int
var stride:int
var bits:int
var radius:float
var climate:PackedByteArray
var grid=PackedVector3Array()
var tiled:=false
var centers:=PackedVector3Array()
var batches=[]
var cells:Image
var palette=[Color("6cacc5"),Color("f5d492"),Color("a0c959"),Color("68af4e"),Color("379354"),Color("e8ae65"),Color("cfc461"),Color("508c70"),Color("92ab93"),Color("e3f1f3"),Color("ac9c8a"),Color("76ae68")]
const STEP = 0.38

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
	climate=sim.geo.get("biomes",PackedByteArray()).duplicate()
	var heights:PackedInt32Array=sim.elevation
	var depth=PackedFloat32Array()
	depth.resize(heights.size())
	var original:PackedInt32Array=sim.geo.get("elevation",heights)
	for i in heights.size():
		depth[i]=(heights[i]+3.)*.1
		if not climate.is_empty() and heights[i]!=original[i]: climate[i]=sim._biome(i)
	cells=Image.create_from_data(N,H,false,Image.FORMAT_RF,depth.to_byte_array())
	var vectors=PackedVector3Array()
	for x in N+1:
		var lon=(x-N*.5)/radius
		vectors.append(Vector3(sin(lon),0,cos(lon)))
	grid.resize((N+1)*(H+1))
	for z in H+1:
		var angle=(H*.5-z)/radius
		var offset=Vector3.UP*sin(angle)
		var multiplier=cos(angle)
		for x in N+1: grid[z*(N+1)+x]=vectors[x]*multiplier+offset
	for idx in stride*(H/C):
		if tiled:
			centers.append(grid[(int(idx/stride)*C+(C>>1))*(N+1)+(idx%stride)*C+(C>>1)])
		else:
			batches.append(chunk(idx,heights))
	return self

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
			var gi=z*(N+1)+x
			var points=[grid[gi],grid[gi+1],grid[gi+N+2],grid[gi+N+1]]
			var y=radius+h*STEP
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
			for j in 4:
				var k:int=offsets[j]
				var l=heights[k] if k>=0 and k<heights.size() else h
				if l>h: high+=1
				if l>=h: continue
				var a:Vector3=points[j]
				var b:Vector3=points[(j+1)%4]
				var depth=radius+maxi(l,0)*STEP
				var side=Color("b78455") if h<6 else Color("95847a")
				if l<=0: side=Color("dfaf70")
				if zone==9: side=Color("73a8bd")
				quad(b*y,a*y,a*(y-.09),b*(y-.09),axes*sides[j],c.darkened(.04),.91)
				quad(b*(y-.09),a*(y-.09),a*depth,b*depth,axes*sides[j],side,.76)
			c=c.lightened(shade) if shade>0 else c.darkened(-shade)
			c=c.darkened(high*.047)
			quad(points[0]*y,points[1]*y,points[2]*y,points[3]*y,axes.y,c,.98)
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=col
	return arrays
