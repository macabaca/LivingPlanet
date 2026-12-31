extends SceneTree
var app
func _initialize(): verify.call_deferred()
func snap(name:String):
	for i in range(3): await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("res://../qa/empire_ui_"+name+".png")
func click(pos:Vector2):
	var move := InputEventMouseMotion.new()
	move.position=pos
	root.push_input(move,true)
	for state in [true,false]:
		var button:=InputEventMouseButton.new()
		button.position=pos
		button.button_index=MOUSE_BUTTON_LEFT
		button.pressed=state
		root.push_input(button,true)
func find_button(node:Node,caption:String) -> Button:
	for child in node.get_children():
		if child is Label and child.text==caption and node is Button:return node
		if child is Button and caption in child.text and not child.disabled:return child
		var btn:=find_button(child,caption)
		if btn:return btn
	return null
func press(caption:String):
	var b= find_button(app.panels.page,caption)
	assert(b,caption)
	click(b.get_global_rect().get_center())
	await process_frame
func verify():
	app=load("res://main.tscn").instantiate()
	app.params.width=256
	app.save_path="user://empire-view-%d"%Time.get_ticks_msec()
	app.params.people=48
	root.add_child(app)
	for i in range(950):
		await process_frame
		if not app.generated.is_empty() and not app.build_thread:break
	app.creator.start_button.pressed.emit()
	app.speed=0.
	var sim=app.sim
	for i in 90:
		sim.step(5.)
		app.sample()
	app.sync_view(0.)
	app.refresh()
	app.command("nations")
	await snap("rank")
	await press("陆块")
	assert(app.panels.ranking=="lands")
	await press("跨海")
	await snap("land")
	var id=-1
	for index in app.panels._ranked(false,"pop"):
		if sim.civil.governance(sim,index).lands>1:
			id=index
			break
	assert(id>=0,"no cross-sea nation found")
	print(sim.villages[id].name,"  ",sim.civil.governance(sim,id),"  ",sim.capacity(id))
	app.command("nation%d"%id)
	await snap("profile")
	await press("放大地图")
	await snap("expanded")
	await press("全球地图")
	await snap("full")
	await press("下一个")
	await snap("select")
	await press("国家全境")
	await press("返回档案")
	await press("全球地图")
	await snap("globe")
	await press("政务与科技")
	await snap("gov")
	await press("人口与版图")
	await press("仅看海外")
	await snap("overseas")
	if find_button(app.panels.page,"下页"):
		await press("下页")
		assert(app.panels.holdings_page==1)
	await press("定位")
	assert(app.page=="")
	app.command("nation%d"%id)
	await process_frame
	var chart=app.panels.territory_chart
	click(chart.global_position+chart.coordinates[0])
	assert(app.page=="")
	app.command("nation%d"%id)
	await press("聚焦版图")
	assert(app.realm_id==id)
	app.command("next_land")
	await snap("focused")
	app.command("focus_country")
	app.command("fleet")
	await snap("fleet")
	print("EMPIRE_UI_OK")
	app.music.stop()
	app.sfx.stop()
	await create_timer(.3).timeout
	quit()
