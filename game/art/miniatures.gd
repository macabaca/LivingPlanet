## Hand-shaped miniatures, all in tile units. Front faces point south (+Z).
extends RefCounted

const Carving = preload("res://art/carving.gd")
const DYE := Color(1,1,1,0.5)
const PLASTER := Color("ffebc1")
const OAK := Color("a86437")
const BEAM := Color("673a2a")
const IRON := Color("354353")
const BRASS := Color("ffc050")
const GLASS := Color("ffde79")
const SNOW := Color("fff8e5")
const ROCK := Color("75818c")

static func distant_tree(variation: int) -> RefCounted:
	var p := Carving.new()
	var c: Color = [Color("419269"),Color("72a437"),Color("70ac32"),Color("eea238")][variation]
	p.rings(Vector3.ZERO,[[0.09,-0.18],[0.085,0.46]],[BEAM],4)
	if variation < 2:
		p.rings(Vector3.ZERO,[[0.46,0.29],[0.342,0.98],[0,1.71]],[c,c.lightened(0.14)],5)
	else:
		p.rings(Vector3.ZERO,[[0.24,0.29],[0.576,0.72],[0.37,1.31],[0,1.51]],[c.darkened(0.15),c,c.lightened(0.13)],5)
	return p

static func fir(blue: bool) -> RefCounted:
	var p := Carving.new()
	var c := Color("287e68") if blue else Color("51953c")
	p.rings(Vector3.ZERO, [[0.104,-0.21],[0.062,0.9]], [BEAM], 5)
	for j in 3:
		var r := 0.48-j*0.072
		var h := 0.31+j*0.33
		p.rings(Vector3.ZERO, [[r*0.84,h],[r,h+0.09],[0,h+0.84-j*0.06]], [c.darkened(0.22),c], 8, Basis(Vector3.UP, j*0.4))
		c = c.lerp(Color("8dd862") if blue else Color("b3da50"), 0.27)
	return p

static func crown(p: RefCounted, pos: Vector3, r: float, h: float, c: Color) -> void:
	p.rings(pos, [[r*0.42,-h*0.5],[r,-h*0.12],[r*0.85,h*0.31],[r*0.38,h*0.5]],
		[c.darkened(0.23),c,c.lightened(0.10),c.lightened(0.18)], 6, Basis.IDENTITY, 0.31)

static func tree(amber: bool) -> RefCounted:
	var p := Carving.new()
	var c := Color("eba239") if amber else Color("73b938")
	p.rings(Vector3.ZERO, [[0.12,-0.2],[0.075,0.9]], [OAK], 6)
	p.beam(Vector3(0,0.29,0),Vector3(-0.27,0.7,0),0.077,OAK)
	crown(p,Vector3(0.09,0.99,-0.08),0.48,0.99,c)
	crown(p,Vector3(-0.26,0.80,0.10),0.32,0.60,c.darkened(0.1))
	return p

static func crag() -> RefCounted:
	var p := Carving.new()
	p.rings(Vector3(-0.14,0,0),[[0.41,-0.18],[0.43,0.26],[0.31,0.57],[0.14,0.78]],
		[Color("636877"),Color("8b969c"),Color("b8bdba"),Color("dde0d9")],5, Basis(Vector3.BACK,0.14),0.28)
	p.rings(Vector3(0.21,0,0.19),[[0.32,-0.09],[0.26,0.21],[0.13,0.39]],
		[ROCK,Color("a3afb3"),Color("bfcad0")],6, Basis.IDENTITY,0.3)
	p.rings(Vector3(0.30,0,-0.21),[[0.16,-0.1],[0.15,0.11],[0.09,0.15]],[ROCK,Color("bec9c9")],5)
	return p

static func meadow(bloom: bool) -> RefCounted:
	var p := Carving.new()
	for i in 4:
		var pos := Vector3((i-1.5)*0.12,0,0.13*sin(i*2.8))
		var height := 0.21 + 0.08*cos(3*i)
		p.rings(pos, [[0.052,-0.04],[0,height]], [Color("679f37") if i%2 else Color("a7ce49")],3,Basis(Vector3.BACK,(1.5-i)*0.31))
		if bloom and i < 3:
			p.box(pos+Vector3(0,height*0.68,0), Vector3(0.12,0.09,0.12),BRASS if i==1 else SNOW, Basis(Vector3.UP,1.7*i))
	return p

static func farm(wheat: bool) -> RefCounted:
	var p := Carving.new()
	p.box(Vector3(0,0.013,0),Vector3(0.99,0.11,0.99),Color("95532e"))
	for x in [-0.48,0.48]:
		for z in [-0.48,0.48]:
			p.box(Vector3(x,0.12,z),Vector3(0.068,0.31,0.068),OAK)
	p.box(Vector3(0,0.18,-0.48),Vector3(1.0,0.072,0.047),Color("d4a16c"))
	for i in 4:
		var dx := (i-1.5)*0.233
		var leaf := Color("bfd644") if wheat else Color("84ba35")
		p.box(Vector3(dx,0.093,0), Vector3(0.168,0.11,0.91),leaf.darkened(0.22))
		for j in 5:
			var y := 0.225+0.035*sin(i*7+j*8)
			var head := Color("ffcb43") if (i+j)%2 else Color("ffe17a")
			var pos := Vector3(dx,y,(j-2)*0.178)
			if wheat:
				p.box(pos,Vector3(0.122,0.21,0.131),head,Basis(Vector3.BACK,sin(i+j)*0.18))
			else:
				p.rings(pos,[[0.078,-0.10],[0.107,-0.02],[0.060,0.04]], [leaf,leaf.lightened(0.18)],5)
	return p

static func hut(c: Color) -> RefCounted:
	var p := Carving.new()
	# Stone plinth, plaster walls and timber frame.
	p.box(Vector3(0,-0.053,0),Vector3(1.13,0.36,0.95),ROCK)
	p.box(Vector3(0,0.451,0),Vector3(1.0,0.7,0.85),PLASTER)
	p.box(Vector3(0,0.157,0),Vector3(1.07,0.096,0.90),OAK)
	p.box(Vector3(0,0.71,0),Vector3(1.07,0.10,0.90),BEAM)
	for s in [-1,1]:
		p.face([Vector3(s*0.5,0.78,0.425*s),Vector3(-s*0.5,0.78,0.425*s),Vector3(0,1.27,0.425*s)], PLASTER)
		for z in [-0.414,0.414]:
			p.box(Vector3(s*0.48,0.40,z),Vector3(0.079,0.72,0.08),BEAM)
		p.box(Vector3(s*0.51,0.47,0),Vector3(0.062,0.32,0.31),OAK)
		p.box(Vector3(s*0.53,0.47,0),Vector3(0.06,0.235,0.205),GLASS)
		p.box(Vector3(s*0.32,0.45,0.428),Vector3(0.153,0.228,0.041),IRON)
		p.box(Vector3(s*0.32,0.45,0.452),Vector3(0.09,0.15,0.026),GLASS)
		# Painted overlapping courses, ridge and deep shadow under the eaves.
		var rot := Basis(Vector3.BACK, -s*0.786)
		p.box(Vector3(s*0.301,0.955,0),Vector3(0.911,0.086,1.131),BEAM,rot)
		for j in 3:
			p.box(Vector3(s*(0.535-j*0.202),0.856+j*0.202,0),
				Vector3(0.32,0.091,1.16), c.darkened(0.074*(2-j)),rot)
	p.box(Vector3(0,1.349,0),Vector3(0.143,0.125,1.22),c.lightened(0.2))
	p.box(Vector3(0,0.341,0.444),Vector3(0.314,0.46,0.086),BEAM)
	p.box(Vector3(0,0.334,0.49),Vector3(0.232,0.42,0.045),OAK)
	p.box(Vector3(0,0.052,0.547),Vector3(0.416,0.154,0.21),Color("ccab84"))
	p.box(Vector3(0,0.932,0.421),Vector3(0.156,0.156,0.052),IRON,Basis(Vector3.BACK,PI*0.25))
	p.box(Vector3(0.319,1.155,-0.239),Vector3(0.161,0.474,0.165),PLASTER)
	p.box(Vector3(0.319,1.404,-0.239),Vector3(0.207,0.094,0.208),IRON)
	return p

static func windmill(c: Color) -> RefCounted:
	var p := Carving.new()
	var pos := Vector3.ZERO
	p.rings(pos,[[0.664,-0.28],[0.659,0.24],[0.56,0.32],[0.408,1.78]],
		[ROCK,IRON,PLASTER],10)
	p.rings(pos,[[0.626,0.80],[0.631,0.86],[0.585,0.97],[0.509,1.04]], [BEAM,OAK,c],10)
	p.rings(pos,[[0.447,1.53],[0.444,1.69],[0.644,1.80],[0.513,1.945],[0.18,2.31],[0,2.44]],
		[c,BEAM,c.darkened(0.17),c,c.lightened(0.08)],10)
	p.box(Vector3(0,0.355,0.554),Vector3(0.372,0.656,0.14),BEAM)
	p.box(Vector3(0,0.345,0.604),Vector3(0.253,0.62,0.095),OAK)
	for j in range(6):
		var yaw := Basis(Vector3.UP, j*PI/3)
		p.box(yaw * Vector3(0,1.29,0.438),Vector3(0.151,0.256,0.071),IRON,yaw)
		p.box(yaw * Vector3(0,1.29,0.482),Vector3(0.084,0.167,0.034),GLASS,yaw)
	p.box(Vector3(0,1.56,0.555),Vector3(0.162,0.162,0.42),BEAM)
	p.beam(Vector3(0,2.29,0),Vector3(0,2.956,0),0.057,OAK)
	p.box(Vector3(0,2.95,0),Vector3.ONE*0.113,BRASS)
	return p

const HEARTH := Vector3(0.221,0.097,0.356)
const CAMP_FLAG := Vector3(0.428,2.086,-0.403)
static func campsite() -> RefCounted:
	var p := Carving.new()
	# Worn earth, woven tent with an open doorway and crossed ridge poles.
	p.rings(Vector3.ZERO,[[0.651,-0.137],[0.668,0.026],[0.578,0.052]],
		[OAK,Color("c4a46a")],9)
	var tent := Vector3(-0.24,0.038,-0.18)
	var canvas:=Color("f7da99")
	for s in [-1,1]:
		var slant:=Basis(Vector3.BACK,0.505*s)
		p.box(tent+Vector3(0.226*s,0.416,0),Vector3(0.052,0.97,0.914),canvas,slant)
		p.box(tent+Vector3(0.178*s,0.537,0),Vector3(0.061,0.276,0.928),DYE,slant)
		for z in [-0.432,0.432]:
			p.beam(tent+Vector3(s*0.468,-0.117,z),tent+Vector3(-s*0.079,0.985,z),0.057,BEAM)
		p.box(tent+Vector3(s*0.451,0.078,0),Vector3(0.066,0.07,0.977),OAK)
	p.box(tent+Vector3(0,0.851,0),Vector3(0.065,0.068,1.14),BEAM)
	p.face([tent+Vector3(-0.446,0,-0.424),tent+Vector3(0.446,0,-0.424),tent+Vector3(0,0.857,-0.424)],canvas)
	p.face([tent+Vector3(0.446,0,0.414),tent+Vector3(-0.446,0,0.414),tent+Vector3(0,0.857,0.414)],Color("562e26"))
	for side in [-1,1]:
		p.beam(tent+Vector3(side*0.336,0.01,0.428),tent+Vector3(side*0.023,0.742,0.428),0.118,canvas,0.075)
	# A national pennant on a pegged mast and several stacked logs.
	p.beam(CAMP_FLAG-Vector3.UP*2.169,CAMP_FLAG+Vector3.UP*0.12,0.065,OAK)
	p.box(CAMP_FLAG+Vector3.UP*0.101,Vector3.ONE*0.115,BRASS)
	p.box(CAMP_FLAG-Vector3.UP*1.949,Vector3(0.189,0.217,0.187),BEAM)
	for j in 3:
		var start := Vector3(0.427+0.156*(j%2)-0.087*(j/2),0.105+0.136*(j/2),-0.355)
		if j==2: start.x=0.506
		p.rings(start,[[0.073,0],[0.073,0.457]],[OAK,PLASTER],7,Basis(Vector3.RIGHT,PI*0.5))
	for j in 8:
		var r := Basis(Vector3.UP,TAU*j/8.0)
		p.box(HEARTH+r*Vector3(0.186,-0.032,0),Vector3(0.077,0.127,0.116),ROCK if j%2 else Color("ad9a86"),r)
	for j in 3:
		p.box(HEARTH+Vector3.UP*(0.019*j),Vector3(0.361,0.08,0.077),BEAM,Basis(Vector3.UP,j*TAU/3.0))
	return p

static func flame() -> RefCounted:
	var p := Carving.new()
	p.rings(Vector3.ZERO,[[0.089,0],[0.172,0.113],[0.127,0.249],[0,0.463]],
		[Color("ff5830"),Color("ff9124"),Color("ffbb3d")],6,Basis(Vector3.BACK,0.114),0.271)
	for j in 3:
		var v := Basis(Vector3.UP,j*TAU/3)*Vector3(0,0,0.106)
		p.rings(v,[[0.043,0.036],[0.079,0.096],[0,0.29+0.04*j]],
			[Color("ffe457"),Color("fff298")],4,Basis(Vector3.BACK,-0.164))
		p.box(Vector3(v.x,0.434+0.072*j,v.z),Vector3.ONE*0.034,Color("ffd85c"),Basis(Vector3.BACK,0.718))
	return p

static func roundhouse() -> RefCounted:
	var p := Carving.new()
	var v := Vector3.ZERO
	p.rings(v,[[0.622,-0.215],[0.611,0.115],[0.558,0.164],[0.54,0.652],[0.55,0.798]],
		[ROCK,BEAM,PLASTER,DYE],10)
	for i in 8:
		var r := Basis(Vector3.UP,i*TAU/8.0)
		p.box(r*Vector3(0,0.455,0.524),Vector3(0.052,0.648,0.058),OAK,r)
	p.rings(v,[[0.724,0.767],[0.749,0.855],[0.51,1.12],[0.164,1.325],[0.086,1.357]],
		[BEAM,DYE.darkened(0.102),DYE,BRASS],10)
	p.box(Vector3(0,0.367,0.548),Vector3(0.344,0.54,0.09),BEAM)
	p.box(Vector3(0,0.359,0.588),Vector3(0.231,0.491,0.058),OAK)
	p.box(Vector3(0,0.124,0.632),Vector3(0.382,0.102,0.213),ROCK)
	return p

static func guildhall() -> RefCounted:
	var p := Carving.new()
	p.box(Vector3(0,0.25,0),Vector3(1.18,0.946,1.024),Color("c8b496"))
	p.box(Vector3(0,0.734,0),Vector3(1.212,0.112,1.06),BEAM)
	p.box(Vector3(0,1.053,0),Vector3(1.102,0.594,0.954),PLASTER)
	p.box(Vector3(0,1.344,0),Vector3(1.29,0.117,1.10),BEAM)
	p.rings(Vector3.ZERO,[[0.95,1.381],[0.576,1.795],[0.161,1.966]], [DYE,DYE.darkened(0.091)],4,Basis(Vector3.UP,PI*0.25))
	p.box(Vector3(-0.361,1.736,-0.166),Vector3(0.195,0.66,0.18), ROCK)
	p.box(Vector3(-0.361,2.069,-0.166),Vector3(0.232,0.097,0.233), IRON)
	for s in [-1,1]:
		for x in [-0.432,0,0.432]:
			p.box(Vector3(x,1.052,0.484*s),Vector3(0.063,0.535,0.056),OAK)
		for x in [-0.22,0.22]:
			p.box(Vector3(x,1.056,0.482*s),Vector3(0.181,0.275,0.052),IRON)
			p.box(Vector3(x,1.056,0.503*s),Vector3(0.117,0.227,0.041),GLASS)
		p.box(Vector3(s*0.557,1.047,0),Vector3(0.034,0.548,0.317),DYE)
		p.box(Vector3(s*0.582,1.087,0),Vector3(0.035,0.146,0.146),BRASS,Basis(Vector3.RIGHT,PI*0.25))
	p.box(Vector3(0,0.331,0.531),Vector3(0.52,0.719,0.09),BEAM)
	p.box(Vector3(0,0.322,0.591),Vector3(0.37,0.604,0.079),OAK)
	p.box(Vector3(0,0.682,0.577),Vector3(0.841,0.092,0.459),DYE,Basis(Vector3.RIGHT,0.359))
	return p

static func fortress() -> RefCounted:
	var p := Carving.new()
	var v := Vector3.ZERO
	var ashlar := Color("b4b5b0")
	p.rings(v,[[0.712,-0.217],[0.713,0.27],[0.563,0.52],[0.466,1.898],[0.714,2.096],[0.717,2.326]],
		[ROCK,ashlar,ashlar,ROCK,ashlar],8)
	for j in 8:
		var r := Basis(Vector3.UP,j*TAU/8)
		p.box(r*Vector3(0,2.414,0.575),Vector3(0.296,0.282,0.211),ashlar,r)
		p.box(r*Vector3(0,1.38,0.516),Vector3(0.085,0.342,0.065),IRON,r)
		if j%2==0:
			p.box(r*Vector3(0,1.735,0.554),Vector3(0.336,0.734,0.058),DYE,r)
			p.box(r*Vector3(0,1.831,0.604),Vector3(0.159,0.159,0.08),BRASS,r*Basis(Vector3.BACK,PI/4))
	p.rings(v,[[0.471,2.25],[0.459,2.676],[0.535,2.743],[0.041,3.327]], [PLASTER,BEAM,DYE],8)
	p.box(Vector3(0,3.36,0),Vector3.ONE*0.165,BRASS)
	return p

static func shrine(dome: bool) -> RefCounted:
	var p := Carving.new()
	p.box(Vector3(0,-0.048,0),Vector3(1.36,0.432,1.36),ROCK)
	p.box(Vector3(0,0.227,0),Vector3(1.229,0.135,1.229),PLASTER)
	p.box(Vector3(0,0.836,0),Vector3(0.746,1.175,0.746),DYE.darkened(0.162))
	for j in 4:
		var rot:=Basis(Vector3.UP,j*PI/2.0)
		p.box(rot*Vector3(0.48,0.841,0.48),Vector3(0.146,1.289,0.146),PLASTER)
		p.box(rot*Vector3(0,0.859,0.404),Vector3(0.242,0.858,0.056),BEAM)
		p.box(rot*Vector3(0,0.938,0.436),Vector3(0.13,0.564,0.037),GLASS)
	p.box(Vector3(0,1.449,0),Vector3(1.281,0.139,1.281),BRASS)
	if dome:
		p.rings(Vector3.ZERO,[[0.627,1.506],[0.628,1.713],[0.561,1.994],[0.36,2.201],[0.155,2.312],[0.049,2.613]],
			[PLASTER,DYE.darkened(0.122),DYE,DYE,BRASS],10)
	else:
		p.rings(Vector3.ZERO,[[1.079,1.506],[0.449,1.887],[0.452,2.112],[0.67,2.148],[0.059,2.804]],
			[DYE,PLASTER,BRASS,DYE],4,Basis(Vector3.UP,PI*0.25))
	p.box(Vector3(0,2.788 if not dome else 2.615,0),Vector3.ONE*0.181,BRASS,Basis(Vector3.BACK,PI/4))
	return p

static func sails(c: Color) -> RefCounted:
	var p := Carving.new()
	for j in 4:
		var roll := Basis(Vector3.BACK,j*PI/2)
		p.box(roll*Vector3(0,0.578,0),Vector3(0.084,1.169,0.085),BEAM,roll)
		p.box(roll*Vector3(0.121,0.674,-0.023),Vector3(0.224,0.703,0.049),SNOW,roll)
		p.box(roll*Vector3(0.121,1.059,-0.023),Vector3(0.238,0.146,0.063),c,roll)
		for k in 3:
			p.box(roll*Vector3(0.125,k*0.24+0.33,0.003),Vector3(0.235,0.031,0.04),Color("ca9553"),roll)
	p.rings(Vector3.ZERO,[[0.169,-0.08],[0.181,0.06],[0.104,0.147]], [IRON,BRASS,OAK],8,Basis(Vector3.RIGHT,PI*0.5))
	return p

static func banner(c: Color) -> RefCounted:
	var p := Carving.new()
	p.box(Vector3(0.165,-0.143,0),Vector3(0.34,0.313,0.036),c)
	p.box(Vector3(0.435,-0.138,-0.061),Vector3(0.257,0.297,0.042),c.lightened(0.1),Basis(Vector3.UP,0.45))
	p.box(Vector3(0.648,-0.145,-0.079),Vector3(0.219,0.273,0.039),c.darkened(0.07),Basis(Vector3.UP,-0.292))
	p.box(Vector3(0.175,-0.151,0),Vector3(0.131,0.131,0.048),SNOW,Basis(Vector3.BACK,PI*0.25))
	return p

static func granary(c: Color) -> RefCounted:
	var p := Carving.new()
	p.rings(Vector3.ZERO,[[0.68,-0.25],[0.68,0.18],[0.65,0.24],[0.61,1.22]], [ROCK,BEAM,Color("c9894d")],12)
	for j in 12:
		var rot := Basis(Vector3.UP,j*TAU/12)
		p.box(rot*Vector3(0,0.70,0.618),Vector3(0.05,1.0,0.082),OAK,rot)
	for y in [0.396,1.025]:
		p.rings(Vector3.ZERO,[[0.677,y],[0.673,y+0.079]],[IRON],12)
	p.rings(Vector3.ZERO,[[0.791,1.19],[0.811,1.29],[0.512,1.56],[0.226,1.682]], [BEAM,Color("e49f34"),Color("fed75b")],12)
	p.rings(Vector3.ZERO,[[0.247,1.68],[0.242,1.84],[0.32,1.876],[0,2.098]],[PLASTER,BEAM,c],8)
	p.box(Vector3(0,0.55,0.659),Vector3(0.58,0.86,0.102),BEAM)
	p.box(Vector3(0,0.55,0.709),Vector3(0.473,0.79,0.067),c)
	p.beam(Vector3(-0.224,0.204,0.756),Vector3(0.224,0.868,0.756),0.073,PLASTER)
	p.beam(Vector3(0.224,0.204,0.756),Vector3(-0.224,0.868,0.756),0.073,PLASTER)
	for i in 3:
		p.box(Vector3(0.56,0.114+0.19*i,0.485),Vector3(0.393,0.212,0.31),Color("e6ad4b"))
		p.box(Vector3(0.56,0.114+0.19*i,0.485),Vector3(0.045,0.23,0.326),OAK)
	return p

static func watch(c: Color) -> RefCounted:
	var p := Carving.new()
	p.box(Vector3.ZERO,Vector3(1.0,0.39,1.0),ROCK)
	for j in 4:
		var r := Basis(Vector3.UP,j*PI*0.5)
		p.beam(r*Vector3(0.416,0.096,0.416),r*Vector3(0.342,1.836,0.342),0.124,BEAM)
		p.beam(r*Vector3(0.414,0.156,0.416),r*Vector3(-0.342,1.351,0.342),0.093,OAK)
		p.beam(r*Vector3(-0.414,0.156,0.416),r*Vector3(0.342,1.351,0.342),0.093,OAK)
		p.box(r*Vector3(0.465,2.07,0.465),Vector3(0.088,1.02,0.088),BEAM)
	p.box(Vector3(0,1.476,0),Vector3(1.24,0.168,1.24),BEAM)
	p.box(Vector3(0,1.712,0),Vector3(1.173,0.324,1.173),Color("bf8446"))
	p.box(Vector3(0,1.872,0),Vector3(1.229,0.07,1.229),BEAM)
	p.box(Vector3(0,2.014,0),Vector3(0.363,0.416,0.363),GLASS)
	p.rings(Vector3.ZERO,[[1.02,2.405],[1.036,2.503],[0.467,2.825],[0.121,3.168]], [BEAM,c,c.lightened(0.141)],4,Basis(Vector3.UP,PI*0.25))
	p.box(Vector3(0,3.181,0),Vector3.ONE*0.185,BRASS)
	return p

static func local(c: Color, straw: bool) -> RefCounted:
	var p := Carving.new()
	var skin := Color("e6a067") if straw else Color("ffca92")
	p.box(Vector3(0,0.243,0),Vector3(0.261,0.251,0.188),c)
	p.box(Vector3(0,0.15,0),Vector3(0.224,0.119,0.171),IRON)
	p.box(Vector3(0,0.373,0),Vector3(0.263,0.069,0.233),SNOW)
	p.box(Vector3(0,0.519,0),Vector3(0.312,0.271,0.276),skin)
	p.box(Vector3(0,0.615,-0.042),Vector3(0.331,0.166,0.305),BEAM)
	for i in [-1,1]:
		p.box(Vector3(i*0.078,0.503,0.141),Vector3(0.036,0.056,0.022),IRON)
		p.box(Vector3(i*0.157,0.537,-0.054),Vector3(0.032,0.147,0.177),BEAM)
		p.box(Vector3(i*0.159,0.306,0.003),Vector3(0.081,0.145,0.115),c.lightened(0.14))
		p.box(Vector3(i*0.159,0.216,0.016),Vector3(0.077,0.083,0.105),skin)
	if straw:
		p.rings(Vector3.ZERO,[[0.278,0.611],[0.287,0.653],[0.171,0.69],[0.143,0.775]],
			[OAK,Color("fbc447"),Color("f2b730"),Color("ffdf89")],9)
		p.rings(Vector3.ZERO,[[0.186,0.676],[0.179,0.72]],[c],9)
	else:
		p.rings(Vector3.ZERO,[[0.232,0.601],[0.24,0.664],[0.204,0.742],[0.093,0.799]],[c.darkened(0.1),c,c],8)
		p.box(Vector3(0,0.79,0),Vector3.ONE*0.11,SNOW)
	return p

static func walker() -> RefCounted:
	# One 24-triangle silhouette instead of articulated limbs for distant crowds.
	var p:=Carving.new()
	p.rings(Vector3.ZERO,[[0.111,0.006],[0.184,0.345],[0.143,0.445],[0.195,0.606],[0.117,0.808]],
		[DYE,DYE.darkened(0.093),Color("f1b581"),DYE],4,Basis(Vector3.UP,0.785))
	return p

static func pack(food: bool) -> RefCounted:
	var p := Carving.new()
	if food:
		p.rings(Vector3(0,0.22,-0.192),[[0.112,0],[0.138,0.18],[0.107,0.266]], [OAK,BRASS,Color("ffdd69")],7)
	else:
		for j in 3:
			p.rings(Vector3(-0.247,0.215+0.107*j,-0.175),[[0.059,0],[0.059,0.47]], [OAK,PLASTER],6,Basis(Vector3.BACK,-PI/2))
		p.box(Vector3(0,0.32,-0.168),Vector3(0.064,0.347,0.145),BEAM)
	return p

static func implement(axe: bool) -> RefCounted:
	var p := Carving.new()
	p.box(Vector3(0,0.104,0),Vector3(0.041,0.442,0.041),OAK)
	if axe:
		p.box(Vector3(0,0.307,0.053),Vector3(0.079,0.096,0.207),IRON)
		p.box(Vector3(0,0.302,0.148),Vector3(0.067,0.159,0.054),Color("dce6ec"))
	else:
		p.box(Vector3(0,0.299,0.007),Vector3(0.127,0.139,0.263),IRON)
		p.box(Vector3(0,0.299,0.144),Vector3(0.134,0.143,0.035),BRASS)
	return p

static func vocation(soldier: bool) -> RefCounted:
	var p := Carving.new()
	if soldier:
		p.rings(Vector3.ZERO,[[0.254,0.581],[0.259,0.649],[0.198,0.792],[0.111,0.827]], [IRON,ROCK,BRASS],8)
		p.box(Vector3(0,0.831,0),Vector3(0.074,0.089,0.271),DYE)
		p.box(Vector3(-0.179,0.303,0.158),Vector3(0.235,0.301,0.044),IRON)
		p.box(Vector3(-0.179,0.303,0.185),Vector3(0.182,0.259,0.021),DYE)
		p.box(Vector3(-0.179,0.303,0.204),Vector3(0.092,0.092,0.024),BRASS,Basis(Vector3.BACK,PI*0.25))
		p.box(Vector3(0.236,0.314,0.083),Vector3(0.04,0.542,0.04),OAK)
		p.rings(Vector3(0.236,0.578,0.083),[[0.072,0],[0,0.203]], [IRON],4)
	else:
		p.rings(Vector3.ZERO,[[0.236,0.59],[0.246,0.661],[0.159,0.829],[0.051,0.96]], [BRASS,DYE,SNOW],7)
		p.rings(Vector3.ZERO,[[0.199,0.081],[0.141,0.353]], [SNOW],7)
		p.box(Vector3(0.239,0.438,0.074),Vector3(0.041,0.796,0.041),OAK)
		p.box(Vector3(0.239,0.856,0.074),Vector3.ONE*0.131,BRASS,Basis(Vector3.BACK,PI*0.25))
	return p

static func coronet() -> RefCounted:
	var p := Carving.new()
	var gold := Color("ffb829")
	p.rings(Vector3.ZERO,[[0.229,0.655],[0.227,0.758],[0.209,0.795]],[gold,Color("ffe675")],10)
	for j in 6:
		var base := Basis(Vector3.UP,j*TAU/6)*Vector3(0,0.718,0.186)
		p.rings(base,[[0.081,0],[0.018,0.197]],[gold],5)
		p.box(base+Vector3.UP*0.19,Vector3.ONE*0.044,Color("fff0a4"))
	p.box(Vector3(0,0.733,0.217),Vector3.ONE*0.079,Color("ec2746"),Basis(Vector3.BACK,PI/4))
	return p

static func beast(wolf: bool) -> RefCounted:
	var p := Carving.new()
	var fur := Color("556478") if wolf else Color("cc7832")
	var shade := IRON if wolf else OAK
	var y := 0.347 if wolf else 0.563
	p.box(Vector3(0,y,0),Vector3(0.308,0.312,0.662),fur)
	p.box(Vector3(0,y-0.137,0),Vector3(0.244,0.116,0.532),PLASTER)
	var head := Vector3(0,y+(0.116 if wolf else 0.456),0.41)
	p.beam(Vector3(0,y,0.193),head,0.238,fur)
	p.box(head,Vector3(0.295,0.281,0.328),fur)
	p.box(head+Vector3(0,-0.056,0.174),Vector3(0.181,0.157,0.207),PLASTER)
	p.box(head+Vector3(0,-0.021,0.271),Vector3(0.123,0.095,0.072),IRON)
	for i in [-1,1]:
		p.box(head+Vector3(0.113*i,0.032,0.16),Vector3(0.051,0.05,0.029),IRON)
		p.rings(head+Vector3(0.112*i,0.109,-0.053),[[0.078,0],[0.025,0.179]],[shade],4,Basis(Vector3.BACK,-i*0.51))
		if not wolf:
			p.beam(head+Vector3(i*0.051,0.112,-0.082), head+Vector3(i*0.219,0.424,-0.241),0.049,BEAM)
			p.beam(head+Vector3(i*0.131,0.258,-0.156),head+Vector3(i*0.117,0.382,-0.073),0.044,BEAM)
			p.box(Vector3(i*0.156,y+0.026,0.023),Vector3(0.023,0.056,0.087),PLASTER)
			p.box(Vector3(i*0.156,y+0.078,-0.113),Vector3(0.023,0.056,0.087),PLASTER)
	if wolf:
		p.beam(Vector3(0,y+0.077,-0.229),Vector3(0,y-0.057,-0.684),0.152,shade)
		p.box(Vector3(0,y-0.061,-0.676),Vector3.ONE*0.147,SNOW)
	else:
		p.box(Vector3(0,y+0.071,-0.347),Vector3(0.116,0.171,0.099),SNOW)
	return p

static func limb(kind: int) -> RefCounted:
	var p := Carving.new()
	var lng: float = [0.121,0.484,0.296][kind]
	var thickness := 0.081 if kind == 1 else 0.101
	var shade: Color = [IRON,OAK,Color("687687")][kind]
	p.box(Vector3(0,-lng*0.5,0),Vector3(thickness,lng,thickness),shade)
	p.box(Vector3(0,-lng+0.032,0.018),Vector3(thickness*1.153,0.082,thickness+0.041),BEAM if kind == 0 else IRON)
	return p

static func gull(wing: bool) -> RefCounted:
	var p := Carving.new()
	if wing:
		p.beam(Vector3.ZERO,Vector3(0.24,0.097,-0.014),0.052,SNOW,0.185)
		p.beam(Vector3(0.24,0.097,-0.014),Vector3(0.477,0.067,-0.113),0.047,SNOW,0.124)
		p.beam(Vector3(0.477,0.067,-0.113),Vector3(0.571,0.044,-0.169),0.041,IRON,0.083)
	else:
		p.box(Vector3.ZERO,Vector3(0.153,0.121,0.388),SNOW)
		p.box(Vector3(0,0.044,0.177),Vector3.ONE*0.162,SNOW)
		p.box(Vector3(0,0.036,0.279),Vector3(0.061,0.051,0.103),BRASS)
	return p
