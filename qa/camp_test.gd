extends SceneTree
const G = preload("res://globe.gd")

func _initialize():
	call_deferred("_run")

func _run():
	var sim=preload("res://sim.gd").new()
	var m=preload("res://models.gd").new()
	sim.new_world(4813,true,false,{"width":256,"people":100})
	G.configure(sim.SIZE)
	root.add_child(m)
	m.rebuild(sim)
	m.animate(sim,0.0)
	assert(sim.villages.is_empty())
	var early: Dictionary
	var late: Dictionary
	var center := -1
	var nation := -1
	var rev: int = sim.object_rev
	for t in 500:
		sim.step(0.5)
		if sim.object_rev != rev:
			rev = sim.object_rev
			m.rebuild(sim)
		m.animate(sim,0.5)
		if center < 0 and not m._mills.is_empty():
			center = m._mills.keys().front()
			nation = sim.owners[center]
			early = sim.dump()
			assert(m._cell_mesh[center]==m.CAMP)
			assert(m._batches[m.FLAME].visible_instance_count>0)
			print("Camp at ", sim.elapsed,"s ",sim.describe(center))
		elif center>=0 and m._cell_mesh[center]==m.MILL:
			late=sim.dump()
			assert(m._batches[m.SAILS].visible_instance_count>0)
			print("Mill at ",sim.elapsed,"s ",sim.describe(center))
			break
		elif center>=0 and sim.elapsed==15:
			early=sim.dump()
	assert(not late.is_empty())
	var cam=preload("res://orbit.gd").new()
	var land=preload("res://island.gd").new()
	root.add_child(cam)
	root.add_child(land)
	cam.configure()
	cam.focus=G.at(center)
	cam.distance=9.4
	cam.tilt=0.46
	cam.orient()
	land.build(sim)
	land.streams(sim)
	for i in 2:
		sim.restore(early if i==0 else late)
		m.rebuild(sim)
		for distance in [119.0,7.0]:
			m.set_view(cam.focus,distance)
			m.set_far(distance>40)
			m.animate(sim,0.0)
			assert(m._cell_mesh[center]==(m.CAMP if i==0 else m.MILL))
		if DisplayServer.get_name()!="headless":
			for j in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../qa/camp_%s.png"%i)
	# Destroy all farms while leaving the marker itself untouched.
	for plot in sim.villages[nation].plots.keys():
		sim._set_object(plot,0)
	m.rebuild(sim)
	m.animate(sim,0.0)
	assert(m._cell_mesh[center]==m.CAMP)
	print("Camp/upgrade/save/restore/zoom and farm loss passed.")
	quit()
