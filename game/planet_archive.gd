extends RefCounted
## 4096 worlds have multiple 32 MiB layers. Serialize these one at a time
## while the simulation is paused. An ordinary save keeps its original layout.
const LAYERS := ["raw","rainfall","elevation","biomes","temperature","moisture","flow","rivers"]
const FIELDS := ["elevation","objects","owners","people","villages","navy"]
const MAX_BLOCK := 256*1024*1024

static func _put(f:FileAccess,value)->bool:
	var raw:=var_to_bytes(value)
	if raw.is_empty() or raw.size()>MAX_BLOCK:return false
	var data:=raw.compress(FileAccess.COMPRESSION_ZSTD)
	if data.is_empty():return false
	f.store_32(raw.size())
	f.store_32(data.size())
	f.store_buffer(data)
	return f.get_error()==OK

static func _read_block(f:FileAccess):
	if f.get_length()-f.get_position()<8:return null
	var length:=f.get_32()
	var size:=f.get_32()
	if length<1 or length>MAX_BLOCK or size<1 or size>f.get_length()-f.get_position():return null
	var raw:=f.get_buffer(size).decompress(length,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=length:return null
	return bytes_to_var(raw)

static func store(f:FileAccess,content:Dictionary,split:bool)->bool:
	if not split:
		f.store_var(content)
		return f.get_error()==OK
	var header:=content.duplicate()
	header.format=6
	var state:Dictionary=content.world
	header.world=state.duplicate()
	header.world.geo=state.geo.duplicate()
	for field in FIELDS:header.world[field]=null
	if not state.geo.is_empty():
		for key in LAYERS:header.world.geo[key]=null
	f.store_var(header)
	if f.get_error()!=OK:return false
	for field in FIELDS:
		if not _put(f,state[field]):return false
	if not state.geo.is_empty():
		for key in LAYERS:
			if not _put(f,state.geo[key]):return false
	return true

static func read(f:FileAccess):
	var header=f.get_var(false)
	if not header is Dictionary or header.get("format")!=6:return header
	var state:Dictionary=header.get("world",{})
	var w=int(state.get("settings",{}).get("width",0))
	if w not in preload("res://world_sizes.gd").LOADABLE:return null
	var cells:int=w*(w>>1)
	for field in FIELDS:
		var value=_read_block(f)
		if value==null:return null
		match field:
			"people","villages":
				if not value is Array:return null
			"navy":
				if not value is Dictionary:return null
			_:
				if not value is PackedInt32Array or value.size()!=cells:return null
		state[field]=value
	if not state.geo.is_empty():
		for key in LAYERS:
			var value=_read_block(f)
			if value==null or not (value is PackedInt32Array or value is PackedByteArray or value is PackedFloat32Array) or value.size()!=cells:return null
			state.geo[key]=value
	return header
