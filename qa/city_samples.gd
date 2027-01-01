extends SceneTree
## Export samples from the same run of town_study.gd with "stages".
## Example arguments: -- organic3 252976 4.5.0
const Archive=preload("res://planet_archive.gd")

func _init():
	var args=OS.get_cmdline_user_args()
	var h:=int(args[1])
	var target:String="res://../build/"+args[2]+"/"
	target=ProjectSettings.globalize_path(target).simplify_path()+"/"
	if DirAccess.make_dir_recursive_absolute(target)!=OK:
		quit(1)
		return
	for early in [true,false]:
		var tag:String=args[0]+("150" if early else "")
		var f=FileAccess.open("res://../qa/"+tag+".sav",FileAccess.READ)
		var data:Dictionary=Archive.read(f)
		f.close()
		data.erase("marks")
		var world:Dictionary=data.world
		var width:int=world.settings.width
		var c:Dictionary=world.settlements[h]
		data.focus=Vector2(h%width,h/width)
		data.distance=10. if early else 16.
		data.tilt=.89
		data.speed=0.
		data.borders=false
		data.routes=false
		var path:=target+("XimuVillage.sav" if early else "Ximu.sav")
		if FileAccess.file_exists(path):
			printerr("Sample already exists")
			quit(1)
			return
		var out=FileAccess.open(path,FileAccess.WRITE)
		if not out:
			quit(1)
			return
		var ok:=Archive.store(out,data,true)
		out.close()
		var check=FileAccess.open(path,FileAccess.READ)
		var restored=Archive.read(check)
		check.close()
		if not ok or restored==null or restored.world.fronts!=world.fronts or restored.world.settlements[h]!=c:
			printerr("Sample verification failed")
			quit(1)
			return
		print("sample ",path," people=",c.pop," homes=",c.houses+c.infill)
	quit()
