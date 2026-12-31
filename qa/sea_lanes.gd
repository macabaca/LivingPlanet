extends SceneTree
var s
var fails=0
const E=128*30+3
const W=128*30+123
func check(test:bool,title:String):
	if not test:fails+=1
	print("OK " if test else "FAIL ",title)
func coast(at:int,water:int,k:int,hub:int):
	s.navy._plans[k]={"next":9999.,"cursor":0,"sites":{at:true}}
	s.navy.ports[at]={"water":water,"clan":k,"hub":hub,"built":1,"next":9999.,"renew":9999.,"reach":78,"chart":{},"known":{},"turn":0,"berth":1,"hulls":1,"ready":0.,"active":0}
func fixture(empty=false):
	s=preload("res://sim.gd").new()
	s.new_ocean(234,{"width":128})
	for x in range(3,22):
		for z in range(20,42):s.elevation[z*128+x]=2
	for x in range(96,124):
		for z in range(20,42):s.elevation[z*128+x]=2
	s.navy.prepare(s)
	for k in (1 if empty else 2):
		var at=E if k==0 else W
		var sign_dir=1 if k==0 else -1
		var hub=at+sign_dir*3
		s._found(k,hub,[])
		s._set_object(hub,7,k)
		for j in 17:s._spawn(k,at,188)
		var v=s.villages[k]
		v.techs=s.civil.TREE.keys()
		v.food=25
		v.wood=18
		v.peace_until=0.
		v.research=""
		v.leader_id=s.members[k].keys().back()
		v.term=900.
		coast(at,at-sign_dir,k,hub)
	s._rebuild_claims()
	var map=s.navy.atlas
	map.start(E,E-1,23)
	while not map.advance(s,s.navy.ports,300):pass
	map.finish(s,s.navy.ports)
	if empty:s.navy.ports[E].chart[W]=PackedInt32Array([E-1,E-2,E-3,W+4,W+3,W+2,W+1])
func launch(kind:String):
	s.navy._launch(s,E,s.navy.ports[E],s.villages[0],W,kind,-1 if kind=="settle" else 1)
func run_boats(count=130):
	for i in count:
		s._ticks+=1
		s.elapsed=s._ticks*.1
		s.navy.tick(s)
func _init():
	fixture()
	var path=s.navy.ports[E].chart[W]
	check(path.size()==7 and path[2]+127==path[3],"short ocean route crosses longitude seam")
	check(s.navy.atlas.land[E]!=s.navy.atlas.land[W],"separate islands")
	launch("trade")
	run_boats(4)
	check(s.villages[0].food==19 and s.villages[1].food==25 and s.navy.ships[0].amount==6,"cargo debited before crossing")
	var t=s.dump()
	var clone=preload("res://sim.gd").new()
	clone.restore(t)
	check(t==clone.dump(),"exact mid-ocean snapshot")
	s=clone
	run_boats(65)
	check(s.villages[0].wood==21 and s.villages[1].food==31 and s.villages[1].wood==15 and s.navy.ships.is_empty(),"grain exchanged for wood and brought home")
	check(s.navy.crossings.trade==1 and 0 in s.villages[1].partners,"bilateral trade")
	fixture(true)
	launch("settle")
	var crew=s.navy.ships[0].passengers.duplicate()
	run_boats()
	check(s.navy.crossings.settle==1 and s.villages[0].towns==2 and s.owners[W]==0,"colony creates new hub")
	check(s.people.size()==17 and crew.all(func(id):return s._cell(s.members[0][id])==W and s.members[0][id].aboard==0),"original emigrants settled without duplication")
	fixture(true)
	s._set_object(W-3,7,0)
	coast(W,W+1,0,W-3)
	for j in 3:s._spawn(0,W,220)
	s._rebuild_claims()
	s.navy._orders(s,E,s.navy.ports[E],s.villages[0],78)
	check(s.navy.ships.size()==1 and s.navy.ships[0].get("domestic",false),"sparse outpost draws migrants from the populous shore")
	run_boats(68)
	var arrived=0
	for p in s.people:
		if s._cell(p)==W:arrived+=1
	check(s.navy.resettled==5 and arrived==8 and s.people.size()==20,"domestic migrants keep citizenship and head count")
	check(s.navy.stats.settle==0 and s.villages[0].towns==2,"migration does not duplicate an existing settlement")
	fixture()
	launch("war")
	run_boats(21)
	check(s.navy.crossings.war==1 and s.villages[0].wars.has(1) and s.villages[1].wars.has(0),"disembarkation and bilateral war")
	check(s.people.any(func(p):return p.job=="soldier" and s._cell(p)==W and p.target==W-3),"landed troops marching to enemy hub")
	fixture()
	launch("trade")
	run_boats(2)
	s.apply("raise",E-3,0)
	run_boats()
	check(s.navy.stats.trade==0 and s.villages[0].food==25 and s.villages[1].food==25,"new barrier interrupts trade and returns cargo")
	fixture()
	launch("explore")
	run_boats(4)
	s.apply("bolt",E,0)
	s.step(2.)
	check(s.navy.ships.is_empty() and s.people.all(func(p):return p.get("aboard",0)==0),"destroyed port does not strand invisible passengers")
	print("failures ",fails)
	quit(fails)
