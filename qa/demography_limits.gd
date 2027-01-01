extends SceneTree
const Sim=preload("res://sim.gd")
var failed:=0
func expect(ok:bool,title:String):
	print("OK " if ok else "FAIL ",title)
	if not ok: failed+=1
func _init():
	var s=Sim.new()
	s.new_ocean(74,{"width":128})
	var center:=32*128+20
	for i in s.CELLS: s.elevation[i]=3
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,center,[])
	s._set_object(center,7,0)
	for n in 8:s._spawn(0,center,200)
	s._rebuild_claims()
	var v=s.villages[0]
	v.food=50
	var cap=s.capacity(0)
	expect(cap.area==s.territory.count(0),"area agrees with owned tiles")
	expect(cap.housing==6 and cap.limit==6,"six camp beds")
	var p=s.people.size()
	for n in 30:s._population.births(s,0,v)
	expect(s.people.size()==p,"no growth above housing and no culling")
	for j in 4:s._set_object(center+j+3,4,0)
	v.food=0
	v.harvest=0
	var before=s.capacity(0)
	for n in 30:s._population.births(s,0,v)
	expect(before.limit==0 and s.people.size()==p,"zero stocks and zero deliveries")
	v.food=45
	v.hunger=1
	for n in 30:s._population.births(s,0,v)
	expect(s.people.size()==p and s.capacity(0).reason=="饥荒","famine halts growth")
	v.hunger=0
	for person in s.people:person.age=0
	for n in 30:s._population.births(s,0,v)
	expect(s.people.size()==p,"two adults required")
	s.people[0].age=220
	s.people[1].age=250
	s._population.births(s,0,v)
	expect(s.people.size()==p+1 and s.people.back().parents.size()==2 and v.food==42,"birth requires a real pair and food")
	# A small household with spare food and beds still waits between births.
	v.birth=0
	for n in 10:s._population.births(s,0,v)
	expect(s.people.size()==p+1,"family growth paced through the first ten seconds")
	s._population.births(s,0,v)
	expect(s.people.size()==p+2 and v.food==39,"eleventh second permits another birth without changing food cost")
	var other=center+9
	s._found(1,other,[])
	s._set_object(other,7,1)
	for n in 130:s._spawn(1,other,220)
	s._rebuild_claims()
	var good:=true
	for k in s.villages.size():
		if s.capacity(k).area!=s.territory.count(k):good=false
	expect(good,"disputed land counted once")
	var total=s.people.size()
	s.civil._transfer(s,1,0,other)
	s._rebuild_claims()
	expect(s.people.size()==total and v.pop==total and v.pop>s.capacity(0).limit,"annexation retains everybody")
	expect(s.capacity(1).area==0 and s.villages[1].pop==0,"former state releases territory")
	var old=s.capacity(0).land
	for i in s.CELLS:
		if s.territory[i]==0 and s.objects[i]==0: s.elevation[i]=7
	s._reach.clear()
	s._rebuild_claims()
	expect(s.capacity(0).land<old and s.capacity(0).land<=12,"bare summits cannot feed a population")
	s.new_world(5504,true,false,{"people":48})
	s.step(110)
	var save=s.dump()
	var clone=Sim.new()
	clone.restore(bytes_to_var(var_to_bytes(save)))
	var equal=true
	for k in s.villages.size():
		if s.capacity(k)!=clone.capacity(k):
			equal=false
			print(k,' diff ',s.capacity(k),clone.capacity(k),' pop ',s.villages[k].pop)
	expect(equal,"restored economic forecasts equal")
	clone.step(8)
	s.step(8)
	expect(clone.dump()==s.dump(),"same continuation")
	print("demography failures ",failed)
	quit(failed)
