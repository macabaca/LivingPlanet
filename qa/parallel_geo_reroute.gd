extends SceneTree
const Geo=preload("res://geography.gd")

func _initialize():
	var width:=1024
	var opt:={"width":width}
	var original:=Geo.new().generate(42,opt)
	var altered:PackedInt32Array=original.elevation.duplicate()
	for i in range(1000,altered.size(),307):
		altered[i]=2 if altered[i]<=0 else -1
	var timer:=Time.get_ticks_usec()
	Geo.new().reroute(altered,original,opt)
	print("Edited coast ",width," reroute_ms ",(Time.get_ticks_usec()-timer)/1000.)
	print("Rivers ",hash(original.rivers)," flow ",hash(original.flow)," moisture ",hash(original.moisture))
	# These three hashes were captured from the pre-parallel implementation.
	assert(hash(original.rivers)==2974273052)
	assert(hash(original.flow)==2435368700)
	assert(hash(original.moisture)==1336256525)
	print("GEO_REROUTE_OK")
	quit()
