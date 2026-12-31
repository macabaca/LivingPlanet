extends SceneTree
var app
var failures=0
func _initialize(): call_deferred("exercise")
func check(passed,label):
	if not passed:
		printerr("FAILED ",label)
		failures+=1
	else: print("OK ",label)
func snap(name):
	for j in 5: await process_frame
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("res://../qa/"+name+".png")
func wait_for_build():
	for n in 2000:
		await process_frame
		if not app.generated.is_empty() and not app.build_thread: return
	printerr("timeout")
	quit(2)
func exercise():
	app=load("res://main.tscn").instantiate()
	app.params.width=256
	app.save_path="user://QA-%d.sav"%Time.get_ticks_msec()
	root.add_child(app)
	await wait_for_build()
	for w in [256,128,512,1024,2048]:
		if not app.previewing: app.command("creator")
		var now=Time.get_ticks_msec()
		app.creator.values.seed=42
		app.creator._set_width(w)
		app.creator._preview()
		await wait_for_build()
		var sim=app.sim
		print("WIDTH ",w," generate+mesh+upload(ms) ",Time.get_ticks_msec()-now," population ",sim.people.size())
		check(sim.SIZE==w and sim.ROWS==w/2 and sim.villages.is_empty() and sim.people.all(func(p): return p.clan<0),"no state at creation")
		check((app.land.builder.tiled and app.land.sea.mesh!=null and app.land.climate_tex!=null) or app.land.blocks.any(func(b):return b.mesh.get_surface_count()>0),"terrain uploaded")
		await snap("world_%d"%w)
		app.creator.start_button.pressed.emit()
		await wait_for_build()
		app.speed=0.
		check(not app.previewing,"entered")
		for n in 12:
			sim.step(5.)
			app.sample()
		app.refresh()
		app.sync_view(0.)
		await snap("states_%d"%w)
		print("formed ",sim.villages.size()," states")
		check(not sim.villages.is_empty(),"natural formation")
		app.command("village0")
		await create_timer(.91).timeout
		check(app.cam.delta_coord(app.cam.focus,app.G.at(sim.villages[0].center)).length()<.2,"camera")
		await snap("capital_%d"%w)
		if w>=1024:
			check(not app.land.resident.is_empty(),"local tile load")
		app.command("save")
		var old=sim.dump()
		app.tool="lower"
		app.radius=1
		app.paint(sim.villages[0].center)
		app.command("load")
		check(app.sim.dump()==old,"restore")
		if w==128:
			var site=app.sim.villages[0].center
			app.tool="lower"
			app.paint(site)
			check(app.runoff_timer>0.,"edited terrain queues runoff")
			app.refresh_water()
			app.tool="raise"
			app.paint(site)
			app.command("save")
			check(not app.water_job and app.runoff_timer<=0. and app.water_stamp==app.sim.terrain_rev,"save waits for latest river calculation")
			var updated=app.sim.dump()
			app.command("load")
			check(app.sim.dump()==updated,"edited world restore")
			app.tool="lower"
			app.paint(site)
			app.command("creator")
			check(not app.water_job and app.runoff_timer<=0.,"open generator immediately after edit")
			app.generator_action("cancel",{})
			check(not app.previewing and app.sim.SIZE==128,"return to edited planet")
		for n in 8:await process_frame
	DirAccess.remove_absolute(app.save_path)
	if FileAccess.file_exists("res://../qa/v1/sample.sav"):
		app.save_path="res://../qa/v1/sample.sav"
		app.command("load")
		check(app.sim.people.size()==30 and app.sim.villages.size()==2 and app.sim.SIZE==256,"old archive")
		app.sim.step(28.)
		app.sync_view(0.)
		await snap("legacy")
	print("FAILURES ",failures)
	app.music.stop()
	app.sfx.stop()
	await create_timer(.35).timeout
	quit(failures)
