extends SceneTree
var app
var failures=0
func _initialize(): call_deferred("go")
func demand(ok:bool,title:String):
	if not ok:
		failures+=1
		printerr("FAIL ",title)
	else: print("PASS ",title)
func snap(key):
	for i in 5:await process_frame
	if DisplayServer.get_name()!="headless":root.get_texture().get_image().save_png("res://../qa/realm_"+key+".png")
func action(code):
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=code
	root.push_input(key,true)
func go():
	app=load("res://main.tscn").instantiate()
	app.params.width=256
	app.save_path="user://empire-map-%d.sav"%Time.get_ticks_usec()
	app.params.people=16
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	app.speed=0.
	var s=app.sim
	demand(s.people.size()==16 and s.villages.is_empty(),"no preassigned countries")
	for i in 150:
		s.step(5.)
		app.sample()
		if i%10==0:
			await process_frame
	app.sync_view(0.)
	app.refresh()
	var k=app.hud.leaders[0]
	var v=s.villages[k]
	print(v.name," pop ",v.pop," towns ",v.towns," national stats ",s.capacity(k)," ",s.civil.governance(s,k)," migrants ",s.navy.resettled," ports ",s.navy.ports.size())
	demand(v.pop>92 and v.towns>8,"no old population or town cap")
	app.command("realm%d"%k)
	await create_timer(1.1).timeout
	await snap("globe")
	var lands=app.country_lands()
	demand(lands.size()>1,"outlying landmasses")
	demand(app.land.focused_state==k and app.land.territory_image.get_pixel(v.center%s.SIZE,v.center/s.SIZE).a<.9,"overlay")
	action(KEY_PAGEDOWN)
	await create_timer(.8).timeout
	await snap("remote")
	demand(lands.size()>1 and app.realm_cell==lands[1],"cycle to distant province")
	action(KEY_G)
	await process_frame
	await process_frame
	demand(app.realm_id<0 and app.land.focused_state<0,"leave focus")
	app.command("nation%d"%k)
	await snap("profile")
	app.command("resume")
	app.command("save")
	var prior=s.dump()
	var cap=s.capacity(k)
	var gov=s.civil.governance(s,k)
	app.command("load")
	demand(s.dump()==prior and cap==s.capacity(k) and gov==s.civil.governance(s,k),"large empire round trip")
	DirAccess.remove_absolute(app.save_path)
	if FileAccess.file_exists("res://../qa/v3/v3.sav"):
		app.save_path="res://../qa/v3/v3.sav"
		app.command("load")
		demand(s.people.size()==541 and s.navy.ships.size()==11,"3.0 in-flight migration")
		s.step(45.)
		app.sync_view(0.)
		await process_frame
	print("errors ",failures)
	app.finish()
