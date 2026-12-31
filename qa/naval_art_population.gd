extends SceneTree
const G = preload("res://globe.gd")

func _initialize(): call_deferred("_run")

func _run():
	var sim:Dictionary = {
		"SIZE":1024,"ROWS":512,"seed_value":17,"geo":{},"_fields":{},"_carry":0.0,"elapsed":0.5,
		"objects":PackedInt32Array(),"owners":PackedInt32Array(),"elevation":PackedInt32Array(),
		"dirty_cells":PackedInt32Array([-1]),"animals":[],"people":[],"villages":[],
		"navy":{"ships":[],"ports":{}}
	}
	G.configure(sim.SIZE)
	sim.elevation.resize(524288)
	sim.elevation.fill(2)
	sim.objects.resize(524288)
	sim.owners.resize(524288)
	sim.owners.fill(-1)
	var cam := preload("res://orbit.gd").new()
	var m := preload("res://models.gd").new()
	root.add_child(m)
	root.add_child(cam)
	var rng := RandomNumberGenerator.new()
	rng.seed=48217
	for n in 180:
		var o:=Vector2(rng.randf_range(0,1024),rng.randf_range(0,512))
		sim.villages.append({"center":int(o.y)*1024+int(o.x),"color":Color.from_hsv(fposmod(n*0.611,1.0),0.716,0.957),"leader_id":n*70+1})
		for j in 70:
			var id:=n*70+j+1
			sim.people.append({"id":id,"clan":n,"x":fposmod(o.x+rng.randf_range(-5,5),1024),"z":clampf(o.y+rng.randf_range(-5,5),0,511),"job":["walk","soldier","mission","tree"][id%4],"cargo":id%3,"age":115,"target":0,"aboard":int(j==1)})
	print("Population ",sim.people.size())
	var center:=Vector2(G.MID_X,G.MID_Z)
	m.set_view(center,16)
	m.rebuild(sim)
	cam.configure()
	for mode in 2:
		if mode==1:
			for person in sim.people:
				person.x=center.x+rng.randf_range(-22,22)
				person.z=center.y+rng.randf_range(-20,20)
			sim.people[100].x=center.x
			sim.people[100].z=center.y
			m.tracked_id=101
		for d in [16.0,56.0,111.0,480.0]:
			cam.distance=d
			cam.focus=center
			cam.orient()
			m.set_view(center,d)
			m.set_far(d>47)
			var times=[]
			for j in 48:
				sim.elapsed+=0.016
				var tick := Time.get_ticks_usec()
				m.animate(sim,0.016)
				times.append(Time.get_ticks_usec()-tick)
				if j%6==0 and DisplayServer.get_name()!="headless": await process_frame
			times.sort()
			print("clustered=",mode," d=",d," detailed ",m._batches[m.PERSON].visible_instance_count + m._batches[m.PERSON+1].visible_instance_count, " crowd ",m._batches[m.WALKER].visible_instance_count," median ",times[24]*0.001,"ms p95 ",times[45]*0.001,"ms max ",times.back()*0.001,"ms")
			assert(m._visible.size()<=576)
			if mode and d<200:
				assert(m._poses.has(101))
				for data in m._visible: assert(data.aboard==0)
			if d>210: assert(m._poses.is_empty())
	quit()
