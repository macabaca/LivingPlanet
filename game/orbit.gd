extends Camera3D
const G=preload("res://globe.gd")
var terrain
var pivot:=1.
var HOME=133.
var background:MeshInstance3D
func configure():
	HOME=133.*G.W/256.+maxf(0.,1.-G.W/256.)*3.
	far=HOME*2.85
	background.position.z=-far*.86
	background.scale=Vector3.ONE*(far/320.)
	near=.1
	anchored=false
const CENTER=Vector2(127.5,63.5)
var focus=CENTER
var target=CENTER
var distance=HOME
var goal=HOME
var tilt=.58
var sky=ShaderMaterial.new()
var sun=DirectionalLight3D.new()
var anchor=Vector2.ZERO
var anchored=false
var anchor_mouse:Vector2
var preview=false
var origin_cell=CENTER

func _ready():
	fov=38.
	near=.08
	far=340.
	current=true
	var panel=MeshInstance3D.new()
	background=panel
	var quad=QuadMesh.new()
	quad.size=Vector2(1200.,1200.)
	panel.mesh=quad
	panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.extra_cull_margin=512.
	panel.position.z=-270.
	add_child(panel)
	sky.shader=preload("res://space.gdshader")
	panel.material_override=sky
	environment=Environment.new()
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("d5ebff")
	environment.ambient_light_energy=.56
	add_child(sun)
	sun.light_color=Color("ffefd1")
	sun.light_energy=.65
	sun.shadow_enabled=true
	sun.shadow_bias=.065
	sun.shadow_normal_bias=1.35
	sun.directional_shadow_max_distance=220.
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.rotation=Vector3(-.75,-.57,0.)
	orient()

func _sample(x:int,z:int)->float:
	var i:=clampi(z,0,G.H-1)*int(G.W)+posmod(x,G.W)
	return maxf(1.,G.surface(terrain.elevation[i],i))

func _altitude(point:Vector2)->float:
	var x:=floori(point.x)
	var z:=floori(point.y)
	var u:=smoothstep(.04,.96,point.x-x)
	var v:=smoothstep(.04,.96,point.y-z)
	return lerpf(lerpf(_sample(x,z),_sample(x+1,z),u),lerpf(_sample(x,z+1),_sample(x+1,z+1),u),v)

func orient():
	near=clampf(distance*.008,.085,4.)
	var axes=G.frame(focus.x,focus.y)
	var inclination=tilt*(1.-smoothstep(11.,49.,distance))
	pivot=1.
	var rise:float=distance*cos(inclination)
	var shift_z:float=distance*sin(inclination)
	if terrain!=null and distance<96. and terrain.elevation.size()==G.W*G.H:
		pivot=lerpf(_altitude(focus),1.,smoothstep(23.,96.,distance))
		if distance<38.:
			# Check the boom against the actual terrain and pitch toward the
			# zenith if a ridge passes between the eye and the focal point.
			var extra:=0.
			for j in range(4,13):
				var t:=float(j)/12.
				var point:Vector2=G.coords((axes.y*(G.R+pivot+rise*t)+axes.z*shift_z*t).normalized())
				var floor_y:=_altitude(point)
				if j>=10:
					for dx in range(-1,2):
						for dz in range(-1,2):
							var edge:=Vector2(roundf(point.x)+dx,roundf(point.y)+dz)
							var gap:=maxf(absf(edge.x-point.x),absf(edge.y-point.y))
							var falloff:=1.-smoothstep(.58,1.27,gap)
							floor_y=maxf(floor_y,_sample(int(edge.x),int(edge.y))*falloff)
				extra=maxf(extra,(floor_y+.94-pivot)/t-rise)
			rise+=extra
	var offset:Vector3=axes.y*rise+axes.z*shift_z
	var outward:=offset.normalized()
	var up:Vector3=outward.cross(axes.x)
	var origin=axes.y*(G.R+pivot)+offset
	var shift=225./get_viewport().get_visible_rect().size.y if preview else 0.
	var turn=atan(shift*2.*tan(deg_to_rad(fov*.5)))
	transform=Transform3D(Basis(axes.x,up,outward)*Basis(Vector3.UP,turn),origin)
	sky.set_shader_parameter("offset_x",shift)
	sky.set_shader_parameter("halo",clampf(.35*HOME/distance,.24,1.7))
	sky.set_shader_parameter("drift",focus*.002)
	# Match the orbit shader as detailed terrain is streamed out. A
	# whole hemisphere should not brighten suddenly at the LOD threshold.
	var orbit:=smoothstep(68.,145.,distance) if G.W>=1024 else 0.
	sun.light_energy=lerpf(.65,.22,orbit)
	sun.shadow_opacity=1.-orbit
	sun.shadow_enabled=distance<215. and orbit<1.
	sun.directional_shadow_max_distance=clampf(distance*1.92,27.,HOME*1.85)

func navigate(place:Vector2,alt:float):
	anchored=false
	target=place
	goal=alt
	if alt<40. and G.normal(focus.x,focus.y).dot(G.normal(target.x,target.y))<.35:
		distance=maxf(distance,HOME*.56)

func home():
	tilt=.58
	navigate(origin_cell,HOME)

func on_globe(m:Vector2):
	var d=project_ray_normal(m)
	var o=global_position
	var b=o.dot(d)
	var disc=b*b-o.length_squared()+pow(G.R+pivot,2)
	if disc<=0.: return Vector2.INF
	return G.coords((o-d*(b+sqrt(disc))).normalized())

func minimum_distance()->float:
	return 6.2*G.model_factor

func zoom(amount:float,mouse:Vector2,lock:bool):
	goal=clampf(goal*pow(.815,amount),minimum_distance(),HOME*1.17)
	anchor_mouse=mouse
	anchor=on_globe(mouse)
	anchored=not lock and anchor.is_finite() and amount>0. and goal<distance
	if anchored: target=focus

func delta_coord(a:Vector2,b:Vector2)->Vector2:
	return Vector2(wrapf(a.x-b.x,-G.W*.5,G.W*.5),a.y-b.y)

func drag(m:Vector2,delta:Vector2):
	anchored=false
	var a:Vector2=on_globe(m-delta)
	var b:Vector2=on_globe(m)
	var s=distance*.72/get_viewport().get_visible_rect().size.y
	var dif=-delta*s
	dif.x/=maxf(.17,cos((focus.y-G.MID_Z)*G.A))
	if a.is_finite() and b.is_finite():
		var raw=delta_coord(a,b)
		if raw.length()<dif.length()*3.5:
			dif=raw
	focus+=dif
	limit()
	target=focus
	orient()

func limit():
	focus=Vector2(wrapf(focus.x,-.5,G.W-.5),clampf(focus.y,-.49,G.H-.51))

func tick(dt:float,pan:Vector2):
	if pan.length_squared()>0.:
		anchored=false
		target=focus+pan*dt*maxf(4.,distance*.55)
		focus=target
		limit()
		target=focus
	var rate=1.-exp(-dt*10.)
	distance=lerpf(distance,goal,rate)
	target.y=clampf(target.y,-.49,G.H-.51)
	focus+=delta_coord(target,focus)*rate
	limit()
	orient()
	if anchored:
		var now:Vector2=on_globe(anchor_mouse)
		if now.is_finite():
			focus+=delta_coord(anchor,now).limit_length(6.*maxf(1.,G.W/256.))
			limit()
			target=focus
			orient()
		if absf(goal-distance)<.04: anchored=false
