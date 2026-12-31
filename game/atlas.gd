extends Control
const G=preload("res://globe.gd")
const Crest=preload("res://ui/insignia.gd")
const TREATY=Color("56efdf")
const TRADE=Color("ffcf6c")
const CONFLICT=Color("ff684f")
var used=[]
var settling=""
var readiness=0.
const CREAM=Color("fff6de")
const INK=Color("092e41ef")
var game
var markers=[]
var realm_buttons={}
var nations=[]
var next_rank=0.
var ranked_world=null
var _anchors:=PackedVector3Array()
var _visible:=PackedInt32Array()
var _pixels:=PackedVector2Array()
var _previous:=Transform3D()
var _overlay_due:=0.
var _overlay_state:=0
var _last_total:=-1
var _last_seed:=-1
var _painted_effects:=false
const VOYAGE={"explore":Color("74eeda"),"trade":TRADE,"settle":Color("b6ec6c"),"war":CONFLICT}
var effects=[]
var style=StyleBoxFlat.new()
var tracking=""
var tracked_pos=Vector3.ZERO
var hover=-1
var clock=0.

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	style.bg_color=INK
	style.set_corner_radius_all(12)
	style.border_color=Color("a0e1db91")
	style.set_border_width_all(1)
	style.shadow_color=Color("01152776")
	style.shadow_size=5
	style.shadow_offset=Vector2(0,2)

func ground(i:int)->Vector3:
	return G.world(i,maxf(.11,G.surface(game.sim.elevation[i],i))+.04)

func feedback(cell:int,action:String):
	effects.append([ground(cell),action,clock,game.radius])

func update_overlay(dt:float):
	clock+=dt
	while effects.size()>0 and clock-effects.front()[2]>1.2: effects.pop_front()
	if not visible:return
	var state:int=game.realm_id*8+int(game.routes)*4+int(game.borders)*2+int(game.tool=="inspect")
	var pose:Transform3D=game.cam.transform
	var countries:int=game.sim.villages.size()
	# Labels and distant diplomatic arcs can reuse CanvasItem commands
	# between updates. Input, moving cameras and tracking stay frame-accurate.
	var static_view:bool=game.tool=="inspect" and game.follow_id==0 and game.realm_id<0 and effects.is_empty()
	if static_view and not _painted_effects and pose.is_equal_approx(_previous) and state==_overlay_state and _last_total==countries and clock<_overlay_due:return
	_painted_effects=not static_view
	_overlay_state=state
	_previous=pose
	_last_total=countries
	_overlay_due=clock+(.075 if game.routes and game.cam.distance<240. else .16)
	queue_redraw()

func _prepare_labels(sim,cam):
	var countries:Array=sim.villages
	if clock>=next_rank or ranked_world!=sim or _last_seed!=sim.seed_value or _anchors.size()!=countries.size():
		ranked_world=sim
		_last_seed=sim.seed_value
		next_rank=clock+.48
		_anchors.resize(countries.size())
		_pixels.resize(countries.size())
		var order:=PackedInt64Array()
		for k in countries.size():
			var v:Dictionary=countries[k]
			if v.pop<=0 or v.center<0:continue
			_anchors[k]=ground(v.center)
			order.append((-int(v.pop)<<32)+k)
		order.sort()
		nations.clear()
		for code in order:nations.append(code&0xffffffff)
	_visible.clear()
	var bounds:=Rect2(Vector2.ZERO,size).grow(16.)
	var eye:Vector3=cam.global_position
	var look:Vector3=cam.global_transform.basis.z
	for k in nations:
		var base:=_anchors[k]
		var offset:=eye-base
		if base.dot(offset)<=2. or look.dot(offset)<=0.:continue
		var p:Vector2=cam.unproject_position(base)
		if not bounds.has_point(p):continue
		_pixels[k]=p
		_visible.append(k)

func marker_at(p:Vector2)->int:
	for rec in markers:
		if rec[0].has_point(p): return rec[1]
	return -1

func _front(p:Vector3)->bool:
	return p.dot(game.cam.global_position-p)>2.

func _tag(title:String,where:Vector2,accent:Color,fs:int)->Rect2:
	var font=game.hud.bold
	var w:float=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	var rect=Rect2((where-Vector2(19.+w*.5,35.)).round(),Vector2(w+38.,32.))
	draw_style_box(style,rect)
	draw_circle(rect.position+Vector2(14,16),4.,accent,true,-1,true)
	draw_string(font,rect.position+Vector2(25,16+fs*.36),title,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,CREAM)
	return rect

func _draw():
	if not game or not game.sim: return
	var sim=game.sim
	var cam=game.cam
	markers.clear()
	realm_buttons.clear()
	if game.realm_id>=0 and game.tool=="inspect" and game.follow_id==0:
		_holdings(sim,cam,game.realm_id)
	elif cam.distance>=31. and game.tool=="inspect" and game.follow_id==0:
		used.clear()
		if game.routes or game.borders:_prepare_labels(sim,cam)
		if game.routes:
			_links(sim,cam)
			_sea_traffic(sim,cam)
		_free_people(sim,cam)
		if game.borders: _labels(sim,cam)
	if game.follow_id<game.SHIP_ID and game.routes:
		var boat=sim.navy.find_ship(game.SHIP_ID-game.follow_id)
		if not boat.is_empty():_course(boat,cam)
	if tracking!="" and _front(tracked_pos):
		var p:Vector2=cam.unproject_position(tracked_pos)
		var ship_view:bool=game.follow_id<game.SHIP_ID
		var clearance=clampf(1120./cam.distance,37.,126.) if ship_view else 17.
		var above=clearance+32.
		if ship_view:
			for n in 4:
				draw_arc(p,clearance,PI*.5*n+.43,PI*.5*n+1.14,14,Color("fff0a5c0"),2.,true)
		else: draw_arc(p,17.,0.,TAU,30,Color("fff0a5"),2.,true)
		draw_line(p-Vector2(0,clearance),p-Vector2(0,above),CREAM,1.6,true)
		if settling=="":
			_tag(tracking,p-Vector2(0,48),Color("ffbf42"),17)
		else:
			var w=maxf(314.,game.hud.bold.get_string_size(tracking,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+48.)
			var rect=Rect2(Vector2(clampf(p.x-w*.5,10.,size.x-w-10.),clampf(p.y-above-82.,90.,size.y-218.)),Vector2(w,82))
			draw_style_box(style,rect)
			draw_string(game.hud.bold,rect.position+Vector2(16,27),tracking,HORIZONTAL_ALIGNMENT_LEFT,-1,17,CREAM)
			draw_string(game.hud.normal,rect.position+Vector2(16,53),settling,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("b1e4da"))
			for j in 5:
				var slot=(w-27.)*.2
				var lit=roundi(readiness*5.)>j
				draw_rect(Rect2(rect.position+Vector2(16+j*slot,65),Vector2(slot-5.,5)),Color("ffcb6a") if lit else Color("3c6d79"))
	if hover>=0 and game.tool!="inspect" and game.drag_button==0:
		var center=G.at(hover)
		var radius=0 if game.tool=="people" else game.radius
		var tone=Color("ff8467") if game.tool in ["bolt","lower"] else Color("fff3b3")
		for dz in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				if dx*dx+dz*dz>radius*radius: continue
				var z=center.y+dz
				if z<0 or z>=G.H: continue
				var x=posmod(int(center.x+dx),G.W)
				var y=ground(x+int(z)*G.W).length()
				var corners=PackedVector2Array()
				for corner in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
					corners.append(cam.unproject_position(G.normal(x+corner.x,z+corner.y)*y))
				if absf((corners[1]-corners[0]).cross(corners[2]-corners[0]))<.001: continue
				draw_colored_polygon(corners,Color(tone,.24))
				corners.append(corners[0])
				draw_polyline(corners,tone,1.4,true)
	for fx in effects:
		if not _front(fx[0]): continue
		var center:Vector2=cam.unproject_position(fx[0])
		var age:float=clock-fx[2]
		var rad=clampf((fx[3]+.48)*size.y/(game.cam.distance*.7),12.,210.)
		if fx[1]=="rain":
			for j in 39:
				var offset=Vector2(sin(j*12.7)*rad,(fmod(age*2.5+.37*j,1.)-1.)*rad*1.75+sin(j*34.)*rad*.5)
				draw_line(center+offset,center+offset+Vector2(-3,10),Color(.46,.91,1.,1.-age*.8),2.,true)
		elif fx[1]=="bolt" and age<.34:
			var h=clampf(rad*2.,70.,270.)
			var points=PackedVector2Array([center,center+Vector2(.12,-.44)*h,center+Vector2(-.08,-.39)*h,center+Vector2(.09,-1.)*h])
			draw_polyline(points,Color("ffe88c8f"),12.,true)
			draw_polyline(points,Color.WHITE,4.,true)
		if age<.53: draw_arc(center,rad*(.55+age),0.,TAU,48,Color(CREAM,1.-age/.53),2.,true)

func _labels(sim,cam):
	var limit:=9 if cam.distance>300. and nations.size()>50 else 22
	var sites:=PackedVector2Array()
	var colors:=PackedColorArray()
	var points:={}
	for k in _visible:
		var v:Dictionary=sim.villages[k]
		if v.pop<=0 or v.center<0: continue
		var origin:Vector2=_pixels[k]
		if not Rect2(4,4,size.x-8,size.y-8).has_point(origin): continue
		var tint:Color=v.color
		if used.size()>=limit:
			var bin:=Vector2i(origin/9.)
			if points.has(bin):continue
			var covered:=false
			for r in used:
				if r.has_point(origin):
					covered=true
					break
			if covered:continue
			points[bin]=true
			sites.append(origin-Vector2(1.9,0.))
			sites.append(origin+Vector2(1.9,0.))
			colors.append(tint)
			markers.append([Rect2(origin-Vector2(5,5),Vector2(10,10)),k])
			continue
		var value="%s  %s"%[v.name,str(v.pop)]
		var font=game.hud.bold
		var width:float=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+47.
		var box=Rect2()
		for offset in [Vector2(0,-47),Vector2(12,42),Vector2(65,-20),Vector2(-65,19),Vector2(-42,-75),Vector2(44,73)]:
			var trial=Rect2((origin+offset-Vector2(width*.5,17)).round(),Vector2(width,34))
			if not _overlap(trial):
				box=trial
				break
		if box.size!=Vector2.ZERO:
			draw_line(origin,box.get_center(),Color("082536cc"),3.,true)
			draw_line(origin,box.get_center(),tint,1.8,true)
			draw_style_box(style,box)
			Crest.paint(self,k,tint,box.position+Vector2(18,17),23.)
			draw_string(font,box.position+Vector2(33,23),value,HORIZONTAL_ALIGNMENT_LEFT,-1,16,CREAM)
			if not v.wars.is_empty():
				draw_circle(box.end-Vector2(4,30),6.,INK,true,-1,true)
				draw_circle(box.end-Vector2(4,30),4.,CONFLICT,true,-1,true)
			used.append(box.grow(3.))
			markers.append([box,k])
		draw_circle(origin,6.,INK,true,-1,true)
		draw_circle(origin,4.,tint,true,-1,true)
		markers.append([Rect2(origin-Vector2(7,7),Vector2(14,14)),k])
		for hub in v.hubs:
			if cam.distance>230. or hub==v.center: continue
			var p=ground(hub)
			if not _front(p): continue
			var screen:Vector2=cam.unproject_position(p)
			draw_circle(screen,3.6,INK,true,-1,true)
			draw_circle(screen,2.5,tint,true,-1,true)
	if not sites.is_empty():
		draw_multiline(sites,INK,6.)
		draw_multiline_colors(sites,colors,4.)

func _overlap(box:Rect2)->bool:
	if box.position.y<92 or box.end.y>size.y-127 or box.position.x<10 or box.end.x>size.x-10: return true
	if box.position.x<340 and box.position.y<440: return true
	for other in used:
		if box.intersects(other): return true
	return false

func _free_people(sim,cam):
	# Dots show individual travellers. No inferred borders or labels until settlement.
	if game.hud.free_people==0:return
	var seen={}
	var dots:=PackedVector2Array()
	var dense:bool=game.hud.free_people>250 and cam.distance>100.
	var visible_area:=Rect2(Vector2.ZERO,size)
	for group in sim._nomads:
		for p in group.values():
			var point:Vector3=G.normal(p.x,p.z)*(G.R+1.7) if dense else game.actor_pos(p)
			if not _front(point): continue
			var a:Vector2=cam.unproject_position(point)
			if not visible_area.has_point(a): continue
			var cluster=Vector2i(a*(.079 if dense else .15))
			if seen.has(cluster):continue
			seen[cluster]=true
			if dense:
				dots.append(a-Vector2(1.8,0.))
				dots.append(a+Vector2(1.8,0.))
				continue
			draw_circle(a,3.7,Color("0a3847e0"),true,-1,true)
			draw_circle(a,2.35,Color("ffe697"),true,-1,true)
	if not dots.is_empty():
		draw_multiline(dots,Color("0a3847e0"),6.)
		draw_multiline(dots,Color("ffe697"),3.5)

func _course(ship:Dictionary,cam):
	var path:PackedInt32Array=ship.path
	var tint:Color=VOYAGE[ship.kind]
	var prev=Vector2.INF
	for i in path.size():
		var world=G.world(path[i],G.SEA+.14)
		if not _front(world) or cam.is_position_behind(world):
			prev=Vector2.INF
			continue
		var pixel=cam.unproject_position(world)
		if prev.is_finite() and absf(i-ship.leg)>1.:
			var passed=(i<=ship.leg) != ship.returning
			var color=Color(tint,.26 if passed else .9)
			draw_line(prev,pixel,Color(INK,.55),3.,true)
			draw_line(prev,pixel,color,1.5,true)
			if cam.distance<70. and i%2==1:draw_circle(pixel,2.8,color,true,-1,true)
		prev=pixel

func _sea_traffic(sim,cam):
	if cam.distance>240.:return
	var bounds=Rect2(Vector2.ZERO,size)
	for item in game.models._hulls.values():
		if not item.has("ship"):continue
		var ship:Dictionary=item.ship
		var point:Vector3=item.marker
		if not _front(point) or cam.is_position_behind(point):continue
		var at:Vector2=cam.unproject_position(point)
		if not bounds.has_point(at):continue
		var dir:Vector2=cam.unproject_position(G.wrap(Vector3(ship.x+ship.dx,.76,ship.z+ship.dz)))-at
		dir=dir.normalized()
		if dir.is_zero_approx():continue
		var beam=dir.orthogonal()*4.
		var nose=at+dir*6.
		var stern=at-dir*5.
		draw_circle(at,7.,INK,true,-1,true)
		draw_colored_polygon(PackedVector2Array([nose,stern-beam,at-dir*2.,stern+beam]),VOYAGE[ship.kind])

func _links(sim,cam):
	var shown={}
	var lines=0
	for k in _visible:
		if lines>=26:break
		if k>=sim.villages.size(): continue
		var v=sim.villages[k]
		if v.pop<=0 or v.center<0: continue
		for group in ["wars","allies","partners"]:
			for other in v[group]:
				if other<0 or other>=sim.villages.size(): continue
				var code=Vector2i(mini(k,other),maxi(k,other))
				if shown.has(code): continue
				shown[code]=true
				var dest=sim.villages[other]
				if dest.pop<=0 or dest.center<0: continue
				var start:=_anchors[k]
				var end:=_anchors[other]
				if not _front(start) or not _front(end): continue
				if cam.is_position_behind(start) or cam.is_position_behind(end):continue
				lines+=1
				var line=PackedVector2Array()
				var a=start.normalized()
				var b=end.normalized()
				var lift=clampf(start.distance_to(end)*.13,1.2,8.)
				for j in 17:
					var t=j/16.
					var path=a.slerp(b,t)*(lerpf(start.length(),end.length(),t)+sin(PI*t)*lift)
					line.append(cam.unproject_position(path))
				var color=TREATY if group=="allies" else (CONFLICT if group=="wars" else TRADE)
				draw_polyline(line,Color("082a3b91"),4.5,true)
				if group=="partners":
					for j in range(0,16,2): draw_line(line[j],line[j+1],color,2.,true)
				else:
					draw_polyline(line,color,2.5,true)
				var tick=fmod(sim.elapsed*.36+other*.05,1.)*16.
				var tip=line[int(tick)].lerp(line[int(tick)+1],tick-int(tick))
				draw_circle(tip,4.0,INK,true,-1,true)
				draw_circle(tip,2.7,color,true,-1,true)
				if group=="wars":
					var cross=line[8]
					draw_circle(cross,11.,Color("a63730"),true,-1,true)
					for signum in [-1,1]:
						var dir=Vector2(signum*5.,5.)
						draw_line(cross-dir,cross+dir,CREAM,2.5,true)

func _holdings(sim,cam,k:int):
	var state:Dictionary=sim.villages[k]
	var lands:Array=game.country_lands()
	if lands.is_empty():return
	var page:=maxi(0,lands.find(game.realm_cell))
	var home:int=lands[page]
	var font=game.hud.bold
	var z:=maxf(487.,size.x*.5-274.)
	var panel=Rect2(Vector2(z,96),Vector2(548,62))
	if cam.distance>24.:
		# The larger hollow markers denote one seat per connected landmass.
		# Ring the capital in gold. The other hubs are small filled dots.
		var seats:={}
		for seat in lands:seats[seat]=true
		for i in state.hubs:
			var w=ground(i)
			if not _front(w) or cam.is_position_behind(w):continue
			var point:Vector2=cam.unproject_position(w)
			if not Rect2(Vector2.ZERO,size).has_point(point) or panel.has_point(point):continue
			var radius:=8. if i==home or i==state.center else (5.8 if seats.has(i) else 3.1)
			var edge=Color("ffcf6c") if i==state.center else CREAM
			draw_circle(point,radius+1.4,INK,true,-1,true)
			draw_circle(point,radius,edge,true,-1,true)
			if seats.has(i):
				draw_circle(point,radius-1.7,INK,true,-1,true)
				draw_circle(point,radius-3.3,state.color,true,-1,true)
			if i==home:
				draw_arc(point,12.+sin(clock*3.)*1.5,0.,TAU,28,edge,1.8,true)
			realm_buttons["hub%d"%i]=Rect2(point-Vector2(8,8),Vector2(16,16))
		if game.routes:
			for ship in sim.navy.ships:
				if ship.clan==k and not ship.boarding:_course(ship,cam)
	draw_style_box(style,panel)
	Crest.paint(self,k,state.color,panel.position+Vector2(29,31),38.)
	var left=panel.position+Vector2(56,25)
	draw_string(font,left,"%s   ·   %d 人    %d 座聚落"%[state.name,state.pop,state.towns],HORIZONTAL_ALIGNMENT_LEFT,278,18,CREAM)
	draw_string(game.hud.normal,left+Vector2(0,23),"金环为首都，点击聚落可前往",HORIZONTAL_ALIGNMENT_LEFT,260,15,Color("abd4d7"))
	realm_buttons["nation%d"%k]=Rect2(panel.position,Vector2(300,62))
	var p=panel.position+Vector2(321,31)
	for n in 2:
		var center=p+Vector2(n*126,0)
		var signum=2.*n-1.
		draw_circle(center,17.,Color("315861"),true,-1,true)
		draw_polyline(PackedVector2Array([center+Vector2(-3.*signum,-6.),center+Vector2(3.*signum,0.),center+Vector2(-3.*signum,6.)]),CREAM,2.,true)
		realm_buttons["previous_land" if n==0 else "next_land"]=Rect2(center-Vector2(18,18),Vector2(36,36))
	draw_string(game.hud.normal,p+Vector2(18,-2),"陆块",HORIZONTAL_ALIGNMENT_CENTER,90,14,Color("abd4d7"))
	draw_string(font,p+Vector2(18,18),"%d / %d"%[page+1,lands.size()],HORIZONTAL_ALIGNMENT_CENTER,90,16,CREAM)
	draw_string(font,p+Vector2(157,6),"退出 G",HORIZONTAL_ALIGNMENT_LEFT,68,16,TRADE)
	realm_buttons["focus_country"]=Rect2(p+Vector2(149,-24),Vector2(74,48))

