extends SceneTree
## Normal creator settings only. No state is assigned to the initial population.
func _init():
	var s=preload("res://sim.gd").new()
	var args=OS.get_cmdline_user_args()
	var seed_id=int(args[0]) if args.size()>0 else 42
	var n=int(args[1]) if args.size()>1 else 48
	var width=int(args[2]) if args.size()>2 else 256
	var duration=int(args[3]) if args.size()>3 else 900
	s.new_world(seed_id,true,false,{"width":width,"people":n})
	if not s.villages.is_empty():quit(1);return
	var largest=0
	var max_lands=0
	var empire=0
	var max_ports=0
	var max_towns=0
	var failed=0
	var start=Time.get_ticks_msec()
	for step in range(30,duration+1,30):
		s.step(30.)
		var accounting=0
		var docks={}
		for p in s.navy.ports.values():docks[p.clan]=docks.get(p.clan,0)+1
		var leaders=[]
		for k in s.villages.size():
			var v=s.villages[k]
			accounting+=v.pop
			if v.pop!=s.members[k].size():failed+=1
			if v.pop==0:continue
			var land={}
			for hub in v.hubs:land[s.navy.atlas.land[hub]]=true
			var g=s.civil.governance(s,k)
			if g.lands!=land.size() and v.towns>0:failed+=1
			largest=maxi(largest,v.pop)
			max_lands=maxi(max_lands,g.lands)
			max_towns=maxi(max_towns,v.towns)
			max_ports=maxi(max_ports,docks.get(k,0))
			if g.lands>1:empire=maxi(empire,v.pop)
			leaders.append([v.pop,k,v.name,g.title,g.lands,v.towns,g.cohesion,docks.get(k,0)])
		for p in s.people:
			if p.clan<0:accounting+=1
		if accounting!=s.people.size():failed+=1
		if step%120==0 or step==duration:
			leaders.sort()
			print("t=",step," total=",s.people.size()," leaders=",leaders.slice(-2)," overseas=",s.navy.crossings.settle," relocated=",s.navy.resettled," errors=",failed," ms=",Time.get_ticks_msec()-start)
	print("max ",largest," lands ",max_lands," multi-pop ",empire," cities ",max_towns," ports ",max_ports," errors ",failed)
	quit(1 if failed else 0)
