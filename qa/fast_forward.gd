extends SceneTree
## Run -- make once, then -- 15 32000 or -- 15 40000 city.
func _initialize():
	var scene=load(get_script().resource_path.get_base_dir().path_join("speed_trial.gd"))
	root.add_child(scene.new())
