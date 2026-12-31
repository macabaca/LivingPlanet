extends CanvasLayer

signal action(key: String, options: Dictionary)

const INK := Color("#0e3546")
const DARK := Color("#082434")
const CREAM := Color("#fff5de")
const MINT := Color("#71dbcb")
const GOLD := Color("#ffcb6a")
const SOFT := Color("#a7d0d1")
const EDGE := Color("#3b6b79")
const DEFAULT := {"seed":42,"width":1024,"people":0,"land":0.38,"scale":1.0,"heights":1.0,"heat":0.0,"rain":1.0,"rivers":1.0,"trees":1.0,"wildlife":true,"mode":"new"}
const Sizes = preload("res://world_sizes.gd")
const WIDTHS := Sizes.WIDTHS
const KNOBS := [
	["land","陆地占比",0.17,0.65,0.01,"raise"],
	["scale","大陆破碎度",0.55,2.0,0.05,"lower"],
	["heights","地势起伏",0.4,1.8,0.05,"mountain"],
	["heat","气温偏移",-15.0,15.0,1.0,"sun"],
	["rain","降雨量",0.4,1.8,0.05,"rain"],
	["rivers","河流密度",0.0,2.0,0.05,"river"],
	["trees","植被密度",0.0,2.0,0.05,"forest"]
]
const PRESETS := [
	["宜居大陆", [0.38,1.0,1.0,0.0,1.0,1.0,1.0]],
	["热带群岛", [0.25,1.8,0.8,7.0,1.55,0.8,1.55]],
	["冰原山脊", [0.47,0.95,1.45,-12.0,0.9,0.65,0.55]],
	["干旱高原", [0.60,0.6,1.35,9.0,0.45,0.35,0.35]]
]
const MODES := ["new","empty","ocean"]
const LOGO := """
<svg xmlns="http://www.w3.org/2000/svg" width="96" height="86" stroke-linejoin="round">
<circle cx="47" cy="44" r="36" fill="#112e46" stroke="#f4cb78" stroke-width="2"/>
<circle cx="54" cy="34" r="19" fill="#ffa351"/>
<path d="M35 35A19 19 0 0 1 73 35Z" fill="#ffda7a"/>
<path d="M13 49L34 29L43 39L55 21L80 50L39 67Z" fill="#5dc7ac"/>
<path d="M19 52L34 29L30 47L49 56L63 42L55 21L81 51L53 70L21 58Z" fill="#157a7f"/>
<path d="M44 38L55 21L69 37L59 32L54 38L51 33ZM24 39L34 29L42 38L34 35L33 38L31 36Z" fill="#fff5d6"/>
<path d="M13 53Q26 47 47 54T81 51A35 35 0 0 1 13 53" fill="#1d869c"/>
<path d="M13 52Q24 46 46 53T81 51M21 62Q34 58 45 62T72 62M36 70Q44 69 54 71" fill="none" stroke="#a0edce" stroke-width="3" stroke-linecap="round"/>
<path d="M20 31Q-14 50 16 51Q44 53 83 28Q100 14 75 19" fill="none" stroke="#ffda88" stroke-width="2"/>
<path d="M78 1L80 8L87 10L80 12L78 19L76 12L69 10L76 8ZM14 9L15 14L20 15L15 16L14 21L13 16L8 15L13 14Z" fill="#fff1c5"/>
</svg>"""
# Four tiny landscapes for the climate presets.
const SCENES := [
	"""<circle cx="66" cy="15" r="9" fill="#ffdb81"/>
	<path d="M0 30L21 11L29 21L42 4L66 29L83 22L100 30V44H0" fill="#437a85"/>
	<path d="M32 17L42 4L53 16L46 13L41 17L40 12Z" fill="#ffeec9"/>
	<path d="M0 28L26 22L56 31L100 23V44H0" fill="#89bc67"/>
	<path d="M49 44L64 33L48 28L63 29L75 34L62 44" fill="#70ecec"/>
	<path d="M0 30L14 21L22 26L32 11L42 33L32 31L35 39L0 44M74 40L85 18L93 28L100 21L100 44" fill="#217871"/>""",
	"""<circle cx="35" cy="16" r="10" fill="#ffdc86"/>
	<path d="M20 25L40 21L53 24L66 16L85 28H0" fill="#318289"/>
	<path d="M0 26H100V44H0" fill="#36b8c5"/>
	<path d="M0 27H100M28 33H48M48 38H60" stroke="#aff2dc" stroke-width="2"/>
	<path d="M51 44L70 35L89 33L100 28V44" fill="#fdd37d"/>
	<path d="M68 40Q78 22 73 14" stroke="#8d512a" stroke-width="4" fill="none"/>
	<path d="M74 15Q70 5 61 5L67 12Q53 9 50 23L69 16L57 28L67 26L74 17Q94 27 94 22L84 15L96 15Q86 7 76 12L82 3Q73 5 74 15" fill="#246651"/>""",
	"""<circle cx="66" cy="11" r="8" fill="#fff1cb"/>
	<path d="M0 11L12 20L26 7L39 27L54 17L74 33L87 16L100 29V44H0" fill="#81b3ca"/>
	<path d="M10 44L31 22L38 24L49 3L66 23L71 18L99 44" fill="#e7f5fa"/>
	<path d="M27 44L45 19L44 27L49 20L56 30L51 14L83 44" fill="#47719a"/>
	<path d="M0 31L22 27L52 35L100 30V44H0" fill="#c4e6f5"/>
	<path d="M70 44L83 20L89 32L98 15L100 44M0 44V24L9 35L13 26L25 44" fill="#285675"/>""",
	"""<circle cx="61" cy="16" r="10" fill="#ffefb3"/>
	<path d="M0 34L0 18H19L24 23L40 25L46 19L66 32L80 11H100V44H0" fill="#ce7450"/>
	<path d="M12 39L26 26L28 10H39L45 30L52 38M65 44L83 17H100V44" fill="#944337"/>
	<path d="M0 26Q28 24 54 39Q67 27 100 31V44H0" fill="#ffd17d"/>
	<path d="M0 37Q30 29 42 44H0M50 44Q70 36 100 37V44" fill="#e78b44"/>"""
]
const EXTRA := {
	"river": """<path d="M28 3H48C12 28 61 18 60 35Q59 42 30 47Q20 52 36 61H5Q-4 45 24 39C89 24 -7 34 28 3" fill="#77e7eb"/><path d="M28 5C5 32 83 19 45 37" fill="none" stroke="#3396c3" stroke-width="5"/>""",
	"mountain": """<path d="M3 51L22 20L31 30L43 8L62 51Z" fill="#8ebbc9"/><path d="M43 8L62 51H38L49 39Z" fill="#50829b"/><path d="M33 26L43 8L52 28L44 23L41 28L39 23ZM16 31L22 20L29 31L24 29L22 32Z" fill="#fff8d6"/>""",
	"dice": """<g transform="rotate(13 32 32)"><rect x="7" y="7" width="50" height="50" rx="10" fill="#ffdc8a"/><g fill="#153d49"><circle cx="20" cy="20" r="5"/><circle cx="20" cy="44" r="5"/><circle cx="44" cy="20" r="5"/><circle cx="44" cy="44" r="5"/><circle cx="32" cy="32" r="5"/></g></g>""",
	"drag": """<g fill="none" stroke="#fdf4dc" stroke-width="4.5"><rect x="14" y="3" width="36" height="57" rx="18"/><path d="M14 30H50M32 3V30"/></g><path d="M18 27Q16 11 29 8V27" fill="#71dbcb"/>""",
	"zoom": """<rect x="14" y="3" width="36" height="57" rx="18" fill="none" stroke="#fdf4dc" stroke-width="4.5"/><rect x="27" y="11" width="10" height="19" rx="5" fill="#ffcb6a"/>""",
}

var body: Control
var panel: Panel
var summary: Panel
var caption: Panel
var normal: SystemFont
var bold: SystemFont
var icons: Dictionary
var entry: LineEdit
var knobs := {}
var displays := {}
var modes := []
var scenes := []
var widths := []
const POPULATION := [0,16,48,96,192,384,768,1536,3072,4096,6144,8192]
const MAX_START := Sizes.MAX_START
const CAPACITY := Sizes.BUDGET
var wildlife: Button
var load_button: Button
var cancel_button: Button
var start_button: Button
var refresh_button: Button
var stat_labels := []
var previews: Timer
var values: Dictionary
var status: Label
var progress_track:Panel
var progress_fill:Panel
var progress_number:Label
var getting_ready := false
var scrubbing := false
signal lens_changed(index:int)
var lens=0
var tabs=[]
var readout:Label
var active := false
var random := RandomNumberGenerator.new()

func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	random.randomize()
	normal = SystemFont.new()
	normal.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans SC","PingFang SC"])
	bold = SystemFont.new()
	bold.font_names = normal.font_names
	bold.font_weight = 700
	icons = preload("res://ui/signs.gd").render()
	icons.logo = _svg(LOGO)
	for key in EXTRA:
		icons[key] = _svg('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">' + EXTRA[key] + '</svg>')
	for index in 4:
		var sky: String = ["#6bcbd9","#f8a474","#688bb5","#f9a362"][index]
		icons[index] = _svg('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="44"><rect width="100" height="44" fill="'+sky+'"/>'+SCENES[index]+'</svg>')
	body = Control.new()
	add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	previews = Timer.new()
	previews.one_shot = true
	add_child(previews)
	previews.timeout.connect(_preview)
	_build()
	_preview_bar()
	body.resized.connect(_layout)
	_layout()
	visibility_changed.connect(func():
		if not visible:
			previews.stop()
			active = false
			entry.release_focus()
	)
	hide()

func _svg(vector: String) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string(vector,3.0)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _skin(color: Color, radius: int, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if edge.a > 0:
		style.set_border_width_all(1)
		style.border_color = edge
	return style

func _box(parent: Control, x: int, y: int, w: int, h: int, color: Color, radius: int, edge := Color.TRANSPARENT) -> Panel:
	var box := Panel.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",_skin(color,radius,edge))
	parent.add_child(box)
	box.position = Vector2(x,y)
	box.size = Vector2(w,h)
	return box

func _label(parent: Control, text: String, x: int, y: int, w: int, h: int, size: int, color := CREAM, heavy := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font",bold if heavy else normal)
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = align
	l.position = Vector2(x,y)
	l.size = Vector2(w,h)
	return l

func _icon(parent: Control, key, x: int, y: int, w: int, h: int) -> TextureRect:
	var pic := TextureRect.new()
	parent.add_child(pic)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = icons[key]
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.position = Vector2(x,y)
	pic.size = Vector2(w,h)
	return pic

func _button(caption_text: String, x: int, y: int, w: int, h: int, callback: Callable, font_size := 17, main := false) -> Button:
	var b := Button.new()
	panel.add_child(b)
	b.text = caption_text
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",font_size)
	b.add_theme_stylebox_override("normal", _skin(GOLD if main else Color("#1d4c5c"),12,CREAM if main else EDGE))
	b.add_theme_stylebox_override("hover",_skin(Color("#ffdf91") if main else Color("#286b76"),12,MINT))
	b.add_theme_stylebox_override("pressed",_skin(Color("#e4a542") if main else Color("#19696a"),12,MINT))
	b.add_theme_stylebox_override("disabled",_skin(Color("#123042"),12))
	for key in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(key,DARK if main else CREAM)
	b.add_theme_color_override("font_disabled_color",Color("#769099"))
	b.pressed.connect(callback)
	return b

func _build() -> void:
	panel = _box(body,0,0,484,852,Color("#0c3144fa"),25,EDGE)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_force_pass_scroll_events = false
	var bg: StyleBoxFlat = panel.get_theme_stylebox("panel")
	bg.shadow_color = Color("#030c2070")
	bg.shadow_size = 12
	bg.shadow_offset = Vector2(2,6)
	_icon(panel,"logo",18,7,91,82)
	_label(panel,"万象星球",119,8,228,54,34,CREAM,true)
	_label(panel,"世 界 生 成 器",121,56,205,25,15,MINT,true)
	load_button = _button("读取存档",348,28,112,43,_send.bind("load"),16)
	_box(panel,24,95,436,1,EDGE,0)
	_label(panel,"世界种子",24,110,94,44,18,CREAM,true)
	entry = LineEdit.new()
	panel.add_child(entry)
	entry.max_length = 10
	entry.position = Vector2(119,110)
	entry.size = Vector2(205,46)
	entry.select_all_on_focus = true
	entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	entry.add_theme_font_override("font",bold)
	entry.add_theme_font_size_override("font_size",20)
	entry.add_theme_color_override("font_color",GOLD)
	entry.add_theme_color_override("caret_color",GOLD)
	entry.add_theme_stylebox_override("normal",_skin(DARK,11,EDGE))
	entry.add_theme_stylebox_override("focus",_skin(Color.TRANSPARENT,11,MINT))
	entry.text_changed.connect(_seed_changed)
	entry.text_submitted.connect(func(_text: String): entry.release_focus())
	entry.focus_exited.connect(_finish_seed)
	var dice := _button("      随机",336,110,124,46,_roll)
	_icon(dice,"dice",18,8,30,30)
	for i in WIDTHS.size():
		var w: int = WIDTHS[i]
		var option := _button("",24+i*111,167,103,52,_set_width.bind(w))
		_label(option,Sizes.LABELS[i],0,1,103,24,16,CREAM,true,HORIZONTAL_ALIGNMENT_CENTER)
		_label(option,"%d × %d" % [w,w >> 1],0,24,103,23,14,SOFT,true,HORIZONTAL_ALIGNMENT_CENTER)
		widths.append(option)
	for i in PRESETS.size():
		var card := _button("",24+i*111,229,103,76,_preset.bind(i))
		_icon(card,i,5,5,93,41)
		_label(card,PRESETS[i][0],0,46,103,27,15,CREAM,true,HORIZONTAL_ALIGNMENT_CENTER)
		scenes.append(card)
	_label(panel,"地貌与气候",24,314,232,34,19,MINT,true)
	_button("重置参数",363,314,97,34,_reset,15)
	for i in KNOBS.size():
		_slider(KNOBS[i],350+i*34)
	_box(panel,24,599,436,1,EDGE,0)
	_label(panel,"初始世界",24,604,215,39,19,MINT,true)
	wildlife = _button("",300,605,160,35,_wildlife,16)
	for i in 3:
		modes.append(_button(["自由居民","无人荒野","纯海洋"][i],24+i*148,648,140,40,_mode.bind(i)))
	_slider(["people","初始人口",0.0,9.0,1.0,"pop"],693)
	status = _label(panel,"",24,729,436,34,16,SOFT)
	progress_number = _label(panel,"",396,729,64,34,16,MINT,true,HORIZONTAL_ALIGNMENT_RIGHT)
	progress_track = _box(panel,24,762,436,4,DARK,2)
	progress_fill = _box(progress_track,0,0,1,4,MINT,2)
	progress_track.hide()
	cancel_button = _button("返回上局",24,772,120,56,_send.bind("cancel"))
	refresh_button = _button("刷新预览",24,772,151,56,_preview)
	start_button = _button("进入世界    ›",188,772,272,56,_send.bind("start"),22,true)

func _slider(spec: Array, y: int) -> void:
	var key: String = spec[0]
	_icon(panel,spec[5],24,y+5,28,28)
	_label(panel,spec[1],62,y,109,37,17,CREAM)
	var bar := HSlider.new()
	panel.add_child(bar)
	bar.position = Vector2(162,y)
	bar.size = Vector2(223,34)
	bar.focus_mode = Control.FOCUS_NONE
	bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bar.scrollable = false
	bar.min_value = spec[2]
	bar.max_value = spec[3]
	bar.step = spec[4]
	var track := _skin(DARK,5)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	bar.add_theme_stylebox_override("slider",track)
	bar.add_theme_stylebox_override("grabber_area",_skin(Color("#56bcae"),5))
	bar.add_theme_stylebox_override("grabber_area_highlight",_skin(MINT,5))
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		var tint: String = {"grabber":"#fff2d3","grabber_highlight":"#ffce6e","grabber_disabled":"#62828d"}[state]
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="21" height="21"><circle cx="10.5" cy="10.5" r="9.5" fill="'+tint+'" stroke="#0d3545" stroke-width="2"/></svg>')
		bar.add_theme_icon_override(state,ImageTexture.create_from_image(img))
	bar.drag_started.connect(func(): scrubbing = true; previews.stop())
	bar.value_changed.connect(_tuned.bind(key))
	bar.drag_ended.connect(_drag_end)
	knobs[key] = bar
	displays[key] = _label(panel,"",388,y,72,37,17,GOLD,true,HORIZONTAL_ALIGNMENT_RIGHT)

func _preview_bar() -> void:
	summary = _box(body,0,0,662,63,Color("#092639da"),20,Color("#72b0ba7b"))
	var keys := ["mountain","lower","river","forest","pop"]
	for i in 5:
		var x := 19 + 130*i
		if i > 0:
			_box(summary,x-13,17,1,29,EDGE,0)
		_icon(summary,keys[i],x,15,32,32)
		_label(summary,["陆地","海洋","河口","生态区","居民"][i],x+43,5,70,24,15,SOFT)
		stat_labels.append(_label(summary,"–",x+43,27,70,29,19,CREAM,true))
	caption = _box(body,0,0,774,53,Color("#052339eb"),17,EDGE)
	for i in 5:
		var b=_button(["自然","海拔","气温","湿度","水系"][i],0,0,72,39,_lens.bind(i),16)
		b.reparent(caption,false)
		b.position=Vector2(i*78+8,7)
		tabs.append(b)
	readout=_label(caption,"",399,0,366,53,16,CREAM,true,HORIZONTAL_ALIGNMENT_CENTER)
	_lens(0)
	
func _lens(value:int):
	lens=value
	for j in 5:
		_select(tabs[j],j==value)
	describe("")
	lens_changed.emit(lens)

func describe(info:String):
	var hint=["拖动旋转星球    ·    滚轮缩放","绿色为低地    ·    白色为高峰","蓝色为寒带    ·    红色为热带","棕色为干旱区    ·    蓝色为湿润区","蓝色为河道    ·    浅色为高地"][lens]
	readout.text=hint if info=="" else info

func _layout() -> void:
	if not summary:
		return
	panel.position = Vector2(24,roundf((body.size.y-852)/2.0))
	summary.position = Vector2(roundf(body.size.x/2+225-331),20)
	caption.position = Vector2(roundf(body.size.x/2+225-387),body.size.y-76)

func open(options: Dictionary, has_save: bool, can_cancel: bool) -> void:
	clear_progress()
	values = DEFAULT.duplicate()
	values.merge(options,true)
	if can_cancel and values.width not in WIDTHS: values.width=DEFAULT.width
	active = true
	_lens(0)
	getting_ready = true
	scrubbing = false
	entry.text = str(values.seed)
	load_button.disabled = not has_save
	cancel_button.visible = can_cancel
	refresh_button.position.x = 154 if can_cancel else 24
	refresh_button.size.x = 120 if can_cancel else 151
	start_button.position.x = 284 if can_cancel else 188
	start_button.size.x = 176 if can_cancel else 272
	for label in stat_labels:
		label.text = "–"
	_sync()
	show()
	_preview.call_deferred()

func _sync() -> void:
	for i in WIDTHS.size():
		_select(widths[i],WIDTHS[i] == values.width)
	values.people = mini(MAX_START[values.width],values.people)
	knobs.people.set_value_no_signal(0)
	knobs.people.max_value = POPULATION.find(MAX_START[values.width])
	knobs.people.set_value_no_signal(maxi(0, POPULATION.find(values.people)))
	knobs.people.editable = values.mode == "new"
	_readout("people")
	for i in KNOBS.size():
		var key: String = KNOBS[i][0]
		var slider: HSlider = knobs[key]
		slider.set_value_no_signal(values[key])
		slider.editable = values.mode != "ocean"
		_readout(key)
	for i in modes.size():
		_select(modes[i],MODES[i] == values.mode)
	wildlife.disabled = values.mode == "ocean"
	for i in range(1,tabs.size()): tabs[i].disabled=wildlife.disabled
	if wildlife.disabled and lens!=0: _lens(0)
	wildlife.text = "野生动物   " + ("开启" if values.wildlife and not wildlife.disabled else "关闭")
	_select(wildlife,values.wildlife and not wildlife.disabled)
	_match_preset()

func _match_preset() -> void:
	for i in PRESETS.size():
		var selected: bool = values.mode != "ocean"
		for k in KNOBS.size():
			if not is_equal_approx(values[KNOBS[k][0]],PRESETS[i][1][k]):
				selected = false
				break
		_select(scenes[i],selected)

func _select(b: Button, picked: bool) -> void:
	b.add_theme_stylebox_override("normal",_skin(Color("#21655f") if picked else Color("#1a4556"),12,MINT if picked else EDGE))
	b.add_theme_color_override("font_color",CREAM if picked else SOFT)
	if b.get_child_count() > 1:
		b.get_child(1).add_theme_color_override("font_color",GOLD if picked else CREAM)

func _readout(key: String) -> void:
	if key == "people":
		displays.people.text = "–" if values.mode != "new" else ("自动" if values.people == 0 else str(values.people))
		return
	var amount: float = values[key]
	var text := "%d%%" % roundi(amount*100)
	if key == "heat":
		text = "%+d °C" % roundi(amount) if absf(amount)>0.1 else "0 °C"
	displays[key].text = "–" if values.mode == "ocean" else text

func _drag_end(_changed: bool) -> void:
	scrubbing = false
	if getting_ready:
		_schedule(0.05)

func _tuned(amount: float, key: String) -> void:
	if key == "people":
		values.people = POPULATION[roundi(amount)]
	else:
		values[key] = snappedf(amount,0.01)
	_readout(key)
	_match_preset()
	_schedule()

func _seed_changed(text: String) -> void:
	var filtered := ""
	for c in text:
		if c >= "0" and c <= "9":
			filtered += c
	if filtered.to_int()>2147483647:
		filtered = "2147483647"
	if text != filtered:
		entry.text = filtered
		entry.caret_column = filtered.length()
	if filtered == "":
		previews.stop()
		status.text = "输入数字种子，或点击随机。"
		return
	values.seed = filtered.to_int()
	_schedule(0.45)

func _finish_seed() -> void:
	if not active:
		return
	entry.text = str(values.seed)
	if getting_ready:
		_schedule(0.10)
	else:
		_message()

func _roll() -> void:
	values.seed = random.randi_range(1,2147483647)
	entry.text = str(values.seed)
	_schedule(0.04)

func _preset(index: int) -> void:
	for i in KNOBS.size():
		values[KNOBS[i][0]] = PRESETS[index][1][i]
	if values.mode == "ocean":
		values.mode = "new"
	_sync()
	_schedule(0.08)

func _set_width(w: int) -> void:
	values.width = w
	_sync()
	_schedule(0.12)

func _mode(index: int) -> void:
	values.mode = MODES[index]
	_sync()
	_schedule(0.08)

func _wildlife() -> void:
	values.wildlife = not values.wildlife
	_sync()
	_schedule(0.08)

func _reset() -> void:
	var old_seed: int = values.seed
	var old_width: int = values.width
	values = DEFAULT.duplicate()
	values.width = old_width
	values.seed = old_seed
	_sync()
	_schedule(0.08)

func set_progress(stage:String, fraction:float) -> void:
	if not active or not getting_ready or scrubbing or not previews.is_stopped():return
	var value:=clampf(fraction,0.,.99)
	progress_track.show()
	progress_fill.size.x=maxf(1.,roundf(436.*value))
	progress_number.text="%d%%"%roundi(100.*value)
	status.text="%d × %d   ·   %s"%[values.width,values.width>>1,stage]

func clear_progress() -> void:
	progress_number.text=""
	progress_track.hide()

func _schedule(delay := 0.25) -> void:
	clear_progress()
	getting_ready = true
	status.text = "等待生成预览…"
	previews.stop()
	if not scrubbing:
		previews.start(delay)

func _preview() -> void:
	if not active:
		return
	previews.stop()
	getting_ready = true
	status.text = "正在生成 %d × %d 的星球…" % [values.width, values.width >> 1]
	action.emit("preview",values.duplicate(true))

func report(stats: Dictionary) -> void:
	if not active:
		return

	clear_progress()
	getting_ready = false
	var amount := roundi(float(stats.land)*100)
	var text := ["%d%%" % amount,"%d%%" % (100-amount),str(stats.rivers),str(stats.biomes),str(stats.people)]
	for i in 5:
		stat_labels[i].text = text[i]
	_message()

func _message() -> void:
	status.text = {
		"new":"土地决定各国兴衰   ·   全球模拟上限 %d 人"%CAPACITY[values.width],
		"empty":"没有初始居民。你可以为他们挑选第一处家园。",
		"ocean":"没有陆地和生物。用隆起笔刷画出第一块大陆。"
	}[values.mode]

func _send(key: String) -> void:
	if not active:
		return
	previews.stop()
	if key == "start" and getting_ready:
		status.text = "正在创建世界，请稍候…"
	action.emit(key,values.duplicate(true))
