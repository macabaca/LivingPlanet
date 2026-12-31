extends SceneTree
## Run with -- [width] [people] [seconds] [seed]. No grants of territory or food.
const Sim=preload("res://sim.gd")
var bad:=0
func check(ok:bool,what:String):
	if not ok:
		bad+=1
		if bad<12:printerr("FAIL ",what)

func audit(world):
	var total:=0
	var living:=0
	var overload:=0
	var biggest:=0
	for k in world.villages.size():
		var v:Dictionary=world.villages[k]
		total+=v.pop
		check(v.pop==world.members[k].size(),"membership")
		if v.pop==0:continue
		living+=1
		biggest=maxi(biggest,v.pop)
		var budget:Dictionary=world.capacity(k)
		check(budget.limit==mini(budget.land,mini(budget.housing,budget.food)),"carrying capacity")
		check(budget.overload==maxi(0,v.pop-budget.limit),"overload")
		if budget.overload>0:overload+=1
		for hub in v.hubs:
			check(world.territory[hub]==k,"capital ownership")
	for actor in world.people:
		if actor.clan<0:total+=1
		else:check(world.members[actor.clan].has(actor.id),"unknown citizen")
	check(total==world.people.size() and total<=world.population_limit,"planet census")
	print("time=",world.elapsed," population=",total," states=",living," overloaded=",overload," largest=",biggest," ships=",world.navy.ships.size()," failed=",bad)

func _initialize():
	var args:=OS.get_cmdline_user_args()
	var w:=int(args[0]) if args.size()>0 else 4096
	var n:=int(args[1]) if args.size()>1 else 8192
	var duration:=int(args[2]) if args.size()>2 else 320
	var world_seed:=int(args[3]) if args.size()>3 else 53201
	var s=Sim.new()
	var start=Time.get_ticks_msec()
	var job=preload("res://geography.gd").new()
	s.new_world(world_seed,true,false,{"width":w,"people":n},job)
	check(s.SIZE==w and s.CELLS==w*(w>>1),"size")
	check(s.people.size()==n and s.villages.is_empty(),"independent founders")
	check(s.navy.atlas.land.size()==s.CELLS,"atlas")
	print("loaded_ms=",Time.get_ticks_msec()-start," width=",s.SIZE," cells=",s.CELLS," budget=",s.population_limit," engine_peak_MiB=",roundi(OS.get_static_memory_peak_usage()/1048576.))
	audit(s)
	for i in range(0,duration,20):
		var step_time:=Time.get_ticks_msec()
		var samples:=PackedInt32Array()
		for j in mini(20,duration-i)*10:
			var t:=Time.get_ticks_usec()
			s.step(.1)
			samples.append(Time.get_ticks_usec()-t)
		samples.sort()
		print("cpu_wall_ms=",Time.get_ticks_msec()-step_time," median_us=",samples[samples.size()/2]," p95_us=",samples[floori(samples.size()*.95)]," engine_peak_MiB=",roundi(OS.get_static_memory_peak_usage()/1048576.))
		audit(s)
		if bad:break
	print("elapsed_ms=",Time.get_ticks_msec()-start," audits_failed=",bad)
	quit(bad)
