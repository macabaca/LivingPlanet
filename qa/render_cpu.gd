extends SceneTree
const G=preload("res://globe.gd")

class OverlayProbe:
	extends "res://atlas.gd"
	var us:=0
	func _draw():
		var start:=Time.get_ticks_usec()
		super()
		us=Time.get_ticks_usec()-start

class Probe:
	extends "res://models.gd"
	var samples:={}
	func note(key:String,begin:int):
		samples[key]=samples.get(key,0)+Time.get_ticks_usec()-begin
	func _people(sim,dt:float,time:float):
		var start:=Time.get_ticks_usec()
		super(sim,dt,time)
		note("people",start)
	func _update_bands(people:Array):
		var start:=Time.get_ticks_usec()
		super(people)
		note("index",start)
	func _actor(sim,actor:Dictionary,kind:int,blend:float,time:float):
		var start:=Time.get_ticks_usec()
		super(sim,actor,kind,blend,time)
		note("pose",start)
	func _fleet(sim,time:float,dt:float):
		var start:=Time.get_ticks_usec()
		super(sim,time,dt)
		note("fleet",start)
	func _flush(a:int,b:int):
		var start:=Time.get_ticks_usec()
		super(a,b)
		note("flush",start)
	func animate(sim,dt:float):
		var start:=Time.get_ticks_usec()
		super(sim,dt)
		note("animation",start)
	func rebuild(sim):
		var start:=Time.get_ticks_usec()
		super(sim)
		note("rebuild",start)

func _initialize():call_deferred("run")
var app

func synthesize(s):
	s.new_ocean(879,{"width":1024})
	s.elevation.fill(2)
	for k in 800:
		var location:int=(k/40*24+16)*s.SIZE+(k%40*25+11)
		s._found(k,location,[])
		s._set_object(location,7,k)
		for n in 40:
			s._spawn(k,location+(n%8)+s.SIZE*(n/8),209)
		s.villages[k].partners.append((k+1)%800)
		s.navy.ports[location-2]={"clan":k,"water":location-3}
		s.navy.ships.append({"clan":k,"x":float(location%s.SIZE)-6,"z":float(location/s.SIZE),"id":k+1,"kind":"trade","dx":0.8,"dz":0.6})
	s._rebuild_claims()
	app.setup_size()
	app.reset_view()
	app.repaint()

func run():
	app=load("res://main.tscn").instantiate()
	app.params.width=512
	app.params.mode="ocean"
	app.params.people=0
	app.models.free()
	app.models=Probe.new()
	app.atlas.free()
	app.atlas=OverlayProbe.new()
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.set_process(false)
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		synthesize(app.sim)
	else:
		app.save_path=args[0]
		app.load_game()
	var s=app.sim
	print("Render profile width=",s.SIZE," population=",s.people.size()," countries=",s.villages.size()," ships=",s.navy.ships.size()," animals=",s.animals.size())
	var center:int=s.villages[app.hud.leaders[0]].center
	for d in [app.cam.HOME,90.,17.]:
		var cam=app.cam
		var m=app.models
		cam.distance=d
		cam.focus=G.at(center)
		cam.orient()
		for i in 125:
			app.sync_view(.016)
			if app.land.pending_tiles.is_empty() and m._queue_position>=m._sector_queue.size():break
		m.samples.clear()
		var costs:=[]
		for j in 45:
			var then:=Time.get_ticks_usec()
			s.elapsed+=.0833
			if j%3==0:s.object_rev+=1
			app.sync_view(.083)
			if j%6==0:
				var t:=Time.get_ticks_usec()
				app.refresh()
				m.note("HUD",t)
			app.atlas.us=0
			app.atlas.update_overlay(.016)
			var view:=Time.get_ticks_usec()-then
			await process_frame
			m.samples["overlay"]=m.samples.get("overlay",0)+app.atlas.us
			costs.append(view+app.atlas.us)
		costs.sort()
		for key in m.samples:m.samples[key]=roundi(m.samples[key]/45.)
		print("dist=",d," nearby=",m._nearby.size()," visible=",m._visible.size()," us/frame p50=",costs[22]," p95=",costs[42]," max=",costs[-1]," avg(us)=",m.samples)
	app.finish()
