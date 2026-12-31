extends SceneTree

class PlanTimer:
	extends "res://actor_batch.gd"
	func run(s,last:int,stride:int,parallel:bool) -> void:
		var t:=Time.get_ticks_usec()
		super(s,last,stride,parallel)
		s.note("all actors",t)
	func _plan(slice:int,s,last:int,stride:int,count:int,outputs:Array) -> void:
		var t:=Time.get_ticks_usec()
		super(slice,s,last,stride,count,outputs)
		s.note("planning",t)

class Profile:
	extends "res://sim.gd"
	var totals:={}
	func note(label:String,begin:int) -> void:
		totals[label]=totals.get(label,0)+Time.get_ticks_usec()-begin
	func _worker_tick(p:Dictionary,ticks:int=1) -> void:
		var start:=Time.get_ticks_usec()
		super(p,ticks)
		note("actors",start)
	func _choose_job(p:Dictionary,home:int=-1,field:int=-2) -> void:
		var start:=Time.get_ticks_usec()
		super(p,home,field)
		note("jobs",start)
	func _forage(p:Dictionary,goal:int=-1) -> void:
		var start:=Time.get_ticks_usec()
		super(p,goal)
		note("forage",start)
	func _path(p:Dictionary,job:String,goal:int=-1,direct_only:bool=false) -> bool:
		var start:=Time.get_ticks_usec()
		var result:=super(p,job,goal,direct_only)
		note("route "+job,start)
		return result
	func _local_field(k:int,at:int,v:Dictionary) -> int:
		var start:=Time.get_ticks_usec()
		var result:=super(k,at,v)
		note("field",start)
		return result
	func _build_work(p:Dictionary,v:Dictionary,home:int=-1) -> bool:
		var start:=Time.get_ticks_usec()
		var result:=super(p,v,home)
		note("build",start)
		return result
	func _settlement_tick() -> void:
		var start:=Time.get_ticks_usec()
		super()
		note("economy",start)
	func _encounters() -> void:
		var start:=Time.get_ticks_usec()
		super()
		note("encounters",start)
	func _rebuild_claims() -> void:
		var start:=Time.get_ticks_usec()
		super()
		note("border",start)

func _init():
	var s=Profile.new()
	s.actor_batch=PlanTimer.new()
	s.parallel_enabled=false # Counters are deliberately single-threaded.
	s.new_world(53201,true,false,{"width":512,"people":1536})
	for j in 6:
		var start:=Time.get_ticks_usec()
		s.step(30.)
		s.note("total",start)
		print("seconds ",s.elapsed," population ",s.people.size()," countries ",s.villages.size()," us ",s.totals)
		s.totals.clear()
	quit()
