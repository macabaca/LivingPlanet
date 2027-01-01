extends RefCounted

## During a fixed step each resident and their route belong to exactly one
## shard. Other shards may only read shared terrain, settlement and resource
## indices. Death, combat, reservations and inventories commit after joining.
enum { SPECIAL, FINISH, WORK, FORAGE, TRACK, INTERRUPT, PAUSE_BUILD, FIELD, DELIVER, REAP }
var cores:=clampi(OS.get_processor_count(),1,12)
var batches:=0
var parallel_batches:=0
var planned:=0
var max_slices:=0

func run(s,last:int,stride:int,parallel:bool) -> void:
	var count:=1+last/stride
	var slices:=mini(cores,maxi(1,count/205)) if parallel else 1
	var outputs:=[]
	outputs.resize(slices)
	batches+=1
	planned+=count
	max_slices=maxi(max_slices,slices)
	if slices>1:
		parallel_batches+=1
		# Run one shard on the caller too; waiting on a worker for tiny
		# batches costs more than planning a few hundred people locally.
		var task:=WorkerThreadPool.add_group_task(_plan.bind(s,last,stride,count,outputs),slices-1,slices-1,true,"Residents")
		_plan(slices-1,s,last,stride,count,outputs)
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		_plan(0,s,last,stride,count,outputs)
	# Stable descending census order makes removals safe. Only actors
	# requiring a shared mutation have a command in this sparse queue.
	var people:Array=s.people
	var reserved:Dictionary=s._reserved
	var fields:Dictionary=s._fields
	for buffer:Array in outputs:
		for cmd:Vector4i in buffer:
			match cmd.y:
				SPECIAL: s._actor_tick(cmd.x)
				TRACK: s._track(people[cmd.x])
				FINISH: s._finish(people[cmd.x])
				INTERRUPT: s._cancel(people[cmd.x])
				FORAGE: s._forage(people[cmd.x],cmd.z)
				WORK: s._choose_job(people[cmd.x],cmd.z,cmd.w)
				PAUSE_BUILD:
					s.villages[cmd.x].next_bids[cmd.w]=s.elapsed+cmd.z*0.1
				FIELD:
					var p:Dictionary=people[cmd.x]
					if not reserved.has(cmd.w) and fields.get(cmd.w,0)>=100:
						reserved[cmd.w]=p.id
					else:
						p.active=false
						p.job="walk"
						p.route.clear()
						s._choose_job(p,cmd.z,-2)
				DELIVER:
					if s.objects[cmd.z]==7: s._deposit(people[cmd.x])
				REAP:
					var p:Dictionary=people[cmd.x]
					if fields.get(cmd.z,0)>=100 and s.owners[cmd.z]==p.clan:
						fields[cmd.z]=0
						p.cargo=1
						p.bundles=1+s.urban.extra_yield(cmd.z)
					if reserved.get(cmd.z,-1)==p.id: reserved.erase(cmd.z)

func _route(p:Dictionary,at:int,to:int,job:String,map:PackedInt32Array,size:int) -> bool:
	var dx:=((to-at+size/2)&(size-1))-size/2
	var dz:=to/size-at/size
	if absi(dx)+absi(dz)>42: return false
	var path:Array=p.route
	while at!=to:
		var next:=at
		if dx:
			next=at-at%size+((at+signi(dx))&(size-1))
		if next!=at and map[next]>0 and absi(map[next]-map[at])<=3:
			dx-=signi(dx)
		else:
			next=at+signi(dz)*size
			if not dz or map[next]<=0 or absi(map[next]-map[at])>3:
				path.clear()
				return false
			dz-=signi(dz)
		path.append(next)
		at=next
	path.reverse()
	p.active=true
	p.job=job
	p.target=to
	return true

func _plan(slice:int,s,last:int,stride:int,count:int,outputs:Array) -> void:
	var start:=slice*count/outputs.size()
	var end:=(slice+1)*count/outputs.size()
	var plans:Array[Vector4i]=[]
	var people:Array=s.people
	var villages:Array=s.villages
	var tick:int=s._ticks
	var now:=tick/10
	var elapsed:float=s.elapsed
	var seedpart:int=s.seed_value+tick*3812015801
	var size:int=s.SIZE
	var elevations:PackedInt32Array=s.elevation
	var rivers:PackedInt32Array=s.geo.get("rivers",PackedInt32Array())
	var first:=last-start*stride
	for index in range(first,first-(end-start)*stride,-stride):
		var p:Dictionary=people[index]
		var previous:int=p.last_tick
		var ticks:=clampi(tick-previous,1,10)
		var years:=now-previous/10
		if p.get("aboard",0)>0:
			p.last_tick=tick
			if years: p.age+=years
			continue
		var clan:int=p.clan
		var position:=Vector2(p.x,p.z)
		var at:=roundi(position.y)*size+posmod(roundi(position.x),size)
		var h:=elevations[at]
		if h<=0 or p.wet or p.age+years>=p.life or (clan<0 and p.satiety<=years) or p.job=="soldier":
			plans.append(Vector4i(index,SPECIAL,0,0))
			continue
		p.last_tick=tick
		if years:
			p.age+=years
			if clan<0: p.satiety-=years
		if p.wait>0:
			p.wait-=ticks
			if p.wait>0: continue
			p.wait=0
		if not p.active:
			if clan<0:
				plans.append(Vector4i(index,FORAGE,_goal(s,p,at,tick),0))
				continue
			var v:Dictionary=villages[clan]
			var home:int=v.center if v.towns<2 else s._nearest(clan,at)
			if p.cargo:
				if v.towns and _route(p,at,home,"return",elevations,size): continue
				plans.append(Vector4i(index,WORK,home,-2))
				continue
			var field:=-1
			if v.food<26+2*v.pop: field=s._local_field(clan,at,v)
			# All candidate paths stay private. A farmer's reservation
			# succeeds only after earlier workers have claimed their plots.
			if v.wood>=2 and v.next_restock<=elapsed and not v.projects.has(home) and v.next_bids.get(home,0.0)<=elapsed:
				var request:int=s._population.request(s,v,clan,at,home)
				if request and v.wood>=s.BUILD_COST[request]:
					plans.append(Vector4i(index,WORK,home,field))
					continue
				plans.append(Vector4i(clan,PAUSE_BUILD,7 if request else 15,home))
			if field>=0:
				var ok:=_route(p,at,field,"farm",elevations,size)
				plans.append(Vector4i(index,FIELD if ok else WORK,home,field))
				continue
			if ((v.food<5 and v.get("forage",0)<=elapsed)
					or (v.wood<16+v.towns*4 and v.logging<=elapsed)
					or (not v.partners.is_empty() and (elapsed>=v.mission_time or (elapsed>=v.trader and v.food>=10)))):
				plans.append(Vector4i(index,WORK,home,field))
				continue
			if s._distance_sq(home,at)>40:
				if not _route(p,at,home,"walk",elevations,size): plans.append(Vector4i(index,WORK,home,field))
				continue
			var random:int=(p.id*1597334677+seedpart)&0xffffffff
			var dest:int=s._offset(at,random%7-3,(random>>13)%7-3)
			if dest<0 or elevations[dest]<=0 or not _route(p,at,dest,"walk",elevations,size): p.wait=15
			continue
		var route:Array=p.route
		if route.is_empty():
			if p.job=="walk":
				p.active=false
			elif p.job=="return" or p.job=="farm":
				plans.append(Vector4i(index,DELIVER if p.job=="return" else REAP,p.target,0))
				p.active=false
				p.job="walk"
			else:
				plans.append(Vector4i(index,FINISH,0,0))
			continue
		var next:int=route.back()
		if p.job!="flee" and (elevations[next]<=0 or absi(h-elevations[next])>3):
			plans.append(Vector4i(index,INTERRUPT,0,0))
			continue
		var target:=Vector2(next%size,next/size)
		if target.x-position.x>size/2: target.x-=size
		if position.x-target.x>size/2: target.x+=size
		var river:=not rivers.is_empty() and rivers[at]>=0
		var remaining:=ticks*(0.12 if river else (0.16 if p.cargo else 0.20))
		var consumed:=0
		# Long cadence still advances at walking speed around turns.
		# Keep each turn on the nearest copy of the longitude seam.
		if ticks>5:
			while consumed<2 and consumed+1<route.size():
				var length:=position.distance_to(target)
				if length>=remaining: break
				var beyond:int=route[-2-consumed]
				if elevations[beyond]<=0 or absi(elevations[next]-elevations[beyond])>3: break
				remaining-=length
				consumed+=1
				position=Vector2(fposmod(target.x,size),target.y)
				next=beyond
				target=Vector2(next%size,next/size)
				if target.x-position.x>size/2: target.x-=size
				if position.x-target.x>size/2: target.x+=size
		position=position.move_toward(target,remaining)
		if position==target: consumed+=1
		p.x=fposmod(position.x,size)
		p.z=position.y
		if consumed:
			for n in consumed: route.pop_back()
			if route.is_empty():
				var noise:int=(p.id*1597334677+seedpart)&0xffffffff
				p.wait=s.BUILD_TICKS if p.build else (21+noise%28 if p.job=="walk" else 4+noise%12)
		if clan<0: plans.append(Vector4i(index,TRACK,0,0))
	outputs[slice]=plans

func _goal(s,p:Dictionary,at:int,tick:int) -> int:
	# A per-person stream gives identical tie breaking for any partition.
	# Inspect cardinal cells directly; _neighbors() also mutates a cache.
	var noise:int=(p.id*1597334677+tick*3812015801+s.seed_value)&0xffffffff
	var goal:=at
	var best:=-INF
	var size:int=s.SIZE
	var peer:int=p.peer
	for delta in [Vector2i(-2,0),Vector2i(0,-2),Vector2i(0,0),Vector2i(0,2),Vector2i(2,0)]:
		var i:int=s._offset(at,delta.x,delta.y)
		if i<0 or not s._arable(i): continue
		noise=(1664525*noise+1013904223)&0xffffffff
		var score:=noise/2147483648.0
		if s.objects[i]==1: score+=0.9
		if peer>=0: score-=sqrt(float(s._distance_sq(i,peer)))*0.94
		if not s.geo.is_empty(): score+=s.geo.moisture[i]*1.3
		var row:=i-i%size
		for edge in [row+posmod(i-1,size),row+(i+1)%size,i-size,i+size]:
			if edge>=0 and edge<s.CELLS and (s.elevation[edge]<=0 or s.is_river(edge)):
				score+=1.4
				break
		if score>best:
			goal=i
			best=score
	return goal
