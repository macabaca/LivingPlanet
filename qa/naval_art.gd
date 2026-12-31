extends SceneTree
const Globe = preload("res://globe.gd")

func _initialize(): call_deferred("_run")

func _run():
	var sim:Dictionary = {
		"SIZE":256,"ROWS":128,"seed_value":17,"geo":{},"_fields":{},"_carry":0.0,"elapsed":0.5,
		"objects":PackedInt32Array(),"owners":PackedInt32Array(),"elevation":PackedInt32Array(),
		"dirty_cells":PackedInt32Array([-1]),"animals":[],"people":[],"villages":[],
		"navy":{"ships":[],"ports":{}}
	}
	Globe.configure(sim.SIZE)
	for i in 32768:
		var z:=i>>8
		var x:=i%256
		var h:=1 if z==61 else (2 if z<61 else (0 if z<63 else -1))
		if x<110 or x>142 or z<52:h=-2
		sim.elevation.append(h)
		sim.objects.append(1 if h==2 and z<60 and i%3==1 else 0)
		sim.owners.append(-1)
	for j in 4:
		var center:=123+3*j+61*256
		sim.villages.append({"center":center,"color":[Color("f25d4a"),Color("357ce5"),Color("25ad77"),Color("d14197")][j]})
		sim.navy.ports[center]={"clan":j,"water":center+256}
		sim.navy.ships.append({"id":j+5,"x":123.0+3.0*j,"z":64.21+0.13*j,"dx":[-0.862,0.43,-0.71,-0.81][j],"dz":0.67,"kind":["explore","trade","settle","war"][j],"clan":j})
		sim.people.append({"id":j+1,"x":123+3*j,"z":61,"clan":j,"age":80,"job":"walk","cargo":j%3,"aboard":j})
	var land := preload("res://island.gd").new()
	var m := preload("res://models.gd").new()
	var cam := preload("res://orbit.gd").new()
	for node in [m,land,cam]: root.add_child(node)
	land.build(sim)
	cam.configure()
	cam.focus=Vector2(127.5,63.37)
	cam.distance=12.51
	cam.tilt=0.795
	cam.orient()
	m.set_view(cam.focus,cam.distance)
	m.rebuild(sim)
	m.animate(sim,0.02)
	assert(m._poses.size()==1)
	assert(m._hulls.size()==4)
	for j in 4:
		assert(m._batches[m.BOAT+j].visible_instance_count==1)
		assert(m.ship_position(j+5).length()>Globe.R)
	assert(m._batches[m.PIER].visible_instance_count==4)
	if DisplayServer.get_name()!="headless":
		for j in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../qa/naval_art.png")
	m.set_far(true)
	m.set_view(Vector2.ZERO,112)
	sim.navy.ships[0].x=0.13
	sim.elapsed+=1.0
	m.animate(sim,0.1)
	sim.navy.ships[0].x=255.91
	sim.elapsed+=0.1
	m.animate(sim,0.1)
	assert(absf(m._hulls[5].point.x)<0.23)
	sim.navy.ships.clear()
	sim.elapsed+=0.1
	m.animate(sim,0.1)
	assert(m._hulls.is_empty())
	print("Fleet tests passed. Crew hidden, four ship classes and ports, seam crossings, culling.")
	quit()
