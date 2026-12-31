extends RefCounted
## Land components identify genuine crossings, including islands at the map seam.
## Scan runs instead of caching four neighbours for half a million cells.
var land := PackedInt32Array()
var _roots := PackedInt32Array()
var sizes := PackedInt32Array()
var seen := PackedInt32Array()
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

func index_map(h:PackedInt32Array,w:int):
	land.resize(h.size())
	land.fill(0)
	_roots=PackedInt32Array([0])
	sizes=PackedInt32Array([0])
	for row in range(0,h.size(),w):
		var x:=row
		while x<row+w:
			if h[x]<=0:
				x+=1
				continue
			var a:=_roots.size()
			var root:=a
			var prior:=0
			_roots.append(a)
			sizes.append(0)
			while x<row+w and h[x]>0:
				land[x]=a
				sizes[root]+=1
				if row>0 and land[x-w]!=prior:
					prior=land[x-w]
					if prior>0:
						_union(root,prior)
						root=_root(root)
				x+=1
		if land[row]>0 and land[row+w-1]>0: _union(land[row],land[row+w-1])
	for i in range(1,_roots.size()): _roots[i]=_root(i)
	for i in land.size(): land[i]=_roots[land[i]]
	seen.resize(h.size())
	seen.fill(0)
	_stamp=0

# A single incremental survey is shared by all ports. Frontier, predecessors
# and samples are serialized so saving mid-survey does not change future trips.
func start(home:int,water:int,reach:int):
	_stamp+=1
	seen[water]=_stamp
	work={"home":home,"limit":reach,"head":0,"queue":PackedInt32Array([water]),
		"parent":PackedInt32Array([-1]),"dist":PackedInt32Array([0]),"coast":{},"foreign":{}}

func resume(saved:Dictionary):
	work=saved
	if work.is_empty():return
	_stamp+=1
	for i in work.queue: seen[i]=_stamp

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

func advance(s,ports:Dictionary,budget:int) -> bool:
	var w:int=s.SIZE
	var h:PackedInt32Array=s.elevation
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
			if j<0 or j>=h.size() or seen[j]==_stamp:continue
			if h[j]>0:
				_sample(s,ports,i,j,head,d)
			elif d<limit:
				seen[j]=_stamp
				work.queue.append(j)
				work.parent.append(head)
				work.dist.append(d+1)
		head+=1
	work.head=head
	return head>=work.queue.size()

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
