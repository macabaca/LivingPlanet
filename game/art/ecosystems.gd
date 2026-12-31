## Regional vegetation and outcrops. Each plant has a simpler second mesh
## of the same size and hue, so zoom changes neither positions nor species.
extends RefCounted

const Carving = preload("res://art/carving.gd")
const CACTUS := 17
const ACACIA := 18
const CANOPY := 19
const PALM := 20
const SNOW_PINE := 21
const MANGROVE := 22
const ICE_ROCK := 23
const SANDSTONE := 24
const GOLD_GRASS := 25
const RUSH := 26
const LICHEN := 27
const FERN := 28
const STEPPE := 29
const LIMIT := 30

static func make(kind: int, far := false) -> RefCounted:
	var p := Carving.new()
	match kind:
		CACTUS: _saguaro(p,far)
		ACACIA: _acacia(p,far)
		CANOPY: _canopy(p,far)
		PALM: _palm(p,far)
		SNOW_PINE: _spruce(p,far)
		MANGROVE: _mangrove(p,far)
		ICE_ROCK, SANDSTONE: _crag(p,kind == ICE_ROCK,far)
		RUSH, GOLD_GRASS, STEPPE: _tuft(p,kind)
		LICHEN: _lichen(p)
		FERN: _fronds(p,Vector3.ZERO,5,0.42,0.21)
	return p

static func _saguaro(p, far: bool) -> void:
	var c := Color("3e9563")
	if far:
		p.box(Vector3(0,0.56,0),Vector3(0.24,1.23,0.24),c)
		p.box(Vector3(-0.159,0.46,0),Vector3(0.44,0.147,0.154),c)
		p.box(Vector3(-0.301,0.644,0),Vector3(0.154,0.5,0.154),c)
		return
	p.rings(Vector3.ZERO, [[0.124,-0.086],[0.164,0.931],[0.141,1.137],[0.081,1.198]],
		[c,c.lightened(0.07),c.lightened(0.15)],7)
	for s in [-1,1]:
		var base := Vector3(0.314*s,0.492+0.127*s,0.034)
		var height: float = 0.464 if s==-1 else 0.389
		p.beam(base-Vector3(0.278*s,0.119,0),base,0.148,c)
		p.rings(base,[[0.089,-0.049],[0.101,height-0.076],[0.064,height]],[c,Color("80b95f")],6)
		p.rings(base+Vector3(0,height,0),[[0.041,0],[0.075,0.075],[0.026,0.102]],[Color("dc4961"),Color("ffcb64")],5)
	p.rings(Vector3(0.042,1.175,0.01),[[0.064,0],[0.099,0.085],[0.047,0.132]],[Color("ee5066"),Color("ffdf59")],6)

static func _acacia(p, far: bool) -> void:
	var bark := Color("72422c")
	var leaves := Color("849a30")
	if far:
		p.box(Vector3(0,0.55,0),Vector3(0.141,1.17,0.141),bark)
		p.rings(Vector3.ZERO,[[0.568,0.998],[0.704,1.19],[0.348,1.393]],[leaves,Color("b4c53d")],5)
		return
	p.beam(Vector3(-0.061,-0.104,0), Vector3(0.076,0.686,0),0.141,bark)
	for j in 3:
		var a := TAU*j/3.0
		var pos := Vector3(cos(a)*0.346,0.908+0.128*j,sin(a)*0.346)
		p.beam(Vector3(0.05,0.55,0),pos+Vector3.UP*0.175,0.082,bark)
		var c := leaves.lightened(j*0.065)
		p.rings(pos, [[0.196,0],[0.438,0.086],[0.337,0.241],[0.191,0.284]],
			[c.darkened(0.23),c,Color("b6c442")],6,Basis.IDENTITY,0.15)

static func _canopy(p, far: bool) -> void:
	var c := Color("177b55")
	var bark := Color("674331")
	if far:
		p.box(Vector3(0,0.497,0),Vector3(0.18,1.14,0.18),bark)
		p.rings(Vector3.ZERO,[[0.334,0.567],[0.653,1.16],[0.513,1.777],[0.198,1.98]],[c,c.lightened(0.058),Color("4eaf4c")],5)
		return
	p.rings(Vector3.ZERO,[[0.22,-0.1],[0.123,0.364],[0.086,1.52]],[bark],6)
	p.rings(Vector3.ZERO,[[0.306,0.856],[0.565,1.374],[0.413,1.833],[0.161,2.04]],
		[c.darkened(0.24),c,Color("4ab554")],7,Basis.IDENTITY,0.27)
	for j in 3:
		var a := TAU*j/3.0
		var v := Vector3(cos(a),0,sin(a))
		var origin := v*0.361+Vector3.UP*(0.628+0.152*j)
		p.beam(Vector3.UP*0.52, origin+Vector3.UP*0.23,0.092,bark)
		p.rings(origin,[[0.149,0],[0.33,0.28],[0.244,0.591],[0.1,0.688]],
			[c.darkened(0.23),c,Color("3b9f48")],5,Basis.IDENTITY,0.361)
		p.beam(origin+v*0.229,origin+v*0.283+Vector3.DOWN*0.32,0.029,c)

static func _fronds(p, center: Vector3, count: int, span: float, rise: float) -> void:
	for j in count:
		var rot := Basis(Vector3.UP,j*TAU/count)
		var c := Color("389a43") if j%2 else Color("73bb42")
		var mid := center+rot*Vector3(0,rise+0.08*cos(j*7.91),span*0.58)
		var tip := center+rot*Vector3(0,rise*0.24,span)
		var left := mid+rot*Vector3(-span*0.186,-0.05,0)
		var right := mid+rot*Vector3(span*0.186,-0.05,0)
		p.face([center,right,mid],c)
		p.face([mid,right,tip],c)
		p.face([center,mid,left],c.lightened(0.07))
		p.face([left,mid,tip],c.lightened(0.07))
		p.face([tip,right,center],c.darkened(0.16))
		p.face([tip,center,left],c.darkened(0.16))

static func _palm(p, far: bool) -> void:
	var bark := Color("975b33")
	var top := Vector3(0.265,1.418,0.081)
	p.beam(Vector3(0,-0.122,0),top,0.126,bark)
	if far:
		p.rings(top, [[0.564,-0.034],[0.392,0.236],[0.124,0.269]], [Color("298742"),Color("6dbd37")],6)
		return
	_fronds(p,top,7,0.804,0.264)
	for j in 3:
		var v := Vector3(cos(2.1*j),0,sin(2.1*j))*0.123
		p.rings(top+v,[[0.053,-0.195],[0.102,-0.119],[0.064,0]], [Color("a26a29"),Color("d89233")],5)

static func _spruce(p, far: bool) -> void:
	var c := Color("30636a")
	var snow := Color("e4f7ff")
	p.rings(Vector3.ZERO,[[0.097,-0.1],[0.072,0.71]],[Color("564433")],5)
	if far:
		p.rings(Vector3.ZERO,[[0.48,0.376],[0.319,0.967],[0,1.75]],[c,snow],5)
		return
	for j in 3:
		var r := 0.488-0.073*j
		var base := 0.322+0.365*j
		p.rings(Vector3.UP*base,[[r,0],[r*0.86,0.126],[r*0.954,0.144],[0,0.876-0.047*j]],
			[c,Color("9abad1"),snow],7,Basis(Vector3.UP,0.22*j))

static func _mangrove(p, far: bool) -> void:
	var c := Color("367e51")
	var bark := Color("754831")
	if far:
		p.box(Vector3(0,0.301,0),Vector3(0.198,0.825,0.198),bark)
		p.rings(Vector3.ZERO,[[0.455,0.546],[0.543,0.863],[0.213,1.219]],[c,Color("7eb745")],6)
		return
	for j in 5:
		var v := Vector3(cos(TAU*j/5),0,sin(TAU*j/5))
		p.beam(Vector3.UP*0.599,v*0.349+Vector3.UP*0.225,0.09,bark)
		p.beam(v*0.349+Vector3.UP*0.26,v*0.405+Vector3.DOWN*0.136,0.076,bark)
	p.rings(Vector3.ZERO,[[0.14,0.331],[0.104,0.808]],[bark],6)
	for j in 2:
		p.rings(Vector3(-0.192+0.335*j,0.559+j*0.144,0),[[0.312,0],[0.429,0.197],[0.275,0.439],[0.126,0.514]],
			[c.darkened(0.109),c,Color("7fb941")],6,Basis.IDENTITY,0.234)

static func _crag(p, snow: bool, far: bool) -> void:
	var c := Color("66859c") if snow else Color("ac5837")
	var cap := Color("edfaff") if snow else Color("efb45d")
	for j in (1 if far else 2):
		var r := 0.403-j*0.143
		var h := 0.841-j*0.437
		var pos:=Vector3(-0.133+j*0.431,0,j*0.157)
		if snow:
			p.rings(pos,[[r,-0.088],[r*0.84,h*0.443],[r*0.711,h*0.645],[0.065,h]],
				[c.darkened(0.15),c,cap],5,Basis(Vector3.BACK,0.24),0.0 if far else 0.26)
		else:
			p.rings(pos,[[r,-0.086],[r*0.772,h*0.442],[r*0.664,h*0.623],[r*0.736,h*0.725],[r*0.606,h]],
				[c,c.lightened(0.111),c.darkened(0.114),Color("cc7943"),cap],6)

static func _tuft(p, kind: int) -> void:
	var marsh := kind == RUSH
	var dry := kind == STEPPE
	for j in 5:
		var v := Vector3((j-2)*0.080,0,0.141*sin(j*9.21))
		var h := (0.589 if marsh else (0.205 if dry else 0.315))+0.066*cos(j*1.91)
		var rot := Basis(Vector3.BACK,(2-j)*0.147)
		var c:=Color("729b39") if marsh else (Color("c18a45") if dry else Color("dbb035"))
		p.rings(v,[[0.046,-0.057],[0,h]],[c.lightened(j*0.057)],3,rot)
		if j%2 and not dry:
			var tip := Color("994d29") if marsh else Color("ffe16a")
			p.rings(v,[[0.035,h*0.711],[0.032,h*1.12]],[tip],4,rot)

static func _lichen(p) -> void:
	for j in 3:
		var pos := Vector3(j*0.137-0.144,0,0.103*cos(j*3.4))
		p.rings(pos,[[0.141,-0.06],[0.152,0.047],[0.079,0.146+0.057*j]],
			[Color("837a40"),Color("ba624a") if j==2 else Color("ac9f4f")],5)
