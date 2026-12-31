extends SceneTree

var failures:=0

func check(success:bool, label:String):
	if not success:
		failures+=1
		printerr(label)

func fixture():
	var s=preload("res://sim.gd").new()
	s.new_ocean(93,{"width":256})
	for z in range(47,76):
		for x in range(11,207):
			if x<74 or x>141: s.elevation[x+z*s.SIZE]=2
	s.navy.prepare(s)
	var base:int=s.SIZE*61
	s._found(0,base+20,[])
	var v:Dictionary=s.villages[0]
	v.techs=s.civil.TREE.keys()
	v.research=""
	v.government="商人共和"
	v.food=157
	v.wood=81
	for x in [20,38,56,151,169,187]:
		var hub:int=base+x
		s._set_object(hub,7,0)
		for n in 15: s._spawn(0,hub+n%3,190+n)
		for j in [3,4,5,6]:
			s._set_object(hub+j,4,0)
			s._set_object(hub-j,3,0)
			s._fields[hub-j]=58
	for pair in [[11,10,20],[142,141,151]]:
		s.navy.ports[base+pair[0]]={"hub":base+pair[2],"clan":0,"water":base+pair[1],"active":0,"next":50.0}
	s._rebuild_claims()
	s.civil.elect(s,0,s.members[0].values(),true)
	return s

func turn(s):
	s.elapsed+=5.0
	s._ticks+=50
	s.civil._politics(s,0,s.villages[0],s.members[0].values())

func _init():
	var s=fixture()
	var g:Dictionary=s.civil.governance(s,0)
	print("Prosperous realm ",g)
	check(g.lands==2 and g.autonomy==3 and g.cohesion>=75 and g.title=="跨海帝国","administration summary")
	var state:Dictionary=s.dump()
	for _i in 5: s.civil.governance(s,0)
	check(state==s.dump(),"reads have no side effects")
	var v:Dictionary=s.villages[0]
	for i in v.hubs:
		check(s.civil.autonomous(s,0,i)==(i%256>141),"autonomy by hub")
	for _i in 360:turn(s)
	check(s.villages.size()==1 and v.stability>=75 and v.councils.is_empty(),"stable for 30 years")
	s.navy.atlas.land=PackedInt32Array()
	check(s.civil.governance(s,0).lands==1,"old map pending first survey")
	s.navy.prepare(s)
	var restored=preload("res://sim.gd").new()
	restored.restore(s.dump())
	check(restored.civil.governance(restored,0)==s.civil.governance(s,0),"restore summary")
	var initial:Dictionary=s.civil.governance(s,0)
	s.navy.ports.erase(61*256+142)
	check(s.civil.governance(s,0).cohesion<initial.cohesion,"maritime isolation matters")
	v.deaths+=20
	v.prior_towns=2
	turn(s)
	check(v.fatigue>0 and v.expansion>0,"rapid settlement and casualty burden")
	for j in 50:
		if s.villages.size()>1:break
		v.food=0
		v.hunger=12
		v.wood=0
		v.unrest=20
		turn(s)
	check(s.villages.size()==2,"sustained emergency splits the overseas region")
	if s.villages.size()==2:
		var b:Dictionary=s.villages[1]
		print("After secession ",v.pop," + ",b.pop," people, ",v.towns," + ",b.towns," towns")
		check(b.pop==45 and v.pop==45 and b.towns==3 and v.towns==3,"province integrity")
		check(v.food+b.food==0 and v.wood+b.wood==0,"no resources created in split")
		check(b.founder==0 and b.leader_id>0 and b.techs.size()==v.techs.size(),"political succession")
		for k in 2:
			check(s.members[k].size()==s.villages[k].pop,"residency count")
			for i in s.villages[k].assets:
				check(s.owners[i]==k,"asset owner")
		# Reunite the island district by district, including the last town.
		for h in b.hubs.duplicate():s.civil._transfer(s,1,0,h)
		check(v.towns==6 and v.pop==90 and v.farms==24 and v.houses==24,"territorial transfer")
		check(b.fallen>0 and b.pop==0 and b.assets.is_empty(),"defeated state retired")
		for i in s._fields:check(s._fields[i]==58,"crop maturity retained")
	print("Governance failures ",failures)
	quit(1 if failures else 0)
