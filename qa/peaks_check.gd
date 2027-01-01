extends SceneTree
const G=preload("res://globe.gd")
var app
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func run():
	app=load("res://main.tscn").instantiate()
	app.params.width=1024
	app.params.mode="ocean"
	app.params.people=0
	app.save_path="user://qa-peaks-%d.sav"%Time.get_ticks_usec()
	root.add_child(app)
	while app.generated.is_empty() or app.build_thread:await process_frame
	app.creator.start_button.pressed.emit()
	while app.previewing:await process_frame
	app.speed=0.
	app.hud.hide()
	app.atlas.hide()
	var s=app.sim
	var cam=app.cam
	s.new_ocean(77,{"width":1024})
	var center:int=256*s.SIZE
	for z in range(-10,11):
		for x in range(-21,22):
			var i:int=s._offset(center,x,z)
			if absi(x)>=4:s.elevation[i]=2
			if z<=-5 and absi(x)<9:s.elevation[i]=7
	var port:=center+4
	var dest:=center+1020
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,port+2,[])
	s._set_object(port+2,7,0)
	var v:Dictionary=s.villages[0]
	v.techs=s.civil.TREE.keys()
	v.food=35
	v.wood=25
	for n in 15:s._spawn(0,port,205)
	s._rebuild_claims()
	s.navy._shipyards(s,0,v)
	var dock:Dictionary=s.navy.ports[port]
	var path:=PackedInt32Array()
	for x in range(3,-4,-1):path.append(s._offset(center,x,0))
	dock.chart[dest]=path
	dock.hulls=1
	dock.next=1000.
	dock.renew=1000.
	dock.reach=170
	s.navy._launch(s,port,dock,v,dest,"explore",-1)
	for n in 8:
		s._ticks+=1
		s.elapsed=s._ticks*.1
		s.navy.tick(s)
	check(s.navy.ships.size()==1,"ship under way")
	app.setup_size()
	cam.focus=G.at(center)
	cam.target=cam.focus
	cam.distance=14.
	cam.goal=14.
	cam.tilt=.87
	cam.orient()
	app.repaint()
	for n in 35:await process_frame
	var ship:Dictionary=s.navy.ships[0]
	var point:Vector2=cam.unproject_position(app.ship_pos(ship))
	app.inspect(point)
	check(app.follow_id==app.SHIP_ID-ship.id,"click-to-follow vessel near seam")
	check(app.land.pick(cam,cam.unproject_position(G.world(port,.76)),s)==port,"pick harbour")
	check(G.surface(2)==float(G.heights[2]),"lowland elevation")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../qa/peaks_harbor.png")
	app.stop_tracking()
	var m=app.models
	var hub:=port+2
	var slot:int=m._cell_mesh[hub]
	var before:Transform3D=m._groups[slot][m._slot[hub]]
	var cap:int=s.population_limit
	var tick:int=s._ticks
	var count:int=m._groups[slot].size()
	var base:float=m._batches[m.PIER].get_instance_transform(0).basis.x.length()
	for n in [0,1,2,3,4]:
		app.command("ratio_%d"%n)
		app.sync_view(0.)
		var current:Transform3D=m._groups[slot][m._slot[hub]]
		check(current.origin==before.origin and m._groups[slot].size()==count,"hub position and count survive scale change")
		check(is_equal_approx(current.basis.x.length()*G.ratio,before.basis.x.length()*2.),"building follows scale")
		check(is_equal_approx(m._batches[m.PIER].get_instance_transform(0).basis.x.length()*G.ratio,base*2.),"dock follows scale")
		check(s._ticks==tick and s.SIZE==1024 and s.population_limit==cap and s.people.size()==15,"scale preserves map, people and time")
	var pack=app.land.builder
	var summit:int=s._offset(center,0,-7)
	check(pack.direction(0,249)==pack.direction(1024,249),"identical longitude seam")
	check(pack.joint(0,249,s.elevation)==pack.joint(1024,249,s.elevation),"seam slopes agree")
	check(G.surface(7,summit)>5.,"mountain above lowland")
	for x in range(-6,7):
		for z in range(-16,0):
			cam.focus=Vector2(posmod(x,1024),256+z)
			cam.distance=cam.minimum_distance()
			cam.tilt=1.03
			cam.orient()
			var cell:=G.id(cam.position.normalized())
			check(cam.position.length()>G.R+G.surface(s.elevation[cell],cell)+.25,"low camera clears cliffs")
	app.command("ratio_2")
	var neighbor:=summit+1023
	var prev:float=G.surface(7,neighbor)
	s.elevation[summit]=3
	app.land.build(s,PackedInt32Array([summit]))
	check(G.surface(7,neighbor)<prev,"terrain edit updates the opposite seam")
	var links:=PackedInt32Array()
	links.resize(s.CELLS)
	links.fill(-1)
	links[neighbor]=summit
	var flow:=PackedFloat32Array()
	flow.resize(s.CELLS)
	flow[neighbor]=9.
	s.geo={"rivers":links,"flow":flow}
	app.land.prepared=preload("res://relief.gd").new().prepare(s)
	var mask:PackedByteArray=app.land.prepared.drainage
	check(mask[neighbor]==2 and mask[summit]==8,"river mask crosses longitude seam")
	app.land.build(s)
	app.land.streams(s)
	for j in 12:app.land.detail(G.at(summit),8.)
	check(not app.land.river_tiles.is_empty(),"local river mesh")
	var reroute:=links.duplicate()
	reroute[neighbor]=-1
	s.geo.rivers=reroute
	s.dirty_cells=PackedInt32Array([neighbor])
	app.land.streams(s)
	check(app.land.river_tiles.is_empty(),"new channel data removes old ribbon")
	print("Peaks failures ",failures)
	app.finish()
