extends SceneTree
const Chart=preload("res://seachart.gd")
var failures:=0
func check(passed:bool,description:String):
	if not passed:
		failures+=1
		if failures<5:printerr("FAIL ",description)

# An independent flood fill checks the union of row runs, seam included.
func check_map(h:PackedInt32Array,w:int,atlas):
	var labelled:=PackedByteArray()
	labelled.resize(h.size())
	labelled.fill(0)
	var known:={}
	for start in h.size():
		if h[start]<=0:
			check(atlas.land[start]==0,"water")
			continue
		if labelled[start]:continue
		var mark:int=atlas.land[start]
		check(mark!=0 and not known.has(mark),"distinct components")
		known[mark]=true
		var need:=PackedInt32Array([start])
		labelled[start]=1
		var step:=0
		while step<need.size():
			var at:=need[step]
			step+=1
			check(atlas.land[at]==mark,"connected land")
			var row:=at-at%w
			for next in [at-w,at+w,row+posmod(at-1,w),row+(at+1)%w]:
				if next<0 or next>=h.size() or h[next]<=0 or labelled[next]:continue
				labelled[next]=1
				need.append(next)
		check(atlas.sizes[mark]==step,"component area")

func _init():
	var atlas=Chart.new()
	var single=Chart.new()
	var rng=RandomNumberGenerator.new()
	rng.seed=51
	var cells:=PackedInt32Array()
	for w in [128,512,1024]:
		cells.resize(w*(w>>1))
		for i in cells.size():cells[i]=2 if rng.randf()<.59 else 0
		atlas.index_map(cells,w)
		single.index_map(cells,w,false)
		check(atlas.land==single.land and atlas.sizes==single.sizes,"stable labels across workers")
		check_map(cells,w,atlas)
	cells.fill(0)
	atlas.index_map(cells,1024)
	var sim:={"elevation":cells,"SIZE":1024}
	for count in 260:
		var reach:=170 if count==259 else 8
		atlas.start(1,256*1024,reach)
		atlas.advance(sim,{},10)
		if count==259:
			single.index_map(cells,1024)
			single.resume(atlas.work.duplicate(true))
			while not single.advance(sim,{},1400):pass
		while not atlas.advance(sim,{},1400):pass
		check(atlas.work.queue.size()==1+2*reach*(reach+1),"wrapped survey and stamp rollover")
	check(single.work==atlas.work,"mid-voyage resume")
	check(atlas.seen.size()<=512*512,"bounded search memory")
	print("Map checks failed ",failures)
	quit(failures)
