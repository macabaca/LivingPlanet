extends SceneTree
const Geo = preload("res://geography.gd")
const CASES = [
	{"width":128,"scale":1.22,"rain":0.53,"land":0.52,"rivers":0.},
	{"width":256},
	{"width":512,"scale":.55,"land":.65,"heights":1.8,"rivers":2.},
	{"width":1024,"land":.17,"heat":-9.0},
	{"width":2048}
]
func digest(value:Dictionary):
	var out:PackedStringArray=[]
	for key in value:
		out.append(str(hash(value[key])))
	return ",".join(out)

# Captured before parallelising on Godot 4.8 x86_64. Order follows the
# dictionary returned by the original generator, including the area ratio.
const EXPECTED = [
	"3135541617,3300977875,3228368691,3707769609,1491862228,3300977875,1538195377,4229030120,2777408692",
	"3165321059,1289472948,1848921229,2320163962,2111664936,1872655908,2210629943,35051542,3098437216",
	"2978051318,2161894488,3200444544,4150751097,1635712242,664667648,1933494352,3707044967,1565230360",
	"826623848,106804262,381489687,3822709155,4154100813,666949582,1425790149,1245505549,3610163264",
	"79599757,2060271234,3113188292,4117440619,4009254313,3990575118,2305169968,3314714335,1653208525"
]

func _initialize():
	var arguments:=OS.get_cmdline_user_args()
	for i in CASES.size():
		var opts:Dictionary=CASES[i]
		var job:=Geo.new()
		var started:=Time.get_ticks_usec()
		var geo:=job.generate(42+i,opts)
		var elapsed:=(Time.get_ticks_usec()-started)/1000.
		print(opts.width," parallel_ms ",elapsed," Godot_peak_MiB ",OS.get_static_memory_peak_usage()/1048576.)
		print(job._timings)
		assert(digest(geo)==EXPECTED[i],str(opts.width))
		assert(job.progress().fraction==1.)
		if "--single" in arguments:
			var single:=Geo.new()
			single.max_workers=1
			started=Time.get_ticks_usec()
			var serial:=single.generate(42+i,opts)
			var duration:=(Time.get_ticks_usec()-started)/1000.
			print(opts.width," single_ms ",duration," speedup ",snappedf(duration/elapsed,.01))
			for key in geo:assert(geo[key]==serial[key],str(key))
		if opts.width==256:
			var edited:PackedInt32Array=geo.elevation.duplicate()
			for at in range(951,edited.size(),73):
				edited[at]=3 if edited[at]<=0 else -1
			var output:=geo.duplicate(true)
			Geo.new().reroute(edited,output,opts)
			assert(output.flow.size()==edited.size() and output.rivers!=geo.rivers)
			var second:=Geo.new()
			second.max_workers=1
			second.reroute(edited,geo,opts)
			for key in output:assert(output[key]==geo[key],"reroute "+key)
	print("PARALLEL_GEO_OK")
	quit()
