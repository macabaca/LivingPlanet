extends SceneTree
const Sim=preload("res://sim.gd")
const Plan=preload("res://town_plan.gd")
const H=128*512+1
var failures:=0

func check(ok:bool,label:String):
	print("OK " if ok else "FAIL ",label)
	if not ok:failures+=1

func _init():
	var s=Sim.new()
	s.new_ocean(314,{"width":512})
	s.elevation.fill(2)
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,H,[])
	s._set_object(H,7,0)
	for n in 24:s._spawn(0,H,200)
	var city:Dictionary=s.urban.sites[H]
	city.tier=4
	city.radius=14
	s._rebuild_claims()
	var plan=s.urban.plan(s,H)
	var other=Plan.new(s,s._offset(H,-28,3),4)
	check(plan.core.size()>12 and plan.plots.size()>plan.core.size()*3 and plan.edges.size()>23,"inner city and expanded perimeter")
	check(plan.plots.values()!=other.plots.values(),"site-specific outlines")
	var repeat=Plan.new(s,H,4)
	check(plan.plots==repeat.plots and plan.edges==repeat.edges,"reproducible layout")
	var reachable:={H:true}
	for n in plan.edges.size():
		var count:=reachable.size()
		for edge in plan.edges:
			if reachable.has(edge.x):reachable[edge.y]=true
			if reachable.has(edge.y):reachable[edge.x]=true
		if count==reachable.size():break
	check(reachable.size()==plan.streets.size() and plan.gates.size()==4,"connected blocks and gates at the longitude seam")
	var field:int=s._offset(H,2,0)
	s._set_object(field,3,0)
	s._fields[field]=53
	var v:Dictionary=s.villages[0]
	s._reserved[field]=s.people.front().id
	s.urban._outskirts(s,0,H,city,v)
	check(s._fields.has(field),"assigned crop stays in place")
	s._reserved.erase(field)
	s._ticks+=400
	s.urban._outskirts(s,0,H,city,v)
	var to:int=v.plots.keys().front()
	check(not plan.plots.has(to) and s._fields[to]==53 and v.farms==1 and city.farms==1,"move farm outside with crop and count intact")
	for i in plan.plots:
		if plan.streets.has(i) or not plan.frontage(s,i):continue
		s._set_object(i,4 if city.houses<8 else 8,0)
		if city.shops==3:break
	check(city.special.size()==6 and city.shops==3 and v.shops==3,"landmarks and workshops coexist with homes")
	var copy=Sim.new()
	copy.restore(s.dump())
	check(copy.urban.plan(copy,H).plots==plan.plots and copy.urban.sites[H].special==city.special and copy.urban.sites[H].shops==city.shops,"save preserves layout, landmarks and workshops")
	check(not s.dump(false).has("roads"),"no intercity network stored")
	check_legacy()
	quit(1 if failures else 0)

func check_legacy():
	var original=Sim.new()
	original.new_ocean(317,{"width":512})
	original.elevation.fill(2)
	original.terrain_rev+=1
	original.navy.prepare(original)
	original._found(0,H,[])
	for n in 130:
		var h:int=(16+(n/18)*26)*512+10+26*(n%18)
		original._set_object(h,7,0)
		original._set_object(h+1,1 if n%2 else 2)
		original._spawn(0,h,200)
	var data:Dictionary=original.dump()
	data.erase("settlements")
	data.version=4
	var serial=Sim.new()
	serial.parallel_enabled=false
	serial.restore(data)
	var parallel=Sim.new()
	parallel.restore(data)
	var same:bool=serial.urban.sites==parallel.urban.sites and parallel.urban.plans.size()==130
	for h in serial.urban.plans:
		if not parallel.urban.plans.has(h) or serial.urban.plans[h].edges!=parallel.urban.plans[h].edges:same=false
	check(same,"parallel and sequential legacy imports prepare identical sites and blocks")
