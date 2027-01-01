extends SceneTree
const Sim=preload("res://sim.gd")
var s=Sim.new()
var tag:String

func census():
	var seats:Array=[]
	var houses:=0
	var fields:=0
	var capitals:=0
	var cities:={}
	var largest:=0
	var best:=-1
	var crowded:=-1
	var dense:=0
	var claimed:=0
	var closest:=99999
	var globe_gap:=99999.
	var pressures:=0
	var walled:=0
	for v in s.villages:
		if v.pop<=0:continue
		capitals+=1
		houses+=v.houses+v.get("infill",0)
		fields+=v.farms
		for h in v.hubs:
			seats.append(h)
			if s.get("urban")!=null:
				var place:Dictionary=s.urban.sites[h]
				if place.pressure>=18:pressures+=1
				if place.wall:walled+=1
				cities[place.tier]=cities.get(place.tier,0)+1
				if place.pop>largest:
					largest=place.pop
					best=h
			elif v.pop>largest:
				largest=v.pop
				best=h
	for h in seats:
		var neighbors:=0
		for j in seats:
			if h==j:continue
			var d:=s._distance_sq(h,j)
			if d<closest:closest=d
			if s.get('urban')!=null:globe_gap=minf(globe_gap,s.urban.distance(s,h,j))
			if d<1250:neighbors+=1
		if neighbors>dense:
			dense=neighbors
			crowded=h
	claimed=s._claimed.size()
	print("t=",s.elapsed," pop=",s.people.size()," nations=",capitals," hubs=",seats.size()," houses=",houses," fields=",fields," claimed=",claimed," land_per_person=%.2f"%(float(claimed)/maxi(1,s.people.size()))," closest=%.2f"%sqrt(closest)," densest=",dense," at=",crowded," main=",best," size=",largest," tiers=",cities," wrapped_gap=%.2f"%globe_gap," pressured=",pressures," walled=",walled)
	if s.get("urban")!=null:
		var inside:=0
		var total:=0
		var towers:=[]
		for h in seats:
			var c:Dictionary=s.urban.sites[h]
			if not c.wall:continue
			var layout=s.urban.plan(s,h)
			for i in s.villages[s.owners[h]].plots:
				if s.urban.lots.get(i,-1)!=h:continue
				total+=1
				if layout.plots.has(i):inside+=1
			if c.tier==4:towers.append(h)
		print("farms inside=",inside," / ",total," double=",towers)
	return [best,crowded]

func _init():
	var args=OS.get_cmdline_user_args()
	tag=args[0] if args.size()>0 else "study"
	var width=int(args[1]) if args.size()>1 else 1024
	var pop=int(args[2]) if args.size()>2 else 0
	var world_seed=int(args[3]) if args.size()>3 else 42
	var duration=int(args[4]) if args.size()>4 else 570
	s.new_world(world_seed,true,false,{"width":width,"people":pop,"wildlife":true})
	var marks:=[]
	for t in range(0,duration,30):
		s.step(mini(duration-t,30))
		if t%120==0 or t+30==570 or t+30==660 or t+30>=duration or s.people.size()>=s.population_limit-4:marks=census()
		if args.has("stages") and t+30 in [150,390,660,870]:
			var snap:=FileAccess.open("res://../qa/"+tag+str(t+30)+".sav",FileAccess.WRITE)
			snap.store_var({"format":5,"borders":false,"routes":false,"world":s.dump(false),"history":[],"focus":Vector2(marks[0]%width,marks[0]/width),"distance":21.,"tilt":.75,"speed":0.,"marks":marks})
			snap.close()
		if args.has('full') and s.people.size()>=s.population_limit-4:break
	if not args.has("nosave"):
		var f=FileAccess.open("res://../qa/"+tag+".sav",FileAccess.WRITE)
		f.store_var({"format":5,"borders":true,"routes":false,"world":s.dump(false),"history":[],"focus":Vector2(marks[0]%width,marks[0]/width),"distance":42.,"tilt":.72,"speed":0.,"marks":marks})
		f.close()
	quit()
