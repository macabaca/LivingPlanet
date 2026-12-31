extends RefCounted
## Ports occupy a shore tile. Routes contain only neighbouring water cells.
var ports := {}
var ships := []
var stats := {"explore":0, "trade":0, "settle":0, "war":0}
var resettled := 0
var _serial := 0
var _plans := {}
var _crew := {}
# Rebuilt from manifests on load. Dispatch can check reservations in
# its own fleet without scanning every other country's ships.
var _missions := {}
var atlas := preload("res://seachart.gd").new()
var _rev := -1
var _clock := 0
var _first_survey := {}
var _resurvey := {}
var crossings := {"explore":0,"settle":0,"trade":0,"war":0}

func find_ship(id:int) -> Dictionary:
	for ship in ships:
		if ship.id == id: return ship
	return {}

func sites_for(k:int) -> Dictionary:
	if _plans.has(k):return _plans[k].sites
	# Older worlds and manually placed harbours can predate a shipyard.
	var found:={}
	for at in ports:
		if ports[at].clan==k:found[at]=true
	return found

func _remove_port(at:int):
	var k:int=ports[at].clan
	if _plans.has(k):_plans[k].sites.erase(at)
	_first_survey.erase(at)
	_resurvey.erase(at)
	ports.erase(at)

func dump() -> Dictionary:
	return {"ports":ports,"ships":ships,"stats":stats,"resettled":resettled,"serial":_serial,"plans":_plans,"survey":atlas.work,"crossings":crossings,"first":_first_survey,"repeat":_resurvey}

func restore(s,data:Dictionary):
	if data.is_empty(): return
	ports=data.ports
	ships=data.ships
	stats=data.stats
	resettled=data.get("resettled",0)
	_serial=data.serial
	_plans=data.plans
	crossings=data.crossings
	_first_survey=data.get("first",{})
	_resurvey=data.get("repeat",{})
	prepare(s)
	atlas.resume(data.survey)
	_missions.clear()
	for ship in ships:_book(ship)
	for p in s.people:
		if p.get("aboard",0)>0 or p.job=="board": _crew[p.id]=p

func _book(ship:Dictionary):
	if not _missions.has(ship.clan):_missions[ship.clan]={}
	_missions[ship.clan][ship.id]=ship

func _reserved(k:int) -> Dictionary:
	var destinations:={}
	var colonies:=[]
	for id in _missions.get(k,{}):
		var ship:Dictionary=_missions[k][id]
		if ship.returning:continue
		destinations[ship.target]=true
		if ship.kind=="settle" and not ship.get("domestic",false):colonies.append(ship.target)
	return {"destinations":destinations,"colonies":colonies}

func _free_coast(s,cell:int,colonies:Array) -> bool:
	for target in colonies:
		if s._distance_sq(cell,target)<s.urban.pitch*s.urban.pitch:return false
	return true

func _can_settle(s,k:int,pending:int) -> bool:
	if not s.can_expand(k):return false
	var v:Dictionary=s.villages[k]
	return v.towns+v.pending_units.get(7,0)+pending<s.capacity(k).town_limit

func strike(s,i:int):
	if ports.has(i):
		s.civil.record(s,[ports[i].clan],s.villages[ports[i].clan].name+"的港口遭雷击损毁")
		_remove_port(i)

var _inland:={}
var _berths:={}

func prepare(s):
	_inland.clear()
	_berths.clear()
	atlas.index_map(s.elevation,s.SIZE)
	_rev=s.terrain_rev

func _note(s,k:int,msg:String,b:=-1):
	s.civil.record(s,[k,b] if b>=0 and b!=k else [k],s.villages[k].name+msg)

func _near_sea(s,hub:int) -> bool:
	# The walk below reaches at most 16 cells, plus one for the berth.
	# A fast row scan saves hundreds of graph visits per inland town.
	if _inland.has(hub): return false
	var map:PackedInt32Array=s.elevation
	var size:int=s.SIZE
	var x:=hub%size
	var z:=hub/size
	for row in range(maxi(0,z-17),mini(s.ROWS,z+18)):
		var start:=row*size
		for col in range(x-17,x+18):
			if map[start+(col&(size-1))]<=0: return true
	_inland[hub]=true
	return false

# The amount of navigable water is independent of the current owner.
# Cache it only until terrain changes. Construction, reservations, border
# access and river mouths are still checked on every search.
func _water_space(h:PackedInt32Array,w:int,i:int) -> int:
	if _berths.has(i):return _berths[i]
	var space:=0
	var x:=i%w
	for row in range(maxi(0,i-x-2*w),mini(h.size(),i-x+3*w),w):
		for col in range(x-2,x+3):
			if h[row+(col&(w-1))]<=0:space+=1
	_berths[i]=space
	return space

func _shore(s,hub:int,k:int,local_ports:Array=[]) -> Vector2i:
	var best:=Vector2i(-1,-1)
	if not _near_sea(s,hub): return best
	var score:=-10000
	var w:int=s.SIZE
	var h:PackedInt32Array=s.elevation
	var owner:PackedInt32Array=s.territory
	var hx:=hub%w
	var hz:=hub/w
	var q:=[hub]
	var visited:={hub:true}
	var head:=0
	while head<q.size() and head<680:
		var cell:int=q[head]
		head+=1
		if owner[cell]>=0 and owner[cell]!=k:continue
		var level:=h[cell]
		var edges:PackedInt32Array=s._neighbors(cell)
		for i in edges:
			if h[i]>0:
				if visited.has(i) or absi(level-h[i])>3:continue
				var dx:=absi(hx-i%w)
				dx=mini(dx,w-dx)
				var dz:=hz-i/w
				if dx*dx+dz*dz<=256:
					visited[i]=true
					q.append(i)
			elif level<=3 and not ports.has(cell) and s.objects[cell]<2 and not s._reserved.has(cell) and not s.is_river(cell):
				var space:=_water_space(h,w,i)
				if space<10:continue
				var close:=false
				for at in local_ports:
					if s._distance_sq(at,cell)<144:
						close=true
						break
				if close:continue
				var value:int=space*4-2*level-s._distance_sq(hub,cell)
				if owner[cell]==k:value+=35
				if value>score:
					best=Vector2i(cell,i)
					score=value
		if score>35 and head>100:break
	return best

func port_limit(s,k:int) -> int:
	# A small fishing village can outfit its first dock. Additional
	# shipyards need both a working population and productive hinterland.
	var v:Dictionary=s.villages[k]
	var cap:Dictionary=s.capacity(k)
	if v.pop<5 or cap.land<7 or cap.area<10:return 0
	return mini(v.towns,1+mini((v.pop-5)/15,mini((cap.land-7)/22,(cap.area-10)/36)))

func _shipyards(s,k:int,v:Dictionary):
	if v.towns==0 or v.pop<5 or "造船" not in v.techs:return
	if not _plans.has(k):_plans[k]={"next":0,"cursor":0,"sites":sites_for(k)}
	var plan:Dictionary=_plans[k]
	if plan.next>s.elapsed:return
	plan.next=s.elapsed+14
	var used:={}
	for i in plan.sites.keys():
		if not ports.has(i) or ports[i].clan!=k:
			plan.sites.erase(i)
		else:used[ports[i].hub]=true
	# Rotate through unserved districts. A nearby dock across a strait
	# does not serve this shore, even when it is only a few tiles away.
	if v.wood<5 or v.hunger>0 or plan.sites.size()>=port_limit(s,k):return
	var served:={}
	var sectors:={}
	for i in plan.sites:
		served[atlas.land[i]]=true
		var sector:int=s._bin(i)
		if not sectors.has(sector):sectors[sector]=[]
		sectors[sector].append(i)
	var hub:=-1
	for n in v.towns:
		var candidate:int=v.hubs[(plan.cursor+n)%v.towns]
		if used.has(candidate):continue
		var close:=false
		for sector in s._around(candidate):
			if not sectors.has(sector):continue
			for i in sectors[sector]:
				if atlas.land[i]==atlas.land[candidate] and s._distance_sq(candidate,i)<256:
					close=true
					break
			if close:break
		if close:continue
		if hub<0 or not served.has(atlas.land[candidate]):hub=candidate
		if not served.has(atlas.land[candidate]):break
	if hub<0:return
	plan.cursor=v.hubs.find(hub)+1
	# A rich mainland cannot sustain a shipyard on an unproductive rock.
	# Rotate past such a district without cancelling its existing voyages.
	if _inland.has(hub) or not s.civil._supports_seat(s,hub,k,6):return
	var local_ports:=[]
	for i in plan.sites:
		if atlas.land[i]==atlas.land[hub] and s._distance_sq(i,hub)<784:local_ports.append(i)
	var choice:=_shore(s,hub,k,local_ports)
	if choice.x<0:
		plan.next=s.elapsed+17
		return
	var at:=choice.x
	v.wood-=5
	s._set_object(at,0)
	ports[at]={"water":choice.y,"clan":k,"hub":hub,"built":1+floori(s.elapsed/60.),
		"next":s.elapsed+5.,"renew":0.,"reach":0,"chart":{},"known":{},"turn":0,
		"berth":0,"hulls":0,"ready":0.,"active":0}
	plan.sites[at]=true
	_note(s,k,"建成海港，开始造船")

func _port_ok(s,at:int,p:Dictionary)->bool:
	if not s._dry(at) or s._dry(p.water) or s.objects[at]>1:return false
	if s.objects[p.hub]!=7:
		if s.villages[p.clan].towns==0:return false
		var other:int=s._nearest(p.clan,at)
		if s._distance_sq(other,at)>324 or atlas.land[other]!=atlas.land[at]:return false
		for i in sites_for(p.clan):
			if i!=at and ports.has(i) and ports[i].clan==p.clan and ports[i].hub==other:return false
		p.hub=other
	var owner:int=s.owners[p.hub]
	if owner<0 or s.villages[owner].pop==0:return false
	if owner!=p.clan:
		if _plans.has(p.clan):_plans[p.clan].sites.erase(at)
		p.clan=owner
		p.active=0
		p.next=s.elapsed+4.
		if not _plans.has(owner):_plans[owner]={"next":0,"cursor":0,"sites":sites_for(owner)}
		_plans[owner].sites[at]=true
	return true

func _range(s,v:Dictionary)->int:
	return clampi(s.SIZE/4,78,170) if "远洋" in v.techs else (48 if "航海" in v.techs else 23)

func refresh_map(s):
	if _rev==s.terrain_rev:return
	_inland.clear()
	prepare(s)
	atlas.work={}
	_first_survey.clear()
	_resurvey.clear()
	for p in ports.values():
		p.chart.clear()
		p.reach=0
		p.renew=0

const SURVEY_NODES:=1400
var _survey_task:=-1

func begin_survey(s) -> void:
	if _rev==s.terrain_rev and not atlas.work.is_empty() and not s.villages.is_empty():
		_survey_task=WorkerThreadPool.add_task(atlas.expand.bind(s.elevation,s.SIZE,SURVEY_NODES),true,"Sea chart")

func tick(s):
	var expanded:=_survey_task!=-1
	if expanded:
		WorkerThreadPool.wait_for_task_completion(_survey_task)
		_survey_task=-1
	if s.villages.is_empty() and ships.is_empty():return
	_clock=s._ticks
	if _clock%10==0 and _rev!=s.terrain_rev and (not ports.is_empty() or s.elapsed>18):
		refresh_map(s)
	if _rev==s.terrain_rev:
		# Distribute coast selection and orders amongst simulation steps.
		for k in range(_clock%80,s.villages.size(),80):
			if s.villages[k].pop>0:_shipyards(s,k,s.villages[k])
		for at in ports.keys():
			if at%10!=_clock%10:continue
			var p:Dictionary=ports[at]
			if not _port_ok(s,at,p):
				_remove_port(at)
				continue
			var v:Dictionary=s.villages[p.clan]
			var reach:=_range(s,v)
			if p.ready>0 and s.elapsed>=p.ready:
				p.hulls+=1
				p.ready=0.
				if not p.berth:
					p.berth=1
					_note(s,p.clan,"首船下水")
			if p.hulls+p.active==0 and p.ready==0 and v.wood>=3:
				v.wood-=3
				p.ready=s.elapsed+5.
			if s.elapsed>=p.next and p.hulls>0 and p.active==0 and not p.chart.is_empty():
				_orders(s,at,p,v,reach)
			if atlas.work.get("home",-1)!=at and (p.reach<reach or p.renew<=s.elapsed):
				if p.reach==0:_first_survey[at]=true
				else:_resurvey[at]=true
		# Give each new port a short local chart before extending existing
		# charts. Ordered queues keep busy harbours from starving remote ones.
		while atlas.work.is_empty() and (not _first_survey.is_empty() or not _resurvey.is_empty()):
			var first:=not _first_survey.is_empty()
			var pending:=_first_survey if first else _resurvey
			var at:int=pending.keys().front()
			pending.erase(at)
			if not ports.has(at):continue
			var p:Dictionary=ports[at]
			if s._dry(p.water):continue
			var reach:=_range(s,s.villages[p.clan])
			atlas.start(at,p.water,mini(32,reach) if first else reach)
		if not atlas.work.is_empty():
			if not ports.has(atlas.work.home):atlas.work={}
			else:
				if not expanded:atlas.expand(s.elevation,s.SIZE,SURVEY_NODES)
				if atlas.collect(s,ports):atlas.finish(s,ports)
	_move_fleet(s)

# A ship between two water cells owns its position and that of its crew.
# Departure, transfer, combat, failed manifests and landfall are resolved
# after the barrier in the same order as in a small fleet.
func _move_fleet(s):
	var groups:=mini(6,mini(OS.get_processor_count(),ships.size()/40)) if s.parallel_enabled else 1
	if groups<2:
		for n in range(ships.size()-1,-1,-1):
			if not _sail(s,ships[n]):
				ships.remove_at(n)
		return
	var delayed:=[]
	delayed.resize(groups)
	var task:=WorkerThreadPool.add_group_task(_crossings.bind(s,delayed),groups-1,groups-1,true,"Fleet")
	_crossings(groups-1,s,delayed)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for ids:PackedInt32Array in delayed:
		for n in ids:
			if not _sail(s,ships[n]):ships.remove_at(n)

func _crossings(part:int,s,delayed:Array):
	var size:int=s.SIZE
	var heights:PackedInt32Array=s.elevation
	var time:float=s.elapsed
	var members:Array=s.members
	var villages:Array=s.villages
	var needs_orders:=PackedInt32Array()
	var first:=ships.size()-1
	for n in range(first-part*ships.size()/delayed.size(),first-(part+1)*ships.size()/delayed.size(),-1):
		var ship:Dictionary=ships[n]
		var k:int=ship.clan
		var ids:Array=ship.passengers
		if ship.boarding or (ids.is_empty() and not ship.returning) or not ports.has(ship.home) or ports[ship.home].clan!=k or heights[ship.home]<=0 or villages[k].pop<=0:
			needs_orders.append(n)
			continue
		var passengers_ok:=true
		for id in ids:
			if not _crew.has(id) or _crew[id].clan!=k or not members[k].has(id) or _crew[id].get("aboard",0)!=ship.id:
				passengers_ok=false
				break
		if not passengers_ok:
			needs_orders.append(n)
			continue
		if ship.hold>time:continue
		var path:PackedInt32Array=ship.path
		var leg:int=ship.leg
		var next:=leg+(-1 if ship.returning else 1)
		if next<0 or next>=path.size() or heights[path[leg]]>0 or heights[path[next]]>0:
			needs_orders.append(n)
			continue
		_move_leg(ship,size,path[leg],path[next],next)
	delayed[part]=needs_orders

# A second wave may move to an existing overseas district. Compare the
# resident populations per settlement, excluding passengers already at sea.
func _move_target(s,k:int,at:int,p:Dictionary,reach:int,taken:Dictionary={})->int:
	var source:=atlas.land[at]
	var possible:=[]
	for cell in p.chart:
		if taken.has(cell):continue
		if atlas.land[cell]==source or not ports.has(cell) or ports[cell].clan!=k:continue
		var path:PackedInt32Array=p.chart[cell]
		if path.size()<2 or path.size()>reach+1 or path[0]!=p.water or path[-1]!=ports[cell].water:continue
		if ports[cell].get("arrival",0.)>s.elapsed:continue
		possible.append(cell)
	if possible.is_empty():return -1
	var population:={}
	var towns:={}
	for hub in s.villages[k].hubs:
		var plate:=atlas.land[hub]
		towns[plate]=towns.get(plate,0)+1
	for id in s.members[k]:
		var person:Dictionary=s.members[k][id]
		if person.get("aboard",0)>0 or person.job=="board":continue
		var plate:=atlas.land[s._cell(person)]
		population[plate]=population.get(plate,0)+1
	var home:float=float(population.get(source,0))/towns.get(source,1)
	if home<14.:return -1
	var lowest:=minf(11.,home*.52)
	var goal:=-1
	for cell in possible:
		var plate:=atlas.land[cell]
		var size:float=float(population.get(plate,0))/towns.get(plate,1)
		if size<lowest:
			lowest=size
			goal=cell
	return goal

func _orders(s,at:int,p:Dictionary,v:Dictionary,reach:int):
	p.next=s.elapsed+6.
	if v.pop<4 or v.food<3:return
	var best:=-INF
	var dest:=-1
	var mode:=""
	var enemy:=-1
	var booked:=_reserved(p.clan)
	var provisioned:bool="航海" in v.techs and v.food>=maxi(10,v.pop/6) and v.hunger==0
	var can_expand:bool=provisioned and v.wood>=4 and _can_settle(s,p.clan,booked.colonies.size())
	var homelands:={}
	if can_expand:
		for hub in v.hubs:homelands[atlas.land[hub]]=true
	if provisioned and v.towns>1 and v.wars.is_empty() and p.get("next_move",0.)<=s.elapsed:
		var arrival:=_move_target(s,p.clan,at,p,reach,booked.destinations)
		p.next_move=s.elapsed+24.
		if arrival>=0:
			best=110.
			dest=arrival
			enemy=p.clan
			mode="settle"
	for cell in p.chart:
		if booked.destinations.has(cell):continue
		var path:PackedInt32Array=p.chart[cell]
		if path.size()>reach+1 or not s._dry(cell) or path.size()<2 or path[0]!=p.water:continue
		var foreign:bool=ports.has(cell)
		var b:int=ports[cell].clan if foreign else -1
		if b==p.clan or (foreign and (ports[cell].water!=path[-1] or s.villages[b].pop<1)):continue
		var overseas:bool=atlas.land[at]!=atlas.land[cell]
		var cost:float=path.size()*.13
		var score:float=(19 if overseas else 0)-cost+s._rng.randf()*18.
		var action:="explore"
		var known:bool=p.known.has(cell) and p.known[cell]==b
		if foreign:
			var other:Dictionary=s.villages[b]
			if b in v.wars and v.war_target==ports[cell].hub and v.pop>=9 and "航海" in v.techs:
				action="war"
				score+=140
			elif not known:
				score+=45
			elif "航海" in v.techs:
				var hostile:=.09
				if v.leader_trait=="好战":hostile+=.32
				if v.government=="世袭王国":hostile+=.12
				if v.faith!=other.faith:hostile+=.09
				if v.leader_trait=="仁善" or v.government=="商人共和":hostile*=.25
				if v.pop>=12 and v.wars.is_empty() and other.wars.is_empty() and b not in v.allies and s.elapsed>=maxf(v.peace_until,other.peace_until) and s._rng.randf()<hostile:
					action="war"
					score+=65
				elif b not in v.wars and "商路" in v.techs and (v.food>=8 or v.wood>=5):
					action="trade"
					score+=56 if p.turn%3!=1 else 28
				else:continue
			else:continue
		elif s.territory[cell]>=0 or s.objects[cell]>1 or not s._arable(cell) or not _free_coast(s,cell,booked.colonies):
			continue
		elif not known:
			score+=26 if p.turn%4==0 else 8
			if can_expand and not homelands.has(atlas.land[cell]) and s._site(cell,7):score+=40
			if not overseas and s._distance_sq(at,cell)<150:continue
		elif can_expand and overseas and s._site(cell,7):
			score+=70 if p.turn%3==1 else 35
			if not homelands.has(atlas.land[cell]):score+=42
			action="settle"
		else:continue
		if score>best:
			dest=cell
			mode=action
			enemy=b
			best=score
	if dest>=0:_launch(s,at,p,v,dest,mode,enemy)

func _launch(s,at:int,p:Dictionary,v:Dictionary,dest:int,kind:String,b:int):
	if p.active>0 or p.hulls<1 or not p.chart.has(dest) or p.chart[dest].size()<2:return
	var booked:=_reserved(p.clan)
	if booked.destinations.has(dest):return
	var crew:=[]
	var count:=1
	if kind=="settle":count=5
	if kind=="war":count=clampi(int(v.pop/4),3,7)
	var domestic:bool=kind=="settle" and b==p.clan
	if kind=="settle" and not domestic:
		if not _can_settle(s,p.clan,booked.colonies.size()) or not _free_coast(s,dest,booked.colonies):return
		if s.territory[dest]>=0 or not s._site(dest,7):return
	var cohort:Dictionary=s.members[p.clan]
	# A new expedition must leave people to maintain its home district.
	if kind=="settle" and v.towns>1:
		var locals:=0
		for id in cohort:
			var person:Dictionary=cohort[id]
			if person.get("aboard",0)>0 or person.job=="board":continue
			var pos:int=s._cell(person)
			if atlas.land[pos]==atlas.land[at] and s._distance_sq(at,pos)<=380:locals+=1
			if locals>=count+4:break
		if locals<count+4:return
	var tries:=0
	for id in cohort:
		var actor:Dictionary=cohort[id]
		if actor.get("aboard",0)>0 or actor.job in ["board","soldier"] or actor.wet or actor.cargo or actor.build or actor.id==v.leader_id:continue
		if s._distance_sq(at,s._cell(actor))>380:continue
		s._cancel(actor)
		tries+=1
		if s._path(actor,"board",at):
			crew.append(id)
			_crew[id]=actor
		if crew.size()>=count or tries>=count+4:break
	if crew.size()<(4 if kind=="settle" else (3 if kind=="war" else 1)):
		for id in crew:
			s._cancel(_crew[id])
			_crew.erase(id)
		return
	if domestic:ports[dest].arrival=s.elapsed+40.
	p.hulls-=1
	p.active+=1
	p.turn+=1
	_serial+=1
	var path:PackedInt32Array=p.chart[dest]
	var ship:={"id":_serial,"clan":p.clan,"home":at,"target":dest,"other":b,
		"passengers":crew,"kind":kind,"domestic":domestic,"returning":false,"amount":0,"goods":"",
		"x":float(p.water%s.SIZE),"z":floorf(float(p.water)/s.SIZE),
		"dx":0.,"dz":1.,"path":path,"leg":0,"progress":0.,
		"boarding":true,"wait":s.elapsed+16.,"overseas":atlas.land[at]!=atlas.land[dest],
		"hold":0.,"speed":3.7 if "远洋" in v.techs else 2.75}
	ships.append(ship)
	_book(ship)
	_face(s,ship,path[0],path[1])

func _check_manifest(s,ship:Dictionary)->bool:
	var ready:=true
	for j in range(ship.passengers.size()-1,-1,-1):
		var id:int=ship.passengers[j]
		var p=_crew.get(id)
		if p==null or p.clan!=ship.clan or not s.members[ship.clan].has(id) or (ship.boarding and p.job!="board"):
			if p!=null:p.aboard=0
			ship.passengers.remove_at(j)
			_crew.erase(id)
		elif ship.boarding and (s._cell(p)!=ship.home or not p.route.is_empty()): ready=false
	return ready

func _close(s,ship:Dictionary,returned:bool)->bool:
	var v:Dictionary=s.villages[ship.clan]
	if _missions.has(ship.clan):_missions[ship.clan].erase(ship.id)
	if ports.has(ship.home) and ports[ship.home].clan==ship.clan:
		var port:Dictionary=ports[ship.home]
		port.active=maxi(0,port.active-1)
		port.next=s.elapsed+6.
		if returned:
			port.hulls=1
			if v.pop>0:v.wood+=ship.get("timber",0)
			if ship.amount>0 and v.pop>0:
				if ship.goods=="粮食":v.food+=ship.amount
				elif ship.goods=="木材":v.wood+=ship.amount
	for id in ship.passengers:
		var p:Dictionary=_crew[id]
		if not ship.boarding:
			if returned:
				p.x=float(ship.home%s.SIZE)
				p.z=floorf(float(ship.home)/s.SIZE)
			else:
				p.x=ship.x
				p.z=ship.z
		p.aboard=0
		s._cancel(p)
		_crew.erase(id)
	ship.passengers.clear()
	return false

func _depart(s,ship:Dictionary,v:Dictionary)->bool:
	var k:int=ship.clan
	var b:int=ship.other
	if ship.kind=="settle":
		var timber:=0 if ship.get("domestic",false) else 4
		if ship.passengers.size()<4 or v.food<6 or v.wood<timber:return false
		if timber>0 and not _can_settle(s,k,0):return false
		v.food-=6
		v.wood-=timber
		ship.timber=timber
		ship.goods="粮食"
		ship.amount=6
	elif ship.kind=="trade":
		if s.villages[b].pop==0 or b in v.wars:return false
		if v.food>=8 and (s.villages[b].wood>=3 or v.wood<6):
			v.food-=6
			ship.goods="粮食"
			ship.amount=6
		elif v.wood>=5:
			v.wood-=3
			ship.goods="木材"
			ship.amount=3
		else:return false
	elif ship.kind=="war":
		if ship.passengers.size()<3 or b<0 or not ports.has(ship.target) or ports[ship.target].clan!=b:return false
		var foe:Dictionary=s.villages[b]
		if foe.pop<=0 or b in v.allies:return false
		if b not in v.wars:
			if not v.wars.is_empty() or not foe.wars.is_empty() or s.elapsed<maxf(v.peace_until,foe.peace_until):return false
			s.civil._relationship(s,k,b,"partners",false)
			s.civil._relationship(s,k,b,"wars",true)
			v.war_target=ports[ship.target].hub
			foe.war_target=ports[ship.home].hub
			v.war_score=0
			foe.war_score=0
			v.war_start=s.elapsed+ship.path.size()/ship.speed
			foe.war_start=v.war_start
			_note(s,k,"派舰远征"+foe.name,b)
	for id in ship.passengers:
		var p:Dictionary=_crew[id]
		s._cancel(p)
		p.aboard=ship.id
		p.job="sail"
	ship.boarding=false
	return true

func _land(s,ship:Dictionary,hub:int):
	for id in ship.passengers:
		var p:Dictionary=_crew[id]
		p.x=float(ship.target%s.SIZE)
		p.z=floorf(float(ship.target)/s.SIZE)
		p.aboard=0
		s._cancel(p)
		if hub>=0:s._path(p,"soldier",hub)
		_crew.erase(id)
	ship.passengers.clear()

func _credit(ship:Dictionary):
	stats[ship.kind]+=1
	if ship.overseas:crossings[ship.kind]+=1

func _arrive(s,ship:Dictionary,v:Dictionary):
	var cell:int=ship.target
	var k:int=ship.clan
	var b:int=ship.other
	if not s._dry(cell) or v.pop<=0:return
	if b>=0 and (not ports.has(cell) or ports[cell].clan!=b or s.villages[b].pop<=0):return
	var other:Dictionary=s.villages[b] if b>=0 else {}
	match ship.kind:
		"explore":
			if ports.has(ship.home) and ports[ship.home].clan==k:ports[ship.home].known[cell]=b
			_credit(ship)
			v.progress=mini(100,v.progress+4)
			var spot:="海外陆地" if ship.overseas else "新海岸"
			if b>=0:
				_note(s,k,"探索船抵达"+other.name+"港",b)
			else:_note(s,k,"发现%s（%d, %d）"%[spot,cell%s.SIZE,cell/s.SIZE])
		"trade":
			if b in v.wars:return
			var grain:bool=ship.goods=="粮食"
			if grain and other.wood>=3:
				other.wood-=3
				other.food+=ship.amount
				ship.goods="木材"
				ship.amount=3
			elif not grain and other.food>=6:
				other.food-=6
				other.wood+=ship.amount
				ship.goods="粮食"
				ship.amount=6
			else:return
			_credit(ship)
			s.urban.commerce(ports[ship.home].hub)
			s.urban.commerce(ports[cell].hub)
			s.civil._relationship(s,k,b,"partners",true)
			if v.faith==other.faith and b not in v.allies and s._rng.randf()<.24:
				s.civil._relationship(s,k,b,"allies",true)
				_note(s,k,"与"+other.name+"缔结海上同盟",b)
			else:_note(s,k,"与"+other.name+"完成海上贸易",b)
			if other.techs.size()>v.techs.size():v.progress=mini(100,v.progress+6)
		"settle":
			if ship.passengers.size()<4 or atlas.land[cell]==atlas.land[ship.home]:return
			var count:int=ship.passengers.size()
			if ship.get("domestic",false):
				if b!=k or ports[cell].hub not in v.hubs:return
				_land(s,ship,-1)
				ship.amount=0
				ship.goods=""
				resettled+=count
				_note(s,k,"%d 名居民迁往海外港区"%count)
				return
			if not _can_settle(s,k,0) or s.territory[cell]>=0 or not s._site(cell,7):return
			s._set_object(cell,7,k)
			_land(s,ship,-1)
			_credit(ship)
			ship.timber=0
			ship.amount=0
			ship.goods=""
			_note(s,k,"%d 名移民在海外建立聚落"%count)
		"war":
			if b not in v.wars or v.war_target not in other.hubs or ship.passengers.is_empty():return
			var count:int=ship.passengers.size()
			_land(s,ship,v.war_target)
			_credit(ship)
			_note(s,k,"%d 名士兵在%s登陆"%[count,other.name],b)

func _sail(s,ship:Dictionary)->bool:
	var k:int=ship.clan
	var v:Dictionary=s.villages[k]
	var ready:=_check_manifest(s,ship)
	var home_ok:bool=ports.has(ship.home) and ports[ship.home].clan==k and s._dry(ship.home)
	if not home_ok or v.pop==0:return _close(s,ship,false)
	if ship.boarding:
		if not ready and s.elapsed<ship.wait:return true
		if not ready or ship.passengers.is_empty() or not _depart(s,ship,v):return _close(s,ship,true)
	if not ship.returning and ship.passengers.is_empty():return _close(s,ship,false)
	if ship.hold>s.elapsed:return true
	var path:PackedInt32Array=ship.path
	var dir:=-1 if ship.returning else 1
	var next:int=ship.leg+dir
	if next<0:return _close(s,ship,true)
	if next>=path.size():
		_arrive(s,ship,v)
		ship.returning=true
		ship.hold=s.elapsed+1.75
		return true
	var a:=path[ship.leg]
	var b:=path[next]
	# Re-check each step. A new land bridge can interrupt an existing course.
	if s.elevation[a]>0 or s.elevation[b]>0:
		if ship.returning or s.elevation[a]>0:return _close(s,ship,false)
		ship.returning=true
		ship.progress=0.
		return true
	_move_leg(ship,s.SIZE,a,b,next)
	return true

func _move_leg(ship:Dictionary,size:int,a:int,b:int,next:int):
	if ship.progress==0.:
		ship.dx=float(posmod(b%size-a%size+1,size)-1)
		ship.dz=float(b/size-a/size)
	ship.progress=minf(1.,ship.progress+.1*ship.speed)
	ship.x=fposmod(a%size+ship.dx*ship.progress,size)
	ship.z=floorf(float(a)/size)+ship.dz*ship.progress
	for id in ship.passengers:
		var p:Dictionary=_crew[id]
		p.x=ship.x
		p.z=ship.z
	if ship.progress>=1.:
		ship.leg=next
		ship.progress=0.

func _face(s,ship:Dictionary,a:int,b:int):
	ship.dx=float(posmod(b%s.SIZE-a%s.SIZE+1,s.SIZE)-1)
	ship.dz=float(b/s.SIZE-a/s.SIZE)
