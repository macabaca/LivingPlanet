extends SceneTree

const Sim=preload("res://sim.gd")
var errors:=0

class Cancelled:
	extends RefCounted
	func generate(_seed:int,_settings:Dictionary) -> Dictionary: return {}

func check(ok:bool,label:String) -> void:
	print("OK " if ok else "FAIL ",label)
	if not ok: errors+=1

func _init() -> void:
	var s=Sim.new()
	s.new_world(22,true,false,{"width":128},Cancelled.new())
	check(s.geo.is_empty() and s.people.is_empty(),"cancelled generator exits before seeding")
	s.new_ocean(71,{"width":128})
	s.elevation.fill(2)
	s.terrain_rev+=1
	s.navy.prepare(s)
	var here:=32*128+27
	s._found(0,here,[])
	s._spawn(0,here)
	s._set_object(here,7,0)
	s._rebuild_claims()
	# Add an outlying field after the founding boundary. A subsequent
	# capital is closer but cannot retroactively seize this occupied plot.
	s._set_object(here+5,3,0)
	s._found(1,here+9,[])
	s._spawn(1,here+9)
	s._set_object(here+9,7,1)
	s._rebuild_claims()
	check(s.territory[here+5]==0,"new building protects disputed territory")
	var other=Sim.new()
	other.restore(s.dump(false))
	check(other.territory==s.territory and s.capacity(0)==other.capacity(0),"claims and economy restored exactly")
	other.people.front().age+=10
	check(s.people.front().age!=other.people.front().age,"default restore isolates nested actor state")
	var archive:Dictionary=s.dump()
	other.restore(archive,false)
	check(is_same(archive.people,other.people) and not is_same(archive.people,s.people),"streaming restore takes ownership")
	check(is_same(s.people,s.dump(false).people),"streaming dump views live state")
	s._set_object(here+1,1)
	check(s._woodlots[s._bin(here+1)].has(here+1),"compact woodlot records a tree")
	s._set_object(here+1,0)
	check(not s._woodlots[s._bin(here+1)].has(here+1),"harvest clears woodlot index")
	s.elevation[here+1]=0
	s.terrain_rev+=1
	var p:Dictionary=s.people.front()
	check(s._path(p,"walk",here+2) and p.route.size()==4 and not p.route.has(here+1),"queue back links detour around water")
	s.new_ocean(72,{"width":128})
	s.elevation.fill(2)
	s._spawn(-1,32*128+127)
	p=s.people.front()
	p.route=[32*128+2,32*128+1,32*128]
	p.active=true
	p.wait=0
	s._ticks=8
	s.actor_batch.run(s,0,1,false)
	check(absf(p.x-0.6)<0.0001 and p.route.size()==2,"long tick carries motion across the longitude seam")
	s._ticks=16
	s.actor_batch.run(s,0,1,false)
	check(p.x==2 and p.route.is_empty() and p.wait>0,"long tick consumes multiple waypoints once")
	print("contract errors ",errors)
	quit(errors)
