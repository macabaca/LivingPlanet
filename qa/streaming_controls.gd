extends SceneTree
var app
var failed:=0
func _initialize():call_deferred("run")
func check(value:bool,key:String):
	if not value:
		failed+=1
		printerr("FAIL ",key)
	else:print("OK ",key)

func settle():
	for n in 800:
		await process_frame
		if not app.build_thread and not app.generated.is_empty() and app.creator.previews.is_stopped():return
	check(false,"generator timeout")

func camera(position:Vector2,distance:float):
	app.cam.focus=position
	app.cam.target=position
	app.cam.distance=distance
	app.cam.goal=distance
	app.cam.orient()
	app.sync_view(0.)
	for i in 130:
		await process_frame
		if not app.models._view_dirty and app.models._queue_position==app.models._sector_queue.size() and i>6:break
	var m=app.models
	check(m._queue_position==m._sector_queue.size(),"models streamed without starvation")
	if distance>285:
		check(m._loaded.is_empty() and m._occupied.is_empty(),"orbit releases local sectors")
		return
	var covered:=0
	for j in m._zones.size():
		if m._zones[j].dot(m._normal)>=cos((distance*.6+9.)/app.G.R):
			covered+=1
			if not m._loaded.has(j):check(false,"missing sector %d"%j)
	check(covered>0,"focus covered")

func run():
	app=load("res://main.tscn").instantiate()
	app.params.width=1024
	app.save_path="user://qa-stream-%d.sav"%Time.get_ticks_usec()
	root.add_child(app)
	for i in 8:await process_frame
	app.creator._set_width(2048)
	app.creator._preview()
	for i in 20:await process_frame
	check(app.creator.progress_track.visible,"generation progress")
	app.creator.values.seed=705
	app.creator._set_width(1024)
	app.creator._preview()
	app.creator.start_button.pressed.emit()
	await settle()
	check(not app.previewing and not app.creator.visible and app.sim.seed_value==705 and app.sim.SIZE==1024,"start applies only latest parameters")
	app.speed=0.
	await camera(Vector2(1.,252.),22.)
	await camera(Vector2(1023.,253.),82.)
	await camera(Vector2(860.,2.),17.)
	await camera(Vector2(1.,507.),22.)
	await camera(Vector2(512.,220.),app.cam.HOME)
	var saved=app.sim
	app.command("creator")
	for i in 5:await process_frame
	app.creator._set_width(4096)
	app.creator._preview()
	for i in 9:await process_frame
	app.generator_action("cancel",{})
	check(not app.previewing and app.sim==saved and not app.build_thread,"cancel returns to original simulation")
	print("Controls failures ",failed)
	if failed:quit(failed)
	else:app.finish()
