## Wooden boats face +Z with y=0 at the waterline. The deck, rig and cargo
## share a single surface. Half-alpha panels use national pigments in cloth.gdshader.
extends RefCounted

const Brush = preload("res://art/carving.gd")
const DYE := Color(1,1,1,0.5)
const OAK := Color("a95c33")
const TAR := Color("482733")
const HONEY := Color("ce8e49")
const DECK := Color("f0b56c")
const CANVAS := Color("fff4d5")
const SEAM := Color("d8b888")
const GOLD := Color("ffbc39")
const STEEL := Color("364957")
const FLASH := Color("fff69e")
const KINDS := ["explore","trade","settle","war"]
const LENGTH := [0.82,0.97,1.04,1.16]
const MAST := [1.66,1.78,1.96,2.04]

static func _sheet(p, corners: Array, c: Color) -> void:
	p.face(corners,c)
	var reverse := corners.duplicate()
	reverse.reverse()
	p.face(reverse,c.darkened(0.055))

static func _hull(p, k: int, far: bool) -> void:
	var l: float = LENGTH[k]
	var w: float = [0.302,0.394,0.377,0.402][k]
	var base: Color = [OAK,OAK,Color("804537"),STEEL][k]
	# Eight chines with a finer bow, broad waist and squared transom.
	var rim := [Vector2(-0.602,-0.928),Vector2(0.602,-0.928),Vector2(1,-0.554),
		Vector2(1,0.225),Vector2(0.666,0.617),Vector2(0,1.0),
		Vector2(-0.666,0.617),Vector2(-1,0.225),Vector2(-1,-0.554)]
	var shape := [[0.40,-0.175],[0.833,0.063],[0.99,0.203],[1.0,0.267],[1.019,0.302],[0.887,0.324]]
	var stains := [TAR,base,DYE,GOLD if k==3 else DECK,TAR]
	if far:
		shape = [[0.51,-0.124],[0.996,0.199],[1.01,0.33]]
		stains = [base,DYE]
	var prev := []
	for j in shape.size():
		var ring := []
		var size:float = shape[j][0]
		for point in rim:
			var lift:float = maxf(0,absf(point.y)-0.48)
			ring.append(Vector3(point.x*w*size,shape[j][1]+lift*lift*size*0.498,point.y*l*(0.642+0.358*size)))
		if j>0:
			for a in ring.size():
				var b: int = (a+1)%ring.size()
				p.face([prev[a],prev[b],ring[b],ring[a]],stains[j-1])
		prev = ring
	p.face(prev,DECK)
	if far:return
	for side in [-1,1]:
		p.beam(Vector3(w*side,0.363,-l*0.563),Vector3(w*side,0.352,l*0.237),0.046,TAR)
		p.beam(Vector3(w*side,0.352,l*0.237),Vector3(w*0.65*side,0.386,l*0.622),0.041,TAR)
		p.beam(Vector3(w*0.65*side,0.386,l*0.622),Vector3(0,0.477,l),0.041,TAR)
	p.beam(Vector3(0,0.215,l*0.841),Vector3(0,0.526,l*1.168),0.07,OAK)
	p.beam(Vector3(0,0.346,-l*0.921),Vector3(0,0.488,-l*1.051),0.047,STEEL)

static func _mast(p, z: float, top: float, far: bool) -> void:
	p.box(Vector3(0,(top+0.28)*0.5,z),Vector3(0.055,top-0.28,0.055),TAR)
	if far:return
	p.rings(Vector3(0,top,z),[[0.042,-0.027],[0.05,0.018],[0.022,0.063]],[GOLD,FLASH],6)
	p.box(Vector3(0,top-0.082,z-0.151),Vector3(0.029,0.15,0.315),DYE)
	p.box(Vector3(0.044,top-0.078,z-0.393),Vector3(0.027,0.14,0.202),DYE.darkened(0.116),Basis(Vector3.UP,-0.472))

static func _square(p, z: float, top: float, h: float, w: float, k: int, far: bool) -> void:
	var rot := Basis(Vector3.UP,0.31)
	var pivot := Vector3(0,top,z)
	var strips := 2 if far else 5
	var palette := [DYE,CANVAS,DYE,CANVAS,DYE]
	if k==2: palette=[DYE,CANVAS,CANVAS,CANVAS,DYE]
	if k==3: palette=[TAR,DYE,DYE,DYE,GOLD]
	var previous := Vector3.ZERO
	var last_width := 0.0
	for j in strips+1:
		var d:=float(j)/strips
		var half:=w*(0.962+0.046*sin(PI*d))
		var c:=Vector3(0,-d*h,0.041+sin(PI*d)*h*0.162)
		if j:
			var color:Color = palette[j-1] if not far else (DYE if j==1 or k==3 else CANVAS)
			_sheet(p,[pivot+rot*(previous+Vector3.LEFT*last_width),
				pivot+rot*(previous+Vector3.RIGHT*last_width),
				pivot+rot*(c+Vector3.RIGHT*half),pivot+rot*(c+Vector3.LEFT*half)],color)
		if not far and (j==0 or j==strips):
			p.box(pivot+rot*c, Vector3(half*2.25,0.036,0.042),TAR,rot)
		previous=c
		last_width=half
	if k==3 and not far:
		var badge:=pivot+rot*Vector3(0,-h*0.48,0.052+h*0.163)
		p.box(badge,Vector3(0.21*h,0.21*h,0.018),CANVAS,rot*Basis(Vector3.BACK,PI/4))

static func _lateen(p, z: float, top: float, span: float, short: bool, far: bool) -> void:
	var a:=Vector3(-0.014,top,z)
	var b:=Vector3(-0.041,top-span*0.936,z)
	var c:=Vector3(0.218,top-span*0.789,z+span*(0.834 if short else -0.871))
	var tip:=a.lerp(c,0.34)
	var split:=a.lerp(b,0.34)
	_sheet(p,[a,split,tip],DYE)
	_sheet(p,[split,b,c,tip],CANVAS if short else Color("ffe6ad"))
	if not far:
		p.beam(b,c,0.037,OAK)
		p.beam(c,a,0.016,TAR)
		p.beam(b.lerp(a,0.08),c.lerp(a,0.08),0.046,DYE)

static func _barrel(p, origin:Vector3) -> void:
	p.rings(origin,[[0.069,0],[0.082,0.039],[0.086,0.061],[0.087,0.127],[0.084,0.15],[0.072,0.198]],
		[OAK,STEEL,HONEY,STEEL,OAK,DECK],7)

static func _crate(p, center:Vector3) -> void:
	p.box(center,Vector3(0.183,0.166,0.218),HONEY)
	for x in [-0.069,0.069]:
		p.box(center+Vector3(x,0,0),Vector3(0.024,0.173,0.229),DECK)
	p.beam(center+Vector3(-0.067,0.089,0.089),center+Vector3(0.067,0.089,-0.089),0.021,OAK)

static func vessel(k: int, far: bool) -> RefCounted:
	var p := Brush.new()
	_hull(p,k,far)
	var top:float=MAST[k]
	var l:float=LENGTH[k]
	var z:float=[0.035,0.156,0.082,0.152][k]
	_mast(p,z,top,far)
	match k:
		0:
			_lateen(p,z,top-0.20,1.018,false,far)
			_lateen(p,z+0.107,top-0.397,0.739,true,far)
			if not far:
				p.rings(Vector3(0,1.201,z),[[0.079,0],[0.133,0.078],[0.131,0.11]],[OAK,GOLD],7)
				_barrel(p,Vector3(-0.111,0.367,-0.422))
				p.box(Vector3(0,0.384,-0.599),Vector3(0.354,0.047,0.128),DECK)
		1:
			_square(p,z,top-0.221,0.881,0.594,1,far)
			_lateen(p,z+0.081,top-0.46,0.822,true,far)
			if not far:
				for i in 3:
					_crate(p,Vector3((i-1)*0.207,0.422,-0.414))
					_barrel(p,Vector3((i-1)*0.176,0.349,-0.676))
				_crate(p,Vector3(0.031,0.584,-0.417))
				_barrel(p,Vector3(0.179,0.346,-0.175))
		2:
			_square(p,z,top-0.213,0.923,0.588,2,far)
			_mast(p,-0.583,1.584,far)
			_square(p,-0.583,1.37,0.503,0.413,2,far)
			p.box(Vector3(0,0.503,-0.654),Vector3(0.51,0.273,0.538),CANVAS)
			for s in [-1,1]:
				p.box(Vector3(0.149*s,0.705,-0.662),Vector3(0.361,0.049,0.59),DYE,Basis(Vector3.BACK,-0.441*s))
				if not far:
					p.box(Vector3(0.256*s,0.512,-0.681),Vector3(0.026,0.118,0.187),STEEL)
					p.box(Vector3(s*0.155,0.424,0.479),Vector3(0.114,0.169,0.114),DYE)
					p.box(Vector3(s*0.155,0.573,0.479),Vector3.ONE*0.124,Color("f2af72"))
					p.box(Vector3(s*0.155,0.636,0.479),Vector3(0.159,0.051,0.146),OAK)
		3:
			_square(p,z,top-0.199,1.038,0.636,3,far)
			_mast(p,-0.618,1.61,far)
			_square(p,-0.618,1.377,0.692,0.481,3,far)
			p.beam(Vector3(0,0.327,0.91*l),Vector3(0,0.816,l*1.137),0.119,GOLD)
			p.box(Vector3(0,0.834,l*1.14),Vector3(0.148,0.158,0.286),DYE,Basis(Vector3.RIGHT,0.16))
			if not far:
				for s in [-1,1]:
					for j in 4:
						var o:=Vector3(s*0.382,0.323,-0.551+j*0.241)
						p.rings(o,[[0.105,0],[0.105,0.048],[0.084,0.063],[0.032,0.078]],
							[GOLD,STEEL,DYE,GOLD],8,Basis(Vector3.BACK,-s*PI/2))
						p.beam(o+Vector3(0,0.021,0.104),o+Vector3(s*0.338,-0.301,0.182),0.034,OAK)
	if not far:
		for s in [-1,1]:
			p.beam(Vector3(0,top-0.183,z),Vector3(s*0.238,0.389,-0.797*l),0.012,TAR)
		p.beam(Vector3.ZERO+Vector3(0,top-0.194,z),Vector3(0,0.501,l*1.153),0.011,TAR)
	return p

static func wake() -> RefCounted:
	var p:=Brush.new()
	for s in [-1,1]:
		var foam := Color("d5fff5")
		p.beam(Vector3(0.173*s,0,0.79),Vector3(0.414*s,0,0.291),0.064,foam,0.018)
		p.beam(Vector3(0.39*s,0,0.326),Vector3(0.669*s,0,-0.771),0.049,foam,0.018)
		for j in 4:
			var o:=Vector3(s*(0.13+j*0.087),0,-0.764-j*0.235)
			p.box(o,Vector3(0.136-j*0.024,0.017,0.196),Color("a1eee7"),Basis(Vector3.UP,-s*0.341))
	return p

static func pier(far: bool) -> RefCounted:
	var p:=Brush.new()
	var planks:=11
	if far:
		p.box(Vector3(0,0.152,0),Vector3(1.376,0.154,0.681),DECK)
	else:
		for i in planks:
			p.box(Vector3((i-5)*0.128,0.161,0),Vector3(0.121,0.093,0.721),DECK if i%3 else HONEY)
		for z in [-0.255,0.255]:
			p.box(Vector3(0,0.097,z),Vector3(1.369,0.075,0.071),TAR)
			for x in [-0.607,0.0,0.607]:
				p.rings(Vector3(x,0,z),[[0.055,-0.294],[0.052,0.259],[0.051,0.288],[0.051,0.32]],[OAK,TAR,HONEY],6)
		_barrel(p,Vector3(-0.503,0.208,0.153))
		_crate(p,Vector3(-0.285,0.303,-0.115))
		_crate(p,Vector3(-0.514,0.303,-0.119))
		_crate(p,Vector3(-0.483,0.475,-0.086))
	# Timber hoist, striped shelter and navigation light.
	p.box(Vector3(0.45,0.793,-0.16),Vector3(0.075,1.156,0.089),TAR)
	p.beam(Vector3(0.45,0.789,-0.16),Vector3(0.45,1.101,0.454),0.069,HONEY)
	p.beam(Vector3(0.45,1.285,-0.16),Vector3(0.45,1.101,0.454),0.023,TAR)
	p.box(Vector3(0.45,0.934,0.445),Vector3(0.024,0.329,0.024),TAR)
	p.box(Vector3(0.45,0.743,0.445),Vector3(0.089,0.134,0.082),GOLD)
	p.box(Vector3(0.261,1.244,-0.16),Vector3(0.391,0.194,0.026),DYE)
	for x in [-0.651,-0.156]:
		for z in [-0.239,0.155]:
			p.box(Vector3(x,0.504,z),Vector3(0.031,0.632,0.041),TAR)
	for i in 5:
		p.box(Vector3(-0.651+0.123*i,0.819,-0.031),Vector3(0.124,0.042,0.617),DYE if i%2==0 else CANVAS,Basis(Vector3.RIGHT,0.197))
	p.box(Vector3(-0.603,0.985,-0.173),Vector3(0.137,0.288,0.137),FLASH)
	p.rings(Vector3(-0.603,1.106,-0.173),[[0.144,0],[0,0.193]],[DYE],6)
	return p

static func plank() -> RefCounted:
	var p:=Brush.new()
	for i in 8:
		p.box(Vector3(0,0,(i-3.5)*0.125),Vector3(0.361,0.051,0.118),HONEY if i%2 else DECK)
	for s in [-1,1]:
		p.box(Vector3(s*0.156,-0.036,0),Vector3(0.036,0.038,1.04),TAR)
	return p
