extends SceneTree
const Sim=preload("res://sim.gd")
var failures=0
func verify(ok:bool,reason:String):
	if ok:return
	if failures<10:printerr("FAIL ",reason)
	failures+=1
func audit(s):
	var onboard:={}
	for ship in s.navy.ships:
		verify(ship.clan>=0 and ship.clan<s.villages.size(),"invalid owner")
		if not ship.boarding:
			for pid in ship.passengers:
				verify(not onboard.has(pid),"double manifest")
				onboard[pid]=ship.id
		var loc=s._cell(ship)
		verify(s.elevation[loc]<=0,"ashore")
		for i in range(1,ship.path.size()):
			verify(s._distance_sq(ship.path[i],ship.path[i-1])==1,"route jump")
	for p in s.people:
		verify(p.get("aboard",0)==onboard.get(p.id,0),"missing crew")
	for at in s.navy.ports:
		var port=s.navy.ports[at]
		verify(s._distance_sq(port.water,at)==1 and not s._dry(port.water) and s._dry(at),"invalid port")
		verify(port.active>=0 and port.active<=1,"invalid berth")
func _init():
	var args=OS.get_cmdline_user_args()
	var seed0=42 if args.size()==0 else int(args[0])
	var w=256 if args.size()<2 else int(args[1])
	var pop=96 if args.size()<3 else int(args[2])
	var duration=700 if args.size()<4 else int(args[3])
	var s=Sim.new()
	var start=Time.get_ticks_msec()
	s.new_world(seed0,true,false,{"width":w,"people":pop})
	print("generated ",Time.get_ticks_msec()-start)
	var checked=false
	for i in duration:
		s.step(1.)
		if i%5==4:audit(s)
		if i%50==49 or i==duration-1:
			print(i+1,"s pop ",s.people.size()," states ",s.villages.size()," ports ",s.navy.ports.size()," ships ",s.navy.ships.size()," totals ",s.navy.stats, " crossed ",s.navy.crossings," time ",Time.get_ticks_msec()-start)
		if not checked and s.navy.ships.size()>=2 and s.navy.ships.any(func(sh):return not sh.boarding):
			checked=true
			var other=Sim.new()
			var data=s.dump()
			other.restore(data)
			verify(other.dump()==data,"restore")
			for j in 20:
				s.step(.1)
				other.step(.1)
			verify(s.dump()==other.dump(),"trajectory after save")
			print("save checked ",failures)
	print("failures ",failures)
	quit(failures)
