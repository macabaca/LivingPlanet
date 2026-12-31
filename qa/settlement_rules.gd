extends SceneTree
var s=preload("res://sim.gd").new()
var fails=0
func expect(value,label):
	print("OK " if value else "FAILED ",label)
	if not value: fails+=1
func coast():
	s.new_ocean(807,{"width":128})
	var cell=32*128+51
	for delta in [-2,2]:
		for dx in [-1,0,1]:
			for dz in [-1,0,1]:
				s.apply("raise",cell+delta+dx+dz*128,0)
				s.apply("raise",cell+delta+dx+dz*128,0)
	return cell
func _init():
	var site=coast()
	for j in 4:
		s.apply("people",site-2,0)
		s.people.back().familiar=5
	s.people[0].provisions=1
	s.apply("people",site+2,0)
	s.people.back().provisions=8
	s._encounters()
	expect(s.villages.is_empty(),"food from unreachable residents cannot fund a settlement")
	site=coast()
	s.apply("people",site-2,0)
	s.step(48.)
	expect(s.people.size()==1 and s.people[0].clan==-1 and s.villages.is_empty(),"one resident stays independent")
	site=coast()
	for j in 2:
		s.apply("people",site-2,0)
		s.apply("people",site+2,0)
	s.step(40.)
	expect(s.people.size()==4 and s.villages.is_empty(),"strait stops isolated pairs founding a nation")
	for dz in [-1,0,1]:
		s.apply("raise",site+dz*128,0)
		s.apply("raise",site+dz*128,0)
	s.step(40.)
	expect(s.villages.size()==1 and s.people.all(func(p): return p.clan==0),"a new land bridge lets them form a nation")
	site=coast()
	for n in 5: s.apply("people",site+2,0)
	expect(s.villages.is_empty(),"placing five residents does not instantly found a state")
	s.step(36.)
	expect(s.villages.size()==1,"five foragers settle")
	s.apply("people",site-2,0)
	var other=s.people.back()
	s.step(15.)
	expect(other.clan==-1,"cannot join across barrier")
	s.apply("people",site+2,0)
	var local=s.people.back()
	s.step(24.)
	print("habitations ",s.villages[0].houses," villagers ",s.villages[0].pop," local ",local)
	expect(local.clan==0,"nearby villager joins existing country with housing")
	print("failures ",fails)
	quit(fails)
