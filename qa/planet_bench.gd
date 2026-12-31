extends SceneTree
## Godot --path game --script ../qa/planet_bench.gd -- width initial_people warmup_seconds sample_seconds
var app
var seconds=5
var started:int
var wall:int
var label=""
func _initialize():
	call_deferred("go")

func stage(key:String):
	label=key
	wall=Time.get_ticks_msec()
	print("phase=",key," wall_ms=",wall-started)

func measure(key:String,distance:float,rate:float):
	app.cam.goal=distance
	app.cam.distance=distance
	app.cam.anchored=false
	app.cam.orient()
	app.speed=rate
	for i in 18:await process_frame
	stage(key)
	var sim_start=app.sim.elapsed
	var times=PackedFloat32Array()
	var prev=Time.get_ticks_usec()
	var t0=prev
	while Time.get_ticks_usec()-t0<seconds*1000000:
		app.cam.focus.x=wrapf(app.cam.focus.x+.045,0.,float(app.sim.SIZE))
		app.cam.target=app.cam.focus
		app.cam.orient()
		await process_frame
		var t=Time.get_ticks_usec()
		times.append((t-prev)/1000.)
		prev=t
	var duration=(prev-t0)/1000000.
	times.sort()
	print("result=",key," fps=%.1f p95_ms=%.1f max_ms=%.1f sim=%.2fx"%[times.size()/duration,times[floori(times.size()*.95)],times[-1],(app.sim.elapsed-sim_start)/duration]," people=",app.sim.people.size()," countries=",app.sim.villages.size()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," video_MiB=",roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.))
	if OS.get_cmdline_user_args().has("shots"):
		root.get_texture().get_image().save_png("res://../qa/test%d_%s.png"%[app.sim.SIZE,key])

func go():
	var args=OS.get_cmdline_user_args()
	app=load("res://main.tscn").instantiate()
	app.params.width=int(args[0])
	app.params.people=int(args[1])
	app.params.seed=53201
	app.save_path="user://benchmark-empty.sav"
	seconds=int(args[3])
	started=Time.get_ticks_msec()
	stage("generate")
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	print("loaded_ms=",Time.get_ticks_msec()-started," seed=",app.sim.seed_value," width=",app.sim.SIZE," people=",app.sim.people.size()," resolution=",root.size)
	if OS.get_cmdline_user_args().has("shots"):root.get_texture().get_image().save_png("res://../qa/test%d_start.png"%app.sim.SIZE)
	app.creator.start_button.pressed.emit()
	app.speed=0.
	await measure("open",app.cam.HOME,1.)
	if int(args[2])>0:
		stage("grow")
		for i in range(0,int(args[2]),10):
			app.sim.step(10.)
			app.sync_view(0.)
			await process_frame
		app.cam.focus=app.origin_cell()
		app.cam.target=app.cam.focus
		await measure("populated",app.cam.HOME,1.)
	await measure("street",20.,1.)
	await measure("fast",app.cam.HOME,5.)
	stage("done")
	app.speed=0.
	quit()
