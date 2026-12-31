extends RefCounted
## Deterministic relief, atmospheric moisture transport and drainage.
## Create one instance per request. Generation may run on a background Thread.
var W:int=256
var H:int=128
var N:int=32768
var mask:int=255
var bits:int=8
var center:float=63.5
var arc:float=TAU/256.
var relative:float=1.
# Zero chooses automatically, one is useful for deterministic regression tests.
var max_workers := 0
var _workers := 1
var _rows := 1
var _parts: Array[Dictionary] = []
var _lock := Mutex.new()
var _cancelled := false
var _status := "准备地形"
var _fraction := 0.
var _increment := 0.
var _timings := {}
var _start_usec := 0

func configure(width:int):
	W=width
	H=W>>1
	N=W*H
	mask=W-1
	bits=roundi(log(W)/log(2.))
	center=(H-1)*.5
	arc=TAU/W
	relative=W/256.
	_workers=max_workers if max_workers>0 else clampi(OS.get_processor_count()-2,1,12)
	# Keep chunks cache-sized. Writes are confined to worker-local packed arrays.
	_rows=clampi(32768/W,1,maxi(1,H/(_workers*2)))
	_parts.resize(ceili(float(H)/_rows))

func cancel() -> void:
	_lock.lock()
	_cancelled=true
	_lock.unlock()

func is_cancelled() -> bool:
	_lock.lock()
	var value:=_cancelled
	_lock.unlock()
	return value

func progress() -> Dictionary:
	_lock.lock()
	var state:={"stage":_status,"fraction":snappedf(minf(1.,_fraction),.00001)}
	_lock.unlock()
	return state

func _stage(name:String, fraction:float, unit:=0.) -> bool:
	_lock.lock()
	var now:=Time.get_ticks_usec()
	if _start_usec>0:
		_timings[_status]=(now-_start_usec)/1000.
	_start_usec=now
	_status=name
	_fraction=fraction
	_increment=unit
	_lock.unlock()
	return not is_cancelled()

func _tick() -> bool:
	_lock.lock()
	_fraction+=_increment
	var running:=not _cancelled
	_lock.unlock()
	return running

func _run(callback:Callable, title:String, start:float, end:float) -> bool:
	if not _stage(title,start,(end-start)/_parts.size()): return false
	if _workers<=1:
		for i in _parts.size():
			if is_cancelled():return false
			callback.call(i)
	else:
		var task:=WorkerThreadPool.add_group_task(callback,_parts.size(),mini(_workers,_parts.size()),false,title)
		WorkerThreadPool.wait_for_group_task_completion(task)
	return not is_cancelled()

func generate(world_seed:int,settings:Dictionary)->Dictionary:
	configure(settings.get("width",256))
	var geo:=_generate(world_seed,settings)
	_parts.clear()
	if is_cancelled():return {}
	_stage("安置居民与海图准备",1.)
	return geo

func _generate(world_seed:int,settings:Dictionary)->Dictionary:
	var freq:float=settings.get("scale",1.)
	var high:float=settings.get("heights",1.)
	var ratio:float=settings.get("land",.38)
	var warmth:float=settings.get("heat",0.)
	var rain:float=settings.get("rain",1.)
	var density:float=settings.get("rivers",1.)
	if not _run(_noise.bind(world_seed,freq),"塑造大陆与山脉",0.,.47):return {}
	# Keep the old float32 bin additions in exact scanline order. Parallel
	# reductions here can shift the chosen sea level and alter whole coastlines.
	if not _stage("计算海平面",.47,.06/_parts.size()):return {}
	var area:=0.
	var bins:=PackedFloat32Array()
	bins.resize(2048)
	for block in _parts.size():
		var indices:PackedInt32Array=_parts[block].bins
		for row in indices.size()/W:
			var lat:=(center-(block*_rows+row))*arc
			var ny:=Vector3(0,sin(lat),0).y
			var w:=sqrt(maxf(0.,1.-ny*ny))
			for i in range(row*W,(row+1)*W):
				bins[indices[i]]+=w
				area+=w
		_parts[block].erase("bins")
		if not _tick(): return {}
	var count:=0.
	var sea:=0.
	for j in bins.size():
		count+=bins[j]
		if count>=area*(1.-ratio):
			sea=(j-1024.)/1024.
			break
	if not _run(_shape.bind(sea,high),"抬升地表",.53,.57):return {}
	var heights:=PackedInt32Array()
	var raw:=PackedFloat32Array()
	var emerged:=0.
	for block in _parts.size():
		var piece:=_parts[block]
		heights.append_array(piece.height)
		raw.append_array(piece.raw)
		var counts:PackedInt32Array=piece.counts
		for row in counts.size():
			var weight:=cos((float(block*_rows+row)-center)*arc)
			for j in counts[row]:emerged+=weight
		_parts[block]={"variation":piece.variation}
		if is_cancelled():return {}
	var network:=drainage(raw,heights,true)
	if is_cancelled():return {}
	if not _run(_climate.bind(raw,heights,warmth,rain),"模拟盛行风与降水",.79,.87):return {}
	var temp:=PackedFloat32Array()
	var rainfall:=PackedFloat32Array()
	for piece in _parts:
		temp.append_array(piece.temp)
		rainfall.append_array(piece.rain)
		piece.clear()
	var rivers:=route(network,heights,rainfall,density)
	network.clear()
	if is_cancelled():return {}
	if not _run(_biomes.bind(heights,rainfall,temp,rivers.rivers),"划分生态区",.96,.995):return {}
	var bio:=PackedByteArray()
	var wet:=PackedFloat32Array()
	for piece in _parts:
		bio.append_array(piece.bio)
		wet.append_array(piece.wet)
		piece.clear()
	return {"raw":raw,"rainfall":rainfall,"elevation":heights,"biomes":bio,"temperature":temp,"moisture":wet,"flow":rivers.flow,"rivers":rivers.rivers,"land_ratio":emerged/area}

func _noise(block:int, world_seed:int, freq:float) -> void:
	if is_cancelled():return
	var noise:=FastNoiseLite.new()
	noise.seed=world_seed
	noise.frequency=1.
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves=4
	noise.fractal_gain=.45
	var first:=block*_rows
	var end:=mini(H,first+_rows)
	var length:=(end-first)*W
	var land:=PackedFloat32Array()
	var belts:=PackedFloat32Array()
	var variation:=PackedFloat32Array()
	var bins:=PackedInt32Array()
	land.resize(length)
	belts.resize(length)
	variation.resize(length)
	bins.resize(length)
	# Distort coordinates in Cartesian space so the longitude seam is continuous.
	for z in range(first,end):
		if z%4==0 and is_cancelled():return
		var lat:=(center-z)*arc
		var sy:=sin(lat)
		var cy:=cos(lat)
		var local:=(z-first)*W
		for x in W:
			var i:=local+x
			var lon:=(x-(W-1)*.5)*arc
			var n:=Vector3(sin(lon)*cy,sy,cos(lon)*cy)
			var v:=n*2.9
			var warp:=Vector3(noise.get_noise_3dv(v),noise.get_noise_3dv(v+Vector3(7,14,9)),noise.get_noise_3dv(v+Vector3(1,7,27)))
			var p:=n+.105*warp
			var mass:=noise.get_noise_3dv(p*1.47*freq+Vector3(2,11,5))
			var shelves:=noise.get_noise_3dv(p*3.7*freq+Vector3(6,13,14))
			var isles:=noise.get_noise_3dv(n*(7.1+2.*freq)+Vector3(31,4,8))
			var relief:=mass*.81+shelves*.23+isles*(.074+.045*freq)
			var fault:=absf(noise.get_noise_3dv((p+.058*warp)*1.84+Vector3(5,47,3)))
			var chain:=pow(1.-smoothstep(.0,.182,fault),1.6)
			var belt_strength:=clampf(.54+noise.get_noise_3dv(n*2.11+Vector3(7,31,6))*1.74,.0,1.)
			belts[i]=chain*belt_strength*(4.7+isles*2.5)
			land[i]=relief
			variation[i]=isles
			bins[i]=clampi(roundi(relief*1024.)+1024,0,2047)
	_parts[block]={"land":land,"belts":belts,"variation":variation,"bins":bins}
	_tick()

func _shape(block:int,sea:float,high:float) -> void:
	if is_cancelled():return
	var piece:=_parts[block]
	var land:PackedFloat32Array=piece.land
	var belts:PackedFloat32Array=piece.belts
	var heights:=PackedInt32Array()
	var raw:=PackedFloat32Array()
	var counts:=PackedInt32Array()
	heights.resize(land.size())
	raw.resize(land.size())
	counts.resize(land.size()/W)
	for i in land.size():
		var value:=land[i]-sea
		var y:=0.
		if value>0.:
			y=.58+minf(value*14.,1.9)+high*(value*3.4+belts[i]*smoothstep(.025,.125,value))
			counts[i>>bits]+=1
		else:y=clampf(value*19.,-3.,0.)
		raw[i]=minf(y,7.)
		heights[i]=clampi(roundi(y),-3,7)
	_parts[block]={"height":heights,"raw":raw,"counts":counts,"variation":piece.variation}
	_tick()

func _climate(block:int, raw:PackedFloat32Array, heights:PackedInt32Array, warmth:float, rain:float) -> void:
	if is_cancelled():return
	var variation:PackedFloat32Array=_parts[block].variation
	var temp:=PackedFloat32Array()
	var wet:=PackedFloat32Array()
	temp.resize(variation.size())
	wet.resize(variation.size())
	var loss:=1.-.048/relative
	var gain:=.014/relative
	var first:=block*_rows
	for z in range(first,mini(H,first+_rows)):
		var lat:=absf(z-center)*arc
		var deg:=rad_to_deg(lat)
		var wind:=1 if deg>29. and deg<62. else -1
		var air:=.63
		var prev:=0.
		var humid:=.62+.28*exp(-pow(deg/12.,2))-.35*exp(-pow((deg-26.)/9.,2))
		var base:=29.4-51.*pow(sin(lat),1.94)
		var row:=z*W
		for j in W*2:
			var i:=row+((wind*j)&mask)
			var y:=maxf(0.,raw[i])
			var rise:=maxf(0.,y-prev)
			if heights[i]<=0:air=lerpf(air,1.,.55)
			else:air=clampf(air*(loss-.17*minf(rise,2.))+gain,.085,1.)
			if j>=W:
				var at:=i-first*W
				var shadow:=clampf((prev-y)*.17,0.,.29)
				wet[at]=clampf(rain*(humid*(.28+.79*air)+rise*.13-shadow+variation[at]*.27),.01,1.)
				temp[at]=base-4.4*maxf(0.,raw[i]-1.55)+warmth+variation[at]*5.
			prev=y
	_parts[block]={"temp":temp,"rain":wet}
	_tick()

func _biomes(block:int,heights:PackedInt32Array,rainfall:PackedFloat32Array,temp:PackedFloat32Array,rivers:PackedInt32Array) -> void:
	if is_cancelled():return
	var offset:=block*_rows*W
	var end:=mini(offset+_rows*W,N)
	var wet:=rainfall.slice(offset,end)
	var bio:=PackedByteArray()
	bio.resize(end-offset)
	for i in range(offset,end):
		var h:=heights[i]
		if h<=0:continue
		var at:=i-offset
		var moisture:=wet[at]
		# Read cardinal neighbours here. Passing a shared PackedArray to a
		# helper for each cell would contend on its reference counter.
		var row:=i&~mask
		var east:=row+((i+1)&mask)
		var west:=row+((i-1)&mask)
		if rivers[i]!=-1:moisture=maxf(.75,moisture)
		elif rivers[east]>=0 or rivers[west]>=0 or (i>=W and rivers[i-W]>=0) or (i<N-W and rivers[i+W]>=0):
			moisture=minf(1.,moisture+.15)
		wet[at]=moisture
		var t:=temp[i]
		if t < -7.: bio[at]=9
		elif h>=6: bio[at]=10
		elif t<1.5: bio[at]=8
		elif h==1 and (heights[east]<=0 or heights[west]<=0 or (i>=W and heights[i-W]<=0) or (i<N-W and heights[i+W]<=0)):bio[at]=1
		elif moisture>.82 and h<=2 and t>5.: bio[at]=11
		elif moisture<.24 and t>7.: bio[at]=5
		elif t<8. and moisture>.33: bio[at]=7
		elif t>20. and moisture>.68: bio[at]=4
		elif t>18. and moisture<.51: bio[at]=6
		elif moisture>.46: bio[at]=3
		else: bio[at]=2
	_parts[block]={"wet":wet,"bio":bio}
	_tick()

func _adjacent_river(i:int,r:PackedInt32Array)->bool:
	return r[(i&~mask)+((i+1)&mask)]>=0 or r[(i&~mask)+((i-1)&mask)]>=0 or (i>=W and r[i-W]>=0) or (i<N-W and r[i+W]>=0)

func _coast(block:int,heights:PackedInt32Array)->void:
	if is_cancelled():return
	var first:=block*_rows*W
	var end:=mini(N,first+_rows*W)
	var shore:=PackedInt32Array()
	var state:=PackedInt32Array()
	state.resize(end-first)
	state.fill(-1)
	for i in range(first,end):
		if heights[i]>0:
			state[i-first]=-2
			continue
		var row:=i&~mask
		if heights[row+((i+1)&mask)]>0 or heights[row+((i-1)&mask)]>0 or (i>=W and heights[i-W]>0) or (i<N-W and heights[i+W]>0):
			shore.append(i)
	var piece:=_parts[block]
	piece.shore=shore
	piece.state=state
	_tick()

# A priority flood fills pits to their spill elevation. Start only at sea
# cells with a land neighbour; merging in row order preserves all tie breaks.
func drainage(raw:PackedFloat32Array,heights:PackedInt32Array,fill:bool)->Dictionary:
	if not _run(_coast.bind(heights),"测绘海岸",.57,.60):return {}
	var queues:Array[PackedInt32Array]=[]
	for j in 449:queues.append(PackedInt32Array())
	var next:=PackedInt32Array()
	var order:=PackedInt32Array()
	for piece in _parts:
		queues[0].append_array(piece.shore)
		next.append_array(piece.state)
		piece.erase("shore")
		piece.erase("state")
	if not _stage("划分流域",.60):return {}
	var seen:=0
	var coast_size:=queues[0].size()
	var neighbors:=PackedInt32Array([0,0,0,0])
	for j in queues.size():
		var q:=queues[j]
		var head:=0
		while head<q.size():
			var i:=q[head]
			head+=1
			seen+=1
			if (seen&16383)==0:
				_lock.lock()
				_fraction=.6+.19*minf(1.,seen/(coast_size+.54*N))
				_lock.unlock()
				if is_cancelled():return {}
			var row:=i&~mask
			neighbors[0]=row+((i+1)&mask)
			neighbors[1]=i+W
			neighbors[2]=row+((i-1)&mask)
			neighbors[3]=i-W
			for v in neighbors:
				if v<0 or v>=N or next[v]!=-2:continue
				var h:=maxi(j,clampi(roundi(64.*raw[v]),0,448))
				if fill and raw[v]<raw[i]:
					raw[v]=raw[i]
					heights[v]=heights[i]
				next[v]=i
				order.append(v)
				queues[h].append(v)
		queues[j]=PackedInt32Array()
	return {"order":order,"next":next,"filled":fill}

func route(net:Dictionary,heights:PackedInt32Array,moisture:PackedFloat32Array,density:float)->Dictionary:
	if not _stage("汇集河流",.87):return {}
	var flow:=PackedFloat32Array()
	var rivers:=PackedInt32Array()
	flow.resize(N)
	rivers.resize(N)
	rivers.fill(-1)
	var threshold:=7.8*pow(relative,1.2)/maxf(.001,density)
	var order:PackedInt32Array=net.order
	var next:PackedInt32Array=net.next
	var weights:=PackedFloat64Array()
	for z in H:weights.append(cos((float(z)-center)*arc))
	for j in range(order.size()-1,-1,-1):
		if (j&32767)==0:
			_lock.lock()
			_fraction=.87+.09*(1.-j/float(order.size()))
			_lock.unlock()
			if is_cancelled():return {}
		var i:=order[j]
		var downstream:=next[i]
		flow[i]+=weights[i>>bits]*maxf(.02,moisture[i]-.11)*(1.+.16*heights[i])
		if heights[downstream]>heights[i]: continue
		flow[downstream]+=flow[i]
		if density>0. and flow[i]>=threshold:rivers[i]=downstream
	# Edits can create enclosed basins. Filled relief already guarantees an
	# outlet for every river and non-decreasing flow along its entire length.
	if not net.get("filled",false):
		for i in order:
			if rivers[i]>=0 and heights[rivers[i]]>0 and rivers[rivers[i]]<0:rivers[i]=-1
	return {"rivers":rivers,"flow":flow}

func reroute(heights:PackedInt32Array,geo:Dictionary,settings:Dictionary):
	if geo.is_empty(): return
	configure(settings.get("width",256))
	var raw:PackedFloat32Array=geo.raw.duplicate()
	var original:PackedInt32Array=geo.elevation
	var rainfall:PackedFloat32Array=geo.rainfall
	for i in N:
		if heights[i]!=original[i]: raw[i]=float(heights[i])
	var net:=drainage(raw,heights,false)
	if is_cancelled():return
	raw=PackedFloat32Array()
	var result:=route(net,heights,rainfall,settings.get("rivers",1.))
	if is_cancelled():return
	net.clear()
	var streams:PackedInt32Array=result.rivers
	var wet:PackedFloat32Array=geo.moisture
	geo.rivers=streams
	geo.flow=result.flow
	for i in N:
		var m:=rainfall[i]
		if streams[i]>=0: m=maxf(.75,m)
		elif heights[i]>0 and _adjacent_river(i,streams): m=minf(1.,m+.15)
		wet[i]=m
