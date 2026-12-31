extends SceneTree
const Sim=preload("res://sim.gd")
var failed := 0
func expect(ok:bool,name:String):
	if ok: return
	if failed<12: printerr("ERROR ",name)
	failed+=1
func audit(s):
	var accounted:=0
	var free:=0
	var sailors:=0
	for p in s.people:
		if p.clan<0:
			free+=1
			expect(s._nomads[p.id%20].has(p.id),"lost free person")
		else:
			expect(s.members[p.clan].has(p.id),"absent member")
		if p.get("aboard",0)>0: sailors+=1
	for k in s.villages.size():
		var v=s.villages[k]
		expect(s.members[k].size()==v.pop,"census")
		accounted+=v.pop
		for hub in v.hubs:
			expect(s.territory[hub]==k,"lost capital")
			expect(s._hub_bins[s._bin(hub)].has(hub),"stale hub")
		for i in v.assets:
			expect(s.owners[i]==k and s.objects[i]==v.assets[i],"asset")
	expect(accounted+free==s.people.size(),"population")
	print(" population=",s.people.size()," nomads=",free," countries=",s.villages.size()," ships=",s.navy.ships.size()," aboard=",sailors)
func _init():
	var s=Sim.new()
	var n=4096
	var time=Time.get_ticks_msec()
	s.new_world(53201,true,false,{"width":1024,"people":n})
	expect(s.population_limit==12000,"natural max")
	expect(s.villages.size()==0 and s.people.size()==n,"no preset nation")
	print("generation ms=",Time.get_ticks_msec()-time)
	for j in 14:
		var cost=[]
		time=Time.get_ticks_usec()
		for i in 200:
			var t=Time.get_ticks_usec()
			s.step(.1)
			cost.append(Time.get_ticks_usec()-t)
		cost.sort()
		print("sim=",s.elapsed,"s cpu_ms=",(Time.get_ticks_usec()-time)/1000," median_us=",cost[100]," p95_us=",cost[190]," max_us=",cost.back())
		audit(s)
	print("failed ",failed)
	quit(failed)
