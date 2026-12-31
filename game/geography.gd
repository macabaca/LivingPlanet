extends RefCounted
## Deterministic spherical relief, simplified atmospheric moisture transport and drainage.
# Instance-local geometry keeps background generation independent of the live camera.
var W:int=256
var H:int=128
var N:int=32768
var mask:int=255
var bits:int=8
var center:float=63.5
var arc:float=TAU/256.
var relative:float=1.

func configure(width:int):
	W=width
	H=W>>1
	N=W*H
	mask=W-1
	bits=roundi(log(W)/log(2.))
	center=(H-1)*.5
	arc=TAU/W
	relative=W/256.

func generate(world_seed:int,settings:Dictionary)->Dictionary:
	configure(settings.get("width",256))
	var freq:float=settings.get("scale",1.)
	var high:float=settings.get("heights",1.)
	var ratio:float=settings.get("land",.38)
	var warmth:float=settings.get("heat",0.)
	var rain:float=settings.get("rain",1.)
	var density:float=settings.get("rivers",1.)
	var noise=FastNoiseLite.new()
	noise.seed=world_seed
	noise.frequency=1.
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves=4
	noise.fractal_gain=.45
	var land=PackedFloat32Array()
	var belts=PackedFloat32Array()
	var variation=PackedFloat32Array()
	var area=0.
	var bins=PackedFloat32Array()
	bins.resize(2048)
	# Distort coordinates in Cartesian space, keeping the longitude seam continuous.
	for i in N:
		var lon=((i&mask)-(W-1)*.5)*arc
		var lat=(center-(i>>bits))*arc
		var n=Vector3(sin(lon)*cos(lat),sin(lat),cos(lon)*cos(lat))
		var v=n*2.9
		var warp=Vector3(noise.get_noise_3dv(v),noise.get_noise_3dv(v+Vector3(7,14,9)),noise.get_noise_3dv(v+Vector3(1,7,27)))
		var p=n+.105*warp
		var mass=noise.get_noise_3dv(p*1.47*freq+Vector3(2,11,5))
		var shelves=noise.get_noise_3dv(p*3.7*freq+Vector3(6,13,14))
		var isles=noise.get_noise_3dv(n*(7.1+2.*freq)+Vector3(31,4,8))
		var relief=mass*.81+shelves*.23+isles*(.074+.045*freq)
		var fault=absf(noise.get_noise_3dv((p+.058*warp)*1.84+Vector3(5,47,3)))
		var chain=pow(1.-smoothstep(.0,.182,fault),1.6)
		var belt_strength=clampf(.54+noise.get_noise_3dv(n*2.11+Vector3(7,31,6))*1.74,.0,1.)
		belts.append(chain*belt_strength*(4.7+isles*2.5))
		land.append(relief)
		variation.append(isles)
		var w=sqrt(maxf(0.,1.-n.y*n.y))
		bins[clampi(roundi(relief*1024.)+1024,0,2047)]+=w
		area+=w
	# Histogram is weighted by spherical area. A polar cell is much smaller than an equatorial cell.
	var count=0.
	var sea=0.
	for j in bins.size():
		count+=bins[j]
		if count>=area*(1.-ratio):
			sea=(j-1024.)/1024.
			break
	var heights=PackedInt32Array()
	var raw=PackedFloat32Array()
	var wet=PackedFloat32Array()
	var temp=PackedFloat32Array()
	var bio=PackedByteArray()
	bio.resize(N)
	wet.resize(N)
	var emerged=0.
	for i in N:
		var value=land[i]-sea
		var y=0.
		if value>0.:
			y=.58+minf(value*14.,1.9)+high*(value*3.4+belts[i]*smoothstep(.025,.125,value))
			emerged+=cos((float(i>>bits)-center)*arc)
		else: y=clampf(value*19.,-3.,0.)
		raw.append(minf(y,7.))
		heights.append(clampi(roundi(y),-3,7))
	var network=drainage(raw,heights,true)
	# Alternate trade winds and westerlies. Moisture is picked up at sea and
	# precipitates preferentially on the windward side of uplands.
	for z in H:
		var lat=absf(z-center)*arc
		var deg=rad_to_deg(lat)
		var wind=1 if deg>29. and deg<62. else -1
		var air=.63
		var prev=0.
		var humid=.62+.28*exp(-pow(deg/12.,2))-.35*exp(-pow((deg-26.)/9.,2))
		for j in W*2:
			var i=z*W+((wind*j)&mask)
			var y=maxf(0.,raw[i])
			var ocean=heights[i]<=0
			var rise=maxf(0.,y-prev)
			if ocean: air=lerpf(air,1.,.55)
			else: air=clampf(air*(1.-.048/relative-.17*minf(rise,2.))+.014/relative,.085,1.)
			if j>=W:
				var shadow=clampf((prev-y)*.17,0.,.29)
				wet[i]=clampf(rain*(humid*(.28+.79*air)+rise*.13-shadow+variation[i]*.27),.01,1.)
			prev=y
	for i in N:
		var lat=absf((i>>bits)-center)*arc
		var y=maxf(0.,raw[i]-1.55)
		temp.append(29.4-51.*pow(sin(lat),1.94)-4.4*y+warmth+variation[i]*5.)
	var climate_wet=wet.duplicate()
	var rivers=route(network,heights,wet,density)
	for i in N:
		var h=heights[i]
		if h<=0: continue
		var moisture=wet[i]
		if rivers.rivers[i]!=-1:
			moisture=maxf(.75,moisture)
		elif _adjacent_river(i,rivers.rivers):
			moisture=minf(1.,moisture+.15)
		wet[i]=moisture
		var t=temp[i]
		if t < -7.: bio[i]=9
		elif h>=6: bio[i]=10
		elif t<1.5: bio[i]=8
		elif h==1 and _coastal(i,heights): bio[i]=1
		elif moisture>.82 and h<=2 and t>5.: bio[i]=11
		elif moisture<.24 and t>7.: bio[i]=5
		elif t<8. and moisture>.33: bio[i]=7
		elif t>20. and moisture>.68: bio[i]=4
		elif t>18. and moisture<.51: bio[i]=6
		elif moisture>.46: bio[i]=3
		else: bio[i]=2
	return {"raw":raw,"rainfall":climate_wet,"elevation":heights,"biomes":bio,"temperature":temp,"moisture":wet,"flow":rivers.flow,"rivers":rivers.rivers,"land_ratio":emerged/area}

func _adjacent_river(i:int,r:PackedInt32Array)->bool:
	return r[(i&~mask)+((i+1)&mask)]>=0 or r[(i&~mask)+((i-1)&mask)]>=0 or (i>=W and r[i-W]>=0) or (i<N-W and r[i+W]>=0)

func _coastal(i:int,r:PackedInt32Array)->bool:
	return r[(i&~mask)+((i+1)&mask)]<=0 or r[(i&~mask)+((i-1)&mask)]<=0 or (i>=W and r[i-W]<=0) or (i<N-W and r[i+W]<=0)

# A bucketed priority flood from the coastline fills pits to their spill
# elevation. A cell always drains to a previously visited neighbor.
func drainage(raw:PackedFloat32Array,heights:PackedInt32Array,fill:bool)->Dictionary:
	var queues=[]
	for j in 449: queues.append([])
	var next=PackedInt32Array()
	var order=PackedInt32Array()
	next.resize(N)
	next.fill(-2)
	for i in N:
		if heights[i]<=0:
			next[i]=-1
			queues[0].append(i)
	for j in queues.size():
		var q:Array=queues[j]
		var head=0
		while head<q.size():
			var i:int=q[head]
			head+=1
			var row=i&~mask
			for v in [row+((i+1)&mask),i+W,row+((i-1)&mask),i-W]:
				if v<0 or v>=N or next[v]!=-2: continue
				var h=maxi(j,clampi(roundi(64.*raw[v]),0,448))
				if fill and raw[v]<raw[i]:
					raw[v]=raw[i]
					heights[v]=heights[i]
				next[v]=i
				order.append(v)
				queues[h].append(v)
	return {"order":order,"next":next}

func route(net:Dictionary,heights:PackedInt32Array,moisture:PackedFloat32Array,density:float)->Dictionary:
	var flow=PackedFloat32Array()
	var rivers=PackedInt32Array()
	flow.resize(N)
	rivers.resize(N)
	rivers.fill(-1)
	var threshold=7.8*pow(relative,1.2)/maxf(.001,density)
	for j in range(net.order.size()-1,-1,-1):
		var i:int=net.order[j]
		var downstream:int=net.next[i]
		var weight=cos((float(i>>bits)-center)*arc)
		flow[i]+=weight*maxf(.02,moisture[i]-.11)*(1.+.16*heights[i])
		if heights[downstream]>heights[i]: continue
		flow[downstream]+=flow[i]
		if density>0. and flow[i]>=threshold:
			rivers[i]=downstream
	# A player-made enclosed basin may no longer have an outlet. Trim
	# disconnected tributaries until a downhill route is restored.
	for i in net.order:
		if rivers[i]>=0 and heights[rivers[i]]>0 and rivers[rivers[i]]<0: rivers[i]=-1
	return {"rivers":rivers,"flow":flow}

func reroute(heights:PackedInt32Array,geo:Dictionary,settings:Dictionary):
	if geo.is_empty(): return
	configure(settings.get("width",256))
	var raw:PackedFloat32Array=geo.raw.duplicate()
	for i in N:
		if heights[i]!=geo.elevation[i]: raw[i]=float(heights[i])
	var net=drainage(raw,heights,false)
	var result=route(net,heights,geo.rainfall,settings.get("rivers",1.))
	geo.rivers=result.rivers
	geo.flow=result.flow
	for i in N:
		var m:float=geo.rainfall[i]
		if geo.rivers[i]>=0: m=maxf(.75,m)
		elif heights[i]>0 and _adjacent_river(i,geo.rivers): m=minf(1.,m+.15)
		geo.moisture[i]=m
