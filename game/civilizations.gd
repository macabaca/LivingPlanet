extends RefCounted

## Political rules are stateless. All persistent data is part of a nation's
## record or an individual, including diplomacy, research and wars in progress.
const PREFIX := "赤青松岚临晴蓝云翠秋苍北南宁霁榆泠白丰栖霜龙长雨锦星玉新晨金明芦月西碧"
const SUFFIX := {"河谷":"川溪澜汀水江","海岸":"湾海港岬岛帆","雨林":"林森木叶藤雨","牧原":"原风野牧鹿禾","山地":"岭峰坡岩石山","雪原":"雪寒冰华松霜"}
const COLORS := ["ec704e","4194da","cf9b26","68b963","a478de","d664a0","18aaa4","ba7752"]
const RULE := ["氏族议会","世袭王国","商人共和","神权领地"]
const FAITH := ["日轮教","林灵信仰","海神信仰","星辰教","先祖信仰","圣火教"]
const TRAITS := ["好战","仁善","虔诚","远见","经商"]
const ADMINISTRATION := ["文字","商路","城防","医学","星历"]
const TREE := {"农耕":[], "木工":[], "灌溉":["农耕"], "冶铁":["木工"], "文字":["农耕"], "商路":["文字","木工"], "城防":["冶铁"], "医学":["灌溉","文字"], "星历":["文字","商路"], "造船":["木工"], "航海":["造船","文字"], "远洋":["航海","星历"]}

# A state's budget is local. Uninhabited forest across a channel cannot
# subsidise another capital on a crowded shore. Count only land reachable
# within the initial claim radius and never cache a rejected nomad site.
func can_found(s,at:int,members:int) -> bool:
	if members<4 or s.villages.size()>=s.MAX_NATIONS or at<0 or at>=s.CELLS:return false
	if not s.urban.apart(s,at):return false
	if s.territory[at]>=0 or not s._arable(at) or s.objects[at]>=2 or s.navy.ports.has(at):return false
	return _supports_seat(s,at,-1,clampi(1+members/2,4,6))

func _supports_seat(s,at:int,owner:int,residents:int) -> bool:
	# First-generation camps can round up half a resident's yield. A
	# larger breakaway town must already support a household of its own.
	var need:=residents*100-50
	var frontier:=[at]
	var seen:={at:true}
	var head:=0
	while head<frontier.size():
		var cell:int=frontier[head]
		head+=1
		if s.territory[cell]!=owner or s.navy.ports.has(cell):continue
		need-=s._population.points(s,cell)
		if need<=0:return true
		for i in s._neighbors(cell):
			if seen.has(i) or not s._edge(cell,i) or s._distance_sq(at,i)>25:continue
			seen[i]=true
			frontier.append(i)
	return false

func _name(s,land:String,seed_number:int) -> String:
	var pool: String = SUFFIX[land]
	var taken := {}
	for nation in s.villages: taken[nation.name] = true
	for n in PREFIX.length()*pool.length():
		var x := seed_number+n
		var text := PREFIX[posmod(x,PREFIX.length())] + pool[posmod(x,pool.length())]
		if not taken.has(text): return text
	return "新" + PREFIX[posmod(seed_number,PREFIX.length())] + pool[0] + str(s.villages.size())

func _culture(s, i: int) -> String:
	for n in s._neighbors(i):
		if s.is_river(n): return "河谷"
		if not s._dry(n): return "海岸"
	if s._biome(i) in [7,8,9]: return "雪原"
	if s._biome(i) in [4,11]: return "雨林"
	if s.elevation[i] >= 4: return "山地"
	return "牧原"

func setup(s, k: int, founders: Array = []) -> void:
	var v: Dictionary = s.villages[k]
	var land := _culture(s,v.center)
	var spirit: int = v.center * 311 + s.seed_value
	var votes := [0,0,0,0]
	for p in founders:
		spirit += (p.id+1) * (p.age+3)
		var trait_name: String = TRAITS[posmod(p.id*7+s.seed_value,TRAITS.size())]
		var choice := ["仁善","好战","经商","虔诚"].find(trait_name)
		if choice >= 0: votes[choice] += 1
	if land in ["海岸","河谷"]: votes[2]+=1
	if land in ["雪原","山地"]: votes[0]+=1
	var index := posmod(spirit,4)
	for i in 4:
		if votes[i]>votes[index]: index=i
	if v.name=="": v.name = _name(s,land,spirit)
	var natural := {"河谷":0,"雨林":1,"海岸":2,"雪原":3,"牧原":4,"山地":5}
	var belief: String = FAITH[natural[land] if posmod(spirit,3)==0 else posmod(spirit,FAITH.size())]
	var color: Color = Color(COLORS[k]) if k<COLORS.size() else Color.from_hsv(fposmod(0.618*k,1.),0.58,0.88)
	var government: String = RULE[index]
	var tech := ["农耕"] if land in ["河谷","牧原","海岸"] else ["木工"]
	v.merge({"color":color,"culture":land,"government":government,"leader":"待选","leader_id":0,
		"leader_trait":"仁善","term":0,"faith":belief,"converts":0,"stability":82,
		"techs":tech,"research":"","progress":0,"allies":[],"partners":[],"wars":[],
		"founded":1+floori(s.elapsed/60.0),"fallen":0,"deaths":0,"history":[],
		"assets":{},"plots":{},"war_start":0,"war_target":-1,"war_score":0,"levy":0,
		"peace_until":s.elapsed+64,"independence":s.elapsed+145,"unrest":0,"contact":0,
		"mission_time":s.elapsed+25,"conquests":0,"logging":0,"founder":-1})
	if v.research == "": _select_research(s,v)

func record(s, ids: Array, message: String) -> void:
	s._log_event(message)
	for k in ids:
		var history: Array = s.villages[k].history
		history.append(s.events.back())
		if history.size() > 32: history.pop_front()

# A summary is always read-only. Opening a country page cannot consume
# randomness, advance unrest or change the outcome of a later save.
func governance(s,k:int) -> Dictionary:
	var report := _institutions(s,k,false)
	return {"autonomy":report.autonomy,"cohesion":report.cohesion,
		"title":report.title,"lands":report.lands}

func _span(v:Dictionary,administration:int) -> int:
	var span:=21+6*administration
	if v.leader_trait=="远见": span+=9
	if v.government=="世袭王国": span+=7
	return span

func _administration(tech:Array) -> int:
	var total:=0
	for name in ADMINISTRATION:
		if name in tech: total+=1
	return total

func autonomous(s,k:int,hub:int) -> bool:
	if k<0 or k>=s.villages.size() or hub<0 or hub>=s.CELLS or s.owners[hub]!=k or s.objects[hub]!=7: return false
	var v:Dictionary=s.villages[k]
	if hub==v.center:return false
	var islands:PackedInt32Array=s.navy.atlas.land
	if islands.size()==s.CELLS and islands[hub]>0 and islands[hub]!=islands[v.center]: return true
	var span:=_span(v,_administration(v.techs))
	return s._distance_sq(v.center,hub)>span*span

func _institutions(s,k:int,with_districts:bool) -> Dictionary:
	var blank := {"autonomy":0,"cohesion":0,"title":"流亡国","lands":0,
		"districts":{},"overseas":0,"isolated":0,"distress":0}
	if k<0 or k>=s.villages.size(): return blank
	var v:Dictionary=s.villages[k]
	if v.pop<=0:
		blank.title="已灭亡"
		return blank
	if v.hubs.is_empty(): return blank
	var islands:PackedInt32Array=s.navy.atlas.land
	var mapped:bool=islands.size()==s.CELLS
	# A world loaded before its first coastal survey is treated as one
	# mainland. No breakaway can be caused by a missing chart.
	var home:int=islands[v.center] if mapped else 0
	var tech:Array=v.techs
	var administration:=_administration(tech)
	var commerce:bool=v.government=="商人共和"
	var council:bool=v.government=="氏族议会"
	var diversity:float=clampf(1.0-float(v.converts)/maxi(v.pop,1),0.0,1.0)
	var span:=_span(v,administration)
	var harbors:={}
	var lands:={}
	var groups:={}
	var sea_power:=0
	if "造船" in tech: sea_power+=1
	if "航海" in tech: sea_power+=2
	if "远洋" in tech: sea_power+=3
	var foreign:=0
	var remote:=0
	var self_rule:=0
	var strain:=0.0
	for hub in v.hubs:
		var land:int=islands[hub] if mapped else home
		if land<=0:land=home
		lands[land]=true
		if hub==v.center: continue
		var off:bool=land!=home
		# A landlocked or single-continent state never needs a port census.
		if off and foreign==0:
			for at in s.navy.sites_for(k):
				if not s.navy.ports.has(at):continue
				var dock:Dictionary=s.navy.ports[at]
				if dock.clan!=k or at<0 or at>=islands.size():continue
				if islands[at]>0:harbors[islands[at]]=true
		var d:int=s._distance_sq(v.center,hub)
		var far:bool=d>span*span
		var isolated:bool=off and (not harbors.has(home) or not harbors.has(land) or sea_power<3)
		if off: foreign+=1
		if isolated: remote+=1
		var autonomous:bool=off or far
		if autonomous: self_rule+=1
		if off:
			strain+=maxf(0.0,6.0-sea_power)
			if isolated: strain+=16.0
		elif far: strain+=5.0
		if with_districts:
			# A detached island forms one province. On the home landmass a
			# dissatisfied frontier town gets its own council instead.
			var key:int=land if off else -hub-1
			if not groups.has(key):
				groups[key]={"seat":hub,"overseas":off,"isolated":isolated,"far":far,"hubs":[]}
			groups[key].hubs.append(hub)
	var score:=72+administration*3
	var autonomy_ratio:=float(self_rule)/maxi(1,v.towns-1)
	# Delegation scales with the number of communities. The distance burden
	# is a weighted average, never an ever-growing tax on each new town.
	score-=roundi(strain/maxi(1,v.towns-1))
	if council: score+=4+roundi(autonomy_ratio*6.0)
	elif commerce:
		score+=mini(7,v.partners.size()*2)
		if foreign>remote: score+=4
	elif v.government=="世袭王国":
		score+=4 if v.leader_id>0 else -7
	elif v.government=="神权领地": score+=6 if diversity<0.2 else -3
	if v.leader_id<=0: score-=4
	match v.leader_trait:
		"远见": score+=5
		"仁善": score+=6
		"经商": score+=4 if not v.partners.is_empty() else 1
		"虔诚": score+=4 if diversity<0.18 else -2
		"好战": score+=2 if v.wars.is_empty() else -2
	score-=roundi(diversity*(23 if v.government=="神权领地" else (8 if council else 12)))
	if not v.allies.is_empty(): score+=2
	var distress:=0
	var pop:int=maxi(1,v.pop)
	var stock:float=float(v.food)/pop
	if stock>=0.85: score+=5
	elif stock<0.24: distress+=8
	if v.wood>=v.towns*3: score+=3
	if v.hunger>0: distress+=mini(34,7+v.hunger*3)
	if v.wood<=0: distress+=3
	if pop>8:
		var shortage:=clampf(1.0-float(s._population.support(k,v))/pop,0.0,1.0)
		distress+=roundi(23.0*shortage)
		if shortage>0: distress+=mini(12,floori(v.get("stress",0)*.25))
	# Widely spaced hamlets require enough residents to staff a council.
	if v.towns>=3: distress+=clampi(21-roundi(4.0*pop/v.towns),0,17)
	if not v.wars.is_empty(): distress+=8
	distress+=mini(32,v.unrest)+int(v.get("fatigue",0))+int(v.get("expansion",0))
	score=clampi(score-distress,0,100)
	var title:="城邦"
	if lands.size()>1:
		title="跨海帝国" if v.towns>=6 and pop>=75 else "群岛国家"
	elif v.towns>=8 and pop>=96: title="大陆帝国"
	elif v.towns>=3: title="区域国家"
	elif v.towns>1: title="城镇联盟"
	return {"autonomy":self_rule,"cohesion":score,"title":title,"lands":lands.size(),
		"overseas":foreign,"isolated":remote,"districts":groups,"distress":distress}

func _select_research(s, v: Dictionary) -> void:
	v.research = ""
	v.progress = 0
	var best := -INF
	var coastal: bool = v.culture=="海岸"
	if not coastal:
		for hub in v.hubs:
			for dx in [-4,-2,0,2,4]:
				for dz in [-4,-2,0,2,4]:
					var cell: int = s._offset(hub,dx,dz)
					if cell>=0 and not s._dry(cell):
						coastal=true
						break
				if coastal: break
			if coastal: break
	for tech in TREE:
		if tech in v.techs: continue
		var learned := true
		for prior in TREE[tech]:
			if prior not in v.techs: learned = false
		if not learned: continue
		var score: float = s._rng.randf()
		if coastal and tech in ["造船","航海","远洋"]: score+=3.0
		if coastal and tech in ["木工","文字","商路","星历"]: score+=1.2
		if tech in ["冶铁","城防"] and (v.leader_trait=="好战" or not v.wars.is_empty()): score += 0.8
		if tech in ["文字","商路"] and v.government == "商人共和": score += 0.8
		if tech in ["灌溉","农耕"] and v.food < v.pop: score += 0.8
		if score > best:
			best = score
			v.research = tech

func _research(s,k:int,v:Dictionary) -> void:
	if v.research=="": return
	var gain := 5 + mini(4,v.towns) + mini(2,v.partners.size())
	if v.leader_trait=="远见" or "文字" in v.techs: gain += 2
	if not v.wars.is_empty(): gain = maxi(2,gain - 3)
	v.progress = mini(100, v.progress + gain)
	if v.progress < 100: return
	v.techs.append(v.research)
	record(s,[k],v.name+"掌握"+v.research)
	for i in v.assets: s.dirty_cells.append(i)
	s.object_rev += 1
	_select_research(s,v)

func _personal_name(s, uid: int) -> String:
	return "林陈许白沈苏云江叶方陆石顾夏乔唐"[posmod(uid*13+s.seed_value,16)] + "川岚山雨星枫湖海风源松舟田秋禾木青明岩鹿桐竹阳雪言柳河森桥棠远"[posmod(uid*7+s.seed_value,31)]

func elect(s,k:int,members:Array,quiet:bool=false) -> void:
	if members.is_empty(): return
	var v: Dictionary = s.villages[k]
	var winner: Dictionary = members.front()
	var best := -INF
	for p in members:
		var score: float = s._rng.randf_range(0.0,12.0)
		if p.age >= 150: score += 15
		if p.id == v.leader_id: score -= 12
		if v.government=="神权领地" and v.faith == p.faith: score += 8
		if v.government=="氏族议会": score += p.age * 0.03
		if v.government=="世袭王国" and p.id > v.leader_id: score += 4
		if score > best:
			best = score
			winner = p
	v.leader_id = winner.id
	v.leader = _personal_name(s,winner.id)
	v.leader_trait = TRAITS[posmod(winner.id*7 + s.seed_value, TRAITS.size())]
	v.term = s.elapsed + (135 if v.government in ["氏族议会","商人共和"] else 900)
	if not quiet: record(s,[k],v.name+"拥立"+v.leader+"为领袖")

func _relationship(s,a:int,b:int,field:String,enable:bool) -> void:
	var left: Array = s.villages[a][field]
	var right: Array = s.villages[b][field]
	if enable:
		if b not in left: left.append(b)
		if a not in right: right.append(a)
	else:
		left.erase(b)
		right.erase(a)

func _near_pair(s,a:int,b:int) -> Vector2i:
	var best := 2147483647
	var pair := Vector2i(-1,-1)
	for i in s.villages[a].hubs:
		for j in s.villages[b].hubs:
			var dist: int = s._distance_sq(i,j)
			if dist < best:
				pair = Vector2i(i,j)
				best = dist
	return pair

func _connected(s,pair:Vector2i) -> bool:
	if pair.x < 0 or pair.y < 0: return false
	var scout := {"x":float(pair.x%s.SIZE),"z":floorf(float(pair.x)/s.SIZE),"route":[]}
	return s._path(scout,"trade",pair.y)

func _contact(s,k:int,v:Dictionary) -> void:
	if v.towns==0 or s.elapsed < v.contact: return
	v.contact = s.elapsed + s._rng.randi_range(26,41)
	var candidate := -1
	var best := 2147483647
	var route := Vector2i(-1,-1)
	# Diplomacy starts at the frontier, even if two capitals are oceans
	# apart. Rotate through a few local sectors at each diplomatic meeting.
	var cursor:int=v.get("envoy",0)
	var nearby:={}
	var range_sq:=1600 if "星历" in v.techs else 961
	var span:int=s.SIZE>>4
	var checked:=mini(8,v.hubs.size())
	for step in checked:
		var origin:int=v.hubs[(cursor+step)%v.hubs.size()]
		var bin:int=s._bin(origin)
		var limit:=3 if range_sq==1600 else 2
		for dz in range(-limit,limit+1):
			var row:int=bin-bin%span+dz*span
			for dx in range(-limit,limit+1):
				var pos:int=row+posmod(bin%span+dx,span)
				if not s._hub_bins.has(pos):continue
				for dest in s._hub_bins[pos]:
					var owner:int=s.owners[dest]
					if owner<0 or owner==k or owner in v.wars or s.villages[owner].pop==0: continue
					var dist:int=s._distance_sq(origin,dest)
					if dist>range_sq:continue
					if not nearby.has(owner) or dist<nearby[owner].z:
						nearby[owner]=Vector3i(origin,dest,dist)
	v.envoy=(cursor+checked)%v.hubs.size()
	# Dictionary insertion order changes after restoring the spatial index.
	var neighbors:=nearby.keys()
	neighbors.sort()
	for b in neighbors:
		var pair:Vector3i=nearby[b]
		var d:int=pair.z
		var penalty: int = (400 if b in v.allies else 0) + s._rng.randi_range(0,140)
		if d + penalty < best:
			best = d + penalty
			candidate = b
			route = Vector2i(pair.x,pair.y)
	if candidate < 0: return
	var b := candidate
	var other: Dictionary = s.villages[b]
	if not _connected(s,route): return
	var allied: bool = b in v.allies
	var shared: bool = v.faith == other.faith
	var threat := 0.06
	if v.leader_trait=="好战": threat += 0.32
	if v.leader_trait=="经商": threat -= 0.05
	if v.government == "世袭王国": threat += 0.14
	if not shared: threat += 0.10
	if s._distance_sq(route.x,route.y)<169: threat += 0.21
	if v.food < v.pop or v.wood < 5: threat += 0.10
	if v.leader_trait=="仁善" or v.government=="商人共和": threat -= 0.15
	if v.get("expansion",0)>16 or v.stability<50:threat*=0.24
	if v.wars.is_empty() and other.wars.is_empty() and not allied and v.pop>=9 and s.elapsed>=maxf(v.peace_until,other.peace_until) and s._rng.randf()<threat:
		_relationship(s,k,b,"partners",false)
		_relationship(s,k,b,"wars",true)
		v.war_start = s.elapsed
		other.war_start = s.elapsed
		v.war_target = route.y
		other.war_target = route.x
		v.war_score = 0
		other.war_score = 0
		record(s,[k,b],v.name+"向"+other.name+"宣战")
		return
	if b not in v.partners:
		_relationship(s,k,b,"partners",true)
		record(s,[k,b],v.name+"与"+other.name+"开辟商路")
	elif not allied and s._rng.randf() < (0.42 if shared else 0.10):
		_relationship(s,k,b,"allies",true)
		record(s,[k,b],v.name+"与"+other.name+"结盟")
	elif allied and not shared and s._rng.randf()<0.16:
		_relationship(s,k,b,"allies",false)
		record(s,[k,b],v.name+"与"+other.name+"解盟")

func _convert(s,k:int,belief:String,n:int) -> void:
	var v: Dictionary = s.villages[k]
	for p in s.members[k].values():
		if p.faith == belief: continue
		if p.faith == v.faith: v.converts -= 1
		p.faith = belief
		if belief == v.faith: v.converts += 1
		n -= 1
		if n == 0: break

func arrive(s,p:Dictionary) -> void:
	var k: int = p.clan
	var b: int = s.owners[p.target]
	if b < 0 or b==k or s.objects[p.target]!=7: return
	var v: Dictionary = s.villages[k]
	var other: Dictionary = s.villages[b]
	if b not in v.partners or other.pop == 0: return
	if p.job == "mission":
		if v.faith != other.faith:
			_convert(s,b,v.faith,3 if v.government=="神权领地" else 2)
			record(s,[k,b],v.name+"在"+other.name+"传播"+v.faith)
		return
	if v.food < 6 or other.wood < 3: return
	s.urban.commerce(p.target)
	s.urban.commerce(p.get("trade_origin",v.center))
	v.food -= 6
	other.food += 6
	other.wood -= 3
	v.wood += 3
	if "商路" in v.techs or v.government=="商人共和": v.wood += 1
	if other.techs.size() > v.techs.size(): v.progress = mini(100,v.progress+8)
	if v.faith != other.faith: _convert(s,b,v.faith,1)
	record(s,[k,b],v.name+"向"+other.name+"以粮易木")

func dispatch(s,p:Dictionary,v:Dictionary) -> bool:
	if v.partners.is_empty() or v.towns==0: return false
	var mission: bool = s.elapsed >= v.mission_time
	if not mission and (s.elapsed < v.trader or v.food < 10): return false
	if mission: v.mission_time = s.elapsed + (24 if v.leader_trait=="虔诚" else 47)
	else: v.trader = s.elapsed + (24 if v.government=="商人共和" or v.leader_trait=="经商" else 38)
	var k: int = v.partners[s._rng.randi_range(0,v.partners.size()-1)]
	var other: Dictionary = s.villages[k]
	if other.towns==0 or (mission and v.faith==other.faith): return false
	var goal: int = s._nearest(k,s._cell(p))
	if s._distance_sq(goal,s._cell(p)) > 1600: return false
	if not mission:p.trade_origin=s._nearest(p.clan,s._cell(p))
	return s._path(p,"mission" if mission else "trade",goal)

func _peace(s,k:int,b:int) -> void:
	_relationship(s,k,b,"wars",false)
	for id in [k,b]:
		var v: Dictionary = s.villages[id]
		v.peace_until = s.elapsed + 83
		v.war_target = -1
		v.war_score = 0
	for id in [k,b]:
		for p in s.members[id].values():
			if p.job=="soldier": s._cancel(p)

func fall(s,k:int) -> void:
	var v: Dictionary = s.villages[k]
	if v.fallen > 0: return
	v.fallen = 1 + floori(s.elapsed / 60.0)
	v.stability = 0
	v.leader_id = 0
	v.converts = 0
	for b in v.wars.duplicate(): _peace(s,k,b)
	for relation in ["allies","partners"]:
		for b in v[relation].duplicate(): _relationship(s,k,b,relation,false)
	for i in v.assets.keys(): s._set_object(i,0)
	record(s,[k],v.name+"灭亡，遗民流散")
	s._borders_dirty = true

# A province can contain several towns on one island. Resolve ownership
# against the old boundaries before moving a single person or building.
func _district(s,from:int,seats:Array) -> Dictionary:
	var old:Dictionary=s.villages[from]
	var all_towns:bool=seats.size()==old.hubs.size()
	var belongs:={}
	for h in seats: belongs[h]=true
	var land:PackedInt32Array=s.navy.atlas.land
	var province:=0
	if not all_towns and land.size()==s.CELLS:
		province=land[seats.front()]
		for h in old.hubs:
			if belongs.has(h)!=(land[h]==province):
				province=0
				break
	var people:=[]
	var assets:=[]
	for i in old.assets:
		if all_towns or (land[i]==province if province else belongs.has(s._nearest(from,i))):
			assets.append(i)
	for p in s.members[from].values():
		if all_towns:
			people.append(p)
		elif p.get("aboard",0)==0:
			var i:int=s._cell(p)
			if land[i]==province if province else belongs.has(s._nearest(from,i)):
				people.append(p)
	return {"members":people,"assets":assets,"seats":seats,"whole":all_towns}

func _cede(s,from:int,to:int,district:Dictionary) -> void:
	var old:Dictionary=s.villages[from]
	var next:Dictionary=s.villages[to]
	var share:float=0.6*district.members.size()/maxi(1,old.pop)+0.4*district.seats.size()/maxi(1,old.towns)
	for kind in ["food","wood"]:
		var amount:=clampi(roundi(share*old[kind]),0,old[kind])
		old[kind]-=amount
		next[kind]+=amount
	for i in district.assets:
		var crop:int=s._fields.get(i,-1)
		s._set_object(i,s.objects[i],to)
		if crop>=0:s._fields[i]=crop
	for p in district.members:
		if p.get("aboard",0)>0:
			# When the last hub changes hands, repatriate its departing crew
			# instead of leaving land agents standing in the open ocean.
			var home:int=district.seats.front()
			p.x=float(home%s.SIZE)
			p.z=floorf(float(home)/s.SIZE)
			p.aboard=0
		s._cancel(p)
		s.change_clan(p,to)
	for at in s.navy.sites_for(from).keys():
		if not s.navy.ports.has(at): continue
		var port:Dictionary=s.navy.ports[at]
		if port.clan==from and port.get("hub",-1) in district.seats and port.has("water"):
			s.navy._port_ok(s,at,port)
	if old.pop==0:fall(s,from)

func _transfer(s,from:int,to:int,hub:int) -> void:
	if hub not in s.villages[from].hubs:return
	_cede(s,from,to,_district(s,from,[hub]))
	var next:Dictionary=s.villages[to]
	# Conquest is costlier than founding. Good administration reduces the
	# short-lived integration load, but cannot remove the cost entirely.
	next.expansion=mini(36,next.get("expansion",0)+12-_administration(next.techs))

func _revolt(s,k:int,v:Dictionary,report:Dictionary) -> void:
	if v.towns<2:
		v.councils={}
		return
	var previous:Dictionary=v.get("councils",{})
	var fresh:={}
	var candidate:Dictionary={}
	var peak:=99
	for province in report.districts.values():
		var seat:int=province.seat
		var drive:=floori((57.0-report.cohesion)/4.0)
		if province.isolated:drive+=6
		elif province.overseas:drive+=1
		elif not province.far:drive-=3
		if v.government=="氏族议会":drive-=2
		if v.leader_trait=="仁善":drive-=1
		if v.hunger>3:drive+=3
		if v.stability<43:drive+=2
		var old:int=previous.get(seat,0)
		var tension:=clampi(old+clampi(drive,-10,10),0,100)
		if tension>0:fresh[seat]=tension
		if old<60 and tension>=60:
			record(s,[k],v.name+("的海外自治领要求独立" if province.overseas else "的地方议会要求独立"))
		var urgency:=tension+(5 if province.isolated else (2 if province.overseas else 0))
		if tension>=100 and urgency>peak:
			peak=urgency
			candidate=province
	v.councils=fresh
	if candidate.is_empty() or s.elapsed<v.independence or v.pop<10 or not v.wars.is_empty():return
	if s.villages.size()>=s.MAX_NATIONS:return
	# Secession reallocates existing territory. The two capitals must
	# each be able to support a founding household on their own ground.
	if not _supports_seat(s,candidate.seat,k,4) or not _supports_seat(s,v.center,k,4):
		v.councils[candidate.seat]=55
		return
	var district:=_district(s,k,candidate.hubs)
	if district.members.size()<4 or district.members.size()>v.pop-4:
		# An abandoned outpost cannot declare independence. Allow another
		# viable district to be considered at the next meeting.
		v.councils[candidate.seat]=55
		return
	var b:int=s.villages.size()
	s._found(b,candidate.seat,district.members)
	var republic:Dictionary=s.villages[b]
	republic.founder=k
	republic.faith=district.members.front().faith
	republic.government="商人共和" if v.government!="商人共和" else "氏族议会"
	republic.techs=v.techs.duplicate()
	_cede(s,k,b,district)
	_select_research(s,republic)
	elect(s,b,district.members,true)
	republic.peace_until=s.elapsed+120
	v.independence=s.elapsed+210
	v.councils.erase(candidate.seat)
	v.unrest=maxi(0,v.unrest-12)
	v.stability=mini(76,v.stability+14)
	v.expansion=0
	record(s,[k,b],republic.name+"率%d座%s聚落脱离%s独立"%[district.seats.size(),"海外" if candidate.overseas else "",v.name])

func _levy(s,v:Dictionary,members:Array) -> void:
	if s.elapsed < v.levy: return
	v.levy = s.elapsed + 17
	var serving := 0
	var need := clampi(floori(v.pop/5.0),2,6+_administration(v.techs))
	for p in members:
		if p.job=="soldier" and p.get("aboard",0)==0: serving += 1
	var attempts := 0
	for p in members:
		if serving >= need or attempts >= 7: break
		if p.job in ["soldier","board"] or p.get("aboard",0)>0 or p.build or p.wet or p.cargo: continue
		if s._distance_sq(s._cell(p),v.war_target)>1800: continue
		s._cancel(p)
		attempts += 1
		if s._path(p,"soldier",v.war_target): serving += 1

func _battle(s,a:int,b:int,force:Array,enemy:Array) -> void:
	var v: Dictionary = s.villages[a]
	var foe: Dictionary = s.villages[b]
	var units := []
	for p in force:
		if p.clan==a and p.get("aboard",0)==0 and p.job=="soldier" and s._distance_sq(s._cell(p),v.war_target)<=9:
			units.append(p)
	if units.is_empty(): return
	# The standing guard benefits from nearby towers, defensive technology
	# and allies. Only units that actually reached the district can attack.
	var attack := 1.4 + units.size() + mini(v.allies.size(),2) * 0.8
	var defense := 1.7 + mini(foe.towers,3) * 0.55 + mini(foe.allies.size(),2) * 0.9
	if foe.towns==1 and foe.stability>=65: defense+=1.25
	if v.get("expansion",0)>20:attack*=0.80
	if "冶铁" in v.techs: attack += 1.15
	if "城防" in foe.techs: defense += 1.65
	if v.leader_trait=="好战": attack += 0.85
	if v.food < 3: attack *= 0.65
	if foe.stability < 38: defense *= 0.70
	var guard: Dictionary = {}
	var best := 50
	for p in enemy:
		if p.clan != b or p.get("aboard",0)>0: continue
		var ds: int = s._distance_sq(s._cell(p),v.war_target)
		if ds <= 9 and p.job=="soldier": defense += 0.6
		if ds < best:
			best = ds
			guard = p
	var won: bool = guard.is_empty() or s._rng.randf() * (attack+defense) < attack
	var casualty: Dictionary = guard if won else units.back()
	if not casualty.is_empty():
		var index: int = s._population.person_index(s.people,casualty)
		if index >= 0:
			var side: Dictionary = s.villages[casualty.clan]
			side.deaths += 1
			side.unrest += 3
			s._remove_person(index)
	if b not in v.wars: return
	if won: v.war_score += 1
	else: v.war_score = maxi(0,v.war_score-1)
	if v.war_score < (3 if foe.towns==1 and foe.stability>=65 else 2): return
	var district: int = v.war_target
	_peace(s,a,b)
	v.conquests += 1
	foe.unrest += 9
	record(s,[a,b],v.name+"攻占"+foe.name+"的一座聚落")
	_transfer(s,b,a,district)

func _religion(s,k:int,v:Dictionary,members:Array) -> void:
	# Births, migration, conversion and death update converts. When the
	# resident faith is unanimous there is no challenger or missionary work.
	if v.converts==v.pop:return
	var counts := {}
	for p in members: counts[p.faith] = counts.get(p.faith,0)+1
	v.converts = counts.get(v.faith,0)
	for creed in counts:
		if creed==v.faith or counts[creed]*2 <= members.size(): continue
		v.faith = creed
		v.converts = counts[creed]
		v.unrest += 5
		record(s,[k],v.name+"改信"+creed)
		break
	if v.government=="神权领地" and v.converts < v.pop:
		_convert(s,k,v.faith,1)

func _politics(s,k:int,v:Dictionary,members:Array) -> void:
	if v.leader_id==0 or s.elapsed >= v.term: elect(s,k,members)
	_religion(s,k,v,members)
	# Only recent losses and rapid growth burden administration. Lifetime
	# casualties remain historical data, not an irreversible penalty.
	var losses:=maxi(0,v.deaths-v.get("prior_losses",v.deaths))
	var added:=maxi(0,v.towns-v.get("prior_towns",v.towns))
	v.prior_losses=v.deaths
	v.prior_towns=v.towns
	v.fatigue=clampi(v.get("fatigue",0)-1+ceili(75.0*losses/maxi(v.pop,10)),0,26)
	var cost:=maxi(2,7-_administration(v.techs))
	var recovery:=2 if v.food>v.pop and v.hunger==0 else 1
	v.expansion=clampi(v.get("expansion",0)-recovery+added*cost,0,36)
	var report:=_institutions(s,k,true)
	if report.title in ["跨海帝国","大陆帝国"] and report.title!=v.get("realm",""):
		record(s,[k],v.name+"发展为"+report.title+"，辖有%d座聚落"%v.towns)
		v.realm=report.title
	v.stability=clampi(v.stability+clampi(report.cohesion-v.stability,-4,3),0,100)
	v.unrest = maxi(0,v.unrest-1)
	if v.stability <= 25 and v.towns==1 and v.wars.is_empty() and s.elapsed>=v.independence:
		v.government = RULE[(RULE.find(v.government)+1)%RULE.size()]
		v.stability = 61
		v.independence = s.elapsed + 130
		v.leader_id = 0
		record(s,[k],v.name+"改行"+v.government)
	_research(s,k,v)
	_contact(s,k,v)
	_revolt(s,k,v,report)

func update(s) -> void:
	if s.people.is_empty(): return
	# Each government meets once per five simulation seconds. Stagger the
	# meetings, and resolve each bilateral battle only once per cycle.
	for k in range(s._ticks%50,s.villages.size(),50):
		var v: Dictionary = s.villages[k]
		if v.pop==0: continue
		var need_roll:bool=v.leader_id==0 or s.elapsed>=v.term or v.converts!=v.pop
		_politics(s,k,v,s.members[k].values() if need_roll else [])
		if v.wars.is_empty(): continue
		var b: int = v.wars.front()
		if b < k: continue
		var other: Dictionary = s.villages[b]
		if s.elapsed-v.war_start>=69 or v.war_target not in other.hubs or other.war_target not in v.hubs:
			_peace(s,k,b)
			record(s,[k,b],v.name+"与"+other.name+"停战")
			continue
		var home: Array = s.members[k].values()
		var away: Array = s.members[b].values()
		_levy(s,v,home)
		_levy(s,other,away)
		if s._rng.randf() < 0.5:
			_battle(s,b,k,away,home)
			if not v.wars.is_empty(): _battle(s,k,b,home,away)
		else:
			_battle(s,k,b,home,away)
			if not v.wars.is_empty(): _battle(s,b,k,away,home)
