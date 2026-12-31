extends RefCounted
## Land components identify genuine crossings, including islands at the map seam.
## Scan runs instead of caching four neighbours for half a million cells.
var land := PackedInt32Array()
var _roots := PackedInt32Array()
var sizes := PackedInt32Array()
var seen := PackedByteArray()
var _side_mask:=0
var _width_bits:=0
var _stamp := 0
var work := {}

func _root(a:int) -> int:
	while _roots[a]!=a:
		_roots[a]=_roots[_roots[a]]
		a=_roots[a]
	return a

func _union(a:int,b:int):
	a=_root(a)
	b=_root(b)
	if a==b:return
	if sizes[a]<sizes[b]:
		var swap:=a
		a=b
		b=swap
	_roots[b]=a
	sizes[a]+=sizes[b]

# Each worker reads immutable heights and writes its own run list. Merging
# runs in row order also preserves the historical component IDs used by saves.
const BAND_ROWS:=32

static func _scan_band(band:int,h:PackedInt32Array,w:int,output:Array):
	var runs:=PackedInt32Array()
	var start:=band*BAND_ROWS*w
	for row in range(start,mini(h.size(),start+BAND_ROWS*w),w):
		var i:=row
		while i<row+w:
			while i<row+w and h[i]<=0:i+=1
			if i==row+w:break
			runs.append(i)
			while i<row+w and h[i]>0:i+=1
			runs.append(i)
	output[band]=runs

func index_map(h:PackedInt32Array,w:int,parallel:bool=true):
	var bands:=[]
	bands.resize(ceili(float(h.size())/(w*BAND_ROWS)))
	_width_bits=roundi(log(w)/log(2.))
	if parallel and w>=1024 and OS.get_processor_count()>2:
		var task:=WorkerThreadPool.add_group_task(_scan_band.bind(h,w,bands),bands.size(),mini(8,bands.size()))
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for band in bands.size(): _scan_band(band,h,w,bands)
	var runs:=PackedInt32Array()
	for part in bands:runs.append_array(part)
	var count:=runs.size()>>1
	_roots.resize(count+1)
	sizes.resize(count+1)
	_roots[0]=0
	sizes[0]=0
	var above:=0
	var first:=0
	for offset in range(0,runs.size(),2):
		var id:=1+(offset>>1)
		_roots[id]=id
		sizes[id]=0
		var start:=runs[offset]
		var end:=runs[offset+1]
		var row:=start&~(w-1)
		if start==row:first=id
		# Advance to the first run intersecting this one from above.
		while above<offset and runs[above+1]<=start-w:above+=2
		var j:=above
		var x:=start
		var component:=id
		while j<offset and runs[j]<end-w:
			var meet:=maxi(start,runs[j]+w)
			sizes[component]+=1+meet-x
			_union(component,1+(j>>1))
			component=_root(component)
			x=meet+1
			j+=2
		sizes[component]+=end-x
		if end==row+w and first>0 and runs[(first-1)*2]==row:_union(first,id)
	for i in range(1,count+1):_roots[i]=_root(i)
	land.resize(h.size())
	land.fill(0)
	for offset in range(0,runs.size(),2):
		var id:=_roots[1+(offset>>1)]
		for i in range(runs[offset],runs[offset+1]):land[i]=id
	_stamp=0
	seen.clear()

# A path of length R can visit at most 2R+1 different rows or columns.
# A rolling power-of-two window uniquely identifies every such cell, even
# across the seam. A 170-cell survey needs 256 KiB on a 4096-wide planet.
func _survey(limit:int):
	var side:=mini(1<<_width_bits,nearest_po2(2*limit+1))
	if side!=_side_mask+1 or seen.is_empty():
		_side_mask=side-1
		seen.resize(side*side)
		seen.fill(0)
	_stamp+=1
	if _stamp>255:
		seen.fill(0)
		_stamp=1

func _mark(i:int)->int:
	return ((i>>_width_bits)&_side_mask)*(_side_mask+1)+(i&_side_mask)

# A single incremental survey is shared by all ports. Frontier, predecessors
# and samples are serialized so saving mid-survey does not change future trips.
func start(home:int,water:int,reach:int):
	_survey(reach)
	seen[_mark(water)]=_stamp
	work={"home":home,"limit":reach,"head":0,"queue":PackedInt32Array([water]),
		"parent":PackedInt32Array([-1]),"dist":PackedInt32Array([0]),"coast":{},"foreign":{}}

func resume(saved:Dictionary):
	work=saved
	if work.is_empty():return
	_survey(work.limit)
	for i in work.queue: seen[_mark(i)]=_stamp

func route(index:int)->PackedInt32Array:
	var path:=PackedInt32Array()
	while index>=0:
		path.append(work.queue[index])
		index=work.parent[index]
	path.reverse()
	return path

func _sample(s,ports:Dictionary,i:int,j:int,head:int,d:int):
	var home:int=work.home
	if j==home:return
	if ports.has(j) and ports[j].water==i:
		work.foreign[j]=head
		return
	if d<7 or s.elevation[j]>3 or sizes[land[j]]<8: return
	# A 12x12 coast sector uses the actual map stride. A fixed 128
	# collided with the following latitude on widths above 1536.
	var key:int=(j/s.SIZE/12)*((s.SIZE+11)/12)+(j%s.SIZE)/12
	if work.coast.has(key) or not s._arable(j) or s.objects[j]>1: return
	var room:=0
	for q in s._neighbors(j):
		if s._arable(q):room+=1
	if room<2:return
	work.coast[key]=Vector2i(j,head)

# Only the worker touches the current survey and visit map while expanding
# water. Port ownership and changes on land are resolved at the usual point
# in the tick, in the original breadth-first order.
var _contacts:=PackedInt32Array()

func expand(h:PackedInt32Array,w:int,budget:int) -> void:
	_contacts.clear()
	var stop:int=work.head+budget
	var limit:int=work.limit
	var head:int=work.head
	# Packed arrays are copy-on-write. Operate on the dictionary's unique
	# arrays directly while expanding a bounded number of water cells.
	while head<work.queue.size() and head<stop:
		var i:int=work.queue[head]
		var d:int=work.dist[head]
		var x:=i%w
		for n in 4:
			var j:int
			match n:
				0:j=i+1 if x+1<w else i+1-w
				1:j=i-w
				2:j=i-1 if x>0 else i-1+w
				_:j=i+w
			if j<0 or j>=h.size():continue
			var slot:=((j>>_width_bits)&_side_mask)*(_side_mask+1)+(j&_side_mask)
			if seen[slot]==_stamp:continue
			if h[j]>0:
				_contacts.append(head)
				_contacts.append(j)
			elif d<limit:
				seen[slot]=_stamp
				work.queue.append(j)
				work.parent.append(head)
				work.dist.append(d+1)
		head+=1
	work.head=head

func collect(s,ports:Dictionary) -> bool:
	for n in range(0,_contacts.size(),2):
		var node:=_contacts[n]
		_sample(s,ports,work.queue[node],_contacts[n+1],node,work.dist[node])
	_contacts.clear()
	return work.head>=work.queue.size()

func advance(s,ports:Dictionary,budget:int) -> bool:
	expand(s.elevation,s.SIZE,budget)
	return collect(s,ports)

func finish(s,ports:Dictionary):
	var home:int=work.home
	var port:Dictionary=ports[home]
	var chart:Dictionary=port.chart
	for j in work.foreign:
		if not ports.has(j):continue
		var path:=route(work.foreign[j])
		if path.size()<4:continue
		chart[j]=path
		var reverse:=path.duplicate()
		reverse.reverse()
		ports[j].chart[home]=reverse
	var candidates:Array=work.coast.values()
	candidates.sort_custom(func(a,b):
		var av:=mini(150,sizes[land[a.x]])+(300 if land[a.x]!=land[home] else 0)
		var bv:=mini(150,sizes[land[b.x]])+(300 if land[b.x]!=land[home] else 0)
		return av>bv if av!=bv else a.y<b.y)
	var count:=0
	for pair in candidates:
		if count>=20:break
		if not chart.has(pair.x):chart[pair.x]=route(pair.y)
		count+=1
	port.reach=work.limit
	port.renew=s.elapsed+180
	work={}
