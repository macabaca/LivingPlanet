extends SceneTree

var app
func _initialize() -> void:
	verify.call_deferred()

func snap(tag: String) -> void:
	for i in range(5): await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("res://../qa/voyage_"+tag+".png")

func click(position: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = position
	root.push_input(move,true)
	for state in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = state
		event.position = position
		root.push_input(event,true)

func find_button(node:Node,match_text:String) -> Button:
	if node is Button and match_text in node.text and not node.disabled:
		return node
	for c in node.get_children():
		var btn := find_button(c,match_text)
		if btn: return btn
	return null

func press(label:String):
	var button := find_button(app.panels.page,label)
	assert(button!=null,label)
	click(button.get_global_rect().get_center())
	await process_frame

func wait_gen() -> void:
	for i in range(950):
		await process_frame
		if app.build_thread==null and not app.generated.is_empty() and app.creator.previews.is_stopped():
			return

func verify():
	app=load("res://main.tscn").instantiate()
	app.params.width=512
	app.save_path="user://fleet-ui-%d.sav"%Time.get_ticks_msec()
	root.add_child(app)
	await wait_gen()
	var editor = app.creator
	assert(editor.widths.size()==4 and editor.WIDTHS==[512,1024,2048,4096])
	for i in [0,1,2,3,0]:
		click(editor.widths[i].get_global_rect().get_center())
		var zone: Rect2 = editor.knobs.people.get_global_rect()
		click(Vector2(zone.end.x-4,zone.get_center().y))
		assert(editor.values.people==[1536,4096,4096,8192][i])
	print("PASS world size and starting population")
	var slider:Rect2=editor.knobs.people.get_global_rect()
	click(Vector2(slider.position.x+slider.size.x*.43,slider.get_center().y))
	assert(editor.values.people==96)
	await wait_gen()
	await snap("generator")
	click(editor.start_button.get_global_rect().get_center())
	await wait_gen()
	assert(not app.previewing)
	assert(app.sim.people.size()==96)
	app.speed=0.
	for i in 50:
		app.sim.step(5.)
		app.sample()
	var nav=app.sim.navy
	print("Nations ",app.sim.villages.size()," ports ",nav.ports.size()," vessels ",nav.ships.size()," counts ",nav.stats)
	assert(not nav.ports.is_empty())
	for i in range(25):
		if not nav.ships.is_empty(): break
		app.sim.step(1.)
	assert(not nav.ships.is_empty())
	app.refresh()
	app.sync_view(0.)
	app.hud.cue=""
	await snap("map")
	click(app.hud.targets.help.get_global_rect().get_center())
	await snap("help")
	assert(app.page=="help")
	await press("返回星球")
	click(app.hud.targets.fleet.get_global_rect().get_center())
	await snap("log")
	assert(app.page=="fleet")
	await press("跟随")
	assert(app.page=="" and app.follow_id<app.SHIP_ID)
	await create_timer(0.55).timeout
	await snap("sail")
	var shortcut := InputEventKey.new()
	shortcut.keycode=KEY_F
	shortcut.pressed=true
	root.push_input(shortcut,true)
	await process_frame
	assert(app.page=="fleet")
	await press("港口")
	await snap("harbors")
	assert(app.panels.fleet_tab==1)
	await press("定位")
	assert(app.page=="" and app.follow_id==0)
	await create_timer(0.55).timeout
	await snap("port")
	app.command("nation%d"%nav.ships[0].clan)
	await snap("country")
	await press("航海志")
	assert(app.page=="fleet")
	assert(app.panels.fleet_scope==nav.ships[0].clan)
	await snap("scope")
	await press("查看全球")
	assert(app.panels.fleet_scope==-1)
	await press("国家与聚落")
	await snap("nations")
	await press("航海志")
	assert(app.page=="fleet")
	print("FLEET_INTEGRATION_OK")
	app.music.stop()
	app.sfx.stop()
	await create_timer(.3).timeout
	quit()
