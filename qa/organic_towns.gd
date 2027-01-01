extends SceneTree
const Sim=preload("res://sim.gd")
const G=preload("res://globe.gd")
const H=256*1024+1
var errors:=0

func check(ok:bool,label:String):
	print("OK " if ok else "FAIL ",label)
	if not ok:errors+=1

func _initialize():
	run.call_deferred()

func run():
	var s=Sim.new()
	s.new_ocean(731,{"width":1024})
	s.elevation.fill(2)
	s.terrain_rev+=1
	s.navy.prepare(s)
	s._found(0,H,[])
	s._set_object(H,7,0)
	for n in 90:s._spawn(0,H,200)
	var c:Dictionary=s.urban.sites[H]
	var v:Dictionary=s.villages[0]
	c.tier=4
	c.wall=true
	c.radius=14
	c.pop=90
	v.wood=200
	v.food=200
	v.techs=["木工","城防","文字"]
	s._rebuild_claims()
	check(not s.urban.apart(s,s._offset(H,-24,0)) and s.urban.apart(s,H+26),"25-cell catchment separation across longitude seam")
	var plan=s.urban.plan(s,H)
	var shared:=-1
	var other:=-1
	for i in plan.plots:
		if i==H:continue
		var a:Vector3=s.urban.address(s,H,i)
		if a==Vector3.INF:continue
		if plan.streets.has(i):shared=i
		s._set_object(i,4,0)
		s.urban.fronts[i]=PackedVector3Array([a])
		if c.houses>=7 and s.urban.address(s,H,i)!=Vector3.INF:other=i
		if shared>=0 and other>=0:break
	check(shared>=0 and other>=0,"a real building and a street share a parcel")
	if shared<0 or other<0:quit(1);return
	var before:int=s.urban.beds(c,v)
	var plots:int=v.assets.size()
	var p:Dictionary=s.people[0]
	var wood:int=v.wood
	var b:Vector3=s.urban.address(s,H,other)
	p.build=4
	p.job="house"
	p.target=other
	p.project=H
	p.address=b
	p.addition=true
	v.projects[H]=p.id
	s._reserved[other]=p.id
	s._finish(p)
	check(v.wood==wood-4 and v.assets.size()==plots and c.infill==1 and v.infill==1,"paid infill adds a home without expanding the title")
	check(s.urban.beds(c,v)==before+8 and s.capacity(0).housing==before+8,"local and national capacity credit one home")
	var a:Vector3=s.urban.fronts[other][0]
	check(Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y))>.46,"separate roof footprints")
	var old=s.dump()
	old.erase("fronts")
	old.erase("footfall")
	old.version=6
	var legacy=Sim.new()
	legacy.restore(old)
	check(legacy.capacity(0).housing>=90 and legacy.villages[0].legacy>0 and legacy.villages[0].infill==0,"import protects existing residents")
	var link:=Vector2i.ZERO
	for i in plan.plots:
		for j in s._neighbors(i):
			if plan.plots.has(j) and not j in plan.links.get(i,[]) and not s.objects[i] and not s.objects[j]:
				link=Vector2i(i,j)
				break
		if link!=Vector2i.ZERO:break
	p.x=link.x%s.SIZE
	p.z=link.x/s.SIZE
	p.route=[link.y]
	for n in 4:s.urban.survey_trips(s,0,v)
	check(c.get("trails",{}).get(Vector2i(mini(link.x,link.y),maxi(link.x,link.y)),0)==4,"repeated travel creates a local path off the planned network")
	var copy=Sim.new()
	copy.restore(s.dump())
	check(copy.urban.fronts==s.urban.fronts and copy.urban.walking==s.urban.walking and copy.urban.sites[H].trails==c.trails and copy.capacity(0)==s.capacity(0),"addresses, trails and support survive save and load")
	G.configure(s.SIZE)
	var m=preload("res://models.gd").new()
	root.add_child(m)
	m.set_view(G.at(H),18.)
	m.rebuild(s)
	m.animate(s,0.)
	check(m._additional.has(other+m.TITLE) and m._walls.batches[0].visible_instance_count>0,"renderer sees the second home and actual wall outline")
	s._set_object(other,0)
	m.rebuild(s)
	check(not m._additional.has(other+m.TITLE) and not s.urban.fronts.has(other) and v.infill==0 and s.capacity(0).housing==before-8,"loss of a title clears meshes and every associated bed")
	m.free()
	quit(1 if errors else 0)
