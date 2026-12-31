extends SceneTree
const Sim=preload("res://sim.gd")
var failed:=0
func check(ok:bool,name:String):
	print("ok " if ok else "FAIL ",name)
	if not ok:failed+=1
func _init():
	var s=Sim.new()
	s.new_ocean(812,{"width":128})
	var y:=32*128
	for dz in range(-5,6):
		for x in range(2,38):
			if x!=19 and x!=20: s.elevation[y+dz*128+x]=3
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,y+8,[])
	s._set_object(y+8,7,0)
	s._set_object(y+22,7,0)
	s._set_object(y+5,4,0)
	s._set_object(y+25,4,0)
	var v=s.villages[0]
	v.food=55
	s._spawn(0,y+18,200)
	s._spawn(0,y+23,240)
	s._rebuild_claims()
	check(s._nearest(0,y+18)==y+8,"same island takes precedence")
	check(s._nearest(0,y+20)==y+22,"ship at sea has fallback")
	for i in 14:s._population.births(s,0,v)
	check(v.pop==2,"adults separated by sea")
	s.people[1].x=17
	s._population.births(s,0,v)
	check(v.pop==3 and s._cell(s.people.back())==y+8,"local newborn stays on parents' island")
	var clone=Sim.new()
	clone.restore(bytes_to_var(var_to_bytes(s.dump())))
	check(clone.geo.is_empty() and clone._nearest(0,y+18)==y+8,"manual islands survive loading")
	s.apply("raise",y+19,0)
	s.apply("raise",y+20,0)
	s.navy.prepare(s)
	check(s._nearest(0,y+18)==y+22,"land bridge changes home")
	print("island failures ",failed)
	quit(failed)
