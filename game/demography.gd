extends RefCounted
## A country can own less land than the sum of its towns' catchments.
## Count only the winner of each disputed cell. We store the old weight
## because a terrain edit can change soil without moving the border.
var spacing:=10
var areas := {}
var soil := {}
var weighted := {}

const BIOME_YIELD := [0,70,85,83,72,30,64,54,32,0,0,60]
const GRACE_SECONDS := 30
# Opportunities accrue once per simulated second. Preserve the previous
# four-birth burst limit and the requirements for each individual child.
const BIRTH_INTERVAL := 11

func points(s,i:int) -> int:
	if s.objects[i]==2 or not s._arable(i): return 0
	return BIOME_YIELD[s._biome(i)]

func transfer(s, i:int, old:int, current:int) -> void:
	if old>=0:
		areas[old] -= 1
		soil[old] -= weighted.get(i,0)
	if current<0:
		weighted.erase(i)
		return
	var productive := points(s,i)
	weighted[i]=productive
	areas[current]=areas.get(current,0)+1
	soil[current]=soil.get(current,0)+productive

func prepare(v:Dictionary) -> void:
	# merge leaves counters from newer saves intact.
	v.merge({"shops":0,"infill":0,"legacy":0,"extra_beds":0,"extra_stock":0,"extra_fields":0,"deliveries":0,"harvest":0.0,"farm_rate":0,"projects":{},"next_bids":{},
		"growth":0,"next_parent":0,"forester":0,"pending_units":{},"storage":48,
		"stress":0,"losses":0,"pressure_debt":0.0})

func housing(v:Dictionary) -> int:
	return v.get("extra_beds",0)+v.towns*6+(v.houses+v.get("infill",0))*(5 if "木工" in v.techs else 4)

func _building_slots(k:int,land:int) -> int:
	# Reserve open ground for paths, firewood, grazing and fallow land.
	return mini(floori(areas.get(k,0)*0.55),floori(land*0.75))

func _town_slots(v:Dictionary,land:int) -> int:
	# A frontier needs a surplus of households and productive hinterland.
	if v.pop<=0:return 0
	if spacing>=20:
		if land<65 and v.pop>=28:return 2
		return 1+mini(v.pop/90,land/75)
	return maxi(1,mini(floori(v.pop/6.0),1+floori(land/6.0)))

func supply_for(v:Dictionary)->int:
	# A resident eats one unit every 18 s. Estimate a 36 s safety horizon:
	# half from stores, half from actual deliveries and crop growth. The
	# latter is discounted for harvesting, fallow periods and transport.
	var yield_rate:float=v.get("harvest",0.0)
	var farms:float=v.get("farm_rate",0) * (0.06 if "农耕" in v.techs else 0.05)
	if v.farms==0: farms=0.0
	var supply:=floori(v.food*0.5+yield_rate*5.0+farms*3.8)
	if v.hunger>0: supply = mini(supply,floori(v.food*0.5))
	return supply

# Internal ticks need only a number, not the complete interface report.
func support(k:int,v:Dictionary)->int:
	return mini(housing(v)+v.get("legacy",0),mini(floori(soil.get(k,0)*0.01),supply_for(v)))

func capacity(s,k:int) -> Dictionary:
	if k<0 or k>=s.villages.size():
		return {"housing":0,"land":0,"food":0,"limit":0,"area":0,"reason":"无定居点",
			"build_limit":0,"town_limit":0,"overload":0,"stress":0,"losses":0}
	var v:Dictionary=s.villages[k]
	var beds := housing(v)+int(v.get("legacy",0))
	var land := floori(soil.get(k,0)*0.01)
	var supply:=supply_for(v)
	var limit:=mini(beds,mini(land,supply))
	var why:="住房" if limit==beds else ("土地" if limit==land else "粮食")
	if v.hunger>0: why="饥荒"
	elif v.towns==0: why="无定居点"
	elif v.pop<limit and s.people.size()>=s.population_limit: why="世界人口"
	return {"housing":beds,"land":land,"food":supply,"limit":limit,"area":areas.get(k,0),"reason":why,
		"build_limit":_building_slots(k,land),"town_limit":_town_slots(v,land),
		"overload":maxi(0,v.pop-limit),"stress":v.stress,"losses":v.losses}

func person_index(people:Array,person:Dictionary)->int:
	# New citizens append with increasing IDs. Avoid comparing entire
	# dictionaries for every person on the planet after a casualty.
	var id:int=person.id
	var lo:=0
	var hi:=people.size()
	while lo<hi:
		var mid:=(lo+hi)>>1
		if people[mid].id<id:lo=mid+1
		else:hi=mid
	if lo<people.size() and people[lo].id==id:return lo
	return people.find(person) # Older saves with a reordered census.

func _attrition(s,k:int,v:Dictionary,count:int) -> void:
	# Only real people leave the census. Prefer civilians on land and let
	# the regular removal path release projects, reservations and leaders.
	var selected:=[]
	var fallback:=[]
	for id in s.members[k]:
		var p:Dictionary=s.members[k][id]
		if id==v.leader_id or p.build>0 or p.get("aboard",0)>0:
			fallback.append(id)
		else:
			selected.append(id)
			if selected.size()>=count: break
	while selected.size()<count and not fallback.is_empty(): selected.append(fallback.pop_back())
	for id in selected:
		var lo:=person_index(s.people,s.members[k][id])
		if lo<0: continue
		v.losses+=1
		s._remove_person(lo)

func _pressure(s,k:int,v:Dictionary,starving:bool,overload:int) -> void:
	if overload<=0:
		v.stress=0
		v.pressure_debt=0.0
		return
	v.stress+=1
	# Losing an outpost or a season's harvest is reversible. Only after
	# two full seasons does chronic crowding start costing lives. Existing
	# acute starvation may act sooner, but never charges a second death.
	var count:=0
	if v.stress>GRACE_SECONDS:
		v.pressure_debt+=clampf(overload/40.0,0.16,12.0)
		if v.stress==GRACE_SECONDS+1: v.pressure_debt=maxf(1.0,v.pressure_debt)
		count=mini(overload,floori(v.pressure_debt))
		v.pressure_debt-=count
	if starving: count=maxi(count,1)
	if count==0: return
	if starving: s._log_event(v.name+"有人死于饥饿")
	elif v.stress==GRACE_SECONDS+1:
		s.civil.record(s,[k],"%s持续超载，%s不足导致人口回落" % [v.name,capacity(s,k).reason])
	_attrition(s,k,v,count)
	if count>=overload:
		v.stress=0
		v.pressure_debt=0.0

func consume(s,k:int,v:Dictionary) -> int:
	v.harvest = lerpf(float(v.harvest),float(v.deliveries),0.045)
	v.deliveries=0
	v.ration+=v.pop
	var needed:=floori(v.ration/18.0)
	v.ration-=needed*18
	if needed>v.food:
		v.hunger+=1
		if v.hunger==3: s._log_event(v.name+"缺粮，等待收成")
	elif v.food>0: v.hunger=0
	v.storage=48+v.towns*16+v.barns*60+v.get("extra_stock",0)
	v.food=clampi(v.food-needed,0,v.storage)
	var limit:=support(k,v)
	_pressure(s,k,v,v.hunger>=13,v.pop-limit)
	if v.hunger>=13:
		v.hunger=0
		return -1 # Recompute food support after starvation resets.
	return limit

func births(s,k:int,v:Dictionary,limit:int=-1) -> void:
	# The communal camp takes newcomers, but births wait for family housing.
	if v.pop<2 or v.towns==0 or v.houses==0 or v.hunger>0 or v.food<8 or s.people.size()>=s.population_limit: return
	if limit<0:limit=support(k,v)
	if v.get("legacy",0):limit=mini(limit,housing(v))
	if limit<=v.pop: return
	# Accumulate opportunities, not children. A delivery requires two
	# living adults at home, a free bed and three units of stored food.
	v.birth = mini(4*BIRTH_INTERVAL,v.birth+1+floori(v.pop/20.0))
	if v.birth<BIRTH_INTERVAL: return
	var parents:Array=s.members[k].values()
	var origin:=-1
	var first:={}
	var budget:=mini(int(v.birth)/BIRTH_INTERVAL,limit-v.pop)
	budget=mini(budget,s.population_limit-s.people.size())
	for n in mini(parents.size(),32+budget*6):
		if budget<=0 or v.food<8: break
		var p:Dictionary=parents[v.next_parent%parents.size()]
		v.next_parent=(v.next_parent+1)%parents.size()
		if p.age<150 or p.get("aboard",0)>0 or p.job=="soldier": continue
		var at:int=s._cell(p)
		var island:int=s.land_id(at)
		if island<=0: continue
		origin=s._nearest(k,at)
		if s.land_id(origin)!=island: continue
		var c:Dictionary=s.urban.sites[origin]
		if c.houses==0 or c.pop>=s.urban.beds(c,v) or c.family>s._ticks:continue
		if not first.has(origin):
			first[origin]=p.id
			continue
		# Fewer families settle in the shadow of a larger market.
		if c.pressure>0:c.family=s._ticks+roundi(c.pressure*78./maxf(15.,c.pop))
		c.pop+=1
		v.food-=3
		v.birth-=BIRTH_INTERVAL
		v.growth+=1
		s._spawn(k,origin,0)
		s.people.back().parents=[first[origin],p.id]
		if v.pop % (50 if v.pop>=100 else 10)==0:
			s.civil.record(s,[k],"%s人口达到%d" % [v.name,v.pop])
		first.erase(origin)
		budget-=1

func can_expand(v:Dictionary,k:int) -> bool:
	if v.pop<=0: return false
	if v.towns==0: return true # Rebuild the last lost centre.
	var land:=floori(soil.get(k,0)*0.01)
	return v.towns<_town_slots(v,land) and v.food>=4 and v.hunger==0

func can_complete(v:Dictionary,k:int,kind:int) -> bool:
	# A pioneer opens new ground. All other work draws on the current
	# district's budget; recheck it on arrival after border/terrain edits.
	if kind==7: return can_expand(v,k)
	var land:=floori(soil.get(k,0)*0.01)
	if v.towns==0 or v.assets.size()+v.get("infill",0)>=_building_slots(k,land): return false
	if kind==4: return housing(v)<land
	if kind in [5,6,8]: return v.stress==0 and v.pop<=land
	return kind==3

func request(s,v:Dictionary,k:int,at:int,home:int=-1) -> int:
	var waiting:Dictionary=v.pending_units
	if v.towns==0:return 7 if waiting.get(7,0)==0 and v.pop>0 else 0
	if home<0:home=s._nearest(k,at)
	if not s.urban.sites.has(home):return 0
	var c:Dictionary=s.urban.sites[home]
	var pop:int=v.pop if v.towns==1 else c.pop
	var land:=floori(soil.get(k,0)*0.01)
	var demand:=mini(land,pop+maxi(3,ceili(pop*.12)))
	var room:bool=v.assets.size()+v.get("infill",0)+v.projects.size()<_building_slots(k,land)
	if room and pop>0:
		# At most one active construction project per seat.
		var fields:int=c.farms*s.urban.YIELD[c.tier]
		if c.farms<s.urban.FARMS[c.tier] and (fields==0 or fields*5<demand):return 3
		var beds:int=s.urban.beds(c,v)
		if c.houses+c.get("infill",0)<s.urban.HOUSES[c.tier] and beds<demand and housing(v)<land:return 4
		if v.food<v.pop and c.farms<s.urban.FARMS[c.tier] and fields*3<demand:return 3
		if v.stress==0 and v.pop<=land:
			if pop>=10 and c.barns==0:return 5
			if pop>=18 and c.towers==0:return 6
			if c.tier>=2 and c.shops<mini([0,0,2,6,18][c.tier],pop/32+floori(c.trade/5.)) and v.food>=12:return 8
	if waiting.get(7,0)==0 and pop>=18 and can_expand(v,k):return 7
	return 0
