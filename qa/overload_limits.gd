extends SceneTree

const Sim=preload("res://sim.gd")
const CENTER=32*128+55
var failures:=0

func expect(ok:bool,label:String) -> void:
	print("OK " if ok else "FAIL ",label)
	if not ok: failures+=1

func island(radius:int,pop:int):
	var s=Sim.new()
	s.new_ocean(119,{"width":128})
	for z in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			s.elevation[CENTER+x+z*s.SIZE]=1
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,CENTER,[])
	s._set_object(CENTER,7,0)
	for n in pop: s._spawn(0,CENTER,190)
	s.civil.elect(s,0,s.people,true)
	s._rebuild_claims()
	s.villages[0].food=64
	return s

func sustained_pressure() -> void:
	var s=island(1,11)
	var v:Dictionary=s.villages[0]
	s.step(30)
	expect(v.pop==11 and s.capacity(0).stress==30 and v.losses==0,"two seasons of reversible overload")
	var state:Dictionary=s.dump()
	var clone=Sim.new()
	clone.restore(state)
	s.step(1)
	expect(v.pop==10 and v.losses==1,"first loss removes one actual citizen, no instant clipping")
	s.step(30)
	clone.step(1)
	clone.step(30)
	var reference:Dictionary=s.dump()
	var actual:Dictionary=clone.dump()
	for key in reference:
		if reference[key]!=actual[key]: print("continuation differs in ",key)
	expect(v.pop==6 and v.losses==5 and s.capacity(0).overload==0,"residents converge to the island's six places")
	expect(v.pop==s.people.size() and v.pop==s.members[0].size(),"population and membership agree")
	expect(actual==reference,"ongoing overload survives reload without a new grace period")
	for key in ["stress","pressure_debt","losses"]: state.villages[0].erase(key)
	clone.restore(state)
	expect(clone.capacity(0).stress==0 and clone.capacity(0).losses==0,"old save acquires pressure counters safely")

func recover() -> void:
	var s=island(6,10)
	var v:Dictionary=s.villages[0]
	for n in 25: s._population.consume(s,0,v)
	expect(v.stress==25 and s.capacity(0).reason=="住房","temporary housing shortage")
	s._set_object(CENTER+3,4,0)
	for n in 12: s._population.consume(s,0,v)
	expect(v.stress==0 and v.pop==10 and v.losses==0,"housing restored during grace period prevents losses")
	v.food=1
	for n in 11: s._population.consume(s,0,v)
	expect(v.stress>0 and v.losses==0,"temporary shortfall only creates pressure")
	v.food=56
	s._population.consume(s,0,v)
	expect(v.stress==0 and v.hunger==0 and v.pop==10,"replenishing supplies clears pressure")
	v.food=0
	for n in 26: s._population.consume(s,0,v)
	expect(v.pop==9 and v.losses==1,"acute famine acts faster than crowding")

func crowding() -> void:
	var s=island(6,14)
	var v:Dictionary=s.villages[0]
	v.wood=30
	for cell in [CENTER+1,CENTER-1,CENTER+128]:
		s._set_object(cell,4,0)
	var target:=CENTER-128
	var p:Dictionary=s.people[0]
	expect(s._population.can_complete(v,0,3) and s._path(p,"house",target),"open land can accept a field")
	p.project=CENTER
	p.build=3
	v.projects[CENTER]=p.id
	v.pending_units[3]=1
	v.build=1
	# Flood the coast after the field was ordered, sparing the site itself.
	for z in range(-6,7):
		for x in range(-6,7):
			if absi(x)>1 or absi(z)>1: s.apply("lower",CENTER+x+128*z,0)
	var cap:Dictionary=s.capacity(0)
	expect(cap.area==9 and cap.land==6 and cap.build_limit==4 and cap.reason=="土地","actual beach area restricts growth despite spare beds")
	s._finish(p)
	expect(v.wood==30 and s.objects[target]==0 and v.projects.is_empty() and not s._reserved.has(target),"invalidated order releases its plot, worker and supplies")
	expect(not s._population.can_complete(v,0,4) and not s._population.can_complete(v,0,3),"no further construction on overcrowded land")
	expect(s.can_expand(0),"crowded motherland can still finance a new frontier")
	var across:=CENTER+18
	for z in range(-1,2):
		for x in range(-1,2): s.apply("raise",across+x+z*s.SIZE,0)
	expect(s.settleable(across,true) and not s._site(across,7),"tiny unclaimed island can host a camp but no colony")
	for z in range(-1,2): s.apply("raise",across+2+z*s.SIZE,0)
	expect(s._site(across,7),"connected unclaimed land can sustain a settlement")
	for n in 100:
		v.food=64
		s._population.consume(s,0,v)
	expect(v.pop==6 and v.losses==8 and not s.can_expand(0),"land alone forces decline and reduces expansion potential")
	for z in range(-3,4):
		for x in range(-3,4):
			if absi(x)>1 or absi(z)>1: s.apply("raise",CENTER+x+128*z,0)
	expect(s._population.can_complete(v,0,3) and s.capacity(0).land>v.pop,"new land reopens construction")
	var before:int=s.capacity(0).land
	s._set_object(target,2)
	s._set_object(target-1,2)
	expect(s.capacity(0).land<before,"exposed rock cannot support population")
	s._set_object(target,0)
	s._set_object(target-1,0)
	expect(s.capacity(0).land==before,"clearing rock restores land without shifting borders")
	for n in 5: s.apply("raise",CENTER+1,0)
	expect(v.houses==2 and s.objects[CENTER+1]==0,"uninhabitable summits cannot retain a housing allocation")

func _init() -> void:
	sustained_pressure()
	recover()
	crowding()
	print("overload failures ",failures)
	quit(failures)
