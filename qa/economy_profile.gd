extends SceneTree
const Archive=preload("res://planet_archive.gd")
class Civ:
	extends "res://civilizations.gd"
	var total:={}
	func note(key:String,t:int):
		var dt:=Time.get_ticks_usec()-t
		var record:Vector3i=total.get(key,Vector3i.ZERO)
		total[key]=Vector3i(record.x+dt,record.y+1,maxi(record.z,dt))
	func _connected(s,pair:Vector2i)->bool:
		var t:=Time.get_ticks_usec()
		var ok:=super(s,pair)
		note("connected",t)
		return ok
	func _contact(s,k:int,v:Dictionary):
		var t:=Time.get_ticks_usec()
		super(s,k,v)
		note("contact",t)
	func _levy(s,v:Dictionary,members:Array):
		var t:=Time.get_ticks_usec()
		super(s,v,members)
		note("levy",t)
	func _battle(s,a:int,b:int,force:Array,enemy:Array):
		var t:=Time.get_ticks_usec()
		super(s,a,b,force,enemy)
		note("battle",t)
	func _politics(s,k:int,v:Dictionary,members:Array):
		var t:=Time.get_ticks_usec()
		super(s,k,v,members)
		note("politics",t)
	func _institutions(s,k:int,with_districts:bool)->Dictionary:
		var t:=Time.get_ticks_usec()
		var data:=super(s,k,with_districts)
		note("institutions",t)
		return data
	var profile_times:=[]
	func update(s):
		var start:=Time.get_ticks_usec()
		super(s)
		profile_times.append(Time.get_ticks_usec()-start)
class ProfileNavy:
	extends "res://maritime.gd"
	var profile_times:=[]
	func tick(s):
		var start:=Time.get_ticks_usec()
		super(s)
		profile_times.append(Time.get_ticks_usec()-start)
class Sim:
	extends "res://sim.gd"
	var profile_times:=[]
	func _size_world(opts:Dictionary):
		super(opts)
		navy=ProfileNavy.new()
	func _settlement_tick():
		var start:=Time.get_ticks_usec()
		super()
		profile_times.append(Time.get_ticks_usec()-start)
func summary(label:String,values:Array):
	var total:=0
	for n in values:total+=n
	var where:=values.find(values.max())
	values.sort()
	print(label," mean ",total/values.size()," us p95 ",values[floori(values.size()*.95)]," us max ",values[-1]," at ",where)
func _initialize():
	var args:=OS.get_cmdline_user_args()
	var s=Sim.new()
	if "--small" in args:
		s.new_world(91,true,false,{"width":256,"people":192})
		s.step(220.)
	else:
		var f:=FileAccess.open("res://../qa/fast32.sav",FileAccess.READ)
		if f==null:quit(1);return
		var data=Archive.read(f)
		f.close()
		if data.is_empty():quit(1);return
		s.restore(data.world,false)
	var profile:=Civ.new()
	s.civil=profile
	var plots:=0
	for v in s.villages:plots+=v.farms
	print("people ",s.people.size()," nations ",s.villages.size()," farms ",plots," ports ",s.navy.ports.size()," ships ",s.navy.ships.size())
	var times:=[[],[],[],[],[]]
	var n:=180 if "--small" in args else 120
	var rng:int=s._rng.state
	if "--actual" in args:
		var run:=[]
		s.profile_times.clear()
		s.navy.profile_times.clear()
		for j in n:
			var start:=Time.get_ticks_usec()
			s.step(.1)
			run.append(Time.get_ticks_usec()-start)
		summary("Economy",s.profile_times)
		summary("Politics",s.civil.profile_times)
		summary("Maritime",s.navy.profile_times)
		summary("Whole step",run)
		print(s.civil.total)
		print("people ",s.people.size()," rng ",s._rng.state)
		quit()
		return
	# Isolated subsystem comparison: no worker movement or wildlife steps.
	for i in n:
		s._ticks+=1
		s.elapsed=s._ticks*.1
		var t:=Time.get_ticks_usec()
		s._settlement_tick()
		var a:=Time.get_ticks_usec()
		s.civil.update(s)
		var b:=Time.get_ticks_usec()
		s.navy.tick(s)
		var c:=Time.get_ticks_usec()
		if s._borders_dirty:s._rebuild_claims()
		var d:=Time.get_ticks_usec()
		for j in 5:times[j].append([a-t,b-a,c-b,d-c,d-t][j])
	for i in times.size():summary(["Economy","Politics","Maritime","Borders","All"][i],times[i])
	print(profile.total)
	print("rng ",rng," -> ",s._rng.state," hash cities ",hash(s.villages)," navy ",hash(s.navy.dump())," people ",hash(s.people)," farms ",hash(s._fields))
	quit()
