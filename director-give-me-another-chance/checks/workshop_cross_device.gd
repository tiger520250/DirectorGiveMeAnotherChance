extends Node
## QA only. Attach as an autoload in an isolated copy of the project.
## Host: -- --workshop-host ; client: -- --workshop-join=127.0.0.1
## Add --workshop-rehearsal to the host for the protocol 25 shared trial.
## The Android emulator uses its host bridge. Never load in a normal build.
const S=preload("res://workshop/core/schema.gd")
var side:="host"
var stage
var address:=""
var last_phase:=""
var deadline:=0
var seen:=0
var result_at:=0
var returning:=false
var lobby_restored:=false
var invited:=false
var selected:=false
var confirmed:=false
var started:=false
var rehearsal:=false
var trial_book:Dictionary={}
const History=preload("res://workshop/core/trial_history.gd")

func _ready():
	set_process(false)
	if OS.has_feature("android"): address="10.0.2.2"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--workshop-join="): address=arg.trim_prefix("--workshop-join=")
	rehearsal="--workshop-rehearsal" in OS.get_cmdline_user_args()
	if address!="": side="guest"
	elif not "--workshop-host" in OS.get_cmdline_user_args(): return
	await get_tree().create_timer(1.2).timeout
	stage=get_tree().current_scene
	stage.sound.enabled=false
	deadline=Time.get_ticks_msec()+46000
	if not (stage.room.host() if side=="host" else stage.room.join(address)):
		finish(false,"room unavailable")
		return
	print("CUE24 ",side," connected to room service")
	set_process(true)

func script_book() -> Dictionary:
	var book:=S.blank("四幕换词")
	book.mode="coop"
	book.max_players=2
	book.roles=[S.role("甲"),S.role("乙")]
	book.roles[0].id="left"
	book.roles[1].id="right"
	book.acts=[]
	for i in 4: book.acts.append(S.act("第%d幕"%(i+1),book.roles))
	book.entry=book.acts[0].id
	book.acts[2].swap=["left","right"]
	for i in 4:
		var part:Dictionary=book.acts[i]
		var cup=preload("res://workshop/core/opening.gd").default_item("Cup","tea",752)
		cup.personal=true
		part.opening.props=[cup]
		if i>0: part.inherit=[{"field":"props","role":"left"},{"field":"props","role":"right"}]
		part.events[0].routes=[S.route({"kind":"timeout","seconds":2.8},book.acts[i+1].entry if i<3 else "@end")]
		for j in [1,42,2,0][i]:
			book.assets.append({"id":"word_%d_%d"%[i,j],"kind":"line","name":"幕内词%d"%j,"data":{"role":"left" if i==2 else "right","words":[["星光","灯火","海风"][i],"来了"],"events":[part.entry]}})
	book.assets.append({"id":"global_left","name":"甲通用","kind":"line","data":{"role":"left","words":["月亮"]}})
	return book

func _process(_dt):
	var room=stage.room
	if Time.get_ticks_msec()>deadline:
		finish(false,"timeout: "+last_phase)
		return
	if returning:
		if not lobby_restored and room.admitted and room.workshop and not room.workshop.active and stage.visible and stage.can_process():
			if rehearsal and side=="host":
				var report:=History.read(trial_book)
				for act in trial_book.acts:
					if report.get("natural",{}).get(act.events[0].routes[0].id)!=1:
						finish(false,"missing or duplicated route: "+act.name)
						return
				print("CUE24 host trial recorded four routes once")
				History.clear(trial_book)
			lobby_restored=true
			print("CUE24 ",side," back in lobby with partner")
		if lobby_restored and Time.get_ticks_msec()-result_at>(3600 if side=="host" else 3000):
			finish(true,"end, lobby restored")
		return
	if not room.admitted: return
	var deal=room.exchange
	if last_phase!=deal.phase:
		last_phase=deal.phase
		print("CUE24 ",side," ",last_phase)
	if side=="host" and not invited:
		invited=true
		trial_book=script_book()
		var problem:String=deal.invite(trial_book,rehearsal)
		if problem!="": finish(false,problem)
		return
	if deal.phase=="closed" and (invited or selected):
		finish(false,deal.reason)
		return
	if side=="guest" and deal.phase=="offer":
		if rehearsal and not deal.is_rehearsal():
			finish(false,"expected trial offer")
			return
		rehearsal=deal.is_rehearsal()
		print("CUE24 ",side," trial offer=",rehearsal)
		deal.accept({})
		return
	if deal.phase=="ready":
		var slot:=0 if side=="host" else 1
		if not selected:
			selected=true
			deal.choose("left" if slot==0 else "right")
		elif not confirmed and deal.cast[slot]!="":
			confirmed=true
			deal.confirm(true)
		elif slot==0 and deal.can_start() and not started:
			started=true
			deal.begin()
		return
	var live=room.workshop.live
	if not live or not live.run or live.run.paused or not live.peer_ready: return
	if rehearsal and (live.rehearsal==null or is_instance_valid(live.rehearsal.view)!=(side=="host")):
		finish(false,"wrong inspector owner")
		return
	var play=live.play
	var run=live.run
	if seen<4 and run.act_id==play.book.acts[seen].id:
		var expected:="left" if (side=="host")!=(seen==2) else "right"
		var hand:=0 if expected=="left" else 1
		var count:int=[1,42,3,0][seen] if side=="guest" else [1,1,0,1][seen]
		if play.role!=expected or play._lines.size()!=count:
			finish(false,"wrong role or count: "+str([seen,play.role,play._lines.size()]))
			return
		if side=="guest":
			var text:=JSON.stringify(play.book.assets)
			for i in 4:
				if text.contains(["星光","灯火","海风","月亮"][i])!=(seen==[0,1,2,2][i]):
					finish(false,"private content mismatch: "+str([seen,i]))
					return
		if seen==0: play.stage.props.restore_grips(play.items.tea,[hand])
		if play.items.tea.grips!=[hand]:
			finish(false,"grip: "+str([seen,play.items.tea.grips]))
			return
		if rehearsal and side=="host":
			live.rehearsal.view.show()
			live.rehearsal.refresh(live.house,1.0)
			if not live.rehearsal.info.text.contains(play.book.acts[seen].name):
				finish(false,"wrong inspector act")
				return
		seen+=1
		print("CUE24 ",side," act=",seen," role=",expected," lines=",count," grip=",hand)
	if run.finished:
		if seen!=4 or run.result!="end":
			finish(false,"ending: "+str([seen,run.result]))
			return
		print("CUE24 ",side," completed ",run.result)
		result_at=Time.get_ticks_msec()
		returning=true
		if side=="guest": leave_after_result(live)

func leave_after_result(live):
	await get_tree().create_timer(0.75).timeout
	if is_instance_valid(live): live.house.leave()

func finish(ok:bool,reason:String):
	set_process(false)
	print("CUE24 ",side," ","PASS " if ok else "FAIL ",reason)
	get_tree().quit(int(not ok))
