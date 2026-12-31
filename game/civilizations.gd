extends RefCounted

## Political rules are stateless. All persistent data is part of a nation's
## record or an individual, including diplomacy, research and wars in progress.
const PREFIX := "赤青松岚临晴蓝云翠秋苍北南宁霁榆泠白丰栖霜龙长雨锦星玉新晨金明芦月西碧"
const SUFFIX := {"河谷":"川溪澜汀水江","海岸":"湾海港岬岛帆","雨林":"林森木叶藤雨","牧原":"原风野牧鹿禾","山地":"岭峰坡岩石山","雪原":"雪寒冰华松霜"}
const COLORS := ["ec704e","4194da","cf9b26","68b963","a478de","d664a0","18aaa4","ba7752"]
const RULE := ["氏族议会","世袭王国","商人共和","神权领地"]
const FAITH := ["日轮教","林灵信仰","海神信仰","星辰教","先祖信仰","圣火教"]
const TRAITS := ["好战","仁善","虔诚","远见","经商"]
const TREE := {"农耕":[], "木工":[], "灌溉":["农耕"], "冶铁":["木工"], "文字":["农耕"], "商路":["文字","木工"], "城防":["冶铁"], "医学":["灌溉","文字"], "星历":["文字","商路"], "造船":["木工"], "航海":["造船","文字"], "远洋":["航海","星历"]}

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
	for b in s.villages.size():
		var other: Dictionary = s.villages[b]
		if b == k or other.pop==0 or other.towns==0 or b in v.wars: continue
		if s._distance_sq(v.center, other.center)>6400: continue
		var pair := _near_pair(s,k,b)
		var d: int = s._distance_sq(pair.x,pair.y)
		if d > (1600 if "星历" in v.techs else 961): continue
		var penalty: int = (400 if b in v.allies else 0) + s._rng.randi_range(0,140)
		if d + penalty < best:
			best = d + penalty
			candidate = b
			route = pair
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

func _transfer(s,from:int,to:int,hub:int) -> void:
	var old: Dictionary = s.villages[from]
	var next: Dictionary = s.villages[to]
	var whole: bool = old.towns == 1
	var assets := []
	var members := []
	for i in old.assets:
		if whole or s._nearest(from,i)==hub: assets.append(i)
	for p in s.members[from].values():
		if whole or s._nearest(from,s._cell(p))==hub:
			members.append(p)
	var share := 1.0 / maxf(1.0,float(old.towns))
	for kind in ["food","wood"]:
		var amount := roundi(share * old[kind])
		old[kind] -= amount
		next[kind] += amount
	for i in assets:
		var crop: int = s._fields.get(i,-1)
		s._set_object(i,s.objects[i],to)
		if crop >= 0: s._fields[i] = crop
	for p in members:
		if p.get("aboard",0)==0: s._cancel(p)
		s.change_clan(p,to)
	if old.pop == 0: fall(s,from)

func _revolt(s,k:int,v:Dictionary,members:Array) -> void:
	if s.villages.size() >= s.MAX_NATIONS or v.towns < 2 or not v.wars.is_empty() or s.elapsed<v.independence: return
	if v.stability > 47 or v.pop < 12: return
	var hub: int = v.hubs.back()
	var district := []
	for p in members:
		if s._nearest(k,s._cell(p))==hub: district.append(p)
	if district.size()<3 or district.size()>members.size()-4: return
	var b: int = s.villages.size()
	s._found(b,hub,district)
	var republic: Dictionary = s.villages[b]
	republic.founder = k
	republic.culture = v.culture
	republic.faith = district.front().faith
	republic.government = "商人共和" if v.government!="商人共和" else "氏族议会"
	republic.techs = v.techs.duplicate()
	_select_research(s,republic)
	_transfer(s,k,b,hub)
	elect(s,b,district,true)
	v.stability = 77
	v.independence = s.elapsed + 196
	v.unrest = 0
	republic.wood += 4
	republic.food += 6
	record(s,[k,b],republic.name+"脱离"+v.name+"独立")

func _levy(s,v:Dictionary,members:Array) -> void:
	if s.elapsed < v.levy: return
	v.levy = s.elapsed + 17
	var serving := 0
	var need := clampi(floori(v.pop/5.0),2,6)
	for p in members:
		if p.job=="soldier" and p.get("aboard",0)==0: serving += 1
	var attempts := 0
	for p in members:
		if serving >= need or attempts >= 5: break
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
		var index: int = s.people.find(casualty)
		if index >= 0:
			var side: Dictionary = s.villages[casualty.clan]
			side.deaths += 1
			side.unrest += 3
			s._remove_person(index)
	if b not in v.wars: return
	if won: v.war_score += 1
	else: v.war_score = maxi(0,v.war_score-1)
	if v.war_score < 2: return
	var district: int = v.war_target
	_peace(s,a,b)
	v.conquests += 1
	foe.unrest += 9
	record(s,[a,b],v.name+"攻占"+foe.name+"的一座聚落")
	_transfer(s,b,a,district)

func _religion(s,k:int,v:Dictionary,members:Array) -> void:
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
	var target := 84 - maxi(0,v.towns-1)*12 - int(v.unrest)
	if v.government=="世袭王国": target -= 9
	if v.government=="氏族议会": target += 6
	if v.leader_trait=="仁善": target += 6
	if not v.wars.is_empty(): target -= 9
	if v.food < v.pop: target -= 12
	if v.wood==0: target -= 5
	target -= roundi(27.0 * (1.0 - float(v.converts)/maxi(1,v.pop)))
	if v.towns > 1:
		target -= mini(16,floori(sqrt(float(s._distance_sq(v.center,v.hubs.back())))*0.62))
	v.stability = clampi(v.stability+clampi(target-v.stability,-4,3),0,100)
	v.unrest = maxi(0,v.unrest-1)
	if v.stability <= 25 and v.towns==1 and v.wars.is_empty() and s.elapsed>=v.independence:
		v.government = RULE[(RULE.find(v.government)+1)%RULE.size()]
		v.stability = 61
		v.independence = s.elapsed + 130
		v.leader_id = 0
		record(s,[k],v.name+"改行"+v.government)
	_research(s,k,v)
	_contact(s,k,v)
	_revolt(s,k,v,members)

func update(s) -> void:
	if s.people.is_empty(): return
	# Each government meets once per five simulation seconds. Stagger the
	# meetings, and resolve each bilateral battle only once per cycle.
	for k in range(s._ticks%50,s.villages.size(),50):
		var v: Dictionary = s.villages[k]
		if v.pop==0: continue
		_politics(s,k,v,s.members[k].values())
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
