extends RefCounted
## A country can own less land than the sum of its towns' catchments.
## Count only the winner of each disputed cell. We store the old weight
## because a terrain edit can change soil without moving the border.
var areas := {}
var soil := {}
var weighted := {}

func transfer(s, i:int, old:int, current:int) -> void:
	if old>=0:
		areas[old] -= 1
		soil[old] -= weighted.get(i,0)
	if current<0:
		weighted.erase(i)
		return
	var points := 0
	if s._arable(i):
		var biome:int = s._biome(i)
		points = [0,70,85,83,72,30,64,54,32,0,0,60][biome]
		if s.objects[i]==2: points = 0
	weighted[i]=points
	areas[current]=areas.get(current,0)+1
	soil[current]=soil.get(current,0)+points

func prepare(v:Dictionary) -> void:
	# merge leaves counters from newer saves intact.
	v.merge({"deliveries":0,"harvest":0.0,"farm_rate":0,"projects":{},"next_bids":{},
		"growth":0,"next_parent":0,"forester":0,"pending_units":{},"storage":48})

func housing(v:Dictionary) -> int:
	return v.towns*6+v.houses*(5 if "木工" in v.techs else 4)

func capacity(s,k:int) -> Dictionary:
	if k<0 or k>=s.villages.size():
		return {"housing":0,"land":0,"food":0,"limit":0,"area":0,"reason":"无定居点"}
	var v:Dictionary=s.villages[k]
	var beds := housing(v)
	var land := floori(soil.get(k,0)*0.01)
	# A resident eats one unit every 18 s. Estimate a 36 s safety horizon:
	# half from stores, half from actual deliveries and crop growth. The
	# latter is discounted for harvesting, fallow periods and transport.
	var yield_rate:float=v.get("harvest",0.0)
	var farms:float=v.get("farm_rate",0) * (0.06 if "农耕" in v.techs else 0.05)
	if v.farms==0: farms=0.0
	var supply:=floori(v.food*0.5+yield_rate*5.0+farms*3.8)
	if v.hunger>0: supply = mini(supply,floori(v.food*0.5))
	var limit:=mini(beds,mini(land,supply))
	var why:="住房" if limit==beds else ("土地" if limit==land else "粮食")
	if v.hunger>0: why="饥荒"
	elif v.towns==0: why="无定居点"
	elif s.people.size()>=s.population_limit: why="世界人口"
	return {"housing":beds,"land":land,"food":supply,"limit":limit,"area":areas.get(k,0),"reason":why}

func consume(s,k:int,v:Dictionary) -> void:
	v.harvest = lerpf(float(v.harvest),float(v.deliveries),0.045)
	v.deliveries=0
	v.ration+=v.pop
	var needed:=floori(v.ration/18.0)
	v.ration-=needed*18
	if needed>v.food:
		v.hunger+=1
		if v.hunger==3: s._log_event(v.name+"缺粮，等待收成")
		if v.hunger>=13:
			if not s.members[k].is_empty():
				var victim:Dictionary=s.members[k].values().front()
				var n:int=s.people.find(victim)
				if n>=0: s._remove_person(n)
				s._log_event(v.name+"有人死于饥饿")
			v.hunger=0
	elif v.food>0: v.hunger=0
	v.storage=48+v.towns*16+v.barns*60
	v.food=clampi(v.food-needed,0,v.storage)

func births(s,k:int,v:Dictionary) -> void:
	# The communal camp takes newcomers, but births wait for family housing.
	if v.pop<2 or v.towns==0 or v.houses==0 or v.hunger>0 or v.food<8 or s.people.size()>=s.population_limit: return
	var cap:=capacity(s,k)
	if cap.limit<=v.pop: return
	# Accumulate opportunities, not children. A delivery requires two
	# living adults at home, a free bed and three units of stored food.
	v.birth = mini(32,v.birth+1+floori(v.pop/20.0))
	if v.birth<8: return
	var parents:Array=s.members[k].values()
	var origin:=-1
	var first:={}
	var budget:=mini(floori(v.birth/8.0),cap.limit-v.pop)
	budget=mini(budget,s.population_limit-s.people.size())
	for n in parents.size():
		if budget<=0 or v.food<8: break
		var p:Dictionary=parents[v.next_parent%parents.size()]
		v.next_parent=(v.next_parent+1)%parents.size()
		if p.age<150 or p.get("aboard",0)>0 or p.job=="soldier": continue
		var at:int=s._cell(p)
		var island:int=s.land_id(at)
		if island<=0: continue
		if not first.has(island):
			first[island]=p.id
			continue
		origin=s._nearest(k,at)
		if s.land_id(origin)!=island: continue
		v.food-=3
		v.birth-=8
		v.growth+=1
		s._spawn(k,origin,0)
		s.people.back().parents=[first[island],p.id]
		if v.pop % (50 if v.pop>=100 else 10)==0:
			s.civil.record(s,[k],"%s人口达到%d" % [v.name,v.pop])
		first.erase(island)
		budget-=1

func request(s,v:Dictionary,k:int,at:int) -> int:
	# Keep room for the next cohort. Open a frontier when existing
	# ground is crowded; nearby towns can work on different projects.
	var waiting:Dictionary=v.pending_units
	var fields:int=v.farms+waiting.get(3,0)
	var beds:int=housing(v)+waiting.get(4,0)*4
	var demand:int=v.pop+maxi(3,ceili(v.pop*0.12))
	var towns:int=v.towns+waiting.get(7,0)
	if towns==0: return 7
	if fields==0 or fields*5<demand: return 3
	if beds<demand: return 4
	if v.pop>=10 and v.barns+waiting.get(5,0)<towns: return 5
	if waiting.get(7,0)==0 and (v.pop>=18*towns or (v.pop>=8 and soil.get(k,0)<demand*119)):
		return 7
	if v.pop>=18 and v.towers+waiting.get(6,0)<towns: return 6
	if v.food<v.pop and fields*3<demand: return 3
	return 0
