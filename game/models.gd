extends Node3D
## Render-only. The simulation owns positions, identities and inventories.
const City=preload("res://art/cityscape.gd")
var _walls=preload("res://ramparts.gd").new()
var _urban
const Art = preload("res://art/miniatures.gd")
const Eco = preload("res://art/ecosystems.gd")
const Fleet = preload("res://art/fleet.gd")
const Globe = preload("res://globe.gd")
var N: int = 256
const PINE := 0
const ROCK := 4
const GRASS := 5
const CROPS := 7
const HOME := 9
const LODGE := 10
const GUILD := 11
const TEMPLE := 12
const BARN := 14
const TOWER := 15
const MILL := Eco.LIMIT
const CAMP := MILL+1
const MARKET:=CAMP+1
const HALL:=MARKET+1
const CASTLE:=HALL+1
const PALACE:=CASTLE+1
const ROW:=PALACE+1
const SPECIAL:=ROW+7
const SHOPS:=SPECIAL+8
const SAILS := SHOPS+4
const BANNER := SAILS+1
const PERSON := BANNER+1
const SOLDIER := PERSON+2
const MISSION := SOLDIER+1
const CARGO := MISSION+1
const ANIMAL := CARGO+2
const LEG := ANIMAL+2
const GULL := LEG+3
const WING := GULL+1
const AXE := WING+1
const HAMMER := AXE+1
const CROWN := HAMMER+1
const FLAME := CROWN+1
const BOAT := FLAME+1
const PIER := BOAT+4
const BRIDGE := PIER+1
const WAKE := BRIDGE+1
const WALKER := WAKE+1
const COUNT := WALKER+1

var _mat := StandardMaterial3D.new()
var _enamel := ShaderMaterial.new()
var _palette := PackedColorArray()
var _villages: Array = []
var _tints: Array[Array] = []
var _batches: Array[MultiMesh] = []
var _groups: Array[Array] = []
var _mills := {}
# Reserve the low 24 bits for the parent cell (4096 x 2048 fits).
# Only extra homes need slots beyond the planet's existing cell arrays.
const TITLE:=1<<24
var _additional:={}
var _cell_mesh := PackedInt32Array()
var _slot := PackedInt32Array()
var _index: Array[Array] = []
var _changed: Array[Array] = []
var _detailed := {}
var _distant := {}
var _far := false
var _ratio:=Globe.DEFAULT_RATIO
var _poses := {}
var tracked_id := 0
var _hulls := {}
var _fleet_frame := 0
var _port_count := 0
var _ship_count := 0
var _navy
var _last := -1.0
var _last_seed := -1
var _prune := 0.0
var _growth := -1.0
var _flock_center := Vector2(Globe.MID_X,Globe.MID_Z)
var _birds := true
var _focus := Vector2.ZERO
var _distance := -1.0
var _seen_direction := Vector3.ZERO
var _seen_dist := -1.0
var _zones := PackedVector3Array()
var _loaded := {}
var _stride := 1
var _view_dirty := true
var _stream := false
var _world
var _normal := Vector3.ZERO
const EDGE := 16
const HALF_DIAG := 11.314

func _add(k: int, model, dyed := false) -> void:
	var node := MultiMeshInstance3D.new()
	node.name = "Batch_%02d" % k
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = dyed
	mm.use_colors = dyed
	mm.mesh = model.finish(_enamel if dyed else _mat)
	node.multimesh = mm
	add_child(node)
	_batches[k] = mm
	_groups[k] = []
	_tints[k] = []

func _ready() -> void:
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.93
	_enamel.shader = preload("res://art/cloth.gdshader")
	_batches.resize(COUNT)
	_groups.resize(COUNT)
	_tints.resize(COUNT)
	_add(PINE, Art.fir(true))
	_add(PINE+1, Art.fir(false))
	_add(PINE+2, Art.tree(false))
	_add(PINE+3, Art.tree(true))
	for k in 4:
		_detailed[k] = _batches[k].mesh
		_distant[k] = Art.distant_tree(k).finish(_mat)
	for k in range(Eco.CACTUS,Eco.LIMIT):
		_add(k,Eco.make(k))
		if k < Eco.GOLD_GRASS:
			_detailed[k] = _batches[k].mesh
			_distant[k] = Eco.make(k,true).finish(_mat)
	_add(ROCK, Art.crag())
	_add(AXE, Art.implement(true))
	_add(HAMMER, Art.implement(false))
	_add(CROWN, Art.coronet())
	for k in range(4):
		_add(BOAT+k,Fleet.vessel(k,false),true)
		_detailed[BOAT+k] = _batches[BOAT+k].mesh
		_distant[BOAT+k] = Fleet.vessel(k,true).finish(_enamel)
	_add(PIER,Fleet.pier(false),true)
	_detailed[PIER] = _batches[PIER].mesh
	_distant[PIER] = Fleet.pier(true).finish(_enamel)
	_add(BRIDGE,Fleet.plank())
	_add(WAKE,Fleet.wake())
	get_node("Batch_%02d"%WAKE).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(HOME,Art.hut(Art.DYE),true)
	_add(LODGE,Art.roundhouse(),true)
	_add(GUILD,Art.guildhall(),true)
	_add(TEMPLE,Art.shrine(false),true)
	_add(TEMPLE+1,Art.shrine(true),true)
	_add(BARN,Art.granary(Art.DYE),true)
	_add(TOWER,Art.watch(Art.DYE),true)
	_add(TOWER+1,Art.fortress(),true)
	_add(MILL,Art.windmill(Art.DYE),true)
	_add(CAMP,Art.campsite(),true)
	_add(MARKET,City.market(),true)
	_add(HALL,City.hall(),true)
	_add(CASTLE,City.castle(),true)
	_add(PALACE,City.palace(),true)
	for j in 7:
		_add(ROW+j,City.homes(j),true)
		_detailed[ROW+j]=_batches[ROW+j].mesh
		_distant[ROW+j]=City.homes(j,true).finish(_enamel)
	for j in 8:_add(SPECIAL+j,City.landmark(j),true)
	for j in 4:_add(SHOPS+j,City.shop(j),true)
	add_child(_walls)
	_walls.setup(_enamel)
	_add(SAILS,Art.sails(Art.DYE),true)
	_add(FLAME,Art.flame())
	var flame_mat := StandardMaterial3D.new()
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_batches[FLAME].mesh.surface_set_material(0,flame_mat)
	_batches[WAKE].mesh.surface_set_material(0,flame_mat)
	get_node("Batch_%02d"%FLAME).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(BANNER,Art.banner(Art.DYE),true)
	_add(PERSON,Art.local(Art.DYE,false),true)
	_add(PERSON+1,Art.local(Art.DYE,true),true)
	_add(WALKER,Art.walker(),true)
	_add(SOLDIER,Art.vocation(true),true)
	_add(MISSION,Art.vocation(false),true)
	for k in 2:
		_add(GRASS+k, Art.meadow(k==1))
		_add(CROPS+k, Art.farm(k==1))
		_add(CARGO+k, Art.pack(k==0))
		_add(ANIMAL+k, Art.beast(k==1))
		_add(GULL+k, Art.gull(k==1))
	for k in 3:
		_add(LEG+k, Art.limb(k))
	for k in SAILS:
		_index.append([])
		_changed.append([])

func set_far(enabled: bool) -> void:
	if enabled == _far: return
	_far = enabled
	_view_dirty = true
	_last = -1.0
	for k in _detailed:
		_batches[k].mesh = _distant[k] if enabled else _detailed[k]
	for k in SAILS:
		if _ground_cover(k):
			_batches[k].visible_instance_count = 0 if enabled else _groups[k].size()

func _ground_cover(k: int) -> bool:
	return k==GRASS or k==GRASS+1 or (k>=Eco.GOLD_GRASS and k<Eco.LIMIT)

func _flush(start: int, end: int) -> void:
	for k in range(start,end):
		var mm := _batches[k]
		var items := _groups[k]
		if items.size() > mm.instance_count:
			mm.instance_count = maxi(4, nearest_po2(items.size()))
		mm.visible_instance_count = items.size()
		for j in items.size():
			mm.set_instance_transform(j,items[j])
			if mm.use_custom_data:
				mm.set_instance_color(j,Color.WHITE)
				mm.set_instance_custom_data(j,_tints[k][j])
		items.clear()
		_tints[k].clear()

# Static batches use swap removal. A lumberjack felling one tree affects two
# instance slots at most, even in a forest of thousands.
func _remove(i: int) -> void:
	var k := _cell_mesh[i]
	if k < 0: return
	var child:=i+TITLE
	while _additional.has(child):
		var slot:Vector2i=_additional[child]
		_free_slot(slot.x,slot.y,child)
		_additional.erase(child)
		child+=TITLE
	_free_slot(k,_slot[i],i)
	_cell_mesh[i]=-1
	_mills.erase(i)

func _free_slot(k:int,idx:int,i:int):
	var back: int = _index[k].pop_back()
	var xf: Transform3D = _groups[k].pop_back()
	if back != i:
		_index[k][idx] = back
		if back>=TITLE:_additional[back]=Vector2i(k,idx)
		else:_slot[back]=idx
		_groups[k][idx] = xf
		_changed[k].append(idx)

func _color(clan: int) -> Color:
	if clan<0: return Color("bfa783")
	if clan>=0 and clan<_palette.size(): return _palette[clan]
	return Color.from_hsv(fposmod(0.055+clan*0.619,1.0),0.78,0.953)

func _upload() -> void:
	for k in SAILS:
		var mm := _batches[k]
		var items := _groups[k]
		if items.size() > mm.instance_count:
			mm.instance_count = maxi(8, nearest_po2(items.size()))
			for j in items.size():
				mm.set_instance_transform(j,items[j])
				if mm.use_custom_data:
					mm.set_instance_color(j,Color.WHITE)
					mm.set_instance_custom_data(j,_color(_world.owners[_index[k][j]%TITLE]))
		else:
			for j in _changed[k]:
				if j < items.size():
					mm.set_instance_transform(j,items[j])
					if mm.use_custom_data:
						mm.set_instance_color(j,Color.WHITE)
						mm.set_instance_custom_data(j,_color(_world.owners[_index[k][j]%TITLE]))
		mm.visible_instance_count = 0 if _far and _ground_cover(k) else items.size()
		_changed[k].clear()

func _place(i: int, mesh_id: int, xf: Transform3D) -> void:
	var slot:=_groups[mesh_id].size()
	if i>=TITLE:_additional[i]=Vector2i(mesh_id,slot)
	else:
		_cell_mesh[i]=mesh_id
		_slot[i]=slot
	_changed[mesh_id].append(slot)
	_index[mesh_id].append(i)
	_groups[mesh_id].append(xf)

func _ripen(sim) -> void:
	var changed := false
	for current in [CROPS,CROPS+1]:
		for slot in range(_index[current].size()-1,-1,-1):
			var i:int = _index[current][slot]
			var target := CROPS + int(sim._fields.get(i,100)>=100)
			if current == target: continue
			var xf: Transform3D = _groups[current][slot]
			_remove(i)
			_place(i, target, xf)
			changed = true
	if changed: _upload()

func _understory(biome: int, level: int, roll: int) -> int:
	# Keep non-harvestable ground flora smaller than timber sources.
	match biome:
		0, 9: return -1
		1: return Eco.STEPPE if roll%27==0 else -1
		4: return Eco.FERN if roll%4==0 else -1
		5:
			if roll%19==0: return Eco.CACTUS
			return Eco.STEPPE if roll%9==0 else -1
		6: return Eco.GOLD_GRASS if roll%5 < 2 else -1
		7: return Eco.FERN if roll%8==0 else -1
		8: return Eco.LICHEN if roll%6==0 else -1
		10: return Eco.LICHEN if level < 7 and roll%14==0 else -1
		11: return Eco.RUSH if roll%3==0 else -1
	if level<2 or level>5 or roll%6>1: return -1
	return GRASS+int(roll%18==0)

func _plant(biome: int, level: int, roll: int) -> int:
	match biome:
		1: return Eco.PALM
		2: return PINE+2 if roll<78 else (PINE+3 if roll<91 else PINE+1)
		3: return PINE+2 if roll<57 else (PINE+1 if roll<81 else (PINE if roll<92 else PINE+3))
		4: return Eco.CANOPY if roll<75 else Eco.PALM
		5: return Eco.CACTUS
		6: return Eco.ACACIA
		7: return Eco.SNOW_PINE if roll < (46 if level>=4 else 14) else PINE
		8, 9, 10: return Eco.SNOW_PINE
		11: return Eco.MANGROVE
	if roll > 93: return PINE+3
	if level >= 4: return PINE if roll<59 else (PINE+1 if roll<85 else PINE+2)
	return PINE+2 if roll<58 else (PINE+1 if roll<81 else PINE)

# On large globes, keep only the spherical cap around the view in active
# batches. The sparse sector index contains no transforms, only cell IDs.
var biomes := PackedByteArray()
var rivers := PackedInt32Array()
var original := PackedInt32Array()
# Only resident sectors need a list of assets. Keeping one Array per
# 16x16 square used to duplicate the whole forest before the first frame.
var _occupied := {}
var _sector_queue := PackedInt32Array()
var _queue_position := 0

func set_view(focus: Vector2, distance: float) -> void:
	# A paused camera may reveal a different subset of a dense population.
	if _sampled and (_focus!=focus or _distance!=distance):
		_last=-1.0
	_focus = focus
	_distance = distance
	_normal = Globe.normal(focus.x,focus.y)
	if not _stream: return
	var margin := maxf(3.0,distance*0.067)
	if _normal.distance_squared_to(_seen_direction)*Globe.R*Globe.R > margin*margin or absf(distance-_seen_dist) > margin:
		_view_dirty = true

func _sector(i: int) -> int:
	return ((i / N) >> 4)*(N>>4) + ((i%N)>>4)

func _partition() -> void:
	_loaded.clear()
	_zones.clear()
	_occupied.clear()
	_sector_queue.clear()
	_queue_position=0
	if not _stream: return
	for z in range(0,Globe.H,EDGE):
		for x in range(0,N,EDGE):
			_zones.append(Globe.normal(x+7.5,z+7.5))
	_view_dirty = true

func _queue_view() -> void:
	_view_dirty=false
	_seen_direction=_normal
	_seen_dist=_distance
	_sector_queue.clear()
	_queue_position=0
	if N>=1024 and _distance>285.:
		for j in _loaded.keys(): _refresh_sector(j,-1)
		return
	var radius:float=Globe.R
	var horizon:=radius*acos(radius/(radius+maxf(0.,_distance)+4.))
	var reach:=minf(1.27*_distance+13.,horizon+12.)+HALF_DIAG
	var threshold:=cos(minf(PI,reach/radius))
	var unload:=cos(minf(PI,(reach+8.)/radius))
	_stride=1 if _distance<87 else (2 if _distance<135 else (4 if _distance<227 else (8 if _distance<328 else 16)))
	var grade:=_stride if _far else 0
	# Solve the visible spherical cap for each latitude. Limiting longitude
	# this way also handles the seam and cameras looking down at either pole.
	var columns:=N>>4
	var x0:=floori((_focus.x+.5)/EDGE)
	var top:=maxi(0,floori((_focus.y-reach)/EDGE))
	var bottom:=mini((N>>5)-1,floori((_focus.y+reach+1.)/EDGE))
	var equator:=sqrt(maxf(0.,1.-_normal.y*_normal.y))
	var immediate:=cos((HALF_DIAG+2.5)/radius)
	var nearby:=cos((HALF_DIAG+reach*.38)/radius)
	var tasks:Array[Array]=[[],[],[],[]]
	for j in _loaded:
		var facing:=_zones[j].dot(_normal)
		if facing<unload or (facing<threshold and _loaded[j]!=grade):
			tasks[1].append(~j)
	for row in range(top,bottom+1):
		var north:=_zones[row*columns].y
		var denom:=equator*sqrt(maxf(0.,1.-north*north))
		var width:=columns>>1
		if denom>.00001:
			var extent:float=(threshold-_normal.y*north)/denom
			width=mini(width,ceili(acos(clampf(extent,-1.,1.))*radius/EDGE)+1)
		for offset in range(-width,mini(width+1,columns-width)):
			var j:=row*columns+((x0+offset)&(columns-1))
			var facing:=_zones[j].dot(_normal)
			if facing<threshold or _loaded.get(j,-1)==grade:continue
			tasks[0 if facing>=immediate else (2 if facing>=nearby else 3)].append(j)
	for group in tasks:_sector_queue.append_array(PackedInt32Array(group))

# Retain unfinished tasks between frames. Even a polar view cannot spend the
# entire streaming budget finding the same sectors over and over.
func _sync_view(complete:=false) -> void:
	if _view_dirty: _queue_view()
	var deadline:=Time.get_ticks_usec()+3000
	var grade:=_stride if _far else 0
	while _queue_position<_sector_queue.size():
		var op:=_sector_queue[_queue_position]
		_queue_position+=1
		if op<0:_refresh_sector(~op,-1)
		else:_refresh_sector(op,grade)
		if not complete and Time.get_ticks_usec()>=deadline:break
	_last=-1.

func _refresh_sector(j: int, grade: int) -> void:
	var old: int = _loaded.get(j,-1)
	var first := (j/(N>>4))*EDGE*N+(j%(N>>4))*EDGE
	if old==0:
		for z in EDGE:
			var row := first+z*N
			for i in range(row,row+EDGE):
				if _cell_mesh[i]>=0: _remove(i)
	elif old>0:
		for i in _occupied[j]:
			if _cell_mesh[i]>=0: _remove(i)
	if grade<0:
		_loaded.erase(j)
		_occupied.erase(j)
		return
	_loaded[j] = grade
	if grade>0:
		if old<=0:
			var objects:PackedInt32Array=_world.objects
			var entries:=[]
			for z in EDGE:
				var row:=first+z*N
				for i in range(row,row+EDGE):
					if objects[i]!=0:entries.append(i)
			_occupied[j]=entries
		for i in _occupied[j]:
			_make(i)
	else:
		for z in EDGE:
			var row := first+z*N
			for i in range(row,row+EDGE):
				_make(i)

func _residence(i: int, nation: Dictionary) -> int:
	var techs: Array = nation.get("techs",[])
	var regime: String = nation.get("government","")
	if i%5==0 and (techs.has("文字") or regime=="神权领地"):
		return TEMPLE+int(nation.get("faith","") in ["日轮教","海神信仰","星辰教"])
	if techs.has("商路") or (regime=="商人共和" and i%2==0):
		return GUILD
	if nation.get("culture","") in ["牧原","雨林"] or (regime=="氏族议会" and i%3!=1):
		return LODGE
	return HOME

func _hub_mesh(nation:Dictionary,i:int=-1) -> int:
	if _urban and _urban.sites.has(i):
		var tier:int=_urban.sites[i].tier
		if tier>0:return MARKET+tier-1
		return CAMP if _urban.center(i,nation)=="营地" else MILL
	if nation.has("farms") and _world.hub_type(nation)=="营地": return CAMP
	return MILL

func _sync_hubs() -> void:
	# A house or crop change dirties its own cell but can also transform the
	# national centers. Resolve the same rule as the inspector without storing
	# any visual state in saves. Unloaded centers are resolved by _make.
	for i in _mills.keys():
		var owner: int = _world.owners[i]
		if owner<0 or owner>=_villages.size(): continue
		if _cell_mesh[i] != _hub_mesh(_villages[owner],i):
			_remove(i)
			_make(i)

func rebuild(sim) -> void:
	var full: bool = _world == null or sim.seed_value != _last_seed or sim.elapsed+sim._carry < _last or sim.objects.size()!=_cell_mesh.size() or sim.dirty_cells.has(-1)
	_world = sim
	_urban = sim.get("urban")
	if full:
		_walls.field=-1
		_ratio=Globe.ratio
	_navy = sim.get("navy")
	var villages = sim.get("villages")
	_villages = villages if villages is Array else []
	var first:=0 if full else _palette.size()
	_palette.resize(_villages.size())
	for k in range(first,_palette.size()):
		_palette[k] = _villages[k].color if _villages[k].has("color") else Color.from_hsv(fposmod(0.06+0.618*k,1.0),0.76,0.94)
	if full:
		_bands.clear()
		_next_bands.clear()
		_band_scan=0
		_fleet_due=0.
		N = Globe.W
		_stream = N>=512 and _distance>0.0
		_last_population=sim.people.size()
		if N>=1024 and sim.people.size()>=5000:_update_bands(sim.people)
		_mills.clear()
		_additional.clear()
		_cell_mesh.resize(sim.objects.size())
		_slot.resize(sim.objects.size())
		_cell_mesh.fill(-1)
		for k in SAILS:
			_groups[k].clear()
			_index[k].clear()
		_poses.clear()
		_hulls.clear()
		_clear_selection()
		_last_seed = sim.seed_value
		_prune = 0.0
		_growth = -1.0
		_last = -1.0
		var settings = sim.get("settings")
		_birds = not settings is Dictionary or settings.get("wildlife",true)
		_flock_center = Vector2(Globe.MID_X,Globe.MID_Z)
		if not _villages.is_empty():
			var a := Globe.at(_villages[0].center)
			var b := Globe.at(_villages[1].center) if _villages.size()>1 else a
			_flock_center.x = a.x + wrapf(b.x-a.x,-N*0.5,N*0.5)*0.5
			_flock_center.y = clampf((a.y+b.y)*0.5,23,Globe.H-24)
		var geo = sim.get("geo")
		if not geo is Dictionary: geo = {}
		biomes = geo.get("biomes",PackedByteArray())
		rivers = geo.get("rivers",PackedInt32Array())
		original = geo.get("elevation",PackedInt32Array())
		_partition()
		if _stream:
			_sync_view(true)
		else:
			for i in sim.objects.size(): _make(i)
	else:
		for i in sim.dirty_cells:
			if _stream:
				var sector := _sector(i)
				if not _loaded.has(sector):continue
				if _loaded[sector]>0:
					var entries:Array=_occupied[sector]
					if sim.objects[i]==0:
						entries.erase(i)
						_remove(i)
						continue
					if not entries.has(i): entries.append(i)
			_remove(i)
			_make(i)
		_sync_hubs()
	sim.dirty_cells.clear()
	_upload()
	_last = -1.0

func _in_town(i:int)->bool:
	if not _urban or _world.territory[i]<0:return false
	for sector in _world._around(i):
		if not _world._hub_bins.has(sector):continue
		for hub:int in _world._hub_bins[sector]:
			if _urban.sites[hub].tier<1:continue
			var dx:=absi(i%N-hub%N)
			if mini(dx,N-dx)<=8 and absi(i/N-hub/N)<=8 and _urban.plan(_world,hub).plots.has(i):return true
	return false

func _street_buildings(i:int,kind:int,pos:Vector3,nation:Dictionary,rand:int):
	var level:int=_urban.residence(i) if _urban else 0
	var h:int=_urban.lots.get(i,-1) if _urban else -1
	var landmark:int=_urban.monument(i) if _urban and kind==4 else -1
	var positions:PackedVector3Array=_urban.fronts.get(i,PackedVector3Array()) if _urban else PackedVector3Array()
	if positions.is_empty():
		# Historical buildings retain the title they occupied at import.
		var face:=Vector3(0,0,(rand%27-13)*.04)
		if level>0:
			var local:Vector2=_urban.plan(_world,h).delta_to(_world,i,h)
			face.z=atan2(local.x,local.y)
		positions=PackedVector3Array([face])
	var lat:=cos((Globe.MID_Z-pos.z)*Globe.A)
	var squeeze:=lat/clampf(lat*1.55,.32,1.)
	for j in positions.size():
		if j and _far and _stride>=4:break
		var a:=positions[j]
		var base:=pos+Vector3(a.x,0,a.y)
		var roll:=absi(hash(Vector2i(i,j)))
		var width:=.775+.016*(roll%7)
		var model:=HOME
		if kind==8:
			model=SHOPS+(_urban.unit(_world,i) if _urban else 0)
		elif j==0 and landmark>=0:
			model=SPECIAL+landmark
			width=.825
		elif level==0:
			model=_residence(i,nation) if i%4==0 else (LODGE if nation.get("culture","") in ["牧原","雨林"] else HOME)
			width=.62
		else:
			var district:int=_urban.plan(_world,h).districts.get(i,0)
			var dist:float=_urban.plan(_world,h).delta_to(_world,i,h).length()
			var central:bool=dist<3.4 and level>=3
			var style:=(district+roll)%2
			if central:style=3+roll%4
			elif level>=2 and (dist<4.6 or roll%3==0):style=2+roll%3
			model=ROW+style
		var mat:=Basis(Vector3.UP,a.z).scaled(Vector3(width*squeeze,width,width))
		_place(i+TITLE*j,model,Globe.wrap_transform(Transform3D(mat,base)))

func _make(i: int) -> void:
	var kind: int = _world.objects[i]
	var level: int = _world.elevation[i]
	if level <= 0 or (kind == 0 and i<rivers.size() and rivers[i]>=0):
		return
	var rand := absi(hash(i))
	if _stream and _stride>=8 and _far and kind>=3 and kind<7 and (rand & 3)!=0:
		return
	if _stream and _far and kind<=2:
		if kind == 0 or ((rand >> 8) & (_stride-1)) != 0: return
	var biome := biomes[i] if i<biomes.size() else -1
	if i<original.size() and original[i] != level:
		biome = _world._biome(i)
	var pos := Vector3(i%N,Globe.surface(level,i),floorf(float(i)/N))
	var clan: int = _world.owners[i]
	var nation: Dictionary = _villages[clan] if clan >= 0 and clan < _villages.size() else {}
	var scale_factor := 1.0
	var angle := 0.0
	var mesh_id := 0
	var jitter := 0.0
	match kind:
		0:
			mesh_id = _understory(biome,level,rand)
			if mesh_id < 0: return
			jitter = 0.21
			angle = float(rand%37)
			scale_factor = 0.70+(rand%131)*0.005
			if mesh_id==Eco.CACTUS: scale_factor *= 0.71
		1:
			mesh_id = _plant(biome,level,rand%100)
			angle = float(rand%39)
			scale_factor = 0.73+(rand%43)*0.012
			jitter = 0.145
			if _in_town(i):scale_factor*=.45
		2:
			mesh_id = ROCK
			if biome==5 or biome==6: mesh_id = Eco.SANDSTONE
			if biome>=8 and biome<=10: mesh_id = Eco.ICE_ROCK
			angle = float(rand%29)
			scale_factor = 0.63+(rand%53)*0.014
			if level == 1: scale_factor *= 0.6
			jitter = 0.14
			if level>=6:
				jitter=0.
				scale_factor*=.79
				pos.y-=.21*Globe.model_factor
		3:
			mesh_id = CROPS+int(_world._fields.get(i,100)>=100)
		4,8:
			_street_buildings(i,kind,pos,nation,rand)
			return
		5:
			mesh_id = BARN
			scale_factor=.61
			angle = 0.11
		6:
			mesh_id = TOWER+int(nation.get("techs",[]).has("城防"))
			scale_factor=.59
			angle = 0.06

		7:
			mesh_id = _hub_mesh(nation,i)
			if mesh_id==PALACE:scale_factor=1.04
			if mesh_id in [MILL,CAMP]:
				angle = 0.12+0.08*(clan%5)
				scale_factor = .76 if mesh_id==MILL else .79
		_:
			return
	# Keep vegetation readable as a canopy and fields recognizable as
	# contiguous farmland even though the buildings are now smaller.
	if kind==1:scale_factor*=1.+.40*(1.-Globe.model_factor)
	elif kind==2:scale_factor*=1.+.56*(1.-Globe.model_factor)
	elif kind==3:scale_factor*=1.+.88*(1.-Globe.model_factor)
	if _stream and kind<=2 and _far:
		scale_factor *= 1.0+0.038*(_stride-1)
	if jitter:
		pos += Vector3(sin(rand*1.72),0,cos(rand*2.19))*jitter
	var xf := Globe.wrap_transform(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*scale_factor),pos))
	_place(i,mesh_id,xf)
	if mesh_id in [CAMP,MILL]:
		_mills[i] = xf

# Refresh just the resident instances on a view change. Leave the
# simulation, terrain, cell arrays and the streaming queue intact.
func _rescale():
	_ratio=Globe.ratio
	_walls.field=-1
	_last=-1.
	_mills.clear()
	_poses.clear()
	_hulls.clear()
	_clear_selection()
	_additional.clear()
	var cells:=PackedInt32Array()
	for k in SAILS:
		cells.append_array(PackedInt32Array(_index[k]))
		_index[k].clear()
		_groups[k].clear()
	for i in cells:
		if i>=TITLE:continue
		_cell_mesh[i]=-1
		_make(i)
	_upload()

func animate(sim, dt: float) -> void:
	if _ratio!=Globe.ratio:_rescale()
	if _urban:_walls.refresh(sim,_normal,_distance,_palette)
	if _stream and (_view_dirty or _queue_position<_sector_queue.size()):
		_sync_view()
		_upload()
	var time: float = sim.elapsed + sim._carry
	var population:int=sim.people.size()
	if dt==0.0 and population!=_last_population:
		# A paused brush edit may add people without advancing the clock.
		_clear_selection()
		_bands.clear()
		_next_bands.clear()
		_band_scan=0
	elif dt==0.0 and time==_last and tracked_id==_last_track:
		if _navy==null or (_navy.ports.size()==_port_count and _navy.ships.size()==_ship_count):
			return
	_last_population=population
	_last = time
	# At orbital distance, keep settlement silhouettes and political
	# markers. Individual sails and crews would occupy less than a pixel.
	if _stream and _distance>210. and N>=1024 and population>=5000:
		# Keep the location index current during long sessions in orbit.
		_update_bands(sim.people)
	if _stream and _distance>240.0:
		_hulls.clear()
		_poses.clear()
		if _sampled:_clear_selection()
		_flush(SAILS,COUNT)
		return
	if _growth != sim.elapsed or dt==0.0:
		_ripen(sim)
		_growth = sim.elapsed
	for j in _mills:
		var m: Transform3D = _mills[j]
		var color := _color(sim.owners[j])
		var flag_anchor := Vector3(0,2.881,0)
		if _cell_mesh[j] == CAMP:
			var phase: float = j%4093+time*10.8
			var scale_y := 0.94+0.18*sin(phase)+0.12*sin(2.67*phase)
			var fire := Basis(Vector3.BACK,0.131*sin(phase*1.71)).scaled(Vector3(1.02,scale_y,1.02))
			_groups[FLAME].append(m*Transform3D(fire,Art.HEARTH))
			flag_anchor = Art.CAMP_FLAG
		else:
			var spin: float = -time * 1.08 + (j%1024)*1.34 + 0.51
			_groups[SAILS].append(m * Transform3D(Basis(Vector3.BACK,spin),Vector3(0,1.56,0.819)))
			_tints[SAILS].append(color)
		var flutter := 0.12*sin(5.6*time+j)+0.056*sin(12.4*time+j)
		_groups[BANNER].append(m * Transform3D(Basis(Vector3.UP,flutter),flag_anchor))
		_tints[BANNER].append(color)
	var blend := 1.0 - exp(-18.0*dt)
	if _distance<=210.0:
		_people(sim,dt,time)
		for animal in sim.animals:
			_actor(sim,animal,1+animal.kind,blend,time)
	else:
		if not _poses.is_empty(): _poses.clear()
		if _sampled: _clear_selection()
		_batches[WALKER].visible_instance_count=0
	if time >= _prune:
		_prune = time + 1.0
		for key in _poses.keys():
			if _poses[key].stamp != time: _poses.erase(key)
	if not _far and _birds: _flock(time)
	if _navy != null: _fleet(sim,time,dt)
	_flush(SAILS,WALKER)

# The crowd cache stores references only. It never adjusts simulation data.
# People are admitted by angular distance and importance, then a deterministic
# sample is chosen to preserve all represented nations within a crowded view.
var _sampled := false
var _scan := 0
var _start := Vector2.ZERO
var _radius := 0.0
var _lon_scale := 1.0
var _last_grade := -1
var _last_track := 0
var _buckets: Array[Array] = [[],[],[],[]]
var _visible: Array[Dictionary] = []
var _detailed_limit := 0
var _touched := {}
var _follow_ref: Dictionary = {}
var _bands:={}
var _next_bands:={}
var _band_scan:=0
var _nearby:=[]
var _crowd_stamp:=0
var _last_population:=-1

# Rebuild a sparse directory in slices. Renderers only retain references
# to residents, never change orders or add bookkeeping to save files.
func _update_bands(people:Array):
	var total:=people.size()
	var end:=total if _bands.is_empty() else mini(total,_band_scan+256)
	for n in range(_band_scan,end):
		var p:Dictionary=people[n]
		var sector:=(int(p.z)>>6)*(N>>6)+(int(p.x)>>6)
		if not _next_bands.has(sector):_next_bands[sector]=[]
		_next_bands[sector].append(p)
	_band_scan=end
	if _band_scan>=total:
		_band_scan=0
		_bands=_next_bands
		_next_bands={}

func _local_people():
	_nearby.clear()
	var margin:=_radius+32.
	var rows:=N>>7
	var cols:=N>>6
	var a:=maxi(0,floori((_start.y-margin)/64.))
	var b:=mini(rows-1,floori((_start.y+margin)/64.))
	var across:=margin/maxf(.025,_lon_scale-margin/Globe.R)
	var west:=floori((_start.x-across)/64.)
	var east:=mini(west+cols-1,floori((_start.x+across)/64.))
	for z in range(a,b+1):
		for x in range(west,east+1):
			var sector:=z*cols+(x&(cols-1))
			if _bands.has(sector):_nearby.append_array(_bands[sector])

func _tracked(people:Array)->Dictionary:
	var lo:=0
	var hi:=people.size()
	while lo<hi:
		var mid:=(lo+hi)>>1
		var candidate:Dictionary=people[mid]
		if candidate.id<tracked_id:lo=mid+1
		elif candidate.id>tracked_id:hi=mid
		else:return candidate if candidate.get("aboard",0)<=0 else {}
	return {}

func _clear_selection() -> void:
	_sampled=false
	_scan=0
	_visible.clear()
	_follow_ref={}
	_touched.clear()
	for bucket in _buckets: bucket.clear()

func _people(sim, dt: float, time: float) -> void:
	var people:Array=sim.people
	var pop: int = people.size()
	var rate:=6.0 if pop>=1200 else (11.0 if pop>=320 else 18.0)
	if pop>=12000:rate=3.9 if pop>=24000 else 5.
	var blend := 1.0 - exp(-rate*dt)
	if pop < 320:
		if _sampled: _clear_selection()
		_batches[WALKER].visible_instance_count=0
		_last_track=tracked_id
		for p in sim.people:
			_actor(sim,p,0,blend,time)
		return
	var distance := 23.0 if _distance<=0 else _distance
	# Count the same residents at any ratio. Choose articulated models
	# by apparent height, reserving a detailed slot for a tracked person.
	var grade := 0 if distance < 29.0 else (1 if distance < 68.0 else 2)
	var effective:=distance*Globe.ratio
	var detail:=0 if effective<29. else (1 if effective<68. else 2)
	var view_grade:=grade*3+detail
	var indexed:=pop>=5000 and N>=1024
	if indexed:
		_update_bands(people)
	var radius := minf(Globe.R*1.65,1.10*distance+7.0)
	var shift := Vector2(wrapf(_focus.x-_start.x,-N*0.5,N*0.5)*_lon_scale,_focus.y-_start.y)
	# Skip a scan frame budget only on a substantial camera jump.
	var jump := not _sampled or view_grade!=_last_grade or tracked_id!=_last_track or shift.length_squared()>_radius*_radius*0.16 or absf(_radius-radius)>0.36*_radius
	if jump or _scan==0:
		_scan=0
		_start=_focus
		_last_track=tracked_id
		_last_grade=view_grade
		_radius=radius
		_lon_scale=maxf(0.051,cos((_focus.y-Globe.MID_Z)*Globe.A))
		_sampled=true
		_follow_ref=_tracked(people) if tracked_id>0 else {}
		if indexed:_local_people()
		for bucket in _buckets: bucket.clear()
	var source:Array=_nearby if indexed else people
	var count_all:=source.size()
	var end := count_all if jump else mini(count_all,_scan+maxi(128,ceili(count_all/12.0)))
	var reach := _radius*_radius
	var half := N*0.5
	# Bound the first frame of a jump into an exceptionally dense city.
	# Subsequent slices reassess all candidates at full resolution.
	var jump_stride:=maxi(1,count_all/1500) if jump else 1
	for idx in range(_scan,end,jump_stride):
		var member:Dictionary = source[idx]
		var dz: float = member.z-_start.y
		if absf(dz)>_radius or member.get("aboard",0)>0: continue
		if tracked_id>0 and member.id==tracked_id:
			_follow_ref=member
			continue
		var dx := absf(member.x-_start.x)
		if dx>half: dx=N-dx
		dx*=_lon_scale
		var d := dx*dx+dz*dz
		if d>reach: continue
		var rank := 1 if d<0.19*reach else (2 if d<0.54*reach else 3)
		if rank==1 and member.job in ["soldier","mission"]: rank=0
		_buckets[rank].append(member)
	_scan=end
	if _scan>=count_all:
		_scan=0
		_visible.clear()
		_touched.clear()
		var slots:int = [512,576,440][grade]
		if not _follow_ref.is_empty():
			_visible.append(_follow_ref)
			_touched[tracked_id]=true
			slots-=1
		for rank in _buckets.size():
			var bucket:=_buckets[rank]
			if bucket.is_empty() or slots==0: continue
			var count := mini(slots,bucket.size())
			if rank==0 and not _buckets[1].is_empty(): count=mini(count,112)
			if rank==1 and not _buckets[2].is_empty(): count=mini(count,248)
			for q in count:
				var p: Dictionary = bucket[(q*bucket.size())/count]
				if _touched.has(p.id): continue
				if indexed and not sim is Dictionary:
					if p.clan>=0:
						if not sim.members[p.clan].has(p.id):continue
					elif not sim._nomads[p.id%20].has(p.id):continue
				_touched[p.id]=true
				_visible.append(p)
				slots-=1
		_detailed_limit=mini(_visible.size(),[258,129,0][detail])
	# Detailed actors (and any tracked resident) animate every frame. The
	# point-sized crowd retains its GPU slots and refreshes in four waves.
	var points:=_batches[WALKER]
	var start:=maxi(_detailed_limit,int(not _follow_ref.is_empty()))
	var crowd:=maxi(0,_visible.size()-start)
	if crowd>points.instance_count:
		points.instance_count=maxi(16,nearest_po2(crowd))
		for j in points.instance_count:points.set_instance_color(j,Color.WHITE)
		jump=true
	var previous:=points.visible_instance_count
	points.visible_instance_count=crowd
	_crowd_stamp+=1
	for idx in mini(start,_visible.size()):
		var p := _visible[idx]
		_actor(sim,p,0,blend,time)
	var phase:=0 if jump else _crowd_stamp&3
	for j in crowd:
		if not jump and j<previous and (j&3)!=phase:continue
		var p:=_visible[start+j]
		if p.get("aboard",0)>0:
			points.set_instance_transform(j,Transform3D(Basis.IDENTITY,Vector3.ZERO))
			continue
		var cell:=posmod(roundi(p.x),N)+clampi(roundi(p.z),0,Globe.H-1)*N
		var pos:=Vector3(p.x,maxf(Globe.SEA,Globe.surface(sim.elevation[cell],cell)),p.z)
		var scale_person:=.61 if p.clan>=0 and p.clan<_villages.size() and _villages[p.clan].get("pop",0)>=40 else 1.
		points.set_instance_transform(j,Globe.wrap_transform(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_person),pos)))
		points.set_instance_custom_data(j,_color(p.clan))

# Interpolate the same lane anchors as the street mesh. This is purely
# local steering: no cross-thread route changes, including while paused.
func _street_walk(sim,cell:int,at:Vector3,id:int)->Vector3:
	var d:=Vector2(at.x-roundf(at.x),at.z-roundf(at.z))
	var step:=Vector2i(signi(roundi(d.x*1000)),0) if absf(d.x)>absf(d.y) else Vector2i(0,signi(roundi(d.y*1000)))
	var next:int=sim._offset(cell,step.x,step.y)
	var a:Vector2=_walls.paths[cell]
	var b:Vector2=_walls.paths.get(next,Vector2.ZERO)
	var p:=d+a.lerp(b,d.length())+Vector2(-step.y,step.x)*(.017*(id%5-2))
	if _urban.fronts.has(cell):
		for house:Vector3 in _urban.fronts[cell]:
			var center:=Vector2(house.x,house.y)
			if p.distance_squared_to(center)<.078:
				p=center+(p-center).normalized()*.28
	at.x+=p.x-d.x
	at.z+=p.y-d.y
	return at

func _actor(sim, data: Dictionary, kind: int, blend: float, time: float) -> void:
	var id: int = data.id if kind==0 else -data.id-1
	if kind==0 and data.get("aboard",0)>0:
		_poses.erase(id)
		return
	var cell := posmod(roundi(data.x),N)+clampi(roundi(data.z),0,Globe.H-1)*N
	if _stream and not _loaded.has(_sector(cell)):
		_poses.erase(id)
		return
	var target := Vector3(data.x,maxf(Globe.SEA-0.19,Globe.surface(sim.elevation[cell],cell)),data.z)
	# Prevent workers at the depot and their cargo disappearing into the walls.
	var chopping: bool = kind==0 and data.job=="tree" and sim.objects[cell]==1 and data.target==cell
	var building: bool = kind==0 and data.job in ["house","pioneer"] and data.target==cell
	if kind==0 and not _far and sim.objects[cell]!=7 and _walls.paths.has(cell):
		target=_street_walk(sim,cell,target,id)
	elif sim.objects[cell] >= 4 or chopping or building:
		var v := Vector3(target.x-roundf(target.x),0,target.z-roundf(target.z))
		var radial := Vector3(sin(2.39*id),0,cos(2.39*id))
		var radius := (.52 if chopping or building else .78)*Globe.model_factor
		if sim.objects[cell]==7:radius=1.34*Globe.model_factor
		# Pick a level patch beside a coastal building rather than displaying
		# a carrier standing in midair over a cliff or offshore.
		if radius>0.5:
			for turn in 8:
				var row := clampi(roundi(target.z)+roundi(radial.z*radius),0,Globe.H-1)
				var col := posmod(roundi(target.x)+roundi(radial.x*radius),N)
				var at := row*N+col
				if sim.elevation[at]==sim.elevation[cell] and sim.objects[at]<=3: break
				radial = radial.rotated(Vector3.UP,PI*0.25)
				if turn==7: radius = 0.453
		target += radial*radius*(1.0-2.0*v.length())
	if not _poses.has(id):
		_poses[id] = {"pos":target,"yaw":0.17*id,"stamp":time}
	var state: Dictionary = _poses[id]
	if absf(state.pos.x-target.x) > N/2.0:
		state.pos.x += signf(target.x-state.pos.x)*N
	var delta: Vector3 = target-state.pos
	var pos: Vector3 = state.pos.lerp(target,blend) if delta.length_squared()<9.0 else target
	var speed := clampf(Vector2(delta.x,delta.z).length()*13.0,0.0,1.0)
	if chopping or building:
		state.yaw = lerp_angle(state.yaw,2.39*id+PI,blend)
	elif speed > 0.24:
		state.yaw = lerp_angle(state.yaw,atan2(delta.x,delta.z),blend)
	state.pos = pos
	state.stamp = time
	var swing := sin(16.0*time+id*2.1)*speed
	var bob := 0.012*sin(time*3.2+id)+absf(swing)*0.064
	var factor := 0.93+absf(sin(id*17.4))*0.157
	if kind == 0:
		factor *= lerpf(0.72,1.0,minf(1.0,data.age/60.0))
		if data.clan>=0 and data.clan<_villages.size() and id!=tracked_id:
			factor*=lerpf(.94,.54,smoothstep(12.,63.,_villages[data.clan].get("pop",0)))
	var root := Globe.wrap_transform(Transform3D(Basis(Vector3.UP,state.yaw).scaled(Vector3.ONE*factor),pos+Vector3.UP*bob*factor*Globe.model_factor))
	state.marker=root*Vector3.UP*(.45 if kind==0 else .55)
	if kind == 0:
		var color := _color(data.clan)
		var leader: bool = data.clan>=0 and data.clan<_villages.size() and _villages[data.clan].get("leader_id",-1)==id
		var outfit := PERSON+int(not leader and id%3==0 and data.job not in ["soldier","mission"])
		_groups[outfit].append(root)
		_tints[outfit].append(color)
		if leader and data.job not in ["soldier","mission"]:
			_groups[CROWN].append(root)
		if data.job in ["soldier","mission"]:
			var gear := SOLDIER if data.job=="soldier" else MISSION
			_groups[gear].append(root)
			_tints[gear].append(color)
		if data.cargo in [1,2]:
			_groups[CARGO+data.cargo-1].append(root)
		if not _far and (chopping or building):
			var stroke := Basis(Vector3.RIGHT,0.70+sin(time*10.0+id)*1.22)
			_groups[AXE if chopping else HAMMER].append(root * Transform3D(stroke,Vector3(0.20,0.253,0.065)))
	else:
		_groups[ANIMAL+kind-1].append(root)
	if _far: return
	for side in [-1,1]:
		var rot := Basis(Vector3.RIGHT,swing*side*0.64)
		if kind == 0:
			_groups[LEG].append(root * Transform3D(rot,Vector3(0.068*side,0.124,0)))
		else:
			var y := 0.486 if kind == 1 else 0.296
			_groups[LEG+kind].append(root * Transform3D(rot,Vector3(0.102*side,y,0.198)))
			_groups[LEG+kind].append(root * Transform3D(rot.transposed(),Vector3(0.102*side,y,-0.199)))

func _flock(time: float) -> void:
	for i in 5:
		var angle := time*0.145+float(i)*0.095
		var radius := 21.0+1.15*sin(i*2.875+time*0.54)
		var center := Vector3(_flock_center.x,5.62+0.58*sin(time+i),_flock_center.y)
		var pos := center+Vector3(sin(angle),0,cos(angle))*radius
		var root := Globe.wrap_transform(Transform3D(Basis(Vector3.UP,angle+PI*0.5)*Basis(Vector3.BACK,-0.11),pos))
		_groups[GULL].append(root)
		var flap := sin(time*8.7+i)*maxf(0.0,sin(time*1.17+i))*0.72
		for side in [-1,1]:
			var rot := Basis(Vector3.BACK,flap)
			if side < 0: rot = rot.scaled(Vector3(-1,1,1))
			_groups[WING].append(root * Transform3D(rot,Vector3.ZERO))

# The port deck occupies the sea-facing side of the coastal cell. Its
# gangplank fits the actual height difference even when the coast is edited.
func _dock(i: int, port: Dictionary, sim) -> void:
	var shore := Globe.at(i)
	var berth := Globe.at(port.water)
	var direction := berth-shore
	direction.x = wrapf(direction.x,-N*0.5,N*0.5)
	var base := shore+direction*(.5+.43*Globe.model_factor)
	var angle := atan2(direction.x,direction.y)
	var pier := Globe.wrap_transform(Transform3D(Basis(Vector3.UP,angle),Vector3(base.x,Globe.SEA,base.y)))
	_groups[PIER].append(pier)
	_tints[PIER].append(_color(port.clan))
	var foot := shore+direction*0.343
	var start: Vector3 = Globe.normal(foot.x,foot.y)*(Globe.R+Globe.surface(sim.elevation[i],i)+0.047)
	var end := pier * Vector3(0,0.223,-0.172)
	var z := end-start
	var x := pier.basis.x
	var y := z.cross(x).normalized()*Globe.model_factor
	_groups[BRIDGE].append(Transform3D(Basis(x,y,z),(end+start)*0.5))

func ship_position(id: int) -> Vector3:
	if not _hulls.has(id): return Vector3.ZERO
	return _hulls[id].marker

var _fleet_due:=0.
var _port_sites:=PackedInt32Array()
var _fleet_origin:=Vector2.ZERO
var _fleet_range:=-1.

func _fleet(sim, time: float, dt: float) -> void:
	_fleet_frame+=1
	var ports:Dictionary=_navy.ports
	var reach:=_distance*1.15+22.
	if time>=_fleet_due or ports.size()!=_port_count or absf(_fleet_range-reach)>9. or _fleet_origin.distance_squared_to(_focus)>100.:
		_fleet_due=time+1.2
		_fleet_range=reach
		_fleet_origin=_focus
		_port_sites.clear()
		for i in ports:
			if not _stream or absf((i/N)-_focus.y)<=reach:_port_sites.append(i)
	_port_count=ports.size()
	_ship_count=_navy.ships.size()
	for i in _port_sites:
		if _stream and not _loaded.has(_sector(i)): continue
		if ports.has(i):_dock(i,ports[i],sim)
	for ship in _navy.ships:
		if _stream and absf(ship.z-_focus.y)>reach:continue
		var cell := posmod(roundi(ship.x),N)+clampi(roundi(ship.z),0,Globe.H-1)*N
		if _stream and not _loaded.has(_sector(cell)): continue
		var kind := Fleet.KINDS.find(ship.kind)
		if kind<0: continue
		var id: int = ship.id
		var target := Vector2(ship.x,ship.z)
		var dir := Vector2(ship.dx,ship.dz)
		var boarding:bool = ship.get("boarding",false)
		if boarding or (ship.get("leg",-1)==0 and not ship.get("returning",false)):
			# Keep the ship moored clear of the dock during embarkation.
			target+=dir*(.773*Globe.model_factor)*(1.0-float(ship.get("progress",0.0)))
		dir.x *= maxf(0.1,cos((target.y-Globe.MID_Z)*Globe.A))
		var yaw := atan2(dir.x,dir.y)
		if not _hulls.has(id):
			_hulls[id] = {"point":target,"yaw":yaw,"stamp":time,"marker":Vector3.ZERO}
		var rec: Dictionary = _hulls[id]
		rec.ship=ship
		var offset: Vector2 = target-rec.point
		offset.x = wrapf(offset.x,-N*0.5,N*0.5)
		if offset.length_squared()>3.0 or dt<=0 and time!=rec.stamp:
			rec.point = target
		else:
			rec.point += offset * (1.0-exp(-12.0*dt))
		if dir.length_squared()>0.0001:
			rec.yaw = lerp_angle(rec.yaw,yaw,1.0-exp(-7.0*dt))
		rec.stamp = time
		rec.frame = _fleet_frame
		var p: Vector2 = rec.point
		var sea := Vector3(p.x,Globe.SEA,p.y)
		var t := time*2.51 + (id%109)*0.817
		var bob := 0.025*sin(t)+0.011*sin(t*1.71)
		var tilt := Basis(Vector3.RIGHT,0.052*cos(t*0.721))*Basis(Vector3.BACK,0.075*sin(t*0.611))
		var scale_boat := 1.0+0.86*smoothstep(46.0,210.0,_distance)
		var frame := Globe.wrap_transform(Transform3D(Basis(Vector3.UP,rec.yaw),sea))
		var boat := frame*Transform3D(tilt.scaled(Vector3.ONE*scale_boat),Vector3.UP*bob)
		rec.marker = boat*(Vector3.UP*0.67)
		_groups[BOAT+kind].append(boat)
		_tints[BOAT+kind].append(_color(ship.clan))
		if _distance<95.0 and not boarding and ship.get("hold",0.0)<=time and dir.length_squared()>0.0001:
			var stretch := Vector3(1.0+0.092*sin(t*2.0),1.0,Fleet.LENGTH[kind]+sin(2.2*t)*0.071)
			_groups[WAKE].append(frame*Transform3D(Basis.from_scale(stretch),Vector3.UP*0.028))
	for id in _hulls.keys():
		if _hulls[id].frame != _fleet_frame: _hulls.erase(id)
