extends SceneTree
const G=preload("res://globe.gd")
var app
var tag:String
func _initialize():
	call_deferred("run")

func capture(label:String,at:int,distance:float,tilt:float):
	var cam=app.cam
	cam.focus=G.at(at)
	cam.target=cam.focus
	cam.distance=distance
	cam.goal=distance
	cam.tilt=tilt
	cam.orient()
	app.sync_view(.01)
	for n in 160:
		await process_frame
		if n>35 and app.land.pending_tiles.is_empty():break
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../qa/%s_%s.png"%[tag,label])
	print(label," ",at," ",cam.focus," at ",distance)

func run():
	var args=OS.get_cmdline_user_args()
	tag=args[0]
	var path="res://../qa/"+tag+".sav"
	var file:=FileAccess.open(path,FileAccess.READ)
	var marks=file.get_var().marks
	file.close()
	app=load("res://main.tscn").instantiate()
	app.save_path=path
	app.params.width=512
	root.add_child(app)
	app.load_game()
	app.save_path="user://qa-urban-%s.sav"%Time.get_ticks_usec()
	app.speed=0.
	app.hud.hide()
	app.atlas.hide()
	var best:int=marks[0] if args.size()<2 else int(args[1])
	if args.has("growth"):
		var group:=tag
		for seconds in [150,390,660,870,960]:
			tag=group+str(seconds) if seconds!=960 else group
			app.save_path="res://../qa/"+tag+".sav"
			app.load_game()
			app.save_path="user://qa-urban-%s.sav"%Time.get_ticks_usec()
			app.speed=0.
			app.hud.hide()
			app.atlas.hide()
			var world=app.sim
			if not world.urban.sites.has(best):continue
			var c:Dictionary=world.urban.sites[best]
			var v:Dictionary=world.villages[world.owners[best]]
			var traces:=0
			for value in c.get("trails",{}).values():
				if value>=4:traces+=1
			print("seconds=",seconds," name=",v.name," tier=",c.tier," pop=",c.pop," houses=",c.houses," infill=",c.infill," beds=",world.urban.beds(c,v)," shops=",c.shops," fields=",c.farms," trails=",traces)
			await capture("growth",best,16.,.88)
		await capture("low",app.sim._offset(best,1,2),8.,1.06)
		app.finish()
		return
	await capture("view",287658,62.,.47)
	await capture("country",marks[1],53.,.73)
	await capture("town",best,17.,.91)
	if args.has("scale"):
		await capture("overview",best,23.,.62)
		await capture("street",app.sim._offset(best,3,2),app.cam.minimum_distance(),.94)
		app.command("menu")
		await capture("scale_menu",best,23.,.62)
		app.command("zoom_2")
		await capture("district",best,12.,.85)
		await capture("new_close",app.sim._offset(best,1,2),7.,.8)
	if args.has("page"):
		var selected:=best
		for h in app.sim.urban.sites:
			var c=app.sim.urban.sites[h]
			if c.pressure>32 and c.tier==1 and c.pop>=25:
				selected=h
				break
		app.command("town%d"%selected)
		await capture("page",selected,17.,.91)
		app.command("towns")
		await capture("list",selected,17.,.91)
		app.command("nation%d"%app.sim.owners[selected])
		await capture("profile",selected,17.,.91)
		app.show_page("")
	if args.has("districts"):
		for h in [165337,255766,288465]:
			if app.sim.urban.sites.has(h):await capture(str(h),h,15.,.81)
	if args.has("metro"):
		var world=app.sim
		var largest:=[]
		for h:int in world.urban.sites:
			var c=world.urban.sites[h]
			if c.tier==4:largest.append(Vector2i(c.pop,h))
		largest.sort()
		for j in mini(4,largest.size()):
			var h=largest[-1-j].y
			await capture("city%d"%j,h,23.,.62)
		app.command("town%d"%best)
		await capture("urban",best,31.,.43)
	app.finish()
