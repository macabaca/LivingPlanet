extends RefCounted
static var W=256
static var H=128
static var A=TAU/W
static var R=1./A
const STEP=0.38
static var MID_X=127.5
static var MID_Z=63.5
const SEA=0.11

static func configure(width:int):
	W=width
	H=width>>1
	A=TAU/W
	R=1./A
	MID_X=(W-1)*.5
	MID_Z=(H-1)*.5

static func normal(x:float,z:float)->Vector3:
	var a=(x-MID_X)*A
	var b=(MID_Z-z)*A
	return Vector3(sin(a)*cos(b),sin(b),cos(a)*cos(b))

static func frame(x:float,z:float)->Basis:
	var a=(x-MID_X)*A
	var u=Vector3(cos(a),0,-sin(a))
	var v=normal(x,z)
	return Basis(u,v,u.cross(v))

static func wrap(p:Vector3)->Vector3:
	return normal(p.x,p.z)*(R+p.y)

static func wrap_transform(t:Transform3D)->Transform3D:
	var p=t.origin
	var axes=frame(p.x,p.z)
	var factor=clampf(cos((MID_Z-p.z)*A)*1.55,.32,1.)
	return Transform3D(axes*t.basis.scaled(Vector3.ONE*factor),axes.y*(R+p.y))

static func coords(n: Vector3)->Vector2:
	return Vector2(atan2(n.x,n.z)/A+MID_X,MID_Z-asin(clampf(n.y,-1.,1.))/A)

static func id(n:Vector3)->int:
	var c=coords(n)
	return clampi(roundi(c.y),0,H-1)*W+posmod(roundi(c.x),W)

static func at(i:int)->Vector2:
	return Vector2(i%W,floorf(float(i)/W))

static func world(i:int,height:float)->Vector3:
	return normal(i%W,floorf(float(i)/W))*(R+height)
