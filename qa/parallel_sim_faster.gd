extends SceneTree

class Profile:
	extends "res://sim.gd"
	var costs:={}
	var events_count:={}
	func log_timing(key:String,t:int)->void:
		costs[key]=costs.get(key,0)+Time.get_ticks_usec()-t
		events_count[key]=events_count.get(key,0)+1
	func _path(p:Dictionary,job:String,goal:int=-1,direct_only:bool=false) -> bool:
		if direct_only: return super(p,job,goal,true)
		var t:=Time.get_ticks_usec()
		var ok:=super(p,job,goal)
		log_timing("route "+job,t)
		return ok
	func _finish(p:Dictionary)->void:
		var t:=Time.get_ticks_usec()
		super(p)
		log_timing("finish",t)
	func _gather_tree(p:Dictionary,at:int,job:String)->bool:
		var t:=Time.get_ticks_usec()
		var ok:=super(p,at,job)
		log_timing("tree search",t)
		return ok
	func _local_field(k:int,at:int,v:Dictionary)->int:
		if OS.get_thread_caller_id()!=OS.get_main_thread_id():return super(k,at,v)
		var t:=Time.get_ticks_usec()
		var result:=super(k,at,v)
		log_timing("main field",t)
		return result
	func _choose_job(p:Dictionary,home:int=-1,field:int=-2)->void:
		var t:=Time.get_ticks_usec()
		super(p,home,field)
		log_timing("chose "+p.job,t)
	func _build_work(p:Dictionary,v:Dictionary,home:int=-1)->bool:
		var t:=Time.get_ticks_usec()
		var ok:=super(p,v,home)
		log_timing("build",t)
		return ok

class WorkerTimer:
	extends "res://actor_batch.gd"
	var slots:=[]
	var durations:=[]
	var plans:=[]
	var commits:=[]
	var queued:=[]
	func _init():
		slots.resize(64)
	func run(s,last:int,stride:int,parallel:bool) -> void:
		var start:=Time.get_ticks_usec()
		super(s,last,stride,parallel)
		var finish:=Time.get_ticks_usec()
		var barrier:=start
		var count:=0
		for item in slots:
			if item==null: continue
			barrier=maxi(item[0],barrier)
			count+=item[1]
		durations.append(finish-start)
		plans.append(barrier-start)
		commits.append(finish-barrier)
		queued.append(count)
	func _plan(slice:int,s,last:int,stride:int,count:int,outputs:Array) -> void:
		super(slice,s,last,stride,count,outputs)
		slots[slice]=[Time.get_ticks_usec(),outputs[slice].size()]

func report(label:String,values:Array):
	values.sort()
	var total:=0
	for value in values: total+=value
	print(label," mean ",total/values.size()," p50 ",values[values.size()/2]," p95 ",values[values.size()*95/100]," max ",values.back())

func _init() -> void:
	var f=FileAccess.open("res://../qa/fast32.sav",FileAccess.READ)
	if not f:
		print("Provide the optional 32k benchmark archive in qa/fast32.sav")
		quit()
		return
	var data=preload("res://planet_archive.gd").read(f)
	f.close()
	var args=OS.get_cmdline_user_args()
	var s=Profile.new() if "profile" in args else preload("res://sim.gd").new()
	s.restore(data.world,false)
	s.population_limit=32000
	var timer=WorkerTimer.new()
	if args.size()>0:
		timer.cores=clampi(int(args[0]),1,64)
		s.parallel_enabled=timer.cores>1
	s.actor_batch=timer
	var totals:=[]
	for n in (int(args[1]) if args.size()>1 else 100):
		var start:=Time.get_ticks_usec()
		s.step(.1)
		totals.append(Time.get_ticks_usec()-start)
	print("world ",s.SIZE," people ",s.people.size()," countries ",s.villages.size()," cores ",timer.cores," r_state ",s._rng.state)
	report("plans us",timer.plans)
	report("queued people",timer.queued)
	report("commits us",timer.commits)
	report("actors us",timer.durations)
	report("whole step us",totals)
	if s is Profile:
		print(s.costs)
		print(s.events_count)
	if "audit" in args:
		var digest:={}
		var state:Dictionary=s.dump(false)
		for key in state:
			if key in ["geo","elevation","settings"]: continue
			digest[key]=hash(state[key])
		digest.territory=hash(s.territory)
		print("digest ",digest)
	quit()
