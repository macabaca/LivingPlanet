extends SceneTree
var app
func _initialize(): call_deferred("run")
func frame_cost(key:String,speed:float):
	for n in 20: await process_frame
	app.speed=speed
	var begin=Time.get_ticks_usec()
	var last=begin
	var clock=app.sim.elapsed
	var times=[]
	for n in 150:
		await process_frame
		var now=Time.get_ticks_usec()
		times.append(now-last)
		last=now
	times.sort()
	var seconds=float(last-begin)/1000000.
	print(key," rate ",speed," fps ",150/seconds," median_ms ",times[75]*.001," p95_ms ",times[142]*.001," effective speed ",(app.sim.elapsed-clock)/seconds)
	app.speed=0.
	root.get_texture().get_image().save_png("res://../qa/scale_"+key+".png")
func run():
	app=load("res://main.tscn").instantiate()
	app.save_path="user://naval-scale-qa-%d.sav"%Time.get_ticks_msec()
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	app.creator.values.seed=53201
	app.creator.values.people=4096
	app.creator.values.width=1024
	app.creator._sync()
	app.creator._preview()
	while app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.speed=0.
	var s=app.sim
	var time=Time.get_ticks_msec()
	print("initial ",s.people.size()," states ",s.villages.size())
	var high=0
	for i in 164:
		s.step(2.)
		high=maxi(high,s.people.size())
		if i%10==9:
			app.sync_view(0.)
			app.refresh()
			await process_frame
			print("year ",s.elapsed," population ",s.people.size()," countries ",app.hud.state_count," ports ",s.navy.ports.size()," ships ",s.navy.ships.size()," ms ",Time.get_ticks_msec()-time)
		if high>=s.population_limit and i>=129:break
	print("peak ",high," records ",s.villages.size()," encounters ",s.navy.stats," crossings ",s.navy.crossings)
	app.sync_view(0.)
	app.refresh()
	app.hud.cue=""
	await frame_cost("globe",1.)
	if not s.navy.ships.is_empty():
		app.command("ship%d"%s.navy.ships.front().id)
		await create_timer(.95).timeout
		await frame_cost("deck",1.)
	app.command("village%d"%app.hud.leaders[0])
	await create_timer(1.).timeout
	await frame_cost("city",5.)
	app.speed=0.
	app.command("save")
	var clone=s.dump()
	app.command("load")
	print("large world save exact ",clone==app.sim.dump())
	DirAccess.remove_absolute(app.save_path)
	app.music.stop()
	app.sfx.stop()
	await create_timer(.25).timeout
	quit()
