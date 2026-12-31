extends SceneTree
const Sim = preload("res://sim.gd")
var fails := 0
func require(ok, desc):
	if not ok:
		fails+=1
		printerr("FAIL ",desc)
func audit(s):
	var n:=0
	for k in s.villages.size():
		n+=s.villages[k].pop
		require(s.members[k].size()==s.villages[k].pop,"membership")
	for p in s.people:
		if p.clan<0:n+=1
		else: require(s.members[p.clan].has(p.id),"missing id")
	require(n==s.people.size(),"total census")
func _init():
	var s=Sim.new()
	var other=Sim.new()
	for n in [128,256,512,1024,2048,4096]:
		s.new_ocean(9,{"width":n})
		require(s.population_limit=={128:640,256:1600,512:4800,1024:16000,2048:24000,4096:40000}[n],"capacity")
	s.new_world(42,true,false,{"width":256,"people":96})
	s.step(45)
	var state=s.dump()
	state.erase("navy")
	state.erase("census")
	state.version=2
	for p in state.people:
		p.erase("last_tick")
		p.erase("sector")
	for v in state.villages:
		v.techs=["农耕","木工","灌溉","冶铁","文字","商路","城防","医学","星历"]
		v.progress=0
		v.research=""
	other.restore(bytes_to_var(var_to_bytes(state)))
	for v in other.villages: require(v.research=="造船","old tech progression")
	audit(other)
	other.step(180)
	print("states after migration ",other.villages.size()," ships ",other.navy.ships.size()," ports ",other.navy.ports.size())
	audit(other)
	state=other.dump()
	s.restore(bytes_to_var(var_to_bytes(state)))
	audit(s)
	require(s.dump()==state,"roundtrip")
	for i in 100:
		s.step(.1)
		other.step(.1)
	audit(s)
	var result=s.dump()
	var control=other.dump()
	for k in result:
		if result[k]!=control[k]: print("changed ",k)
	require(result==control,"deterministic follow-through")
	print("save failures ",fails)
	quit(fails)
