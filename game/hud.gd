extends CanvasLayer

signal action(key: String)

const Signs = preload("res://ui/signs.gd")
const INK := Color("#103746")
const NIGHT := Color("#092937")
const PANEL := Color("#0c3343f2")
const SOFT := Color("#acd4cf")
const CREAM := Color("#fff6df")
const GOLD := Color("#ffcb6a")
const MINT := Color("#71dbcb")
const EDGE := Color("#7dcac880")
const OFF := Color("#77949e")
const Emblem = preload("res://ui/insignia.gd")
const QUICK_SLOTS := 4
const TOOLS := ["inspect", "raise", "lower", "trees", "rain", "bolt", "people"]
const NAMES := ["观察", "隆起", "下沉", "造林", "降雨", "雷击", "移民"]
const ICON := ["inspect", "raise", "lower", "forest", "rain", "lightning", "person"]
const SEASON := ["春", "夏", "秋", "冬"]
const EMBLEMS := ["spring", "sun", "autumn", "winter"]
const BUTTONS := ["history", "save", "home", "mute", "help", "menu"]
const SPEEDS := ["pause", "1x", "2x", "5x"]
const TIPS := {
	"nomad":"跟随一位自由居民，观察定居过程",
	"inspect": "拖动旋转星球，点击跟随居民",
	"raise": "抬高地形，在海中造陆",
	"lower": "降低地形，开辟海峡",
	"trees": "在空地种树，为村落提供木材",
	"rain": "滋润土地，促进作物生长",
	"bolt": "落雷会摧毁建筑与树木，伤及居民",
	"people": "安置一位自由居民，聚集后可以建国",
	"nations": "N    查看所有国家与聚落",
	"borders": "B    切换政治地图与国界",
	"routes": "V    切换战争与商路",
	"fleet": "F    查看港口与船只，跟随航行",
	"smaller": "[    缩小笔刷", "larger": "]    放大笔刷", "radius": "[   ]    调整笔刷半径",
	"pause": "空格    暂停或继续", "1x": "正常速度", "2x": "两倍速度", "5x": "五倍速度",
	"history": "星球编年史", "save": "F5    快速存档", "home": "Home    全球视角",
	"mute": "M    切换声音", "help": "F1    操作指南", "menu": "Esc    游戏菜单",
}
const MARGIN := 22.0
const DOCK_WIDTH := 716.0
var canvas: Control
var normal: SystemFont
var bold: SystemFont
var sprites: Dictionary
var boxes := {}
var hot := ""
var targets := {}
var sim
var tool := "inspect"
var radius := 1
var speed := 1.0
var muted := false
var cell := -1
var cue := ""
var cue_timer: Timer
var dock := Vector2.ZERO
var actions_anchor := Vector2.ZERO
var borders := true
var routes := true
var leaders := []
var state_count := 0
var free_people := 0

func _ready() -> void:
	layer = 2
	normal = SystemFont.new()
	normal.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans SC", "PingFang SC", "WenQuanYi Zen Hei"])
	bold = SystemFont.new()
	bold.font_names = normal.font_names
	bold.font_weight = 700
	sprites = Signs.render()
	canvas = Control.new()
	canvas.name = "Almanac"
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_all)
	canvas.resized.connect(_layout)
	_layout()
	cue_timer = Timer.new()
	cue_timer.one_shot = true
	add_child(cue_timer)
	cue_timer.timeout.connect(func():
		cue = ""
		canvas.queue_redraw()
	)

func refresh(world, selected: String, brush: int, rate: float, hovered: int, silent: bool) -> void:
	sim = world
	tool = selected
	radius = brush
	speed = rate
	cell = hovered
	muted = silent
	leaders.clear()
	state_count = 0
	free_people = sim.people.size()
	# Only four nations are displayed. Keep a bounded ranking in one pass.
	var countries:Array=sim.villages
	var cutoff:=0
	for i in countries.size():
		var pop: int = countries[i].pop
		if pop <= 0:
			continue
		state_count += 1
		free_people -= pop
		if pop<=cutoff:continue
		var index := leaders.size()
		while index > 0 and countries[leaders[index-1]].pop < pop:
			index -= 1
		leaders.insert(index,i)
		if leaders.size() > QUICK_SLOTS:
			leaders.pop_back()
		if leaders.size()==QUICK_SLOTS:cutoff=countries[leaders[-1]].pop
	targets["nomad"].visible=free_people>0
	for i in QUICK_SLOTS:
		targets["rank%d"%i].visible = i < leaders.size()
		targets["loc%d"%i].visible = i < leaders.size()
	canvas.queue_redraw()

func toast(message: String) -> void:
	cue = message
	cue_timer.start(2.2)
	canvas.queue_redraw()

func _layout() -> void:
	if not is_instance_valid(canvas):
		return
	hot = ""
	dock = Vector2(roundf((canvas.size.x - DOCK_WIDTH) * 0.5), canvas.size.y - 122)
	actions_anchor = Vector2(canvas.size.x - MARGIN - 306, MARGIN)
	for i in 4:
		_region(SPEEDS[i], Vector2(MARGIN + 248 + i * 47, MARGIN + 9), Vector2(45,46))
	_region("nomad",Vector2(MARGIN,155),Vector2(266,39))
	_region("nations",Vector2(MARGIN,99),Vector2(145,46))
	_region("borders",Vector2(MARGIN+150,99),Vector2(95,46))
	_region("routes",Vector2(MARGIN+250,99),Vector2(95,46))
	_region("fleet",Vector2(MARGIN+350,99),Vector2(95,46))
	for i in QUICK_SLOTS:
		_region("rank%d" % i, Vector2(MARGIN, 201 + 55 * i), Vector2(219,50))
		_region("loc%d" % i, Vector2(MARGIN+219,201+55*i),Vector2(47,50))
	for i in BUTTONS.size():
		_region(BUTTONS[i], actions_anchor + Vector2(6 + 49*i, 4), Vector2(49,48))
	for i in TOOLS.size():
		_region(TOOLS[i], dock + Vector2(9 + i * 78, 7), Vector2(76,86))
	_region("smaller", dock + Vector2(570,37), Vector2(42,51))
	_region("larger", dock + Vector2(663,37), Vector2(42,51))
	_region("radius", dock + Vector2(613,37), Vector2(49,51))
	canvas.queue_redraw()

# Only painted buttons receive mouse input. The remainder passes through to the planet.
func _region(key: String, pos: Vector2, dimensions: Vector2) -> void:
	var area: Control = targets.get(key)
	if not area:
		area = Control.new()
		area.name = key
		area.focus_mode = Control.FOCUS_NONE
		area.mouse_filter = Control.MOUSE_FILTER_STOP
		area.mouse_force_pass_scroll_events = false
		if key != "radius":
			area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		canvas.add_child(area)
		targets[key] = area
		area.mouse_entered.connect(func():
			hot = key
			canvas.queue_redraw()
		)
		area.mouse_exited.connect(func():
			if hot == key:
				hot = ""
				canvas.queue_redraw()
		)
		area.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				if key == "radius" or (key == "smaller" and radius <= 0) or (key == "larger" and radius >= 3):
					return
				if key.begins_with("rank") or key.begins_with("loc"):
					var row := key.right(1).to_int()
					if row < leaders.size():
						action.emit(("nation" if key.begins_with("rank") else "village") + str(leaders[row]))
				else:
					action.emit(key)
		)
	area.position = pos
	area.size = dimensions

func _box(pos: Vector2, dimensions: Vector2, fill: Color, rounding: int, edge := Color.TRANSPARENT) -> void:
	var id := "%s:%d:%s" % [fill.to_html(), rounding, edge.to_html()]
	if not boxes.has(id):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(rounding)
		if edge.a > 0.0:
			style.set_border_width_all(1)
			style.border_color = edge
		boxes[id] = style
	canvas.draw_style_box(boxes[id], Rect2(pos.round(), dimensions.round()))

func _surface(pos: Vector2, dimensions: Vector2, rounding: int = 16) -> void:
	_box(pos + Vector2(0,4), dimensions, Color("#0416214d"), rounding)
	_box(pos, dimensions, PANEL, rounding, EDGE)

func _pic(key: String, center: Vector2, w: float) -> void:
	canvas.draw_texture_rect(sprites[key], Rect2((center - Vector2.ONE * w/2).round(), Vector2.ONE*w), false)

func _measure(value: String, size: int, heavy := false) -> float:
	var font := bold if heavy else normal
	return ceilf(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)

func _type(value: String, anchor: Vector2, size: int, color: Color, heavy := false, centered := false) -> void:
	var font := bold if heavy else normal
	var x := _measure(value, size, heavy) / 2 if centered else 0.0
	var v := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	canvas.draw_string(font, (anchor + Vector2(-x,v)).round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _line(from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	canvas.draw_line(from, to, color, width, true)

func _draw_all() -> void:
	if not sim:
		return
	_calendar()
	_shortcuts()
	_politics()
	for k in mini(QUICK_SLOTS, leaders.size()):
		_settlement(k)
	_history()
	_dock()
	if cell >= 0 and tool == "inspect" and hot == "":
		_detail()
	if cue != "":
		_pill(cue, Vector2(canvas.size.x/2, MARGIN+29), 17, GOLD)
	elif speed <= 0:
		_pill("已暂停  ·  空格继续", Vector2(canvas.size.x/2, MARGIN+29), 16, GOLD)
	_tooltip()

func _calendar() -> void:
	var p := Vector2(MARGIN, MARGIN)
	_surface(p, Vector2(445,64), 20)
	var year := 1 + floori(sim.elapsed/60.0)
	var season := floori(sim.elapsed/15.0) % 4
	var sun := p + Vector2(35,32)
	canvas.draw_circle(sun, 23, NIGHT, true,-1,true)
	canvas.draw_arc(sun,22,-PI/2,TAU-PI/2,48,Color("#365966"),3,true)
	canvas.draw_arc(sun,22,-PI/2,TAU*fmod(sim.elapsed,60.0)/60.0-PI/2,48,GOLD,3,true)
	_pic(EMBLEMS[season],sun,31)
	_type("第 %d 年" % year, p + Vector2(73,20), 18 if year < 100 else 15, CREAM, true)
	_type(SEASON[season]+"季", p + Vector2(74,44), 15, MINT, true)
	_line(p + Vector2(155,14),p + Vector2(155,50),EDGE)
	_type("总人口",p + Vector2(199,19),14,SOFT,false,true)
	_type(str(sim.people.size()),p + Vector2(199,43),21,CREAM,true,true)
	for i in SPEEDS.size():
		var label: String = SPEEDS[i]
		var pos := p + Vector2(270 + 47*i,32)
		var on: bool = speed == [0.0,1.0,2.0,5.0][i]
		var color := NIGHT if on else CREAM
		_box(pos - Vector2(21,20), Vector2(42,40), GOLD if on else (Color("#337476") if hot == label else NIGHT), 12)
		if i == 0:
			if speed > 0:
				for x in [-7, 2]:
					_box(pos + Vector2(x,-9),Vector2(5,18),color,2)
			else:
				canvas.draw_colored_polygon(PackedVector2Array([pos + Vector2(-6, -10),pos + Vector2(10,0),pos + Vector2(-6,10)]),color)
		else:
			_type(label.replace("x","×"),pos,18,color,true,true)

func _shortcuts() -> void:
	_surface(actions_anchor, Vector2(306,56),18)
	for i in BUTTONS.size():
		var key: String = BUTTONS[i]
		var pos := actions_anchor + Vector2(31 + 49*i,28)
		if hot == key:
			_box(pos - Vector2(21,21),Vector2(42,42),Color("#337476"),12)
		if key == "mute":
			key = "muted" if muted else "sound"
		_pic(key,pos,30)

func _politics() -> void:
	for key in ["nations","borders","routes","fleet"]:
		var rect: Rect2 = targets[key].get_rect()
		var p := rect.position
		var on: bool = key in ["nations","fleet"] or (key=="borders" and borders) or (key=="routes" and routes)
		_surface(p,rect.size,14)
		if on or hot == key:
			_box(p,rect.size,Color("#2d7177") if hot==key else Color("#184f57"),14,MINT if hot==key else EDGE)
		_pic(key,p+Vector2(23,23),26)
		var text: String = {"nations":"国家  %d  ›"%state_count,"borders":"国界","routes":"外交","fleet":"航海"}[key]
		_type(text,p+Vector2(44,23),17,CREAM if on else OFF,true)
		if not on:
			_line(p+Vector2(12,34),p+Vector2(34,12),CREAM,2.0)

	if leaders.is_empty():
		_surface(Vector2(MARGIN,155),Vector2(329,94),15)
		_pic("person",Vector2(MARGIN+24,178),30)
		_type("自由居民   %d"%free_people,Vector2(MARGIN+49,178),17,CREAM,true)
		if free_people>0: _type("跟随一人  ›",Vector2(MARGIN+180,178),15,MINT if hot!="nomad" else GOLD,true)
		_type("四位居民聚集，资源充足后可建立国家。",Vector2(MARGIN+15,207),15,SOFT)
		_type("用移民笔刷在陆地上安置居民。" if free_people<4 else "可以加快时间，观察他们选择的家园。",Vector2(MARGIN+15,230),15,SOFT)
	else:
		_surface(Vector2(MARGIN,155),Vector2(266,39),12)
		_pic("person",Vector2(MARGIN+24,174),24)
		_type("自由居民  %d"%free_people,Vector2(MARGIN+44,174),16,CREAM,true)
		_type("跟随  ›" if free_people>0 else "人口排行",Vector2(MARGIN+187,174),14,(GOLD if hot=="nomad" else MINT) if free_people>0 else SOFT)

func _settlement(k: int) -> void:
	var id: int = leaders[k]
	var key := "rank%d" % k
	var p: Vector2 = targets[key].position
	var v = sim.villages[id]
	var team: Color = v.get("color",MINT)
	_surface(p,Vector2(266,50),14)
	if hot == key:
		_box(p,Vector2(266,50),Color("#77dbc014"),14,team)
	Emblem.paint(canvas,id,team,p+Vector2(27,25),35)
	var name_text: String = v.name
	while name_text.length()>1 and _measure(name_text,16,true)>94:
		name_text = name_text.left(-1)
	if name_text!=v.name: name_text = name_text.left(-1)+"…"
	_type(name_text,p + Vector2(49,24),16,CREAM,true)
	_pic("pop",p+Vector2(153,25),18)
	_type(str(v.pop),p + Vector2(167,24),15 if v.pop>=1000 else 17,CREAM,true)
	if hot == "loc%d" % k:
		_box(p+Vector2(221,4),Vector2(40,42),Color("#376d75"),11)
	_line(p+Vector2(219,10),p+Vector2(219,40),EDGE)
	_pic("pin",p+Vector2(241,25),25)

func _history() -> void:
	var n := mini(sim.events.size(),3)
	if n == 0:
		return
	for i in n:
		var entry: String = sim.events[sim.events.size()-1-i]
		var max_w := dock.x - 2*MARGIN - 24
		if _measure(entry,15) > max_w:
			while entry.length() > 1 and _measure(entry+"…",15) > max_w:
				entry = entry.left(-1)
			entry += "…"
		var p := Vector2(MARGIN,canvas.size.y - MARGIN - 32 - 36*i)
		_box(p,Vector2(_measure(entry,15)+32,32),Color("#082c3ae8") if i == 0 else Color("#082c3abe"),10)
		canvas.draw_circle(p + Vector2(13,16),3.2,GOLD if i == 0 else SOFT,true,-1,true)
		_type(entry,p + Vector2(22,16),15,CREAM if i == 0 else Color("#daebdf"))

func _dock() -> void:
	_surface(dock, Vector2(DOCK_WIDTH,100),23)
	for i in TOOLS.size():
		var key: String = TOOLS[i]
		var selected := tool == key
		var p := dock + Vector2(11 + i * 78,10)
		var c := p + Vector2(36,0)
		if hot == key:
			p.y -= 3
			c.y -= 3
		if selected:
			_box(p + Vector2(0,3), Vector2(72,78), Color("#c88438"),15)
			_box(p,Vector2(72,78),GOLD,15,CREAM)
		elif hot == key:
			_box(p,Vector2(72,78),Color("#2d666c"),15,EDGE)
		else:
			_box(p,Vector2(72,78),Color("#1b4855"),15)
		_type(str(i+1), p + Vector2(10,11),12,INK if selected else SOFT,true,true)
		_pic(ICON[i], c + Vector2(2,29),45)
		_type(NAMES[i], c + Vector2(0,62),16,INK if selected else CREAM, true,true)
	_line(dock + Vector2(560,17),dock + Vector2(560,83),EDGE)
	_type("笔刷半径",dock+Vector2(637,26),15,SOFT,true,true)
	_type(str(radius),dock + Vector2(637,62),24,CREAM,true,true)
	for i in 2:
		var center := dock + Vector2(591 + 93*i,62)
		var enabled := radius > 0 if i == 0 else radius < 3
		var hover: bool = hot == ["smaller","larger"][i]
		var ink := CREAM if enabled else OFF
		_box(center-Vector2(18,18), Vector2(36,36), Color("#337476") if hover and enabled else NIGHT,12)
		_line(center-Vector2(8,0),center+Vector2(8,0),ink,2.5)
		if i == 1:
			_line(center - Vector2(0,8),center + Vector2(0,8),ink,2.5)

func _detail() -> void:
	var info: String = sim.describe(cell)
	if info == "":
		return
	var max_w := dock.x - 2*MARGIN - 32
	var lines := [""]
	for character in info:
		if character == "\n" or _measure(lines[-1]+character,16) > max_w:
			lines.append("")
		if character != "\n":
			lines[-1] += character
	var x := canvas.size.x - dock.x + MARGIN
	var h := 57.0 + 24 * lines.size()
	var p := Vector2(x,canvas.size.y - MARGIN - h)
	_surface(p,Vector2(max_w+32,h),16)
	_pic("inspect",p + Vector2(27,25),24)
	_type("地块  %03d, %03d" % [cell%sim.SIZE,floori(float(cell)/sim.SIZE)],p + Vector2(48,25),16,MINT,true)
	for i in lines.size():
		_type(lines[i],p + Vector2(17,54+i*24),16,CREAM)

func _pill(value: String, center: Vector2, size: int, color: Color) -> void:
	var dimensions := Vector2(_measure(value,size,true)+36,42)
	center.x = clampf(center.x,dimensions.x/2+14,canvas.size.x-dimensions.x/2-14)
	_surface(center-dimensions/2,dimensions,16)
	_type(value,center,size,color,true,true)

func _tooltip() -> void:
	if not targets.has(hot):
		return
	var rect: Rect2 = targets[hot].get_rect()
	var center := rect.get_center()
	if hot.begins_with("loc") or hot.begins_with("rank"):
		var row := hot.right(1).to_int()
		if row >= leaders.size():
			return
		var v = sim.villages[leaders[row]]
		var tip := "前往首都" if hot.begins_with("loc") else ("国家档案    ·    %d 座聚落   %d 片农田" % [v.towns,v.farms])
		if hot.begins_with("rank") and sim.has_method("capacity") and sim.civil.has_method("governance"):
			var report: Dictionary = sim.civil.governance(sim,leaders[row])
			var cap: Dictionary = sim.capacity(leaders[row])
			tip = "%s  ·  %s    人口 %d / %d    %d 处聚落    %d 个陆块" % [v.name,report.title,v.pop,cap.limit,v.towns,report.lands]
		_pill(tip, Vector2(303 + (_measure(tip,15,true)+36)/2,center.y),15,CREAM)
		return
	var value: String = TIPS.get(hot,"")
	if value == "":
		return
	if hot=="nomad":
		_pill("跟随一位自由居民，观察定居过程",Vector2(rect.end.x+179,center.y),15,CREAM)
		return
	if hot in ["nations","borders","routes","fleet"]:
		_pill(value,Vector2(617,center.y),16,CREAM)
		return
	if TOOLS.has(hot):
		value = str(TOOLS.find(hot)+1) + "    " + value
	if center.y > canvas.size.y/2:
		center.y = dock.y-35
	else:
		center.y = rect.end.y+40
		if SPEEDS.has(hot):
			center.x = maxf(center.x, 477)
	_pill(value,center,16,CREAM)
