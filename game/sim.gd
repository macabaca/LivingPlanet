extends RefCounted

## The authoritative simulation. Time, random draws and work orders live here,
## independent of viewpoint and frame rate. Cell IDs are z * SIZE + x.
var SIZE: int = 256
var ROWS: int = 128
var CELLS: int = SIZE * ROWS
var navy = preload("res://maritime.gd").new()
var urban=preload("res://settlements.gd").new()
var members := []
var population_limit := 1600
const MAX_NATIONS := 2048
const Sizes = preload("res://world_sizes.gd")
var _nomads := []
var _roam := {}
var _woodlots := {}
var _hub_bins := {}
var _pending := {}
var _regions := {}
var _influence := {}
var civil := preload("res://civilizations.gd").new()
var territory := PackedInt32Array()
var border_rev := 0
var changed_borders := PackedInt32Array()
var _claimed := {}
var _reach := {}
var _borders_dirty := false
var _stamp := 0
var _seen := PackedInt32Array()
const HEIGHT := 0.38
const CALM := 0.11
var _population := preload("res://demography.gd").new()
var parallel_enabled:=true
var actor_batch:=preload("res://actor_batch.gd").new()
var _regrowth := {}
var _plot_bins := {}
const OBJECT_NAMES := ["", "林木", "岩石", "农田", "民居", "谷仓", "瞭望塔", "风车", "商铺"]
const JOB_NAMES := {"board":"登船", "sail":"航行", "soldier":"出征", "mission":"传教", "water":"逐水", "gather":"寻伴", "walk":"漫步", "food":"采果", "tree":"采木", "farm":"收割", "house":"建房", "pioneer":"拓荒", "trade":"贸易", "flee":"避水", "return":"运送"}

const BIOME_NAMES := ["海洋","沙滩","草原","温带林","雨林","荒漠","稀树草原","针叶林","苔原","冰原","高山","湿地"]
const TREE_CHANCE := [0.0,0.0,0.083,0.46,0.59,0.0,0.12,0.37,0.0,0.0,0.0,0.13]
const SUITABILITY := [-100,-4,20,19,12,0,14,13,0,-70,-60,12]

var geo: Dictionary = {}
var settings: Dictionary = {}

# The model renderer consumes this queue. -1 means rebuild everything.
var dirty_cells := PackedInt32Array()
var elevation := PackedInt32Array()
var objects := PackedInt32Array()
var owners := PackedInt32Array()
var people := []
var villages := []
var events := []
var terrain_rev := 0
var object_rev := 0
var sea := CALM
var elapsed := 0.0
var animals := []
var seed_value := 1

var _ticks := 0
var _carry := 0.0
var _uid := 0
var _rng := RandomNumberGenerator.new()
var _fields := {}
var _harvest_rates := {}
var _reserved := {} # Cell -> worker ID, released on interruption or completion.
var _adj := {}
var _parent := PackedInt32Array()
var _queue := PackedInt32Array()

# Allocate the navigation scratch space once per planet. Locally encountered
# neighbors are memoized; untouched wilderness carries only terrain data.
func _size_world(options: Dictionary) -> void:
	settings = options.duplicate(true)
	SIZE = int(settings.get("width",256))
	if SIZE not in Sizes.LOADABLE: SIZE = 1024
	settings.width = SIZE
	_population = preload("res://demography.gd").new()
	urban=preload("res://settlements.gd").new()
	urban.configure(SIZE)
	_population.spacing=urban.pitch
	_regrowth.clear()
	_plot_bins.clear()
	_harvest_rates.clear()
	navy = preload("res://maritime.gd").new()
	population_limit = Sizes.BUDGET[SIZE]
	members.clear()
	_hub_bins.clear()
	_regions.clear()
	_influence.clear()
	_pending.clear()
	_roam.clear()
	_woodlots.clear()
	_nomads.clear()
	for n in 20: _nomads.append({})
	ROWS = SIZE >> 1
	CELLS = SIZE * ROWS
	_adj.clear()
	_reach.clear()
	# Breadth-first routes need one back link per queue slot, rather
	# than a second full planet of parent IDs (32 MiB at width 4096).
	_parent.resize(7400)
	_seen.resize(CELLS)
	_seen.fill(0)
	_stamp = 0
	_queue.resize(7400)
	territory.resize(CELLS)
	territory.fill(-1)
	changed_borders.clear()
	_claimed.clear()
	_borders_dirty = false
	border_rev += 1

func _neighbors(i: int) -> PackedInt32Array:
	if _adj.has(i): return _adj[i]
	var row := i - i % SIZE
	var neighbors := PackedInt32Array([row + posmod(i-1,SIZE),row + (i+1)%SIZE])
	if i >= SIZE: neighbors.append(i - SIZE)
	if i < CELLS - SIZE: neighbors.append(i + SIZE)
	_adj[i] = neighbors
	return neighbors

func _land_score(i: int) -> float:
	var value: float = SUITABILITY[_biome(i)]
	value -= 0.56 * absf(geo.temperature[i] - 17)
	value -= 16.0 * absf(geo.moisture[i] - 0.65)
	value -= 1.5 * absf(elevation[i] - 3)
	var water_bonus := 0.0
	for edge in _neighbors(i):
		if elevation[edge] < 1: value -= 12
		elif is_river(edge): water_bonus = 7
		else: value -= 1.5 * absi(elevation[edge] - elevation[i])
	for dx in [-2,0,2]:
		for dz in [-2,0,2]:
			if dx == 0 and dz == 0: continue
			var cell := _offset(i,dx,dz)
			if cell < 0 or elevation[cell] <= 0: value -= 3.0
			elif is_river(cell): water_bonus = 9
			elif _arable(cell):
				value += 1.2
				if objects[cell] == 1: value += 0.42
	return value + water_bonus + _rng.randf()

func _pick_sites(count: int, generator=null) -> Array:
	# A stratified sample keeps the number of detailed evaluations bounded
	# on large worlds; each region contributes one short-listed valley.
	var cancellable:bool=generator!=null and generator.has_method("is_cancelled")
	var shortlist := {}
	var stride := maxi(1,SIZE >> 8)
	var block := maxi(4,SIZE >> 6) if count>100 else maxi(4,SIZE >> 5)
	if count>512: block=maxi(4,SIZE>>7)
	for row in range(2,ROWS - 2,stride):
		if cancellable and generator.is_cancelled(): return []
		for col in range(0,SIZE,stride):
			var i := mini(ROWS-2,row+_rng.randi_range(0,stride-1)) * SIZE + col + _rng.randi_range(0,stride-1)
			if not _arable(i): continue
			var score := _land_score(i)
			var bucket := (row / block) * SIZE + (col / block)
			if not shortlist.has(bucket) or shortlist[bucket].y < score:
				shortlist[bucket] = Vector2(i,score)
	var sites := []
	var candidates := shortlist.values()
	var nearest := PackedFloat32Array()
	nearest.resize(candidates.size())
	nearest.fill(float(SIZE*SIZE))
	# Alternate nearby fertile valleys with distant regions. These are
	# sampling locations for individuals, never capital or faction assignments.
	for k in count:
		if cancellable and (k&15)==0 and generator.is_cancelled(): return []
		var best := -INF
		var pick := -1
		for idx in candidates.size():
			var i := int(candidates[idx].x)
			var score := float(candidates[idx].y)
			if k > 0:
				var distance := sqrt(float(_distance_sq(i,sites.back())))
				nearest[idx] = minf(nearest[idx],distance)
				if nearest[idx] < urban.pitch: continue
				if k % 2 == 1:
					score -= absf(distance-26.0) * 0.72
					if distance < 18 or distance > 30: score -= 16
				else:
					score += minf(nearest[idx] * 160.0 / SIZE,42.0)
			if score > best:
				best = score
				pick = i
		if pick == -1: break
		sites.append(pick)
	# A sparse archipelago can exhaust the shortlist before reaching a
	# custom population target. Relax spacing only in this final pass.
	if sites.size() < count:
		var nearby:={}
		for site in sites:
			var sector:=_bin(site)
			if not nearby.has(sector): nearby[sector]=[]
			nearby[sector].append(site)
		for gap in [8,6,4]:
			for n in mini(CELLS,12000):
				if sites.size() >= count: break
				if cancellable and (n&255)==0 and generator.is_cancelled(): return []
				var i := _rng.randi_range(SIZE,CELLS-SIZE-1)
				if not _arable(i): continue
				var clear := true
				for b in _around(i):
					if not nearby.has(b): continue
					for other in nearby[b]:
						if _distance_sq(i,other) < gap * gap:
							clear = false
							break
					if not clear: break
				if clear:
					var sector:=_bin(i)
					if not nearby.has(sector): nearby[sector]=[]
					nearby[sector].append(i)
					sites.append(i)
	return sites

func _cell(p: Dictionary) -> int:
	return roundi(p.z) * SIZE + posmod(roundi(p.x), SIZE)

func _distance_sq(a: int, b: int) -> int:
	var dx := absi(a % SIZE - b % SIZE)
	dx = mini(dx, SIZE - dx)
	var dz := floori(float(a) / SIZE) - floori(float(b) / SIZE)
	return dx * dx + dz * dz

func _dry(i: int) -> bool:
	return elevation[i] * HEIGHT > sea

func _log_event(message: String) -> void:
	var year := floori(elapsed / 60) + 1
	var quarter := floori(elapsed / 15) % 4
	events.append("%d年%s · %s" % [year, "春夏秋冬"[quarter], message])
	if events.size() > 180: events.pop_front()

func _set_object(i: int, kind: int, owner: int = -1) -> void:
	if objects[i] == kind and owners[i] == owner: return
	var old:=objects[i]
	var previous:=owners[i]
	var rock_changed:bool=objects[i]==2 or kind==2
	if objects[i] == 3:
		_fields.erase(i)
		_harvest_rates.erase(i)
	if objects[i] == 1: _woodlots[_bin(i)].erase(i)
	if kind==1: _register_tree(i)
	if owners[i] >= 0: _account(owners[i], i, objects[i], -1)
	if owner >= 0: _account(owner, i, kind, 1)
	objects[i] = kind
	owners[i] = owner
	if old>=3 or kind>=3:urban.changed(self,i,old,previous,kind,owner)
	# Removing bare rock restores usable ground even when borders stay put.
	if rock_changed and territory[i]>=0:
		_population.transfer(self,i,territory[i],territory[i])
	if kind == 3: _fields[i] = 100
	dirty_cells.append(i)
	object_rev += 1

func _reset_world(world_seed: int, options: Dictionary) -> void:
	seed_value = world_seed
	geo = {}
	_size_world(options)
	_rng.seed = seed_value
	_ticks = 0
	_carry = 0.0
	_uid = 0
	elapsed = 0.0
	sea = CALM
	animals.clear()
	elevation.resize(CELLS)
	objects.resize(CELLS)
	owners.resize(CELLS)
	objects.fill(0)
	owners.fill(-1)
	events.clear()
	people.clear()
	villages.clear()
	_reserved.clear()
	_fields.clear()
	dirty_cells = PackedInt32Array([-1])
	terrain_rev += 1
	object_rev += 1

func new_ocean(world_seed: int, options: Dictionary = {}) -> void:
	_reset_world(world_seed,options)
	elevation.fill(0)
	_log_event("大洋初生，抬升陆地以供定居")
	navy.prepare(self)

func new_world(world_seed: int, _sandbox: bool = true, empty: bool = false, options: Dictionary = {}, generator=null) -> void:
	_reset_world(world_seed,options)
	settings.trees = clampf(float(settings.get("trees",1.0)),0.0,2.0)
	settings.wildlife = bool(settings.get("wildlife",true))
	if generator==null: generator=preload("res://geography.gd").new()
	geo = generator.generate(world_seed,settings)
	if geo.is_empty(): return
	elevation = geo.elevation.duplicate()
	if not _seed_vegetation(generator): return
	var total := clampi(int(settings.get("people",0)),0,Sizes.MAX_START[SIZE])
	if total == 0:
		var base: int = Sizes.BASE[SIZE]
		total = clampi(roundi(base * sqrt(geo.get("land_ratio",0.38)/0.38)),24,Sizes.MAX_START[SIZE])
	if not empty: _disperse(total,generator)
	if generator.has_method("is_cancelled") and generator.is_cancelled(): return
	if settings.wildlife:
		for kind in [0, 1]:
			for n in (75 if kind == 0 else 10):
				for attempt in 64:
					var i := _rng.randi_range(0,CELLS - 1)
					if not people.is_empty() and n < (9 if kind == 0 else 2):
						i = _offset(_cell(people.front()),_rng.randi_range(-13,13),_rng.randi_range(-13,13))
					if i >= 0 and _pasture(i):
						_wildlife(kind,i)
						break
	if people.is_empty(): _log_event("山河初成，等待先民")
	else: _log_event("%d 位先民散居荒野，逐水草而生" % people.size())
	navy.prepare(self)

func _disperse(total: int, generator=null) -> void:
	# Sample resource-rich regions. Nobody owns a place or starts with a
	# faction. Which people meet depends only on their subsequent positions.
	var sites := _pick_sites(clampi(roundi(total/8.3),2,SIZE >> 1),generator)
	if sites.is_empty(): return
	for n in total:
		var origin: int = sites[n if n<sites.size() else _rng.randi_range(0,sites.size()-1)]
		var radius := 11 if _rng.randf() < 0.12 else 4
		var spot := origin
		for attempt in 18:
			var i := _offset(origin,_rng.randi_range(-radius,radius),_rng.randi_range(-radius,radius))
			if i >= 0 and _arable(i) and objects[i] < 2:
				spot = i
				break
		_spawn(-1,spot)

func _found(k:int, center:int, founders:Array) -> void:
	villages.append({"name":"", "pop":0, "food":0, "wood":0,
		"center":center, "hunger":0, "ration":0, "birth":0, "houses":0, "farms":0, "towns":0,
		"hubs":[], "barns":0, "towers":0, "build":0, "trader":0, "next_restock":0})
	members.append({})
	civil.setup(self,k,founders)
	_population.prepare(villages[k])

func _population_change(k:int,amount:int) -> void:
	var v:Dictionary=villages[k]
	v.pop+=amount
	if v.pop==0 or v.pop==amount:
		_pending[k]=true
		_borders_dirty=true

func _spawn(k: int, i: int, initial_age: int = -1) -> void:
	_uid += 1
	var creed := ""
	var life := _rng.randi_range(600,830)
	if k >= 0:
		var v: Dictionary = villages[k]
		_population_change(k,1)
		creed = v.faith
		v.converts += 1
		if "医学" in v.techs: life += 135
	people.append({"x":float(i % SIZE), "z":floorf(float(i) / SIZE), "id":_uid, "clan":k,
		"job":"walk", "cargo":0, "target":i, "route":[], "wait":_rng.randi_range(1, 13),
		"wet":0, "active":false, "build":0, "life":life, "age":_rng.randi_range(170,300) if initial_age < 0 else initial_age,
		"faith":creed,"satiety":45,"familiar":0,"provisions":0,"peer":-1,"last_tick":_ticks})
	_register(people.back())

func _bin(i:int) -> int:
	return ((i%SIZE)>>4) + (floori(float(i)/SIZE)>>4)*(SIZE>>4)

func _around(i:int) -> Array:
	var b := _bin(i)
	var span := SIZE>>4
	var west := b-1 if b%span!=0 else b+span-1
	var east := b+1 if b%span!=span-1 else b-span+1
	return [west-span,b-span,east-span,west,b,east,west+span,b+span,east+span]

func _track(p:Dictionary) -> void:
	var b := _bin(_cell(p))
	if p.get("sector",-1)==b: return
	if p.has("sector"): _roam[p.sector].erase(p.id)
	if not _roam.has(b): _roam[b] = {}
	_roam[b][p.id] = p
	p.sector = b

func _register(p:Dictionary) -> void:
	if p.clan>=0:
		members[p.clan][p.id] = p
		return
	_nomads[p.id%20][p.id] = p
	p.erase("sector")
	_track(p)

func _detach(p:Dictionary) -> void:
	if p.clan<0:
		_nomads[p.id%20].erase(p.id)
		if p.has("sector"):
			_roam[p.sector].erase(p.id)
			p.erase("sector")
		return
	members[p.clan].erase(p.id)
	var v: Dictionary = villages[p.clan]
	_population_change(p.clan,-1)
	if p.id==v.leader_id: v.leader_id = 0
	if p.faith==v.faith: v.converts -= 1

func change_clan(p:Dictionary,k:int) -> void:
	if k==p.clan: return
	_detach(p)
	p.clan = k
	if k>=0:
		var v: Dictionary = villages[k]
		_population_change(k,1)
		if p.faith=="": p.faith=v.faith
		if p.faith==v.faith: v.converts += 1
	_register(p)

func _join(p:Dictionary,k:int) -> void:
	_cancel(p)
	change_clan(p,k)
	var v: Dictionary = villages[k]
	v.food += p.provisions
	v.wood += 1
	p.peer = -1

func _forage(p:Dictionary,planned:int=-1) -> void:
	var at := _cell(p)
	if p.satiety<20 and _gather_tree(p,at,"food"): return
	if planned>=0:
		if not _path(p,"gather" if p.peer>=0 else "water",planned): _wander(p,3)
		return
	var goal := at
	var best := -INF
	var short := people.size()>=1200
	for dx in [-2,0,2]:
		for dz in [-2,0,2]:
			if short and dx!=0 and dz!=0: continue
			var i := _offset(at,dx,dz)
			if i<0 or not _arable(i): continue
			var score := _rng.randf() * 2.0
			if objects[i] == 1: score += 0.9
			if p.peer>=0: score -= sqrt(float(_distance_sq(i,p.peer)))*0.94
			if not geo.is_empty(): score += float(geo.moisture[i])*1.3
			for edge in _neighbors(i):
				if is_river(edge) or not _dry(edge):
					score += 1.4
					break
			if score>best:
				goal = i
				best = score
	if not _path(p,"gather" if p.peer>=0 else "water",goal): _wander(p,3)

func _encounters() -> void:
	for p in _nomads[_ticks%20].values():
		if p.clan>=0: continue
		var at := _cell(p)
		if not _arable(at): continue
		var nearby := []
		var index := -1
		var best := 170
		var clan := -1
		var dist := 100
		var x := at%SIZE
		var z := floori(float(at)/SIZE)
		var span := SIZE>>4
		var search := []
		for dz in range((z-12)>>4,1+((z+12)>>4)):
			for dx in range((x-12)>>4,1+((x+12)>>4)):
				search.append(dz*span+posmod(dx,span))
		for sector in search:
			if _roam.has(sector):
				var neighbors: Dictionary = _roam[sector]
				for id in neighbors:
					if id==p.id: continue
					var other: Dictionary = neighbors[id]
					var location := _cell(other)
					var d := _distance_sq(at,location)
					if d<=25: nearby.append(other)
					if d<best or (d==best and location<index):
						best = d
						index = location
			if not _hub_bins.has(sector): continue
			for hub in _hub_bins[sector]:
				var d := _distance_sq(at,hub)
				if d>dist or (d==dist and owners[hub]>=clan): continue
				if not _reach.has(hub) or not _reach[hub].cells.has(at):
					var route := {"x":p.x,"z":p.z,"route":[]}
					if not _path(route,"seek",hub): continue
				dist = d
				clan = owners[hub]
		p.peer = index
		if clan>=0:
			p.peer = _nearest(clan,at)
			var town: Dictionary = villages[clan]
			var ceiling := capacity(clan)
			if town.pop >= ceiling.limit or town.hunger>0:
				p.peer = -1
				p.familiar = 0
				continue
			p.familiar = mini(5,p.familiar+1)
			if dist<=36 and p.familiar>=2: _join(p,clan)
			continue
		if nearby.size()<3 or p.provisions==0 or objects[at]>=3 or navy.ports.has(at):
			p.familiar = maxi(0,p.familiar-1)
			continue
		p.familiar = mini(5,p.familiar+1)
		if p.familiar<5 or villages.size()>=MAX_NATIONS: continue
		# A channel or cliff must not bind disconnected groups into a state.
		nearby.sort_custom(func(a,b): return a.id<b.id)
		var reachable := [p]
		var stores := int(p.provisions)
		for other in nearby:
			if other.id == p.id: continue
			var scout := {"x":other.x,"z":other.z,"route":[]}
			if _path(scout,"walk",at):
				reachable.append(other)
				stores += int(other.provisions)
			if reachable.size()>=10: break
		if reachable.size()<4 or stores<reachable.size(): continue
		if not settleable(at,true) or not civil.can_found(self,at,reachable.size()): continue
		var k := villages.size()
		_found(k,at,reachable)
		_set_object(at,7,k)
		for citizen in reachable: _join(citizen,k)
		civil.elect(self,k,reachable,true)
		civil.record(self,[k],"%d 人定居，建立%s" % [reachable.size(),villages[k].name])

# The walkable footprint of a capital changes only when relief or radius
# changes. Keep those local flood fills, even if the governing state changes.
func _footprint(hub:int,radius:int) -> Dictionary:
	if _reach.has(hub) and _reach[hub].radius==radius: return _reach[hub]
	var region := [hub]
	var reached := {hub:true}
	var distances := PackedInt32Array()
	var head := 0
	while head<region.size():
		var i: int = region[head]
		head+=1
		distances.append(_distance_sq(hub,i))
		for edge in _neighbors(i):
			if reached.has(edge) or not _edge(i,edge): continue
			reached[edge] = true
			if _distance_sq(hub,edge)<=radius*radius: region.append(edge)
	_reach[hub] = {"radius":radius,"cells":region,"distance":distances}
	return _reach[hub]

func _rebuild_claims() -> void:
	# Only retile the districts of nations that changed. Each affected
	# cell keeps the distance to its competing capitals.
	if not _borders_dirty:
		for k in villages.size(): _pending[k]=true
	var dirty := {}
	for k in _pending:
		var v: Dictionary = villages[k]
		var targets := {}
		if v.pop>0:
			for hub in v.hubs:
				var radius:int=urban.sites[hub].radius
				var area := _footprint(hub,radius)
				var cells: Array = area.cells
				var distances: PackedInt32Array = area.distance
				for id in cells.size():
					var i: int = cells[id]
					if distances[id] < targets.get(i,1000): targets[i] = distances[id]
			for i in v.assets: targets[i] = -1
		# A change in radius often affects only the outer ring. Keep the
		# interior rankings intact instead of withdrawing an entire country.
		for cell in _regions.get(k,[]):
			if not targets.has(cell):
				_influence[cell].erase(k)
				dirty[cell]=true
		_regions[k] = targets.keys()
		for cell in targets:
			if not _influence.has(cell): _influence[cell]={}
			var claims:Dictionary=_influence[cell]
			if _borders_dirty and claims.get(k,1000)==targets[cell]:continue
			claims[k]=targets[cell]
			dirty[cell]=true
	var changed:=PackedInt32Array()
	for cell in dirty:
		var winner := -1
		var best := 999
		for k in _influence[cell]:
			var distance: int = _influence[cell][k]
			if distance<best or (distance==best and k<winner):
				winner=k
				best=distance
		if winner!=territory[cell]:changed.append(cell)
		elif _borders_dirty:continue
		_population.transfer(self,cell,territory[cell],winner)
		territory[cell]=winner
		if winner>=0: _claimed[cell]=true
		else:
			_claimed.erase(cell)
			_influence.erase(cell)
	if changed_borders.is_empty() or changed_borders[0] != -1:
		if changed_borders.size() + changed.size() > 20000:
			changed_borders = PackedInt32Array([-1])
		else:
			changed_borders.append_array(changed)
	_pending.clear()
	_borders_dirty = false
	border_rev += 1

func capacity(k:int) -> Dictionary:
	return _population.capacity(self,k)

func can_expand(k:int) -> bool:
	return k>=0 and k<villages.size() and _population.can_expand(villages[k],k)

func hub_type(v:Dictionary) -> String:
	return "风车" if v.farms>=1 and (v.houses>=2 or (v.houses>=1 and "木工" in v.techs and "农耕" in v.techs)) else "营地"

func _offset(cell: int, dx: int, dz: int) -> int:
	if cell < 0: return -1
	var i := cell - cell % SIZE + posmod(cell % SIZE + dx, SIZE) + dz * SIZE
	return i if i >= 0 and i < CELLS else -1

func is_river(i: int) -> bool:
	return not geo.is_empty() and geo.rivers[i] >= 0 and _dry(i)

func _biome(i: int) -> int:
	if elevation[i] <= 0: return 0
	if not geo.is_empty() and geo.elevation[i] == elevation[i]: return geo.biomes[i]
	if elevation[i] == 1: return 1
	if elevation[i] >= 6: return 10
	return 2

func _forest_density(i: int) -> float:
	if elevation[i] <= 0 or elevation[i] >= 6 or is_river(i): return 0.0
	var density: float = TREE_CHANCE[_biome(i)] * float(settings.get("trees",1.0))
	if not geo.is_empty():
		if geo.temperature[i] < -15 or geo.temperature[i] > 42: return 0.0
		density *= 0.62 + 0.72 * geo.moisture[i]
	return minf(0.82,density)

func _seed_vegetation(generator=null) -> bool:
	var cancellable:bool=generator!=null and generator.has_method("is_cancelled")
	var rivers:PackedInt32Array=geo.rivers
	var biomes:PackedByteArray=geo.biomes
	var temperature:PackedFloat32Array=geo.temperature
	var moisture:PackedFloat32Array=geo.moisture
	var scale:float=settings.trees
	for i in CELLS:
		if cancellable and (i&65535)==0 and generator.is_cancelled(): return false
		if elevation[i]<=0 or rivers[i]>=0: continue
		var roll := _rng.randf()
		var density:=0.0
		if elevation[i]<6 and temperature[i]>=-15 and temperature[i]<=42:
			density=minf(0.82,TREE_CHANCE[biomes[i]]*scale*(0.62+0.72*moisture[i]))
		if roll<density:
			objects[i] = 1
			_register_tree(i)
		elif roll > (0.82 if elevation[i] >= 6 else 0.98): objects[i] = 2
	return true

func _register_tree(i:int) -> void:
	var b := _bin(i)
	# Bins have at most 256 entries and use four bytes per tree. Iteration
	# is the common operation; removing a harvested tree is local.
	if not _woodlots.has(b): _woodlots[b]=PackedInt32Array()
	_woodlots[b].append(i)

func _gather_tree(p:Dictionary,at:int,job:String) -> bool:
	# Keep the same demand check and walking budget. Lumber crews try
	# reachable trees in their own settlement before going outside.
	var inner:Array[int]=[]
	var home:=-1
	var layout
	if job=="tree" and p.clan>=0 and villages[p.clan].towns:
		home=_nearest(p.clan,at)
		layout=urban.plan(self,home)
	var nearest := -1
	var best := 100
	var span := SIZE>>4
	var x := at%SIZE
	var z := floori(float(at)/SIZE)
	for dz in range((z-10)>>4,1+((z+10)>>4)):
		for dx in range((x-10)>>4,1+((x+10)>>4)):
			var b := dz*span+posmod(dx,span)
			if not _woodlots.has(b): continue
			for i in _woodlots[b]:
				var d := _distance_sq(i,at)
				if d>100 or _reserved.has(i):continue
				if navy._rev==terrain_rev and navy.atlas.land[i]!=navy.atlas.land[at]: continue
				if home>=0 and layout.plots.has(i):
					inner.append(d*CELLS+i)
					continue
				if d>best or (d==best and i>=nearest):continue
				best=d
				nearest=i
	if not inner.is_empty():
		inner.sort()
		for candidate in inner:
			if _path(p,job,candidate%CELLS):return true
	return nearest>=0 and _path(p,job,nearest)

func _pasture(i: int) -> bool:
	return objects[i] <= 1 and _biome(i) in [2,3,4,6,7,11] and not is_river(i)

func _arable(i: int) -> bool:
	return _dry(i) and not is_river(i) and _biome(i) not in [9,10]

func water_changed(i:int) -> void:
	dirty_cells.append(i)
	_harvest_rates.erase(i)
	for near in _neighbors(i): _harvest_rates.erase(near)
	if territory[i]>=0: _population.transfer(self,i,territory[i],territory[i])

func _crop_rate(i: int, season: int) -> int:
	if _harvest_rates.has(i): return _harvest_rates[i][season]
	if geo.is_empty():
		_harvest_rates[i]=Vector4i(10,13,9,5)
		return _harvest_rates[i][season]
	var wet: float = geo.moisture[i]
	if wet<.85:
		var streams:PackedInt32Array=geo.rivers
		var lo:=i&~(SIZE-1)
		var west:=lo+((i-1)&(SIZE-1))
		var east:=lo+((i+1)&(SIZE-1))
		if (streams[west]>=0 and _dry(west)) or (streams[east]>=0 and _dry(east)) or (i>=SIZE and streams[i-SIZE]>=0 and _dry(i-SIZE)) or (i<CELLS-SIZE and streams[i+SIZE]>=0 and _dry(i+SIZE)):
			wet=.85
	# Both equinoxes share a temperature; northern and southern summers swap.
	var amplitude := absf(float(i/SIZE) - (ROWS - 1)*0.5) * 2.0 / (ROWS - 1)
	var delta:=(14. if i<CELLS/2 else -14.)*amplitude
	var t:float=geo.temperature[i]
	var potential:=3+14*wet
	var common:=maxi(1,roundi(potential*clampf(1.25-absf(t-21.)/23.,.1,1.)))
	var summer:=maxi(1,roundi(potential*clampf(1.25-absf(t+delta-21.)/23.,.1,1.)))
	var winter:=maxi(1,roundi(potential*clampf(1.25-absf(t-delta-21.)/23.,.1,1.)))
	var rates:=Vector4i(common,summer,common,winter)
	_harvest_rates[i]=rates
	return rates[season]

func _cancel(p: Dictionary) -> void:
	if _reserved.get(p.target, -1) == p.id: _reserved.erase(p.target)
	if p.build > 0:
		var v:Dictionary=villages[p.clan]
		var hub:int=p.get("project",-1)
		v.projects.erase(hub)
		v.pending_units[p.build]=maxi(0,v.pending_units.get(p.build,1)-1)
		v.build=v.projects.size()
		p.build=0
		p.erase("project")
		p.erase("addition")
		p.erase("address")
	p.active = false
	p.route.clear()
	p.wait = 0
	p.job = "walk"

func _remove_person(index: int) -> void:
	var p: Dictionary = people[index]
	_cancel(p)
	people.remove_at(index)
	_detach(p)
	if p.clan>=0 and villages[p.clan].pop==0: civil.fall(self,p.clan)

const BUILD_FIELDS := ["", "", "", "farms", "houses", "barns", "towers", "towns", "shops"]
const BUILD_COST := [0,0,0,2,4,6,9,12,3]
const BUILD_TICKS := 36

func _account(k: int, i: int, kind: int, delta: int) -> void:
	var v: Dictionary = villages[k]
	v[BUILD_FIELDS[kind]] += delta
	if delta > 0:
		v.assets[i] = kind
		if kind==3:
			v.plots[i] = true
			var sector:=_bin(i)
			if not _plot_bins.has(sector): _plot_bins[sector]={}
			_plot_bins[sector][i]=true
	else:
		v.assets.erase(i)
		if kind==3:
			v.plots.erase(i)
			if _plot_bins.has(_bin(i)): _plot_bins[_bin(i)].erase(i)
	if kind == 7 or territory[i] != k or delta<0:
		_pending[k]=true
		_borders_dirty = true
	elif _influence.has(i):
		# New buildings secure their own plot immediately. Otherwise an
		# expanding neighbour might claim it until the next full reload.
		_influence[i][k]=-1
	if kind != 7: return
	var b := _bin(i)
	if delta > 0:
		v.hubs.append(i)
		if not _hub_bins.has(b): _hub_bins[b] = {}
		_hub_bins[b][i]=true
	else:
		if _hub_bins.has(b): _hub_bins[b].erase(i)
		v.hubs.erase(i)
		_reach.erase(i)
	if v.towns > 0: v.center = v.hubs.front()

func step(dt: float) -> void:
	_carry += maxf(0,dt)
	while _carry + 0.000001 >= 0.1:
		_carry -= 0.1
		_ticks += 1
		elapsed = _ticks * 0.1
		if parallel_enabled: navy.begin_survey(self)
		_settlement_tick()
		_encounters()
		civil.update(self)
		# Spread independent actors across ticks. Clock-based aging and
		# movement preserve elapsed time even when the population changes.
		var stride := 5 if people.size()>=1200 else (2 if people.size()>=320 else 1)
		if people.size()>=12000: stride=8 if people.size()>=24000 else 6
		var last := people.size()-1
		last -= posmod(last-_ticks,stride)
		if people.size()>=1200:
			actor_batch.run(self,last,stride,parallel_enabled)
		else:
			for index in range(last,-1,-stride): _actor_tick(index)
		_animal_tick()
		navy.tick(self)
		if _borders_dirty: _rebuild_claims()

func _actor_tick(index:int) -> void:
	var p:Dictionary=people[index]
	var ticks:=clampi(_ticks-int(p.last_tick),1,10)
	var years:=_ticks/10-int(p.last_tick)/10
	p.last_tick=_ticks
	if years>0: p.age+=years
	if p.get("aboard",0)>0: return
	if p.clan<0: p.satiety-=years
	if p.age>=p.life or (p.clan<0 and p.satiety<=0):
		_remove_person(index)
		return
	_worker_tick(p,ticks)
	if p.clan<0: _track(p)
	if p.wet>=80:
		_log_event((villages[p.clan].name if p.clan>=0 else "荒野") + "失去一名居民")
		_remove_person(index)

# Worker paths are short searches over walkable cells. A worker checks each
# edge once more before moving across it, so edits can interrupt existing jobs.
func _edge(a: int, b: int) -> bool:
	return elevation[b] > 0 and absi(elevation[a] - elevation[b]) <= 3

func _path(p: Dictionary, job: String, goal: int = -1, direct_only:bool=false) -> bool:
	var from := _cell(p)
	if job=="return" and goal<0 and villages[p.clan].towns>0: goal=_nearest(p.clan,from)
	if goal>=0 and navy._rev==terrain_rev and navy.atlas.land[from]!=navy.atlas.land[goal] and job!="return":
		return false
	if goal>=0 and _distance_sq(from,goal)<=900:
		var trail := []
		var here := from
		while here != goal:
			var dx := posmod(goal%SIZE-here%SIZE+SIZE/2,SIZE)-SIZE/2
			var next := here
			if dx!=0: next=here-here%SIZE+posmod(here+signi(dx),SIZE)
			if next==here or not _edge(here,next):
				next=here+signi((goal-goal%SIZE)-(here-here%SIZE))*SIZE
				if next==here or not _edge(here,next): break
			trail.append(next)
			here=next
		if here==goal:
			trail.reverse()
			p.route=trail
			p.target=goal
			p.job=job
			p.active=true
			p.wait=0
			if job in ["farm","food","tree","house","pioneer"]: _reserved[goal]=p.id
			return true
	if direct_only: return false
	if job=="return": goal=-1
	_queue[0] = from
	_stamp += 1
	if _stamp >= 2000000000:
		_seen.fill(0)
		_stamp = 1
	_seen[from] = _stamp
	if goal>=0 and (job in ["trade","mission","soldier"] or (job=="walk" and objects[goal]==7)):
		return _journey(p,job,goal)
	var head := 0
	var tail := 1
	var limit := 850 if goal >= 0 else 172
	if job in ["trade","mission","soldier"]: limit = 3350
	if job in ["gather","water","walk"]: limit = 104
	if job=="seek": limit = 310
	if job in ["tree","food"]: limit = 195
	var i := from
	while head < tail and head < limit:
		i = _queue[head]
		head += 1
		var ok := i == goal
		if goal < 0:
			match job:
				"food", "tree": ok = objects[i] == 1 and not _reserved.has(i)
				"flee": ok = _dry(i)
				"return": ok = objects[i] == 7 and owners[i] == p.clan
		if ok:
			p.route.clear()
			p.target = i
			p.job = job
			p.active = true
			p.wait = 0
			var slot:=head-1
			while slot>0:
				p.route.append(_queue[slot])
				slot=_parent[slot]
			if job in ["farm", "food", "tree", "house", "pioneer"]: _reserved[p.target] = p.id
			return true
		for n in _neighbors(i):
			if _seen[n] == _stamp: continue
			if job != "flee" and not _edge(i, n): continue
			if tail>=_queue.size(): break
			_queue[tail] = n
			_parent[tail] = head-1
			_seen[n] = _stamp
			tail += 1
	return false

func _journey(p:Dictionary,job:String,goal:int) -> bool:
	# For a long journey, explore steps towards the destination first.
	# In a cardinal grid every detour adds exactly two to distance walked
	# plus estimated distance left. Only two frontiers are needed.
	var toward:=[0]
	var beyond:=[]
	var tail:=1
	var gx:=goal%SIZE
	var gy:=goal/SIZE
	var mask:=SIZE-1
	for turn in 3350:
		if toward.is_empty():
			if beyond.is_empty(): return false
			var next_layer:=beyond
			beyond=toward
			toward=next_layer
		var slot:int=toward.pop_back()
		var cell:=_queue[slot]
		if cell==goal:
			p.route.clear()
			while slot>0:
				p.route.append(_queue[slot])
				slot=_parent[slot]
			p.target=goal
			p.job=job
			p.active=true
			p.wait=0
			return true
		var x:=cell&mask
		var dx:=((gx-x+SIZE/2)&mask)-SIZE/2
		var along:=cell-x+((x+signi(dx))&mask)
		var across:=cell+signi(gy-cell/SIZE)*SIZE
		for n in _neighbors(cell):
			if _seen[n]==_stamp or elevation[n]<=0 or absi(elevation[n]-elevation[cell])>3: continue
			if tail>=_queue.size(): break
			_queue[tail]=n
			_parent[tail]=slot
			_seen[n]=_stamp
			if n==along or n==across: toward.append(tail)
			else: beyond.append(tail)
			tail+=1
	return false

func _advance(p: Dictionary, distance: float) -> void:
	var next: int = p.route.back()
	var pos := Vector2(p.x, p.z)
	var target := Vector2(next % SIZE, floorf(float(next) / SIZE))
	if target.x - pos.x > SIZE / 2.0: target.x -= SIZE
	if pos.x - target.x > SIZE / 2.0: target.x += SIZE
	pos = pos.move_toward(target, distance)
	p.x = fposmod(pos.x, SIZE)
	p.z = pos.y
	if pos == target: p.route.pop_back()

func _wander(p: Dictionary, n: int, home: int = -1) -> void:
	var here := _cell(p)
	p.route.clear()
	var prior := -1
	for s in n:
		var best := -1
		var best_score := -100.0
		for j in _neighbors(here):
			if not _edge(here,j): continue
			var score := _rng.randf()
			if j == prior: score -= 5
			if home >= 0: score -= 0.018 * _distance_sq(home, j)
			elif p.get("kind",-1) == 0 and _pasture(j): score += 0.62
			if score > best_score:
				best = j
				best_score = score
		if best < 0: break
		prior = here
		here = best
		p.route.push_front(here)
	p.target = here
	p.active = true
	p.job = "walk"

func land_id(at:int) -> int:
	# The maritime chart is generated from actual relief, including worlds
	# created by hand. A stale chart cannot certify an overland route.
	if at<0 or at>=CELLS or navy._rev!=terrain_rev or navy.atlas.land.size()!=CELLS: return 0
	return navy.atlas.land[at]

func _nearest(k:int,at:int) -> int:
	var v:Dictionary=villages[k]
	var origin:int=v.center
	if v.hubs.size()<2 or at<0 or at>=CELLS: return origin
	var land:=land_id(at)
	var best:=2147483647
	var close:=-1
	# In a large state a nearby hub can be found in its 3x3 bin area.
	# Anything closer than one bin width must also lie in those bins.
	if v.hubs.size()>28 and land>0:
		for bin_id in _around(at):
			if not _hub_bins.has(bin_id): continue
			for h in _hub_bins[bin_id]:
				if owners[h]!=k or navy.atlas.land[h]!=land: continue
				var d:=_distance_sq(at,h)
				if d<best or (d==best and h<close):
					best=d
					close=h
		if best<256: return close
	# A ship, an isolated resident or a foreign soldier may be on another
	# component. In that case callers still need the closest known outpost.
	var alternative:=2147483647
	for h in v.hubs:
		var d:=_distance_sq(at,h)
		if land>0 and navy.atlas.land[h]==land:
			if d<best or (d==best and h<close):
				best=d
				close=h
		elif close<0 and (d<alternative or (d==alternative and h<origin)):
			alternative=d
			origin=h
	return close if close>=0 else origin

func settleable(at:int, first:bool=false) -> bool:
	# A new centre needs connected, productive, unclaimed hinterland.
	# Never count the far shore of a channel or land behind a cliff.
	if at<0 or at>=CELLS or territory[at]>=0 or objects[at]>=2: return false
	if not urban.apart(self,at):return false
	var frontier:=[at]
	var seen:={at:true}
	var head:=0
	var need:=5 if first else 12
	var yield_needed:=0 if first else 600 # Founders are checked by civil.can_found.
	while head<frontier.size():
		var cell:int=frontier[head]
		head+=1
		if territory[cell]>=0 or objects[cell]>=2 or navy.ports.has(cell): continue
		var productive:int=_population.points(self,cell)
		if productive<=0: continue
		yield_needed-=productive
		need-=1
		if need<=0 and yield_needed<=0: return true
		for neighbor in _neighbors(cell):
			if seen.has(neighbor) or _distance_sq(at,neighbor)>16 or not _edge(cell,neighbor): continue
			seen[neighbor]=true
			frontier.append(neighbor)
	return false

func _site(i: int, kind: int, worker:int=-1) -> bool:
	if i<0 or i>=CELLS or not _arable(i) or objects[i]!=0 or navy.ports.has(i): return false
	if _reserved.has(i) and _reserved[i]!=worker: return false
	if kind in [3,7] and _biome(i) in [5,8]: return false
	if kind in [3,4,5,6,8]:return true
	for sector in _around(i):
		if not _hub_bins.has(sector): continue
		for hub in _hub_bins[sector]:
			if _distance_sq(hub,i)<(90 if kind==7 else 5): return false
	for j in _neighbors(i):
		if objects[j] >= 4: return false
	return kind!=7 or settleable(i)

func _site_quality(i:int,kind:int,at:int) -> float:
	var rating:float = -0.02*_distance_sq(i,at)
	if kind in [3,7]:
		if not geo.is_empty():
			rating += geo.moisture[i]*3.5 - absf(geo.temperature[i]-19.0)*0.09
		for n in _neighbors(i):
			if is_river(n): rating+=2.0
			if not _arable(n): rating-=0.5
			if kind==7 and objects[n]==1: rating+=1.2
	else: rating+=1.0 if territory[i]>=0 else 0.0
	return rating

func _build_work(p: Dictionary, v: Dictionary, home:int=-1) -> bool:
	if v.wood<2 or v.next_restock>elapsed: return false
	var at:=_cell(p)
	var hub:=(home if home>=0 else _nearest(p.clan,at)) if v.towns else at
	if v.projects.has(hub) or elapsed<v.next_bids.get(hub,0.0): return false
	var kind:=_population.request(self,v,p.clan,at,hub)
	if kind==0:
		v.next_bids[hub]=elapsed+1.5
		return false
	if v.wood<BUILD_COST[kind] or v.wood<_committed_wood(v)+BUILD_COST[kind]:
		v.next_bids[hub]=elapsed+0.7
		return false
	v.next_bids[hub]=elapsed+2.5
	var tier:int=urban.sites[hub].tier if v.towns else 0
	var layout=urban.plan(self,hub) if kind!=7 else null
	var r:=mini(10,5+tier+int(tier==4)) if kind==3 else int(layout.radius+1 if layout else 5)
	if kind==7:r=urban.pitch+8 if v.towns else 5
	var best:=-INF
	var chosen:=-1
	var options:=0
	var address:=Vector3.INF
	for attempt in (26 if kind==7 else 56):
		var dx:=_rng.randi_range(-r,r)
		var dz:=_rng.randi_range(-r,r)
		var dist:=dx*dx+dz*dz
		if kind==7 and v.towns and (dist<urban.pitch*urban.pitch or dist>r*r):continue
		if kind==3 and (dist<9 or dist>r*r):continue
		if kind in [5,6] and dist<5:continue
		if kind in [4,5,6,8] and (dist>r*r or dist==0):continue
		var i:=_offset(hub,dx,dz)
		if i<0 or (kind!=7 and territory[i]!=p.clan): continue
		if _distance_sq(at,i)>(1156 if kind==7 else 256):continue
		var infill:bool=kind==4 and objects[i]==4 and urban.infill_allowed(self,i,hub,p.clan)
		if not infill and not _site(i,kind):continue
		var rating:=_site_quality(i,kind,at)
		if layout:
			if kind==3:
				if layout.plots.has(i):rating-=75.
				if layout.streets.has(i):rating-=40.
			else:
				if layout.streets.has(i) and kind!=4 and kind!=8:continue
				if kind==8:
					if not layout.plots.has(i) or (not layout.streets.has(i) and not layout.frontage(self,i)):continue
					if tier==4 and not layout.core.has(i):rating+=4.
				if not layout.plots.has(i):rating-=28.
				if layout.frontage(self,i):rating+=3.
				if layout.streets.has(i):rating+=3.5
				rating+=minf(5.,urban.walking.get(i,0)*.3)
				if infill:rating+=3.5 if tier>=2 else -3.
				rating+=float(absi(hash(Vector2i(seed_value,i)))%240)*.013
		if kind==4:
			rating-=dist*.28+abs(elevation[i]-elevation[hub])*1.2
			if tier>=3:rating+=minf(2.,dist*.04)
			if tier>=1:
				for edge in _neighbors(i):
					if objects[edge] in [4,8]:rating+=2.25
		if kind==3:
			if layout.plots.has(i) and tier>=2:continue
			for edge in _neighbors(i):
				if objects[edge]==3:rating+=2.0
		if rating>best:
			if kind==4 or kind==8:
				var proposed:Vector3=urban.address(self,hub,i)
				if proposed==Vector3.INF:continue
				address=proposed
			best=rating
			chosen=i
		options+=1
		if options>=(10 if kind in [4,8] and tier>=2 else 5):break
	if chosen<0 or not _path(p,"pioneer" if kind==7 else "house",chosen): return false
	p.build=kind
	if address!=Vector3.INF:p.address=address
	if kind==4 and objects[chosen]==4:p.addition=true
	p.project=hub
	v.projects[hub]=p.id
	v.pending_units[kind]=v.pending_units.get(kind,0)+1
	v.build=v.projects.size()
	return true

func _committed_wood(v:Dictionary) -> int:
	var price:=0
	for kind in v.pending_units: price+=v.pending_units[kind]*BUILD_COST[kind]
	return price

func _local_field(k:int,at:int,v:Dictionary) -> int:
	var target:=-1
	var best:=145
	var bins:=[]
	if v.plots.size()<24: bins.append(v.plots)
	else:
		for sector in _around(at):
			if _plot_bins.has(sector): bins.append(_plot_bins[sector])
	for plots in bins:
		for i in plots:
			if owners[i]!=k or _fields[i]<100 or _reserved.has(i) or navy.ports.has(i): continue
			var dist:=_distance_sq(at,i)
			if dist<best or (dist==best and i<target):
				target=i
				best=dist
	return target

func _choose_job(p: Dictionary, planned_home:int=-1, planned_field:int=-2) -> void:
	if p.clan<0:
		_forage(p)
		return
	var v: Dictionary = villages[p.clan]
	var at := _cell(p)
	if p.cargo != 0:
		if _path(p, "return",planned_home if v.towns else -1): return
		# A destroyed mill leaves workers to drop supplies in a temporary camp.
		_deposit(p)
	if _build_work(p,v,planned_home): return
	if v.food < 26 + 2 * v.pop:
		# An earlier resident can take the proposed crop during commit.
		var field := planned_field
		if field==-2 or (field>=0 and (_reserved.has(field) or _fields.get(field,0)<100)):
			field=_local_field(p.clan,at,v)
		if field >= 0 and _path(p,"farm",field): return
		if v.food < 5 and v.get("forage",0)<=elapsed:
			if _gather_tree(p,at,"food"): return
			v.forage=elapsed+1.5
	if v.wood < 16 + v.towns * 4 and _rng.randf() < 0.58 and v.logging<=elapsed:
		if _gather_tree(p,at,"tree"): return
		v.logging = elapsed + 2.5
	if civil.dispatch(self,p,v): return
	if people.size()<1200:
		_wander(p,_rng.randi_range(3,8),_nearest(p.clan,at))
		return
	# Idle workers spend part of the day at home. Short, straight strolls
	# avoid running a scored search for thousands of off-duty residents.
	var home := planned_home if planned_home>=0 else _nearest(p.clan,at)
	if _distance_sq(home,at)>40 and _path(p,"walk",home): return
	var target := _offset(at,_rng.randi_range(-3,3),_rng.randi_range(-3,3))
	# Casual strolls can wait for another direction. Never flood-fill a
	# whole neighbourhood for a blocked three-cell leisure destination.
	if target<0 or not _dry(target) or not _path(p,"walk",target,true): p.wait=15

func _deposit(p: Dictionary) -> void:
	var v: Dictionary = villages[p.clan]
	if p.cargo == 1:
		var grain:=(6 if "农耕" in v.techs else 5)*int(p.get("bundles",1))
		p.erase("bundles")
		v.food+=grain
		v.deliveries+=grain
	if p.cargo == 2: v.wood += 4 if "木工" in v.techs else 3
	p.cargo = 0

func _finish(p: Dictionary) -> void:
	var i: int = p.target
	if p.clan<0:
		if p.job in ["food","gather","water"] and _arable(i):
			p.provisions = mini(5,p.provisions+1)
			p.satiety = mini(65,p.satiety+(9 if objects[i]==1 or _pasture(i) else 2))
		_cancel(p)
		return
	var v: Dictionary = villages[p.clan]
	match p.job:
		"house", "pioneer":
			var addition:bool=p.get("addition",false)
			var valid:bool=urban.infill_allowed(self,i,p.project,p.clan,p.id) if addition else _site(i,p.build,p.id)
			if (valid and v.wood>=BUILD_COST[p.build] and (p.build==7 or territory[i]==p.clan)
					and _population.can_complete(v,p.clan,p.build)):
				v.wood -= BUILD_COST[p.build]
				if addition:
					urban.add_home(self,i,p.address)
				else:
					_set_object(i, p.build, p.clan)
					if p.has("address"):urban.fronts[i]=PackedVector3Array([p.address])
				if p.build == 7:
					urban.settle(self,p,i)
					civil.record(self,[p.clan],"%s建成第%d座聚落" % [v.name, v.towns])
				else: _log_event(v.name + "建成" + OBJECT_NAMES[p.build])
		"farm":
			if _fields.get(i,0) >= 100 and owners[i] == p.clan:
				_fields[i] = 0
				p.cargo = 1
				p.bundles=1+urban.extra_yield(i)
		"food":
			if objects[i] == 1: p.cargo = 1
		"tree":
			if objects[i] == 1:
				_set_object(i,0)
				# Harvested woods can resprout if the land stays available.
				var due:=floori(elapsed)+_rng.randi_range(65,124)
				if not _regrowth.has(due): _regrowth[due]=[]
				_regrowth[due].append(i)
				p.cargo = 2
		"return":
			if objects[i] == 7: _deposit(p)
		"trade","mission": civil.arrive(self,p)
		"board":
			p.wait = 10
			return
		"soldier":
			if i in villages[p.clan].hubs or v.wars.is_empty():
				_cancel(p)
			else: p.wait = 18
			return
	_cancel(p)

func _worker_tick(p: Dictionary,ticks:int=1) -> void:
	var i := _cell(p)
	if not _dry(i):
		p.wet += ticks
		if p.job != "flee":
			_cancel(p)
			if not _path(p, "flee"): return
	else: p.wet = 0
	if p.wait > 0:
		p.wait -= ticks
		if p.wait>0: return
	if not p.active:
		_choose_job(p)
		return
	if not p.route.is_empty():
		if p.job != "flee" and not _edge(i, p.route.back()):
			_cancel(p)
			return
		_advance(p, ticks * (0.12 if is_river(i) else (0.16 if p.cargo else 0.20)))
		if p.route.is_empty():
			p.wait = BUILD_TICKS if p.build else _rng.randi_range(4,15)
			if p.job=="walk" and people.size()>=1200: p.wait=_rng.randi_range(21,48)
	else:
		_finish(p)

func _settlement_tick() -> void:
	var season := floori(elapsed / 15) % 4
	var year_tick:=floori(elapsed)
	if _ticks%10==0 and _regrowth.has(year_tick):
		for i in _regrowth[year_tick]:
			if objects[i]==0 and _arable(i) and not _reserved.has(i) and not navy.ports.has(i):
				_set_object(i,1)
		_regrowth.erase(year_tick)
	# Seeds travel into nearby clear ground. Glades close to buildings stay open.
	for n in (5 if season != 3 else 1):
		var i := _rng.randi_range(10 * SIZE, CELLS - 10 * SIZE - 1)
		if objects[i] != 0 or elevation[i] < 2 or elevation[i] > 5 or _reserved.has(i) or navy.ports.has(i): continue
		var woods := 0
		var open := true
		for j in _neighbors(i):
			if objects[j] == 1: woods += 1
			if objects[j] > 2: open = false
		if open and woods < 3 and _rng.randf() < _forest_density(i) * (0.42 if woods else 0.021):
			_set_object(i,1)
			break
	for k in range(_ticks%10,villages.size(),10):
		var v: Dictionary = villages[k]
		if v.pop == 0: continue
		if (_ticks/10)%6==(k/10)%6: urban.grow(self,k,v)
		var production:=0
		var water:=3 if "灌溉" in v.techs else 0
		for i in v.plots:
			if territory[i]!=k: continue
			# Only arable plots have a harvest schedule. Terrain edits, changing
			# waterways and replacing a field all invalidate it at the source.
			var rate:int
			if _harvest_rates.has(i):
				rate=_harvest_rates[i][season]+water
			else:
				if not _arable(i):continue
				rate=_crop_rate(i,season)+water
			production+=rate*(1+urban.extra_yield(i)) if v.extra_fields>0 else rate
			var grown:int=_fields[i]
			if grown<100: _fields[i]=mini(100,grown+rate)
		v.farm_rate=production
		var limit:=_population.consume(self,k,v)
		_population.births(self,k,v,limit)

func _wildlife(kind: int, i: int) -> void:
	_uid += 1
	animals.append({"id":_uid, "kind":kind, "x":float(i % SIZE), "z":floorf(float(i)/SIZE),
		"route":[], "active":false,"job":"walk", "target":i, "hunger":0, "age":0, "wait":_rng.randi_range(0, 24)})

func _animal_tick() -> void:
	for a in animals:
		var at := _cell(a)
		if a.wait > 0:
			a.wait -= 1
			continue
		if a.route.is_empty():
			_wander(a, _rng.randi_range(2, 5))
		if not a.route.is_empty():
			if _edge(at, a.route.back()): _advance(a, 0.13 if a.kind == 0 else 0.17)
			else: a.route.clear()
			if a.route.is_empty(): a.wait = _rng.randi_range(5, 27)
	if _ticks % 10 != 0: return
	var deer := []
	var wolves := []
	for a in animals:
		a.hunger += 1
		a.age += 1
		if a.kind == 0: deer.append(a)
		else: wolves.append(a)
	# In spring, travelling packs may return to woodland near a herd.
	if _ticks % 600 == 0 and wolves.size() < 6 and deer.size() >= 8:
		var herd: Dictionary = deer[_rng.randi_range(0,deer.size()-1)]
		var near := _cell(herd)
		for edge in _neighbors(near):
			if _pasture(edge):
				_wildlife(1,edge)
				break
	for a in deer:
		var at := _cell(a)
		if _pasture(at):
			a.hunger = 0
			if a.age >= 16 and deer.size() < 100 and _rng.randf() < 0.022:
				_wildlife(0, at)
				a.age = 0
		if a.hunger > 40 or not _dry(at): animals.erase(a)
	for wolf in wolves:
		var at := _cell(wolf)
		if not _dry(at) or wolf.hunger > 110:
			animals.erase(wolf)
			continue
		if wolf.hunger < 14: continue
		var closest := 90
		var prey: Dictionary = {}
		for a in deer:
			var ds := _distance_sq(at, _cell(a))
			if ds < closest:
				closest = ds
				prey = a
		if closest < 2 and not prey.is_empty() and animals.has(prey):
			animals.erase(prey)
			deer.erase(prey)
			wolf.hunger = 0
			if wolves.size() < 14 and _rng.randf() < 0.26: _wildlife(1, at)
		elif not prey.is_empty(): _path(wolf, "walk", _cell(prey))

func _add_settler(i: int) -> String:
	if not _dry(i) or is_river(i): return "请在河道之外的陆地上放置先民"
	if people.size() >= population_limit + 200: return "星球人口已满"
	_spawn(-1,i)
	return "一位先民来到这片土地"

func apply(tool: String, cell: int, radius: int) -> String:
	if cell < 0 or cell >= CELLS: return ""
	if tool == "inspect": return describe(cell)
	if tool == "people": return _add_settler(cell)
	var r := clampi(radius,0,3)
	var hits := 0
	var dead := 0
	for dz in range(-r,r+1):
		for dx in range(-r,r+1):
			if dx*dx+dz*dz > r*r: continue
			var i := cell - cell % SIZE + posmod(cell % SIZE + dx, SIZE) + dz * SIZE
			if i < 0 or i >= CELLS: continue
			match tool:
				"raise", "lower":
					var new_h := clampi(elevation[i] + (1 if tool == "raise" else -1), -3, 7)
					if new_h == elevation[i]: continue
					elevation[i] = new_h
					dirty_cells.append(i)
					if territory[i]>=0:
						_pending[territory[i]]=true
						_population.transfer(self,i,territory[i],territory[i])
					for sector in _around(i):
						for hub in _hub_bins.get(sector,{}):
							if _distance_sq(i,hub)<=196:
								urban.sites[hub].next=0
								_reach.erase(hub)
								_pending[owners[hub]]=true
					_borders_dirty=true
					if not _dry(i) or (objects[i]>=3 and not _arable(i)): _set_object(i, 0)
					hits += 1
				"trees":
					if objects[i] == 0 and _arable(i) and not navy.ports.has(i):
						_set_object(i,1)
						hits += 1
				"rain":
					if objects[i] == 3:
						_fields[i] = 100
						hits += 1
					elif objects[i] == 0 and not navy.ports.has(i) and _rng.randf() < _forest_density(i):
						_set_object(i, 1)
						hits += 1
				"bolt":
					if navy.ports.has(i):
						navy.strike(self,i)
						hits += 1
					if objects[i] > 0:
						_set_object(i, 0)
						hits += 1
	if tool == "bolt":
		for n in range(people.size()-1,-1,-1):
			if _distance_sq(cell,_cell(people[n])) <= r*r:
				dead += 1
				_remove_person(n)
		for n in range(animals.size()-1,-1,-1):
			if _distance_sq(cell,_cell(animals[n])) <= r*r: animals.remove_at(n)
		if _borders_dirty: _rebuild_claims()
		if dead or hits: _log_event("落雷摧毁%d处，%d人遇难" % [hits,dead])
		return "雷击 · %d 处受损 / %d 人遇难" % [hits,dead]
	if tool in ["raise","lower"]:
		if hits:
			terrain_rev += 1
			object_rev += 1
			_harvest_rates.clear()
			_rebuild_claims()
		return ""
	if tool == "trees": return "新栽 %d 棵树" % hits if hits else "请在低海拔空地上种树"
	if tool == "rain": return "甘霖 · %d 处生长" % hits
	return ""

func describe(cell: int) -> String:
	if cell < 0 or cell >= CELLS: return ""
	var title: String = ["深海","深海","浅海","浅海","沙滩","草甸","草甸","草甸","高地","山岩","山峰"][elevation[cell]+3]
	if not geo.is_empty(): title = ("河流" if is_river(cell) else BIOME_NAMES[_biome(cell)])
	if objects[cell] > 0: title = OBJECT_NAMES[objects[cell]]
	if navy.ports.has(cell): title = "港口"
	if owners[cell] >= 0:
		var v: Dictionary = villages[owners[cell]]
		if objects[cell]==8:title=urban.UNITS[urban.unit(self,cell)]
		if objects[cell]==7 and urban.sites.has(cell):title=urban.title(cell)+" · "+urban.center(cell,v)
		if objects[cell]==4:
			var special:=urban.monument(cell)
			title=urban.MONUMENTS[special] if special>=0 else ["民居","联排住宅","多层街屋","高层街屋","都会街坊"][urban.residence(cell)]
		title = v.name + " · " + title
	if objects[cell] == 3: title += " %d%%" % _fields[cell]
	var resident_pool: Dictionary = members[territory[cell]] if territory[cell]>=0 else _roam.get(_bin(cell),{})
	for p in resident_pool.values():
		if _cell(p) == cell: return "%s · %s · %s" % [title,villages[p.clan].name if p.clan>=0 else "先民",JOB_NAMES[p.job]]
	for a in animals:
		if _cell(a) == cell: return title + (" · 鹿" if a.kind == 0 else " · 狼")
	if not geo.is_empty():
		return "%s · %d℃ · 湿度 %d%% · 高 %d" % [title, roundi(geo.temperature[cell]), roundi(geo.moisture[cell]*100), elevation[cell]]
	return "%s · 海拔 %d" % [title,elevation[cell]]

func dump(clone:bool=true) -> Dictionary:
	var census := []
	for group in members: census.append(group.keys())
	var state := {"version":7, "fronts":urban.fronts, "footfall":urban.walking, "settlements":urban.sites, "regrowth":_regrowth, "navy":navy.dump(), "census":census, "geo":geo, "settings":settings, "seed":seed_value, "random":_rng.state, "ticks":_ticks, "carry":_carry,
		"uid":_uid, "elevation":elevation, "objects":objects, "owners":owners, "people":people,
		"animals":animals, "villages":villages, "events":events, "fields":_fields, "reserved":_reserved}
	# The streaming writer holds the simulation paused for the view's lifetime.
	return state.duplicate(true) if clone else state

func restore(data: Dictionary, clone:bool=true) -> void:
	# A freshly deserialized save can hand over its containers without
	# doubling all of the citizen, nation and vessel records in memory.
	var state := data.duplicate(true) if clone else data
	seed_value = state.seed
	geo = state.get("geo", {})
	_size_world(state.get("settings", {}))
	_regrowth=state.get("regrowth",{})
	_rng.seed = seed_value
	_rng.state = state.random
	_ticks = state.ticks
	elapsed = _ticks * 0.1
	_carry = state.carry
	_uid = state.uid
	elevation = state.elevation
	objects = state.objects
	for i in objects.size():
		if objects[i]==1: _register_tree(i)
	owners = state.owners
	people = state.people
	villages = state.villages
	animals = state.animals
	events = state.events
	_fields = state.fields
	_reserved = state.reserved
	dirty_cells = PackedInt32Array([-1])
	terrain_rev += 1
	object_rev += 1
	for v in villages:
		members.append({})
		_population.prepare(v)
	for p in people:
		if not p.has("last_tick"): p.last_tick = _ticks
		_register(p)
	# Preserve the order of recruiting volunteers and electing leaders
	# when migration has changed the original insertion order.
	if state.has("census"):
		for k in members.size():
			var ordered := {}
			for id in state.census[k]:
				if members[k].has(id): ordered[id]=members[k][id]
			if ordered.size()==members[k].size(): members[k]=ordered
	if state.get("version",1)<2:
		for k in villages.size():
			var v: Dictionary = villages[k]
			civil.setup(self,k)
			for p in people:
				if p.clan==k:
					p.faith = v.faith
					p.merge({"satiety":45,"provisions":0,"familiar":0,"peer":-1})
			v.converts = v.pop
			if v.pop == 0: v.fallen = 1+floori(elapsed/60)
			else: civil.elect(self,k,people.filter(func(person): return person.clan==k),true)
		for i in owners.size():
			if owners[i] < 0: continue
			var v: Dictionary = villages[owners[i]]
			v.assets[i] = objects[i]
			if objects[i]==3: v.plots[i] = true
	for k in villages.size():
		var v: Dictionary = villages[k]
		for field in v.plots:
			var sector:=_bin(field)
			if not _plot_bins.has(sector): _plot_bins[sector]={}
			_plot_bins[sector][field]=true
		if v.research=="" and v.techs.size()<civil.TREE.size(): civil._select_research(self,v)
		for hub in v.hubs:
			var b := _bin(hub)
			if not _hub_bins.has(b): _hub_bins[b]={}
			_hub_bins[b][hub] = true
	navy.restore(self,state.get("navy",{}))
	if not state.has("navy"): navy.prepare(self)
	urban.fronts=state.get("fronts",{})
	urban.walking=state.get("footfall",{})
	urban.load_sites(self,state.get("settlements",{}),not state.has("settlements"))
	if not state.has("fronts"):urban.import_housing(self)
	_rebuild_claims()
