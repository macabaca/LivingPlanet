extends SceneTree
## Exercise main-thread access while a populated world has a step scheduled.
var app
var failures:=0

func _initialize():
	call_deferred("run")

func check(condition:bool,label:String):
	if not condition:
		failures+=1
		printerr("FAIL ",label)
	else:
		print("OK ",label)

func submitted():
	for frame in 40:
		await RenderingServer.frame_post_draw
		if app._sim_task!=-1:return
	check(false,"world step was submitted")

func run():
	app=load("res://main.tscn").instantiate()
	app.params.width=1024
	app.params.people=4096
	app.save_path="user://qa-clock-%d.sav"%Time.get_ticks_usec()
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.speed=0.
	var planet=app.sim
	for i in 560:planet._spawn(-1,planet._cell(planet.people[i*7]))
	app.command("5x")
	await submitted()
	app.command("pause")
	var t:int=planet._ticks
	for i in 8:await process_frame
	check(t>0 and planet._ticks==t and app._sim_task==-1,"pause fences the last step")
	app.command("pause")
	await submitted()
	app.command("menu")
	t=planet._ticks
	for i in 8:await process_frame
	check(t==planet._ticks and app.page=="menu","menu freezes the clock")
	check(app.G.ratio==2.,"new game defaults to double world scale")
	var choice:Button
	for button in app.panels.page.get_children():
		if button is Button and button.text=="街区":choice=button
	if choice:choice.pressed.emit()
	check(app.G.ratio==2. and app.cam.goal==8. and app.page=="" and planet._ticks==t,"menu changes only the view")
	if app.page!="":app.command("resume")
	await submitted()
	app.command("save")
	t=planet._ticks
	var people:=hash(planet.people)
	check(FileAccess.file_exists(app.save_path) and app._sim_task==-1,"capture between steps")
	await submitted()
	var key:=InputEventKey.new()
	key.keycode=KEY_R
	key.pressed=true
	app._input(key)
	check(app.G.ratio==2. and app.cam.goal==app.cam.minimum_distance() and app._sim_task==-1,"R moves the camera without scaling the world")
	await submitted()
	app.load_game()
	app.speed=0.
	check(app.sim._ticks==t and hash(app.sim.people)==people,"reload in flight")
	check(app.G.ratio==2. and app.cam.minimum_distance()==3.1,"world units remain stable on load")
	app.command("5x")
	await submitted()
	app.tool="trees"
	app.paint(app.sim._cell(app.sim.people[0]))
	check(app._sim_task==-1 and app.sim._ticks>t,"edit follows completed step")
	app.command("creator")
	app.generator_action("cancel",{})
	check(not app.previewing and app.sim==planet,"cancel retains ownership of simulation")
	DirAccess.remove_absolute(app.save_path)
	app.command("5x")
	await submitted()
	print("Clock failures ",failures)
	if failures:quit(1)
	else:app.finish()
