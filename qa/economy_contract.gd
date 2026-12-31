extends SceneTree
const Sim=preload("res://sim.gd")

# Independent calculation of the four pre-optimization seasonal harvest rates.
func prior(s,i:int,season:int)->int:
	if s.geo.is_empty():return [10,13,9,5][season]
	var wet:float=s.geo.moisture[i]
	for at in s._neighbors(i):
		if s.is_river(at):
			wet=maxf(wet,.85)
			break
	var amplitude:float=absf(floorf(float(i)/s.SIZE)-(s.ROWS-1)*.5)*2./(s.ROWS-1)
	var local:=(season+2)%4 if i>=s.CELLS/2 else season
	var temperature:float=s.geo.temperature[i]+[0.,14.,0.,-14.][local]*amplitude
	return maxi(1,roundi((3+14*wet)*clampf(1.25-absf(temperature-21.)/23.,.1,1.)))

func check(s,at:int):
	for season in 4:
		assert(s._crop_rate(at,season)==prior(s,at,season),"harvest "+str(at))

func _initialize():
	var s=Sim.new()
	s.new_world(125,true,false,{"width":128,"people":48,"land":.63,"rivers":2.})
	for i in s.CELLS:check(s,i)
	for i in range(128,s.CELLS,113):
		s.geo.rivers[i]=-1 if s.geo.rivers[i]>=0 else i-1
		s.water_changed(i)
		for at in s._neighbors(i):check(s,at)
	s.new_world(42,true,false,{"width":128,"people":48})
	for j in 23:
		s.step(5.)
		for k in s.villages.size():
			var v:Dictionary=s.villages[k]
			assert(s._population.support(k,v)==s.capacity(k).limit)
			var converts:=0
			for p in s.members[k].values():
				if p.faith==v.faith:converts+=1
			assert(converts==v.converts,"religion")
		if j==11:
			var data:=s.dump()
			s.restore(data,false)
	for i in s.people.size():
		assert(s._population.person_index(s.people,s.people[i])==i)
	s.new_ocean(42,{"width":128})
	check(s,0)
	print("ECONOMY_CONTRACT_OK")
	quit()
