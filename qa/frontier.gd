extends SceneTree

const Sim=preload("res://sim.gd")
const EAST:=128*30+30
const WEST:=128*30+22
var errors:=0

func check(ok:bool,label:String):
	if not ok:
		printerr("FAIL ",label)
		errors+=1

func founding():
	var s=Sim.new()
	s.new_ocean(4,{"width":128})
	s.apply("raise",EAST,1)
	check(s.civil.can_found(s,EAST,4),"small fertile island")
	s.elevation[EAST+1]=0
	check(not s.civil.can_found(s,EAST,4),"water cannot support a capital")
	s.elevation[EAST+1]=1
	s.territory[EAST-1]=1
	check(not s.civil.can_found(s,EAST,4),"neighbour's territory excluded")
	s.territory[EAST-1]=-1
	s.objects[EAST-1]=2
	check(not s.civil.can_found(s,EAST,4),"rock is unproductive")

func archipelago():
	var s=Sim.new()
	s.new_ocean(11,{"width":128})
	for z in range(20,42):
		for x in range(7,54):
			if x<=22 or x>=30:s.elevation[z*128+x]=2
	s.navy.prepare(s)
	s._found(0,EAST+2,[])
	s._set_object(EAST+2,7,0)
	for n in 17:s._spawn(0,EAST,180)
	var v:Dictionary=s.villages[0]
	v.techs=s.civil.TREE.keys()
	v.food=60
	v.wood=50
	s._rebuild_claims()
	s.navy._shipyards(s,0,v)
	check(s.navy.ports.has(EAST),"first productive coast")
	return s

func shipyards():
	var s=archipelago()
	var v:Dictionary=s.villages[0]
	s._set_object(WEST-2,7,0)
	s._rebuild_claims()
	s.elapsed+=20
	s.navy._shipyards(s,0,v)
	check(s.navy.ports.size()==1,"limited shipyard staff")
	for i in 9:s._spawn(0,WEST,180)
	s._rebuild_claims()
	for year in 5:
		s.elapsed+=20
		s.navy._shipyards(s,0,v)
	check(s.navy.ports.has(WEST) and s.navy.ports.size()==2,"one harbour per served town")
	s.navy.strike(s,WEST)
	check(not s.navy.sites_for(0).has(WEST),"port register follows destruction")
	for i in s._regions[0]:
		if i!=WEST-2 and i!=EAST+2:s.elevation[i]=0
	s._reach.clear()
	s._rebuild_claims()
	check(s.navy.port_limit(s,0)==0,"loss of productive ground halts construction")
	v.councils={WEST-2:100}
	v.independence=0.
	var district:={"seat":WEST-2,"hubs":[WEST-2],"isolated":true,"overseas":true}
	s.civil._revolt(s,0,v,{"districts":{1:district},"cohesion":0})
	check(s.villages.size()==1 and v.councils[WEST-2]<100,"barren outpost cannot secede")

func voyage():
	var s=archipelago()
	var v:Dictionary=s.villages[0]
	var dock:Dictionary=s.navy.ports[EAST]
	dock.chart[WEST]=PackedInt32Array([EAST-1,EAST-2,EAST-3,EAST-4,WEST+3,WEST+2,WEST+1])
	dock.hulls=1
	dock.next=1000.
	dock.renew=1000.
	dock.reach=78
	s.navy._launch(s,EAST,dock,v,WEST,"settle",-1)
	check(s.navy.ships.size()==1 and not s.navy._can_settle(s,0,1),"departing immigrants reserve the last town")
	var restored=Sim.new()
	restored.restore(bytes_to_var(var_to_bytes(s.dump())))
	var booked:Dictionary=restored.navy._reserved(0)
	check(booked.destinations.has(WEST) and not restored.navy._free_coast(restored,WEST-2,booked.colonies),"overlapping voyages blocked after load")
	var lumber:int=v.wood
	var provisions:int=v.food
	for i in range(1,100):
		s._ticks=i
		s.elapsed=i*.1
		s.navy.tick(s)
		if i==4:
			check(v.wood==lumber-4 and v.food==provisions-6,"embarked with supplies")
			s._set_object(WEST,2)
	check(s.navy.ships.is_empty() and s.navy._reserved(0).destinations.is_empty(),"cleared route")
	check(v.towns==1 and v.wood==lumber and v.food==provisions,"blocked colony returns all cargo")
	check(s.people.all(func(p): return p.get("aboard",0)==0),"crew disembarked")

func wide_chart():
	var s=Sim.new()
	s.new_ocean(9,{"width":2048})
	var high:int=s.SIZE*985+1536
	var low:int=s.SIZE*997
	for cell in [high,low]:
		for dz in range(-1,2):
			for dx in range(-2,3):s.elevation[s._offset(cell,dx,dz)]=2
	s.navy.prepare(s)
	var atlas=s.navy.atlas
	check(s.SIZE==2048 and atlas.sizes[atlas.land[low]]==15,"seam component size on standard world")
	atlas.start(high+9,high+8,24)
	for i in [high,low]:atlas._sample(s,{},i-1,i,0,8)
	check(atlas.work.coast.size()==2,"separate coastal sectors above column 1536")

func _init():
	founding()
	shipyards()
	voyage()
	wide_chart()
	print("Frontier failures ",errors)
	quit(errors)
