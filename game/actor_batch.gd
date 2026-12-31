extends RefCounted

## All workers see the same fixed-step snapshot. Each fills one private
## command buffer. Only the caller changes people, inventories, reservations,
## relationships, the world RNG and the spatial indices after the barrier.
enum { SPECIAL, ABOARD, WAIT, MOVE, WAYPOINT, TWO_WAYPOINTS, THREE_WAYPOINTS, FINISH, WORK, FORAGE }
var cores:=clampi(OS.get_processor_count(),1,8)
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
	# The old descending census order also makes deletions safe here.
	var people:Array=s.people
	var index:=last
	var tick:int=s._ticks
	for buffer:PackedVector4Array in outputs:
		for cmd in buffer:
			var p:Dictionary=people[index]
			var action:=int(cmd.z)
			if action==SPECIAL:
				s._actor_tick(index)
				index-=stride
				continue
			p.last_tick=tick
			if cmd.w!=0:
				p.age+=int(cmd.w)
				if p.clan<0: p.satiety-=int(cmd.w)
			match action:
				WAIT:
					p.wait=int(cmd.x)
				MOVE, WAYPOINT, TWO_WAYPOINTS, THREE_WAYPOINTS:
					if p.wait>0: p.wait=0
					p.x=cmd.x
					p.z=cmd.y
					if action>=WAYPOINT:
						for n in action-MOVE: p.route.pop_back()
						if p.route.is_empty():
							p.wait=28 if p.build else s._rng.randi_range(4,15)
							if p.job=="walk": p.wait=s._rng.randi_range(21,48)
					if p.clan<0: s._track(p)
				WORK:
					p.wait=0
					s._choose_job(p,int(cmd.x),int(cmd.y))
				FORAGE:
					p.wait=0
					s._forage(p,int(cmd.x))
				FINISH:
					s._finish(p)
			index-=stride

func _plan(slice:int,s,last:int,stride:int,count:int,outputs:Array) -> void:
	var start:=slice*count/outputs.size()
	var end:=(slice+1)*count/outputs.size()
	var plans:=PackedVector4Array()
	plans.resize(end-start)
	plans.fill(Vector4.ZERO)
	var people:Array=s.people
	var tick:int=s._ticks
	var now:=tick/10
	var size:int=s.SIZE
	var elevations:PackedInt32Array=s.elevation
	var rivers:PackedInt32Array=s.geo.get("rivers",PackedInt32Array())
	var index:=last-start*stride
	for offset in end-start:
		var p:Dictionary=people[index]
		index-=stride
		var previous:int=p.last_tick
		var ticks:=clampi(tick-previous,1,10)
		var years:=now-previous/10
		if p.get("aboard",0)>0:
			plans[offset]=Vector4(0,0,ABOARD,years)
			continue
		var clan:int=p.clan
		# Mortality, flooding and wars can change jobs of other actors.
		# Resolve those on the ordered side, including any cancelled levy.
		if p.age+years>=p.life or (clan<0 and p.satiety<=years) or p.wet or p.job=="soldier": continue
		var position:=Vector2(p.x,p.z)
		var at:=roundi(position.y)*size+posmod(roundi(position.x),size)
		var h:=elevations[at]
		if h<=0: continue
		if p.wait>ticks:
			plans[offset]=Vector4(p.wait-ticks,0,WAIT,years)
			continue
		if not p.active:
			if clan<0:
				plans[offset]=Vector4(_goal(s,p,at,tick),0,FORAGE,years)
			else:
				var v:Dictionary=s.villages[clan]
				var home:int=v.center if v.towns<2 else s._nearest(clan,at)
				var field:=-2
				if not p.cargo and v.food<26+2*v.pop:
					field=s._local_field(clan,at,v)
				plans[offset]=Vector4(home,field,WORK,years)
			continue
		if p.route.is_empty():
			plans[offset]=Vector4(0,0,FINISH,years)
			continue
		var next:int=p.route.back()
		if p.job!="flee" and (elevations[next]<=0 or absi(h-elevations[next])>3): continue
		var target:=Vector2(next%size,next/size)
		if target.x-position.x>size/2: target.x-=size
		if position.x-target.x>size/2: target.x+=size
		var river:=not rivers.is_empty() and rivers[at]>=0
		var remaining:=ticks*(0.12 if river else (0.16 if p.cargo else 0.20))
		var consumed:=0
		# Long cadence still advances at walking speed around turns.
		# Keep each turn on the nearest copy of the longitude seam.
		if ticks>5:
			while consumed<2 and consumed+1<p.route.size():
				var length:=position.distance_to(target)
				if length>=remaining: break
				var beyond:int=p.route[-2-consumed]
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
		plans[offset]=Vector4(fposmod(position.x,size),position.y,MOVE+consumed,years)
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
