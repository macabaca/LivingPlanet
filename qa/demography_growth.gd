extends SceneTree
const Sim = preload("res://sim.gd")
var failures := 0
func expect(ok:bool,label:String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func _init():
	var s=Sim.new()
	s.new_world(722,true,true,{"width":256,"land":0.72,"trees":1.5,"wildlife":false,"rain":1.25})
	var at=s._pick_sites(1).front()
	for n in 8: s.apply("people",at,0)
	var maximum:int=0
	var towns:int=0
	var sustained:int=0
	for n in 36:
		s.step(60.0)
		if s.villages.is_empty(): break
		var k=0
		for j in s.villages.size():
			if s.villages[j].pop>s.villages[k].pop: k=j
			expect(s.members[j].size()==s.villages[j].pop,"membership drift")
		var v=s.villages[k]
		var cap=s.capacity(k)
		maximum=maxi(maximum,v.pop)
		towns=maxi(towns,v.towns)
		if v.pop>92: sustained+=1
		print("year=",n+1," nations=",s.villages.size()," pop=",v.pop," births=",v.growth," farms=",v.farms," huts=",v.houses," towns=",v.towns," food=",v.food," wood=",v.wood," stability=",v.stability," cap=",cap)
		if maximum>=275 and sustained>=6: break
	expect(maximum>92,"grew past old limit")
	expect(maximum>200,"country reached hundreds")
	expect(sustained>3,"growth was sustained")
	expect(towns>7,"more than seven towns")
	print("maximum ",maximum," towns ",towns," failures ",failures)
	quit(failures)
