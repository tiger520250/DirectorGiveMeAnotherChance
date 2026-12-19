extends SceneTree
const Index=preload("res://plays/program_index.gd")
var failures:=0
func expect(ok:bool,message:String):
	if not ok:
		failures+=1
		push_error(message)
func _initialize():
	var bill=Index.new()
	bill.set_library([{"id":"silent_ball","title":"无声舞会","type":"自制 · 合作"}])
	bill.arrange(["workshop:silent_ball","story:proposal","play:midnight_ball","story:proposal","missing"])
	var buttons:={}
	bill.buttons(buttons,Index.STORIES[1],null)
	expect(bill.count==6 and bill.current==1 and bill.entry(1)[0]=="求婚","reordered story")
	expect(buttons.has("workshop:silent_ball") and buttons.has("script_1") and not buttons.has("story_1"),"distinct buttons and hidden current")
	bill.sync(null,{"solo":false,"edition":0})
	expect(bill.count==3 and bill.work_id(bill.current)=="play:silent_ball" and bill.entry(0)[2]=="script_1","LAN reorder retains edition")
	bill.sync(null,{"solo":true,"edition":2})
	expect(bill.count==6 and bill.work_id(bill.current)=="play:obstacle_race","restore solo shelf")
	bill.set_library([])
	bill.sync(Index.STORIES[0],null)
	expect(bill.count==5 and bill.work_id(bill.current)=="story:letter","remove local book without stale selection")
	print("Workshop programs: 5 checks, ",failures," failures")
	quit(1 if failures else 0)
