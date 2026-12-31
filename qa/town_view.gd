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
	await capture("view",287658,62.,.47)
	await capture("country",marks[1],53.,.73)
	await capture("town",best,17.,.91)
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
	app.finish()
