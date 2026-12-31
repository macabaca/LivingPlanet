extends SceneTree
const Sim=preload("res://sim.gd")
var failed:=0

func verify(test:bool,label:String) -> void:
	if not test:
		printerr("FAIL ",label)
		failed+=1

func run(s,steps:int) -> int:
	var start:=Time.get_ticks_usec()
	for tick in steps: s.step(0.1)
	return Time.get_ticks_usec()-start

func compare(one,many) -> void:
	var a:Dictionary=one.dump(false)
	var b:Dictionary=many.dump(false)
	for key in a:
		verify(a[key]==b[key],"serial/parallel mismatch in "+key)
		if key=="people" and a[key]!=b[key]:
			for i in range(mini(a[key].size(),b[key].size())-1,-1,-1):
				if a[key][i]!=b[key][i]:
					print("First actor mismatch ",a[key][i]," vs ",b[key][i])
					break
		if key=="villages" and a[key]!=b[key]:
			for k in mini(a[key].size(),b[key].size()):
				if a[key][k]==b[key][k]:continue
				for item in a[key][k]:
					if a[key][k][item]!=b[key][k][item]: print("First country ",k," differs ",item," ",a[key][k][item]," vs ",b[key][k][item])
				break
	verify(one.territory==many.territory,"same claims")
	if one.territory!=many.territory:
		for i in one.CELLS:
			if one.territory[i]!=many.territory[i]:
				print("First territory ",i," differs ",one._influence.get(i,{})," vs ",many._influence.get(i,{})," asset ",one.objects[i]," owner ",one.owners[i])
				break
	for k in mini(one.villages.size(),many.villages.size()):
		verify(one.capacity(k)==many.capacity(k),"same economy")
		if failed>0: break

func _init() -> void:
	var args:=OS.get_cmdline_user_args()
	var width:=int(args[0]) if args.size()>0 else 512
	var pop:=int(args[1]) if args.size()>1 else 1536
	var phases:=int(args[2]) if args.size()>2 else 5
	var trace:=args.size()>3
	var many=Sim.new()
	var one=Sim.new()
	many.new_world(53201,true,false,{"width":width,"people":pop})
	one.restore(many.dump(),false)
	one.parallel_enabled=false
	verify(one.people.size()==pop and one.villages.is_empty(),"all settlers present, no preset state")
	compare(one,many)
	var cost_a:=0
	var cost_b:=0
	for phase in phases:
		var a:=0
		var b:=0
		for turn in 10:
			if trace and phase==2:
				for t in 30:
					run(one,1)
					run(many,1)
					if one._rng.state!=many._rng.state or one.people!=many.people or one.villages!=many.villages or one._fields!=many._fields or one._reserved!=many._reserved:
						print("first different tick ",one._ticks)
						compare(one,many)
						quit(1)
						return
				continue
			if turn%2==0:
				a+=run(one,30)
				b+=run(many,30)
			else:
				b+=run(many,30)
				a+=run(one,30)
		compare(one,many)
		cost_a+=a
		cost_b+=b
		print("seconds ",many.elapsed," population ",many.people.size()," countries ",many.villages.size()," serial ms ",a/1000," parallel ms ",b/1000," speedup %.3f"%(float(a)/maxi(1,b)))
		if failed>0: break
		if phase==1 and phases>2:
			# Load in flight, then edit the same occupied coast in each copy.
			var restored=Sim.new()
			restored.restore(many.dump(false))
			many=restored
			compare(one,many)
			var center:int=one._cell(one.people[0])
			for n in 4:
				one.apply("lower",center,2)
				many.apply("lower",center,2)
	verify(one.actor_batch.parallel_batches==0,"serial control")
	if many.people.size()>=2100 and OS.get_processor_count()>1:
		verify(many.actor_batch.parallel_batches>0,"parallel execution")
	print("serial ms ",cost_a/1000," parallel ms ",cost_b/1000," speedup %.3f"%(float(cost_a)/maxi(1,cost_b))," parallel batches ",many.actor_batch.parallel_batches," max slices ",many.actor_batch.max_slices," failures ",failed)
	quit(failed)
