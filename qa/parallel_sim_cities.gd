extends SceneTree
const Sim=preload("res://sim.gd")

func towns(count:int):
	var s=Sim.new()
	s.new_ocean(93,{"width":512})
	s.population_limit=count
	s.elevation.fill(2)
	s.terrain_rev+=1
	s.navy.prepare(s)
	# Fully settled, geographically independent mid-game cities with
	# food reserves, ongoing harvests and residents of mixed ages.
	for z in range(8,s.ROWS,16):
		for x in range(8,s.SIZE,16):
			if s.people.size()>=count: break
			var cell:int=z*s.SIZE+x
			var k:int=s.villages.size()
			s._found(k,cell,[])
			var v:Dictionary=s.villages[k]
			v.techs=s.civil.TREE.keys()
			v.research=""
			v.contact=300.
			v.wood=30
			v.food=121
			s._set_object(cell,7,k)
			s._set_object(cell+5,5,k)
			s._set_object(cell-5,6,k)
			for i in 15:
				var dx:=i%5-2
				var dz:=3+i/5
				s._set_object(cell+dx+dz*s.SIZE,4,k)
				s._set_object(cell+dx-dz*s.SIZE,3,k)
			for n in mini(64,count-s.people.size()): s._spawn(k,cell+s._rng.randi_range(-3,3))
			s.civil.elect(s,k,s.members[k].values(),true)
	s._rebuild_claims()
	return s

func measure(s,times:Array):
	for step in 20:
		var t:=Time.get_ticks_usec()
		s.step(0.1)
		times.append(Time.get_ticks_usec()-t)

func _init() -> void:
	var args:=OS.get_cmdline_user_args()
	var count:=int(args[0]) if not args.is_empty() else 16000
	var many=towns(count)
	var warmup:=int(args[1]) if args.size()>1 else 0
	if warmup>0: many.step(float(warmup))
	var one=Sim.new()
	one.restore(many.dump(false))
	one.population_limit=count
	one.parallel_enabled=false
	var a:=[]
	var b:=[]
	for turn in 6:
		if turn%2==0:
			measure(one,a)
			measure(many,b)
		else:
			measure(many,b)
			measure(one,a)
	a.sort()
	b.sort()
	var same:bool=many.dump(false)==one.dump(false) and many.territory==one.territory
	print("population ",many.people.size()," countries ",many.villages.size()," warmup ",warmup," max slices ",many.actor_batch.max_slices," single us p50 ",a[60]," p95 ",a[114]," parallel us p50 ",b[60]," p95 ",b[114]," median speedup %.3f"%(float(a[60])/b[60])," equal ",same)
	quit(0 if same else 1)
