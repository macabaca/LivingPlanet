extends SceneTree
var errors:=0
func check(value:bool,why:String):
	if not value:
		printerr(why)
		errors+=1

func _init():
	var sim=preload("res://sim.gd").new()
	sim.new_ocean(273,{"width":128})
	sim.elevation.fill(2)
	var from:=32*128+118
	var goal:=32*128+14
	var scout:={"x":118.0,"z":32.0,"route":[]}
	# A raised wall with a gap forces a detour across the antimeridian.
	for z in range(18,44): sim.elevation[z*128+126]=7
	sim.terrain_rev+=1
	sim.navy.prepare(sim)
	for job in ["trade","mission","soldier"]:
		check(sim._path(scout,job,goal),"unreachable detour for "+job)
		var here:=from
		while not scout.route.is_empty():
			var step:int=scout.route.pop_back()
			check(sim._edge(here,step) and sim._distance_sq(here,step)==1,"invalid edge")
			here=step
		check(here==goal,"wrong destination")
	for neighbor in sim._neighbors(goal):sim.elevation[neighbor]=7
	sim.terrain_rev+=1
	sim.navy.prepare(sim)
	check(not sim._path(scout,"trade",goal),"cliff cannot be crossed")
	# All workers see the same ripe field. Only one can reserve it.
	sim._found(0,from,[])
	sim._set_object(from,7,0)
	sim._set_object(from+2,3,0)
	sim.villages[0].food=120
	sim.villages[0].wood=20
	sim.villages[0].next_restock=100.
	for i in 3000:
		sim._spawn(0,from,151)
		sim.people.back().wait=0
	sim._rebuild_claims()
	sim._ticks=5
	sim.actor_batch.run(sim,sim.people.size()-1,1,true)
	var farmers:=0
	for p in sim.people:
		if p.job=="farm":
			check(p.active and sim._reserved.get(from+2)==p.id,"stale farm owner")
			farmers+=1
	check(farmers==1,"more than one reservation")
	print("route and reservation errors ",errors)
	quit(errors)
