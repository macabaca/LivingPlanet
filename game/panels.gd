extends CanvasLayer

signal action(key: String)

const G=preload("res://globe.gd")
const Emblem = preload("res://ui/insignia.gd")
const TerritoryMap = preload("res://ui/territory_map.gd")
const Signs = preload("res://ui/signs.gd")
const INK := Color("#103746")
const NIGHT := Color("#092937")
const SOFT := Color("#acd4cf")
const CREAM := Color("#fff6df")
const GOLD := Color("#ffcb6a")
const MINT := Color("#71dbcb")
const EDGE := Color("#497882")
const CURVES := [Color("#ff936b"), Color("#64b7ff"), MINT]
const SHIP_TYPES := ["explore","trade","settle","war"]
const SHIP_NAMES := ["探索","贸易","移民","作战"]
const SHIP_ICONS := ["compass","cargo","house","war"]
const TECHS := ["农耕","木工","灌溉","冶铁","文字","商路","城防","医学","星历","造船","航海","远洋"]
const DETOUR := {
	"creator": ["打开世界生成器", "你可以先预览地貌和气候，再决定是否进入新世界。", "前往生成器"],
	"load": ["读取存档", "将回到上一次手动存档时的世界。", "确认读取"],
	"quit": ["退出游戏", "要离开这颗星球吗？", "退出游戏"],
}

var regular: SystemFont
var bold: SystemFont
var signs: Dictionary
var shade: ColorRect
var page: Control
var world
var samples := []
var overview_tab := 0
var saved := false
var nation_page := 0
var nation_query := ""
var fleet_tab := 0
var fleet_page := 0
var fleet_query := ""
var fleet_scope := -1
var harbor_art: Texture2D
var dossier := -1
var policy_view := false
var world_map := false
var holdings_page := 0
var overseas_only := false
var ranking := "pop"
var state_info := {}
var capacities := {}
var mapped_lands := {}
var territory_chart: Control
var chart_fields := {}
var chart_state := {}
var chart_open := false

func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	regular = SystemFont.new()
	regular.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans SC","PingFang SC","WenQuanYi Zen Hei"])
	bold = SystemFont.new()
	bold.font_names = regular.font_names
	bold.font_weight = 700
	signs = Signs.render()
	shade = ColorRect.new()
	shade.color = Color("#021320ac")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.mouse_force_pass_scroll_events = false
	hide()

func show_page(key: String, sim, history: Array, has_save: bool) -> void:
	if is_instance_valid(territory_chart):
		chart_state = {"center":territory_chart.middle,"span":territory_chart.span.x,"selection":territory_chart.selected}
	territory_chart = null
	if key!="nation%d"%dossier:
		chart_open=false
		chart_state.clear()
	if sim!=world or key=="":
		chart_fields.clear()
		state_info.clear()
		capacities.clear()
		mapped_lands.clear()
		dossier = -1
		ranking = "pop"
	if page:
		page.hide()
		page.queue_free()
		page = null
	if key == "":
		overview_tab = 0
		nation_page = 0
		nation_query = ""
		fleet_tab = 0
		fleet_page = 0
		fleet_query = ""
		fleet_scope = -1
		world = null
		hide()
		return
	world = sim
	samples = history
	saved = has_save
	show()
	match key:
		"menu": _menu()
		"help": _help()
		"history": _history()
		"nations": _nations()
		"towns":
			overview_tab=1
			_nations()
		"fleet": _fleet()
		_:
			if key.begins_with("nation"):
				_nation(key.trim_prefix("nation").to_int())
			elif key.begins_with("town"):
				_town(key.trim_prefix("town").to_int())
			elif key in DETOUR:
				_confirm(key)

func _style(color: Color, radius: int, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(radius)
	s.bg_color = color
	if edge.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = edge
	return s

func _box(parent: Control, x: int, y: int, w: int, h: int, fill: Color, r := 14, edge := Color.TRANSPARENT) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",_style(fill,r,edge))
	parent.add_child(panel)
	panel.position = Vector2(x,y)
	panel.size = Vector2(w,h)
	return panel

func _text(parent: Control, message: String, x: int, y: int, w: int, h: int, sz: int, color := CREAM, strong := false, centered := false) -> Label:
	var label := Label.new()
	label.text = message
	label.add_theme_font_override("font", bold if strong else regular)
	label.add_theme_font_size_override("font_size",sz)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	label.position = Vector2(x,y)
	label.size = Vector2(w,h)
	return label

func _fit(parent: Control, message: String, x: int, y: int, w: int, h: int, sz: int, color := CREAM, strong := false) -> Label:
	var font := bold if strong else regular
	while sz>14 and font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>w:
		sz-=1
	var l := _text(parent,message,x,y,w,h,sz,color,strong)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size.x = w
	return l

func _sprite(parent: Control, key: String, x: int, y: int, size_px: int) -> void:
	var pic := TextureRect.new()
	pic.texture = signs[key]
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)
	pic.position = Vector2(x,y)
	pic.size = Vector2.ONE * size_px

func _button(key: String, caption: String, x: int, y: int, w: int, h: int, primary := false, inactive := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = inactive
	b.text = caption
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW if inactive else Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",22 if primary else 18)
	b.add_theme_stylebox_override("normal", _style(GOLD if primary else Color("#205261"),13,CREAM if primary else EDGE))
	b.add_theme_stylebox_override("hover", _style(Color("#ffe09d") if primary else Color("#296c77"),13,CREAM if primary else MINT))
	b.add_theme_stylebox_override("pressed", _style(Color("#f1b446") if primary else NIGHT,13,MINT))
	b.add_theme_stylebox_override("disabled", _style(Color("#123440"),13))
	b.add_theme_color_override("font_disabled_color",Color("#799099"))
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(state,NIGHT if primary else CREAM)
	page.add_child(b)
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.pressed.connect(func():
		if key.is_empty(): return
		if key.begins_with("list_"):
			_tab(key.right(1).to_int())
		elif key.begins_with("rank_"):
			ranking = key.trim_prefix("rank_")
			_tab(overview_tab)
		elif key.begins_with("profile_"):
			match key:
				"profile_switch": policy_view = not policy_view
				"profile_zoom":
					world_map = not world_map
					b.text="国家全境" if world_map else "全球地图"
					if territory_chart: territory_chart.reset_view(world_map)
					return
				"profile_detail": chart_open = not chart_open
				"profile_filter":
					overseas_only = not overseas_only
					holdings_page = 0
				"profile_prev": holdings_page -= 1
				"profile_next": holdings_page += 1
			show_page("nation%d"%dossier,world,samples,saved)
		elif key.begins_with("fleet_tab_"):
			fleet_tab = key.right(1).to_int()
			fleet_page = 0
			show_page("fleet",world,samples,saved)
		elif key.begins_with("sea_"):
			fleet_scope = key.trim_prefix("sea_").to_int()
			fleet_tab = 0
			fleet_page = 0
			fleet_query = ""
			if fleet_scope >= 0 and _ships_of(fleet_scope) == 0:
				fleet_tab = 1
			action.emit("fleet")
		elif key.begins_with("go_"):
			var destinations := key.split("_")
			var target := int(destinations[2])
			if destinations[1] == "nations":
				nation_page = target
			else:
				fleet_page = target
			show_page(destinations[1],world,samples,saved)
		elif key in DETOUR:
			show_page(key,world,samples,saved)
		else:
			action.emit(key.trim_prefix("yes_"))
	)
	return b

func _sheet(w: int, h: int, title: String, glyph: String) -> void:
	page = _box(shade,0,0,w,h,INK,25,EDGE)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	page.set_anchors_preset(Control.PRESET_CENTER)
	page.position = ((shade.size - Vector2(w,h))/2).round()
	_sprite(page,glyph,35,27,34)
	_text(page,title,83,15,w-295,56,29,CREAM,true)
	_button("resume", "返回星球", w-158,23,126,42)
	_box(page,32,85,w-64,1,EDGE,0)

func _menu() -> void:
	_sheet(872,554,"万象星球","sun")
	_text(page,"第 %d 年  ·  %s季      人口 %d" % [floori(world.elapsed/60)+1, "春夏秋冬"[floori(world.elapsed/15)%4], world.people.size()],242,22,365,45,17,SOFT)
	_text(page,"当前世界",34,105,260,33,20,MINT,true)
	_button("resume","继续观察",34,151,374,62,true)
	_button("save","保存进度",34,227,180,58)
	_button("load","读取存档" if saved else "暂无存档",228,227,180,58,false,not saved)
	_button("history","星球编年史",34,299,180,58)
	_button("help","操作指南",228,299,180,58)
	var fullscreen := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_button("fullscreen","退出全屏" if fullscreen else "切换全屏",34,371,180,58)
	_button("quit","退出游戏",228,371,180,58)
	_text(page,"星球种子  %d" % world.seed_value,34,446,377,31,16,SOFT)
	_text(page,"F5 保存   ·   F9 读取   ·   F11 全屏",34,477,377,31,16,SOFT)
	_text(page,"观察距离",451,105,220,33,20,MINT,true)
	_text(page,"按 R 切换",738,105,100,33,16,SOFT,false,true)
	for n in G.VIEWS.size():
		_button("zoom_%d"%n,G.VIEWS[n],451+79*n,151,71,62)
	_text(page,"从屋檐下到整颗星球，滚轮可微调远近。",451,226,394,29,16,CREAM)
	_text(page,"建筑、居民和城墙保持相同的相对大小。",451,257,394,29,16,SOFT)
	_text(page,"创建星球",451,306,280,33,20,MINT,true)
	var card := _box(page,451,351,387,166,NIGHT,17)
	_sprite(card,"forest",18,17,53)
	_text(card,"重塑陆海、气候与植被",87,13,286,33,19,CREAM,true)
	_text(card,"随机探索，或输入种子重访地貌",87,43,288,31,16,SOFT)
	_button("creator","打开世界生成器",471,439,347,58)

func _confirm(key: String) -> void:
	var text: Array = DETOUR[key]
	_sheet(620,315,text[0],"sun")
	_text(page,text[1],32,102,560,44,18,CREAM)
	_text(page,"未保存的进度将丢失。",32,146,556,41,18,GOLD,true)
	_button("menu","取消",32,221,257,58)
	_button("yes_"+key,text[2],303,221,285,58,true)

func _help() -> void:
	_sheet(1040,714,"操作指南","help")
	_text(page,"自由居民四人以上聚集且资源充足时可以建国。点击地图上的国名，查看领袖、科技与外交。",34,100,980,45,18,CREAM)
	var keys := [
		["左键拖动","观察模式下转动星球"],
		["单击 / 双击","单击跟随居民或动物，点空地取消。双击地表放大"],
		["右键拖动","使用任意工具时移动视角"],
		["滚轮 / R","滚轮缩放，Ctrl 调整俯仰，R 切换观察距离"],
		["W A S D / Q E","转动星球，Q 和 E 同 A 和 D"],
		["Home / G","返回全球视角 / 切换国家版图聚焦"],
		["空格 / Tab","暂停或继续 / 切换速度"],
		["[   ]","缩小或放大笔刷半径"],
		["N / B / V","国家与聚落 / 国界 / 外交路线"],
		["F","航海志。定位港口，跟随船只探索海洋"],
		["L / H / M","编年史 / 隐藏界面 / 切换声音"],
		["F5 / F9","保存进度 / 读取存档"],
		["F1 / F11 / Esc","操作指南 / 全屏 / 游戏菜单"]
	]
	_text(page,"镜头与快捷键",34,153,340,35,20,MINT,true)
	for i in keys.size():
		var y := 199 + i*36
		_box(page,34,y,138,33,NIGHT,9)
		_text(page,keys[i][0],34,y,138,33,16,GOLD,true,true)
		_text(page,keys[i][1],187,y,426,33,16,CREAM)
	var tools := [
		["inspect","观察","查看地形及居民正在做的事"],
		["raise","隆起","从海底造陆，或堆起山峰"],
		["lower","下沉","下挖海峡，改变聚落间的通路"],
		["forest","造林","在村庄附近种树，方便居民采伐"],
		["rain","降雨","滋润土地，让庄稼更快成熟"],
		["lightning","雷击","摧毁树木和建筑，也会伤及居民"],
		["person","移民","在陆地上安置一位自由居民"]
	]
	_text(page,"世界笔刷",631,153,340,35,20,MINT,true)
	for i in tools.size():
		var y := 196 + i*67
		_box(page,631,y,376,60,NIGHT,13)
		_sprite(page,tools[i][0],641,y+8,44)
		_text(page,"%d   %s" % [i+1, tools[i][1]],698,y+3,280,27,17,GOLD,true)
		_text(page,tools[i][2],698,y+29,300,26,16,CREAM)
	_button("menu","游戏菜单",726,23,136,42)

func _history() -> void:
	_sheet(1070,754,"星球编年史","history")
	_button("nations","国家与聚落",752,23,144,42)
	_text(page,"第 %d 年  ·  %s季    /    居民 %d    /    动物 %d" % [floori(world.elapsed/60)+1,"春夏秋冬"[floori(world.elapsed/15)%4],world.people.size(),world.animals.size()],283,22,460,45,17,SOFT)
	_text(page,"人口与聚落趋势",33,98,212,46,21,CREAM,true)
	var groups := ["全球人口","聚落","野生动物"]
	for i in 3:
		var x := 620 + i * 136
		_box(page,x,115,12,12,CURVES[i],6)
		_text(page,groups[i],x+23,101,106,40,16,CURVES[i],true)
	var chart := _box(page,32,150,1006,220,NIGHT)
	chart.draw.connect(_plot.bind(chart))
	chart.mouse_filter = Control.MOUSE_FILTER_STOP
	chart.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion:
			chart.queue_redraw()
	)
	chart.mouse_exited.connect(chart.queue_redraw)
	_text(page,"自由居民  %d"%_free_count(),344,380,191,44,17,SOFT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_text(page,"人口最多的国家",33,380,250,44,21,CREAM,true)
	_text(page,"近期纪事",570,380,250,44,21,CREAM,true)
	var table := _box(page,32,431,512,289,NIGHT)
	for j in 5:
		_text(table,["国家","人口","聚落","粮食","木材"][j], [15,146,227,302,389][j],6,84,31,16,SOFT,true,true)
	var list := _scroll(table,11,42,491,236)
	var ids := _ranked(false)
	for id in ids.slice(0,10):
		var v = world.villages[id]
		var row := _row(list,43)
		_click(row,"nation%d"%id,0,0,471,42)
		_arms(row,id,6,5,32)
		_fit(row,v.name,47,0,92,42,15,CREAM,true)
		for i in 4:
			_text(row,str([v.pop,v.towns,v.food,v.wood][i]),[135,216,291,378][i],0,84,42,16,CREAM,true,true)
	if ids.is_empty():
		_notice(list,"自由居民聚集后可以建立国家。")
	var frame := _box(page,568,431,470,289,NIGHT)
	_journal(frame,world.events,470,289)

func _plot(chart: Control) -> void:
	var max_value := 1
	for point in samples:
		max_value = maxi(max_value,maxi(point.x,maxi(point.y,point.z)))
	var ceiling := ceili(float(max_value)/4)*4
	for row in 5:
		var y := 25 + 39*row
		chart.draw_line(Vector2(70,y),Vector2(977,y),Color("#29535c"),1)
		chart.draw_string(regular, Vector2(1,y+5), str(roundi(ceiling*(4-row)/4.0)),HORIZONTAL_ALIGNMENT_RIGHT,56,14,SOFT)
	if samples.size() <= 1:
		chart.draw_string(regular,Vector2(81,115),"正在记录，星球每经过 5 秒就采样一次。",HORIZONTAL_ALIGNMENT_CENTER,890,18,SOFT)
		return
	for k in 3:
		var points := PackedVector2Array()
		for i in samples.size():
			points.append(Vector2(70 + 907.0*i/(samples.size()-1),181.0 - 156.0*samples[i][k]/ceiling))
		chart.draw_polyline(points,CURVES[k],2.5,true)
		chart.draw_circle(points[-1],4,CURVES[k],true,-1,true)
	for tick in 5:
		var seconds := roundi(5.0 * (samples.size()-1)*(4-tick)/4.0)
		var message := "现在" if seconds == 0 else "%d 秒前" % seconds
		chart.draw_string(regular,Vector2(20+tick*226,206),message,HORIZONTAL_ALIGNMENT_CENTER,100,14,SOFT)
	var cursor := chart.get_local_mouse_position()
	if Rect2(70,20,908,164).has_point(cursor):
		var idx := roundi((cursor.x-70.0)/907.0*(samples.size()-1))
		var x := 70.0+907.0*idx/(samples.size()-1)
		chart.draw_line(Vector2(x,23),Vector2(x,181),CREAM,1.0)
		for k in 3:
			chart.draw_circle(Vector2(x,181.0 - 156.0*samples[idx][k]/ceiling),5,CURVES[k],true,-1,true)
		var pos := Vector2(x+14 if x<765.0 else x-204,43)
		chart.draw_style_box(_style(INK,12,EDGE),Rect2(pos,Vector2(188,121)))
		var ago := 5*(samples.size()-idx-1)
		chart.draw_string(bold,pos+Vector2(16,25),"最近一次记录" if ago==0 else "%d 秒前"%ago,HORIZONTAL_ALIGNMENT_LEFT,-1,15,CREAM)
		for k in 3:
			var line := "%s    %d" % [["全球人口","聚落","野生动物"][k],samples[idx][k]]
			chart.draw_string(bold,pos+Vector2(16,53+25*k),line,HORIZONTAL_ALIGNMENT_LEFT,-1,16,CURVES[k])




func _scroll(parent: Control,x:int,y:int,w:int,h:int) -> VBoxContainer:
	var sc := ScrollContainer.new()
	parent.add_child(sc)
	sc.position = Vector2(x,y)
	sc.size = Vector2(w,h)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.focus_mode = Control.FOCUS_NONE
	var bar := sc.get_v_scroll_bar()
	bar.focus_mode = Control.FOCUS_NONE
	bar.add_theme_stylebox_override("scroll",_style(INK,5))
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		bar.add_theme_stylebox_override(state,_style(EDGE if state == "grabber" else MINT,5))
	bar.custom_minimum_size.x = 10
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	return list

func _row(list: VBoxContainer,h:int) -> Control:
	var row := Control.new()
	list.add_child(row)
	row.custom_minimum_size.y = h
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row

func _click(row: Control,key:String,x:int,y:int,w:int,h:int,caption := "") -> Button:
	var b := _button(key,caption,0,0,w,h)
	b.reparent(row,false)
	b.position = Vector2(x,y)
	b.add_theme_stylebox_override("normal",_style(INK if caption.is_empty() else Color("#205367"),9))
	b.add_theme_font_size_override("font_size",16)
	return b

func _arms(parent: Control,id:int,x:int,y:int,w:int) -> void:
	var badge := Emblem.new()
	parent.add_child(badge)
	badge.position = Vector2(x,y)
	badge.size = Vector2(w,w)
	badge.nation = id
	badge.tint = world.villages[id].color

func _notice(list: VBoxContainer, msg: String) -> void:
	var l := _text(list,msg,0,0,100,45,16,SOFT,false,true)
	l.custom_minimum_size.y = 58

func _ranked(fallen: bool, metric := "pop") -> Array:
	var order := PackedInt64Array()
	for i in world.villages.size():
		var pop: int = world.villages[i].pop
		if (pop == 0) == fallen:
			var number := pop
			match metric:
				"area","limit": number = _capacity(i)[metric]
				"lands": number = _land_count(i)
				"towns": number = world.villages[i].towns
			order.append((-number << 32) + i)
	order.sort()
	var ids := []
	for value in order:
		ids.append(value & 0xffffffff)
	return ids

func _capacity(id:int) -> Dictionary:
	if not capacities.has(id):
		var v = world.villages[id]
		capacities[id] = world.capacity(id) if world.has_method("capacity") and v.pop>0 else {"housing":0,"land":0,"food":0,"limit":0,"area":0,"reason":"暂无数据"}
	return capacities[id]

func _governance(id:int) -> Dictionary:
	if not state_info.has(id):
		var civil = world.get("civil")
		state_info[id] = civil.governance(world,id) if civil and civil.has_method("governance") and world.villages[id].pop>0 else {"title":"—","lands":0,"autonomy":0,"cohesion":0}
	return state_info[id]

func _land_index() -> PackedInt32Array:
	var navy = world.get("navy")
	if navy and navy.get("atlas"):
		return navy.atlas.land
	return PackedInt32Array()

func _land_count(id:int) -> int:
	if mapped_lands.has(id):
		return mapped_lands[id]
	var land := _land_index()
	var regions := {}
	for hub in world.villages[id].hubs:
		if hub>=0 and hub<land.size() and land[hub]>0:
			regions[land[hub]]=true
	mapped_lands[id] = regions.size() if not regions.is_empty() else _governance(id).lands
	return mapped_lands[id]

func _journal(frame: Control, entries: Array, w:int,h:int) -> void:
	var list := _scroll(frame,14,12,w-26,h-24)
	if entries.is_empty():
		_notice(list,"尚无记录")
	for i in entries.size():
		var message: String = entries[entries.size()-1-i]
		var label := _text(list,message,0,0,w-50,30,16,GOLD if i == 0 else CREAM)
		label.custom_minimum_size = Vector2(w-50,33)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _tab(index:int) -> void:
	overview_tab = index
	nation_page = 0
	show_page("nations",world,samples,saved)

func _search(kind: String, x: int, y: int, placeholder: String) -> void:
	var input := LineEdit.new()
	page.add_child(input)
	input.position = Vector2(x,y)
	input.size = Vector2(249,43)
	input.max_length = 32
	input.placeholder_text = placeholder
	input.text = fleet_query if kind=="fleet" else nation_query
	input.clear_button_enabled = true
	input.add_theme_font_override("font",regular)
	input.add_theme_font_size_override("font_size",16)
	input.add_theme_color_override("font_color",CREAM)
	input.add_theme_color_override("font_placeholder_color",SOFT)
	input.add_theme_color_override("caret_color",MINT)
	var box := _style(NIGHT,11,EDGE)
	box.content_margin_left = 13
	box.content_margin_right = 8
	input.add_theme_stylebox_override("normal",box)
	input.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,11,MINT))
	var send := func(value):
		if kind=="fleet":
			fleet_query = value.strip_edges()
			fleet_page = 0
		else:
			nation_query = value.strip_edges()
			nation_page = 0
		show_page(kind,world,samples,saved)
	input.text_submitted.connect(send)
	input.text_changed.connect(func(value):
		if value.is_empty() and (fleet_query if kind=="fleet" else nation_query) != "":
			send.call_deferred("")
	)
	var b := _button("", "", x+257,y,88,43)
	_sprite(b,"inspect",8,9,26)
	_text(b,"查找",39,0,42,43,16,CREAM,true)
	b.pressed.connect(func(): send.call(input.text))

func _pages(kind:String, total:int, count:int, hint:String) -> int:
	var max_page := maxi(0,ceili(float(total)/count)-1)
	var n := clampi(fleet_page if kind=="fleet" else nation_page,0,max_page)
	var offset := n*count
	var left := "%d–%d / %d"%[offset+1,mini(offset+count,total),total] if total > 0 else "共 0 条"
	_text(page,left,37,702,170,49,17,CREAM,true)
	_text(page,hint,195,702,435,49,15,SOFT)
	_button("go_%s_0"%kind,"首页",639,705,73,43,false,n==0)
	_button("go_%s_%d"%[kind,n-1],"上页",722,705,78,43,false,n==0)
	_text(page,"%d / %d"%[n+1,max_page+1],800,700,136,52,17,GOLD,true,true)
	_button("go_%s_%d"%[kind,n+1],"下页",936,705,78,43,false,n==max_page)
	_button("go_%s_%d"%[kind,max_page],"末页",1024,705,80,43,false,n==max_page)
	return offset

func _nations() -> void:
	_sheet(1140,788,"国家与聚落","nations")
	_button("sea_-1","航海志",692,23,120,42)
	_button("history","星球编年史",828,23,136,42)
	_text(page,"全球人口 %d    ·    自由居民 %d" % [world.people.size(),_free_count()],284,21,396,44,17,SOFT,true)
	var live := _ranked(false,ranking if overview_tab in [0,3] else "pop")
	var fallen := _ranked(true)
	var empires := []
	var towns := 0
	for id in live:
		towns += world.villages[id].hubs.size()
		if world.villages[id].hubs.size()>1 and _land_count(id)>1:
			empires.append(id)
	var counts := [live.size(),towns,fallen.size(),empires.size(),live.size()]
	var tabs := [0,3,1,4,2]
	for j in tabs.size():
		var i: int = tabs[j]
		var caption := "%s  %d" % [["国家","聚落","消亡","跨海","政务"][i],counts[i]]
		var btn := _button("list_%d"%i,"政务" if i==4 else caption,32+143*j,104,133,43)
		if i == overview_tab:
			btn.add_theme_stylebox_override("normal",_style(Color("#266458"),12,MINT))
			btn.add_theme_color_override("font_color",GOLD)
	_search("nations",763,104,"国名、称号、领袖或信仰")
	var frame := _box(page,32,167,1076,519,NIGHT)
	var list := _scroll(frame,12,57,1052,452)
	var ids := empires if overview_tab==3 else (live if overview_tab != 2 else fallen)
	var compare := overview_tab in [0,3]
	var names := ["国家","政体","领袖","人口","聚落","科技","外交"]
	if overview_tab == 2:
		names = ["国家","政体","领袖","建国","消亡","科技","战死"]
	if overview_tab == 1:
		names = ["所属国家","聚落","坐标","人口","床位","农田","竞争"]
	var xx := [72,208,352,490,585,673,764]
	if compare:
		names = ["国家","规模","人口","承载","聚落","陆块","国土格"]
		xx = [72,237,379,479,581,667,750]
	for j in names.size():
		if compare and j>=2:
			var metric: String = ["pop","limit","towns","lands","area"][j-2]
			var selected := ranking==metric
			var sort_btn := _button("rank_"+metric,names[j]+(" ↓" if selected else ""),xx[j]+29,172,94 if j==6 else 78,37)
			sort_btn.add_theme_font_size_override("font_size",16)
			sort_btn.add_theme_color_override("font_color",GOLD if selected else SOFT)
			sort_btn.add_theme_stylebox_override("normal",_style(INK if selected else Color("#133745"),10))
		else:
			_text(frame,names[j],xx[j]+12,6,142,43,17,SOFT,true)
	_box(frame,22,47,1032,1,EDGE,0)
	# Flat integer pairs keep off-page settlements free of Node and StyleBox allocations.
	var matches := PackedVector2Array()
	for id in ids:
		var v = world.villages[id]
		if not nation_query.is_empty() and not (nation_query in v.name or nation_query in v.leader or nation_query in v.faith or nation_query in v.government or nation_query in _governance(id).title):
			continue
		if overview_tab == 1:
			for i in v.hubs.size():
				matches.append(Vector2(id,i))
		else:
			matches.append(Vector2(id,0))
	if matches.is_empty():
		var msg: String = ["四位或更多自由居民聚集、资源充足后可建立国家。你也可以用移民笔刷安置居民。","还没有聚落。","尚未有国家消亡。","尚未有国家在多个陆块建立聚落。","尚无国家政务记录。"][overview_tab]
		_notice(list,msg if counts[overview_tab] == 0 else "找不到符合条件的国家。请换个关键词试试。")
	var hint: String = ["点击表头排序，点击国名查看人口与版图","点击聚落查看本地发展和邻城影响","点击国名查阅已消亡国家的档案","跨海国家在多个独立陆块设有聚落","点击国名查阅政治、科技与外交"][overview_tab]
	var offset := _pages("nations",matches.size(),8,hint)
	var local_counts:={}
	var urban=world.get("urban")
	for slot in range(offset,mini(offset+8,matches.size())):
		var id := int(matches[slot].x)
		var i := int(matches[slot].y)
		var v = world.villages[id]
		var row := _row(list,52)
		var local:bool=overview_tab==1 and urban!=null and urban.sites.has(v.hubs[i])
		_click(row,("town%d"%v.hubs[i]) if local else "nation%d"%id,0,0,866,52)
		_arms(row,id,12,3,45)
		var state := "和平"
		if not v.wars.is_empty():
			state = "交战 %d" % v.wars.size()
		elif not v.allies.is_empty():
			state = "结盟 %d" % v.allies.size()
		elif not v.partners.is_empty():
			state = "贸易 %d" % v.partners.size()
		var location := "village%d"%id
		var cells := [v.name,v.government,v.leader,v.pop,v.towns,v.techs.size(),state]
		if compare:
			var cap := _capacity(id)
			var gov := _governance(id)
			cells = [v.name,gov.title,v.pop,cap.limit,v.towns,gov.lands,cap.area]
		if overview_tab == 2:
			cells = [v.name,v.government,v.leader,v.founded,v.fallen if v.fallen else "—",v.techs.size(),v.deaths]
		if overview_tab == 1:
			var hub: int = v.hubs[i]
			location = "hub%d"%hub
			if local:
				if not local_counts.has(id):local_counts[id]=urban.census(world,id)
				var c:Dictionary=urban.sites[hub]
				var impact:="强" if c.pressure>=40 else ("中" if c.pressure>=18 else ("弱" if c.pressure else "低"))
				cells=[v.name,urban.title(hub),_coord(hub),local_counts[id][hub],urban.beds(c,v)+c.get("legacy",0),c.farms,impact]
			else:cells=[v.name,"首都" if hub==v.center else "聚落 %d"%(i+1),_coord(hub),"—","—","—","—"]
		for j in cells.size():
			var color := CREAM
			if j==6 and overview_tab == 4:
				color = MINT if v.wars.is_empty() else CURVES[0]
			if compare and j==1 and cells[5]>1: color=GOLD
			if compare and j==3: color=CURVES[0] if v.pop>cells[3] else MINT
			var col_width: int = (xx[j+1] if j+1<xx.size() else 866)-xx[j]-9
			_fit(row,str(cells[j]),xx[j],0,col_width,52,17,color,j==0)
		_click(row,"nation%d"%id,873,0,73,52,"档案")
		if overview_tab != 2:
			_click(row,location,952,0,77,52,"定位")

func _town(h:int):
	var u=world.get("urban")
	if not u or not u.sites.has(h):
		_nations()
		return
	var k:int=world.owners[h]
	var v:Dictionary=world.villages[k]
	var c:Dictionary=u.sites[h]
	var n:int=u.census(world,k)[h]
	var tier:int=c.tier
	var focus:int=c.rival
	var valid:bool=c.pressure>0 and u.sites.has(focus)
	_sheet(880,624,"%s  ·  %s"%[v.name,u.title(h)],"house")
	_text(page,("首都" if h==v.center else "聚落")+"   "+_coord(h),522,20,187,48,17,SOFT,true,true)
	var boxes:=[["本地人口",n],["床位",u.beds(c,v)+c.get("legacy",0)],["住宅栋数",c.houses+c.get("infill",0)],["农田",c.farms],["发展条件","%d / 100"%c.score]]
	for i in boxes.size():
		var box:=_box(page,32+165*i,107,156,98,NIGHT,14)
		_text(box,boxes[i][0],0,9,156,30,16,SOFT,true,true)
		_text(box,str(boxes[i][1]),0,36,156,51,26,GOLD if i==4 else CREAM,true,true)
	var block:=_box(page,32,222,816,131,NIGHT,14)
	var unique:String=("  ·  双重城墙" if tier==4 else "  ·  城墙") if c.wall else ""
	for id in c.get("special",{}).values():unique+=" · "+u.MONUMENTS[id]
	_fit(block,u.center(h,v)+unique,21,8,770,36,20,MINT,true)
	if c.get("legacy",0)>0:_fit(block,"旧居过渡床位 %d · 新房完工后逐步替换"%c.legacy,21,47,770,33,17,GOLD)
	var shore:="河流" if c.water else ("沿海" if c.shore or c.port else "内陆")
	if c.port:shore+=" · 港口"
	if not c.get("legacy",0):_text(block,"%s     畅通方向 %d / 4     林木 %d     矿岩 %d     沃土 %d 格"%[shore,c.roads,c.timber,c.ore,c.soil],21,47,778,33,17)
	_text(block,"近期贸易 %d / 24     商铺与工坊 %d     科技 %d 项     农田产量 ×%d     %s"%[roundi(c.trade),c.shops,v.techs.size(),u.YIELD[tier],"战争中" if not v.wars.is_empty() else "和平时期"],21,82,778,33,17,SOFT)
	var market:=_box(page,32,367,816,78,NIGHT,14)
	if valid:
		var name_other:String=world.villages[world.owners[focus]].name+" · "+u.title(focus)
		var distance:=roundi(u.distance(world,h,focus))
		_text(market,"周边竞争   %s     %s  ·  相距约 %d 格"%["强" if c.pressure>=40 else ("中" if c.pressure>=18 else "弱"),name_other,distance],21,4,630,37,18,GOLD,true)
		var impact:="同国居民可能迁往有空房的大城。" if world.owners[focus]==k else "跨国竞争只影响当地发展。"
		_text(market,"本地贸易和家庭增长放缓。"+impact,21,37,635,33,16,SOFT)
		_click(market,"town%d"%focus,655,16,139,45,"查看邻城")
	else:
		_text(market,"周边竞争   低",21,5,740,37,18,MINT,true)
		_text(market,"目前没有更大的邻城分走本地的商贸机会。",21,37,755,33,16,SOFT)
	var next:="超大城市  ·  已达到最高阶段"
	var detail:="多层街区容纳更多居民，人口仍受土地、住房与粮食限制。"
	if tier<4:
		next="发展为%s    %d%%"%[u.NAMES[tier+1],c.progress]
		detail="人口 %d / %d    发展条件 %d / %d    木材 %d / %d"%[n,u.MIN_POP[tier],c.score,u.MIN_SCORE[tier],maxi(0,v.wood-world._committed_wood(v)),u.COST[tier]]
		if v.hunger or v.stress or v.food<8:detail+="    等待粮食与承载恢复"
		elif c.houses<2+tier or c.farms<2:detail+="    需 %d 格宅地和 2 块田"%(2+tier)
		elif tier>=1 and "木工" not in v.techs:detail+="    等待木工"
		elif tier>=2 and "文字" not in v.techs:detail+="    等待文字"
		elif tier==3 and ("城防" not in v.techs or c.towers==0):detail+="    需要城防与哨塔"
	_text(page,next,36,454,801,36,19,CREAM,true)
	_box(page,36,494,808,7,EDGE,4)
	if c.progress>0 or tier==4:_box(page,36,494,808 if tier==4 else roundi(8.08*c.progress),7,MINT,4)
	_text(page,detail,36,504,812,37,16,SOFT)
	_button("nation%d"%k,"国家档案",34,554,150,47)
	_button("towns","聚落名录",197,554,150,47)
	_button("hub%d"%h,"定位聚落",665,550,180,53,true)

func _nation(id: int) -> void:
	if id<0 or id>=world.villages.size():
		_nations()
		return
	var v = world.villages[id]
	var alive: bool = v.pop>0
	if dossier!=id:
		policy_view = overview_tab==4 or not alive
		dossier = id
		holdings_page = 0
		overseas_only = false
		world_map = false
		chart_open = false
		chart_state.clear()
	if chart_open and alive and not v.hubs.is_empty():
		_atlas(id)
		return
	_sheet(1140,795,"国家档案","nations")
	_button("profile_switch","人口与版图" if policy_view else "政务与科技",268,23,162,42,false,not alive)
	var fleet_info := "航海志    %d 港   %d 船   ›" % [_ports_of(id), _ships_of(id)]
	_button("sea_%d"%id,fleet_info,446,23,212,42)
	_button("nations","国家与聚落",674,23,138,42)
	_button("village%d"%id,"前往首都" if alive else "已消亡",828,23,136,42,false,not alive)
	var hero := _box(page,32,105,1076,113,NIGHT.lerp(v.color,0.12),18,v.color.darkened(0.35))
	_arms(hero,id,17,10,91)
	_fit(hero,v.name,118,11,204,48,29,CREAM,true)
	var era := "建于第 %d 年"%v.founded
	if not alive:
		era = "第 %d 年 至 第 %d 年" % [v.founded,v.fallen]
	if alive: era = _governance(id).title+"  ·  "+era
	_fit(hero,era,119,62,207,31,16,SOFT)
	_box(hero,329,24,1,65,EDGE,0)
	if not policy_view:
		_realm(id,hero)
		return
	for i in 6:
		var x := 345+i*119
		_text(hero,["人口","聚落","住房","农田","粮食","木材"][i],x,14,114,34,16,SOFT,true,true)
		_text(hero,str([v.pop,v.towns,v.houses+v.get("infill",0),v.farms,v.food,v.wood][i]),x,47,114,48,25,CREAM,true,true)
	_text(page,"政体与信仰",33,228,330,42,20,MINT,true)
	var court := _box(page,32,279,347,222,NIGHT)
	for i in 5:
		var line := 12+i*34
		_text(court,["政体","领袖","文化","信仰","稳定度"][i],18,line,75,30,16,SOFT)
		var data := [v.government,"%s  ·  %s" % [v.leader,v.leader_trait],v.culture,"%s   %d 人" % [v.faith,v.converts],"%d%%" % v.stability]
		_text(court,data[i],102,line,229,30,17,CREAM,true)
	_bar(court,19,190,308,v.stability,MINT if v.stability>=50 else CURVES[0])
	_text(page,"技术与研究",397,228,330,42,20,MINT,true)
	var science := _box(page,396,279,347,222,NIGHT)
	var research: String = v.research
	if research.is_empty():
		research = "全部掌握" if v.techs.size()>=TECHS.size() else "暂无研究"
	elif not alive:
		research = "研究中止"
	else:
		research = "正在研究  ·  "+research
	_text(science,research,19,9,232,33,16,GOLD,true)
	_text(science,"%d%%"%v.progress,242,9,81,33,16,GOLD,true).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar(science,19,49,308,v.progress,GOLD)
	for i in TECHS.size():
		var tech: String = TECHS[i]
		var found: bool = tech in v.techs
		var studying: bool = tech == v.research and alive
		var chip := _box(science,18+(i%4)*79,73+floori(i/4.0)*46,72,38,Color("#205f5b") if found else INK,10,GOLD if studying else Color.TRANSPARENT)
		_text(chip,tech,0,0,72,38,16,CREAM if found else GOLD if studying else SOFT,found,true)
	_text(page,"外交关系",761,228,300,42,20,MINT,true)
	_text(page,"战死 %d 人"%v.deaths,943,228,162,42,16,SOFT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var diplo := _box(page,760,279,348,222,NIGHT)
	var allies := _scroll(diplo,12,12,324,198)
	for i in 3:
		var peers: Array = [v.allies,v.partners,v.wars][i]
		var title: String = ["盟国","贸易","交战"][i]
		var color: Color = [MINT,GOLD,CURVES[0]][i]
		if peers.is_empty():
			var row := _row(allies,53)
			_text(row,title,10,0,64,53,16,color,true)
			_text(row,"无",88,0,94,53,16,SOFT)
		for peer in peers:
			if peer<0 or peer>=world.villages.size():
				continue
			var row := _row(allies,53)
			_click(row,"nation%d"%peer,0,0,304,53)
			_text(row,title,10,0,64,53,16,color,true)
			_arms(row,peer,83,9,35)
			_fit(row,world.villages[peer].name,132,0,141,53,17,CREAM,true)
			_text(row,"›",280,0,19,53,24,SOFT)
	_text(page,"国家纪事",33,514,330,42,20,MINT,true)
	var frame := _box(page,32,565,629,197,NIGHT)
	_journal(frame,v.history,629,197)
	_text(page,"聚落名录",680,514,220,42,20,MINT,true)
	_text(page,"仓库 %d    哨塔 %d"%[v.barns,v.towers],886,514,216,42,16,SOFT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hubs := _box(page,678,565,430,197,NIGHT)
	var list := _scroll(hubs,12,12,405,173)
	if v.hubs.is_empty() or not alive:
		_notice(list,"目前没有活跃聚落。")
	else:
		for i in mini(8,v.hubs.size()):
			var hub: int = v.hubs[i]
			var row := _row(list,52)
			var urban=world.get("urban")
			var local:bool=urban!=null and urban.sites.has(hub)
			_click(row,("town%d" if local else "hub%d")%hub,0,0,293 if local else 385,52)
			if local:_click(row,"hub%d"%hub,294,0,91,52)
			_sprite(row,"house",12,9,33)
			_text(row,urban.title(hub) if local else ("首都" if hub==v.center else "聚落 %d"%(i+1)),61,0,100,52,16,CREAM,true)
			_text(row,"%d, %d"%[hub%world.SIZE,floori(float(hub)/world.SIZE)],166,0,123,52,16,SOFT)
			_sprite(row,"pin",300,14,24)
			_text(row,"定位",330,0,50,52,16,GOLD,true)
		if v.hubs.size()>8:
			var row := _row(list,52)
			_click(row,"profile_switch",0,0,385,52,"查看全部 %d 座聚落  ›"%v.hubs.size())

func _bar(parent:Control,x:int,y:int,w:int,progress:int,color:Color) -> void:
	_box(parent,x,y,w,8,INK,4)
	var width := roundi(w*clampf(progress*0.01,0.0,1.0))
	if width>0:
		_box(parent,x,y,width,8,color,4)

func _free_count() -> int:
	var total: int = world.people.size()
	for v in world.villages:
		total -= v.pop
	return maxi(0,total)


func _coord(cell:int) -> String:
	return "%d, %d" % [cell%world.SIZE, floori(float(cell)/world.SIZE)] if cell >= 0 else "未知海域"

func _ships_of(id:int) -> int:
	var count := 0
	if world.get("navy") != null:
		for ship in world.navy.ships:
			if ship.clan == id: count += 1
	return count

func _ports_of(id:int) -> int:
	var count := 0
	if world.get("navy") != null:
		for port in world.navy.ports.values():
			if port.clan == id: count += 1
	return count

func _flag_name(id:int) -> String:
	if id < 0 or id >= world.villages.size(): return "未知"
	return world.villages[id].name

func _fleet() -> void:
	_sheet(1140,788,"航海志","fleet")
	_button("nations","国家与聚落",678,23,136,42)
	_button("history","星球编年史",828,23,136,42)
	var navy = world.navy
	var scoped: bool = fleet_scope >= 0 and fleet_scope < world.villages.size()
	var fleet_ids := []
	var port_ids := []
	var ships_per_port := {}
	var view_ships := fleet_tab == 0
	for ship in navy.ships:
		if scoped and ship.clan != fleet_scope:
			continue
		var home: int = ship.home
		ships_per_port[home] = ships_per_port.get(home,0)+1
		var task: String = "迁居" if ship.get("domestic",false) else SHIP_NAMES[maxi(0,SHIP_TYPES.find(ship.kind))]
		if fleet_query.is_empty() or fleet_query in _flag_name(ship.clan) or fleet_query in str(ship.id) or fleet_query in _flag_name(ship.other) or fleet_query in task:
			fleet_ids.append(ship)
	for cell in navy.ports:
		var port = navy.ports[cell]
		if scoped and port.clan != fleet_scope:
			continue
		if fleet_query.is_empty() or fleet_query in _coord(cell) or fleet_query in _flag_name(port.clan):
			port_ids.append(cell)
	if scoped:
		_arms(page,fleet_scope,244,21,44)
		_fit(page,_flag_name(fleet_scope)+"船队",298,22,178,44,18,CREAM,true)
		_button("sea_-1","查看全球",486,23,140,42)
	else:
		_text(page,"第 %d 年    ·    全球航运记录" % [floori(world.elapsed/60)+1],238,22,393,44,17,SOFT,true)
	var art := _box(page,32,100,1076,116,NIGHT,15)
	if not harbor_art:
		harbor_art = preload("res://ui/harbor.gd").paint()
	var illustration := TextureRect.new()
	art.add_child(illustration)
	illustration.texture = harbor_art
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	illustration.size = Vector2(352,116)
	_text(art,"全球累计",339,8,440,28,15,SOFT,true)
	if navy.get("resettled") != null:
		_text(art,"国内跨海迁居  %d 人"%navy.resettled,735,8,312,28,15,MINT,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for i in SHIP_TYPES.size():
		var x := 335+i*182
		_sprite(art,SHIP_ICONS[i],x,51,40)
		var total: int = navy.stats.get(SHIP_TYPES[i],0)
		_text(art,str(total),x+52,34,128,41,24,CREAM,true)
		_text(art,["探索靠岸","海上交易","海外定居","登陆作战"][i],x+52,74,124,29,16,SOFT)
	for i in 2:
		var btn := _button("fleet_tab_%d"%i,"     %s   %d"%[["船只","港口"][i],[fleet_ids.size(),port_ids.size()][i]],32+i*177,231,164,43)
		_sprite(btn,["fleet","anchor"][i],16,7,29)
		if fleet_tab == i:
			btn.add_theme_stylebox_override("normal",_style(Color("#266458"),12,MINT))
			btn.add_theme_color_override("font_color",GOLD)
	_search("fleet",763,231,"国名、船型、船号或港口坐标")
	var count := fleet_ids.size() if view_ships else port_ids.size()
	var offset := _pages("fleet",count,6,"跟随船只后，点空地即可退出跟随。" if view_ships else "定位港口可查看海岸地形和附近聚落。")
	var frame := _box(page,32,287,1076,402,NIGHT)
	var list := _scroll(frame,12,53,1052,340)
	var columns := [35,222,339,491,691,812]
	var names := ["出航国","船号","航行任务","目的地","乘员","货物"] if view_ships else ["所属国家","建港年份","港口坐标","船坞状态","航程","所属聚落"]
	for i in columns.size():
		_text(frame,names[i],columns[i],3,148,42,16,SOFT,true)
	_box(frame,22,43,1032,1,EDGE,0)
	if count == 0:
		var msg := "暂无航行中的船只" if view_ships else "暂无港口"
		if not fleet_query.is_empty(): msg = "未找到匹配记录"
		_sprite(frame,"compass" if view_ships else "anchor",505,103,66)
		_text(frame,msg,0,178,1076,43,21,CREAM,true,true)
		var hint := "沿海国家拥有至少 5 位居民和 5 份木材、掌握造船技术后，可在合适的海岸建港。"
		if view_ships and not port_ids.is_empty():
			hint = "港口需要木材造船。准备好粮食、船员和航线后，船队便可出发。"
		if not fleet_query.is_empty():
			hint = "请尝试其他关键词，或清空查找框。"
		_text(frame,hint,0,226,1076,37,17,SOFT,false,true)
	for idx in range(offset,mini(offset+6,count)):
		var row := _row(list,52)
		var clan: int
		var jump: String
		var values: Array
		var badge := "anchor"
		if view_ships:
			var ship: Dictionary = fleet_ids[idx]
			clan = ship.clan
			jump = "ship%d"%ship.id
			var kind := maxi(0,SHIP_TYPES.find(ship.kind))
			badge = SHIP_ICONS[kind]
			var destination := _flag_name(ship.other) if ship.other>=0 else _coord(ship.target)
			var domestic: bool = ship.get("domestic",false)
			if domestic:
				destination = _coord(ship.target)
			if ship.returning:
				destination = "返航  "+_coord(ship.home)
			elif ship.get("boarding",false):
				destination = "登船中  ·  "+destination
			elif ship.get("overseas",false):
				destination = "跨海  ·  "+destination
			var goods := "%s %d"%[ship.goods,ship.amount] if ship.amount>0 and ship.goods!="" else "—"
			values = [str(ship.id),"迁居" if domestic else SHIP_NAMES[kind],destination,str(ship.passengers.size()),goods]
		else:
			var cell: int = port_ids[idx]
			var port = navy.ports[cell]
			clan = port.clan
			jump = "port%d"%cell
			var state := "等待木材"
			if int(ships_per_port.get(cell,0))>0:
				state = "已派船"
			elif port.get("ready",0) > 0:
				state = "造船中"
			elif port.get("hulls",0) > 0:
				state = "停泊中"
			var reach := "%d 格"%port.get("reach",0) if port.get("reach",0)>0 else "测绘中"
			values = ["第 %d 年"%port.built,_coord(cell),state,reach,_coord(port.hub)]
		_click(row,"nation%d"%clan,0,0,178,52)
		_arms(row,clan,13,4,44)
		_fit(row,_flag_name(clan),68,0,105,52,17,CREAM,true)
		_click(row,jump,185,0,739,52)
		_sprite(row,badge,columns[2]-12,11,30)
		for j in 5:
			var x: int = columns[j+1]-12+(37 if j==1 else 0)
			_fit(row,values[j],x,0,178 if j==2 else 110,52,16,GOLD if j==1 else CREAM,j==1)
		_click(row,jump,933,0,106,52,"跟随  ›" if view_ships else "定位  ›")


func _chart(id:int,x:int,y:int,w:int,h:int,large:bool) -> void:
	territory_chart=TerritoryMap.new()
	page.add_child(territory_chart)
	territory_chart.position=Vector2(x,y)
	territory_chart.size=Vector2(w,h)
	territory_chart.setup(world,id,bold,world_map,chart_fields,large)
	territory_chart.locate.connect(func(cell): action.emit("hub%d"%cell))
	if not chart_state.is_empty():
		territory_chart._view(chart_state.center,chart_state.span)
		if large and chart_state.selection>=0:
			territory_chart.select(chart_state.selection)

func _chart_legend(parent:Control, x:int, y:int, row:bool) -> void:
	for i in 5:
		var left := x+((100*i) if row else 0)
		var top := y+(0 if row else 36*i)
		if i==0:
			_sprite(parent,"nations",left-2,top+3,26)
		else:
			var color:Color = [GOLD,CREAM,TerritoryMap.HOME,TerritoryMap.OTHER,TerritoryMap.FREE][i]
			_box(parent,left+2,top+9,14 if i==1 else 19,14,color,7 if i==1 else 4)
		_text(parent,["首都","聚落","本国","他国","无主地"][i],left+33,top,80,31,16,CREAM)

func _atlas(id:int) -> void:
	_sheet(1190,812,"领土地图","borders")
	_arms(page,id,244,20,50)
	_fit(page,_flag_name(id),306,21,225,46,22,CREAM,true)
	var regional := _button("","国家全境",567,23,136,42)
	var globe := _button("","全球地图",718,23,136,42)
	_button("profile_detail","返回档案",869,23,144,42)
	_box(page,29,99,1132,572,NIGHT,12)
	_chart(id,35,105,1120,560,true)
	_chart_legend(page,36,682,true)
	_text(page,"滚轮缩放，拖动平移，点击标记选择聚落",553,678,330,39,16,SOFT)
	var minus := _button("","−",942,680,54,36)
	var zoom_info := _text(page,"",997,678,101,38,17,MINT,true,true)
	var plus := _button("","＋",1099,680,58,36)
	var measure := func(factor:float):
		zoom_info.text="%.1f×"%factor
		minus.disabled = factor<=1.001
		plus.disabled = territory_chart.span.x<=16.
	territory_chart.zoom_changed.connect(measure)
	measure.call(world.SIZE/territory_chart.span.x)
	regional.pressed.connect(func(): territory_chart.reset_view(false))
	globe.pressed.connect(func(): territory_chart.reset_view(true))
	minus.pressed.connect(func(): territory_chart.zoom(1./1.5))
	plus.pressed.connect(func(): territory_chart.zoom(1.5))
	var footer := _box(page,31,728,1128,63,NIGHT,13)
	_sprite(footer,"pin",18,14,34)
	var name_label := _text(footer,"",65,8,141,46,20,GOLD,true)
	var address := _text(footer,"",213,8,369,46,17,SOFT)
	var position_label := _text(footer,"",586,8,110,46,16,CREAM,true,true)
	var prev := _button("","上一个",737,739,106,42)
	var next := _button("","下一个",856,739,106,42)
	var locate := _button("","定位到星球",977,739,166,42,true)
	var hubs:PackedInt32Array = territory_chart.locations
	var update := func(index:int):
		if index<0 or index>=hubs.size():return
		var at := hubs[index]
		var civil = world.get("civil")
		var autonomous: bool = civil!=null and civil.has_method("autonomous") and civil.autonomous(world,id,at)
		name_label.text="首都" if at==territory_chart.capital else "聚落 %d"%(index+1)
		var land := _land_index()
		var overseas:bool=at<land.size() and territory_chart.capital>=0 and land[territory_chart.capital]!=land[at]
		address.text="%s    ·    %s    ·    坐标  %s"%["海外" if overseas else "本土","自治" if autonomous else "直辖",_coord(at)]
		position_label.text="%d / %d"%[index+1,hubs.size()]
	territory_chart.selection.connect(update)
	territory_chart.select(maxi(0,territory_chart.selected))
	prev.disabled=hubs.size()<2
	next.disabled=prev.disabled
	prev.pressed.connect(func(): territory_chart.select(posmod(territory_chart.selected-1,hubs.size()),true))
	next.pressed.connect(func(): territory_chart.select(posmod(territory_chart.selected+1,hubs.size()),true))
	locate.pressed.connect(func(): action.emit("hub%d"%hubs[territory_chart.selected]))

func _realm(id:int, hero:Control) -> void:
	var v = world.villages[id]
	var cap := _capacity(id)
	var gov := _governance(id)
	var nation_data := [v.pop,cap.limit,cap.area,v.towns,gov.lands,gov.autonomy]
	for i in nation_data.size():
		var x := 343+i*120
		var tone := CREAM
		if i==1:
			tone = MINT if cap.limit>=v.pop else CURVES[0]
		if i==4 and gov.lands>1: tone=GOLD
		_text(hero,["人口","承载人数","领土格数","聚落","陆块","自治聚落"][i],x,14,114,34,16,SOFT,true,true)
		_text(hero,str(nation_data[i]),x,47,114,48,25,tone,true,true)
	_text(page,"领土分布",34,224,136,49,20,MINT,true)
	var chartable:bool=not v.hubs.is_empty() and world.get("elevation")!=null
	_button("profile_zoom","国家全境" if world_map else "全球地图",153,231,135,37,false,not chartable)
	_button("realm%d"%id,"聚焦版图",301,231,138,37)
	var detail := _button("profile_detail","    放大地图",452,231,184,37,false,not chartable)
	_sprite(detail,"inspect",22,5,27)
	detail.add_theme_color_override("font_color",GOLD)
	var chart_frame := _box(page,32,277,605,217,NIGHT,13)
	if chartable:
		_chart(id,38,283,410,205,false)
		_chart_legend(chart_frame,444,5,false)
		_text(chart_frame,"点标记定位",444,182,127,27,14,SOFT)
	else:
		_text(page,"暂无定居点",34,324,601,115,18,SOFT,true,true)

	_text(page,"人口承载",657,224,183,49,20,MINT,true)
	_fit(page,"当前瓶颈  ·  "+str(cap.reason),832,225,273,48,17,GOLD,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var carrying := _box(page,655,277,453,217,NIGHT)
	var margins := [cap.housing,cap.land,cap.food]
	var ceiling := maxi(1,maxi(v.pop,margins.max()))
	for i in 3:
		var y := 6+42*i
		var n: int = margins[i]
		var color := CURVES[0] if n<v.pop else GOLD if n==cap.limit else MINT
		_sprite(carrying,["house","borders","food"][i],17,y+7,30)
		_text(carrying,["住房","土地","粮食"][i],54,y+1,54,40,16,CREAM,true)
		_bar(carrying,107,y+18,230,roundi(100.*n/ceiling),color)
		var x := 107+roundi(230.*v.pop/ceiling)
		_box(carrying,x-1,y+12,3,20,CREAM,1)
		_text(carrying,"%d 人"%n,344,y+1,92,40,16,color,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_box(carrying,18,137,417,1,EDGE,0)
	_text(carrying,"白线为当前人口",19,143,198,31,15,SOFT)
	var remaining: int = cap.limit-v.pop
	var report := ("超出承载 %d 人"%-remaining) if remaining<0 else "国内余量 %d 人"%remaining
	_text(carrying,report,204,143,231,31,17,CURVES[0] if remaining<0 else MINT,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var pressure := int(cap.get("stress",0))
	var losses := int(cap.get("losses",0))
	var warning := "持续超载会导致人口回落"
	if remaining<0:
		warning = "已超载 %d 秒，满 30 秒人口开始回落"%pressure if pressure<30 else "持续超载 %d 秒，人口逐步回落"%pressure
		if cap.reason=="饥荒":warning="饥荒可能提前导致减员，已超载 %d 秒"%pressure
	elif cap.has("build_limit"): warning="建筑上限 %d 座     聚落上限 %d 处"%[cap.build_limit,cap.town_limit]
	if losses>0: warning+="    累计损失 %d 人"%losses
	_fit(carrying,warning,19,175,418,32,15,GOLD if remaining<0 else SOFT)

	_text(page,"聚落名录",34,497,130,55,20,MINT,true)
	var land := _land_index()
	var home_land := land[v.center] if v.center>=0 and v.center<land.size() else 0
	var territories := {home_land:0}
	var hubs := []
	for i in v.hubs.size():
		var at: int = v.hubs[i]
		var region := land[at] if at>=0 and at<land.size() else 0
		if region==0: region=home_land
		if not territories.has(region):
			territories[region]=territories.size()
		if overseas_only and region==home_land: continue
		hubs.append(Vector3i(territories[region],i,at))
	hubs.sort()
	var last := maxi(0,ceili(hubs.size()/4.)-1)
	holdings_page=clampi(holdings_page,0,last)
	_button("profile_filter","全部聚落" if overseas_only else "仅看海外",209,506,131,38,false,gov.lands<2)
	_button("profile_prev","上页",359,506,78,38,false,holdings_page==0)
	_text(page,"%d / %d"%[holdings_page+1,last+1],438,502,117,45,16,GOLD,true,true)
	_button("profile_next","下页",558,506,78,38,false,holdings_page==last)
	var book := _box(page,32,553,605,210,NIGHT)
	if hubs.is_empty():
		_text(book,"暂无聚落",0,54,604,110,17,SOFT,false,true)
	for j in mini(4,hubs.size()-holdings_page*4):
		var record: Vector3i = hubs[holdings_page*4+j]
		var urban=world.get("urban")
		var local:bool=urban!=null and urban.sites.has(record.z)
		var row := _click(book,("town%d" if local else "hub%d")%record.z,10,9+49*j,482 if local else 585,45)
		if local:_click(book,"hub%d"%record.z,495,9+49*j,100,45,"定位")
		var seat: bool = record.z==v.center
		var civil = world.get("civil")
		var autonomous: bool = civil!=null and civil.has_method("autonomous") and civil.autonomous(world,id,record.z)
		_sprite(row,"nations" if seat else "house",11,8,28)
		_text(row,urban.title(record.z) if local else ("首都" if seat else "聚落 %d"%(record.y+1)),52,0,101,45,16,CREAM,true)
		_text(row,"本土" if record.x==0 else "海外 %d"%record.x,158,0,107,45,16,GOLD if record.x>0 else SOFT,true)
		_text(row,"自治" if autonomous else "直辖",274,0,71,45,16,MINT if autonomous else CREAM)
		_text(row,_coord(record.z),349,0,136,45,16,SOFT)
		if not local:
			_sprite(row,"pin",499,10,24)
			_text(row,"定位",532,0,51,45,16,GOLD,true)
		row.mouse_entered.connect(_mark_hub.bind(record.y))
		row.mouse_exited.connect(_mark_hub.bind(-1))
	_text(page,"治理与储备",657,497,162,55,20,MINT,true)
	_fit(page,v.government+"  ·  "+v.leader,831,497,275,55,17,CREAM,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var government := _box(page,655,553,453,210,NIGHT)
	for i in 2:
		var value: int = [gov.cohesion,v.stability][i]
		var color := MINT if value>=65 else GOLD if value>=40 else CURVES[0]
		var y := 12+39*i
		_text(government,["凝聚力","稳定度"][i],21,y,82,36,16,CREAM,true)
		_bar(government,108,y+14,240,value,color)
		_text(government,"%d%%"%value,354,y,80,36,17,color,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_box(government,18,96,417,1,EDGE,0)
	for i in 6:
		var x := 21+141*(i%3)
		var y := 106+43*floori(i/3.)
		_text(government,["住房","农田","仓库","粮食","木材","哨塔"][i],x,y,45,40,15,SOFT)
		_fit(government,str([v.houses+v.get("infill",0),v.farms,v.barns,v.food,v.wood,v.towers][i]),x+49,y,80,40,17,CREAM,true)

func _mark_hub(index:int) -> void:
	if is_instance_valid(territory_chart):
		territory_chart.highlighted=index
		territory_chart.queue_redraw()
