extends SceneTree
const Sim=preload("res://sim.gd")
const Archive=preload("res://planet_archive.gd")
var failed:=0

func check(value:bool,key:String):
	if not value:
		failed+=1
		printerr("FAIL ",key)

func verify(ocean:bool):
	var s=Sim.new()
	if ocean:
		s.new_ocean(16,{"width":512})
	else:
		s.new_world(812,true,false,{"width":512,"people":384})
		s.step(90)
	var path:="user://qa-split-%d.sav"%Time.get_ticks_usec()
	var saved:={"format":5,"world":s.dump(false)}
	var output:=FileAccess.open(path,FileAccess.WRITE)
	check(Archive.store(output,saved,true),"save")
	output.close()
	check(saved.format==5 and not saved.world.elevation.is_empty(),"source unchanged")
	var input:=FileAccess.open(path,FileAccess.READ)
	var restored=Archive.read(input)
	input.close()
	check(restored.format==6 and saved.world==restored.world,"all layers")
	var clone=Sim.new()
	clone.restore(restored.world,false)
	check(s.territory==clone.territory,"territory")
	clone.step(15.)
	s.step(15.)
	check(s.dump(false)==clone.dump(false),"deterministic continuation")
	output=FileAccess.open(path,FileAccess.READ_WRITE)
	output.resize(output.get_length()-12)
	output.close()
	input=FileAccess.open(path,FileAccess.READ)
	check(Archive.read(input)==null,"truncated archive refused")
	input.close()
	DirAccess.remove_absolute(path)

func _init():
	verify(true)
	verify(false)
	print("Archive failures ",failed)
	quit(failed)
