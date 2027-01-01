extends Node
## Run with -- make to create a populated planet, or -- 15 to time both views.
const Sim=preload("res://sim.gd")
const Archive=preload("res://planet_archive.gd")
var fixture:="res://../qa/fast32.sav"
var app

func _ready():
	if not OS.has_feature("editor"):
		fixture=OS.get_executable_path().get_base_dir().path_join("../../fast32.sav").simplify_path()
	call_deferred("run")

func generate():
	var s=Sim.new()
	s.new_world(53201,true,false,{"width":4096,"people":8192,"wildlife":true})
	s.population_limit=32000
	for b in 29:
		s.step(10.)
		print("elapsed=",s.elapsed," people=",s.people.size()," countries=",s.villages.size())
	var f:=FileAccess.open(fixture,FileAccess.WRITE)
	if not f:return false
	var world={"format":5,"borders":true,"routes":false,"world":s.dump(false),"history":[],"focus":Vector2(2048,1024),"distance":900.,"tilt":.55,"speed":0.}
	var ok=Archive.store(f,world,true)
	f.close()
	return ok

func measure(seconds:int,label:String,distance:float):
	app.speed=0.
	app.cam.goal=distance
	app.cam.distance=distance
	app.cam.focus=app.cam.origin_cell
	app.cam.target=app.cam.focus
	app.cam.anchored=false
	app.cam.orient()
	for i in 50:await get_tree().process_frame
	app.command("5x")
	for i in 45:await get_tree().process_frame
	var times:=PackedFloat32Array()
	var start_tick:int=app.sim._ticks
	var start:=Time.get_ticks_usec()
	var prev:=start
	while prev-start<seconds*1000000:
		app.cam.focus.x=wrapf(app.cam.focus.x+.045,0.,float(4096))
		app.cam.target=app.cam.focus
		await get_tree().process_frame
		var t:=Time.get_ticks_usec()
		times.append((t-prev)*.001)
		prev=t
	app.speed=0.
	var ticks:int=app.sim._ticks-start_tick
	var duration:float=(Time.get_ticks_usec()-start)*.000001
	times.sort()
	print(label," people=",app.sim.people.size()," steps=",ticks," wall=%.3f rate=%.3f fps=%.1f p50=%.2f p95=%.2f p99=%.2f max=%.2f"%[duration,ticks*.1/duration,times.size()/duration,times[times.size()/2],times[times.size()*95/100],times[times.size()*99/100],times[-1]])

func run():
	var args:=OS.get_cmdline_user_args()
	if args.has("make"):
		get_tree().quit(0 if generate() else 1)
		return
	if DisplayServer.get_name()=="headless" or not FileAccess.file_exists(fixture):
		printerr("Run with -- make first, then use a graphical display.")
		get_tree().quit(1)
		return
	app=load("res://main.tscn").instantiate()
	app.save_path=fixture
	get_tree().root.add_child(app)
	app.load_game()
	for opt in args:
		if opt.begins_with("ratio="):
			app.G.set_ratio(opt.trim_prefix("ratio=").to_float())
			print("world ratio=",app.G.ratio)
	app.save_path="user://qa-sprint-%d.sav"%Time.get_ticks_usec()
	if app.sim.SIZE!=4096 or app.sim.people.size()<31900:
		printerr("FAIL need a populated 4096 planet")
		get_tree().quit(1)
		return
	var target:=int(args[1]) if args.size()>1 and args[1].is_valid_int() else 32000
	app.sim.population_limit=target
	# Change only the global budget. Births must still occur through the
	# normal household, available land and food checks.
	for n in 90:
		if app.sim.people.size()>=target-5:break
		app.sim.step(2.)
		app.sync_view(0.)
		await get_tree().process_frame
	if app.sim.people.size()<target-100:
		printerr("FAIL target population not reached ",app.sim.people.size())
		get_tree().quit(1)
		return
	var seconds:=maxi(1,int(args[0])) if not args.is_empty() else 15
	print("loaded resolution=",get_tree().root.size," people=",app.sim.people.size()," countries=",app.sim.villages.size()," step=",app.sim._ticks)
	await measure(seconds,"orbit",app.cam.HOME)
	if not "orbit" in args:await measure(seconds,"ground",20.)
	if "city" in args:
		var best:int=-1
		var largest:=0
		for k in app.sim.villages.size():
			var v:Dictionary=app.sim.villages[k]
			if v.pop>largest and v.towns>0:
				largest=v.pop
				best=v.center
		if best>=0:
			app.cam.origin_cell=app.G.at(best)
			await measure(seconds,"city",35.)
	app.finish()
