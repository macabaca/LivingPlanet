extends SceneTree
const G=preload("res://globe.gd")
var failures:=0
var land
var sim

func _initialize():call_deferred("run")
func verify(i:int):
	if DisplayServer.get_name()=="headless":return
	var layer:int=(i%G.W)/land.country_side+((i/G.W)/land.country_side)*land.country_columns
	var block:Image=land.country_tex.get_layer_data(layer)
	var color:Color=block.get_pixel((i%G.W)%land.country_side,(i/G.W)%land.country_side)
	if color!=land.territory_image.get_pixel(i%G.W,i/G.W):
		failures+=1
		printerr("wrong layer ",layer," cell ",i)

func configure(width:int):
	G.configure(width)
	var cells:=Image.create(width,width/2,false,Image.FORMAT_RG8)
	var packed:={"N":width,"H":width/2,"bits":roundi(log(width)/log(2.)),"cells":cells,
		"climate":PackedByteArray(),"batches":[],"tiled":width>=1024,"stride":width/16,"C":16}
	land.configure(packed)
	var owners:=PackedInt32Array()
	owners.resize(width*(width/2))
	owners.fill(-1)
	var sites:=[0,width-1,width*land.country_side+land.country_side-1,width*land.country_side+land.country_side,owners.size()-1]
	var occupied:={}
	for i in sites:
		if i>=owners.size():continue
		owners[i]=0
		occupied[i]=true
	sim={"territory":owners,"villages":[{"color":Color("#8bc0d8")},{"color":Color("#ab3457")}],"changed_borders":PackedInt32Array([-1]),
		"_claimed":occupied,"_regions":{0:occupied.keys()},"border_rev":1}
	land.borders(sim,true,999.,0)
	for i in occupied:verify(i)
	sim.territory[0]=1
	sim.territory[width-1]=-1
	sim.changed_borders=PackedInt32Array([0,width-1])
	sim.border_rev+=1
	land.borders(sim,true,68.)
	for i in occupied:verify(i)
	sim._claimed.erase(width-1)
	sim._claimed.erase(0)
	sim.territory[0]=-1
	sim.changed_borders=PackedInt32Array([-1])
	sim.border_rev+=1
	land.borders(sim,true,15.)
	verify(width-1)
	verify(0)
	print("width ",width," layers ",land.country_tex.get_layers()," side ",land.country_side)

func run():
	land=preload("res://island.gd").new()
	root.add_child(land)
	for width in [128,256,512,1024,2048,4096]:configure(width)
	if DisplayServer.get_name()!="headless":
		var old:=ImageTexture.create_from_image(land.territory_image)
		for count in [0,1,6,24]:
			var times:=[]
			for j in 12:
				await process_frame
				var start:=Time.get_ticks_usec()
				if count==0:
					old.update(land.territory_image)
				else:
					for i in count:
						var cell:int=(i%16)*256+(i/16)*256*4096
						sim.territory[cell]=j%2
						sim.changed_borders.append(cell)
					sim.border_rev+=1
					land.borders(sim,true,50.)
				times.append(Time.get_ticks_usec()-start)
			times.sort()
			print("layers=",count," (0=full baseline) p50 us=",times[6]," p90=",times[10])
	print("Border failures ",failures)
	quit(failures)
