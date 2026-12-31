extends SceneTree
var app
func _initialize():call_deferred("run")
func snap(title:String):
	for i in 5:await process_frame
	root.get_texture().get_image().save_png("res://../qa/sea_"+title+".png")
func run():
	app=load("res://main.tscn").instantiate()
	app.params.width=256
	app.save_path="user://maritime-qa-%d.sav"%Time.get_ticks_usec()
	root.add_child(app)
	while app.build_thread or app.generated.is_empty():await process_frame
	app.creator.values.people=96
	app.creator._sync()
	app.creator._preview()
	while app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.speed=0.
	app.hud.cue=""
	var s=app.sim
	var seen={}
	for i in 700:
		s.step(1.)
		if i%5==4:app.sample()
		if i%20==19:
			app.sync_view(0.)
			app.refresh()
			await process_frame
		for sh in s.navy.ships:
			if not sh.overseas or sh.boarding or sh.returning or seen.has(sh.kind) or sh.leg<2 or sh.dx==0:continue
			seen[sh.kind]=true
			app.sync_view(.01)
			app.refresh()
			app.command("ship%d"%sh.id)
			app.cam.focus=app.cam.target
			app.cam.tilt=.86
			app.cam.goal=13.
			app.cam.distance=13.
			app.cam.orient()
			await create_timer(.3).timeout
			print("found ",sh.kind," ",s.elapsed," #",sh.id)
			await snap(sh.kind)
			app.stop_tracking()
			var point=app.cam.unproject_position(app.ship_pos(sh))
			app.inspect(point)
			print("picked boat ",app.follow_id==app.SHIP_ID-sh.id)
			app.stop_tracking()
	app.sync_view(.01)
	app.refresh()
	app.command("fleet")
	await snap("log")
	app.command("resume")
	app.command("save")
	var old=s.dump()
	s.step(5.)
	app.command("load")
	print("F5/F9 navy save ",old==app.sim.dump())
	DirAccess.remove_absolute(app.save_path)
	print("trips ",s.navy.stats," crossings ",s.navy.crossings)
	app.finish()
