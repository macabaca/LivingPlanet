extends SceneTree

# Deterministic date-line stress case, independent from the simulation.
class World:
	var SIZE := 2048
	var villages := []
	var elevation := PackedInt32Array()
	var territory := PackedInt32Array()
	var navy := {"ports":{},"ships":[]}
	func _init() -> void:
		elevation.resize(SIZE*SIZE/2)
		elevation.fill(-2)
		territory.resize(elevation.size())
		territory.fill(-1)
		var sites := []
		for y in range(500,526):
			for x in range(-24,25):
				var at := y*SIZE+posmod(x,SIZE)
				elevation[at]=1
				territory[at]=0
				if x%3==0 and y%3==0:sites.append(at)
		sites.push_front(512*SIZE-1)
		sites.push_front(512*SIZE)
		villages.append({"name":"青岚群岛与海湾联邦","color":Color.LIGHT_BLUE,"pop":2214,"center":sites.front(),"hubs":sites,
			"leader":"云起","government":"议会","stability":51,"food":111,"wood":216,"houses":350,
			"farms":122,"towns":sites.size(),"barns":47,"towers":12,"founded":3})
	func capacity(_id):
		return {"housing":2033,"food":3314,"land":2871,"area":1274,"limit":2033,"overload":181,"losses":7,"stress":19,"reason":"住房"}

var ui
var actions := []
var world := World.new()

func _initialize(): verify.call_deferred()

func press(caption:String):
	for child in ui.page.get_children():
		if child is Button and caption in child.text and not child.disabled:
			child.pressed.emit()
			return
	assert(false,caption)

func pointer(pos:Vector2, key:int, down:bool):
	var event:=InputEventMouseButton.new()
	event.position=pos
	event.button_index=key
	event.pressed=down
	ui.territory_chart._gui_input(event)

func snap(tag:String):
	for i in 2:await process_frame
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("res://../qa/atlas_ui_"+tag+".png")

func verify():
	ui=load("res://panels.gd").new()
	root.add_child(ui)
	ui.action.connect(func(key):actions.append(key))
	var timer:=Time.get_ticks_usec()
	ui.show_page("nation0",world,[],false)
	print("2048 setup us ",Time.get_ticks_usec()-timer)
	var chart=ui.territory_chart
	assert(chart.visible_ids.size()==world.villages[0].hubs.size())
	assert(chart.coordinates[0].distance_to(chart.coordinates[1])<12)
	var saved=chart.surface.get_shader_parameter("owners")
	await snap("seam")
	timer=Time.get_ticks_usec()
	press("下页")
	print("2048 list page us ",Time.get_ticks_usec()-timer)
	assert(ui.holdings_page==1)
	timer=Time.get_ticks_usec()
	press("放大地图")
	print("2048 expand us ",Time.get_ticks_usec()-timer)
	chart=ui.territory_chart
	assert(chart.expanded and chart.surface.get_shader_parameter("owners")==saved)
	var orig:Vector2=chart.middle
	var zoom:Vector2=chart.span
	pointer(chart.size/2.,MOUSE_BUTTON_WHEEL_UP,true)
	assert(chart.middle.is_equal_approx(orig) and chart.span.x<zoom.x)
	pointer(chart.coordinates[22],MOUSE_BUTTON_LEFT,true)
	pointer(chart.coordinates[22],MOUSE_BUTTON_LEFT,false)
	assert(chart.selected==22)
	press("下一个")
	assert(chart.selected==23)
	press("上一个")
	assert(chart.selected==22)
	var start:Vector2=chart.coordinates[22]
	pointer(start,MOUSE_BUTTON_LEFT,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=start+Vector2(44.,21.)
	chart._gui_input(motion)
	pointer(motion.position,MOUSE_BUTTON_LEFT,false)
	assert(chart.selected==22 and chart.coordinates[22].distance_to(motion.position)<.01)
	await snap("expanded")
	press("全球地图")
	assert(chart.span.x==world.SIZE)
	await snap("dense")
	press("国家全境")
	assert(chart.span.x==zoom.x)
	press("定位到星球")
	assert(actions[-1]=="hub%d"%chart.locations[22])
	press("返回档案")
	assert(not ui.chart_open and not ui.territory_chart.expanded)
	press("返回星球")
	assert(actions[-1]=="resume")
	ui.show_page("",world,[],false)
	assert(ui.chart_fields.is_empty())
	print("ATLAS_UI_OK")
	quit()
