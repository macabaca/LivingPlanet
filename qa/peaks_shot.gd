extends SceneTree
const G=preload("res://globe.gd")
var app
var suffix:=""
func _initialize():
	call_deferred("run")

func capture(name:String,focus:Vector2,distance:float,tilt:float=.93):
	var cam=app.cam
	cam.focus=focus
	cam.target=focus
	cam.distance=distance
	cam.goal=distance
	cam.tilt=tilt
	cam.orient()
	app.sync_view(.01)
	for n in 200:
		await process_frame
		if n>6 and app.land.pending_tiles.is_empty():break
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image()
		img.save_png("res://../qa/peaks_"+name+suffix+".png")
	print(name," height=",cam.position.length()-G.R," tiles=",app.land.resident.size()," picked=",app.land.pick(cam,root.get_visible_rect().size*.5,app.sim))

func run():
	suffix="".join(OS.get_cmdline_user_args())
	app=load("res://main.tscn").instantiate()
	app.params.width=1024
	app.params.people=48
	app.params.seed=42
	app.save_path="user://qa-peaks-%d.sav"%Time.get_ticks_usec()
	root.add_child(app)
	while app.build_thread or app.generated.is_empty():await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.speed=0.
	app.hud.hide()
	app.atlas.hide()
	var s=app.sim
	var best:=-1
	var peak:=0
	for i in range(s.CELLS/4,s.CELLS*3/4):
		if s.elevation[i]!=7:continue
		var score:=0
		for dz in range(-10,11,2):
			for dx in range(-10,11,2):
				var level:int=s.elevation[s._offset(i,dx,dz)]
				if level>=6:score+=4
				elif level==4:score+=1
		if score>best:
			best=score
			peak=i
	var point:=G.at(peak)
	print("Peak ",point," index ",peak," score ",best)
	await capture("orb",point,app.cam.HOME)
	await capture("chain",point,186.)
	if suffix=="switch":
		await capture("far",point,146.)
		await capture("inner",point,144.)
		await capture("partial",point,135.)
		await capture("middle",point,119.)
	await capture("district",point,58.)
	await capture("ridge",point,18.)
	await capture("summit",point,6.2,1.03)
	app.finish()
