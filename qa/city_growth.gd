extends SceneTree
const Sim=preload("res://sim.gd")
const H=128*512+1
const NEAR=H+24
const FAR=H+115
var s=Sim.new()
var failures:=0

func expect(ok:bool,label:String):
	print("OK " if ok else "FAIL ",label)
	if not ok:failures+=1

func village(h:int,n:int):
	s._set_object(h,7,0)
	for i in n:s._spawn(0,h,200)
	for dx in [-2,-1,1,2]:
		s._set_object(h+dx,4,0)
		s._set_object(h+dx+s.SIZE,3,0)
	s._set_object(h+512,6,0)
	s._set_object(h-512,5,0)

func logging():
	var v:Dictionary=s.villages[0]
	var at:int=H-1+5*s.SIZE
	var outside:int=H-1+6*s.SIZE
	var inside:=s._offset(H,-3,1)
	s._set_object(inside,1)
	s._set_object(outside,1)
	var worker:Dictionary=s.people[0]
	worker.x=at%s.SIZE
	worker.z=at/s.SIZE
	v.wood=200
	v.food=200
	var wood:int=v.wood
	s.urban.grow(s,0,v)
	expect(v.wood==wood and s.objects[inside]==1 and s.objects[outside]==1,"city update never auto-clears trees or creates timber")
	expect(s._gather_tree(worker,at,"tree") and worker.target==inside,"logging prioritises the town over a nearer forest, including across the seam")
	var second:Dictionary=s.people[1]
	expect(s._gather_tree(second,at,"tree") and second.target==outside,"workers can go outside after available trees are reserved")
	s._cancel(worker)
	s._cancel(second)
	expect(s._gather_tree(worker,at,"food") and worker.target==outside,"foraging retains nearest-tree priority")
	s._cancel(worker)
	s._set_object(outside,0)
	s._set_object(inside,0)

func _init():
	s.new_ocean(42,{"width":512})
	s.elevation.fill(2)
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,H,[])
	village(H,195)
	var urban=s.urban
	var core:Dictionary=urban.sites[H]
	core.tier=3
	# The former eleven houses no longer accommodate a city of 195.
	for n in 7:s._set_object(H+n+512*2-3,4,0)
	expect(not urban.apart(s,s._offset(H,-18,0)) and not s._site(H+20,7) and s._site(H+22,7),"spacing including longitude seam")
	village(NEAR,24)
	village(FAR,24)
	var near:Dictionary=urban.sites[NEAR]
	var far:Dictionary=urban.sites[FAR]
	var v:Dictionary=s.villages[0]
	v.techs=["木工","文字","农耕","商路","冶铁","城防"]
	v.wood=60
	v.food=300
	v.stability=85
	urban.reindex(s,0)
	urban.grow(s,0,v)
	expect(urban.beds(core,v)<core.pop and not s.people.any(func(p):return p.target==H and s._cell(p)==NEAR and p.active),"overcrowded cities cannot receive migrants")
	for dz in range(-4,-1):
		for dx in range(-3,4):s._set_object(s._offset(H,dx,dz),4,0)
	expect(urban.beds(core,v)>core.pop,"additional dwellings free up housing")
	for n in 16:
		s._ticks+=60
		s.elapsed=s._ticks*.1
		urban.grow(s,0,v)
	s._rebuild_claims()
	print("near pop=",near.pop," score=",near.score," pressure=",near.pressure," tier=",near.tier," far pop=",far.pop," score=",far.score," pressure=",far.pressure," tier=",far.tier)
	expect(near.rival==H and near.pressure>0 and near.score<far.score and far.pressure==0,"only the nearby market is in reach")
	expect(near.tier==0 and far.tier==1 and core.wall,"matching villages develop differently beside a large city")
	expect(urban.beds(far,v)>urban.beds(near,v) and s.capacity(0).limit<=s.capacity(0).land,"local housing upgrade and national land limit")
	var migrating:=0
	for p in s.people:
		if p.target==H and s._cell(p)==NEAR and p.active:migrating+=1
	expect(migrating>0 and s.people.size()==243,"a live resident sets off and population is conserved")
	var before:int=near.pressure
	urban.commerce(NEAR)
	urban.commerce(NEAR)
	urban.competition(s,NEAR,near,0)
	expect(near.pressure<before,"independent trade mitigates competition")
	logging()
	var clone=Sim.new()
	clone.restore(s.dump())
	expect(clone.urban.sites==urban.sites and clone.urban.lots==urban.lots and clone.capacity(0)==s.capacity(0),"urban state and catchments survive restore")
	s._set_object(H,0)
	urban.competition(s,NEAR,near,0)
	expect(near.rival==-1 and near.pressure==0 and not urban.sites.has(H),"loss of a dominant city releases its neighbours")
	quit(1 if failures else 0)
