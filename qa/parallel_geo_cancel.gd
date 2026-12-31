extends SceneTree
const Geo=preload("res://geography.gd")

func interrupt(at:float):
	var job=Geo.new()
	var work:=Thread.new()
	var start:=Time.get_ticks_usec()
	var error:=work.start(job.generate.bind(42,{"width":1024}))
	assert(error==OK)
	var previous:=-1.
	var last:=""
	var monotonic:=true
	while work.is_alive() and previous<at:
		var current:=job.progress()
		if current.fraction<previous:monotonic=false
		previous=current.fraction
		last=current.stage
		OS.delay_msec(1)
	var cancel_at:=Time.get_ticks_usec()
	job.cancel()
	var result:Dictionary=work.wait_to_finish()
	assert(monotonic)
	assert(result.is_empty() and job.is_cancelled())
	print("Cancelled ",last," after ",(cancel_at-start)/1000.," ms, returned after ",(Time.get_ticks_usec()-cancel_at)/1000.," ms")

func _initialize():
	for step in [.05,.48,.61,.80,.89]:
		interrupt(step)
	print("GEO_CANCEL_OK")
	quit()
