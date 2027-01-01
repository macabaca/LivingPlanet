extends RefCounted
## Buildings are authored in parcel coordinates. Tinted bands, pennants
## and shutters keep an empire identifiable across different materials.
const Stone=preload("res://art/carving.gd")
const DYE=Color(1.,1.,1.,.5)
const IVORY=Color("f5deb0")
const MILK=Color("fff1cd")
const CHALK=Color("d4c6af")
const BASE=Color("687581")
const TILE=Color("b95034")
const SLATE=Color("304967")
const GREEN=Color("247570")
const BEAM=Color("66392d")
const IRON=Color("263744")
const GOLD=Color("ffc04d")
const GLASS=Color("ffe09c")

static func _spire(p,base:Vector3,r:float,height:float,color:Color):
	p.rings(base,[[r,0],[r,.06],[r*.73,.12],[r*.1,height],[0,height+.07]],[GOLD,color,color,GOLD],8)
	p.rings(base,[[.027,height-.02],[.027,height+.13],[0,height+.2]],[GOLD],6)

static func _flag(p,base:Vector3):
	p.box(base+Vector3.UP*.2,Vector3(.033,.56,.033),BEAM)
	p.box(base+Vector3(.16,.35,0),Vector3(.33,.18,.031),DYE)
	p.box(base+Vector3(.32,.35,0),Vector3(.024,.18,.034),GOLD)
	p.rings(base,[[.055,.45],[0,.56]],[GOLD],6)

static func _hip(p,base:Vector3,x:float,z:float,height:float,roof:Color):
	var a:=base+Vector3(-x,0,-z)
	var b:=base+Vector3(x,0,-z)
	var c:=base+Vector3(x,0,z)
	var d:=base+Vector3(-x,0,z)
	var l:=base+Vector3(-x*.66,height,0)
	var r:=base+Vector3(x*.66,height,0)
	p.box(base,Vector3(2*x,.05,2*z),BEAM)
	p.face([a,b,r,l],roof)
	p.face([b,c,r],roof.darkened(.09))
	p.face([c,d,l,r],roof)
	p.face([d,a,l],roof.darkened(.09))
	p.beam(l,r,.048,roof.lightened(.15))

static func homes(style:int):
	var p=Stone.new()
	var high:=style>=2
	var roof:Color=[TILE,GREEN,SLATE,TILE,GREEN,SLATE,TILE][style]
	var floors:=mini(4,2+style/2)
	var height:=.29*floors+.12
	var plaster:Color=[IVORY,MILK,CHALK,IVORY,MILK,CHALK,IVORY][style]
	p.box(Vector3(0,-.05,0),Vector3(.82,.29,.76),BASE)
	p.box(Vector3(0,height/2,0),Vector3(.72,height,.63),plaster)
	for j in floors:
		var level:=.11+.29*j
		p.box(Vector3(0,level,0),Vector3(.76,.045,.67),BEAM if not high else BASE)
		for x in [-.226,0.,.226]:
			var front:bool=j==0 and x==0.
			p.box(Vector3(x,level+.14,.318),Vector3(.132,.255 if front else .161,.024),BEAM if front else IRON)
			if not front:p.box(Vector3(x,level+.155,.334),Vector3(.082,.096,.014),GLASS if (j+style)%3 else DYE)
		p.box(Vector3(.361,level+.147,0),Vector3(.02,.155,.118),IRON)
		p.box(Vector3(-.361,level+.147,0),Vector3(.02,.155,.118),IRON)
	p.box(Vector3(0,.385,.39),Vector3(.54,.045,.2),DYE,Basis(Vector3.RIGHT,.24))
	_hip(p,Vector3.UP*height,.45,.416,.275,roof)
	p.box(Vector3(-.221,height+.181,-.144),Vector3(.124,.395,.127),CHALK)
	p.box(Vector3(-.221,height+.39,-.144),Vector3(.151,.059,.156),BEAM)
	if high:
		p.box(Vector3(0,height+.084,.255),Vector3(.239,.164,.134),MILK)
		_hip(p,Vector3(0,height+.17,.255),.153,.13,.08,roof)
		p.box(Vector3(0,height+.09,.33),Vector3(.091,.121,.022),IRON)
	return p

static func market():
	var p=Stone.new()
	p.box(Vector3(0,-.033,0),Vector3(1.38,.29,1.2),CHALK)
	for x in [-.461,0.,.461]:
		for z in [-.344,.344]:
			p.box(Vector3(x,.48,z),Vector3(.095,.95,.095),BEAM)
	for j in 2:
		var dir:=1 if j else -1
		p.box(Vector3(0,.25,.413*dir),Vector3(1.07,.272,.254),BEAM)
		for i in 7:
			var x:=(i-3)*.18
			p.box(Vector3(x,.705,dir*.411),Vector3(.18,.07,.553),MILK if i%2 else DYE,Basis(Vector3.RIGHT,dir*.424))
			p.box(Vector3(x,.554,dir*.65),Vector3(.175,.125,.051),MILK if i%2 else DYE)
			p.box(Vector3(x,.417,dir*.435),Vector3(.149,.069,.127),[GOLD,TILE,GREEN][(i+j)%3])
	_hip(p,Vector3.UP*.9,.665,.457,.329,TILE)
	_flag(p,Vector3.UP*1.18)
	return p

static func hall():
	var p=Stone.new()
	p.box(Vector3.ZERO,Vector3(1.43,.28,1.25),BASE)
	p.box(Vector3(0,.58,0),Vector3(1.22,1.,.85),IVORY)
	for x in [-.49,-.28,.28,.49]:
		p.box(Vector3(x,.46,.425),Vector3(.13,.63,.033),IRON)
		p.box(Vector3(x,.86,.425),Vector3(.14,.1,.05),DYE)
	_hip(p,Vector3.UP*1.04,.727,.57,.36,GREEN)
	p.box(Vector3(0,.93,.216),Vector3(.5,1.781,.54),MILK)
	p.box(Vector3(0,.42,.497),Vector3(.298,.61,.035),BEAM)
	for y in [.886,1.757]:p.box(Vector3(0,y,.216),Vector3(.594,.111,.62),SLATE)
	p.rings(Vector3(0,1.354,.494),[[.227,0],[.227,.046],[.177,.05],[.177,.061]],[GOLD,GOLD,IVORY],12,Basis(Vector3.RIGHT,PI/2))
	p.beam(Vector3(0,1.354,.56),Vector3(0,1.491,.56),.031,IRON)
	p.beam(Vector3(0,1.354,.56),Vector3(.092,1.32,.56),.031,IRON)
	_spire(p,Vector3(0,1.81,.216),.44,.65,GREEN)
	return p

static func castle():
	var p=Stone.new()
	p.box(Vector3(0,-.03,0),Vector3(1.64,.37,1.52),BASE)
	p.box(Vector3(0,.51,0),Vector3(1.19,.82,1.15),CHALK)
	p.box(Vector3(0,1.25,-.156),Vector3(.866,1.12,.739),IVORY)
	for y in [1.,1.75]:p.box(Vector3(0,y,-.156),Vector3(.93,.106,.825),BASE)
	for x in [-.25,0.,.25]:
		p.box(Vector3(x,1.409,.224),Vector3(.124,.346,.034),IRON)
		p.box(Vector3(x,1.398,.243),Vector3(.057,.22,.025),GOLD)
	_hip(p,Vector3(0,1.82,-.156),.56,.477,.52,SLATE)
	_flag(p,Vector3(0,2.355,-.152))
	for x in [-.558,.558]:
		for z in [-.497,.497]:
			var at:=Vector3(x,0,z)
			var y:=1.272 if z>0 else 1.68
			p.rings(at,[[.255,.06],[.247,.28],[.22,.37],[.219,y-.22],[.292,y-.127],[.296,y]], [BASE,BASE,IVORY,BASE,CHALK],8)
			p.box(at+Vector3(0,y-.431,.219),Vector3(.06,.213,.031),IRON)
			_spire(p,at+Vector3.UP*y,.352,.648 if z>0 else .808,SLATE)
	for x in [-.305,.305]:p.box(Vector3(x,.67,.597),Vector3(.133,.478,.068),DYE)
	p.box(Vector3(0,.42,.583),Vector3(.352,.562,.043),BEAM)
	for y in [.31,.56]:p.box(Vector3(0,y,.61),Vector3(.355,.049,.032),IRON)
	for j in 5:p.box(Vector3((j-2)*.17,.952,.526),Vector3(.103,.176,.138),MILK)
	return p

static func landmark(style:int):
	var p=Stone.new()
	p.box(Vector3(0,-.039,0),Vector3(.903,.292,.88),BASE)
	match style:
		0: # Beacon with a gallery
			p.rings(Vector3.ZERO,[[.369,.08],[.325,.3],[.293,.6],[.267,.86],[.213,1.28],[.33,1.333],[.33,1.401],[.19,1.408],[.19,1.75]],[BASE,MILK,TILE,MILK,BASE,IRON,BASE,GOLD],10)
			for j in 6:
				p.box(Vector3(cos(j*PI/3)*.194,1.56,sin(j*PI/3)*.194),Vector3(.034,.35,.034),IRON)
			_spire(p,Vector3.UP*1.748,.3,.236,TILE)
		1: # Brick kilns and a workshop
			p.box(Vector3(0,.36,.026),Vector3(.752,.621,.635),CHALK)
			_hip(p,Vector3.UP*.68,.456,.397,.298,SLATE)
			for x in [-.234,.234]:
				p.rings(Vector3(x,0,-.159),[[.159,.62],[.122,1.405],[.153,1.41],[.153,1.516],[.1,1.523]],[TILE,BEAM,BEAM,IRON],7)
				p.box(Vector3(x,.339,.349),Vector3(.149,.342,.044),IRON)
				p.box(Vector3(x,.29,.376),Vector3(.115,.212,.025),GOLD)
		2: # Trading rotunda
			p.rings(Vector3.ZERO,[[.451,.082],[.45,.226],[.34,.23],[.34,.825],[.438,.88],[.438,.935],[.366,1.116],[.216,1.277],[.059,1.339],[0,1.57]],[CHALK,BASE,IRON,CHALK,GOLD,GREEN,GREEN,GREEN,GOLD],12)
			for j in 10:
				p.box(Vector3(cos(j*PI/5)*.38,.525,sin(j*PI/5)*.38),Vector3(.075,.67,.075),MILK)
		3: # Observatory
			p.rings(Vector3.ZERO,[[.445,.084],[.382,.31],[.34,1.012],[.404,1.062],[.404,1.187],[.35,1.346],[.209,1.522],[.052,1.58]],[BASE,IVORY,BASE,GOLD,GREEN,GREEN,GREEN],12)
			p.beam(Vector3(0,1.394,0),Vector3(.427,1.882,.203),.14,SLATE)
			p.beam(Vector3(.34,1.783,.163),Vector3(.424,1.888,.203),.184,GOLD)
			for j in 8:
				var rot:=Basis(Vector3.UP,j*TAU/8.)
				p.box(rot*Vector3(0,.745,.353),Vector3(.079,.275,.021),IRON,rot)
		4: # Cathedral with paired bell towers
			p.box(Vector3(0,.587,0),Vector3(.665,.986,.78),MILK)
			_hip(p,Vector3.UP*1.09,.46,.457,.424,SLATE)
			for x in [-.27,.27]:
				p.box(Vector3(x,.796,.308),Vector3(.238,1.446,.224),CHALK)
				p.box(Vector3(x,1.274,.43),Vector3(.084,.258,.035),IRON)
				_spire(p,Vector3(x,1.499,.308),.207,.649,SLATE)
			p.box(Vector3(0,.331,.399),Vector3(.203,.463,.038),BEAM)
			p.rings(Vector3(0,.885,.398),[[.148,0],[.148,.035],[.12,.054],[.117,.061]],[GOLD,GOLD,DYE],9,Basis(Vector3.RIGHT,PI/2))
		5: # Public baths and pools
			for x in [-.221,.221]:
				p.rings(Vector3(x,0,-.129),[[.228,.071],[.213,.592],[.253,.66],[.211,.789],[.125,.86],[0,.887]],[MILK,GOLD,Color("469eaa"),GREEN,GREEN],8)
			p.box(Vector3(0,.14,.255),Vector3(.8,.133,.358),MILK)
			p.box(Vector3(0,.211,.255),Vector3(.72,.022,.299),Color("2bc2d1"))
			p.rings(Vector3(0,0,.27),[[.05,.2],[.034,.321],[.088,.367],[0,.423]],[GOLD],8)
		6: # Collegiate courtyard
			for x in [-.324,.324]:
				p.box(Vector3(x,.377,0),Vector3(.225,.574,.719),IVORY)
				p.box(Vector3(x,.651,0),Vector3(.264,.133,.828),TILE)
			p.box(Vector3(0,.466,-.197),Vector3(.78,.768,.326),MILK)
			_hip(p,Vector3(0,.856,-.197),.487,.234,.227,TILE)
			for x in [-.34,-.116,.116,.34]:
				p.box(Vector3(x,.454,.331),Vector3(.065,.703,.065),CHALK)
			p.box(Vector3(0,.815,.326),Vector3(.882,.113,.195),TILE)
			_flag(p,Vector3(0,1.052,-.204))
		7: # Tiered amphitheatre
			p.rings(Vector3.ZERO,[[.426,.097],[.495,.431],[.476,.483],[.319,.47],[.286,.364],[.231,.334],[.16,.205],[0,.208]],[IVORY,TILE,CHALK,TILE,CHALK,TILE,BEAM],12)
			for j in 12:
				var r:=Basis(Vector3.UP,j*TAU/12.)
				p.box(r*Vector3(0,.251,.454),Vector3(.101,.224,.035),IRON,r)
				if j%3==0:_flag(p,r*Vector3(0,.452,.412))
	return p

static func rampart(style:int):
	var p=Stone.new()
	if style==3:
		p.box(Vector3.ZERO,Vector3(1.03,.047,.421),Color("c9b18a"))
		for z in [-.215,.215]:p.box(Vector3(0,.014,z),Vector3(1.02,.043,.035),CHALK)
		return p
	if style==2:
		p.rings(Vector3.ZERO,[[.244,-.588],[.244,.154],[.211,.271],[.211,.699],[.269,.746],[.269,.899]],[BASE,CHALK,CHALK,BASE,CHALK],8)
		_spire(p,Vector3.UP*.899,.331,.445,SLATE)
		return p
	if style==1:
		for x in [-.39,.39]:
			p.box(Vector3(x,.118,0),Vector3(.292,1.167,.345),BASE)
			p.box(Vector3(x,.489,0),Vector3(.283,.53,.367),CHALK)
			p.box(Vector3(x,.599,.186),Vector3(.111,.263,.022),DYE)
		p.box(Vector3(0,.727,0),Vector3(1.106,.23,.372),CHALK)
		_hip(p,Vector3.UP*.867,.636,.291,.301,SLATE)
		return p
	# Sink the footing below a full terrain step on the downhill side.
	p.box(Vector3(0,-.485,0),Vector3(1.027,1.283,.196),BASE)
	p.box(Vector3(0,.307,0),Vector3(1.027,.321,.167),CHALK)
	p.box(Vector3(0,.461,0),Vector3(1.031,.073,.213),BASE)
	for j in 4:p.box(Vector3(.25*j-.375,.532,0),Vector3(.136,.142,.185),MILK)
	return p

static func street(main:bool):
	var p=Stone.new()
	var width:=.51 if main else .25
	p.box(Vector3(0,-.019,0),Vector3(1.07,.042,width),Color("c5b79d") if main else Color("d6b68a"))
	if main:
		for side in [-1,1]:p.box(Vector3(0,.009,side*width*.48),Vector3(1.02,.037,.049),CHALK)
		for x in [-.317,0.,.317]:p.box(Vector3(x,.005,0),Vector3(.016,.009,.445),Color("897d72"))
	return p

static func palace():
	var p=castle()
	# A copper roof, gilded central lantern and two banner towers rise
	# above the older keep, keeping the original gate visible.
	p.rings(Vector3(0,0,-.18),[[.391,1.934],[.355,2.67],[.42,2.73],[.419,2.809],[.335,3.02],[.133,3.202],[0,3.263]],[MILK,GOLD,SLATE,GREEN,GREEN,GOLD],10)
	for j in 8:
		var rot:=Basis(Vector3.UP,TAU*j/8)
		p.box(Vector3(0,2.471,-.18)+rot*Vector3(0,0,.366),Vector3(.115,.239,.041),IRON,rot)
	_flag(p,Vector3(0,3.219,-.18))
	for x in [-.63,.63]:
		p.rings(Vector3(x,0,-.475),[[.209,1.4],[.209,2.27],[.312,2.3],[.312,2.38]],[IVORY,BASE,GOLD],8)
		_spire(p,Vector3(x,2.38,-.475),.339,.646,GREEN)
	return p

static func shop(style:int):
	var p=Stone.new()
	var roof:Color=[TILE,SLATE,GREEN,TILE][style]
	var high:=1.026 if style==2 else .635
	p.box(Vector3(0,-.031,0),Vector3(.891,.208,.835),CHALK)
	p.box(Vector3(0,high*.5,-.084),Vector3(.724,high,.551),IVORY if style!=1 else CHALK)
	p.box(Vector3(0,.117,-.084),Vector3(.758,.098,.575),BEAM)
	p.box(Vector3(0,.329,.195),Vector3(.176,.496,.047),IRON)
	for x in [-.247,.247]:
		p.box(Vector3(x,.349,.192),Vector3(.128,.223,.058),GLASS)
		p.box(Vector3(x,.222,.232),Vector3(.159,.04,.081),BEAM)
	_hip(p,Vector3(0,high,-.084),.441,.348,.289,roof)
	if style in [1,3]:
		p.box(Vector3(.245,.788,-.155),Vector3(.151,.765,.156),Color("985237"))
		p.box(Vector3(.245,1.166,-.155),Vector3(.181,.084,.186),BEAM)
	if style==2:
		p.box(Vector3(0,.62,-.084),Vector3(.775,.075,.61),BEAM)
		for x in [-.247,0.,.247]:p.box(Vector3(x,.839,.208),Vector3(.123,.208,.047),DYE)
		p.box(Vector3(.316,.798,.322),Vector3(.076,.21,.235),GOLD)
		p.box(Vector3(.34,.798,.312),Vector3(.081,.169,.185),BEAM)
	else:
		for n in 5:
			var x:=(n-2)*.151
			p.box(Vector3(x,.529,.31),Vector3(.149,.042,.334),MILK if n%2 else (DYE if style==0 else roof),Basis(Vector3.RIGHT,.29))
			p.box(Vector3(x,.182,.38),Vector3(.145,.233,.138),BEAM)
			p.box(Vector3(x,.335,.38),Vector3(.113,.066,.121),[GOLD,GREEN,TILE][(style+n)%3])
	return p
