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

func signature():
	var result:={}
	var data:Dictionary=app.sim.dump(false)
	for name in data:result[name]=hash(data[name])
	result.map=hash(app.sim.territory)
	return result

func verify_archive() -> bool:
	app.speed=0.
	stage("save")
	var begin:=Time.get_ticks_msec()
	app.save_game()
	if not FileAccess.file_exists(app.save_path):return false
	var reader:=FileAccess.open(app.save_path,FileAccess.READ)
	print("save_ms=",Time.get_ticks_msec()-begin," save_MiB=",reader.get_length()/1048576.)
	reader.close()
	var expected:Dictionary=signature()
	var prior:PackedInt32Array=app.sim.territory.duplicate()
	app.sim.step(.5)
	stage("restore")
	begin=Time.get_ticks_msec()
	app.load_game()
	print("load_ms=",Time.get_ticks_msec()-begin)
	var observed:Dictionary=signature()
	for key in expected:
		if expected[key]!=observed[key]:printerr("FAIL different ",key)
	if expected.map!=observed.map:
		var changed:=0
		for i in prior.size():
			if prior[i]!=app.sim.territory[i]:
				if changed<4:print("land mismatch ",i," ",prior[i]," -> ",app.sim.territory[i]," object ",app.sim.objects[i])
				changed+=1
		print("land differences ",changed)
	DirAccess.remove_absolute(app.save_path)
	print("roundtrip=",expected==observed)
	return expected==observed

func go():
	var args=OS.get_cmdline_user_args()
	app=load("res://main.tscn").instantiate()
	app.params.width=int(args[0])
	app.params.people=int(args[1])
	app.params.seed=53201
	app.save_path="user://benchmark-%d.sav"%Time.get_ticks_usec()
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
		app.speed=0.
		stage("grow")
		for i in range(0,int(args[2]),10):
			app.sim.step(mini(10,int(args[2])-i))
			if i%60==0:print("growing elapsed=",app.sim.elapsed," people=",app.sim.people.size())
			app.sync_view(0.)
			await process_frame
		app.cam.focus=app.origin_cell()
		app.cam.target=app.cam.focus
		var count:=0
		var residents:=0
		var overload:=0
		var largest:=0
		for k in app.sim.villages.size():
			var village:Dictionary=app.sim.villages[k]
			if village.pop==0:continue
			count+=1
			largest=maxi(largest,village.pop)
			if app.sim.capacity(k).overload>0:overload+=1
			residents+=village.pop
		print("live=",count," settled=",residents," largest=",largest," over_capacity=",overload," ships=",app.sim.navy.ships.size())
		await measure("populated",app.cam.HOME,1.)
	await measure("street",20.,1.)
	await measure("fast",app.cam.HOME,5.)
	print("actor_batches=",app.sim.actor_batch.parallel_batches," max_shards=",app.sim.actor_batch.max_slices)
	if "roundtrip" in args:
		if not verify_archive():
			printerr("FAIL save integrity")
			quit(1)
			return
	stage("done")
	app.speed=0.
	app.finish()
