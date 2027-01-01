extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app=preload("res://main.tscn").instantiate()
	app.params.width=512
	root.add_child(app)
	app.save_path="res://../build/"+OS.get_cmdline_user_args()[0]+"/Ximu.sav"
	app.load_game()
	app.save_path="user://qa-urban-speed.sav"
	var focus:Vector2=app.cam.focus
	var hub:=roundi(focus.y)*1024+roundi(focus.x)
	var c:Dictionary=app.sim.urban.sites[hub]
	print("loaded ",app.sim.SIZE," people=",app.sim.people.size()," urban=",c.pop," houses=",c.houses+c.infill)
	for distance in [16.,7.]:
		app.speed=0.
		app.cam.focus=focus
		app.cam.target=focus
		app.cam.distance=distance
		app.cam.goal=distance
		app.cam.orient()
		for i in 55:await process_frame
		app.command("5x")
		for i in 45:await process_frame
		var start:=Time.get_ticks_usec()
		var prev:=start
		var ticks:int=app.sim._ticks
		var times:=PackedFloat32Array()
		while prev-start<10000000:
			app.cam.focus.x=focus.x+1.8*sin((prev-start)*.0000014)
			app.cam.target=app.cam.focus
			await process_frame
			var now:=Time.get_ticks_usec()
			times.append((now-prev)*.001)
			prev=now
		var seconds:float=(prev-start)*.000001
		sorted_report(times,distance,(app.sim._ticks-ticks)*.1/seconds,seconds)
	app.finish()

func sorted_report(times:PackedFloat32Array,distance:float,rate:float,seconds:float):
	times.sort()
	print("distance=%.1f fps=%.1f p95=%.2f rate=%.3f"%[distance,times.size()/seconds,times[times.size()*95/100],rate])
