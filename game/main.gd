extends Node3D
const G=preload("res://globe.gd")
const ACTS=["inspect","raise","lower","trees","rain","bolt","people"]
const SFX={"raise":"lift","lower":"dip","rain":"rain","trees":"leaf","people":"settle","bolt":"bolt"}
const VESSEL_NAMES={"explore":"探索船","trade":"商船","settle":"移民船","war":"战船"}
const SHIP_ID=-1000000000
const SHORTCUTS={KEY_R:"zoom_next",KEY_G:"focus_country",KEY_PAGEUP:"previous_land",KEY_PAGEDOWN:"next_land",KEY_F:"fleet",KEY_B:"borders",KEY_V:"routes",KEY_N:"nations",KEY_SPACE:"pause",KEY_TAB:"speed",KEY_HOME:"home",KEY_BRACKETLEFT:"smaller",KEY_BRACKETRIGHT:"larger",KEY_F1:"help",KEY_F5:"save",KEY_F9:"read",KEY_F11:"fullscreen",KEY_L:"history",KEY_M:"mute",KEY_H:"hide"}
var save_path="user://planet.sav"
# Between presenting the scene and reading the next world state the
# simulation exclusively owns the model. Fence on access, including input
# delivered before _process, the save dialog, and external test clients.
var _sim_task:=-1
var _scheduled:=0.
var _backlog:=0.
var _clock_usec:=0
var sim=preload("res://sim.gd").new():
	get:
		if _sim_task!=-1:_join_sim()
		return sim
	set(value):
		_join_sim()
		sim=value
		_reset_clock()
var land=preload("res://island.gd").new()
var models=preload("res://models.gd").new()
var hud=preload("res://hud.gd").new()
var panels=preload("res://panels.gd").new()
var cam=preload("res://orbit.gd").new()
var atlas=preload("res://atlas.gd").new()
var music=AudioStreamPlayer.new()
var sfx=AudioStreamPlayer.new()
var page=""
var drag_button=0
var press=Vector2.ZERO
var moved=false
var painting=false
var last_cell=-1
var hover=-1
var follow_id=0
var tool="inspect"
var radius=1
var speed=1.:
	set(value):
		if speed!=value:
			_join_sim()
			_reset_clock()
		speed=value
var resume_speed=1.
var history=[]
var muted=false
var ui_timer=0.
var tick_sfx=0
var stamp_terrain=-1
var stamp_models=-1
var next_sample=0.
var far=true
var active=true
var creator=preload("res://creator.gd").new()
var previewing=false
var previous_world=null
var previous_cam={}
var waiting={}
var launched={}
var generated={}
var build_thread:Thread
var generation_job
var next_generation_update:=0
var starting=false
var closing=false
var realm_id=-1
var realm_cell=-1
var borders=true
var routes=true
var terrain_edits=PackedInt32Array()
var water_job:Thread
var water_stamp=-1
var params={"width":1024,"people":0,"seed":42,"land":.38,"scale":1.,"heights":1.,"heat":0.,"rain":1.,"rivers":1.,"trees":1.,"wildlife":true,"mode":"new"}
var runoff_timer=0.
const Geo=preload("res://geography.gd")
const Archive=preload("res://planet_archive.gd")

func _ready():
	DisplayServer.window_set_min_size(Vector2i(1024,640))
	get_tree().auto_accept_quit=false
	Engine.max_fps=90
	RenderingServer.frame_pre_draw.connect(_launch_sim)
	for node in [land,models,cam,hud,panels,creator,music,sfx]:
		add_child(node)
	atlas.game=self
	var overlay=CanvasLayer.new()
	overlay.layer=1
	add_child(overlay)
	overlay.add_child(atlas)
	hud.action.connect(command)
	panels.action.connect(command)
	creator.action.connect(generator_action)
	creator.lens_changed.connect(set_metric)
	music.stream=load("res://audio/isles.wav")
	music.volume_db=-8.
	music.finished.connect(func(): music.play())
	sfx.max_polyphony=5
	sfx.volume_db=-7.
	if DisplayServer.get_name()!="headless": music.play()
	open_generator(false)
	if "--ximu" in OS.get_cmdline_user_args():
		var early:bool="--early" in OS.get_cmdline_user_args()
		var demo:=OS.get_executable_path().get_base_dir().path_join("XimuVillage.sav" if early else "Ximu.sav")
		if FileAccess.file_exists(demo):
			save_path=demo
			load_game()
			save_path="user://ximu-early.sav" if early else "user://ximu-progress.sav"
			var city:int=roundi(cam.focus.y)*sim.SIZE+roundi(cam.focus.x)
			if sim.urban.sites.has(city):
				var place:Dictionary=sim.urban.sites[city]
				print("Ximu sample loaded: residents=",place.pop," homes=",place.houses+place.infill," speed=",speed," focus=",cam.focus)
			hud.toast("西木 · 示例星球   空格继续   F5 使用独立存档")

func finish():
	if closing: return
	_join_sim()
	_reset_clock()
	closing=true
	if generation_job:generation_job.cancel()
	music.stop()
	sfx.stop()
	# Wait for a fresh frame before timing the audio driver's drain.
	# A long loading frame must not count toward that delay.
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(.24,true,false,true).timeout
	get_tree().quit()

func _exit_tree():
	_join_sim()
	if water_job and water_job.is_started(): water_job.wait_to_finish()
	stop_generation()
	music.stop()
	sfx.stop()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		if previewing: finish()
		else: show_page("quit")
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		drag_button=0
		painting=false
		active=false
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN: active=true

func open_generator(can_cancel:bool):
	show_page("")
	previous_world=sim if can_cancel else null
	previous_cam={"focus":cam.focus,"height":cam.distance,"tilt":cam.tilt,"home":cam.origin_cell}
	previewing=true
	drag_button=0
	waiting={}
	generated={}
	starting=false
	atlas.hide()
	hud.hide()
	cam.preview=true
	cam.tilt=.58
	cam.distance=cam.HOME
	cam.goal=cam.HOME
	cam.anchored=false
	if runoff_timer>0. or water_job:
		flush_water()
	if can_cancel: params.seed=randi_range(0,2147483647)
	creator.open(params.duplicate(),FileAccess.file_exists(save_path),can_cancel)

func generator_action(key:String,opts:Dictionary):
	match key:
		"preview","start":
			starting=key=="start"
			if generated==opts and not build_thread and starting:
				waiting={}
				enter_world()
				return
			waiting=opts.duplicate(true)
			if not build_thread: begin_generation()
			elif opts!=launched and generation_job:generation_job.cancel()
		"load":
			if not FileAccess.file_exists(save_path): return
			load_game()
		"cancel":
			if previous_world==null: return
			sim=previous_world
			setup_size()
			end_preview()
			cam.focus=previous_cam.focus
			cam.target=cam.focus
			cam.distance=previous_cam.height
			cam.goal=cam.distance
			cam.tilt=previous_cam.tilt
			cam.origin_cell=previous_cam.home
			cam.orient()
			repaint()
			refresh()

func stop_generation():
	if generation_job:generation_job.cancel()
	if build_thread and build_thread.is_started():build_thread.wait_to_finish()
	build_thread=null
	generation_job=null
	waiting={}

func begin_generation():
	launched=waiting
	waiting={}
	generation_job=Geo.new()
	next_generation_update=0
	build_thread=Thread.new()
	if build_thread.start(build_new.bind(launched,generation_job))!=OK:
		build_thread=null
		publish_world(build_new(launched,generation_job))
		generation_job=null

static func build_new(opts:Dictionary,job=null):
	var planet=preload("res://sim.gd").new()
	if opts.mode=="ocean":
		planet.new_ocean(opts.seed,opts)
	else:
		planet.new_world(opts.seed,true,opts.mode=="empty",opts,job)
	if job and job.is_cancelled():return []
	var geometry=preload("res://relief.gd").new().prepare(planet)
	if job and job.is_cancelled():return []
	var kinds={}
	var mouths=0
	if not planet.geo.is_empty():
		var climate:PackedByteArray=planet.geo.biomes
		var rivers:PackedInt32Array=planet.geo.rivers
		var heights:PackedInt32Array=planet.elevation
		# Compute legend counts off the main thread without per-cell
		# Dictionary lookups or a second pass over all terrain.
		var present:=0
		for i in heights.size():
			if heights[i]>0: present|=1<<climate[i]
			var k:=rivers[i]
			if k>=0 and heights[k]<=0: mouths+=1
		for zone in planet.BIOME_NAMES.size():
			if present&(1<<zone):kinds[zone]=true
	return [planet,geometry,{"land":planet.geo.get("land_ratio",0.),"rivers":mouths,"biomes":kinds.size(),"people":planet.people.size(),"nations":0}]

func preview_tick(dt:float):
	if build_thread and generation_job and Time.get_ticks_msec()>=next_generation_update:
		next_generation_update=Time.get_ticks_msec()+90
		if not generation_job.is_cancelled() and creator.values==launched:
			var progress:Dictionary=generation_job.progress()
			creator.set_progress(progress.stage,progress.fraction*.94)
	if build_thread and not build_thread.is_alive():
		var planet=build_thread.wait_to_finish()
		build_thread=null
		var cancelled:bool=generation_job.is_cancelled()
		generation_job=null
		if not waiting.is_empty() and (cancelled or waiting!=launched):
			begin_generation()
		elif not cancelled and planet is Array and not planet.is_empty():
			waiting={}
			publish_world(planet)
		elif not cancelled:
			creator.clear_progress()
			creator.status.text="生成未完成，请调整地图参数后重试。"
	cam.tick(dt,Vector2.ZERO)
	land.detail(cam.focus,cam.distance)
	land.advance(dt)
	if not generated.is_empty():
		models.set_view(cam.focus,cam.distance)
		far=cam.distance>(39. if far else 47.)
		models.set_far(far)
		models.animate(sim,0.)

	if not generated.is_empty():
		var i=land.pick(cam,get_viewport().get_mouse_position(),sim)
		var line=""
		if i>=0 and not sim.geo.is_empty():
			var type="河流" if sim.geo.rivers[i]>=0 else sim.BIOME_NAMES[sim.geo.biomes[i]]
			line="%s  ·  高度 %d  ·  %d℃  ·  湿度 %d%%"%[type,sim.elevation[i],roundi(sim.geo.temperature[i]),roundi(sim.geo.moisture[i]*100.)]
		creator.describe(line)

func set_metric(index:int):
	if sim.elevation.is_empty(): return
	land.view_metric(index,sim)
	models.visible=index==0 or sim.geo.is_empty()

func setup_size():
	G.configure(sim.SIZE)
	cam.terrain=sim
	cam.configure()
	terrain_edits.clear()

func publish_world(packet):
	generated=launched.duplicate()
	var planet=packet[0]
	var resized=sim.elevation.is_empty() or sim.SIZE!=planet.SIZE
	var reset=resized or sim.seed_value!=planet.seed_value or previous_world==sim
	sim=planet
	land.prepared=packet[1]
	setup_size()
	cam.origin_cell=origin_cell()
	if not reset and cam.distance>cam.HOME*.7:
		var delta_to_old=cam.delta_coord(cam.focus,previous_cam.get("last_center",cam.focus))
		if delta_to_old.length()<.25: reset=true
	previous_cam.last_center=cam.origin_cell
	if resized:
		cam.distance=cam.HOME
		cam.goal=cam.HOME
	if reset:
		cam.focus=cam.origin_cell
		cam.target=cam.focus
		cam.anchored=false
	cam.orient()
	repaint()
	set_metric(creator.lens)
	creator.report(packet[2])
	if starting: enter_world()

func origin_cell()->Vector2:
	# Face the inhabited hemisphere without assigning a single site to any group.
	var positions=[]
	for p in sim.people:
		positions.append(G.normal(p.x,p.z))
	if positions.is_empty(): return Vector2(G.MID_X,G.MID_Z)
	var best=-1.
	var center=positions[0]
	for step in range(0,positions.size(),maxi(1,positions.size()/28)):
		var dir:Vector3=positions[step]
		var score=0.
		var mean=Vector3.ZERO
		for point in positions:
			var weight=maxf(0.,dir.dot(point)-.32)
			score+=weight
			mean+=point*weight
		if score>best:
			best=score
			center=mean.normalized()
	return G.coords(center)

func repaint():
	stamp_terrain=-1
	stamp_models=-1
	sim.dirty_cells=PackedInt32Array([-1])
	land.last.clear()
	sync_view(0.)

func end_preview():
	set_metric(0)
	creator.active=false
	creator.previews.stop()
	stop_generation()
	previous_world=null
	previewing=false
	cam.preview=false
	creator.hide()
	hud.show()
	atlas.show()
	drag_button=0
	painting=false
	show_page("")

func enter_world():
	params=generated.duplicate()
	end_preview()
	history.clear()
	sample()
	var start=cam.focus
	var height=cam.distance
	reset_view()
	cam.focus=start
	cam.target=start
	cam.distance=height
	cam.goal=height
	cam.orient()
	if params.mode=="ocean":
		tool="raise"
		radius=3
		hud.toast("用隆起笔刷造陆，再用移民笔刷安置居民")
	elif params.mode=="empty": hud.toast("在宜居的陆地上投放居民，或观察野生动物")
	else: hud.toast("自由居民正在寻找同伴和定居地  ·  N 查看国家")
	sound("save")

func reset_view():
	realm_id=-1
	stop_tracking()
	cam.origin_cell=origin_cell()
	cam.home()
	cam.focus=cam.target
	cam.distance=cam.goal
	cam.orient()
	atlas.effects.clear()
	hover=-1
	speed=1.
	resume_speed=1.
	radius=1
	tool="inspect"
	next_sample=sim.elapsed+5.
	show_page("")
	sync_view(0.)
	refresh()

func sample():
	var towns=0
	for v in sim.villages:
		if v.pop>0: towns+=v.towns
	history.append(Vector3i(sim.people.size(),towns,sim.animals.size()))
	if history.size()>240: history.pop_front()
	next_sample=sim.elapsed+5.

func sync_view(dt:float):
	if stamp_terrain!=sim.terrain_rev:
		land.build(sim,terrain_edits)
		terrain_edits.clear()
		if stamp_terrain==-1: land.streams(sim)
		stamp_terrain=sim.terrain_rev
	far=cam.distance>(39. if far else 47.)
	models.set_view(cam.focus,cam.distance)
	models.set_far(far)
	if realm_id>=0 and (realm_id>=sim.villages.size() or sim.villages[realm_id].pop==0 or sim.villages[realm_id].towns==0):
		realm_id=-1
	land.borders(sim,borders and not previewing,cam.distance,realm_id)
	land.detail(cam.focus,cam.distance)
	if stamp_models!=sim.object_rev:
		models.rebuild(sim)
		stamp_models=sim.object_rev
	models.tracked_id=follow_id if follow_id>SHIP_ID else 0
	models.animate(sim,dt)
	land.advance(dt)

func _reset_clock():
	_clock_usec=0
	_backlog=0.
	_scheduled=0.

func _join_sim():
	if _sim_task==-1:return
	WorkerThreadPool.wait_for_task_completion(_sim_task)
	_sim_task=-1

func _launch_sim():
	# All scene and canvas reads for this frame have finished. Submit
	# simulation work while the renderer processes the current frame.
	if _scheduled<=0. or _sim_task!=-1:return
	var duration:=_scheduled
	_scheduled=0.
	_sim_task=WorkerThreadPool.add_task(sim.step.bind(duration),true,"Fixed world steps")

func _advance_clock(delta:float)->float:
	_join_sim()
	# A minimized or headless window may not have drawn the last frame.
	if _scheduled>0.:
		sim.step(_scheduled)
		_scheduled=0.
	if sim.elapsed>=next_sample:sample()
	if speed<=0.:return 0.
	var now:=Time.get_ticks_usec()
	var dt:=minf(.15,delta if _clock_usec==0 else (now-_clock_usec)*.000001)
	_clock_usec=now
	# Carry short stalls across frames instead of dropping every fraction
	# above one tick. Bound catch-up after a breakpoint or a suspended PC.
	_backlog=minf(.75,_backlog+dt*speed)
	var heavy:bool=sim.people.size()>=4500
	# Usually run at most one step per presentation. Otherwise one slow
	# frame can make the next one run twice the work, causing long bursts
	# of alternating idle and expensive frames. A full extra tick of debt
	# unlocks two steps for displays that cannot sustain 50 Hz.
	var allowance:=.3 if sim.people.size()>=1500 else .75
	if heavy:allowance=.2 if _backlog+sim._carry>=.30 else .1
	var duration:=minf(_backlog,allowance)
	_backlog-=duration
	if heavy and sim.parallel_enabled and DisplayServer.get_name()!="headless" and duration+sim._carry>=.099999:
		_scheduled=duration
	else:
		sim.step(duration)
		if sim.elapsed>=next_sample:sample()
	return duration

func _process(delta):
	if closing:return
	if previewing:
		preview_tick(delta)
		return
	if page!="": return
	if water_job and not water_job.is_alive(): end_water()
	if runoff_timer>0.:
		runoff_timer-=delta
		if runoff_timer<=0.: refresh_water()
	var pan=Vector2.ZERO
	if active:
		pan=Vector2(int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized()
	if pan!=Vector2.ZERO: stop_tracking()
	var dt:=_advance_clock(delta)
	sync_view(dt)
	if follow_id!=0: track()
	cam.tick(delta,pan)
	hover=land.pick(cam,get_viewport().get_mouse_position(),sim) if hud.hot=="" else -1
	atlas.hover=hover
	if painting and hover!=-1 and last_cell!=hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		paint(hover)
	atlas.update_overlay(delta)
	ui_timer-=delta
	if ui_timer<=0.: refresh()

func refresh():
	hud.borders=borders
	hud.routes=routes
	hud.refresh(sim,tool,radius,speed,hover,muted)
	ui_timer=.1

func show_page(key:String):
	_join_sim()
	_reset_clock()
	page=key
	painting=false
	drag_button=0
	panels.show_page(page,sim,history,FileAccess.file_exists(save_path))

func sound(key:String):
	if muted or closing: return
	sfx.stream=load("res://audio/"+key+".wav")
	sfx.play()

func focus_country(k:int):
	if k<0 or k>=sim.villages.size() or sim.villages[k].pop<=0 or sim.villages[k].towns<1:
		hud.toast("没有可查看的领土")
		return
	show_page("")
	stop_tracking()
	realm_id=k
	tool="inspect"
	borders=true
	realm_cell=sim.villages[k].center
	cam.navigate(G.at(realm_cell),cam.HOME)
	hud.cue=""
	refresh()

func country_lands()->Array:
	var roots:={}
	if realm_id<0:return []
	var components:PackedInt32Array=sim.navy.atlas.land
	for hub in sim.villages[realm_id].hubs:
		var key=components[hub] if components.size()==sim.CELLS else 0
		if not roots.has(key):roots[key]=hub
	return roots.values()

func command(key:String):
	if key not in ["mute","save"]: sound("click")
	if key.begins_with("zoom_"):
		var stops:=[cam.minimum_distance(),8.,19.,minf(58.,cam.HOME*.7),cam.HOME]
		var n:int=key.trim_prefix("zoom_").to_int()
		if key=="zoom_next":
			n=4
			for j in stops.size():
				if stops[j]<cam.goal-.2:n=j
		if n<0 or n>=stops.size():return
		show_page("")
		cam.anchored=false
		cam.goal=stops[n]
		hud.toast("观察距离  "+G.VIEWS[n]+"   ·   R 切换")
		return
	if key.begins_with("realm"):
		focus_country(key.trim_prefix("realm").to_int())
		return
	if key=="focus_country":
		if realm_id>=0:
			realm_id=-1
			hud.toast("已返回全球视图")
		else:
			var k=sim.territory[hover] if hover>=0 and hover<sim.CELLS else -1
			if k<0 and not hud.leaders.is_empty():k=hud.leaders[0]
			focus_country(k)
		return
	if key=="next_land" or key=="previous_land":
		var lands=country_lands()
		if not lands.is_empty():
			realm_cell=lands[posmod(maxi(0,lands.find(realm_cell))+(1 if key=="next_land" else -1),lands.size())]
			cam.navigate(G.at(realm_cell),minf(64.,cam.HOME*.75))
		return
	if key.begins_with("ship") or key.begins_with("port") or key.begins_with("hub") or key.begins_with("village") or key in ["home","nomad","borders"] or key in ACTS:
		realm_id=-1
	if key in ACTS:
		tool=key
		stop_tracking()
	if key.begins_with("ship"):
		var id=key.trim_prefix("ship").to_int()
		var sh=sim.navy.find_ship(id)
		if not sh.is_empty():
			show_page("")
			stop_tracking()
			follow_id=SHIP_ID-id
			tool="inspect"
			track()
			cam.navigate(cam.target,12.)
			hud.cue=""
		return
	if key.begins_with("port"):
		var at=key.trim_prefix("port").to_int()
		if sim.navy.ports.has(at):
			show_page("")
			stop_tracking()
			tool="inspect"
			cam.navigate(G.at(at),14.)
			hud.toast(sim.villages[sim.navy.ports[at].clan].name+"港  ·  F 航海志")
		return
	if key.begins_with("nation") or key.begins_with("town"):
		show_page(key)
		return
	if key.begins_with("village") or key.begins_with("hub"):
		var cell=-1
		if key.begins_with("hub"):
			cell=key.trim_prefix("hub").to_int()
		else:
			var k=key.trim_prefix("village").to_int()
			if k>=0 and k<sim.villages.size() and sim.villages[k].pop>0:
				cell=sim.villages[k].center
		if cell>=0 and cell<sim.CELLS:
			show_page("")
			stop_tracking()
			cam.navigate(G.at(cell),18.)
			tool="inspect"
		else: hud.toast("该国已没有定居点")
		return
	match key:
		"nomad":
			var current=follow_id
			var next_person=-1
			var best=INF
			for p in sim.people:
				if p.clan!=-1: continue
				var cost=cam.delta_coord(Vector2(p.x,p.z),cam.focus).length()
				if current==p.id: cost+=3000.
				if cost<best:
					best=cost
					next_person=p.id
			if next_person>=0:
				tool="inspect"
				follow_id=next_person
				track()
				cam.navigate(cam.target,13.)
				hud.cue=""
		"borders":
			borders=not borders
			hud.toast("已显示政治版图" if borders else "已隐藏政治版图")
		"routes":
			routes=not routes
			hud.toast("金色商路  ·  青色同盟  ·  红色战线" if routes else "已隐藏外交连线")
		"pause":
			if speed>0.:
				resume_speed=speed
				speed=0.
			else: speed=resume_speed
		"speed": speed=2. if speed==1. else (5. if speed==2. else 1.)
		"1x","2x","5x": speed=float(key.left(1))
		"menu","help","history","fleet": show_page(key)
		"read":
			if FileAccess.file_exists(save_path): show_page("load")
			else: hud.toast("还没有手动存档")
		"resume": show_page("")
		"save":
			show_page("")
			save_game()
		"load": load_game()
		"quit": finish()
		"creator": open_generator(true)
		"smaller": radius=maxi(0,radius-1)
		"larger": radius=mini(3,radius+1)
		"home":
			stop_tracking()
			cam.home()
		"mute":
			muted=not muted
			music.stream_paused=muted
			if muted: sfx.stop()
			else: sound("click")
		"hide":
			hud.visible=not hud.visible
			atlas.visible=hud.visible
			hud.hot=""
		"fullscreen":
			var full=DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			if page!="": show_page(page)
	refresh()

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if previewing:
			if e.keycode==KEY_F11: command("fullscreen")
			elif e.keycode==KEY_ESCAPE and previous_world!=null: generator_action("cancel",{})
			return
		if e.keycode==KEY_ESCAPE:
			command("menu" if page=="" else "resume")
		elif page=="" or e.keycode==KEY_F11:
			if SHORTCUTS.has(e.keycode): command(SHORTCUTS[e.keycode])
			elif e.keycode>=KEY_1 and e.keycode<=KEY_7: command(ACTS[e.keycode-KEY_1])
		return
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT: painting=false
		if e.button_index==drag_button:
			if drag_button==MOUSE_BUTTON_LEFT and not moved and not previewing and page=="":
				inspect(e.position)
			drag_button=0

func _unhandled_input(e):
	if page!="": return
	if e is InputEventMouseButton and e.pressed:
		var btn=e.button_index
		if btn in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var amount=1. if btn==MOUSE_BUTTON_WHEEL_UP else -1.
			if e.ctrl_pressed:
				cam.tilt=clampf(cam.tilt+.095*amount,.0,1.03)
				if cam.goal>40.: hud.toast("拉近地表后可以调整俯仰")
			else: cam.zoom(amount,e.position,follow_id!=0)
		elif btn==MOUSE_BUTTON_LEFT and tool!="inspect" and not previewing:
			painting=tool!="people"
			last_cell=-1
			paint(land.pick(cam,e.position,sim))
		elif btn==MOUSE_BUTTON_LEFT and e.double_click and not previewing:
			var i=land.pick(cam,e.position,sim)
			if i>=0:
				stop_tracking()
				cam.navigate(G.at(i),maxf(8.,minf(24.,cam.goal*.43)))
		elif btn in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
			drag_button=btn
			press=e.position
			moved=false
	if e is InputEventMouseMotion and drag_button!=0 and (e.button_mask & (1<<(drag_button-1)))!=0:
		if moved or press.distance_to(e.position)>3.:
			stop_tracking()
			cam.drag(e.position,e.relative if moved else e.position-press)
			moved=true

func paint(i:int):
	if i<0: return
	last_cell=i
	var message=sim.apply(tool,i,radius)
	if sim.terrain_rev!=stamp_terrain and tool in ["raise","lower"]:
		for dz in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				var j=sim._offset(i,dx,dz)
				if j>=0: terrain_edits.append(j)
		if not sim.geo.is_empty(): runoff_timer=.32
	if message!="": hud.toast(message)
	atlas.feedback(i,tool)
	if Time.get_ticks_msec()-tick_sfx>125:
		sound(SFX[tool])
		tick_sfx=Time.get_ticks_msec()
	sync_view(0.)
	refresh()

func stop_tracking():
	follow_id=0
	atlas.tracking=""
	atlas.settling=""

func ship_pos(ship:Dictionary)->Vector3:
	var displayed=models.ship_position(ship.id)
	return displayed if displayed!=Vector3.ZERO else G.wrap(Vector3(ship.x,G.SEA+.67*G.model_scale(ship.z),ship.z))

func actor_pos(actor:Dictionary)->Vector3:
	if actor.get("aboard",0)>0:
		var vessel=sim.navy.find_ship(actor.aboard)
		if not vessel.is_empty():return ship_pos(vessel)
	var id:int=actor.id if actor.has("clan") else -actor.id-1
	if models._poses.has(id):
		return models._poses[id].marker
	var at:int=sim._cell(actor)
	var ground:float=maxf(G.SEA,G.surface(sim.elevation[at],at)) if at>=0 and at<sim.CELLS else G.SEA
	return G.wrap(Vector3(actor.x,ground+.42*G.model_scale(actor.z),actor.z))

func inspect(m:Vector2):
	if realm_id>=0 and atlas.visible:
		for key in atlas.realm_buttons:
			if atlas.realm_buttons[key].has_point(m):
				command(key)
				return
	var tag=atlas.marker_at(m)
	if tag>=0 and atlas.visible:
		command("nation%d"%tag)
		return
	stop_tracking()
	var target=land.pick(cam,m,sim)
	if realm_id>=0 and target>=0 and sim.territory[target]>=0 and cam.distance>32.:
		command("nation%d"%sim.territory[target])
		return
	realm_id=-1
	var clicked=-1
	var pick_range=clampf(355.*G.model_factor/cam.distance,7.,35.)
	for vessel in sim.navy.ships:
		var pos=ship_pos(vessel)
		if not atlas._front(pos):continue
		var offset=m.distance_to(cam.unproject_position(pos))
		if offset<pick_range:
			clicked=vessel.id
			pick_range=offset
	if clicked>0:
		command("ship%d"%clicked)
		return
	if sim.navy.ports.has(target):
		command("port%d"%target)
		return
	if target>=0 and cam.distance<=38. and sim.objects[target]>=3:
		var hub:int=target if sim.objects[target]==7 else sim.urban.lots.get(target,-1)
		if sim.urban.sites.has(hub):
			show_page("town%d"%hub)
			return
	if borders and cam.distance>38. and target>=0 and sim.territory[target]>=0:
		command("nation%d"%sim.territory[target])
		return
	var nearest=clampf(520.*G.model_factor/cam.distance,10.,41.)
	for group in [sim.people,sim.animals]:
		for p in group:
			var pos=actor_pos(p)
			if not atlas._front(pos): continue
			var d=m.distance_to(cam.unproject_position(pos))
			if d<nearest:
				nearest=d
				follow_id=p.id if p.has("clan") else -p.id-1
	if follow_id!=0:
		hud.cue=""
		cam.anchored=false
		cam.goal=minf(cam.goal,12.)
		track()
	else:
		var i=land.pick(cam,m,sim)
		if i>=0: hud.toast(sim.describe(i))

func track():
	if follow_id<SHIP_ID:
		var ship=sim.navy.find_ship(SHIP_ID-follow_id)
		if ship.is_empty():
			stop_tracking()
			hud.toast("航程已结束  ·  F 航海志")
			return
		cam.target=Vector2(ship.x,ship.z)
		atlas.tracked_pos=ship_pos(ship)
		var state="正在登船" if ship.boarding else ("返航" if ship.returning else "航行")
		var target=ship.home if ship.returning else ship.target
		var where="（%d, %d）"%[target%sim.SIZE,target/sim.SIZE]
		if sim.navy.ports.has(target):
			where=sim.villages[sim.navy.ports[target].clan].name+"港"
		var cargo="  ·  %s ×%d"%[ship.goods,ship.amount] if ship.amount>0 else ""
		atlas.tracking="%s  ·  %s %d  ·  %s"%[sim.villages[ship.clan].name,"迁居船" if ship.get("domestic",false) else VESSEL_NAMES[ship.kind],ship.id,state]
		atlas.settling="至%s  ·  载员 %d%s"%[where,ship.passengers.size(),cargo]
		atlas.readiness=(ship.leg+(ship.progress if not ship.returning else -ship.progress))/maxf(1.,ship.path.size()-1)
		if ship.returning:atlas.readiness=1.-atlas.readiness
		return
	var group:Array=sim.people if follow_id>0 else sim.animals
	# ID order is stable across deaths, immigration and boarding.
	var wanted:int=follow_id if follow_id>0 else -follow_id-1
	var low:=0
	var high:=group.size()
	while low<high:
		var mid:=(low+high)>>1
		if group[mid].id<wanted:low=mid+1
		else:high=mid
	if low<group.size() and group[low].id==wanted:
		var p:Dictionary=group[low]
		cam.target=Vector2(p.x,p.z)
		atlas.tracked_pos=actor_pos(p)
		atlas.settling=""
		if follow_id>0:
			var name1="林陈许白沈苏云江叶方陆石顾夏乔唐"[posmod(p.id*13+sim.seed_value,16)]
			var name2="川岚山雨星枫湖海风源松舟田秋禾木青明岩鹿桐竹阳雪言柳河森桥棠远"[posmod(p.id*7+sim.seed_value,31)]
			var cargo=[""," · 携粮"," · 背木"][clampi(p.cargo,0,2)]
			var nation=sim.villages[p.clan].name if p.clan>=0 else "自由民"
			if p.clan<0:
				var nearby=0
				var at=sim._cell(p)
				for sector in sim._around(at):
					for candidate in sim._roam.get(sector,{}).values():
						if sim._distance_sq(sim._cell(candidate),at)<=25: nearby+=1
				var status="寻找同伴"
				if p.peer>=0 and sim.objects[p.peer]==7: status="靠近聚落"
				elif nearby>=4: status="准备定居" if p.provisions>0 else "采集食物"
				atlas.settling="附近含本人 %d 人   ·   口粮 %d   ·   %s"%[nearby,p.provisions,status]
				atlas.readiness=clampf(p.familiar/5.,0.,1.) if nearby>=4 else 0.
			var faith=" · "+p.faith if p.get("faith","")!="" else ""
			atlas.tracking="%s · %s%s  %d岁  %s%s%s"%[nation,name1,name2,floori(p.age*.1),sim.JOB_NAMES.get(p.job,"行走"),cargo,faith]
		else:
			atlas.tracking=("鹿" if p.kind==0 else "狼")+"  ·  #%d"%p.id
		return
	stop_tracking()
	hud.toast("跟随对象已经离世")

static func water_work(heights,geo,settings):
	Geo.new().reroute(heights,geo,settings)
	return geo

func refresh_water():
	runoff_timer=0.
	if sim.geo.is_empty(): return
	if water_job:
		runoff_timer=.18
		return
	water_stamp=sim.terrain_rev
	var geo=sim.geo.duplicate()
	geo.moisture=geo.moisture.duplicate()
	water_job=Thread.new()
	if water_job.start(water_work.bind(sim.elevation.duplicate(),geo,sim.settings.duplicate()))!=OK:
		water_job=null
		apply_water(water_work(sim.elevation,geo,sim.settings))

func end_water():
	var data=water_job.wait_to_finish()
	water_job=null
	if water_stamp==sim.terrain_rev: apply_water(data)
	else: runoff_timer=.15

func flush_water():
	if water_job: end_water()
	if runoff_timer>0.: refresh_water()
	if water_job: end_water()

func apply_water(data):
	var before:PackedInt32Array=sim.geo.rivers
	sim.geo=data
	var now:PackedInt32Array=data.rivers
	for i in before.size():
		if before[i]!=now[i]: sim.water_changed(i)
	sim.object_rev+=1
	models._walls.field=-1
	land.streams(sim)

func save_game():
	_join_sim()
	_clock_usec=0
	flush_water()
	sim.navy.refresh_map(sim)
	var content={"format":5,"borders":borders,"routes":routes,"world":sim.dump(false),"history":history,"focus":cam.focus,"distance":cam.distance,"tilt":cam.tilt,"speed":speed}
	var temp=save_path+".tmp"
	var f=FileAccess.open(temp,FileAccess.WRITE)
	if f:
		var ok:=Archive.store(f,content,sim.SIZE>=4096)
		f.flush()
		ok=ok and f.get_error()==OK
		f.close()
		if ok and DirAccess.rename_absolute(temp,save_path)==OK:
			sound("save")
			hud.toast("星球与编年史已保存  ·  F9 读取")
			return
	hud.toast("存档写入失败，请检查磁盘空间")

func load_game():
	show_page("")
	var f=FileAccess.open(save_path,FileAccess.READ)
	var data=Archive.read(f) if f else null
	if f:f.close()
	var width=int(data.get("world",{}).get("settings",{}).get("width",256)) if data is Dictionary else 0
	if typeof(data)!=TYPE_DICTIONARY or data.get("format") not in [2,3,4,5,6] or width not in preload("res://world_sizes.gd").LOADABLE or data.get("world",{}).get("elevation",[]).size()!=width*(width>>1):
		if previewing: creator.status.text="没有可用的存档"
		else: hud.toast("没有可用的存档")
		return
	if previewing: end_preview()
	if water_job: end_water()
	sim.restore(data.world,false)
	G.set_ratio(G.DEFAULT_RATIO)
	setup_size()
	borders=data.get("borders",true)
	routes=data.get("routes",true)
	runoff_timer=0.
	repaint()
	history=data.history
	if data.format==2:
		for j in history.size():
			var sample_v=history[j]
			history[j]=Vector3i(sample_v.x+sample_v.y,0,sample_v.z)
	reset_view()
	cam.target=data.focus
	cam.focus=cam.target
	cam.goal=maxf(cam.minimum_distance(),data.distance)
	cam.distance=cam.goal
	cam.tilt=data.tilt
	speed=data.speed
	cam.orient()
	hud.toast("已回到存档中的星球")
