extends SceneTree
const Sim = preload("res://sim.gd")
var errors := 0

func require(ok:bool,title:String) -> void:
	if ok: return
	if errors<12: printerr("FAIL ",title)
	errors += 1

func audit(s) -> void:
	var tally := PackedInt32Array()
	tally.resize(s.villages.size())
	var members := {}
	for p in s.people:
		if p.clan>=0: tally[p.clan]+=1
		require(p.id not in members,"duplicate id")
		members[p.id] = p
		require(p.clan>=-1 and p.clan<s.villages.size(),"clan out of range")
		require(p.x>=0 and p.x<s.SIZE and p.z>=0 and p.z<s.ROWS,"actor position")
	for i in s._reserved: require(s._reserved[i] in members,"reserved by dead")
	for i in s._claimed: require(s.villages[s.territory[i]].pop>0 and s._dry(i),"wrong territory")
	for k in s.villages.size():
		var v=s.villages[k]
		require(v.fallen==0 if v.pop>0 else v.fallen!=0,"extinction marker")
		require(v.pop==tally[k],"head count")
		require(v.wood>=0 and v.food>=0,"negative resources")
		require(v.towns==v.hubs.size(),"settlement count")
		require(v.farms==v.plots.size(),"farm count")
		require(v.pop>=v.converts and v.converts>=0,"faith count")
		for i in v.assets:
			require(s.owners[i]==k and s.objects[i]==v.assets[i],"stale assets")
		for i in v.hubs:
			require(s.objects[i]==7 and s.owners[i]==k,"lost hub")
			require(s.territory[i]==k,"capital missing territory")
		for relation in ["partners","wars","allies"]:
			for b in v[relation]:
				require(k in s.villages[b][relation],"asymmetric "+relation)
				require(s.villages[b].pop>0,"diplomacy with extinct")
		for tech in v.techs:
			for prior in s.civil.TREE[tech]: require(prior in v.techs,"missing tech prerequisite")

func _init():
	var s = Sim.new()
	for seed_value in [42,5178,319203]:
		var then:=Time.get_ticks_msec()
		s.new_world(seed_value,true,false,{"width":256,"people":48})
		require(s.villages.is_empty(),"predetermined civilization")
		require(s.people.size()==48,"start count")
		s.step(20.0)
		print(seed_value," 20s countries=",s.villages.size())
		require(s.villages.size()>=2,"origin")
		var fights:=0
		var alliances:=0
		var trade:=0
		var tech:=0
		for n in 80:
			s.step(10.0)
			audit(s)
			for v in s.villages:
				fights+=v.wars.size()
				alliances+=v.allies.size()
				trade+=v.partners.size()
				tech=maxi(tech,v.techs.size())
		var conquered:=0
		var dead:=0
		var revolts:=0
		var fallen:=0
		for v in s.villages:
			conquered+=v.conquests
			dead+=v.deaths
			if v.founder>=0: revolts+=1
			if v.fallen: fallen+=1
		print("at 820s population=",s.people.size()," nations=",s.villages.size()," fallen=",fallen," war checks=",fights," ally checks=",alliances," trade checks=",trade," techs=",tech," captures=",conquered," casualties=",dead," revolts=",revolts," ms=",Time.get_ticks_msec()-then)
	print("Errors ",errors)
	quit(1 if errors else 0)
