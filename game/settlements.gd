extends RefCounted
## A seat keeps its workshops, identity and built fabric on annexation.
## Country stores are shared. Local construction, harvests and housing
## belong to one seat each. Only the order-independent index is derived.
const NAMES:=["村落","市镇","城市","都会"]
const EXTRA_BEDS:=[0,5,11,19]
const YIELD:=[1,2,3,4]
const MIN_POP:=[19,53,112]
const MIN_SCORE:=[27,45,63]
const COST:=[5,8,12]
const STOCK:=[0,28,74,138]
const RADIUS:=[5,7,9,11]
const HOUSES:=[6,9,13,18]
const FARMS:=[6,9,12,15]
const CENTERS:=["风车","集市","市政厅","城堡"]
var sites:={}
var lots:={}
var districts:={}
var revision:=0
var pitch:=20

func configure(width:int):
	pitch=10 if width<=128 else (14 if width==256 else 21)

func apart(s,i:int)->bool:
	var w:int=s.SIZE
	# Historical tiny worlds used grid distance for cross-channel voyages.
	if w<=256:
		for sector in s._around(i):
			for hub in s._hub_bins.get(sector,{}):
				if s._distance_sq(i,hub)<90:return false
		return true
	var x:=i%w
	var z:=i/w
	# Longitude lines converge. Search the complete interval, including
	# wrapped bins, instead of assuming a 3 by 3 neighbourhood.
	var cosine:=maxf(.08,cos((absf(z+.5-w*.25)+pitch*.5)*TAU/w))
	var width:=mini(w/2,ceili(pitch/cosine))
	var span:=w>>4
	for row in range(maxi(0,z-pitch)>>4,1+(mini(s.ROWS-1,z+pitch)>>4)):
		for col in range((x-width)>>4,1+((x+width)>>4)):
			var sector:=row*span+(col&(span-1))
			if not s._hub_bins.has(sector):continue
			for hub:int in s._hub_bins[sector]:
				var dx:=absi(hub%w-x)
				var dz:=hub/w-z
				if absi(dz)>=pitch:continue
				var arc:=mini(dx,w-dx)*cos((z+.5+dz*.5-w*.25)*TAU/w)
				if arc*arc+dz*dz<pitch*pitch:return false
	return true

func _new_site(s,h:int)->Dictionary:
	return {"tier":0,"pop":0,"houses":0,"farms":0,"barns":0,"towers":0,
		"founded":s._ticks,"progress":0,"trade":0.,"score":0,"wall":false,
		"water":false,"shore":false,"port":false,"timber":0,"ore":0,"soil":0,
		"roads":0,"specialty":"乡野","radius":5,"next":0,"pressure":0,"rival":-1,"next_move":0,"family":0}

func _index_lot(s,k:int,i:int,kind:int,delta:int):
	var v:Dictionary=s.villages[k]
	var h:int=lots.get(i,-1) if delta<0 else (v.center if v.towns==1 else s._nearest(k,i))
	if delta<0:lots.erase(i)
	if not sites.has(h) or h not in v.hubs:return
	if delta>0:lots[i]=h
	var c:Dictionary=sites[h]
	c[s.BUILD_FIELDS[kind]]+=delta
	if kind==4:
		v.extra_beds+=delta*EXTRA_BEDS[c.tier]
		var previous:int=c.get("landmark",-1)
		if delta>0 and previous<0:c.landmark=i
		if delta<0 and i==previous:
			c.landmark=-1
			for plot in v.assets:
				if v.assets[plot]==4 and lots.get(plot,-1)==h:
					c.landmark=plot
					s.dirty_cells.append(plot)
					break
	if kind==3:v.extra_fields+=delta*(YIELD[c.tier]-1)

func reindex(s,k:int):
	var v:Dictionary=s.villages[k]
	v.extra_beds=0
	v.extra_fields=0
	v.extra_stock=0
	for h in v.hubs:
		if not sites.has(h):sites[h]=_new_site(s,h)
		var c:Dictionary=sites[h]
		c.landmark=-1
		c.houses=0
		c.farms=0
		c.barns=0
		c.towers=0
		v.extra_stock+=STOCK[c.tier]
	for i in v.assets:
		if v.assets[i]==7:continue
		lots.erase(i)
		if v.towns:_index_lot(s,k,i,v.assets[i],1)

func _register(s,h:int,add:bool):
	var sector:int=((h/s.SIZE)>>6)*(s.SIZE>>6)+((h%s.SIZE)>>6)
	if add:
		if not districts.has(sector):districts[sector]={}
		districts[sector][h]=true
	elif districts.has(sector):districts[sector].erase(h)

func changed(s,i:int,old:int,previous:int,kind:int,k:int):
	if old==7 or kind==7:
		if kind!=7:
			_refresh_trees(s,i)
			sites.erase(i)
			_register(s,i,false)
		elif old!=7:
			sites[i]=_new_site(s,i)
			_register(s,i,true)
		if previous>=0:reindex(s,previous)
		if k>=0 and k!=previous:reindex(s,k)
		revision+=1
		return
	if old>=3 and previous>=0:_index_lot(s,previous,i,old,-1)
	if kind>=3 and k>=0:_index_lot(s,k,i,kind,1)

func census(s,k:int)->Dictionary:
	var v:Dictionary=s.villages[k]
	var result:={}
	if v.towns==1:return {v.center:v.pop}
	if v.towns==0:return result
	for h in v.hubs:result[h]=0
	var group:Dictionary=s.members[k]
	for id in group:
		var p:Dictionary=group[id]
		var h:int=s._nearest(k,s._cell(p))
		result[h]=result.get(h,0)+1
	return result

func load_sites(s,saved:Dictionary,legacy:bool):
	sites=saved
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		reindex(s,k)
		if not legacy:continue
		var counts:=census(s,k)
		for h in v.hubs:
			var c:Dictionary=sites[h]
			c.pop=counts[h]
			c.founded=s._ticks-300
			c.tier=3 if c.pop>=155 else (2 if c.pop>=70 else (1 if c.pop>=28 else 0))
			c.radius=maxi(RADIUS[c.tier],5+mini(3,v.pop/maxi(1,v.towns)/8))
		reindex(s,k)
	for h in sites:_register(s,h,true)
	revision+=1

func commerce(h:int):
	if sites.has(h):sites[h].trade=minf(24.,sites[h].trade+7.)

func beds(c:Dictionary,v:Dictionary)->int:
	return 6+c.houses*((5 if "木工" in v.techs else 4)+EXTRA_BEDS[c.tier])

# A market's reach grows with its actual population. Competition comes
# mostly from the largest nearby rival, never from a map-wide quota.
func competition(s,h:int,c:Dictionary,k:int)->void:
	c.rival=-1
	c.pressure=0
	if pitch<20:return
	var w:int=s.SIZE
	var span:=w>>6
	var z:=h/w
	var x:=h%w
	var reach:=70
	var west:=mini(w/2,ceili(reach/maxf(.06,cos((absf(z+.5-w*.25)+reach*.5)*TAU/w))))
	var influence:=0.
	var inland:int=s.land_id(h)
	for row in range(maxi(0,z-reach)>>6,1+(mini(s.ROWS-1,z+reach)>>6)):
		for col in range((x-west)>>6,mini(((x-west)>>6)+span,1+((x+west)>>6))):
			var sector:=row*span+(col&(span-1))
			if not districts.has(sector):continue
			for j:int in districts[sector]:
				var other:Dictionary=sites[j]
				if other.tier<1 or other.pop<35 or other.pop<=c.pop+6:continue
				var d:=distance(s,h,j)
				var radius:=minf(reach,39.+other.pop*.24)
				if d>=radius:continue
				var connected:bool=inland>0 and s.land_id(j)==inland
				if not connected and not (c.port and other.port):continue
				var pull:=(1.-d/radius)*clampf((other.pop-c.pop-6)/maxf(23.,other.pop*.51),0.,1.)*minf(1.,other.pop/83.)
				if not connected:pull*=.54
				if s.owners[j]!=k:pull*=.83
				if pull>influence:
					influence=pull
					c.rival=j
	# Independent local industries can support a satellite market.
	var strength:=minf(.4,(.12 if c.water else 0.)+(.09 if c.port else 0.)+minf(.13,c.ore*.02)+minf(.18,c.trade*.01))
	c.pressure=clampi(roundi(influence*(1.-strength)*133.),0,80)
	if not c.pressure:c.rival=-1

func _migrate(s,k:int,v:Dictionary,h:int,c:Dictionary):
	if c.pressure<18 or c.pop<17 or c.next_move>s._ticks or v.hunger or v.stress:return
	var goal:int=c.rival
	if goal<0 or s.owners[goal]!=k or s.land_id(h)!=s.land_id(goal):return
	var target:Dictionary=sites[goal]
	if target.pop+2>=beds(target,v):return
	c.next_move=s._ticks+maxi(95,450-c.pressure*5)
	for person in s.members[k].values():
		if person.job!="walk" or person.cargo or person.build or person.get("aboard",0) or person.age<150 or person.id==v.leader_id:continue
		if s._distance_sq(s._cell(person),h)>49:continue
		if s._path(person,"walk",goal):break

func _survey(s,h:int,c:Dictionary):
	var fresh:=false
	var sea:=false
	var forest:=0
	var ore:=0
	var soil:=0
	for dz in range(-5,6):
		for dx in range(-5,6):
			if dx*dx+dz*dz>25:continue
			var i:int=s._offset(h,dx,dz)
			if i<0:continue
			if s.elevation[i]<=0:sea=true
			elif s.is_river(i):fresh=true
			else:
				if s.objects[i]==1:forest+=1
				if s.objects[i]==2 or s.elevation[i]>=5:ore+=1
				if s.elevation[i]<=4 and s._biome(i) in [2,3,4,6,7]:soil+=1
	c.water=fresh
	c.shore=sea
	c.soil=soil
	c.timber=forest
	c.ore=ore
	c.roads=0
	# Count accessible exits through the surrounding countryside.
	for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var last:=h
		for n in range(1,9):
			var i:int=s._offset(h,n*dir.x,n*dir.y)
			if i<0 or not s._edge(last,i):break
			last=i
			if n==8:c.roads+=1

func _rebuild(s,k:int,h:int,c:Dictionary):
	var v:Dictionary=s.villages[k]
	for i in v.assets:
		if i==h or lots.get(i,-1)==h:s.dirty_cells.append(i)
	s.object_rev+=1
	revision+=1
	s._pending[k]=true
	s._borders_dirty=true

func grow(s,k:int,v:Dictionary):
	var counts:=census(s,k)
	var docks:={}
	if s.navy._plans.has(k):
		for p in s.navy.sites_for(k):
			if s.navy.ports.has(p):docks[s.navy.ports[p].hub]=true
	for hub in v.hubs:
		var h:int=hub
		var c:Dictionary=sites[h]
		c.pop=counts[h]
		if s._ticks>=c.next:
			_survey(s,h,c)
			c.next=s._ticks+480
		var old_role:String=c.specialty
		var old_wall:bool=c.wall
		var old_radius:int=c.radius
		var previous:int=c.tier
		c.port=docks.has(h)
		competition(s,h,c,k)
		_migrate(s,k,v,h,c)
		c.trade*=.92-c.pressure*.0015
		var transport:int=c.roads*3+mini(7,v.partners.size()*2)
		var natural:int=mini(10,c.timber)+mini(7,c.ore*2)+c.soil/7
		var water:float=(12 if c.water else 0)+(4 if c.shore else 0)+(9 if c.port else 0)
		var science:int=v.techs.size()*2+int("商路" in v.techs)*3
		var peace:int=5 if v.stability>=70 else -4
		var rating:=roundi(transport+natural+water+science+minf(16.,c.trade)+peace+(5 if h==v.center else 0))
		if v.hunger>0 or v.stress>0:rating-=20
		if not v.wars.is_empty():rating-=7
		c.score=clampi(rating-roundi(c.pressure*.83),0,100)
		if c.water and c.soil>=48:c.specialty="河谷"
		elif c.ore>=6:c.specialty="矿业"
		elif c.port and c.shore:c.specialty="海港"
		elif c.trade>=10.:c.specialty="商贸"
		elif c.water:c.specialty="河谷"
		elif c.timber>=10:c.specialty="林业"
		elif c.port:c.specialty="海港"
		elif c.roads>=3:c.specialty="驿路"
		else:c.specialty="田园"
		if previous<3:
			var ready:bool=c.pop>=MIN_POP[previous] and c.score>=MIN_SCORE[previous] and c.houses>=2+previous and c.farms>=2 and v.hunger==0 and v.stress==0 and v.food>=8
			if previous>0:ready=ready and "木工" in v.techs
			if previous>1:ready=ready and "文字" in v.techs
			var cost:int=COST[previous]
			if ready:c.progress=mini(100,c.progress+clampi((c.score-MIN_SCORE[previous])/3+6,6,24))
			else:c.progress=maxi(0,c.progress-3)
			if ready and c.progress>=100 and v.wood>=cost+s._committed_wood(v):
				v.wood-=cost
				c.tier+=1
				c.progress=0
				s.civil.record(s,[k],"%s的%s聚落发展为%s"%[v.name,c.specialty,NAMES[c.tier]])
		# Abandoned neighbourhoods decline gradually. A temporary food crisis
		# alone never causes the housing stock to disappear.
		if previous>0 and c.pop<MIN_POP[previous-1]*.45 and c.tier==previous:
			c.vacant=c.get("vacant",0)+1
			if c.vacant>18:
				c.tier-=1
				c.vacant=0
				c.progress=0
		else:c.vacant=0
		if c.tier!=previous:
			v.extra_beds+=c.houses*(EXTRA_BEDS[c.tier]-EXTRA_BEDS[previous])
			v.extra_fields+=c.farms*(YIELD[c.tier]-YIELD[previous])
			v.extra_stock+=STOCK[c.tier]-STOCK[previous]
		c.radius=maxi(6 if c.pop>=9 else 5,RADIUS[c.tier])
		c.wall=c.tier>=2 and "城防" in v.techs and c.towers>0
		if (previous==0)!=(c.tier==0):
			_refresh_trees(s,h)
		if previous!=c.tier or old_wall!=c.wall or old_radius!=c.radius or (c.tier>=1 and old_role!=c.specialty):
			_rebuild(s,k,h,c)

func _refresh_trees(s,h:int):
	for dx in range(-4,5):
		for dz in range(-4,5):
			var i:int=s._offset(h,dx,dz)
			if i>=0 and s.objects[i]==1:s.dirty_cells.append(i)

func extra_yield(cell:int)->int:
	var h:int=lots.get(cell,-1)
	return YIELD[sites[h].tier]-1 if h>=0 and sites.has(h) else 0

func core_radius(h:int)->int:
	return 3 if sites.has(h) and sites[h].tier>=1 else 2

func distance(s,a:int,b:int)->float:
	var w:int=s.SIZE
	var dx:=absi(a%w-b%w)
	var dz:=a/w-b/w
	var arc:=mini(dx,w-dx)*cos((b/w+.5+dz*.5-w*.25)*TAU/w)
	return sqrt(arc*arc+dz*dz)

const MONUMENTS:=["灯塔","冶炼坊","商会"]

func center(h:int,v:Dictionary)->String:
	var c:Dictionary=sites[h]
	if c.tier==0 and (c.farms<1 or (c.houses<2 and (not c.houses or "木工" not in v.techs or "农耕" not in v.techs))):return "营地"
	return CENTERS[c.tier]

func monument(cell:int)->int:
	var h:int=lots.get(cell,-1)
	if h<0 or not sites.has(h):return -1
	var c:Dictionary=sites[h]
	if c.tier<2:return -1
	# One landmark per city. The chosen house retains its beds upstairs.
	if c.get("landmark",-1)!=cell:return -1
	if c.specialty=="矿业":return 1
	return 0 if c.specialty=="海港" else 2

func title(h:int)->String:
	if not sites.has(h):return "聚落"
	var c:Dictionary=sites[h]
	return c.specialty+NAMES[c.tier]

func residence(cell:int)->int:
	var h:int=lots.get(cell,-1)
	return int(sites[h].tier) if h>=0 and sites.has(h) else 0

func settle(s,builder:Dictionary,h:int):
	# Only recruit unoccupied neighbours outside this tick's worker batch.
	var origin:int=builder.get("project",-1)
	# Early archives did not record a departure. Finish the new seat
	# without recruiting from an unrelated settlement in that case.
	if origin<0:return
	var party:=4
	for person in s.members[builder.clan].values():
		if person.last_tick==s._ticks or person.job!="walk" or person.cargo or person.build or person.get("aboard",0):continue
		if s._distance_sq(s._cell(person),origin)>64:continue
		if s._path(person,"walk",h,true):
			party-=1
			if party==0:break
